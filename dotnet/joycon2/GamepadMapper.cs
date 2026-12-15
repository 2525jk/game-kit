using System;

namespace JoyCon2Compat
{
    /// <summary>Turns Switch 2 controller state into Xbox 360 reports.</summary>
    public static class GamepadMapper
    {
        /// <summary>
        /// A full controller: a Pro Controller 2 (left == right), or a Joy-Con pair where either half
        /// may be missing.
        /// </summary>
        public static XusbReport Full(JoyCon left, JoyCon right, Config cfg)
        {
            // Each controller's buttons and sticks come from one report (see JoyCon.ReadInput).
            uint lb = 0, rb = 0;
            float llx = 0, lly = 0, rrx = 0, rry = 0, unused;
            if (left != null) left.ReadInput(out lb, out llx, out lly, out rrx, out rry);
            if (right != null && right != left) right.ReadInput(out rb, out unused, out unused, out rrx, out rry);
            uint b = Btn.Remap(lb | rb);
            var r = new XusbReport();

            if (cfg.LabelLayout)
            {
                Map(ref r, b, Btn.A, XusbButton.A);
                Map(ref r, b, Btn.B, XusbButton.B);
                Map(ref r, b, Btn.X, XusbButton.X);
                Map(ref r, b, Btn.Y, XusbButton.Y);
            }
            else
            {
                Map(ref r, b, Btn.B, XusbButton.A);
                Map(ref r, b, Btn.A, XusbButton.B);
                Map(ref r, b, Btn.Y, XusbButton.X);
                Map(ref r, b, Btn.X, XusbButton.Y);
            }
            Map(ref r, b, Btn.Up, XusbButton.DpadUp);
            Map(ref r, b, Btn.Down, XusbButton.DpadDown);
            Map(ref r, b, Btn.Left, XusbButton.DpadLeft);
            Map(ref r, b, Btn.Right, XusbButton.DpadRight);
            Map(ref r, b, Btn.L, XusbButton.LeftShoulder);
            Map(ref r, b, Btn.R, XusbButton.RightShoulder);
            Map(ref r, b, Btn.Minus, XusbButton.Back);
            Map(ref r, b, Btn.Plus, XusbButton.Start);
            Map(ref r, b, Btn.LStick, XusbButton.LeftThumb);
            Map(ref r, b, Btn.RStick, XusbButton.RightThumb);
            // Pro Controller 2 back buttons: GL/GR act as extra stick clicks.
            Map(ref r, b, Btn.GL, XusbButton.LeftThumb);
            Map(ref r, b, Btn.GR, XusbButton.RightThumb);
            r.LeftTrigger = (b & Btn.ZL) != 0 ? (byte)255 : (byte)0;
            r.RightTrigger = (b & Btn.ZR) != 0 ? (byte)255 : (byte)0;

            if (left != null) SetStick(llx, lly, cfg.InvertLeftY, cfg, out r.ThumbLX, out r.ThumbLY);
            if (right != null) SetStick(rrx, rry, cfg.InvertRightY, cfg, out r.ThumbRX, out r.ThumbRY);
            return r;
        }

        /// <summary>A single Joy-Con 2 held horizontally (rail with SL/SR facing away from you).</summary>
        public static XusbReport Sideways(JoyCon jc, Config cfg)
        {
            uint b;
            float lx, ly, rx, ry;
            jc.ReadInput(out b, out lx, out ly, out rx, out ry);
            b &= ~Btn.ModeButtons;
            var r = new XusbReport();
            if (jc.IsLeft)
            {
                // Rotated a quarter turn counter-clockwise: stick on the left, arrow buttons on the right.
                // Home mode, arrows by position: left (Up) → SL (LB), top (Right) → SR (RB),
                // bottom (Left) → L (LT), right (Down) → ZL (RT).
                b = Btn.FaceSwap(b, Btn.Up, Btn.Right, Btn.Left, Btn.Down, Btn.L_SL, Btn.L_SR, Btn.L, Btn.ZL);
                Map(ref r, b, Btn.Left, XusbButton.A);
                Map(ref r, b, Btn.Down, XusbButton.B);
                Map(ref r, b, Btn.Up, XusbButton.X);
                Map(ref r, b, Btn.Right, XusbButton.Y);
                Map(ref r, b, Btn.L_SL, XusbButton.LeftShoulder);
                Map(ref r, b, Btn.L_SR, XusbButton.RightShoulder);
                Map(ref r, b, Btn.Minus, XusbButton.Start);
                Map(ref r, b, Btn.LStick, XusbButton.LeftThumb);
                r.LeftTrigger = (b & Btn.L) != 0 ? (byte)255 : (byte)0;
                r.RightTrigger = (b & Btn.ZL) != 0 ? (byte)255 : (byte)0;
                SetStick(-ly, lx, cfg.InvertLeftY, cfg, out r.ThumbLX, out r.ThumbLY);
            }
            else
            {
                // Rotated a quarter turn clockwise: stick on the left, A/B/X/Y on the right.
                // A/B/X/Y stay as they are in Home mode (it only changes the arrow buttons).
                Map(ref r, b, Btn.A, XusbButton.A);
                Map(ref r, b, Btn.X, XusbButton.B);
                Map(ref r, b, Btn.B, XusbButton.X);
                Map(ref r, b, Btn.Y, XusbButton.Y);
                Map(ref r, b, Btn.R_SL, XusbButton.LeftShoulder);
                Map(ref r, b, Btn.R_SR, XusbButton.RightShoulder);
                Map(ref r, b, Btn.Plus, XusbButton.Start);
                Map(ref r, b, Btn.C, XusbButton.Back);
                Map(ref r, b, Btn.RStick, XusbButton.LeftThumb);
                r.LeftTrigger = (b & Btn.R) != 0 ? (byte)255 : (byte)0;
                r.RightTrigger = (b & Btn.ZR) != 0 ? (byte)255 : (byte)0;
                SetStick(ry, -rx, cfg.InvertLeftY, cfg, out r.ThumbLX, out r.ThumbLY);
            }
            return r;
        }

