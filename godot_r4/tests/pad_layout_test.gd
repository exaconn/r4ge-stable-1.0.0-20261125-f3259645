## The pads' layouts in the race (PadInput.layouts, OPTIONS > Input; not the menus'): a VS BATTLE player's pad
## (device 0): classic cross the throttle, L2 the gear down (once while it trembles round the press); modern cross the gear up, R2 the throttle in proportion
## (the trigger's curve), L2 the brake. godot --headless --path godot_r4 -s res://tests/pad_layout_test.gd
extends SceneTree

var n := 0
var bad := false
var p := PadInput.new()


func _initialize() -> void:
	PadInput.setup_actions()
	p.device = 0
	p.player = 1
	PadInput.layouts[1] = "classic"


func _physics_process(_d: float) -> bool:
	n += 1
	match n:
		2:
			_btn(JOY_BUTTON_A, true)
		3:
			p.poll()
			var b := p.bytes()
			_check("classic: cross the throttle", b[1] == 0xff and b[3] & 4 == 0)
			_btn(JOY_BUTTON_A, false)
			_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		4:
			p.poll()
			var b := p.bytes()
			_check("classic: L2 the gear down, no brake", b[3] & 8 != 0 and b[2] == 0)
			_axis(JOY_AXIS_TRIGGER_LEFT, 0.45)      # trembling under the press, above the release: still held
		40:
			p.poll()
			var b := p.bytes()
			_axis(JOY_AXIS_TRIGGER_LEFT, 0.6)
			set_meta("tremble", b[3] & 8)
		41:
			p.poll()
			var b := p.bytes()
			_check("classic: L2 trembling round the press, one gear only", int(get_meta("tremble")) == 0 and b[3] & 8 == 0)
			_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
			PadInput.layouts[1] = "modern"
		42:
			p.poll()
			_btn(JOY_BUTTON_A, true)
			_axis(JOY_AXIS_TRIGGER_RIGHT, 0.5)
		43:
			p.poll()
			var b := p.bytes()
			_check("modern: cross the gear up, no throttle from it; R2 half the throttle (%d)" % b[1],
					b[3] & 4 != 0 and b[1] == int(0.5 * 255.0))
			_btn(JOY_BUTTON_A, false)
			# the max range at 84 %: a trigger stopping at 0.84 gives the full throttle, half of it half
			PadInput.trigger_range[1][0] = 0.84
			_axis(JOY_AXIS_TRIGGER_RIGHT, 0.84)
		44:
			p.poll()
			var full := p.bytes()[1]
			_axis(JOY_AXIS_TRIGGER_RIGHT, 0.42)
			p.poll()
			Input.flush_buffered_events()
			var half := p.bytes()[1]
			PadInput.trigger_range[1][0] = 1.0
			_check("modern: max range 84 %%: R2 at 0.84 full (%d), at 0.42 half (%d)" % [full, half],
					full == 0xff and half == int(0.5 * 255.0))
			_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
			_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		45:
			p.poll()
			var b := p.bytes()
			_check("modern: L2 the brake, no gear", b[2] == 0xff and b[3] & 8 == 0)
			_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
			PadInput.layouts[1] = "classic"
			if bad:
				quit(1)
			return true
	return false


func _check(what: String, ok: bool) -> void:
	bad = bad or not ok
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _btn(b: JoyButton, on: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = b
	e.pressed = on
	Input.parse_input_event(e)


func _axis(a: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)
