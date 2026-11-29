## Builds the 4 pad bytes the physics reads (0x800adc88 + player*4), like FUN_8002961c:
## [0] analog steer (s8), [1] throttle (u8), [2] brake (u8), [3] flags (device type | buttons).
## Keyboard / d-pad behave as the digital pad (type 0x20, steering ramps 0x500 per frame);
## a stick pushed past the dead zone switches to the analog-stick type (0x80, proportional steering; the neGcon's
## type, 0x40, with stick_negcon); the triggers
## (R2 / L2 axes) give the throttle / brake bytes in proportion (the game's neGcon / analog types), else the buttons
## the digital ones; a steering wheel (WheelInput, OPTIONS > Input) the Jog Con's type (0x40). The dead zones are set in OPTIONS > Input (steer_deadzones, each player's; menu_deadzone: the left stick as the
## menus' directions, ui_left / right / up / down, pressed past it).
class_name PadInput
extends RefCounted

const DEADZONE := 0.15
const MENU_DEADZONE := 0.5
const MENU_ACTIONS := ["ui_left", "ui_right", "ui_up", "ui_down"]

## Each player's steering dead zone (the left stick; player 1's the one-player races' too). OPTIONS > Input.
static var steer_deadzones := [DEADZONE, DEADZONE, DEADZONE, DEADZONE]
static var menu_deadzone := MENU_DEADZONE
## The triggers' response curves, an exponent 0.5 to 2 (1 linear; the sliders 0 to 2: curve_exponent), [throttle,
## brake] of each player (player 1's the one-player races' too). OPTIONS > Input, shown with a pad.
static var trigger_curve := [[1.0, 1.0], [1.0, 1.0], [1.0, 1.0], [1.0, 1.0]]
## Each player's triggers' max range, [throttle, brake] (RANGE_MIN to 1, OPTIONS > Input): the share of the trigger's
## travel that gives the full byte, 255. A pad whose trigger stops short of 1.0 (one read 0.84 pressed to its stop on
## Windows: throttle 224 / 255) reaches it so; the physics gives full power at 255 alone (0xff read as 0x100).
static var trigger_range := [[1.0, 1.0], [1.0, 1.0], [1.0, 1.0], [1.0, 1.0]]
const RANGE_MIN := 0.5
## Each player's pad layout in the race (OPTIONS > Input; not the menus'): "classic" cross / square the throttle /
## brake, L2 / R2 the gear down / up (as the game's pad); "modern" R2 / L2 the throttle / brake in proportion, cross /
## square the gear up / down. The d-pad's up / down are the gears in both. Not in the game.
const LAYOUTS := ["classic", "modern"]
static var layouts := ["classic", "classic", "classic", "classic"]
## Each player's left stick read as the neGcon (pad type 0x40, FUN_80022d0c: full lock 0x1800 x the car's lock
## factor / 1000) instead of the analog pad (0x80: 0x1400), about 20 % more lock at the stick's end. OPTIONS > Input.
## Not in the game (it only depends there on the pad plugged in).
static var stick_negcon := [false, false, false, false]
const TRIGGER_PRESS := 0.5    # a trigger as a gear button (classic): pressed past it, let go under TRIGGER_RELEASE
const TRIGGER_RELEASE := 0.3
static var _trig_on := {}     # device * 2 + (0 L2, 1 R2) -> held as a gear button (layout_held)

var brake_ramp := 0  # 0x2a4 in the car state: the digital brake builds up over ~28 frames

## The VS BATTLE (VsRace): each player's own pad and keys, the race's actions taking every pad and the keyboard
## together. `device`: the Godot pad (-1 none; -2 the actions, one player); `keys`: the keyboard set, 1 = W A S D
## (E / Q the gears, C the view, B the rear view), 2 = the arrows (End / Delete the gears, Page Down the view,
## Insert the rear view), 0 none.
var device := -2
var keys := 0
var player := 0          # the player 0..3: its dead zone and curves (steer_deadzones, trigger_curve)
const KEYSETS := {
	1: {"left": KEY_A, "right": KEY_D, "gas": KEY_W, "brake": KEY_S, "up": KEY_E, "down": KEY_Q, "view": KEY_C,
		"rear": KEY_B},
	2: {"left": KEY_LEFT, "right": KEY_RIGHT, "gas": KEY_UP, "brake": KEY_DOWN, "up": KEY_END, "down": KEY_DELETE,
		"view": KEY_PAGEDOWN, "rear": KEY_INSERT},
}
const BUTTONS := {"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT, "gas": JOY_BUTTON_A,
		"brake": JOY_BUTTON_X, "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN, "view": JOY_BUTTON_Y,
		"rear": JOY_BUTTON_LEFT_SHOULDER, "start": JOY_BUTTON_START, "hud": JOY_BUTTON_BACK}
