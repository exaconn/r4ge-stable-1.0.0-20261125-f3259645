## Each player's input (OPTIONS > Input, saved): "none" (by default: nothing; the VS BATTLE does not start while a
## player has none, VsMenu), "keys1" (W A S D), "keys2" (the arrows) or a device by its name ("dev:<name>#<n>",
## device_choice; the old "pad0".."pad3": the n-th connected; the old "auto": none). Player 1's is the one-player
## races' (PadInput.solo_pads / solo_wheel; the keyboard always read there). The race reads them as PadInput's device
## and keys (VsRace._assign_pads); the VS BATTLE's car page as each half's keys (menu_action). Not in the game (its two
## pads are its two ports).
class_name PlayerInputs
extends RefCounted

static var choice := ["none", "none", "none", "none"]
## The first launch (no players saved yet): player 1 takes the first pad connected (pick_first_pad, Main), until one
## is taken or player 1's input is chosen in OPTIONS > Input.
static var auto_pad := false
## The VS BATTLE's players, 2 to 4 (VsMenu).
static var count := 2
## The players' names (not in the game): player 1's asked at the first start (NameEntry), players 1 to 4 changed in
## OPTIONS > Game; saved with the settings. "" not given yet (PLAYER 2, PLAYER 3...).
static var names := ["", "", "", ""]
static var _axes := {}              # "device/axis" -> the action its push gave (menu_action)
## The keyboard sets in the menus (the race's are PadInput.KEYSETS): the directions, A (confirm), B (back), L1 / R1
## (team), L2 / R2 (maker), X (paint), Y (gearbox).
const MENU_KEYS := {
	1: {"ui_left": KEY_A, "ui_right": KEY_D, "ui_up": KEY_W, "ui_down": KEY_S, "accept": KEY_SPACE, "cancel": KEY_ESCAPE,
		"team_prev": KEY_Q, "team_next": KEY_E, "maker_prev": KEY_Z, "maker_next": KEY_C, "paint": KEY_X,
		"gearbox": KEY_F},
	2: {"ui_left": KEY_LEFT, "ui_right": KEY_RIGHT, "ui_up": KEY_UP, "ui_down": KEY_DOWN, "accept": KEY_ENTER,
		"cancel": KEY_BACKSPACE, "team_prev": KEY_PAGEUP, "team_next": KEY_PAGEDOWN, "maker_prev": KEY_HOME,
		"maker_next": KEY_END, "paint": KEY_INSERT, "gearbox": KEY_DELETE},
}
## MenuStick's presses (the left stick, the triggers) as menu actions.
const STICK_ACTIONS := {"ui_left": "ui_left", "ui_right": "ui_right", "ui_up": "ui_up", "ui_down": "ui_down",
	"r4_maker_prev": "maker_prev", "r4_maker_next": "maker_next"}
const WHEEL_ACTIONS := {"ui_accept": "accept", "r4_menu": "accept", "ui_cancel": "cancel"}
const MENU_BUTTONS := {JOY_BUTTON_DPAD_LEFT: "ui_left", JOY_BUTTON_DPAD_RIGHT: "ui_right", JOY_BUTTON_DPAD_UP: "ui_up",
	JOY_BUTTON_DPAD_DOWN: "ui_down", JOY_BUTTON_A: "accept", JOY_BUTTON_START: "accept", JOY_BUTTON_B: "cancel",
	JOY_BUTTON_LEFT_SHOULDER: "team_prev", JOY_BUTTON_RIGHT_SHOULDER: "team_next", JOY_BUTTON_X: "paint",
	JOY_BUTTON_Y: "gearbox"}


## A device chosen by its name: "dev:<name>#<n>" (the n-th connected of that name, 0 first: two pads alike), so
## the choice keeps its device whatever order they are connected in (the old "pad0".."pad3", the n-th connected,
## still read).
static func device_choice(d: int) -> String:
	var name := Input.get_joy_name(d)
	var n := 0
	for o in Input.get_connected_joypads():
		if o == d:
			break
		if Input.get_joy_name(o) == name:
			n += 1
	return "dev:%s#%d" % [name, n]


## The Godot device of choice `c` ("dev:..." or the old "padN"), -1 none connected; also -1 for none and the keyboards.
static func choice_device(c: String) -> int:
	var pads := Input.get_connected_joypads()
	if c.begins_with("dev:"):
		var i := c.rfind("#")
		var name := c.substr(4, i - 4)
		var n := int(c.substr(i + 1))
		if not WheelInput.fake.is_empty() and name == String(WheelInput.fake.get("name", "")) and n == 0:
			return WheelInput.device()   # (the tests' own wheel: no device of Godot's)
		for d in pads:
			if Input.get_joy_name(d) == name:
				if n == 0:
					return d
				n -= 1
		return -1
	if c.begins_with("pad"):
		var k := int(c.substr(3))
		return pads[k] if k < pads.size() else -1
	return -1


## A choice is a device (connected or not).
static func is_device(c: String) -> bool:
	return c.begins_with("dev:") or c.begins_with("pad")


## A saved choice is one of these.
static func valid_choice(c: String) -> bool:
	return c in ["none", "keys1", "keys2"] or is_device(c)


## [[device, keys] of each player (`count`)] (PadInput.device: a Godot pad or -1; keys: PadInput.KEYSETS, 0 none):
## each player's own choice (a device not connected, or none: [-1, 0]).
static func resolve() -> Array:
	var out := []
	for k in count:
		var c: String = choice[k]
		if c == "keys1":
			out.append([-1, 1])
		elif c == "keys2":
			out.append([-1, 2])
		elif is_device(c):
			out.append([choice_device(c), 0])
		else:
			out.append([-1, 0])
	return out


