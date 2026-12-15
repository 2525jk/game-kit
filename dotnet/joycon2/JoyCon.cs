// Bluetooth LE connection to a Switch 2 controller (Joy-Con 2 L/R, Pro Controller 2).
//
// Protocol references:
//   ndeadly/switch2_controller_research (bluetooth_interface.md, hid_reports.md, commands.md)
//   TheFrano/joycon2cpp (init sequence, stick unpacking)

using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.GenericAttributeProfile;

namespace JoyCon2Compat
{
    public enum ControllerKind { Unknown, JoyConLeft, JoyConRight, Pro, GameCube }

    /// <summary>What a press or a hold of Home or Capture does (set in Settings).</summary>
    public enum ModeAction { None, GyroAim, PresetSwitch, Preset2, Preset1, GyroReset, Preset3, Preset4 }

    /// <summary>Button bits of the common input report (0x05), bytes 0x04-0x07 read little-endian.</summary>
    public static class Btn
    {
        public const uint Y = 1u << 0, X = 1u << 1, B = 1u << 2, A = 1u << 3;
        public const uint R_SR = 1u << 4, R_SL = 1u << 5, R = 1u << 6, ZR = 1u << 7;
        public const uint Minus = 1u << 8, Plus = 1u << 9, RStick = 1u << 10, LStick = 1u << 11;
        public const uint Home = 1u << 12, Capture = 1u << 13, C = 1u << 14;
        public const uint Down = 1u << 16, Up = 1u << 17, Right = 1u << 18, Left = 1u << 19;
        public const uint L_SR = 1u << 20, L_SL = 1u << 21, L = 1u << 22, ZL = 1u << 23;
        public const uint GR = 1u << 24, GL = 1u << 25;

        /// <summary>The most button presets there can be.</summary>
        public const int MaxPresets = 4;

        /// <summary>
        /// The button preset in use (1 to <see cref="PresetCount"/>), shared by every controller. Home and
        /// Capture switch it, as set in Settings. Each preset says what every button acts as; see <see cref="Remap"/>.
        /// </summary>
        public static volatile int ActivePreset = 1;

        /// <summary>How many button presets there are (1 to <see cref="MaxPresets"/>). Set by Config.Apply.</summary>
        public static volatile int PresetCount = 2;
        static readonly object modeLock = new object();

        /// <summary>
        /// What each button acts as, per preset: index = source bit, value = target bits (0 = nothing).
        /// Replaced as a whole (never changed in place), so reading threads always see a complete table.
        /// </summary>
        static volatile uint[][] presets = { Identity(), Identity(), Identity(), Identity() };

        /// <summary>Per preset: whether its D-pad acts as L, R, ZL, ZR (see <see cref="FaceSwap"/>).</summary>
        static volatile bool[] sidewaysShoulders = new bool[MaxPresets];

        /// <summary>What pressing and holding Home and Capture do. Set by Config.Apply.</summary>
        public static volatile ModeAction HomePress = ModeAction.GyroAim, HomeHold = ModeAction.Preset2,
            CapturePress = ModeAction.PresetSwitch, CaptureHold = ModeAction.Preset1;

        /// <summary>Every button acting as itself.</summary>
        public static uint[] Identity()
        {
            var m = new uint[32];
            for (int i = 0; i < 32; i++) m[i] = 1u << i;
            return m;
        }

        /// <summary>
        /// Sets every preset's button table (<see cref="MaxPresets"/> tables of 32 entries, see <see cref="presets"/>)
        /// and how many presets are used. If the preset in use is no longer there, <paramref name="fallback"/> is used.
        /// </summary>
        public static void SetPresets(uint[][] tables, int count, int fallback)
        {
            if (tables == null || tables.Length != MaxPresets) return;
            var copy = new uint[MaxPresets][];
            var shoulders = new bool[MaxPresets];
            for (int p = 0; p < MaxPresets; p++)
            {
                if (tables[p] == null || tables[p].Length != 32) return;
                copy[p] = (uint[])tables[p].Clone();
                shoulders[p] = copy[p][Bit(Left)] == L && copy[p][Bit(Up)] == R && copy[p][Bit(Down)] == ZL && copy[p][Bit(Right)] == ZR;
            }
            count = Math.Max(1, Math.Min(MaxPresets, count));
            lock (modeLock)
            {
                presets = copy;
                sidewaysShoulders = shoulders;
                PresetCount = count;
                if (ActivePreset > count) ActivePreset = Math.Max(1, Math.Min(count, fallback));
            }
        }

        static int Bit(uint mask)
        {
            for (int i = 0; i < 32; i++) if (mask == 1u << i) return i;
            return 0;
        }

        /// <summary>Goes to the next preset (after the last, back to 1); returns the new one.</summary>
        public static int NextPreset()
        {
            lock (modeLock) return ActivePreset = ActivePreset >= PresetCount ? 1 : ActivePreset + 1;
        }

        /// <summary>Uses the given preset (1 to <see cref="PresetCount"/>); returns true if it changed.</summary>
        public static bool SetPreset(int preset)
        {
            lock (modeLock)
            {
                if (preset < 1 || preset > PresetCount || ActivePreset == preset) return false;
                ActivePreset = preset;
                return true;
            }
        }

        /// <summary>The preset a Home or Capture action uses (1 to 4), or 0 if it isn't one of those.</summary>
        public static int PresetOf(ModeAction a)
        {
            switch (a)
            {
                case ModeAction.Preset1: return 1;
                case ModeAction.Preset2: return 2;
                case ModeAction.Preset3: return 3;
                case ModeAction.Preset4: return 4;
                default: return 0;
            }
        }

        /// <summary>Home and Capture only do their Settings actions, so they never reach games or bindings.</summary>
        public const uint ModeButtons = Home | Capture;

        static int ActiveIndex()
        {
            int p = ActivePreset;
            return p >= 1 && p <= MaxPresets ? p - 1 : 0;
        }

        /// <summary>
        /// Applies the active preset to the buttons of a held controller (or a pair): each pressed button
        /// presses what it acts as in that preset. Home and Capture are dropped. Only changes what is sent
        /// on; nothing here talks to the controller.
        /// </summary>
        public static uint Remap(uint b)
        {
            b &= ~ModeButtons;
            uint[] map = presets[ActiveIndex()];
            uint r = 0;
            for (int i = 0; b != 0; i++, b >>= 1)
                if ((b & 1) != 0) r |= map[i];
            return r & ~ModeButtons;
        }

        /// <summary>
        /// For a single Joy-Con held sideways, which keeps its own layout: in a preset whose D-pad acts as
        /// L, R, ZL, ZR (preset 2 by default), its four arrow buttons (in Y, X, B, A position order) move onto
        /// the given bits the same way.
        /// </summary>
        public static uint FaceSwap(uint b, uint y, uint x, uint bPos, uint a, uint toY, uint toX, uint toB, uint toA)
        {
            if (!sidewaysShoulders[ActiveIndex()]) return b;
            uint r = b & ~(y | x | bPos | a);
            if ((b & y) != 0) r |= toY;
            if ((b & x) != 0) r |= toX;
            if ((b & bPos) != 0) r |= toB;
            if ((b & a) != 0) r |= toA;
            return r;
        }

        public static readonly string[] Names =
        {
            "Y", "X", "B", "A", "R_SR", "R_SL", "R", "ZR",
            "Minus", "Plus", "RStick", "LStick", "Home", "Capture", "C", "",
            "Down", "Up", "Right", "Left", "L_SR", "L_SL", "L", "ZL",
            "GR", "GL", "", "", "", "", "", "",
        };

        public static uint FromName(string name)
        {
            for (int i = 0; i < Names.Length; i++)
                if (Names[i].Length > 0 && string.Equals(Names[i], name, StringComparison.OrdinalIgnoreCase))
                    return 1u << i;
            return 0;
        }

        public static string Describe(uint buttons)
        {
            var parts = new List<string>();
            for (int i = 0; i < 32; i++)
                if ((buttons & (1u << i)) != 0) parts.Add(Names[i].Length > 0 ? Names[i] : ("bit" + i));
            return parts.Count == 0 ? "-" : string.Join(" ", parts);
        }
    }

    /// <summary>
    /// Turns one uncalibrated 12-bit stick axis into -1..1. The centre comes from the controller's factory
    /// calibration (or 2048) and is then fine-tuned to where the stick actually rests. The travel is fixed
    /// (factory, or a typical value) and a little short of the real edge, so full tilt is always reachable
    /// in both directions; a stray reading can't shrink one direction the way a learned range could.
    /// </summary>
    public sealed class AxisCalibration
    {
        /// <summary>Travel from centre used without factory data. Joy-Con 2 factory data shows about 1500-1600.</summary>
        public const int DefaultTravel = 1300;
        /// <summary>Full tilt is reported this far (of the factory travel) out, so every stick reaches it.</summary>
        const float ReachFactor = 0.9f;