## Second buttons of the same: select the view (the VS BATTLE only: a one-player race's select is the HUD's, solo),
## circle (B) the rear view.
const BUTTONS2 := {"view": JOY_BUTTON_BACK, "rear": JOY_BUTTON_B}
## device -2: the buttons as the race's actions.
const ACTIONS := {"left": "r4_left", "right": "r4_right", "gas": "r4_gas", "brake": "r4_brake", "up": "r4_shift_up",
		"down": "r4_shift_down", "view": "r4_view", "rear": "r4_rear_view", "start": "r4_menu", "hud": "r4_hud"}
var _now := {}
var _was := {}
var _view_guard := PressGuard.new()
var _view_counts := false
var _hud_guard := PressGuard.new()   # (the HUD's button the same: a bouncing select hid and showed it in one press)
var _hud_counts := false


static func setup_actions() -> void:
	# action: [keyboard keys], [joypad buttons]
	var map := {
		"r4_left": [[KEY_LEFT, KEY_A], [JOY_BUTTON_DPAD_LEFT]],
		"r4_right": [[KEY_RIGHT, KEY_D], [JOY_BUTTON_DPAD_RIGHT]],
		"r4_gas": [[KEY_UP, KEY_W], [JOY_BUTTON_A]],
		"r4_brake": [[KEY_DOWN, KEY_S], [JOY_BUTTON_X]],
		# gears on the d-pad up / down: L1 / R1 are the rear view and the next music in the race, the team in the menu
		"r4_shift_up": [[KEY_E, KEY_SHIFT], [JOY_BUTTON_DPAD_UP]],
		"r4_shift_down": [[KEY_Q, KEY_CTRL], [JOY_BUTTON_DPAD_DOWN]],
		"r4_rear_view": [[KEY_B], [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_B]],
		"r4_next_music": [[KEY_M], [JOY_BUTTON_RIGHT_SHOULDER]],
		"r4_team_prev": [[KEY_Q], [JOY_BUTTON_LEFT_SHOULDER]],
		"r4_team_next": [[KEY_E], [JOY_BUTTON_RIGHT_SHOULDER]],
		"r4_view": [[KEY_C, KEY_V], [JOY_BUTTON_Y]],
		"r4_hud": [[KEY_H], [JOY_BUTTON_BACK]],   # the HUD hidden / shown (one-player races: RaceHud.hidden)
		"r4_restart": [[KEY_R], []],
		"r4_menu": [[KEY_ESCAPE], [JOY_BUTTON_START]],
		"r4_debug": [[KEY_F1], []],
		# the menus: X the paint of the car (Time Attack menu); L2 / R2 (the trigger axes, below) the maker
		"r4_paint": [[KEY_X], [JOY_BUTTON_X]],
		"r4_gearbox": [[KEY_G], [JOY_BUTTON_Y]],   # the gearbox (Time Attack menu)
		"r4_maker_prev": [[KEY_PAGEUP], []],
		"r4_maker_next": [[KEY_PAGEDOWN], []],
	}
	for action in map:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in map[action][0]:
			var k := InputEventKey.new()
			k.physical_keycode = key
			InputMap.action_add_event(action, k)
		for button in map[action][1]:
			var b := InputEventJoypadButton.new()
			b.button_index = button
			b.device = -1   # every pad (an event's device is 0 by default: the first pad's only)
			InputMap.action_add_event(action, b)
	# L2 / R2 in the menus (r4_maker_prev / next): MenuStick's presses only, the trigger axes no event of the actions
	# (an axis held the action's state: a wheel's pedal on a raw axis 4 or 5 held it)
	for a in ["r4_maker_prev", "r4_maker_next"]:
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)
	# the menus: A validates, B goes back (Godot 4.7's ui_accept / ui_cancel have no pad button; the
	# directions already have the d-pad and the left stick)
	for ui in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var b := InputEventJoypadButton.new()
		b.button_index = ui[1]
		b.device = -1
		if not InputMap.action_has_event(ui[0], b):
			InputMap.action_add_event(ui[0], b)
	# the directions without Godot's left stick axes: MenuStick gives the stick's presses (each with its pad, none
	# from a steering wheel); the axes held the action's state themselves, which the race's pause reads
	# (Input.is_action_just_pressed): a wheel's pedal resting on axis 1 (a G25's clutch) held ui_down, and the
	# keyboard's arrows pressed nothing more
	for a in MENU_ACTIONS:
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)
	set_menu_deadzone(menu_deadzone)
	WheelInput.sync_buttons(true)   # (the pads' buttons none of a wheel's, its own buttons: again)


