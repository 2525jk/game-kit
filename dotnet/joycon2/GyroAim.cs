using System;

namespace JoyCon2Compat
{
    /// <summary>One motion reading as it arrived, in Joy-Con 2 units (4096 per g, 2000 °/s full scale).</summary>
    public struct MotionSample
    {
        public short Ax, Ay, Az, Gx, Gy, Gz;
        /// <summary>
        /// Seconds this reading stands for, by the controller's own clock: one interval, or more when readings
        /// before it were lost on the way (it then covers theirs too). 0 = unknown: use the average period.
        /// </summary>
        public float Dt;
    }

    /// <summary>
    /// Gyro aiming: turning the controller moves the mouse (or tilts the right stick).
    ///
    /// Made for holding the controller upright, stick facing you, so the aim follows the stick's
    /// directions: turning the controller left/right aims left/right, tilting its top towards or away
    /// from you aims up/down, and twisting it like a steering wheel (tilting it side to side) does nothing:
    /// a movement that is mostly twist is muted, so its unavoidable leftover doesn't aim either. "Up" is
    /// tracked live (gyro, corrected by the accelerometer), so a tilted grip feels the same, and it still
    /// works lying flat.
    ///
    /// Smooth and low-latency: every reading is used; slow movement is averaged over about 45 ms to
    /// hide sensor noise (the Smoothing setting makes this stronger or weaker, or turns it off), fast
    /// movement passes straight through, but a shaking hand (quick, yet going nowhere) counts as slow and is
    /// averaged for longer; and mouse movement is spread evenly
    /// over the time until the next report arrives (instead of jumping once per report), which costs
    /// about half a report interval. Each reading is weighed by the time it really covers, from the
    /// controller's own clock, so readings Bluetooth lost don't lose their part of a turn.
    ///
    /// "Reset gyro aim" (on Home or Capture) pauses aiming (bring the controller back to a comfortable position) and re-syncs
    /// "up" with the accelerometer. The gyro's drift is measured while the controller lies still.
    /// One instance per output, used only by the output thread.
    /// </summary>
    public sealed class GyroAim
    {
        const float DpsPerUnit = 2000f / 32767f, RadPerDeg = (float)(Math.PI / 180);
        // Smoothing, at the default strength (DefaultSmoothing); the Smoothing setting scales all three
        // (0 = raw readings). Stronger smoothing hides more jitter, but slow aiming lags a little more.
        /// <summary>Below this speed (°/s) movement is scaled down, which hides sensor noise at rest. At most TightMaxDps.</summary>
        const float TightDps = 1f, TightMaxDps = 2f;
        /// <summary>Between these speeds (°/s) movement blends from an average of recent readings to the raw value.</summary>
        const float SmoothLoDps = 4f, SmoothHiDps = 14f;
        /// <summary>Slow movement is averaged over this long (s), at most SmoothWindow readings. Time, not a count:
        /// the Joy-Con 2 reports at about 60 Hz, where 6 readings were a sluggish 100 ms.</summary>
        const float SmoothSeconds = 0.045f;
        /// <summary>
        /// Above the default strength the averaging time grows with the square root of the strength and stops
        /// here: growing it in step with the strength made Smoothing 120 average slow aiming over 180 ms, which
        /// lagged about 90 ms behind the hand. Stronger settings hide more jitter by raising the speeds instead.
        /// </summary>
        const float SmoothMaxSeconds = 0.09f;
        const int SmoothWindow = 64;
        /// <summary>
        /// Hand shake: quick, but back and forth, so over a moment it goes nowhere. Judged by speed alone it
        /// counted as a fast turn and passed straight through. So each reading's speed is weighed by how much of
        /// the last ShakeSeconds of movement (about one shake, 8 - 12 Hz) went somewhere: a steady turn keeps its
        /// speed (a flick still passes at once), a shake keeps little of it and is smoothed.
        /// </summary>
        const float ShakeSeconds = 0.1f;
        /// <summary>Share of the recent movement that went somewhere: at most ShakeLo it's shake, at least ShakeHi steady.</summary>
        const float ShakeLo = 0.3f, ShakeHi = 0.7f;
        /// <summary>
        /// While it shakes, slow movement is averaged over this long instead (s, at the default strength; at most
        /// ShakeMaxSeconds): the usual 45 ms barely dims a shake, this cuts it to about a third. Steady aiming keeps
        /// the shorter, quicker average.
        /// </summary>
        const float ShakeSmoothSeconds = 0.1f, ShakeMaxSeconds = 0.15f;
        /// <summary>The Smoothing setting (0 - 200) that gives the speeds and time above.</summary>
        public const float DefaultSmoothing = 30f;
        /// <summary>Smoothing strength for this update, 1 = default (set from the config each update).</summary>
        float smoothScale = 1f;
        /// <summary>
        /// Twist rejection: while the controller turns mostly around its pointing direction (a steering-wheel
        /// twist, or tilting it side to side), aiming is muted. Below RollLo × the twist speed nothing aims; above
        /// RollHi × it, aiming is untouched; in between it fades in.
        /// </summary>
        const float RollLo = 0.4f, RollHi = 0.9f;
        /// <summary>Stick mode: °/s for a full tilt at sensitivity 1.</summary>
        const float StickFullDpsAtOne = 4000f;
        /// <summary>Stick mode: turning slower than this (°/s) leaves the stick centred, so noise at rest doesn't creep.</summary>
        const float StickMinDps = 0.5f;
        static readonly double TickSeconds = 1.0 / System.Diagnostics.Stopwatch.Frequency;