## The players (of `count`) with no input to drive: none chosen, or their device not connected.
static func missing() -> Array[int]:
	var out: Array[int] = []
	var r := resolve()
	for k in count:
		if int(r[k][0]) < 0 and int(r[k][1]) == 0:
			out.append(k)
	return out


## Player k's name, or PLAYER 1 / PLAYER 2 while none is given.
static func player_name(k: int) -> String:
	return names[k] if k < names.size() and names[k] != "" else "PLAYER %d" % (k + 1)


## A device's label: "Pad 2: Xbox Controller", "Wheel: G25 Racing Wheel".
static func device_name(d: int) -> String:
	if WheelInput.owns(d):
		return "Wheel: %s" % Input.get_joy_name(d)
	return "Pad %d: %s" % [Input.get_connected_joypads().find(d) + 1, Input.get_joy_name(d)]


## What player k plays with, for the menus ("Keyboard (W A S D) + Pad 1: Xbox Controller").
static func describe(k: int) -> String:
	if k >= count:
		return "Not playing (the VS BATTLE has %d players)" % count
	var r: Array = resolve()[k]
	var parts: Array[String] = []
	if int(r[1]) == 1:
		parts.append("Keyboard (W A S D)")
	elif int(r[1]) == 2:
		parts.append("Keyboard (arrows)")
	if int(r[0]) >= 0:
		parts.append(device_name(int(r[0])))
	if parts.is_empty():
		if is_device(String(choice[k])):
			return "%s (not connected)" % choice_name(String(choice[k]))
		return "None: choose one in OPTIONS > Input"
	return " + ".join(parts)


## The label of a choice in OPTIONS > Input.
static func choice_name(c: String) -> String:
	match c:
		"none":
			return "None"
		"keys1":
			return "Keyboard: W A S D"
		"keys2":
			return "Keyboard: arrows"
	var d := choice_device(c)
	if d >= 0:
		return device_name(d)
	if c.begins_with("dev:"):
		return "%s (not connected)" % c.substr(4, c.rfind("#") - 4)
	return "Pad %d (not connected)" % (int(c.substr(3)) + 1)


## The menu action of player k in `ev` ("ui_left", "accept", "team_next"...), or "": its pad's buttons and left
## stick / triggers past the menus' dead zone, its keyboard set.
static func menu_action(k: int, ev: InputEvent, inputs: Array) -> String:
	var dev := int(inputs[k][0])
	var keys := int(inputs[k][1])
	if ev is InputEventKey and ev.pressed and keys != 0:
		var ke := ev as InputEventKey
		var keyset: Dictionary = MENU_KEYS[keys]
		for a: String in keyset:
			if ke.physical_keycode == keyset[a]:
				return a
		return ""
	if dev < 0 or ev.device != dev:
		return ""
	if ev is InputEventAction and ev.pressed:
		# the left stick and the triggers as MenuStick gives them (it takes their motion events), by pad
		# (a wheel's buttons read by the helper come as its actions: WheelInput.update_pad)
		var act := String((ev as InputEventAction).action)
		if WheelInput.owns(dev) and WHEEL_ACTIONS.has(act):
			return WHEEL_ACTIONS[act]
		return STICK_ACTIONS.get(act, "")
	if ev is InputEventJoypadButton and ev.pressed:
		var bi := (ev as InputEventJoypadButton).button_index
		if WheelInput.owns(ev.device):
			# a wheel: its own buttons (OPTIONS > Wheel), no pad's meaning; Godot's buttons 11-14 its d-pad or its
			# own buttons 11-14, the helper's actions instead (WheelInput.split)
			if WheelInput.split() and WheelInput.HAT_BIT.has(bi):
				return ""
			const W := {"accept": "accept", "start": "accept", "back": "cancel", "up": "ui_up", "down": "ui_down",
					"left": "ui_left", "right": "ui_right"}
			for w: String in W:
				if WheelInput.wheel_button(ev.device, bi, w):
					return W[w]
			if WheelInput.gear_button(ev.device, bi):
				return "maker_next" if bi == int(WheelInput.gear_buttons[0]) else "maker_prev"   # (L2 / R2)
			return ""
		return MENU_BUTTONS.get((ev as InputEventJoypadButton).button_index, "")
	if ev is InputEventJoypadMotion:
		# one step a push: the action once the axis passes the dead zone, nothing more until it comes back
		var m := ev as InputEventJoypadMotion
		if WheelInput.owns(m.device):
			return ""   # (a steering wheel's axes are not a stick's)
		var dz := PadInput.menu_deadzone
		var a := ""
		match m.axis:
			JOY_AXIS_LEFT_X:
				a = "ui_left" if m.axis_value < -dz else ("ui_right" if m.axis_value > dz else "")
			JOY_AXIS_LEFT_Y:
				a = "ui_up" if m.axis_value < -dz else ("ui_down" if m.axis_value > dz else "")
			JOY_AXIS_TRIGGER_LEFT:
				a = "maker_prev" if m.axis_value > dz else ""
			JOY_AXIS_TRIGGER_RIGHT:
				a = "maker_next" if m.axis_value > dz else ""
			_:
				return ""
		var key := "%d/%d" % [dev, m.axis]
		if a == _axes.get(key, ""):
			return ""
		_axes[key] = a
		return a
	return ""


## On the first launch (auto_pad), player 1 still on none: the first pad connected (not a wheel) chosen for them.
## Whether it was (the settings to save).
static func pick_first_pad() -> bool:
	if not auto_pad or String(choice[0]) != "none":
		return false
	for d in Input.get_connected_joypads():
		if not WheelInput.named_wheel(d):
			choice[0] = device_choice(d)
			auto_pad = false
			return true
	return false
