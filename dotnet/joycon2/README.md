# Joy-Con 2 over Bluetooth LE (C#)

The protocol layer of [JoyCon2Compat](https://github.com/2525jk/JoyCon2Compat): connect to
Nintendo Switch 2 Joy-Con 2 (L/R) and Pro Controller 2 from Windows, read buttons, sticks
and motion, drive rumble and lights, and present them as virtual Xbox 360 / DS4 pads.

- `JoyCon.cs`: the controller (WinRT `Windows.Devices.Bluetooth`).
- `GyroAim.cs`: motion to aiming.
- `ViGEmBus.cs`: virtual gamepads through the ViGEmBus driver, with no client DLL.
- `GamepadMapper.cs`: controller state to pad reports.
- `WinRt.cs`: `await` helpers so it compiles with the `csc.exe` that ships with Windows.

Namespace `JoyCon2Compat`. Windows 10/11 only; the app's `build.cmd` shows the compiler
flags and WinMetadata references. These files are a reference copy: the app's repo stays
their home, and they weren't compiled as a separate unit here.

Protocol credits: ndeadly/switch2_controller_research, TheFrano/joycon2cpp. MIT, see LICENSE.
