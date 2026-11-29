# Steering wheel and force feedback

Back to the [README](../README.md).

Options > Wheel (`WheelInput`, `scripts/wheel_input.gd`; the tab `scripts/wheel_tab.gd`): the box "Steering wheel and
force feedback enabled" (unticked: no wheel read and no force feedback, the helper program stopped, the rest of the tab
hidden), then:

- **Device**: "Automatic" takes the first device whose name looks like a wheel (Logitech G29 / G920 / G923, Driving Force, Formula
  Force, Thrustmaster, Fanatec, Moza…; `WHEEL_NAME`), never a pad (a pad taken for the wheel lost its buttons); or a
  device by its name. The list offers only the devices that may be a wheel (`WheelInput.can_be_wheel`): a name that
  looks like a wheel's, or a device Godot does not know as a pad (`Input.is_joy_known`: the Xbox and PlayStation pads,
  mapped to the standard buttons, are left out); a saved choice of a pad is passed over.
- Each row: the steering's axis and its **Reversed** box; the throttle's and brake's axes (let go of the pedal when
  choosing: its rest is read then, pressed down going to the other end). **Detect** (suggested when the wheel is
  switched on before any setup): turn the wheel to the right, or press the pedal (3 s: the axis that moved most, its
  value at rest and pressed down; a pedal never takes the steering's axis, nor the brake the throttle's).
- **The wheel's buttons**, each by Detect (press the button: 5 s; a button still held when it begins is not taken):
  gear up, gear down, Start / pause (`r4_menu`), confirm (`ui_accept`), back (`ui_cancel`), the view (`r4_view`), the
  rear view (`r4_rear_view`), the HUD on / off (`r4_hud`), the menus' up, down, left, right (`ui_up`…; by default the d-pad's buttons 11 to 14,
  as Godot gives a wheel's hat), the car pages' decals (`r4_paint`, a pad's X) and gearbox (`r4_gearbox`, Y)
  (`WheelInput.buttons`, `BUTTON_ACTIONS`). The gear buttons are also L2 / R2 in the
  menus (down `r4_maker_prev`, up `r4_maker_next`: the car picker's team). A wheel's other buttons do nothing.
- **Wheel rotation** (addition), 180 to 900 degrees lock to lock (900 by default), full lock at half of it each way
  (`WheelInput.degrees`). On Linux it is written to the wheel's driver (hid-logitech's sysfs `range` of the wheel's
  HID device, found by its vendor and product, `apply_range`, read back): the wheel's own stops move there. Writing
  that file usually needs a udev rule giving the user write access, for example `ACTION=="bind", SUBSYSTEM=="hid",
  DRIVER=="logitech", RUN+="/bin/chmod 666 /sys%p/range"`. Otherwise (Windows, no rights, a driver
  without that file: Thrustmaster or Fanatec without their own Linux driver, direct-drive wheels…) the rotation is
  made in software, from **Rotation set in the wheel's driver** (shown only then; 180 to 2520 degrees, 900 by default,
  a Logitech's; `driver_degrees`: what the wheel's own software or the wheel itself is set to): full lock at
  `degrees / 2` each way, i.e. `degrees / driver_degrees` of the axis (`rotation_scale`; the rotation at most the
  driver's), turning further gives nothing more, and the end stops (below) sit at that full lock. The label says
  which is in use.
- The wheel's whole travel gives full steering (the game's Jog Con sensitivity is left out).
- **Curves** (not in the game), a slider for each axis, 0 to 2, 1 linear, higher quicker (below 1 finer near the
  centre / at the start of the travel): the exponent `2^(1 - slider)`, 2 to 0.5, gives the steering
  `sign(v) × |v|^exponent` and the throttle and brake `p^exponent` of their 0..1 travel.
- **Steering dead zone** (addition), 0 to 20 % of the steering at the centre (`WheelInput.steer_deadzone`, after
  the rotation): nothing until past it, then the rest of the travel the whole 0..1 (before the curve).
- **Pedals' dead zones** (not in the game), 0 to 30 % of each pedal's travel from its rest: nothing until past it,
  then the rest of the travel the whole 0..1 (before the curve).
