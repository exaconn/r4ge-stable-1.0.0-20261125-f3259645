## The tests' input, sent through Input.parse_input_event: a button, an action or a key pressed and released at once,
## a key held or let go, the right stick. In a test: const TestInput := preload("res://tests/test_input.gd").
extends RefCounted


## The pad's button `b` pressed and released.
static func pad(b: JoyButton) -> void:
	for p in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = p
		Input.parse_input_event(e)


## The action `a` pressed and released.
static func act(a: String) -> void:
	for p in [true, false]:
		var e := InputEventAction.new()
		e.action = a
		e.pressed = p
		Input.parse_input_event(e)


## The key `k` pressed and released (with Shift), typing the character `uni` (0 none).
static func key(k: Key, shift := false, uni := 0) -> void:
	for p in [true, false]:
		_send(k, p, shift, uni)


## The key `k` held down (`on`) or let go.
static func hold(k: Key, on: bool) -> void:
	_send(k, on)


## The right stick at (x, y).
static func stick(x: float, y: float) -> void:
	for a in [[JOY_AXIS_RIGHT_X, x], [JOY_AXIS_RIGHT_Y, y]]:
		var e := InputEventJoypadMotion.new()
		e.device = 0
		e.axis = a[0]
		e.axis_value = a[1]
		Input.parse_input_event(e)


static func _send(k: Key, on: bool, shift := false, uni := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.shift_pressed = shift
	e.unicode = uni
	e.pressed = on
	Input.parse_input_event(e)