        JoyCon source;
        long cursor = -1;
        readonly MotionSample[] buf = new MotionSample[64];

        // "Up" in controller axes (g), tracked with the gyro and pulled towards the accelerometer.
        readonly float[] grav = new float[3];
        bool hasGrav;
        /// <summary>Accelerometer readings (raw) below this mean it isn't reporting.</summary>
        const float MinAccelRaw = 200f;
        float accMagAvg;
        // What the first couple of seconds of readings looked like, for the event log.
        int noteSamples, noteAccOk;
        double noteMagSum;
        bool noted;
        // Drift measurement.
        readonly float[] bias = new float[3], gyroAvg = new float[3], accAvg = new float[3];
        double stillTime;
        bool biasSettled;
        // Pitch axis (points to your right), controller axes.
        readonly float[] right = { 1, 0, 0 };
        // Slow-movement smoothing.
        readonly float[] smYaw = new float[SmoothWindow], smPitch = new float[SmoothWindow];
        int smIndex, smWin = 3, shWin = 6;
        // Recent movement (degrees turned, and the time each reading covers), to tell shake from a steady turn.
        readonly float[] mvYaw = new float[SmoothWindow], mvPitch = new float[SmoothWindow], mvDt = new float[SmoothWindow];
        int mvIndex;
        // Mouse pacing: movement not sent yet, how fast to send it, and report timing.
        float pendX, pendY, rateX, rateY, remX, remY;
        long lastArrival, lastTick;
        double arrivalGap = 0.008;

        /// <summary>A line for the event log about this controller's motion data, once after it starts; taken by the engine.</summary>
        public string Report;

        // Debug summary since the last TakeDebug (output thread only).
        int dbgUpdates, dbgReadings, dbgAccOk;
        float dbgMaxDps, dbgYaw, dbgPitch;
        long dbgMouseX, dbgMouseY;
        MotionSample dbgLast;

        /// <summary>One line on what gyro aim saw and did since the last call, then starts counting again.</summary>
        public string TakeDebug()
        {
            string s = string.Format(System.Globalization.CultureInfo.InvariantCulture,
                "{0} updates, {1} readings ({2} with accel), peak {3:0} dps, aimed yaw {4:0.0} deg pitch {5:0.0} deg, mouse {6},{7}; " +
                "last raw accel {8},{9},{10} gyro {11},{12},{13}; up {14:0.00},{15:0.00},{16:0.00} right {17:0.00},{18:0.00},{19:0.00} bias {20:0.0},{21:0.0},{22:0.0} dps, period {23:0.0} ms",
                dbgUpdates, dbgReadings, dbgAccOk, dbgMaxDps, dbgYaw, dbgPitch, dbgMouseX, dbgMouseY,
                dbgLast.Ax, dbgLast.Ay, dbgLast.Az, dbgLast.Gx, dbgLast.Gy, dbgLast.Gz,
                grav[0], grav[1], grav[2], right[0], right[1], right[2], bias[0], bias[1], bias[2], lastPeriod * 1000);
            dbgUpdates = dbgReadings = dbgAccOk = 0;
            dbgMaxDps = dbgYaw = dbgPitch = 0;
            dbgMouseX = dbgMouseY = 0;
            return s;
        }
        double lastPeriod;