- **Force feedback**: on / off, the overall strength, then each effect's own (0 to 200 %, times the overall; not in
  the game, whose Jog Con has one force setting): the pull back to the centre (all of it), the rumble strips' shake, a hit's shake, the hold while the car is stopped (`WheelInput.force_kind` tells
  which `game_force` gave that frame, in its order: stopped over the shakes over the pull). Pushed past full, the
  force is clamped. The pull's parts, each 0 to 200 % (100 % the game's; `pull_parts`): the centring by speed and
  steering, the braking's share (taken from it), the drift's softening (its cosine of twice the slip angle: 0 none,
  200 % twice the cut), the random 0 to 3 taken off a strong pull. The **minimum force** (0 to 30 %, not the
  hold): a push however small starts there, the rest of the range scaled above it (a wheel's gears and belts swallow
  the smallest forces); none stays none. The **end stops** (0 to 100 % of full, not times the strength; 100 % by
  default; not in the game): over the last 3 % of the axis each way (the driver's range's ends) a push back to the
  centre rising to it, over the game's force when stronger (a strong pull near full lock drowned the wheel's own
  stops); a lower overall strength or pull leaves them standing out more. The braking's share (cars whose record has it, `e[5] > 0`, half of them) is added by the game to
  the signed pull, so it pushed the Jog Con one way: a wheel pulled to the right (up to 4 of 15) while braking to a
  stop, the wheel straight; here it only lessens the pull, towards no force.
- Live: the steering and pedals as the race reads them, the device's raw axes (0 to 9) and the buttons held, to see
  which axis is which.

A wheel is seldom known as a gamepad: its axes come raw, in its own order (most often the wheel on axis 0, then the
pedals, each resting at one end of its travel: +1 or -1), where a pad has its left stick on 0 / 1, its right stick on
2 / 3 and its triggers on 4 / 5. Read as a pad, the pedals turned the race's camera (the right stick), held a menu
direction or a trigger. So while the wheel is on, its device's axes are read as the wheel's only (`pad_axis`: the race's
camera, the VS BATTLE's, the car picker's, the menus' stick and triggers, the pad's own steering and triggers give
nothing from it); its buttons are still read as a pad's (the race's actions, the menus). A device whose name looks
like a wheel (`WHEEL_NAME`: Logitech G25 / G29 / G920…, Thrustmaster, Fanatec, Moza…) is gated the same while the wheel
is off: a G25's clutch (axis 1, the left stick's Y) held the menus' down. The menus' directions (`ui_left`…`ui_down`)
have no axis of Godot's left stick at all (`PadInput.setup_actions`): MenuStick gives the stick's presses; the axis
held the action itself, which the race's pause reads (`Input.is_action_just_pressed`), so a pedal resting on axis 1
left the keyboard's arrows nothing to press in the pause.

Godot reads an axis 0 until its first event, and none comes for an axis at rest: a pedal resting at an end (+1 or -1)
read half pressed until it was first moved (the brake half on at a race's start, the throttle short of full). An
axis not heard yet (`WheelInput.heard`) is read at rest; the detection takes a pedal not heard at its start as
resting where it is let go (its lowest and highest values: pressed down is the end furthest from the rest); chosen by
hand before it is heard, the pedal is taken as resting at +1 and the hint asks to press it once and choose it again.

A wheel is no pad. Its buttons come by their raw number, which is a pad's button too (3 Y and 4 Back: the view, 6
Start: the pause…): read as a pad's, a gear changed the view and the wheel's own Start was anything but. So while a
wheel is connected (`owns`: on, or named like one) every action's pad button becomes one event for each other pad, and
the wheel's buttons give only the actions chosen for them (`WheelInput.sync_buttons`, InputMap; checked every frame by
MenuStick, set again when the wheels, their buttons or the pads change); the VS BATTLE's pad reads and menu buttons
the same (`PadInput.poll`, `PlayerInputs.menu_action`: a player whose pad is the wheel drives with it). The actions'
pad buttons are every pad's (`device` -1: an InputEvent's device is 0 by default, the first pad's only, so a wheel
connected before a pad left the pad's Start, or a pad before the wheel the wheel's, nothing).

