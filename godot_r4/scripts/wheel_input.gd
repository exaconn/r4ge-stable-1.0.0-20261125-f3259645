## A steering wheel as the game's Jog Con, and its force feedback (OPTIONS > Input > Steering wheel).
##
## Input: the wheel's axis gives the steering byte with the Jog Con's pad type (0x40: FUN_8002961c's pad kind 1,
## the lock e[4] * 0x1800 / 1000 of FUN_80022d0c, as the neGcon's), the wheel's whole travel for full lock (the
## game's Jog Con sensitivity, 0x800a0170, which divides its dial's turn, left out); the pedals give the throttle and brake bytes in proportion
## (each calibrated: its axis, its value at rest, its value pressed down); two buttons the gears. Each axis is
## detected (turned or pressed: WheelTab) or chosen by hand, reversed if need be.
##
## A wheel is seldom known as a gamepad: its axes come raw, in its own order (the wheel 0, then the pedals, each
## resting at one end of its travel), where a pad has its sticks and triggers. Read as a pad, a wheel's pedals
## turned the race's camera (the right stick's axes), held a menu direction (the left stick's) or the triggers;
## so while the wheel is on, its device's axes are read as the wheel's only (pad_axis), its buttons still as a
## pad's; a device whose name looks like a wheel (WHEEL_NAME) the same while the wheel is off (a G25's clutch, its
## axis 1, held the menus' down). The device "" is the first pad whose name looks like a wheel, else the first pad.
##
## Force feedback: the game drives the Jog Con's motor every frame (end of FUN_80022d0c, the player's car): a
## direction and a strength 0-15:
## - the steering's pull back to the centre: min(speed, top speed << 3) * 0x14 / (top speed << 3) * steer / lock,
##   less a share of the braking (0x1de) when the car's record allows (e[5] > 0: the game adds it to the signed pull,
##   which pushed one way, to the right, the wheel straight; here it only lessens the pull), or in a drift scaled by the
##   cosine of twice the slip angle (clamped to 0x200); a random 0-3 off above 11; nothing in the air;
## - over it the shakes: on the rumble strips (0x1a7) 13 the way the body bounces (0x1b6), after a hit (shake
##   0x1a5 >= 0x10, not a landing) |0x1a2| / 10 (15 from 0x96) turning about every 4 frames;
## - the car stopped: direction 0 strength 15, which FUN_8004bf74 sends as the motor braked (0x30: the wheel held);
## FUN_8004bf74 scales the strength by the Jog Con force setting (0x800ad70a, / 2): here `ff_gain`.
## A wheel's motor is driven by tools/r4_ffb (SDL3's haptic API: Godot has none), started here and fed a line per
## frame on its standard input: a constant force (direction 1 to the right, 2 to the left, + `ff_invert`) and a
## damper for the brake. The Jog Con's own dial limits (0x800a0178: the motor braked past the lock) are left out:
## a wheel has its stops.
class_name WheelInput
extends RefCounted

static var enabled := false
static var device_name := ""                    # the wheel (Input.get_joy_name), "" found by its name (device())
static var steer_axis := 0
static var steer_invert := false
static var pedal_axis := [-1, -1]                # throttle, brake: -1 none until detected (the buttons, triggers)
static var pedal_rest := [-1.0, -1.0]
static var pedal_full := [1.0, 1.0]
static var gear_buttons := [-1, -1]              # up, down: -1 none
## The wheel's own buttons (its raw numbers, -1 none; Detect in OPTIONS > Wheel), and the actions each gives: a wheel
## is no pad, its buttons have no pad's meaning (sync_buttons).
## The directions (the menus') are by default the d-pad's buttons as Godot gives a wheel's hat (11 to 14).
const BUTTON_ACTIONS := {"start": ["r4_menu"], "accept": ["ui_accept"], "back": ["ui_cancel"], "view": ["r4_view"],
	"rear": ["r4_rear_view"], "up": ["ui_up"], "down": ["ui_down"], "left": ["ui_left"], "right": ["ui_right"],
	"decals": ["r4_paint"], "gearbox": ["r4_gearbox"], "hud": ["r4_hud"]}   # (the car pages' decal row and gearbox: the menus')
const BUTTONS_DEFAULT := {"start": -1, "accept": -1, "back": -1, "view": -1, "rear": -1, "up": JOY_BUTTON_DPAD_UP,
	"down": JOY_BUTTON_DPAD_DOWN, "left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT, "decals": -1, "gearbox": -1,
	"hud": -1}