## The one-player races' pads (their buttons, sticks, triggers, vibration), by player 1's input (OPTIONS > Input):
## a pad chosen, that one; a keyboard, the wheel or none chosen, none. The keyboard is read always.
static func solo_pads() -> Array[int]:
	var out: Array[int] = []
	var c := String(PlayerInputs.choice[0])
	if PlayerInputs.is_device(c):
		var d := PlayerInputs.choice_device(c)
		if d >= 0 and not WheelInput.owns(d):
			out.append(d)
		return out
	return out


## The one-player races drive with the wheel (on, connected): player 1's input the wheel itself (another chosen, or
## none: the wheel unread, its force off).
static func solo_wheel() -> bool:
	if not WheelInput.connected():
		return false
	var c := String(PlayerInputs.choice[0])
	return PlayerInputs.is_device(c) and PlayerInputs.choice_device(c) == WheelInput.device()


## Axis `a` of the one-player pads (solo_pads): the one pushed furthest.
static func solo_axis(a: JoyAxis) -> float:
	var v := 0.0
	for d in solo_pads():
		var x := Input.get_joy_axis(d, a)
		if absf(x) > absf(v):
			v = x
	return v


## A curve's slider (0 to 2, 1 linear, higher quicker) as its exponent (2 to 0.5), and back.
static func curve_exponent(v: float) -> float:
	return pow(2.0, 1.0 - v)


static func curve_slider(exponent: float) -> float:
	return 1.0 - log(exponent) / log(2.0)


## A trigger's byte (0..255) through player `g`'s max range and curve (k: 0 throttle, 1 brake).
static func trigger_byte(v: float, g: int, k: int) -> int:
	var r := clampf(float(trigger_range[g][k]), RANGE_MIN, 1.0)
	# (+ 1e-5: an axis at the range itself, read as a 32-bit float, full and not 254)
	return int(pow(clampf((v + 1e-5) / r, 0.0, 1.0), float(trigger_curve[g][k])) * 255.0)


## The left stick's push needed for a step in the menus (Godot's default 0.5 made a push give several steps).
static func set_menu_deadzone(v: float) -> void:
	menu_deadzone = clampf(v, 0.2, 0.95)
	for a in MENU_ACTIONS:
		if InputMap.has_action(a):
			InputMap.action_set_deadzone(a, menu_deadzone)


## Demo driver (not from the game): aims at the centre line a few segments ahead with the analog-stick
## pad type and lifts off before sharp bends, which is also what starts the drifts. `cruise` (after the finish line,
## the car driving on by itself): a lap at a fair pace instead, at most CRUISE_KMH, slower before the bends ahead
## (the sharpest turn over the next CRUISE_LOOK segments): slowing down by lifting off, a touch of brake only when
## far above (no sudden stop on the line).
const CRUISE_KMH := 195
const CRUISE_MIN_KMH := 130
const CRUISE_LOOK := 28


func autopilot(c: CarPhysics, cruise := false) -> void:
	var p := c.path
	var ahead := p.idx(c.seg - 7)
	var pt := p.lerp_pos(ahead, c.along_frac)
	var dir := 0x400 - R4.atan2_(pt.x - c.p_x, pt.z - c.p_z)
	var err := R4.angdiff(c.yaw, dir)
	var bend := absi(R4.angdiff(0x800 - p.heading(c.seg), 0x800 - p.heading(p.idx(c.seg - 14))))
	c.in_steer = clampi(err, -127, 127)
	c.in_flags = 0x80
	c.in_thr = 0 if (bend > 0x1c0 and c.speed > 950 and c.mode == 0) else 0xff
	c.in_brk = 0
	if cruise:
		var turn := 0
		for k in range(0, CRUISE_LOOK, 4):
			turn = maxi(turn, absi(R4.angdiff(0x800 - p.heading(p.idx(c.seg - k)), 0x800 - p.heading(p.idx(c.seg - k - 8)))))
		# 0x180 (34 degrees over 8 segments) and more: down to the slowest
		var target := CRUISE_KMH - (CRUISE_KMH - CRUISE_MIN_KMH) * mini(turn, 0x180) / 0x180
		var kmh := c.kmh()
		# part throttle round the target (none at all brakes hard on the engine): off only well above it
		c.in_thr = clampi(150 + (target - kmh) * 6, 0, 0xff)
		# the brake only far above (the physics' brake is strong even pressed a little): a short touch
		c.in_brk = 0x30 if kmh > target + 120 and (c.speed & 8) == 0 else 0