        /// <summary>Mouse counts to move this tick (mouse output).</summary>
        public int MouseX, MouseY;
        /// <summary>Stick output: how fast the gyro turns, as a share of the game's full stick turn speed (0..1), up positive.</summary>
        public float SpeedX, SpeedY;

        /// <summary>
        /// Stick output: puts the gyro's turn onto the right stick (rx, ry). The game turns by the stick through its
        /// own dead zone (about GyroStickDeadzone) and curve, so the stick and the gyro are each turned into the turn
        /// speed the game would give, added, and turned back into one tilt. Just adding tilts made the gyro jump the
        /// dead zone again on top of a held stick (a lurch when the gyro joins in), mostly cancel the stick when
        /// turning the other way, and get cut off per axis near full tilt. Without gyro movement the stick passes
        /// through untouched.
        /// </summary>
        public void MixIntoStick(ref short rx, ref short ry, Config cfg)
        {
            if (SpeedX == 0 && SpeedY == 0) return;
            float dz = cfg.GyroStickDeadzone;
            bool curved = cfg.GyroStickCurved;
            float vx = SpeedX, vy = SpeedY;
            float sx = rx / 32767f, sy = ry / 32767f;
            float sm = (float)Math.Sqrt(sx * sx + sy * sy);
            if (sm > dz)
            {
                float u = Math.Min(1f, (sm - dz) / (1f - dz));
                if (curved) u *= u;
                vx += sx / sm * u;
                vy += sy / sm * u;
            }
            float vm = (float)Math.Sqrt(vx * vx + vy * vy);
            if (vm < 1e-4f) { rx = ry = 0; return; } // stick and gyro cancel out
            float m = Math.Min(1f, vm);
            if (curved) m = (float)Math.Sqrt(m);
            float outMag = dz + (1f - dz) * m;
            rx = (short)Math.Round(Math.Max(-1f, Math.Min(1f, vx / vm * outMag)) * 32767f);
            ry = (short)Math.Round(Math.Max(-1f, Math.Min(1f, vy / vm * outMag)) * 32767f);
        }

        /// <summary>Gyro aim is off: starts over once, instead of clearing everything again on every tick.</summary>
        public void Stop()
        {
            if (source != null) Reset(null);
        }

        /// <summary>Starts over (new controller, or gyro aim turned off).</summary>
        public void Reset(JoyCon src)
        {
            source = src;
            cursor = -1;
            hasGrav = false;
            accMagAvg = 0;
            noteSamples = noteAccOk = 0;
            noteMagSum = 0;
            noted = false;
            Report = null;
            for (int i = 0; i < 3; i++) { bias[i] = 0; gyroAvg[i] = 0; accAvg[i] = 0; }
            right[0] = 1; right[1] = 0; right[2] = 0;
            stillTime = 0;
            biasSettled = false;
            Array.Clear(smYaw, 0, SmoothWindow);
            Array.Clear(smPitch, 0, SmoothWindow);
            ClearMovement();
            pendX = pendY = rateX = rateY = remX = remY = 0;
            lastArrival = lastTick = 0;
            MouseX = MouseY = 0;
            SpeedX = SpeedY = 0;
        }