static var buttons := BUTTONS_DEFAULT.duplicate()
## The race's own (not the menus'): the wheel's only while it drives (sync_buttons).
const RACE_BUTTONS := ["view", "rear", "hud"]
static var ff_enabled := true
static var port := 0                             # the car whose force it plays (its 0x218 & 1: the LINK BATTLE's guest 1)
static var ff_gain := 1.0
## The minimum force (0..0.3 of full): a push however small starts there, the rest scaled above it (a wheel's gears
## and belts swallow the smallest). Not the hold. Not in the game.
static var ff_min := 0.0
## The end stops (0..1 of full, not times ff_gain): over the last STOP_ZONE of the axis each way (the driver's range's
## ends), a push back to the centre rising to this, over the game's force when stronger (a strong pull, near full lock
## too, drowned the wheel's own stops). Not in the game (the Jog Con's dial limits, 0x800a0178, are its own).
static var ff_stops := 1.0
const STOP_ZONE := 0.03
static var ff_invert := false
## The wheel's rotation, lock to lock (180 to 900 degrees; OPTIONS > Wheel), full lock at half of it each way. Set in
## the wheel's driver where it can be (Linux: the hid-logitech driver's sysfs `range`, apply_range: the wheel's stops
## then there), else made here: the rotation the driver is set to (driver_degrees, 180 to 2520; OPTIONS > Wheel, shown
## only then: 900 by default, a Logitech's), the axis's share driver_degrees / degrees giving full lock, the end stops
## (_stops) there.
static var degrees := 900.0
static var driver_degrees := 900.0
static var hw_range := false     # the rotation set in the driver (apply_range)
static var range_path := ""      # its sysfs file, "" none
## Each axis's response curve, an exponent 0.5 to 2 (1 linear; above 1 finer near the centre / the start of the
## travel, below 1 quicker; the tab's slider 0 to 2 is 1 - log2 of it: higher quicker): the steering, the throttle
## and brake. Not in the game (the Jog Con's dial is linear).
static var steer_curve := 1.0
## The steering's dead zone at the centre (0..0.2 of the steering, after the rotation): nothing until past it, then
## the rest of the travel the whole 0..1 (before the curve), for a wheel whose centre is not quite still.
static var steer_deadzone := 0.0
## Each pedal's dead zone (0..0.3 of its travel from its rest: nothing until past it, then all of the rest). Not in
## the game.
static var pedal_deadzone := [0.0, 0.0]
static var pedal_curve := [1.0, 1.0]
## Each force feedback effect's strength (times ff_gain, 0..2): the steering's pull back to the centre (and the
## drift's, the braking's), the rumble strips' shake, a hit's shake, the hold while the car is stopped. Not in the
## game (its one force setting).
const EFFECTS := ["pull", "kerb", "hit", "hold"]
static var ff_effects := {"pull": 1.0, "kerb": 1.0, "hit": 1.0, "hold": 1.0}
## The pull's parts (0..2, 1 the game's): the centring by speed and steering, the braking's share (taken from it),
## the drift's softening (its cosine of twice the slip angle: 0 none, 2 twice the cut), the random 0-3 off a strong
## pull. Not in the game.
const PULL_PARTS := ["centre", "brake", "drift", "jitter"]
static var pull_parts := {"centre": 1.0, "brake": 1.0, "drift": 1.0, "jitter": 1.0}

## Set by the race while the player drives (not the replay, the demonstration, the pause).
static var active := false
static var status := "not started"
## tools/r4_ffb's arguments (tests: ["--dry"], no device, every force echoed) and its last lines.
static var helper_args: PackedStringArray = []
static var replies: Array[String] = []

## Tests: a device of their own (no pad in the sandbox): {"axes": [floats], "buttons": [], "name": ""}.
static var fake := {}

## A wheel's name (Input.get_joy_name), for the device "": the makers' and the common words.
const WHEEL_NAME := "(?i)wheel|racing|driving force|formula force|momo|\\bg(2[3579]|9[0-9]{2})\\b|thrustmaster|\\bt[ -]?(1[5-8]0|248|300|500|gt|mx)|tmx|fanatec|moza|simucube|simagic|cammus"

static var _rng := RandomNumberGenerator.new()   # its own (the game's rand(): the car's would move the physics)
static var _pipe: FileAccess
static var lines := 0            # lines written to the helper (StutterLog)
static var _pid := -1
static var _out := ""
static var _dir := 0
static var _strength := 0
static var _kind := "pull"       # this frame's force, which effect (EFFECTS)
## The helper's wheel has a damper (its FEAT line): else the hold is made here, a constant force against the wheel's
## turning (the Linux driver of a Logitech G25 / G27 / G29 has the constant force only).
static var damper := false
static var _hold_prev := NAN     # the steering's position the last hold frame (NAN: not holding)
## The emulated hold: full strength against a turn of this much of the axis a tick (30 Hz: on a 900-degree wheel
## about 80 degrees a second).
const HOLD_SPEED := 0.01
static var _prev_buttons := [false, false]
static var _wheel_names := {}     # a device's name -> it looks like a wheel's (named_wheel)
static var _heard := {}           # device * 64 + axis -> true: the axis has given a value (heard)
static var _heard_pads: Array[int] = []   # the pads connected when _heard was last checked
static var _button_events := {}  # action -> its pad buttons as setup_actions gave them (every device's)
static var _button_sig := []     # what the actions' pad buttons were last set for (sync_buttons)