        int reference = 2048, center = 2048, travelUp = DefaultTravel, travelDown = DefaultTravel;

        /// <summary>The centre in use (raw).</summary>
        public int Center { get { return center; } }
        /// <summary>The factory centre, or 2048 without factory data.</summary>
        public int Reference { get { return reference; } }
        public int TravelUp { get { return travelUp; } }
        public int TravelDown { get { return travelDown; } }

        /// <summary>Uses the factory centre and travel (raw units, travel each way).</summary>
        public void SetFactory(int factoryCenter, int up, int down, bool keepCenter)
        {
            reference = factoryCenter;
            if (!keepCenter) center = factoryCenter;
            travelUp = Math.Max(400, (int)(up * ReachFactor));
            travelDown = Math.Max(400, (int)(down * ReachFactor));
        }

        public void SetCenter(int c) { center = c; }

        /// <summary>Back to the factory (or default) centre until the resting position is measured again.</summary>
        public void Reset() { center = reference; }

        public float Normalize(int raw)
        {
            int d = raw - center;
            float v = d >= 0 ? (float)d / travelUp : (float)d / travelDown;
            return Math.Max(-1f, Math.Min(1f, v));
        }
    }

    public sealed class StickState
    {
        public readonly AxisCalibration CalX = new AxisCalibration(), CalY = new AxisCalibration();
        public int RawX = 2048, RawY = 2048;
        public float X, Y; // -1..1, +Y is up
        /// <summary>The factory calibration was read from the controller.</summary>
        public bool HasFactory { get; private set; }
        /// <summary>The resting position has been measured since connecting (or the last Recentre).</summary>
        public bool RestMeasured { get; private set; }
        /// <summary>Set when the resting position was first measured; taken (and cleared) by the controller for the log.</summary>
        public bool RestJustMeasured;
        /// <summary>Furthest raw values seen this connection, for diagnostics.</summary>
        public int MinX = 4095, MaxX, MinY = 4095, MaxY;

        // Resting position: the stick held within Jitter of one spot for StillReports reports in a row.
        const int Jitter = 16, StillReports = 60;
        /// <summary>How far the measured rest may be from the factory centre (or 2048 without one) to be trusted.</summary>
        const int FactoryRestRange = 220, DefaultRestRange = 350;
        /// <summary>After the first measurement, only small drift is corrected, so a gently held stick isn't taken for rest.</summary>
        const int DriftRange = 60;
        int anchorX, anchorY, still;
        long sumX, sumY;

        public void ResetCalibration()
        {
            CalX.Reset();
            CalY.Reset();
            RestMeasured = false;
            still = 0;
            MinX = MinY = 4095;
            MaxX = MaxY = 0;
        }

        /// <summary>Applies the 9-byte factory calibration block (centre, then two travel pairs); false if it doesn't look valid.</summary>
        public bool ApplyFactory(byte[] cal)
        {
            if (cal == null || cal.Length < 9) return false;
            int cx, cy, ax, ay, bx, by;
            Unpack(cal, 0, out cx, out cy);
            Unpack(cal, 3, out ax, out ay);
            Unpack(cal, 6, out bx, out by);
            if (cx < 1200 || cx > 2900 || cy < 1200 || cy > 2900) return false;
            foreach (int t in new[] { ax, ay, bx, by })
                if (t < 600 || t > 2200) return false;
            // Which travel pair is up/right and which down/left isn't documented, so the shorter of the two
            // is used both ways: full tilt is then reachable in every direction.
            CalX.SetFactory(cx, Math.Min(ax, bx), Math.Min(ax, bx), RestMeasured && Math.Abs(CalX.Center - cx) <= FactoryRestRange);
            CalY.SetFactory(cy, Math.Min(ay, by), Math.Min(ay, by), RestMeasured && Math.Abs(CalY.Center - cy) <= FactoryRestRange);
            HasFactory = true;
            return true;
        }

        public static void Unpack(byte[] d, int offset, out int x, out int y)
        {
            x = d[offset] | ((d[offset + 1] & 0x0F) << 8);
            y = (d[offset + 1] >> 4) | (d[offset + 2] << 4);
        }

        public void Update(byte[] d, int offset)
        {
            int rx, ry;
            Unpack(d, offset, out rx, out ry);
            RawX = rx;
            RawY = ry;
            // All zeros (or all ones) means the stick isn't reporting yet, e.g. a report from before setup.
            if ((rx == 0 && ry == 0) || (rx == 0xFFF && ry == 0xFFF))
            {
                X = Y = 0;
                still = 0;
                return;
            }
            TrackRest(rx, ry);
            if (rx < MinX) MinX = rx;
            if (rx > MaxX) MaxX = rx;
            if (ry < MinY) MinY = ry;
            if (ry > MaxY) MaxY = ry;
            X = CalX.Normalize(rx);
            Y = CalY.Normalize(ry);
        }

        void TrackRest(int rx, int ry)
        {
            if (still == 0 || Math.Abs(rx - anchorX) > Jitter || Math.Abs(ry - anchorY) > Jitter)
            {
                anchorX = rx; anchorY = ry;
                sumX = rx; sumY = ry;
                still = 1;
                return;
            }
            sumX += rx; sumY += ry;
            if (++still < StillReports) return;
            int mx = (int)(sumX / still), my = (int)(sumY / still);
            still = 0;
            // Always near the factory (or default) centre, and after the first time also near the current one,
            // so the centre can't creep away in small steps.
            int range = HasFactory ? FactoryRestRange : DefaultRestRange;
            bool ok = Math.Abs(mx - CalX.Reference) <= range && Math.Abs(my - CalY.Reference) <= range;
            if (RestMeasured) ok = ok && Math.Abs(mx - CalX.Center) <= DriftRange && Math.Abs(my - CalY.Center) <= DriftRange;
            if (!ok) return;
            CalX.SetCenter(mx);
            CalY.SetCenter(my);
            if (!RestMeasured) RestJustMeasured = true;
            RestMeasured = true;
        }

        /// <summary>One line for diagnostics: centre, where it came from, travel and the range seen.</summary>
        public string Describe()
        {
            string seen = MaxX == 0 ? "nothing seen yet" : string.Format("seen x {0}-{1}, y {2}-{3}", MinX, MaxX, MinY, MaxY);
            return string.Format("centre {0}, {1} ({2}{3}); travel ±{4}/{5}; {6}",
                CalX.Center, CalY.Center, HasFactory ? "factory" : "default", RestMeasured ? ", rest measured" : "",
                CalX.TravelUp, CalY.TravelUp, seen);
        }
    }

    public sealed class JoyCon : IDisposable
    {
        public static readonly Guid ServiceUuid = new Guid("ab7de9be-89fe-49ad-828f-118f09df7fd0");
        static readonly Guid InputUuid = new Guid("ab7de9be-89fe-49ad-828f-118f09df7fd2");
        static readonly Guid CommandUuid = new Guid("649d4ac9-8eb7-4e6c-af44-1ea54fe5f005");
        static readonly Guid ResponseUuid = new Guid("c765a961-d9d8-4d36-a20a-5315b111836a");

        // Per-model characteristics: the model-specific HID input report (used only to detect
        // the model), the combined rumble+command output, and the extended command response.
        static readonly Guid LeftHidUuid = new Guid("cc1bbbb5-7354-4d32-a716-a81cb241a32a");
        static readonly Guid RightHidUuid = new Guid("d5a9e01e-2ffc-4cca-b20c-8b67142bf442");
        static readonly Guid ProHidUuid = new Guid("7492866c-ec3e-4619-8258-32755ffcc0f8");
        static readonly Guid GcHidUuid = new Guid("8261cba1-9435-420c-84d6-f0c75a2c8e4d");
        static readonly Guid LeftCmdUuid = new Guid("ce49a830-dced-48ae-931e-c8cf88aadbea");
        static readonly Guid RightCmdUuid = new Guid("65a724b3-f1e7-4a61-8078-a342376b27ff");
        static readonly Guid ProCmdUuid = new Guid("3dacbc7e-6955-40b5-8eaf-6f9809e8b379");
        static readonly Guid GcCmdUuid = new Guid("af95885e-44b3-4a24-9cf0-483cc129469a");
        static readonly Guid LeftRespUuid = new Guid("63a3810f-aec7-474b-9010-3d52403cb996");
        static readonly Guid RightRespUuid = new Guid("640ca58e-0e88-410c-a7f3-426faf2b690b");
        static readonly Guid ProRespUuid = new Guid("506d9f7d-4278-4e95-a549-326ba77657e0");
        static readonly Guid GcRespUuid = new Guid("46f6ad29-cdaf-4569-a2fe-339020b94604");

        public readonly ulong Address;
        public ControllerKind Kind { get; private set; }
        public int PlayerLeds { get; private set; }
        public ushort ProductId { get; private set; }
        public short RssiAtDiscovery { get; private set; }
        public DateTime ConnectedAt { get; private set; }
        public bool FastConnectionRequested { get; private set; }
        /// <summary>"Send commands via" description, for diagnostics.</summary>
        public string CommandPath { get; private set; }