        /// <param name="src">Controller whose gyro aims; null stops.</param>
        /// <param name="sideways">A single Joy-Con held sideways (its rail faces away from you).</param>
        /// <param name="recenter">"Reset gyro aim" is going on: pause, and re-sync "up".</param>
        public void Update(JoyCon src, bool sideways, bool recenter, Config cfg)
        {
            MouseX = MouseY = 0;
            if (src != source) Reset(src);
            if (src == null) return;

            smoothScale = cfg.GyroSmoothing / DefaultSmoothing;
            double period;
            int n = src.ReadMotion(ref cursor, buf, out period);
            float dt = (float)period;
            if (n > 0)
            {
                float secs = smoothScale <= 1f ? SmoothSeconds * smoothScale
                    : Math.Min(SmoothMaxSeconds, SmoothSeconds * (float)Math.Sqrt(smoothScale));
                smWin = dt > 0 ? Math.Max(1, Math.Min(SmoothWindow, (int)Math.Round(secs / dt))) : 3;
                float shSecs = smoothScale <= 1f ? ShakeSmoothSeconds * smoothScale
                    : Math.Min(ShakeMaxSeconds, ShakeSmoothSeconds * (float)Math.Sqrt(smoothScale));
                shWin = dt > 0 ? Math.Max(smWin, Math.Min(SmoothWindow, (int)Math.Round(shSecs / dt))) : 6;
            }
            // Each reading counts for the time it really covers (see MotionSample.Dt), so a turn made while
            // Bluetooth dropped a report still lands, and a stall doesn't make the aim overshoot afterwards.
            float yaw = 0, pitch = 0, covered = 0;
            for (int i = 0; i < n; i++)
            {
                float sdt = buf[i].Dt > 0 ? buf[i].Dt : dt;
                covered += sdt;
                Step(ref buf[i], sdt, sideways, recenter, ref yaw, ref pitch);
            }
            dbgUpdates++;
            dbgReadings += n;
            dbgYaw += yaw;
            dbgPitch += pitch;
            lastPeriod = period;
            if (n > 0) dbgLast = buf[n - 1];

            if (recenter)
            {
                pendX = pendY = rateX = rateY = remX = remY = 0;
                SpeedX = SpeedY = 0;
                return;
            }

            float sx = cfg.GyroInvertX ? -1f : 1f, sy = cfg.GyroInvertY ? -1f : 1f;
            if (cfg.GyroToStick)
            {
                if (n > 0 && covered > 0)
                {
                    // Average rate over the readings just handled (°/s), as a tilt. The game turns by the tilt
                    // through its own dead zone and response curve, so: start just past the dead zone, and with
                    // a curved game, boost small tilts by its inverse (square root), so turn speed follows the
                    // controller's speed instead of crushing slow aiming.
                    float secs = covered;
                    float x = -yaw / secs * sx, y = pitch / secs * sy;
                    float dps = (float)Math.Sqrt(x * x + y * y);
                    if (dps < StickMinDps) x = y = 0;
                    else
                    {
                        // As a share of the game's full turn speed; MixIntoStick turns it into a tilt.
                        x *= cfg.GyroStickSensitivityX / StickFullDpsAtOne;
                        y *= cfg.GyroStickSensitivityY / StickFullDpsAtOne;
                        float speed = (float)Math.Sqrt(x * x + y * y);
                        if (speed > 1f) { x /= speed; y /= speed; }
                    }
                    SpeedX = x;
                    SpeedY = y;
                }
                else if (src.SecondsSinceLastReport > 0.05) SpeedX = SpeedY = 0;
                return;
            }

            // Mouse: turning left (positive yaw) moves left, tilting up moves up (screen Y grows downward).
            long now = System.Diagnostics.Stopwatch.GetTimestamp();
            if (n > 0)
            {
                if (lastArrival != 0)
                {
                    double gap = (now - lastArrival) * TickSeconds;
                    if (gap < 0.1) arrivalGap = Math.Max(0.002, Math.Min(0.03, arrivalGap + (gap - arrivalGap) * 0.1));
                }
                lastArrival = now;
                pendX += -yaw * cfg.GyroSensitivityX * sx;
                pendY += -pitch * cfg.GyroSensitivityY * sy;
                // Send what's waiting evenly until the next report is due.
                rateX = (float)(pendX / arrivalGap);
                rateY = (float)(pendY / arrivalGap);
            }
            double since = lastTick == 0 ? 0 : (now - lastTick) * TickSeconds;
            lastTick = now;
            float ex, ey;
            if ((now - lastArrival) * TickSeconds >= arrivalGap)
            {
                // The next report is late (or the controller stopped moving): send the rest now.
                ex = pendX;
                ey = pendY;
            }
            else
            {
                ex = Toward(pendX, (float)(rateX * since));
                ey = Toward(pendY, (float)(rateY * since));
            }
            pendX -= ex;
            pendY -= ey;
            remX += ex;
            remY += ey;
            MouseX = (int)remX;
            MouseY = (int)remY;
            remX -= MouseX;
            remY -= MouseY;
            dbgMouseX += MouseX;
            dbgMouseY += MouseY;
        }