## The wheel's d-pad apart from its buttons 11-14. Godot gives a joystick's hat as buttons 11-14 (a pad's d-pad),
## the numbers of its own buttons 11-14 too (a Logitech G25 has 19 or more): one press of either read as the other.
## tools/r4_ffb opens the wheel's joystick through SDL, which keeps them apart, and reports them (PAD lines): then
## (split) buttons 11-14 are the d-pad's directions (HAT_BIT) and RAW + 11..14 the wheel's own buttons 11-14, both
## read from the helper, never from Godot's buttons 11-14 of the wheel.
const HAT_BIT := {JOY_BUTTON_DPAD_UP: 1, JOY_BUTTON_DPAD_RIGHT: 2, JOY_BUTTON_DPAD_DOWN: 4, JOY_BUTTON_DPAD_LEFT: 8}
const RAW := 100
const DPAD_NAMES := {JOY_BUTTON_DPAD_UP: "d-pad up", JOY_BUTTON_DPAD_DOWN: "d-pad down",
	JOY_BUTTON_DPAD_LEFT: "d-pad left", JOY_BUTTON_DPAD_RIGHT: "d-pad right"}
static var pad_split := false    # the helper's JOY line: the wheel's joystick opened, with a hat
static var _hat := 0             # its PAD line: the hat (SDL_HAT_*), buttons 11-14 held (bit 0: 11)
static var _btn := 0
static var _virtual := {}        # action -> the wheel's buttons of it read from the helper (split, update_pad)
static var _virtual_on := {}     # action -> held by them last frame


## The Godot device of the wheel, -1 none: the one named, else the first that looks like a wheel (never a pad by
## default: a pad taken for the wheel lost its buttons).
static func device() -> int:
	if not fake.is_empty():
		return 0
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return -1
	if device_name != "":
		for d in pads:
			if Input.get_joy_name(d) == device_name and can_be_wheel(d):
				return d
		return -1
	for d in pads:
		if named_wheel(d):
			return d
	return -1


## The device may be chosen as the wheel (OPTIONS > Wheel's Device list): its name looks like a wheel's, or Godot does
## not know it as a pad (Input.is_joy_known: a pad of the SDL's database, Xbox, PlayStation..., its buttons and axes
## mapped to the standard ones; a wheel has none of that). An Xbox or PS4 pad chosen there was taken for the wheel (its
## buttons and sticks no longer a pad's), and a saved choice of one is passed over (device()).
static func can_be_wheel(dev: int) -> bool:
	return named_wheel(dev) or not Input.is_joy_known(dev)


## The device's name looks like a wheel's (WHEEL_NAME).
static func named_wheel(dev: int) -> bool:
	var name: String = String(fake.get("name", "")) if not fake.is_empty() and dev == 0 else Input.get_joy_name(dev)
	if not _wheel_names.has(name):
		# the answer kept by name, not the RegEx (no engine object held in a static past the exit)
		_wheel_names[name] = RegEx.create_from_string(WHEEL_NAME).search(name) != null
	return _wheel_names[name]


static func connected() -> bool:
	return enabled and device() >= 0


## The device is the wheel's (on), or looks like a wheel (on or off): its axes are not a pad's sticks and triggers.
static func owns(dev: int) -> bool:
	return dev >= 0 and (connected() and dev == device() or named_wheel(dev))


## The devices connected that are wheels (owns): no pad action's buttons, no vibration.
static func wheel_devices() -> Array[int]:
	var out: Array[int] = []
	if not fake.is_empty():
		out.append(0)
		return out
	for d in Input.get_connected_joypads():
		if owns(d):
			out.append(d)
	return out


## A pad's axis as the race and the menus read it: nothing from the wheel's device.
static func pad_axis(dev: int, a: JoyAxis) -> float:
	return 0.0 if owns(dev) else Input.get_joy_axis(dev, a)


## Button `b` of device `dev` is one of the wheel's gears (on): no pad action's (sync_buttons).
static func gear_button(dev: int, b: int) -> bool:
	return b >= 0 and b in gear_buttons and owns(dev) and connected() and dev == device()


