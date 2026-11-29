## The left stick and the triggers as the menus' keys, with a key's repeat: a stick's motion events come on every
## move of the axis and each one past the dead zone reads as a press, so a stick held over gave a step (and a sound)
## on nearly every frame. This node, the root's last child (its _input comes first), takes those events and gives,
## for the direction the stick is held (past PadInput.menu_deadzone, let go under RELEASE of it), one press of
## ui_left / right / up / down at once, again after DELAY, then every REPEAT; the triggers the same for
## r4_maker_prev / next (L2 / R2); every pad on its own, each press carrying its pad's device. The race reads the
## axes themselves (Input.get_joy_axis): it is not changed. A steering wheel's axes (WheelInput.pad_axis) give none.
## An axis of a connected device counts only once it has rested near 0 (under ARM_NEAR for ARM_REST seconds) since
## the device was seen: a pad's stick and triggers rest there and count at once, a wheel not known by its name (not
## in WheelInput.WHEEL_NAME) and taken for a pad has pedals resting at an end of their axes, which read as a stick
## held down (the menus scrolled without end: a Logitech Formula Force EX's separate pedals); passing through 0 while
## pressed is not resting. (The tests' devices, not connected, count at once.)
## The mouse's right click gives ui_cancel (back, as Escape), taken before any control has it (a button, a list).
## An autoload (MenuStick), moved behind the main scene once it is in, and behind any scene put in later.
extends Node

const DELAY := 0.4
const REPEAT := 0.12
const RELEASE := 0.6                              # of the dead zone: let go under it
const TRIGGER_ON := 0.5
const ARM_NEAR := 0.2                             # an axis resting under this...
const ARM_REST := 0.25                            # ... for this long (s) counts from then on

var _pads := {}                                   # device -> its state: [dir, t, trig (2), trig_t (2), {axis: rest s}]


func _ready() -> void:
	# the root's last child (its _input first): behind the main scene, added after the autoloads, and behind every
	# child added later (the main scene again after the data's rebuild, reload_current_scene: else that scene's menus
	# read the stick's motion events too, every step twice)
	_last()
	get_parent().child_entered_tree.connect(func(_n: Node): _last())


func _last() -> void:
	get_parent().move_child.call_deferred(self, -1)


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT:
		# the right click is back (ui_cancel, as Escape) everywhere, over a button or a list too
		if ev.pressed:
			_press("ui_cancel", -1)
		get_viewport().set_input_as_handled()
		return
	if ev is InputEventJoypadMotion and ev.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_TRIGGER_LEFT,
			JOY_AXIS_TRIGGER_RIGHT]:
		if not _pads.has(ev.device):
			_pads[ev.device] = _new_state()   # (a pad heard: read from now on)
		get_viewport().set_input_as_handled()


## Every pad connected or heard (its motion events), each on its own: its presses carry its device (the VS BATTLE's
## car page tells the players apart by it: PlayerInputs.menu_action).
func _process(delta: float) -> void:
	WheelInput.sync_buttons()   # (the wheel's gear buttons no pad action's)
	WheelInput.update_pad()     # (its d-pad and buttons 11-14 as the helper reads them apart)
	var pads := Input.get_connected_joypads()
	for dev: int in pads:
		if not _pads.has(dev):
			_pads[dev] = _new_state()
	for dev: int in _pads.keys():
		if _pads[dev][4].has(-1) and not dev in pads:
			_pads.erase(dev)   # (gone: its axes rest again when it comes back)
			continue
		_pad(dev, _pads[dev], delta)


static func _new_state() -> Array:
	return ["", 0.0, ["", ""], [0.0, 0.0], {}]


## Axis `a` of device `dev` for the menus: 0 until it has rested near 0 (ARM_NEAR, ARM_REST; a connected device's
## only: its state's key -1 marks it connected once).
func _axis(dev: int, st: Array, a: JoyAxis, delta: float) -> float:
	var v := WheelInput.pad_axis(dev, a)
	var rest: Dictionary = st[4]
	if not rest.has(-1):
		if not dev in Input.get_connected_joypads():
			return v
		rest[-1] = true
	var t: float = rest.get(a, 0.0)
	if t >= ARM_REST:
		return v
	t = t + delta if absf(v) < ARM_NEAR else 0.0
	rest[a] = t
	return v if t >= ARM_REST else 0.0


func _pad(dev: int, st: Array, delta: float) -> void:
	var v := Vector2(_axis(dev, st, JOY_AXIS_LEFT_X, delta), _axis(dev, st, JOY_AXIS_LEFT_Y, delta))
	var dz := PadInput.menu_deadzone
	var want := ""
	if st[0] != "" and _strength(v, st[0]) > dz * RELEASE:
		want = st[0]                                # held still (hysteresis)
	elif v.length() > dz:
		if absf(v.x) >= absf(v.y):
			want = "ui_right" if v.x > 0 else "ui_left"
		else:
			want = "ui_down" if v.y > 0 else "ui_up"
	if want != st[0]:
		st[0] = want
		if want != "":
			_press(want, dev)
			st[1] = DELAY
	elif st[0] != "":
		st[1] -= delta
		if st[1] <= 0.0:
			_press(st[0], dev)
			st[1] = REPEAT
	var trig: Array = st[2]
	var trig_t: Array = st[3]
	for k in 2:
		var a := _axis(dev, st, JOY_AXIS_TRIGGER_LEFT if k == 0 else JOY_AXIS_TRIGGER_RIGHT, delta)
		var action := "r4_maker_prev" if k == 0 else "r4_maker_next"
		if a > TRIGGER_ON:
			if trig[k] == "":
				trig[k] = action
				_press(action, dev)
				trig_t[k] = DELAY
			else:
				trig_t[k] -= delta
				if trig_t[k] <= 0.0:
					_press(action, dev)
					trig_t[k] = REPEAT
		elif a < TRIGGER_ON * RELEASE:
			trig[k] = ""


static func _strength(v: Vector2, action: String) -> float:
	match action:
		"ui_left":
			return -v.x
		"ui_right":
			return v.x
		"ui_up":
			return -v.y
		_:
			return v.y


## One press and its release, as a key's, from pad `dev`.
static func _press(action: String, dev := 0) -> void:
	for p in [true, false]:
		var e := InputEventAction.new()
		e.device = dev
		e.action = action
		e.pressed = p
		e.strength = 1.0 if p else 0.0
		Input.parse_input_event(e)