## Fill the car's pad bytes for this frame. `racing` mirrors _DAT_800ff860 < 4 (afterwards the pad is ignored).
func read(c: CarPhysics, racing: bool) -> void:
	if not racing:
		c.in_steer = 0
		c.in_thr = 0
		c.in_brk = 0
		c.in_flags = 0x20
		return
	var b := bytes()
	c.in_steer = b[0]
	c.in_thr = b[1]
	c.in_brk = b[2]
	c.in_flags = b[3]


## Pad `d`'s race button `n` (gas, brake, up, down) in `layout`: classic cross / square, L2 / R2 (pressed past
## TRIGGER_PRESS); modern cross / square the gears (the triggers: the analog throttle and brake, bytes); the
## d-pad's up / down the gears in both.
static func layout_held(d: int, n: String, layout: String) -> bool:
	var classic := layout != "modern"
	match n:
		"gas":
			return classic and Input.is_joy_button_pressed(d, JOY_BUTTON_A)
		"brake":
			return classic and Input.is_joy_button_pressed(d, JOY_BUTTON_X)
		"up":
			return Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_UP) or (_trigger(d, 1) if classic
					else Input.is_joy_button_pressed(d, JOY_BUTTON_A))
		"down":
			return Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_DOWN) or (_trigger(d, 0) if classic
					else Input.is_joy_button_pressed(d, JOY_BUTTON_X))
	return false


## Trigger k (0 L2, 1 R2) of pad `d` as a button: on past TRIGGER_PRESS, off under TRIGGER_RELEASE (a trigger
## trembling round one value gave two gears).
static func _trigger(d: int, k: int) -> bool:
	var v := Input.get_joy_axis(d, JOY_AXIS_TRIGGER_LEFT if k == 0 else JOY_AXIS_TRIGGER_RIGHT)
	var key := d * 2 + k
	var on: bool = _trig_on.get(key, false)
	on = v > TRIGGER_RELEASE if on else v > TRIGGER_PRESS
	_trig_on[key] = on
	return on


## Pad `d`'s race button `n` in `layout`: the gas, brake and gears by the layout (layout_held), the others by
## BUTTONS / BUTTONS2 (`solo`, a one-player race: select the HUD's alone, not the view's too).
static func pad_held(d: int, n: String, layout: String, solo := false) -> bool:
	if LAYOUT_BUTTONS.has(n):
		return layout_held(d, n, layout)
	return Input.is_joy_button_pressed(d, BUTTONS[n]) or BUTTONS2.has(n) and not (solo and BUTTONS2[n] == BUTTONS["hud"]) \
			and Input.is_joy_button_pressed(d, BUTTONS2[n])


## An action held but not by a pad's button: its keys, Input.action_press, the wheel's own buttons (sync_buttons);
## the race's pads are read by player 1's choice and layout (pad_held). A wheel holding a button of the same
## number (a shifter's gear) does not count as a pad's.
static func keys_held(action: String) -> bool:
	if not Input.is_action_pressed(action):
		return false
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton:
			for d in Input.get_connected_joypads():
				if (e.device == -1 or e.device == d) and not WheelInput.owns(d) \
						and Input.is_joy_button_pressed(d, (e as InputEventJoypadButton).button_index):
					return false
	return true


## The race's pad buttons by layout (LAYOUT_BUTTONS), the other buttons as before.
const LAYOUT_BUTTONS := ["gas", "brake", "up", "down"]


## This tick's buttons of the player's own pad and keys (once a tick, before bytes / just); device -2 (the
## one-player races): the race's actions by the keys (and the wheel's own buttons), the pads by player 1's choice
## (solo_pads) in its layout.
func poll() -> void:
	_was = _now
	_now = {}
	for n in BUTTONS:
		if device == -2:
			var on2 := keys_held(ACTIONS[n])
			for d in solo_pads():
				on2 = on2 or pad_held(d, n, String(layouts[0]), true)
			_now[n] = on2
			continue
		if device >= 0 and WheelInput.owns(device):
			# a wheel: its own buttons only (OPTIONS > Wheel; its gears in WheelInput.bytes), and the keys
			var w := {"start": "start", "view": "view", "rear": "rear", "hud": "hud"}
			var on_w := w.has(n) and WheelInput.connected() and device == WheelInput.device() \
					and WheelInput.button(int(WheelInput.buttons[w[n]]))
			if not on_w and KEYSETS.has(keys) and KEYSETS[keys].has(n):
				on_w = Input.is_physical_key_pressed(KEYSETS[keys][n])
			_now[n] = on_w
			continue
		var on := device >= 0 and pad_held(device, n, String(layouts[player]))
		if not on and KEYSETS.has(keys) and KEYSETS[keys].has(n):
			on = Input.is_physical_key_pressed(KEYSETS[keys][n])
		_now[n] = on
	_view_counts = _view_guard.step(_now["view"], _now["view"] and not _was.get("view", false))
	_hud_counts = _hud_guard.step(_now["hud"], _now["hud"] and not _was.get("hud", false))