        /// <summary>step, but never past what's pending (or the other way).</summary>
        static float Toward(float pending, float step)
        {
            if (pending == 0 || step * pending <= 0) return 0;
            return Math.Abs(step) >= Math.Abs(pending) ? pending : step;
        }

        /// <summary>Counts readings; after 200 of them, writes Report once.</summary>
        void Note(float amRaw, bool accOk)
        {
            if (noted) return;
            noteSamples++;
            if (accOk) { noteAccOk++; noteMagSum += amRaw; }
            if (noteSamples < 200) return;
            noted = true;
            string who = source != null ? source.Name : "controller";
            Report = noteAccOk < noteSamples / 2
                ? "Gyro aim on " + who + ": the accelerometer isn't reporting, so the controller is assumed to be held with the stick facing up. Other grips may aim oddly."
                : "Gyro aim on " + who + ": gyro and accelerometer working (accelerometer " + (noteMagSum / noteAccOk).ToString("0") + " raw at rest).";
        }

        /// <summary>One reading: updates drift, "up" and the pitch axis, then adds the turn.</summary>
        void Step(ref MotionSample s, float dt, bool sideways, bool recenter, ref float yaw, ref float pitch)
        {
            float gx = s.Gx * DpsPerUnit, gy = s.Gy * DpsPerUnit, gz = s.Gz * DpsPerUnit;
            // The accelerometer is only used for its direction, so its scale doesn't matter. Readings near zero
            // mean it isn't reporting; then "up" is assumed to be out of the face (stick facing up).
            float amRaw = (float)Math.Sqrt((float)s.Ax * s.Ax + (float)s.Ay * s.Ay + (float)s.Az * s.Az);
            bool accOk = amRaw > MinAccelRaw;
            float ax = accOk ? s.Ax / amRaw : 0, ay = accOk ? s.Ay / amRaw : 0, az = accOk ? s.Az / amRaw : 0;
            Note(amRaw, accOk);
            if (accOk) dbgAccOk++;
            float rawDps = (float)Math.Sqrt(gx * gx + gy * gy + gz * gz);
            if (rawDps > dbgMaxDps) dbgMaxDps = rawDps;
            if (!hasGrav)
            {
                if (accOk) { grav[0] = ax; grav[1] = ay; grav[2] = az; }
                else { grav[0] = 0; grav[1] = 0; grav[2] = 1; }
                accAvg[0] = ax; accAvg[1] = ay; accAvg[2] = az;
                gyroAvg[0] = gx; gyroAvg[1] = gy; gyroAvg[2] = gz;
                accMagAvg = accOk ? amRaw : 0;
                hasGrav = true;
            }

            // Drift: when the gyro reads a small, steady rate and the accelerometer is steady, the controller
            // is lying still and that rate is drift. Learnt quickly at first, then slowly.
            float kAvg = dt / (0.3f + dt);
            float dax = ax - accAvg[0], day = ay - accAvg[1], daz = az - accAvg[2];
            accAvg[0] += dax * kAvg; accAvg[1] += day * kAvg; accAvg[2] += daz * kAvg;
            gyroAvg[0] += (gx - gyroAvg[0]) * kAvg; gyroAvg[1] += (gy - gyroAvg[1]) * kAvg; gyroAvg[2] += (gz - gyroAvg[2]) * kAvg;
            bool still = Math.Abs(gx - gyroAvg[0]) < 1.5f && Math.Abs(gy - gyroAvg[1]) < 1.5f && Math.Abs(gz - gyroAvg[2]) < 1.5f &&
                         Math.Abs(gx) < 12f && Math.Abs(gy) < 12f && Math.Abs(gz) < 12f &&
                         Math.Abs(dax) < 0.04f && Math.Abs(day) < 0.04f && Math.Abs(daz) < 0.04f;
            stillTime = still ? stillTime + dt : 0;
            if (stillTime > 0.5)
            {
                float kBias = dt / (biasSettled ? 2f : 0.25f);
                for (int i = 0; i < 3; i++) bias[i] += (gyroAvg[i] - bias[i]) * kBias;
                if (stillTime > 1.5) biasSettled = true;
            }
            float wx = gx - bias[0], wy = gy - bias[1], wz = gz - bias[2];

            // "Up" (a unit vector): turn the last estimate with the gyro (a fixed direction seen from a turning
            // controller turns the other way: d/dt up = -w × up), then pull it towards the accelerometer's
            // direction, gently while the controller is being shaken. "Reset gyro aim" pulls hard, re-syncing it.
            float rx = wx * RadPerDeg * dt, ry = wy * RadPerDeg * dt, rz = wz * RadPerDeg * dt;
            float ux = grav[0] - (ry * grav[2] - rz * grav[1]);
            float uy = grav[1] - (rz * grav[0] - rx * grav[2]);
            float uz = grav[2] - (rx * grav[1] - ry * grav[0]);
            if (accOk)
            {
                if (accMagAvg <= 0) accMagAvg = amRaw;
                float ratio = amRaw / accMagAvg;
                bool steady = ratio > 0.85f && ratio < 1.15f;
                if (steady) accMagAvg += (amRaw - accMagAvg) * (dt / (2f + dt));
                float kAcc = recenter ? dt / (0.05f + dt) : steady ? dt / (0.5f + dt) : dt / (3f + dt);
                ux += (ax - ux) * kAcc;
                uy += (ay - uy) * kAcc;
                uz += (az - uz) * kAcc;
            }
            float um = (float)Math.Sqrt(ux * ux + uy * uy + uz * uz);
            if (um < 0.1f) { ux = 0; uy = 0; uz = 1; um = 1; } // lost: assume face up
            ux /= um; uy /= um; uz /= um;
            grav[0] = ux; grav[1] = uy; grav[2] = uz;
            UpdatePitchAxis(ux, uy, uz, sideways);

            if (recenter)
            {
                Array.Clear(smYaw, 0, SmoothWindow);
                Array.Clear(smPitch, 0, SmoothWindow);
                ClearMovement();
                return;
            }

            float yawRate = wx * ux + wy * uy + wz * uz;
            float pitchRate = wx * right[0] + wy * right[1] + wz * right[2];

            // Twisting is turning around the pointing direction (level, at right angles to "up" and the pitch
            // axis). A real twist is never perfectly clean, and its leftover would aim up/down (the right stick's
            // dead-zone jump and curve make even a little of it obvious), so a mostly-twisting movement doesn't aim.
            float fx = right[1] * uz - right[2] * uy, fy = right[2] * ux - right[0] * uz, fz = right[0] * uy - right[1] * ux;
            float roll = Math.Abs(wx * fx + wy * fy + wz * fz);
            if (roll > TightDps)
            {
                float ratio = (float)Math.Sqrt(yawRate * yawRate + pitchRate * pitchRate) / roll;
                float keep = Math.Max(0f, Math.Min(1f, (ratio - RollLo) / (RollHi - RollLo)));
                yawRate *= keep;
                pitchRate *= keep;
            }

            // Slow movement is spread over the last few readings; fast movement passes straight through. Only
            // the slow part of each reading goes into the average, so stopping after a fast turn doesn't
            // overshoot. Then what's left of the noise at rest is shrunk.
            // The Smoothing setting scales the speeds and the averaging time; at 0 every reading passes as it is.
            float strength = smoothScale;
            float mag = (float)Math.Sqrt(yawRate * yawRate + pitchRate * pitchRate);
            // Shake (see ShakeSeconds): the speed counts only as far as the recent movement went somewhere, and
            // a shaking hand is averaged for longer. A big turn stays fast even while reversing.
            float speed = mag, shake = 0;
            if (strength > 0)
            {
                mvYaw[mvIndex] = yawRate * dt;
                mvPitch[mvIndex] = pitchRate * dt;
                mvDt[mvIndex] = dt;
                mvIndex = (mvIndex + 1) % SmoothWindow;
                float netYaw = 0, netPitch = 0, path = 0, span = 0;
                for (int k = 1; k <= SmoothWindow && span < ShakeSeconds; k++)
                {
                    int i = (mvIndex - k + SmoothWindow) % SmoothWindow;
                    if (mvDt[i] <= 0) break;
                    netYaw += mvYaw[i];
                    netPitch += mvPitch[i];
                    path += (float)Math.Sqrt(mvYaw[i] * mvYaw[i] + mvPitch[i] * mvPitch[i]);
                    span += mvDt[i];
                }
                float went = path > 1e-4f ? (float)Math.Sqrt(netYaw * netYaw + netPitch * netPitch) / path : 1f;
                speed = mag * went;
                shake = Math.Max(0f, Math.Min(1f, (ShakeHi - went) / (ShakeHi - ShakeLo)));
            }
            float direct = strength <= 0 ? 1f : Math.Max(0f, Math.Min(1f, (speed - SmoothLoDps * strength) / ((SmoothHiDps - SmoothLoDps) * strength)));
            smYaw[smIndex] = yawRate * (1f - direct);
            smPitch[smIndex] = pitchRate * (1f - direct);
            smIndex = (smIndex + 1) % SmoothWindow;
            // Newer readings weigh more (newest win, oldest 1): it lags about a third of the window behind
            // instead of half, for nearly the same steadiness.
            int win = smWin + (int)Math.Round((shWin - smWin) * shake);
            float avgYaw = 0, avgPitch = 0;
            for (int k = 1; k <= win; k++)
            {
                int i = (smIndex - k + SmoothWindow) % SmoothWindow;
                float w = win - k + 1;
                avgYaw += smYaw[i] * w;
                avgPitch += smPitch[i] * w;
            }
            float norm = 2f / (win * (win + 1));
            yawRate = yawRate * direct + avgYaw * norm;
            pitchRate = pitchRate * direct + avgPitch * norm;
            float m2 = (float)Math.Sqrt(yawRate * yawRate + pitchRate * pitchRate);
            float tight = Math.Min(TightMaxDps, TightDps * strength);
            if (m2 < tight)
            {
                yawRate *= m2 / tight;
                pitchRate *= m2 / tight;
            }

            yaw += yawRate * dt;
            pitch += pitchRate * dt;
        }