        bool requestFast, buzz;
        int commandsSent, commandFailures, responsesReceived;
        string lastResponse = "";

        BluetoothLEDevice device;
        GattSession session;
        GattDeviceService service;
        GattCharacteristic inputChar, plainCmdChar, prefixedCmdChar;
        int cmdPrefixLength;
        readonly List<GattCharacteristic> responseChars = new List<GattCharacteristic>();
        readonly Action<string> log;
        int disposed;

        readonly object stateLock = new object();
        public readonly StickState LeftStick = new StickState(), RightStick = new StickState();
        uint buttons;
        int mouseX = -1, mouseY = -1, mouseDX, mouseDY;
        int batteryMv, chargeState = -1, batteryCurrent = int.MinValue;
        // Battery voltage averaged over 10 s windows (newest last, up to 2 hours), to tell whether it is charging.
        readonly List<BatterySample> batteryHistory = new List<BatterySample>();
        long batterySum;
        int batteryCount;
        DateTime batteryWindowStart = DateTime.MinValue;
        BatterySample firstBattery;
        // Every charge-state value seen this connection, in the order they first appeared.
        readonly List<int> chargeStatesSeen = new List<int>();
        long reportCount, lastReportTicks;
        byte[] lastReport = new byte[0];
        readonly short[] accel = new short[3], gyro = new short[3];
        bool hasMotion;
        // Buttons and stick positions at the last real use, for turning off idle controllers.
        uint usedButtons;
        uint modeHeld;
        // Home and Capture: a press and a hold each do what Settings says (Btn.HomePress and so on).
        ModeKey homeKey, captureKey;
        /// <summary>Until when a pressed "Reset gyro aim" keeps re-syncing it (Stopwatch ticks).</summary>
        long recenterUntil;
        /// <summary>How long Home or Capture has to be held for its hold action instead of its press action.</summary>
        public const double HoldSeconds = 0.5;
        /// <summary>How long a press of "Reset gyro aim" pauses and re-syncs it.</summary>
        const double ResetPressSeconds = 0.3;
        // Every motion reading, so gyro aim uses all of them even when several arrive between output ticks.
        const int MotionRing = 64;
        readonly MotionSample[] motionRing = new MotionSample[MotionRing];
        long motionWritten, lastMotionTicks;
        double motionPeriod;
        // The controller's own clock (µs, in each report): how far apart readings really are, and how many
        // Bluetooth lost on the way. stampPeriod is one reading's interval by that clock (0 = not known yet).
        uint lastMotionStamp;
        bool hasMotionStamp;
        double stampPeriod;
        long motionMissed;
        /// <summary>A reading this far from the last one (s) is a new start, not a dropout to fill in.</summary>
        const double MaxFillSeconds = 0.1;
        float usedLX, usedLY, usedRX, usedRY;
        long lastUseTicks = System.Diagnostics.Stopwatch.GetTimestamp();
        /// <summary>How far a stick has to move (of its full range) to count as use rather than jitter.</summary>
        const float UseStickTravel = 0.2f;

        public event Action<JoyCon> Disconnected;
        public event Action<JoyCon> ReportReceived;
        /// <summary>Home or Capture asked to turn gyro aim on or off (raised once per press or hold, on the reader thread).</summary>
        public event Action<JoyCon> GyroAimToggle;

        JoyCon(ulong address, Action<string> log)
        {
            Address = address;
            this.log = log;
        }

        // The window asks for the name many times a second, so it's built once per kind (which can change while connecting).
        Tuple<ControllerKind, string> name;

        public string Name
        {
            get
            {
                var kind = Kind;
                var n = name;
                if (n != null && n.Item1 == kind) return n.Item2;
                string k = kind == ControllerKind.JoyConLeft ? "Joy-Con 2 (L)" :
                           kind == ControllerKind.JoyConRight ? "Joy-Con 2 (R)" :
                           kind == ControllerKind.Pro ? "Pro Controller 2" :
                           kind == ControllerKind.GameCube ? "GameCube Controller" : "Switch 2 controller";
                name = n = Tuple.Create(kind, k + " [" + FormatAddress(Address) + "]");
                return n.Item2;
            }
        }

        public bool IsLeft { get { return Kind == ControllerKind.JoyConLeft; } }
        public bool IsRight { get { return Kind == ControllerKind.JoyConRight; } }
        public bool IsJoyCon { get { return IsLeft || IsRight; } }

        public uint Buttons { get { lock (stateLock) return buttons; } }

        /// <summary>
        /// Buttons and both sticks as of the same report, under one lock. Reading them one by one while a
        /// report is being parsed could mix two reports (a stick's X from one and Y from the next).
        /// </summary>
        public void ReadInput(out uint buttonsNow, out float lx, out float ly, out float rx, out float ry)
        {
            lock (stateLock)
            {
                buttonsNow = buttons;
                lx = LeftStick.X; ly = LeftStick.Y;
                rx = RightStick.X; ry = RightStick.Y;
            }
        }
        public int BatteryMillivolts { get { lock (stateLock) return batteryMv; } }
        public long ReportCount { get { return Interlocked.Read(ref reportCount); } }

        public byte[] LastReport { get { lock (stateLock) return (byte[])lastReport.Clone(); } }

        /// <summary>
        /// Raw charge-state byte (0x21 of the input report), -1 if not reported. Changes when USB power is
        /// connected; reported to settle on 0x34 while charging and 0x20 when full (not yet confirmed here).
        /// </summary>
        public int ChargeState { get { lock (stateLock) return chargeState; } }

        /// <summary>
        /// Raw signed value at 0x22-0x23, thought to be battery current (units and sign unconfirmed);
        /// int.MinValue if not reported.
        /// </summary>
        public int BatteryCurrentRaw { get { lock (stateLock) return batteryCurrent; } }

        /// <summary>10-second averages of the battery voltage this connection, oldest first.</summary>
        public List<BatterySample> BatteryHistory { get { lock (stateLock) return new List<BatterySample>(batteryHistory); } }

        /// <summary>Every charge-state byte value seen this connection, in the order they first appeared.</summary>
        public List<int> ChargeStatesSeen { get { lock (stateLock) return new List<int>(chargeStatesSeen); } }

        /// <summary>The first 10-second battery average this connection (Mv 0 until there is one).</summary>
        public BatterySample FirstBattery { get { lock (stateLock) return firstBattery; } }

        /// <summary>The latest 10-second battery average (Mv 0 until there is one).</summary>
        public BatterySample LatestBattery { get { lock (stateLock) return batteryHistory.Count > 0 ? batteryHistory[batteryHistory.Count - 1] : default(BatterySample); } }

        /// <summary>The last battery reading from an earlier connection (Mv 0 if there was none).</summary>
        public BatterySample PreviousBattery { get; set; }
        public int MouseRawX { get { lock (stateLock) return mouseX; } }
        public int MouseRawY { get { lock (stateLock) return mouseY; } }
        public int CommandsSent { get { return Volatile.Read(ref commandsSent); } }
        public int CommandFailures { get { return Volatile.Read(ref commandFailures); } }
        public int ResponsesReceived { get { return Volatile.Read(ref responsesReceived); } }
        public string LastResponse { get { lock (stateLock) return lastResponse; } }

        /// <summary>Seconds since the last input report, or -1 if none has arrived yet.</summary>
        public double SecondsSinceLastReport
        {
            get
            {
                long t = Interlocked.Read(ref lastReportTicks);
                return t == 0 ? -1 : (System.Diagnostics.Stopwatch.GetTimestamp() - t) / (double)System.Diagnostics.Stopwatch.Frequency;
            }
        }

        /// <summary>Seconds since a button or stick was last used, or since the controller connected.</summary>
        public double SecondsSinceUse
        {
            get { return (System.Diagnostics.Stopwatch.GetTimestamp() - Interlocked.Read(ref lastUseTicks)) / (double)System.Diagnostics.Stopwatch.Frequency; }
        }

        /// <summary>Records use that the input report alone doesn't show, such as the optical sensor moving the mouse.</summary>
        public void MarkUsed()
        {
            Interlocked.Exchange(ref lastUseTicks, System.Diagnostics.Stopwatch.GetTimestamp());
        }

        /// <summary>Accelerometer in g and gyro in degrees/s; false if the controller sends no motion data.</summary>
        public bool GetMotion(float[] accelG, float[] gyroDps)
        {
            lock (stateLock)
            {
                for (int i = 0; i < 3; i++)
                {
                    accelG[i] = accel[i] * (8f / 32767f);
                    gyroDps[i] = gyro[i] * (2000f / 32767f);
                }
                return hasMotion;
            }
        }