func held(n: String) -> bool:
	return _now.get(n, false)


## Pressed this tick (poll); the view's and the HUD's buttons by PressGuard, one press one change.
func just(n: String) -> bool:
	if n == "view":
		return _view_counts
	if n == "hud":
		return _hud_counts
	return _now.get(n, false) and not _was.get(n, false)


## This frame's pad bytes as the race reads them: [steer (s8), throttle (u8), brake (u8), flags] (OPTIONS > Input
## shows them).
func bytes() -> PackedInt32Array:
	if device != -2:
		return _own_bytes()
	var fl := 0
	# the keys and player 1's pads in its layout (poll)
	if held("left"):
		fl |= 1
	if held("right"):
		fl |= 2
	if just("up"):
		fl |= 4
	if just("down"):
		fl |= 8
	var thr := 0xff if held("gas") else 0
	var brake_held := held("brake")
	brake_ramp = mini(brake_ramp + 4, 0x73) if brake_held else 0
	var brk := ((brake_ramp - 0x74) & 0xff) if brake_held else 0
	# modern: the analog triggers give the throttle / brake bytes directly
	if layouts[0] == "modern":
		var rt := solo_axis(JOY_AXIS_TRIGGER_RIGHT)
		var lt := solo_axis(JOY_AXIS_TRIGGER_LEFT)
		if rt > 0.05:
			thr = maxi(thr, trigger_byte(rt, 0, 0))
		if lt > 0.05:
			brk = maxi(brk, trigger_byte(lt, 0, 1))
	var stick := solo_axis(JOY_AXIS_LEFT_X)
	var steer := 0
	if absf(stick) > float(steer_deadzones[0]) and fl & 3 == 0:
		steer = clampi(int(stick * 127.0), -127, 127)
		fl |= 0x40 if stick_negcon[0] else 0x80
	else:
		fl |= 0x20
	var b := PackedInt32Array([steer, thr, brk, fl])
	if solo_wheel():
		b = WheelInput.bytes(b)   # the wheel as the Jog Con (pad type 0x40), the pedals in proportion
	return b


## bytes() for a VS BATTLE player: its own pad (the left stick, the triggers, the buttons) and keys (poll).
func _own_bytes() -> PackedInt32Array:
	var fl := 0
	if held("left"):
		fl |= 1
	if held("right"):
		fl |= 2
	if just("up"):
		fl |= 4
	if just("down"):
		fl |= 8
	var thr := 0xff if held("gas") else 0
	var brake_held := held("brake")
	brake_ramp = mini(brake_ramp + 4, 0x73) if brake_held else 0
	var brk := ((brake_ramp - 0x74) & 0xff) if brake_held else 0
	var steer := 0
	if device >= 0:
		var modern: bool = layouts[player] == "modern"
		var rt := WheelInput.pad_axis(device, JOY_AXIS_TRIGGER_RIGHT) if modern else 0.0
		var lt := WheelInput.pad_axis(device, JOY_AXIS_TRIGGER_LEFT) if modern else 0.0
		if rt > 0.05:
			thr = maxi(thr, trigger_byte(rt, player, 0))
		if lt > 0.05:
			brk = maxi(brk, trigger_byte(lt, player, 1))
		var stick := WheelInput.pad_axis(device, JOY_AXIS_LEFT_X)
		if absf(stick) > float(steer_deadzones[player]) and fl & 3 == 0:
			steer = clampi(int(stick * 127.0), -127, 127)
			fl |= 0x40 if stick_negcon[player] else 0x80
	if fl & 0xe0 == 0:
		fl |= 0x20
	var b := PackedInt32Array([steer, thr, brk, fl])
	if device >= 0 and WheelInput.connected() and device == WheelInput.device():
		b = WheelInput.bytes(b)   # the player's pad is the wheel: the Jog Con's type, its gears
	return b