        void ClearMovement()
        {
            Array.Clear(mvYaw, 0, SmoothWindow);
            Array.Clear(mvPitch, 0, SmoothWindow);
            Array.Clear(mvDt, 0, SmoothWindow);
        }

        /// <summary>
        /// Pitch axis = the controller's own left-to-right axis (the stick's left/right), made level. It stays
        /// level when you tilt the top towards or away from you, upright or flat, and a steering-wheel twist
        /// turns around neither axis, so twisting doesn't aim.
        /// </summary>
        void UpdatePitchAxis(float ux, float uy, float uz, bool sideways)
        {
            // Joy-Con 2 axes, measured (gyro log): Z comes out of the face (gravity reads +Z with the stick facing
            // up), X is the axis you tilt around to aim up/down, Y is the steering-wheel twist. Linked to a left
            // Joy-Con this used Z, which points straight up in that grip, so the last axis was kept instead (close
            // to Y) and a steering-wheel twist aimed up/down. The grip is the same linked or on its own.
            float lx = source != null && source.IsLeft ? -1 : 1, ly = 0, lz = 0;
            float lu = lx * ux + ly * uy + lz * uz;
            float rx = lx - lu * ux, ry = ly - lu * uy, rz = lz - lu * uz;
            float rm = (float)Math.Sqrt(rx * rx + ry * ry + rz * rz);
            if (rm < 0.2f) return; // controller on its side: keep the last pitch axis
            right[0] = rx / rm; right[1] = ry / rm; right[2] = rz / rm;
        }
    }
}