        /// <summary>
        /// True while gyro aim should pause and re-sync: a "Reset gyro aim" hold is going on (until it is
        /// let go), or one was just pressed.
        /// </summary>
        public bool RecenterHeld
        {
            get
            {
                lock (stateLock)
                    return (homeKey.HoldFired && Btn.HomeHold == ModeAction.GyroReset) ||
                           (captureKey.HoldFired && Btn.CaptureHold == ModeAction.GyroReset) ||
                           System.Diagnostics.Stopwatch.GetTimestamp() < recenterUntil;
            }
        }

        /// <summary>
        /// Copies the motion readings that arrived since <paramref name="cursor"/> (oldest first) and moves the
        /// cursor past them. A cursor below 0 starts from now. period = seconds between readings (by the
        /// controller's clock when it has one, else the average arrival gap).
        /// </summary>
        public int ReadMotion(ref long cursor, MotionSample[] into, out double period)
        {
            lock (stateLock)
            {
                period = stampPeriod > 0 ? stampPeriod : motionPeriod > 0 ? motionPeriod : 0.008;
                if (cursor < 0 || cursor > motionWritten)
                {
                    cursor = motionWritten;
                    return 0;
                }
                long from = Math.Max(cursor, motionWritten - Math.Min(MotionRing, into.Length));
                int n = (int)(motionWritten - from);
                for (int i = 0; i < n; i++) into[i] = motionRing[(int)((from + i) % MotionRing)];
                cursor = motionWritten;
                return n;
            }
        }

        /// <summary>For the gyro debug log: the last report's length and its bytes from 0x28 on, in hex.</summary>
        public string DebugReportInfo()
        {
            byte[] d;
            long missed;
            lock (stateLock) { d = lastReport; missed = motionMissed; }
            var sb = new System.Text.StringBuilder("motion retries " + motionRetries + ", readings lost in transit " + missed + ", report " + d.Length + " bytes, from 0x28:");
            for (int i = 0x28; i < d.Length && i < 0x48; i++) sb.Append(' ').Append(d[i].ToString("X2"));
            return sb.ToString();
        }

        /// <summary>Raw motion values (Joy-Con 2 units); false if the controller sends none.</summary>
        public bool GetMotionRaw(short[] accelOut, short[] gyroOut)
        {
            lock (stateLock)
            {
                for (int i = 0; i < 3; i++) { accelOut[i] = accel[i]; gyroOut[i] = gyro[i]; }
                return hasMotion;
            }
        }

        public string ConnectionStatusText
        {
            get
            {
                try { return IsDemo ? "Simulated" : device == null ? "-" : device.ConnectionStatus.ToString(); }
                catch (Exception) { return "?"; }
            }
        }

        /// <summary>Current BLE connection interval in ms, or -1 if Windows can't report it (needs Windows 11).</summary>
        public double ConnectionIntervalMs
        {
            get
            {
                try { return ReadConnectionInterval(); }
                catch (Exception) { return -1; }
            }
        }

        double ReadConnectionInterval()
        {
            var p = device.GetConnectionParameters();
            return p.ConnectionInterval * 1.25;
        }

        /// <summary>True while input is held at rest because reports stopped arriving.</summary>
        public bool InputStalled { get { lock (stateLock) return stalled; } }
        bool stalled;

        /// <summary>
        /// Releases every button, centres the sticks and stops gyro movement when no report has arrived
        /// for a while. Without this a link that stalls without disconnecting would leave a key, button
        /// or stick held (or a gyro turning) until the controller is reported lost. The next report
        /// restores the real state.
        /// </summary>
        public void ReleaseIfStale(double seconds)
        {
            double age = SecondsSinceLastReport;
            if (age < seconds) return;
            lock (stateLock)
            {
                // Checked again under the lock: a report may have arrived meanwhile.
                if (stalled || SecondsSinceLastReport < seconds) return;
                stalled = true;
                buttons = 0;
                LeftStick.X = LeftStick.Y = RightStick.X = RightStick.Y = 0;
                mouseDX = mouseDY = 0;
                for (int i = 0; i < 3; i++) gyro[i] = 0;
            }
            log("  No input from " + Name + " for " + age.ToString("0.0") + " s: released its buttons and sticks until it responds again.");
        }

        public void ResetCalibration()
        {
            lock (stateLock)
            {
                LeftStick.ResetCalibration();
                RightStick.ResetCalibration();
            }
        }

        /// <summary>Plays a short vibration so you can tell which controller is which.</summary>
        public Task IdentifyAsync()
        {
            return SendCommandAsync(new byte[] { 0x0A, 0x91, 0x01, 0x02, 0x00, 0x04, 0x00, 0x00, 0x03, 0x00, 0x00, 0x00 });
        }

        /// <summary>
        /// Feedback buzzes: one per button preset number (1 to 4), two for gyro aim on, one for off,
        /// three for a gyro aim reset.
        /// </summary>
        public void Buzz(int count)
        {
            BuzzAsync(count).ContinueWith(t => { var ignored = t.Exception; }, TaskContinuationOptions.OnlyOnFaulted);
        }

        async Task BuzzAsync(int count)
        {
            for (int i = 0; i < count; i++)
            {
                if (i > 0) await Task.Delay(180);
                await IdentifyAsync();
            }
        }

        /// <summary>Returns and clears the optical sensor movement accumulated since the last call.</summary>
        public void TakeMouseDelta(out int dx, out int dy)
        {
            lock (stateLock)
            {
                dx = mouseDX; dy = mouseDY;
                mouseDX = 0; mouseDY = 0;
            }
        }

        public static string FormatAddress(ulong a)
        {
            return string.Format("{0:X2}:{1:X2}:{2:X2}:{3:X2}:{4:X2}:{5:X2}",
                (a >> 40) & 0xFF, (a >> 32) & 0xFF, (a >> 24) & 0xFF, (a >> 16) & 0xFF, (a >> 8) & 0xFF, a & 0xFF);
        }

        public static ControllerKind KindFromProductId(ushort pid)
        {
            switch (pid)
            {
                case 0x2066: return ControllerKind.JoyConRight;
                case 0x2067: return ControllerKind.JoyConLeft;
                case 0x2069: return ControllerKind.Pro;
                case 0x2073: return ControllerKind.GameCube;
                default: return ControllerKind.Unknown;
            }
        }

        public static async Task<JoyCon> ConnectAsync(ulong address, ushort productId, short rssi, int playerLeds,
            bool requestFastConnection, bool buzzOnConnect, Action<string> log)
        {
            var jc = new JoyCon(address, log);
            jc.Kind = KindFromProductId(productId);
            jc.ProductId = productId;
            jc.RssiAtDiscovery = rssi;
            jc.PlayerLeds = playerLeds;
            jc.requestFast = requestFastConnection;
            jc.buzz = buzzOnConnect;
            try
            {
                await jc.OpenAsync();
                jc.ConnectedAt = DateTime.Now;
                return jc;
            }
            catch
            {
                jc.Dispose();
                throw;
            }
        }