        /// <summary>
        /// Converts the Xbox-layout result to a DualShock 4 report (Cross = Xbox A position, and so on),
        /// adding motion data from the given controller when it has any.
        /// </summary>
        public static Ds4Report ToDs4(XusbReport x, JoyCon motion, Config cfg, short[] gyroBuf, short[] accelBuf)
        {
            var d = Ds4Report.Neutral();
            ushort b = 0;
            if ((x.Buttons & XusbButton.A) != 0) b |= Ds4Button.Cross;
            if ((x.Buttons & XusbButton.B) != 0) b |= Ds4Button.Circle;
            if ((x.Buttons & XusbButton.X) != 0) b |= Ds4Button.Square;
            if ((x.Buttons & XusbButton.Y) != 0) b |= Ds4Button.Triangle;
            if ((x.Buttons & XusbButton.LeftShoulder) != 0) b |= Ds4Button.L1;
            if ((x.Buttons & XusbButton.RightShoulder) != 0) b |= Ds4Button.R1;
            if ((x.Buttons & XusbButton.Back) != 0) b |= Ds4Button.Share;
            if ((x.Buttons & XusbButton.Start) != 0) b |= Ds4Button.Options;
            if ((x.Buttons & XusbButton.LeftThumb) != 0) b |= Ds4Button.L3;
            if ((x.Buttons & XusbButton.RightThumb) != 0) b |= Ds4Button.R3;
            if (x.LeftTrigger > 0) b |= Ds4Button.L2;
            if (x.RightTrigger > 0) b |= Ds4Button.R2;
            bool up = (x.Buttons & XusbButton.DpadUp) != 0, down = (x.Buttons & XusbButton.DpadDown) != 0;
            bool left = (x.Buttons & XusbButton.DpadLeft) != 0, right = (x.Buttons & XusbButton.DpadRight) != 0;
            int hat = up ? (right ? 1 : left ? 7 : 0) : down ? (right ? 3 : left ? 5 : 4) : right ? 2 : left ? 6 : 8;
            d.Buttons = (ushort)(b | hat);
            if ((x.Buttons & XusbButton.Guide) != 0) d.Special |= Ds4Button.SpecialPs;
            d.TriggerL = x.LeftTrigger;
            d.TriggerR = x.RightTrigger;
            d.ThumbLX = AxisByte(x.ThumbLX);
            d.ThumbLY = (byte)(255 - AxisByte(x.ThumbLY));
            d.ThumbRX = AxisByte(x.ThumbRX);
            d.ThumbRY = (byte)(255 - AxisByte(x.ThumbRY));
            d.Battery = 0x0B; // "charging, full", so Steam does not warn about a low battery

            if (motion != null && motion.GetMotionRaw(accelBuf, gyroBuf))
            {
                // Both report gyro at 2000 dps full scale, so values pass straight through.
                // The DS4 accelerometer uses 8192 per g, the Joy-Con 2 4096 per g.
                d.GyroX = Sign(gyroBuf[0], cfg.MotionInvertX);
                d.GyroY = Sign(gyroBuf[1], cfg.MotionInvertY);
                d.GyroZ = Sign(gyroBuf[2], cfg.MotionInvertZ);
                d.AccelX = Sign(Clamp16(accelBuf[0] * 2), cfg.MotionInvertX);
                d.AccelY = Sign(Clamp16(accelBuf[1] * 2), cfg.MotionInvertY);
                d.AccelZ = Sign(Clamp16(accelBuf[2] * 2), cfg.MotionInvertZ);
            }
            return d;
        }

        static byte AxisByte(short v) { return (byte)((v + 32768) >> 8); }

        static short Clamp16(int v) { return (short)Math.Max(short.MinValue, Math.Min(short.MaxValue, v)); }

        static short Sign(short v, bool invert) { return invert ? (short)Math.Max(-32767, -v) : v; }

        static void Map(ref XusbReport r, uint buttons, uint from, ushort to)
        {
            if ((buttons & from) != 0) r.Buttons |= to;
        }

        static void SetStick(float x, float y, bool invertY, Config cfg, out short ox, out short oy)
        {
            ApplyDeadzone(ref x, ref y, cfg.Deadzone);
            if (invertY) y = -y;
            ox = (short)Math.Round(x * 32767f);
            oy = (short)Math.Round(y * 32767f);
        }

        /// <summary>Radial dead zone that rescales the remaining range back to 0..1.</summary>
        public static void ApplyDeadzone(ref float x, ref float y, float deadzone)
        {
            float mag = (float)Math.Sqrt(x * x + y * y);
            if (mag <= deadzone || mag <= 0f)
            {
                x = 0; y = 0;
                return;
            }
            float scaled = Math.Min(1f, (mag - deadzone) / (1f - deadzone));
            x = Math.Max(-1f, Math.Min(1f, x / mag * scaled));
            y = Math.Max(-1f, Math.Min(1f, y / mag * scaled));
        }
    }
}