## The actions' pad buttons (InputMap) on the pads only, and the wheel's own buttons (`buttons`) on the wheel. A
## wheel's buttons come by their raw number, which is a pad's button too (3 Y, 4 Back: the view, 6 Start: the
## pause...): read as a pad's, a gear changed the view and the wheel's Start was anything but. So while a wheel is
## connected (owns: on, or named like one) every action's pad button (every device's, as setup_actions gives them)
## becomes one event per other pad, and the wheel's buttons give the actions of BUTTON_ACTIONS. Set again when the
## wheels, their buttons or the pads change (MenuStick, every frame: only the check), and after
## PadInput.setup_actions.
static func sync_buttons(force := false) -> void:
	if force:
		_button_sig = []
	var pads := Input.get_connected_joypads()
	var wheels := wheel_devices()
	var wheel := device() if connected() else -1
	var own := {}
	# its own buttons: the menus' always (the wheel and the pads together), the race's (the view, the rear view) only
	# while it is player 1's input (PadInput.solo_wheel: a pad or a keyboard chosen in OPTIONS > Input has the
	# priority)
	if wheel >= 0:
		var drives := PadInput.solo_wheel()
		for k: String in buttons:
			if int(buttons[k]) >= 0 and (drives or not RACE_BUTTONS.has(k)):
				own[k] = int(buttons[k])
	# its gear buttons as L2 / R2 in the menus (r4_maker_prev / next: the car picker's team), down / up
	var gears := {}
	if wheel >= 0:
		if int(gear_buttons[0]) >= 0:
			gears["r4_maker_next"] = int(gear_buttons[0])
		if int(gear_buttons[1]) >= 0:
			gears["r4_maker_prev"] = int(gear_buttons[1])
	var sig := [wheels, wheel, own, pads, gears, split()]
	if sig == _button_sig:
		return
	_button_sig = sig
	# (the actions held by the helper's buttons let go: they are set again below)
	for action: String in _virtual:
		if bool(_virtual_on.get(action, false)):
			Input.action_release(action)
	_virtual = {}
	_virtual_on = {}
	var others := pads.filter(func(d: int): return not wheels.has(d))
	for action: StringName in InputMap.get_actions():
		if not _button_events.has(action):
			var tpl: Array = []    # [button, device (-1 every device)]
			for e in InputMap.action_get_events(action):
				if e is InputEventJoypadButton:
					tpl.append([(e as InputEventJoypadButton).button_index, e.device])
			_button_events[action] = tpl
		var bs: Array = _button_events[action]
		var mine: Array = own.keys().filter(func(k: String): return BUTTON_ACTIONS[k].has(String(action)))
		if bs.is_empty() and mine.is_empty() and not gears.has(String(action)):
			continue
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton:
				InputMap.action_erase_event(action, e)
		for bd: Array in bs:
			var devs := [bd[1]]
			if not wheels.is_empty():
				devs = others if bd[1] == -1 else ([] if wheels.has(bd[1]) else devs)
			for d: int in devs:
				_add_button(action, bd[0], d)
		for k: String in mine:
			_add_wheel_button(action, own[k], wheel)
		if gears.has(String(action)):
			_add_wheel_button(action, gears[String(action)], wheel)


## A wheel's button for `action`: an event of the InputMap, or one the helper reads (split: update_pad).
static func _add_wheel_button(action: StringName, b: int, dev: int) -> void:
	if helper_button(b):
		if not _virtual.has(String(action)):
			_virtual[String(action)] = []
		(_virtual[String(action)] as Array).append(b)
	elif b < RAW:
		_add_button(action, b, dev)