        async Task OpenAsync()
        {
            device = await BluetoothLEDevice.FromBluetoothAddressAsync(Address);
            if (device == null) throw new Exception("Windows could not open the device.");
            device.ConnectionStatusChanged += OnConnectionStatusChanged;

            try
            {
                session = await GattSession.FromDeviceIdAsync(device.BluetoothDeviceId);
                session.MaintainConnection = true;
            }
            catch (Exception) { session = null; }

            service = null;
            for (int attempt = 1; attempt <= 6 && service == null; attempt++)
            {
                var sr = await device.GetGattServicesForUuidAsync(ServiceUuid, BluetoothCacheMode.Uncached);
                if (sr.Status == GattCommunicationStatus.Success && sr.Services.Count > 0) service = sr.Services[0];
                else await Task.Delay(500);
            }
            if (service == null) throw new Exception("Nintendo GATT service not found (is this a Switch 2 controller?).");

            GattCharacteristicsResult cr = null;
            for (int attempt = 1; attempt <= 4; attempt++)
            {
                cr = await service.GetCharacteristicsAsync(BluetoothCacheMode.Uncached);
                if (cr.Status == GattCommunicationStatus.Success) break;
                await Task.Delay(300);
            }
            if (cr == null || cr.Status != GattCommunicationStatus.Success)
                throw new Exception("Could not read GATT characteristics: " + (cr == null ? "?" : cr.Status.ToString()));

            var byUuid = new Dictionary<Guid, GattCharacteristic>();
            foreach (var c in cr.Characteristics) byUuid[c.Uuid] = c;

            // The model-specific HID characteristic tells us which controller this is.
            if (byUuid.ContainsKey(LeftHidUuid)) Kind = ControllerKind.JoyConLeft;
            else if (byUuid.ContainsKey(RightHidUuid)) Kind = ControllerKind.JoyConRight;
            else if (byUuid.ContainsKey(ProHidUuid)) Kind = ControllerKind.Pro;
            else if (byUuid.ContainsKey(GcHidUuid)) Kind = ControllerKind.GameCube;

            if (!byUuid.TryGetValue(InputUuid, out inputChar)) throw new Exception("Input report characteristic not found.");
            byUuid.TryGetValue(CommandUuid, out plainCmdChar);

            Guid cmdUuid = Guid.Empty, respUuid = Guid.Empty;
            switch (Kind)
            {
                case ControllerKind.JoyConLeft: cmdUuid = LeftCmdUuid; respUuid = LeftRespUuid; cmdPrefixLength = 17; break;
                case ControllerKind.JoyConRight: cmdUuid = RightCmdUuid; respUuid = RightRespUuid; cmdPrefixLength = 17; break;
                case ControllerKind.Pro: cmdUuid = ProCmdUuid; respUuid = ProRespUuid; cmdPrefixLength = 33; break;
                case ControllerKind.GameCube: cmdUuid = GcCmdUuid; respUuid = GcRespUuid; cmdPrefixLength = 13; break;
            }
            if (cmdUuid != Guid.Empty) byUuid.TryGetValue(cmdUuid, out prefixedCmdChar);
            if (prefixedCmdChar == null && plainCmdChar == null) throw new Exception("Command characteristic not found.");

            // Ask for a short connection interval; Windows' default (~60 ms) limits input to ~16 Hz.
            if (requestFast)
            {
                try
                {
                    RequestFastConnection();
                    FastConnectionRequested = true;
                }
                catch (Exception ex)
                {
                    log("  Windows refused the fast connection request (needs Windows 11 22H2+): " + ex.Message);
                }
            }
            CommandPath = prefixedCmdChar != null ? "model-specific channel (" + cmdPrefixLength + "-byte prefix)" : "basic command channel";

            // Command responses are not used, but the official init enables them.
            foreach (Guid u in new[] { ResponseUuid, respUuid })
            {
                GattCharacteristic rc;
                if (u == Guid.Empty || !byUuid.TryGetValue(u, out rc)) continue;
                try
                {
                    rc.ValueChanged += OnResponse;
                    await rc.WriteClientCharacteristicConfigurationDescriptorAsync(GattClientCharacteristicConfigurationDescriptorValue.Notify);
                    responseChars.Add(rc);
                }
                catch (Exception) { }
            }

            inputChar.ValueChanged += OnInput;
            var st = await inputChar.WriteClientCharacteristicConfigurationDescriptorAsync(GattClientCharacteristicConfigurationDescriptorValue.Notify);
            if (st != GattCommunicationStatus.Success) throw new Exception("Could not enable input notifications: " + st);

            await SendInitAsync();
            // From here on, missing motion data means the controller missed the command that turns its sensors on.
            Interlocked.Exchange(ref motionCheckTicks, System.Diagnostics.Stopwatch.GetTimestamp() + System.Diagnostics.Stopwatch.Frequency);
            // In the background: the sticks work with default values until it arrives.
            var calRead = ReadStickCalibrationAsync().ContinueWith(t => { var ignored = t.Exception; }, TaskContinuationOptions.OnlyOnFaulted);
        }

        // Factory stick calibration in the controller's flash: 9 bytes each, a 12-bit pair for the centre and
        // two for the travel. "Primary" is the left stick, "secondary" the right one (memory_layout.md).
        const uint PrimaryStickCal = 0x130A8, SecondaryStickCal = 0x130E8;

        async Task ReadStickCalibrationAsync()
        {
            byte[] primary = await ReadFlashAsync(PrimaryStickCal, 9);
            byte[] secondary = await ReadFlashAsync(SecondaryStickCal, 9);
            var lines = new List<string>();
            lock (stateLock)
            {
                if (!IsRight)
                    lines.Add(ApplyCal("Left stick", LeftStick, primary, PrimaryStickCal, null, 0));
                if (!IsLeft)
                {
                    // A right Joy-Con has one stick; which block holds it isn't documented, so try both.
                    if (IsRight) lines.Add(ApplyCal("Right stick", RightStick, secondary, SecondaryStickCal, primary, PrimaryStickCal));
                    else lines.Add(ApplyCal("Right stick", RightStick, secondary, SecondaryStickCal, null, 0));
                }
            }
            foreach (var l in lines) log("  " + Name + ": " + l);
        }

        string ApplyCal(string what, StickState s, byte[] cal, uint at, byte[] fallback, uint fallbackAt)
        {
            if (s.ApplyFactory(cal)) return what + " factory calibration (0x" + at.ToString("X") + "): " + s.Describe() + ".";
            if (fallback != null && s.ApplyFactory(fallback)) return what + " factory calibration (0x" + fallbackAt.ToString("X") + "): " + s.Describe() + ".";
            return what + ": no factory calibration found" + (cal == null ? " (no reply)" : " (" + BitConverter.ToString(cal).Replace("-", " ") + ")") +
                ", using defaults: " + s.Describe() + ".";
        }

        /// <summary>Reads controller flash memory (up to 0x4F bytes over Bluetooth); null if there was no valid reply.</summary>
        async Task<byte[]> ReadFlashAsync(uint address, int length)
        {
            var data = new byte[8];
            data[0] = (byte)length;
            data[1] = 0x7E;
            for (int i = 0; i < 4; i++) data[4 + i] = (byte)(address >> (8 * i));
            // Twice: a late reply to the read sent during setup can be taken for this one.
            for (int attempt = 0; attempt < 2; attempt++)
            {
                byte[] reply = await RequestAsync(0x02, 0x04, data, 1000);
                if (reply == null || reply.Length < 8 + length) continue;
                uint got = (uint)(reply[4] | (reply[5] << 8) | (reply[6] << 16) | (reply[7] << 24));
                if (got != address) continue;
                var result = new byte[length];
                Array.Copy(reply, 8, result, 0, length);
                return result;
            }
            return null;
        }

        // Motion watchdog: commands are sent without acknowledgement, so the one that turns the motion sensors on
        // is sometimes lost, and then the controller sends no motion data (no gyro aim) for the whole connection.
        long motionCheckTicks;
        int motionRetries;
        const int MaxMotionRetries = 5;

        byte FeatureMask { get { return Kind == ControllerKind.Pro ? (byte)0x2F : Kind == ControllerKind.GameCube ? (byte)0x27 : (byte)0x37; } }

        /// <summary>Called for every report: if motion data has been missing for a while, sends the sensor commands again.</summary>
        void CheckMotion(long nowTicks, bool motionNow)
        {
            long due = Interlocked.Read(ref motionCheckTicks);
            if (due == 0 || IsDemo) return;
            long freq = System.Diagnostics.Stopwatch.Frequency;
            if (motionNow)
            {
                // Working: check again only if it stops for a second.
                if (motionRetries > 0)
                {
                    log("  " + Name + ": motion sensors are on now (after " + motionRetries + (motionRetries == 1 ? " retry)." : " retries)."));
                    motionRetries = 0;
                }
                Interlocked.Exchange(ref motionCheckTicks, nowTicks + freq);
                return;
            }
            if (nowTicks < due) return;
            if (motionRetries >= MaxMotionRetries)
            {
                if (motionRetries == MaxMotionRetries)
                {
                    motionRetries++;
                    log("  " + Name + ": still no motion data after " + MaxMotionRetries + " tries, so gyro aim can't work. Turning the controller off and on again usually fixes it.");
                }
                Interlocked.Exchange(ref motionCheckTicks, nowTicks + 10 * freq);
                return;
            }
            motionRetries++;
            Interlocked.Exchange(ref motionCheckTicks, nowTicks + 2 * freq);
            if (motionRetries == 1) log("  " + Name + ": no motion data; asking it again to turn its motion sensors on.");
            var _ = ResendFeaturesAsync();
        }

        async Task ResendFeaturesAsync()
        {
            try
            {
                byte m = FeatureMask;
                await SendCommandAsync(new byte[] { 0x0C, 0x91, 0x01, 0x02, 0x00, 0x04, 0x00, 0x00, m, 0x00, 0x00, 0x00 });
                await Task.Delay(80);
                await SendCommandAsync(new byte[] { 0x0C, 0x91, 0x01, 0x04, 0x00, 0x04, 0x00, 0x00, m, 0x00, 0x00, 0x00 });
            }
            catch (Exception) { }
        }

        /// <summary>
        /// The fast-connection request has to stay alive: disposing it (or the garbage collector releasing
        /// it) hands the link back to Windows' default 30-60 ms interval.
        /// </summary>
        BluetoothLEPreferredConnectionParametersRequest fastRequest;
        int fastRetries;
        long lastIntervalLogTicks;
        double lastLoggedInterval;

        void RequestFastConnection()
        {
            var old = fastRequest;
            fastRequest = device.RequestPreferredConnectionParameters(BluetoothLEPreferredConnectionParameters.ThroughputOptimized);
            if (old != null) try { old.Dispose(); } catch (Exception) { }
            if (fastRequest.Status != BluetoothLEPreferredConnectionParametersRequestStatus.Success)
                log("  Windows didn't accept the fast connection request: " + fastRequest.Status + ".");
            device.ConnectionParametersChanged -= OnConnectionParametersChanged;
            device.ConnectionParametersChanged += OnConnectionParametersChanged;
        }

