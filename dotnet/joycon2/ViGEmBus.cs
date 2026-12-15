// Minimal ViGEmBus client that talks to the bus driver directly through
// DeviceIoControl, so ViGEmClient.dll is not needed. Only the Xbox 360
// target type is implemented.
//
// Reference: nefarius/ViGEmClient include/ViGEm/km/BusShared.h and
// include/ViGEm/Common.h.

using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace JoyCon2Compat
{
    public struct XusbReport
    {
        public ushort Buttons;
        public byte LeftTrigger;
        public byte RightTrigger;
        public short ThumbLX;
        public short ThumbLY;
        public short ThumbRX;
        public short ThumbRY;

        public bool SameAs(XusbReport o)
        {
            return Buttons == o.Buttons && LeftTrigger == o.LeftTrigger && RightTrigger == o.RightTrigger &&
                   ThumbLX == o.ThumbLX && ThumbLY == o.ThumbLY && ThumbRX == o.ThumbRX && ThumbRY == o.ThumbRY;
        }
    }

    /// <summary>DualShock 4 state. Sticks are 0-255 with 0x80 centre and +Y pointing down.</summary>
    public struct Ds4Report
    {
        public byte ThumbLX, ThumbLY, ThumbRX, ThumbRY;
        public ushort Buttons;  // low nibble = D-pad direction (Ds4Button.DpadNone when released)
        public byte Special;    // Ds4Button.SpecialPs, SpecialTouchpad
        public byte TriggerL, TriggerR;
        public ushort Timestamp; // 5.33 µs units
        public byte Battery;
        public short GyroX, GyroY, GyroZ, AccelX, AccelY, AccelZ;

        public static Ds4Report Neutral()
        {
            return new Ds4Report { ThumbLX = 0x80, ThumbLY = 0x80, ThumbRX = 0x80, ThumbRY = 0x80, Buttons = Ds4Button.DpadNone };
        }

        public bool SameInputs(Ds4Report o)
        {
            return ThumbLX == o.ThumbLX && ThumbLY == o.ThumbLY && ThumbRX == o.ThumbRX && ThumbRY == o.ThumbRY &&
                   Buttons == o.Buttons && Special == o.Special && TriggerL == o.TriggerL && TriggerR == o.TriggerR;
        }
    }

    public static class Ds4Button
    {
        public const ushort Square = 1 << 4, Cross = 1 << 5, Circle = 1 << 6, Triangle = 1 << 7;
        public const ushort L1 = 1 << 8, R1 = 1 << 9, L2 = 1 << 10, R2 = 1 << 11;
        public const ushort Share = 1 << 12, Options = 1 << 13, L3 = 1 << 14, R3 = 1 << 15;
        public const ushort DpadNone = 0x8;
        public const byte SpecialPs = 1, SpecialTouchpad = 2;
    }

    public static class XusbButton
    {
        public const ushort DpadUp = 0x0001;
        public const ushort DpadDown = 0x0002;
        public const ushort DpadLeft = 0x0004;
        public const ushort DpadRight = 0x0008;
        public const ushort Start = 0x0010;
        public const ushort Back = 0x0020;
        public const ushort LeftThumb = 0x0040;
        public const ushort RightThumb = 0x0080;
        public const ushort LeftShoulder = 0x0100;
        public const ushort RightShoulder = 0x0200;
        public const ushort Guide = 0x0400;
        public const ushort A = 0x1000;
        public const ushort B = 0x2000;
        public const ushort X = 0x4000;
        public const ushort Y = 0x8000;
    }

    public sealed class ViGEmBus : IDisposable
    {
        // Official ViGEmBus, then the fork bundled with the Oculus/Meta PC software.
        static readonly Guid[] InterfaceGuids =
        {
            new Guid("96E42B22-F5E9-42F8-B043-ED0F932F014F"),
            new Guid("51BD9B45-EF2C-49BA-A0CE-C163EBC352A2"),
        };

        // CTL_CODE(FILE_DEVICE_BUS_EXTENDER = 0x2A, 0x801 + n, METHOD_BUFFERED, FILE_WRITE_DATA)
        const uint IOCTL_VIGEM_PLUGIN_TARGET = 0x2AA004;
        const uint IOCTL_VIGEM_UNPLUG_TARGET = 0x2AA008;
        const uint IOCTL_VIGEM_CHECK_VERSION = 0x2AA00C;
        const uint IOCTL_VIGEM_WAIT_DEVICE_READY = 0x2AA010;
        const uint IOCTL_XUSB_SUBMIT_REPORT = 0x2AA808;
        const uint IOCTL_DS4_SUBMIT_REPORT = 0x2AA80C;
        // CTL_CODE(0x2A, 0x801 + 0x206, METHOD_BUFFERED, FILE_READ_DATA | FILE_WRITE_DATA)
        const uint IOCTL_XUSB_GET_USER_INDEX = 0x2AE81C;
        const uint VIGEM_COMMON_VERSION = 0x0001;

        const int ERROR_INVALID_PARAMETER = 87;
        const int ERROR_INVALID_FUNCTION = 1;
        const int ERROR_NOT_SUPPORTED = 50;

        readonly SafeFileHandle handle;
        readonly object ioLock = new object();
        readonly HashSet<uint> serials = new HashSet<uint>();
        public readonly string DevicePath;
        // Reused for every report (up to 500 a second per pad), so submitting makes no garbage. Only used
        // under ioLock. Every byte a report carries is written each time; the rest stay as made here.
        readonly byte[] xusbBuf = new byte[20], ds4Buf = new byte[20], ds4ExBuf = NewDs4ExBuffer();

        static byte[] NewDs4ExBuffer()
        {
            var b = new byte[71];
            // No finger on the touchpad: "is up" bit (0x80) set on both touch slots.
            b[42] = 0x80;
            b[46] = 0x80;
            return b;
        }

        ViGEmBus(SafeFileHandle handle, string path)
        {
            this.handle = handle;
            DevicePath = path;
        }

        /// <summary>Returns null when no compatible bus driver is installed.</summary>
        public static ViGEmBus TryOpen(out string error)
        {
            error = "No ViGEmBus-compatible virtual gamepad driver was found.";
            foreach (Guid g in InterfaceGuids)
            {
                foreach (string path in GetInterfacePaths(g))
                {
                    SafeFileHandle h = CreateFile(path, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                        IntPtr.Zero, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero);
                    if (h.IsInvalid)
                    {
                        error = "Could not open " + path + ": " + new Win32Exception(Marshal.GetLastWin32Error()).Message;
                        continue;
                    }
                    byte[] ver = new byte[8];
                    PutU32(ver, 0, 8);
                    PutU32(ver, 4, VIGEM_COMMON_VERSION);
                    int err;
                    if (!Ioctl(h, IOCTL_VIGEM_CHECK_VERSION, ver, out err) &&
                        err != ERROR_INVALID_FUNCTION && err != ERROR_INVALID_PARAMETER && err != ERROR_NOT_SUPPORTED)
                    {
                        // Very old bus builds do not know CHECK_VERSION, which is fine;
                        // any other failure means the interface is incompatible.
                        error = "Bus version check failed on " + path + ": " + new Win32Exception(err).Message;
                        h.Dispose();
                        continue;
                    }
                    return new ViGEmBus(h, path);
                }
            }
            return null;
        }

        /// <summary>Plugs in a virtual Xbox 360 controller and returns its serial number.</summary>
        public uint PlugInX360()
        {
            return PlugIn(0, 0x045E, 0x028E, "Xbox 360");
        }

        /// <summary>Plugs in a virtual DualShock 4 (PS4) controller and returns its serial number.</summary>
        public uint PlugInDs4()
        {
            return PlugIn(2, 0x054C, 0x05C4, "DualShock 4");
        }

        uint PlugIn(uint targetType, ushort vid, ushort pid, string what)
        {
            lock (ioLock)
            {
                int lastErr = 0;
                for (uint serial = 1; serial <= 64; serial++)
                {
                    if (serials.Contains(serial)) continue;
                    byte[] plug = new byte[16];
                    PutU32(plug, 0, 16);
                    PutU32(plug, 4, serial);
                    PutU32(plug, 8, targetType);
                    PutU16(plug, 12, vid);
                    PutU16(plug, 14, pid);
                    if (!Ioctl(handle, IOCTL_VIGEM_PLUGIN_TARGET, plug, out lastErr)) continue;

                    byte[] wait = new byte[8];
                    PutU32(wait, 0, 8);
                    PutU32(wait, 4, serial);
                    int werr;
                    Ioctl(handle, IOCTL_VIGEM_WAIT_DEVICE_READY, wait, out werr); // unsupported on old buses; ignore
                    serials.Add(serial);
                    return serial;
                }
                throw new Win32Exception(lastErr, "Could not plug in a virtual " + what + " controller");
            }
        }

        /// <summary>Basic DS4 report (buttons, sticks, triggers; no motion). Works on every bus version.</summary>
        public bool SubmitDs4(uint serial, Ds4Report r)
        {
            int err;
            lock (ioLock)
            {
                byte[] b = ds4Buf; // sizeof(DS4_SUBMIT_REPORT): the 9-byte report is padded to 10, the struct to 20
                PutU32(b, 0, 20);
                PutU32(b, 4, serial);
                b[8] = r.ThumbLX; b[9] = r.ThumbLY; b[10] = r.ThumbRX; b[11] = r.ThumbRY;
                PutU16(b, 12, r.Buttons);
                b[14] = r.Special;
                b[15] = r.TriggerL;
                b[16] = r.TriggerR;
                return Ioctl(handle, IOCTL_DS4_SUBMIT_REPORT, b, out err);
            }
        }

        /// <summary>
        /// Full DS4 report including gyro and accelerometer (ViGEmBus 1.17+). Returns false with
        /// error set when the bus does not understand it.
        /// </summary>
        public bool SubmitDs4Ex(uint serial, Ds4Report r, out int error)
        {
            lock (ioLock)
            {
                byte[] b = ds4ExBuf; // packed: Size, SerialNo, 63-byte report; bytes not set here stay as made (see ds4ExBuf)
                PutU32(b, 0, 71);
                PutU32(b, 4, serial);
                b[8] = r.ThumbLX; b[9] = r.ThumbLY; b[10] = r.ThumbRX; b[11] = r.ThumbRY;
                PutU16(b, 12, r.Buttons);
                b[14] = r.Special;
                b[15] = r.TriggerL;
                b[16] = r.TriggerR;
                PutU16(b, 17, r.Timestamp);
                b[19] = r.Battery;
                PutU16(b, 20, (ushort)r.GyroX); PutU16(b, 22, (ushort)r.GyroY); PutU16(b, 24, (ushort)r.GyroZ);
                PutU16(b, 26, (ushort)r.AccelX); PutU16(b, 28, (ushort)r.AccelY); PutU16(b, 30, (ushort)r.AccelZ);
                // 5 unknown bytes, battery-special at 37, 2 unknown, touch packets at 40, then touch data.
                b[37] = r.Battery;
                return Ioctl(handle, IOCTL_DS4_SUBMIT_REPORT, b, out error);
            }
        }

        public bool Submit(uint serial, XusbReport r)
        {
            int err;
            lock (ioLock)
            {
                byte[] b = xusbBuf;
                PutU32(b, 0, 20);
                PutU32(b, 4, serial);
                PutU16(b, 8, r.Buttons);
                b[10] = r.LeftTrigger;
                b[11] = r.RightTrigger;
                PutU16(b, 12, (ushort)r.ThumbLX);
                PutU16(b, 14, (ushort)r.ThumbLY);
                PutU16(b, 16, (ushort)r.ThumbRX);
                PutU16(b, 18, (ushort)r.ThumbRY);
                return Ioctl(handle, IOCTL_XUSB_SUBMIT_REPORT, b, out err);
            }
        }

        /// <summary>The XInput player slot (0-3) Windows gave the pad, or -1 if the driver can't tell.</summary>
        public int GetUserIndex(uint serial)
        {
            byte[] b = new byte[12];
            PutU32(b, 0, 12);
            PutU32(b, 4, serial);
            uint returned;
            bool ok;
            lock (ioLock) ok = DeviceIoControl(handle, IOCTL_XUSB_GET_USER_INDEX, b, 12, b, 12, out returned, IntPtr.Zero);
            if (!ok) return -1;
            return (int)(b[8] | (b[9] << 8) | (b[10] << 16) | (b[11] << 24));
        }

        public string Flavor
        {
            get { return DevicePath.IndexOf("51bd9b45", StringComparison.OrdinalIgnoreCase) >= 0 ? "Oculus/Meta ViGEmBus fork" : "ViGEmBus"; }
        }

        public void Unplug(uint serial)
        {
            lock (ioLock)
            {
                if (!serials.Remove(serial)) return;
                byte[] b = new byte[8];
                PutU32(b, 0, 8);
                PutU32(b, 4, serial);
                int err;
                Ioctl(handle, IOCTL_VIGEM_UNPLUG_TARGET, b, out err);
            }
        }

        public void Dispose()
        {
            lock (ioLock)
            {
                foreach (uint s in new List<uint>(serials))
                {
                    byte[] b = new byte[8];
                    PutU32(b, 0, 8);
                    PutU32(b, 4, s);
                    int err;
                    Ioctl(handle, IOCTL_VIGEM_UNPLUG_TARGET, b, out err);
                }
                serials.Clear();
                handle.Dispose();
            }
        }

        static bool Ioctl(SafeFileHandle h, uint code, byte[] input, out int error)
        {
            uint returned;
            // After Dispose: report failure instead of throwing on the output thread.
            if (h.IsClosed || h.IsInvalid) { error = ERROR_INVALID_FUNCTION; return false; }
            bool ok = DeviceIoControl(h, code, input, (uint)input.Length, null, 0, out returned, IntPtr.Zero);
            error = ok ? 0 : Marshal.GetLastWin32Error();
            return ok;
        }

        static void PutU32(byte[] b, int o, uint v)
        {
            b[o] = (byte)v; b[o + 1] = (byte)(v >> 8); b[o + 2] = (byte)(v >> 16); b[o + 3] = (byte)(v >> 24);
        }

        static void PutU16(byte[] b, int o, ushort v)
        {
            b[o] = (byte)v; b[o + 1] = (byte)(v >> 8);
        }

        static List<string> GetInterfacePaths(Guid g)
        {
            var result = new List<string>();
            uint len;
            if (CM_Get_Device_Interface_List_Size(out len, ref g, null, 0) != 0 || len <= 1) return result;
            char[] buf = new char[len];
            if (CM_Get_Device_Interface_List(ref g, null, buf, len, 0) != 0) return result;
            foreach (string s in new string(buf).Split('\0'))
                if (s.Length > 0) result.Add(s);
            return result;
        }

        const uint GENERIC_READ = 0x80000000, GENERIC_WRITE = 0x40000000;
        const uint FILE_SHARE_READ = 1, FILE_SHARE_WRITE = 2, OPEN_EXISTING = 3, FILE_ATTRIBUTE_NORMAL = 0x80;

        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr sec, uint disposition, uint flags, IntPtr template);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool DeviceIoControl(SafeFileHandle h, uint code, byte[] inBuf, uint inSize, byte[] outBuf, uint outSize, out uint returned, IntPtr overlapped);

        [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, EntryPoint = "CM_Get_Device_Interface_List_SizeW")]
        static extern int CM_Get_Device_Interface_List_Size(out uint len, ref Guid g, string deviceId, uint flags);

        [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, EntryPoint = "CM_Get_Device_Interface_ListW")]
        static extern int CM_Get_Device_Interface_List(ref Guid g, string deviceId, char[] buffer, uint len, uint flags);
    }

    /// <summary>XInput reader, used by the self-test to confirm a virtual pad really works.</summary>
    public static class XInput
    {
        [StructLayout(LayoutKind.Sequential)]
        public struct State
        {
            public uint PacketNumber;
            public ushort Buttons;
            public byte LeftTrigger, RightTrigger;
            public short ThumbLX, ThumbLY, ThumbRX, ThumbRY;
        }

        [DllImport("xinput1_4.dll", EntryPoint = "XInputGetState")]
        public static extern int GetState(int userIndex, out State state);
    }
}