The one-player races drive with the wheel only while player 1's input (OPTIONS > Input) is the wheel
itself (`PadInput.solo_wheel`): a pad, a keyboard or none chosen there, the wheel then unread, its
race buttons (the view, the rear view, the HUD: `RACE_BUTTONS`) no action's and its force off; in the menus the wheel's buttons
and the pads all work. The pause and its opening read the actions by their presses (`Race.pressed`, each device's
event): the actions' state is every device's together, so a wheel's button held (a shifter's gear) left a pad's
press nothing. In the VS BATTLE the force goes to the car of the player whose input is the wheel (`WheelInput.port`),
none when no one's is. The one-player races read player 1's pads (`PadInput.solo_pads`): the pad chosen in OPTIONS > Input; none for a
keyboard, the wheel or none chosen (the wheel drives alone: no pad's half of it, no vibration). Their buttons (by the pad layout), sticks and triggers, the camera's right
stick and the vibration are theirs only, never a wheel's (its force is its own); the keyboard is read always. A
wheel is never a pad. There is no automatic input (none by default: each player chooses one). A device chosen
is kept by its name (`PlayerInputs.device_choice`: "dev:<name>#<n>"), whatever order the devices come in.

The wheel is read like the game's **Jog Con** (pad type 0x40 of `FUN_8002961c`, steering `e[4] × 0x1800 / 1000`), the
pedals proportionally.

The **force feedback** is what the game sends to the Jog Con's motor each frame (end of `FUN_80022d0c`,
`FUN_8004bf74`): return to centre by speed and steering (softened in a drift, cut in the air, lessened by the
braking), shakes on the kerbs and after impacts, the wheel held (motor braked) when stopped, no force once past the finish line (the game no longer sets it then: the last
frame's, sent again every frame, held the wheel to a side); adjustable force, invertible direction, left / right test.
As Godot has no force feedback API, the game starts **`bin/r4_ffb`** (`tools/r4_ffb/r4_ffb.c`, SDL3 haptic: constant
force + damper; the wheel's own centring is turned off; SDL's HIDAPI drivers off (`SDL_HINT_JOYSTICK_HIDAPI`):
SDL 3.4's own Logitech driver set the wheel's range back to 900 degrees over the system driver's) and
writes it one line per frame. The hold when stopped is the damper; a wheel without one (the Linux driver of a
Logitech G25 / G27 / G29 has the constant force only: the helper's `FEAT` line after `OK`) gets it from the game, a
constant force against the steering's movement since the last tick, full at 1 % of the axis a tick
(`WheelInput.HOLD_SPEED`, `_hold_force`); held still, no force; without a line for 250 ms
(pause, crash), the force falls back to 0. Building the program (Linux, SDL3):

```
gcc -O2 tools/r4_ffb/r4_ffb.c $(pkg-config --cflags --libs sdl3) -o bin/r4_ffb
```

For Windows, `bin/r4_ffb.exe` (and the `bin/SDL3.dll` of SDL 3.4.18 it needs) is compiled from Linux with
[llvm-mingw](https://github.com/mstorsjo/llvm-mingw) and SDL's `SDL3-devel-…-mingw` package (`-mwindows`: no console
window when the game starts it):

```
x86_64-w64-mingw32-gcc -O2 -mwindows tools/r4_ffb/r4_ffb.c -I$SDL/x86_64-w64-mingw32/include \
    -L$SDL/x86_64-w64-mingw32/lib -lSDL3 -o bin/r4_ffb.exe
```

**The wheel's d-pad.** Godot gives a joystick's hat as buttons 11-14 (a pad's d-pad numbers), and a wheel's own
buttons 11-14 with the same numbers: on a Logitech G25 (19 buttons and more) its button 11 and the d-pad's up were one
button. `r4_ffb` also opens the wheel's joystick (by the same name, through SDL, which keeps hats and buttons apart)
and prints `JOY <buttons> <hats>`, then `PAD <hat> <buttons 11-14>` at each change; it runs with the force feedback
off too, for that. With it (`WheelInput.split`) buttons 11-14 are the d-pad's directions and `WheelInput.RAW` + 11..14
the wheel's own buttons 11-14 (OPTIONS > Wheel names them "d-pad up", "button 11"); the actions bound to them are
pressed and released from the helper's lines (`WheelInput.update_pad`, every frame from MenuStick: InputEventActions
of the wheel's device) instead of Godot's buttons 11-14 of the wheel, which are left out (`PlayerInputs.menu_action`
too). Without the helper, as before. Checked by `tests/wheel_dpad_test.gd` (the helper's `--dry` `DRYPAD` command).

The Jog Con's software end stops (its dial turns endlessly: `0x800a0178`) are not used, a wheel has its own.