        /// <summary>Logs interval changes, and asks again (a few times) if Windows or the controller slowed the link down.</summary>
        void OnConnectionParametersChanged(BluetoothLEDevice sender, object args)
        {
            if (Volatile.Read(ref disposed) != 0) return;
            double ms;
            try { ms = sender.GetConnectionParameters().ConnectionInterval * 1.25; }
            catch (Exception) { return; }
            long now = System.Diagnostics.Stopwatch.GetTimestamp();
            if (ms != lastLoggedInterval && now - lastIntervalLogTicks > System.Diagnostics.Stopwatch.Frequency)
            {
                lastIntervalLogTicks = now;
                lastLoggedInterval = ms;
                log("  " + Name + ": Bluetooth connection interval is now " + ms.ToString("0.##") + " ms.");
            }
            if (ms > 15 && requestFast && fastRetries < 3)
            {
                fastRetries++;
                try { RequestFastConnection(); } catch (Exception) { }
            }
        }

        async Task SendInitAsync()
        {
            byte featureMask = FeatureMask;
            var cmds = new List<byte[]>
            {
                new byte[] { 0x07, 0x91, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00 },
                new byte[] { 0x02, 0x91, 0x01, 0x04, 0x00, 0x08, 0x00, 0x00, 0x40, 0x7E, 0x00, 0x00, 0x00, 0x30, 0x01, 0x00 },
                new byte[] { 0x10, 0x91, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00 },
                new byte[] { 0x16, 0x91, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00 },
                // Short "connected" buzz (vibration sample 3).
                new byte[] { 0x0A, 0x91, 0x01, 0x02, 0x00, 0x04, 0x00, 0x00, 0x03, 0x00, 0x00, 0x00 },
                PlayerLedCommand(PlayerLeds),
                // Feature select + enable: buttons, sticks, IMU, mouse (Joy-Con), rumble.
                new byte[] { 0x0C, 0x91, 0x01, 0x02, 0x00, 0x04, 0x00, 0x00, featureMask, 0x00, 0x00, 0x00 },
                new byte[] { 0x0C, 0x91, 0x01, 0x04, 0x00, 0x04, 0x00, 0x00, featureMask, 0x00, 0x00, 0x00 },
            };
            if (!buzz) cmds.RemoveAt(4);
            foreach (byte[] c in cmds)
            {
                await SendCommandAsync(c);
                await Task.Delay(80);
            }
        }

        static byte[] PlayerLedCommand(int ledPattern)
        {
            return new byte[] { 0x09, 0x91, 0x01, 0x07, 0x00, 0x08, 0x00, 0x00, (byte)ledPattern, 0, 0, 0, 0, 0, 0, 0 };
        }

        public Task SetPlayerLedsAsync(int ledPattern)
        {
            PlayerLeds = ledPattern;
            return SendCommandAsync(PlayerLedCommand(ledPattern));
        }

        /// <summary>
        /// Asks the controller to power off, then waits up to 3 s for the link to drop; true if it did.
        /// Command 0x06/0x02 is what the console sends wired controllers when it goes to sleep. It isn't
        /// confirmed over Bluetooth, so callers close the connection either way.
        /// </summary>
        public async Task<bool> PowerOffAsync()
        {
            if (IsDemo) return false;
            await SendCommandAsync(new byte[] { 0x06, 0x91, 0x01, 0x02, 0x00, 0x0C, 0x00, 0x00, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 });
            for (int i = 0; i < 30; i++)
            {
                await Task.Delay(100);
                if (ConnectionStatusText == "Disconnected") return true;
            }
            return false;
        }

        async Task SendCommandAsync(byte[] cmd)
        {
            if (IsDemo) return;
            byte[] packet;
            GattCharacteristic target;
            if (prefixedCmdChar != null)
            {
                // Report byte + neutral rumble data, then the command.
                packet = new byte[cmdPrefixLength + cmd.Length];
                Array.Copy(cmd, 0, packet, cmdPrefixLength, cmd.Length);
                target = prefixedCmdChar;
            }
            else
            {
                packet = cmd;
                target = plainCmdChar;
            }
            Interlocked.Increment(ref commandsSent);
            try
            {
                var st = await target.WriteValueAsync(packet.ToBuffer(), GattWriteOption.WriteWithoutResponse);
                if (st != GattCommunicationStatus.Success)
                {
                    Interlocked.Increment(ref commandFailures);
                    log("  command 0x" + cmd[0].ToString("X2") + " was not delivered: " + st);
                }
            }
            catch (Exception ex)
            {
                Interlocked.Increment(ref commandFailures);
                log("  command 0x" + cmd[0].ToString("X2") + " failed: " + ex.Message);
            }
        }

        void OnResponse(GattCharacteristic sender, GattValueChangedEventArgs args)
        {
            byte[] d = args.CharacteristicValue.ToBytes();
            Interlocked.Increment(ref responsesReceived);
            lock (stateLock) lastResponse = BitConverter.ToString(d, 0, Math.Min(d.Length, 24)).Replace("-", " ");

            // Hand the reply to a RequestAsync call waiting for it. The basic response channel puts the
            // 8-byte header at 0; the model-specific one puts 15 unknown bytes before it.
            var waiter = replyWaiter;
            if (waiter == null) return;
            foreach (int o in ResponseHeaderOffsets)
            {
                if (d.Length < o + 8 || d[o] != replyCommand || d[o + 1] != 0x01 || d[o + 3] != replySubcommand) continue;
                var payload = new byte[d.Length - o - 8];
                Array.Copy(d, o + 8, payload, 0, payload.Length);
                waiter.TrySetResult(payload);
                return;
            }
        }

        static readonly int[] ResponseHeaderOffsets = { 0, 0x0F };

        // ---- Commands that wait for a reply ----

        readonly SemaphoreSlim requestGate = new SemaphoreSlim(1, 1);
        volatile TaskCompletionSource<byte[]> replyWaiter;
        volatile byte replyCommand, replySubcommand;

        /// <summary>
        /// Sends a command (header byte 5 = payload length) and returns the reply's payload, or null if no
        /// reply arrived in time. One request at a time.
        /// </summary>
        async Task<byte[]> RequestAsync(byte command, byte subcommand, byte[] data, int timeoutMs = 2000)
        {
            var cmd = new byte[8 + data.Length];
            cmd[0] = command; cmd[1] = 0x91; cmd[2] = 0x01; cmd[3] = subcommand; cmd[5] = (byte)data.Length;
            Array.Copy(data, 0, cmd, 8, data.Length);
            await requestGate.WaitAsync();
            try
            {
                var waiter = new TaskCompletionSource<byte[]>(TaskCreationOptions.RunContinuationsAsynchronously);
                replyCommand = command;
                replySubcommand = subcommand;
                replyWaiter = waiter;
                await SendCommandAsync(cmd);
                var done = await Task.WhenAny(waiter.Task, Task.Delay(timeoutMs));
                replyWaiter = null;
                return done == waiter.Task ? waiter.Task.Result : null;
            }
            finally { requestGate.Release(); }
        }

        // ---- Pairing ----
        //
        // Switch 2 controllers reconnect on their own (a button press wakes them) only to a host they were
        // paired with, using Nintendo's commands instead of standard Bluetooth pairing. This runs the same
        // steps the console does, with this PC's Bluetooth address.