static func _add_button(action: StringName, b: int, dev: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b as JoyButton
	ev.device = dev
	InputMap.action_add_event(action, ev)


## The wheel's own button for `what` (buttons) is button `b` of device `dev`.
static func wheel_button(dev: int, b: int, what: String) -> bool:
	return b >= 0 and int(buttons.get(what, -1)) == b and connected() and dev == device()


## The wheel's raw axis (its own numbering).
static func axis(a: int) -> float:
	if not fake.is_empty():
		var ax: Array = fake["axes"]
		return ax[a] if a >= 0 and a < ax.size() else 0.0
	var d := device()
	return Input.get_joy_axis(d, a as JoyAxis) if d >= 0 and a >= 0 else 0.0


static func button(b: int) -> bool:
	if helper_button(b):
		if b >= RAW:
			return _btn & (1 << (b - RAW - JOY_BUTTON_DPAD_UP)) != 0
		return _hat & int(HAT_BIT[b]) != 0
	if not fake.is_empty():
		return b in fake.get("buttons", [])
	var d := device()
	return d >= 0 and b >= 0 and Input.is_joy_button_pressed(d, b as JoyButton)


## The d-pad and buttons 11-14 told apart by the helper (pad_split, its pipe open).
static func split() -> bool:
	return pad_split and _pipe != null


## Button `b` of the wheel is read from the helper (split): a d-pad direction (11-14) or RAW + 11..14.
static func helper_button(b: int) -> bool:
	return split() and (HAT_BIT.has(b) or (b >= RAW and HAT_BIT.has(b - RAW)))


## A wheel button's name (OPTIONS > Wheel): "button 3", "d-pad up" (split), "none".
static func button_label(b: int) -> String:
	if b < 0:
		return "none"
	if b >= RAW:
		return "button %d" % (b - RAW)
	if split() and DPAD_NAMES.has(b):
		return DPAD_NAMES[b]
	return "button %d" % b


## Each frame (MenuStick): the helper's lines, and the actions of the wheel's buttons read from it (split) pressed
## and released as InputEventActions of the wheel's device.
static func update_pad() -> void:
	poll()
	var d := device()
	for action: String in _virtual:
		var on := false
		for b: int in _virtual[action]:
			on = on or button(b)
		if on != bool(_virtual_on.get(action, false)):
			_virtual_on[action] = on
			var e := InputEventAction.new()
			e.action = action
			e.pressed = on
			e.strength = 1.0 if on else 0.0
			e.device = d
			Input.parse_input_event(e)


static func device_label() -> String:
	if not fake.is_empty():
		return fake.get("name", "test wheel")
	var d := device()
	return Input.get_joy_name(d) if d >= 0 else ""


## A pedal chosen by hand: axis `a` (-1 none), its rest read now (snapped to the end or the middle it sits at), pressed
## down the other way (from the middle: to +1).
static func set_pedal(k: int, a: int) -> void:
	pedal_axis[k] = a
	if a < 0:
		return
	var v := axis(a) if heard(a) else 1.0   # (not heard: most pedals rest at +1; WheelTab tells to press it once)
	var rest := -1.0 if v < -0.5 else (1.0 if v > 0.5 else 0.0)
	pedal_rest[k] = rest
	pedal_full[k] = 1.0 if rest <= 0.0 else -1.0


## Never set up (the Detect buttons suggested on switching it on).
static func unset() -> bool:
	return pedal_axis[0] < 0 and pedal_axis[1] < 0


## The axis has given a value since its device was connected: Godot reads an axis 0 until its first event (none
## comes for an axis at rest), so a pedal resting at an end (+1 or -1) read half pressed until it was first moved
## (the brake held half on at a race's start, the throttle short of full). Not heard: at rest.
static func heard(a: int) -> bool:
	var d := device()
	if d < 0 or a < 0:
		return false
	var pads := Input.get_connected_joypads()
	if pads != _heard_pads:
		# a pad connected or gone (its axes read 0 again): no signal connection from here (a static lambda on
		# Input's signal outlives the script at exit)
		_heard_pads = pads
		_heard.clear()
	var key := d * 64 + a
	if not _heard.has(key) and axis(a) != 0.0:
		_heard[key] = true
	return _heard.has(key)


## A pedal 0..1 (its calibration); 0 while its axis is not heard yet.
static func pedal(k: int) -> float:
	if pedal_axis[k] < 0 or device() < 0 or not heard(pedal_axis[k]):
		return 0.0
	var span: float = pedal_full[k] - pedal_rest[k]
	if absf(span) < 0.05:
		return 0.0
	var dz := clampf(float(pedal_deadzone[k]), 0.0, 0.3)
	var x := clampf(((axis(pedal_axis[k]) - pedal_rest[k]) / span - dz) / (1.0 - dz), 0.0, 1.0)
	return pow(x, float(pedal_curve[k]))


## The steering -1..1 (+ right).
static func steering() -> float:
	var v := clampf(axis(steer_axis) * rotation_scale(), -1.0, 1.0)
	var a := absf(v)
	if a <= steer_deadzone:
		return 0.0
	a = pow((a - steer_deadzone) / (1.0 - steer_deadzone), steer_curve)
	v = signf(v) * a
	return -v if steer_invert else v


## The axis's share for full lock: 1 with the rotation set in the driver (its stops are full lock), else the
## driver's rotation over the one chosen (at most the driver's).
static func rotation_scale() -> float:
	return 1.0 if hw_range else driver_degrees / clampf(degrees, 180.0, driver_degrees)


## The rotation written to the wheel's driver (Linux, hid-logitech's sysfs `range`, when it can be written: often only
## with a udev rule giving the user that file), read back: hw_range if it took, else the rotation is made here.
static func apply_range() -> void:
	hw_range = false
	range_path = _range_file()
	if range_path == "":
		return
	var f := FileAccess.open(range_path, FileAccess.READ_WRITE)   # (not WRITE: no temporary file in sysfs)
	if f == null:
		return
	f.store_string("%d\n" % int(degrees))
	f.close()
	var r := FileAccess.open(range_path, FileAccess.READ)
	hw_range = r != null and int(r.get_line().strip_edges()) == int(degrees)


## The wheel's sysfs `range` file (Linux): the HID device of the wheel's vendor and product (Input.get_joy_info), else
## the only one that has one; "" none (not Linux, no such driver, no wheel).
static func _range_file() -> String:
	if OS.get_name() != "Linux" or not fake.is_empty():
		return ""
	var d := device()
	if d < 0:
		return ""
	var info := Input.get_joy_info(d)
	var want := ""
	if info.has("vendor_id") and info.has("product_id"):
		want = ":%04X:%04X." % [int(info["vendor_id"]), int(info["product_id"])]
	const BASE := "/sys/bus/hid/devices"
	var found: Array[String] = []
	for n in DirAccess.get_directories_at(BASE):
		var p := BASE.path_join(n).path_join("range")
		if FileAccess.file_exists(p):
			if want != "" and n.to_upper().contains(want):
				return p
			found.append(p)
	return found[0] if found.size() == 1 else ""


## The wheel's part of the pad bytes (PadInput.bytes): steer, throttle, brake, the gears' flags.
static func bytes(b: PackedInt32Array) -> PackedInt32Array:
	var fl := b[3] & ~0xe0
	b[0] = clampi(int(roundf(steering() * 127.0)), -127, 127)
	b[1] = maxi(b[1], int(pedal(0) * 255.0))
	b[2] = maxi(b[2], int(pedal(1) * 255.0))
	for k in 2:
		var on: bool = button(gear_buttons[k])
		if on and not _prev_buttons[k]:
			fl |= 4 if k == 0 else 8
		_prev_buttons[k] = on
	b[3] = (fl & ~3) | 0x40                       # the Jog Con's type; the d-pad's left / right ignored
	return b


# --- force feedback ------------------------------------------------------------------------------------------

## End of FUN_80022d0c for the player's car: this frame's Jog Con motor (direction, strength); `lock` that frame's
## full lock (iVar11).
static func game_force(c: CarPhysics, lock: int) -> Vector2i:
	var ref := c.max_speed_kmh << 3
	var f := mini(c.speed, ref)
	if c.steer >> 3 == 0 or ref == 0 or lock == 0:
		f = 0
	else:
		f = (((f * 0x14) / ref) * c.steer) / lock
	var kc := float(pull_parts["centre"])
	if kc != 1.0:
		f = roundi(f * kc)
	if c.mode != 2:
		# the braking's share: the game adds it to the signed pull, so it pushed the Jog Con one way (direction 1:
		# a wheel pulled to the right while braking to a stop, the wheel straight); here it only takes from the pull
		if c.e[5] > 0 and c.lon_acc > 0:
			var i := -c.lon_acc
			var b := -(((i >> 3) - (i >> 31)) >> 1)
			var kb := float(pull_parts["brake"])
			if kb != 1.0:
				b = roundi(b * kb)
			f = maxi(f - b, 0) if f > 0 else mini(f + b, 0)
	else:
		var a := clampi(R4.angdiff(c.vdir, c.yaw), -0x200, 0x200)
		var cs := R4.cos_(a << 1)
		var kd := float(pull_parts["drift"])
		if kd != 1.0:
			cs = clampi(roundi(4096.0 + kd * (cs - 4096)), -4096, 4096)
		f = R4.tsr(f * cs, 12)
	var dir := 2
	if f < 1:
		dir = 1
		f = -f
	var big := f > 11
	if c.air != 0:
		f = 0
	elif big:
		var r := _rng.randi() & 3
		var kj := float(pull_parts["jitter"])
		f -= r if kj == 1.0 else roundi(r * kj)
	f = mini(f, 15)
	if c.shake_t < 0x10:
		if c.bump_t != 0:
			f = 13
			dir = 2 if c.vis_1b6 > 0 else 1
	elif c.shake_type != 1:
		var a := absi(c.shake_amp)
		f = a / 10 if a < 0x96 else 15
		dir = 2 if c.shake_t & 7 > 3 else 1
	if c.speed == 0:
		dir = 0
		f = 15
	return Vector2i(dir, f)


## Which effect game_force gives this frame (its order: the stop over the shakes over the pull): EFFECTS.
static func force_kind(c: CarPhysics) -> String:
	if c.speed == 0:
		return "hold"
	if c.shake_t < 0x10:
		return "kerb" if c.bump_t != 0 else "pull"
	return "hit" if c.shake_type != 1 else "pull"


## The player's car's force this frame (CarPhysics.steer_input; FUN_8004bdec only before the race is over).
static func set_force(c: CarPhysics, lock: int) -> void:
	if c.race_state >= 4:
		# the race over: no force (the last frame's, sent on every frame, held the wheel to a side past the line)
		_dir = 1
		_strength = 0
		_kind = "pull"
		return
	var v := game_force(c, lock)
	_dir = v.x
	_strength = v.y
	_kind = force_kind(c)


## FUN_8004bf74 for a wheel: the line to tools/r4_ffb, once a frame (Race, after the physics).
static func flush() -> void:
	poll()
	if _pipe == null:
		return
	var force := 0
	var hold := 0
	if active and enabled and ff_enabled:
		var s := mini(int(_strength * ff_gain * float(ff_effects.get(_kind, 1.0)) * 32767.0 / 15.0), 32767)
		match _dir:
			1:
				force = _floor(s)
			2:
				force = -_floor(s)
			_:
				if damper:
					hold = s
				else:
					force = _hold_force(s)
		force = _stops(force)
		if ff_invert:
			force = -force
	if not (active and enabled and ff_enabled and _dir == 0):
		_hold_prev = NAN
	# a line every frame even unchanged: the helper lets go after 250 ms without one
	_line("F %d %d" % [force, hold])


## The end stops over `force` (+ to the right): in the last STOP_ZONE of the axis, a push back to the centre rising
## to ff_stops, the stronger of it and the game's push that way.
static func _stops(force: int) -> int:
	if ff_stops <= 0.0 or device() < 0:
		return force
	# (the rotation made here: the stops at its full lock)
	var p := clampf(axis(steer_axis) * rotation_scale(), -1.0, 1.0) * (-1.0 if steer_invert else 1.0)
	var depth := (absf(p) - (1.0 - STOP_ZONE)) / STOP_ZONE
	if depth <= 0.0:
		return force
	var wall := int(clampf(depth, 0.0, 1.0) * ff_stops * 32767.0)
	if p > 0.0:
		return mini(force, -wall)
	return maxi(force, wall)


## A push's strength with the minimum force (ff_min): 0 stays 0.
static func _floor(s: int) -> int:
	if s <= 0 or ff_min <= 0.0:
		return s
	return mini(int(ff_min * 32767.0 + (1.0 - ff_min) * s), 32767)


## The motor braked without a damper: a constant force against the steering's movement since the last tick (+ to
## the right, as the game's forces), up to the hold's strength `s`.
static func _hold_force(s: int) -> int:
	var p := clampf(axis(steer_axis), -1.0, 1.0) * (-1.0 if steer_invert else 1.0)
	var v := 0.0 if is_nan(_hold_prev) else p - _hold_prev
	_hold_prev = p
	return int(clampf(-v / HOLD_SPEED, -1.0, 1.0) * s)


## Everything off (pause, the race's end, the option off).
static func stop() -> void:
	_dir = 0
	_strength = 0
	if _pipe:
		_line("STOP")


## A push of `force` (-1..1, + right) for the OPTIONS' test.
static func test_push(force: float) -> void:
	if _pipe:
		_line("F %d 0" % int(clampf(force, -1.0, 1.0) * ff_gain * 32767.0 * (-1.0 if ff_invert else 1.0)))


## tools/r4_ffb started (if not yet) and the wheel opened.
## (Runs with the force feedback off too, the game sending no force: it reads the wheel's d-pad, split.)
static func start() -> void:
	if enabled:
		apply_range()
	if not enabled:
		shutdown()
		return
	if _pipe == null:
		var exe := helper_path()
		if not FileAccess.file_exists(exe):
			status = "force feedback helper missing (%s)" % exe
			return
		# a copy (the export's, an archive's) may have lost its execute bits
		if OS.get_name() != "Windows":
			var perm := FileAccess.get_unix_permissions(exe)
			if perm & FileAccess.UNIX_EXECUTE_OWNER == 0:
				FileAccess.set_unix_permissions(exe, perm | FileAccess.UNIX_EXECUTE_OWNER
						| FileAccess.UNIX_EXECUTE_GROUP | FileAccess.UNIX_EXECUTE_OTHER)
		var p := OS.execute_with_pipe(exe, helper_args, false)
		if p.is_empty():
			status = "force feedback helper failed to start"
			return
		_pipe = p["stdio"]
		_pid = p["pid"]
		status = "opening the wheel..."
	damper = false   # (until the helper's FEAT line)
	_line("OPEN %s" % device_name)


static func shutdown() -> void:
	if _pipe:
		var p := _pipe   # (_line lets go of _pipe on a write error: a helper already gone)
		_line("QUIT")
		p.close()
		_pipe = null
	pad_split = false
	_hat = 0
	_btn = 0
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	status = "off"


## bin/r4_ffb by the project in the editor, by the executable once exported.
static func helper_path() -> String:
	var name := "r4_ffb.exe" if OS.get_name() == "Windows" else "r4_ffb"
	if OS.has_feature("editor") or not OS.has_feature("template"):
		return ProjectSettings.globalize_path("res://bin/" + name)
	return OS.get_executable_path().get_base_dir().path_join(name)


static func _line(s: String) -> void:
	lines += 1
	_pipe.store_string(s + "\n")
	_pipe.flush()
	if _pipe.get_error() != OK:
		status = "force feedback helper stopped"
		_pipe = null


## The helper's answers (OK <name> / ERR <why>) into `status`.
static func poll() -> void:
	if _pipe == null:
		return
	var buf := _pipe.get_buffer(512)
	if buf.is_empty():
		return
	_out += buf.get_string_from_utf8()
	while _out.contains("\n"):
		var l := _out.get_slice("\n", 0)
		_out = _out.substr(l.length() + 1)
		replies.append(l)
		if replies.size() > 64:
			replies.pop_front()
		if l.begins_with("PAD "):
			_hat = int(l.get_slice(" ", 1))
			_btn = int(l.get_slice(" ", 2))
		elif l.begins_with("JOY "):
			pad_split = int(l.get_slice(" ", 2)) > 0
			_hat = 0
			_btn = 0
		elif l.begins_with("OK "):
			status = ("force feedback on: " if ff_enabled else "force feedback off: ") + l.substr(3)
		elif l.begins_with("FEAT "):
			damper = l.get_slice(" ", 2) == "1"
			if not damper and ff_enabled:
				status += " (no damper: the hold when stopped made by the game)"
		elif l.begins_with("ERR "):
			status = "force feedback: " + l.substr(4) if ff_enabled else "force feedback off"


# --- settings ------------------------------------------------------------------------------------------------

static func save(cfg: ConfigFile) -> void:
	for k in ["enabled", "device_name", "steer_axis", "steer_invert", "pedal_axis", "pedal_rest",
			"pedal_full", "gear_buttons", "buttons", "ff_enabled", "ff_gain", "ff_invert", "steer_curve", "pedal_curve", "ff_effects", "pedal_deadzone", "pull_parts", "ff_min", "ff_stops", "degrees", "driver_degrees", "steer_deadzone"]:
		cfg.set_value("wheel", k, _get_static(k))


static func load(cfg: ConfigFile) -> void:
	enabled = cfg.get_value("wheel", "enabled", enabled)
	device_name = cfg.get_value("wheel", "device_name", device_name)
	steer_axis = cfg.get_value("wheel", "steer_axis", steer_axis)
	steer_invert = cfg.get_value("wheel", "steer_invert", steer_invert)
	pedal_axis = cfg.get_value("wheel", "pedal_axis", pedal_axis)
	pedal_rest = cfg.get_value("wheel", "pedal_rest", pedal_rest)
	pedal_full = cfg.get_value("wheel", "pedal_full", pedal_full)
	gear_buttons = cfg.get_value("wheel", "gear_buttons", gear_buttons)
	var bt: Dictionary = cfg.get_value("wheel", "buttons", {})
	for k: String in buttons:
		buttons[k] = int(bt.get(k, BUTTONS_DEFAULT[k]))
	ff_enabled = cfg.get_value("wheel", "ff_enabled", ff_enabled)
	ff_gain = cfg.get_value("wheel", "ff_gain", ff_gain)
	ff_invert = cfg.get_value("wheel", "ff_invert", ff_invert)
	steer_curve = clampf(float(cfg.get_value("wheel", "steer_curve", steer_curve)), 0.5, 2.0)
	var dz: Array = cfg.get_value("wheel", "pedal_deadzone", [0.0, 0.0])
	pedal_deadzone = [clampf(float(dz[0]), 0.0, 0.3), clampf(float(dz[1]), 0.0, 0.3)] if dz.size() == 2 else [0.0, 0.0]
	ff_min = clampf(float(cfg.get_value("wheel", "ff_min", 0.0)), 0.0, 0.3)
	ff_stops = clampf(float(cfg.get_value("wheel", "ff_stops", 1.0)), 0.0, 1.0)
	degrees = clampf(float(cfg.get_value("wheel", "degrees", 900.0)), 180.0, 900.0)
	steer_deadzone = clampf(float(cfg.get_value("wheel", "steer_deadzone", 0.0)), 0.0, 0.2)
	driver_degrees = clampf(float(cfg.get_value("wheel", "driver_degrees", 900.0)), 180.0, 2520.0)
	var pp: Dictionary = cfg.get_value("wheel", "pull_parts", {})
	for k: String in PULL_PARTS:
		pull_parts[k] = clampf(float(pp.get(k, 1.0)), 0.0, 2.0)
	var pc: Array = cfg.get_value("wheel", "pedal_curve", pedal_curve)
	pedal_curve = [clampf(float(pc[0]), 0.5, 2.0), clampf(float(pc[1]), 0.5, 2.0)] if pc.size() == 2 else [1.0, 1.0]
	var fx: Dictionary = cfg.get_value("wheel", "ff_effects", {})
	for e: String in EFFECTS:
		ff_effects[e] = clampf(float(fx.get(e, 1.0)), 0.0, 2.0)


static func _get_static(k: String) -> Variant:
	match k:
		"enabled": return enabled
		"device_name": return device_name
		"steer_axis": return steer_axis
		"steer_invert": return steer_invert
		"pedal_axis": return pedal_axis
		"pedal_rest": return pedal_rest
		"pedal_full": return pedal_full
		"gear_buttons": return gear_buttons
		"buttons": return buttons
		"ff_enabled": return ff_enabled
		"ff_gain": return ff_gain
		"steer_curve": return steer_curve
		"pedal_deadzone": return pedal_deadzone
		"pull_parts": return pull_parts
		"ff_min": return ff_min
		"ff_stops": return ff_stops
		"degrees": return degrees
		"driver_degrees": return driver_degrees
		"steer_deadzone": return steer_deadzone
		"pedal_curve": return pedal_curve
		"ff_effects": return ff_effects
		_: return ff_invert