        /// <summary>Pairs the controller with the given host address. Logs each step; returns true if every step was acknowledged.</summary>
        public async Task<bool> PairWithHostAsync(ulong host)
        {
            if (IsDemo) { log("Demo mode: pairing does nothing, because the controller is simulated."); return false; }
            byte[] addr = AddressBytesReversed(host);
            log("Pairing " + Name + " with this PC (" + FormatAddress(host) + ")...");

            // 1. Host address list. The console sends two; this PC has one, so it is sent twice.
            var data = new byte[2 + 12];
            data[1] = 2;
            Array.Copy(addr, 0, data, 2, 6);
            Array.Copy(addr, 0, data, 8, 6);
            if (await PairStep("send host address", 0x15, 0x01, data) == null) return false;

            // 2. Key halves: LTK = A1 xor B1.
            byte[] a1 = RandomBytes(16);
            var reply = await PairStep("exchange key", 0x15, 0x04, Prefix0(a1));
            if (reply == null) return false;
            if (reply.Length < 17) { log("  Pairing stopped: the key reply was too short (" + reply.Length + " bytes)."); return false; }
            var ltk = new byte[16];
            for (int i = 0; i < 16; i++) ltk[i] = (byte)(a1[i] ^ reply[1 + i]);

            // 3. Challenge: confirms both sides hold the same key. A mismatch is logged, not fatal,
            // because the documented check hasn't been confirmed on real hardware.
            byte[] a2 = RandomBytes(16);
            reply = await PairStep("confirm key", 0x15, 0x02, Prefix0(a2));
            if (reply == null) return false;
            if (reply.Length >= 17)
            {
                var b2 = new byte[16];
                Array.Copy(reply, 1, b2, 0, 16);
                log("  Key check: " + (ChallengeMatches(ltk, a2, b2) ? "the controller holds the same key." : "the controller's answer didn't match the documented formula (continuing anyway)."));
            }

            // 4. Save.
            if (await PairStep("save pairing", 0x15, 0x03, new byte[1]) == null) return false;

            // 5. Joy-Con 2: the console also writes the address and key directly, then stores them.
            // (The key is sent byte-reversed; this matches the documented example.)
            if (IsJoyCon)
            {
                var direct = new byte[22];
                Array.Copy(addr, 0, direct, 0, 6);
                for (int i = 0; i < 16; i++) direct[6 + i] = ltk[15 - i];
                if (await PairStep("write pairing info", 0x03, 0x07, direct) == null) return false;
                if (await PairStep("store pairing info", 0x03, 0x09, new byte[0]) == null) return false;
            }
            log("Paired " + Name + " with this PC. From now on, pressing any button reconnects it; the sync button isn't needed.");
            return true;
        }

        /// <summary>Clears every pairing stored on the controller (consoles included).</summary>
        public async Task<bool> ClearPairingAsync()
        {
            if (IsDemo) { log("Demo mode: unpairing does nothing, because the controller is simulated."); return false; }
            bool ok = await PairStep("clear pairings", 0x03, 0x08, new byte[0]) != null;
            if (ok) log("Cleared the pairings stored on " + Name + ". It needs its sync button to reconnect from now on.");
            return ok;
        }

        async Task<byte[]> PairStep(string what, byte command, byte subcommand, byte[] data)
        {
            byte[] reply = await RequestAsync(command, subcommand, data);
            log("  " + what + " (0x" + command.ToString("X2") + "/0x" + subcommand.ToString("X2") + "): " +
                (reply == null ? "no reply" : "acknowledged" + (reply.Length > 0 ? ", " + reply.Length + " bytes back" : "")));
            if (reply == null) log("  Stopped here. Nothing was saved unless an earlier save step was acknowledged.");
            return reply;
        }

        static byte[] AddressBytesReversed(ulong a)
        {
            var b = new byte[6];
            for (int i = 0; i < 6; i++) b[i] = (byte)(a >> (8 * i));
            return b;
        }

        static byte[] Prefix0(byte[] v)
        {
            var b = new byte[v.Length + 1];
            Array.Copy(v, 0, b, 1, v.Length);
            return b;
        }

        static byte[] RandomBytes(int n)
        {
            var b = new byte[n];
            using (var rng = new System.Security.Cryptography.RNGCryptoServiceProvider()) rng.GetBytes(b);
            return b;
        }

        /// <summary>B2 should be AES-128-ECB of A2 under the LTK, with the documented byte reversals. Tries both output orders.</summary>
        static bool ChallengeMatches(byte[] ltk, byte[] a2, byte[] b2)
        {
            var key = (byte[])ltk.Clone(); Array.Reverse(key);
            var plain = (byte[])a2.Clone(); Array.Reverse(plain);
            byte[] enc;
            using (var aes = System.Security.Cryptography.Aes.Create())
            {
                aes.Mode = System.Security.Cryptography.CipherMode.ECB;
                aes.Padding = System.Security.Cryptography.PaddingMode.None;
                aes.Key = key;
                using (var e = aes.CreateEncryptor()) enc = e.TransformFinalBlock(plain, 0, 16);
            }
            var encRev = (byte[])enc.Clone(); Array.Reverse(encRev);
            return SameBytes(enc, b2) || SameBytes(encRev, b2);
        }

        static bool SameBytes(byte[] a, byte[] b)
        {
            if (a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
            return true;
        }

        void OnInput(GattCharacteristic sender, GattValueChangedEventArgs args)
        {
            // Reports arrive on Windows thread-pool threads at normal priority, so a game keeping every core
            // busy could hold a report back before the output thread even hears of it. Each thread that
            // delivers them is raised once (they only ever run this app's own work).
            if (!readerBoosted)
            {
                readerBoosted = true;
                try { SetThreadPriority(GetCurrentThread(), ThreadPriorityHighest); } catch (Exception) { }
            }
            ProcessReport(args.CharacteristicValue.ToBytes());
        }

        [ThreadStatic] static bool readerBoosted;
        const int ThreadPriorityHighest = 2;
        [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern IntPtr GetCurrentThread();
        [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool SetThreadPriority(IntPtr thread, int priority);

        /// <summary>A simulated controller for --demo mode; feed it reports with ProcessReport.</summary>
        public static JoyCon CreateDemo(ControllerKind kind, ulong address, Action<string> log)
        {
            var jc = new JoyCon(address, log);
            jc.Kind = kind;
            jc.IsDemo = true;
            jc.ProductId = kind == ControllerKind.JoyConLeft ? (ushort)0x2067 : (ushort)0x2066;
            jc.RssiAtDiscovery = -55;
            jc.ConnectedAt = DateTime.Now;
            jc.CommandPath = "none (simulated controller)";
            jc.PlayerLeds = 1;
            return jc;
        }

        public bool IsDemo { get; private set; }

        public void ProcessReport(byte[] d)
        {
            if (d.Length < 0x10) return;
            bool newChargeState = false, gyroToggle = false, motionNow = false;
            string restNote = null;
            int buzz = 0;
            long reportTicks = System.Diagnostics.Stopwatch.GetTimestamp();
            int stateNow, mvNow;
            lock (stateLock)
            {
                stalled = false;
                lastReport = d;
                buttons = (uint)(d[4] | (d[5] << 8) | (d[6] << 16) | (d[7] << 24));
                // Home and Capture: a short press does the press action when let go, a hold (half a second)
                // the hold action as soon as it's reached. Without a hold action, the press acts at once.
                long nowTicks = System.Diagnostics.Stopwatch.GetTimestamp();
                uint mode = buttons & Btn.ModeButtons, pressed = mode & ~modeHeld, released = modeHeld & ~mode;
                modeHeld = mode;
                ModeButton(ref homeKey, Btn.Home, mode, pressed, released, Btn.HomePress, Btn.HomeHold, nowTicks, ref buzz, ref gyroToggle);
                ModeButton(ref captureKey, Btn.Capture, mode, pressed, released, Btn.CapturePress, Btn.CaptureHold, nowTicks, ref buzz, ref gyroToggle);
                LeftStick.Update(d, 0x0A);
                RightStick.Update(d, 0x0D);
                if (LeftStick.RestJustMeasured && !IsRight) restNote = "left stick at rest: " + LeftStick.Describe();
                if (RightStick.RestJustMeasured && !IsLeft) restNote = (restNote == null ? "" : restNote + "; ") + "right stick at rest: " + RightStick.Describe();
                LeftStick.RestJustMeasured = RightStick.RestJustMeasured = false;
                // A button pressed or released, or a stick moved a fair way, counts as use. Motion and stick
                // jitter don't, so a controller left on a table goes idle. (| so both sticks update.)
                if (buttons != usedButtons | Moved(LeftStick, ref usedLX, ref usedLY) | Moved(RightStick, ref usedRX, ref usedRY))
                {
                    usedButtons = buttons;
                    MarkUsed();
                }
                if (d.Length >= 0x14 && IsJoyCon)
                {
                    int mx = d[0x10] | (d[0x11] << 8), my = d[0x12] | (d[0x13] << 8);
                    if (mouseX >= 0)
                    {
                        mouseDX += (short)(mx - mouseX);
                        mouseDY += (short)(my - mouseY);
                    }
                    mouseX = mx; mouseY = my;
                }
                if (d.Length >= 0x21) batteryMv = d[0x1F] | (d[0x20] << 8);
                if (d.Length >= 0x22)
                {
                    chargeState = d[0x21];
                    if (!chargeStatesSeen.Contains(chargeState) && chargeStatesSeen.Count < 32)
                    {
                        chargeStatesSeen.Add(chargeState);
                        newChargeState = chargeStatesSeen.Count > 1;
                    }
                }
                if (d.Length >= 0x24) batteryCurrent = (short)(d[0x22] | (d[0x23] << 8));
                if (batteryMv > 0) AddBatteryReading(batteryMv);
                if (d.Length >= 0x3C)
                {
                    bool any = false;
                    for (int i = 0; i < 3; i++)
                    {
                        accel[i] = (short)(d[0x30 + i * 2] | (d[0x31 + i * 2] << 8));
                        gyro[i] = (short)(d[0x36 + i * 2] | (d[0x37 + i * 2] << 8));
                        if (accel[i] != 0 || gyro[i] != 0) any = true;
                    }
                    hasMotion = any;
                    motionNow = any;
                    // The controller's clock, in µs, just before the motion values.
                    if (any) AddMotionSample(nowTicks, (uint)(d[0x2A] | (d[0x2B] << 8) | (d[0x2C] << 16) | (d[0x2D] << 24)));
                }
                Interlocked.Exchange(ref lastReportTicks, System.Diagnostics.Stopwatch.GetTimestamp());
                stateNow = chargeState;
                mvNow = batteryMv;
            }
            // A new value usually means a charger was plugged in or out; logged so its meaning can be worked out.
            if (newChargeState)
                log("  " + Name + ": charge signal changed to 0x" + stateNow.ToString("X2") + " (battery " + mvNow + " mV).");
            if (restNote != null) log("  " + Name + ": " + restNote + ".");
            Interlocked.Increment(ref reportCount);
            // Outside the lock: buzzing starts a Bluetooth write, which the output thread shouldn't wait behind.
            if (buzz > 0) Buzz(buzz);
            CheckMotion(reportTicks, motionNow);
            if (gyroToggle)
            {
                var gt = GyroAimToggle;
                if (gt != null) gt(this);
            }
            var h = ReportReceived;
            if (h != null) h(this);
        }

        struct ModeKey
        {
            /// <summary>When it went down (Stopwatch ticks); 0 once its action has run, or while it's up.</summary>
            public long Down;
            /// <summary>Held long enough for the hold action, which has run; stays set until it is let go.</summary>
            public bool HoldFired;
        }

        /// <summary>Press and hold handling for Home or Capture. Call with stateLock held.</summary>
        void ModeButton(ref ModeKey k, uint bit, uint mode, uint pressed, uint released, ModeAction press, ModeAction hold,
            long now, ref int buzz, ref bool gyroToggle)
        {
            if ((pressed & bit) != 0)
            {
                k.Down = now;
                k.HoldFired = false;
                if (hold == ModeAction.None)
                {
                    // Nothing to wait for: act right away.
                    RunModeAction(press, now, ref buzz, ref gyroToggle);
                    k.Down = 0;
                }
            }
            if ((mode & bit) != 0 && k.Down != 0 && !k.HoldFired && hold != ModeAction.None && now - k.Down >= HoldTicks)
            {
                k.HoldFired = true;
                k.Down = 0;
                RunModeAction(hold, now, ref buzz, ref gyroToggle);
            }
            if ((released & bit) != 0)
            {
                if (k.Down != 0 && !k.HoldFired) RunModeAction(press, now, ref buzz, ref gyroToggle);
                k.Down = 0;
                k.HoldFired = false;
            }
        }

        static readonly long HoldTicks = (long)(HoldSeconds * System.Diagnostics.Stopwatch.Frequency);
        static readonly long ResetPressTicks = (long)(ResetPressSeconds * System.Diagnostics.Stopwatch.Frequency);

        void RunModeAction(ModeAction a, long now, ref int buzz, ref bool gyroToggle)
        {
            switch (a)
            {
                case ModeAction.GyroAim:
                    gyroToggle = true; // the window turns it on or off and buzzes: twice for on, once for off
                    break;
                case ModeAction.PresetSwitch:
                    buzz = Btn.NextPreset(); // one buzz per preset number
                    break;
                case ModeAction.Preset1:
                case ModeAction.Preset2:
                case ModeAction.Preset3:
                case ModeAction.Preset4:
                    // A preset that hasn't been added does nothing (and doesn't buzz).
                    int preset = Btn.PresetOf(a);
                    if (preset > Btn.PresetCount) break;
                    Btn.SetPreset(preset);
                    buzz = preset;
                    break;
                case ModeAction.GyroReset:
                    // A hold keeps it re-syncing until let go (see RecenterHeld); a press does it briefly.
                    recenterUntil = now + ResetPressTicks;
                    buzz = 3;
                    break;
            }
        }

        /// <summary>Stores the reading just parsed and updates the average time between readings. Call with stateLock held.</summary>
        void AddMotionSample(long nowTicks, uint stamp)
        {
            // How long this reading stands for, by the controller's clock (µs, in steps of 1.25 ms, about
            // 16 ms per reading). Arrival times can't tell this: Bluetooth bunches reports together, and a lost
            // one simply never arrives, so its turn went missing from the aim. Here a gap of k intervals means
            // k - 1 readings were lost, and this reading covers them all. Whole intervals (not the raw gap)
            // so the clock's 1.25 ms steps don't add jitter. 0 = unknown (no clock yet, or a long pause).
            float dt = 0;
            if (hasMotionStamp)
            {
                double gap = unchecked(stamp - lastMotionStamp) * 1e-6;
                if (gap > 0.002 && gap <= MaxFillSeconds)
                {
                    if (stampPeriod <= 0) { if (gap < 0.05) stampPeriod = gap; }
                    if (stampPeriod > 0)
                    {
                        int k = Math.Max(1, (int)Math.Round(gap / stampPeriod));
                        if (k == 1) stampPeriod = Math.Max(0.002, Math.Min(0.05, stampPeriod + (gap - stampPeriod) * 0.02));
                        else motionMissed += k - 1;
                        dt = (float)(stampPeriod * k);
                    }
                }
                else if (gap > MaxFillSeconds && stampPeriod > 0) dt = (float)stampPeriod;
            }
            lastMotionStamp = stamp;
            hasMotionStamp = true;
            motionRing[(int)(motionWritten % MotionRing)] = new MotionSample
            {
                Ax = accel[0], Ay = accel[1], Az = accel[2],
                Gx = gyro[0], Gy = gyro[1], Gz = gyro[2],
                Dt = dt,
            };
            motionWritten++;
            // Bluetooth sometimes delivers two reports at once, so single gaps are unreliable; the average
            // is what each reading stands for.
            if (lastMotionTicks != 0)
            {
                double gap = (nowTicks - lastMotionTicks) / (double)System.Diagnostics.Stopwatch.Frequency;
                if (gap < 0.1)
                {
                    if (motionPeriod <= 0) { if (gap > 0.002) motionPeriod = Math.Min(gap, 0.05); }
                    else motionPeriod = Math.Max(0.002, Math.Min(0.05, motionPeriod + (gap - motionPeriod) * 0.02));
                }
            }
            lastMotionTicks = nowTicks;
        }

        /// <summary>Adds a voltage reading to the current 10 s window; a full window becomes one history sample. Call with stateLock held.</summary>
        void AddBatteryReading(int mv)
        {
            var now = DateTime.UtcNow;
            if (batteryWindowStart == DateTime.MinValue) batteryWindowStart = now;
            batterySum += mv;
            batteryCount++;
            if ((now - batteryWindowStart).TotalSeconds < 10) return;
            var sample = new BatterySample(now, (int)(batterySum / batteryCount));
            batteryHistory.Add(sample);
            if (firstBattery.Mv == 0) firstBattery = sample;
            if (batteryHistory.Count > 720) batteryHistory.RemoveAt(0);
            batterySum = 0;
            batteryCount = 0;
            batteryWindowStart = now;
        }

        /// <summary>True if the stick is a fair way from where it was last used; then that becomes the new position.</summary>
        static bool Moved(StickState s, ref float x, ref float y)
        {
            if (Math.Abs(s.X - x) < UseStickTravel && Math.Abs(s.Y - y) < UseStickTravel) return false;
            x = s.X;
            y = s.Y;
            return true;
        }

        void OnConnectionStatusChanged(BluetoothLEDevice sender, object args)
        {
            if (sender.ConnectionStatus != BluetoothConnectionStatus.Disconnected) return;
            // Windows reports Disconnected briefly while a link is being set up, so confirm after a moment.
            Task.Delay(1500).ContinueWith(t =>
            {
                if (Volatile.Read(ref disposed) != 0) return;
                try { if (device.ConnectionStatus == BluetoothConnectionStatus.Connected) return; }
                catch (Exception) { }
                var h = Disconnected;
                if (h != null) h(this);
            });
        }

        public void Dispose()
        {
            if (Interlocked.Exchange(ref disposed, 1) != 0) return;
            try { if (inputChar != null) inputChar.ValueChanged -= OnInput; } catch (Exception) { }
            foreach (var rc in responseChars)
                try { rc.ValueChanged -= OnResponse; } catch (Exception) { }
            try { if (device != null) device.ConnectionStatusChanged -= OnConnectionStatusChanged; } catch (Exception) { }
            try { if (device != null) device.ConnectionParametersChanged -= OnConnectionParametersChanged; } catch (Exception) { }
            try { if (fastRequest != null) fastRequest.Dispose(); } catch (Exception) { }
            try { if (service != null) service.Dispose(); } catch (Exception) { }
            try { if (session != null) session.Dispose(); } catch (Exception) { }
            try { if (device != null) device.Dispose(); } catch (Exception) { }
        }
    }
}
