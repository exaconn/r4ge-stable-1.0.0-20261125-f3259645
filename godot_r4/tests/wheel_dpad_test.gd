## The wheel's d-pad apart from its buttons 11-14 (WheelInput.split): Godot gives a hat as buttons 11-14, a G25's own
## buttons 11-14 the same numbers. tools/r4_ffb (--dry: its DRYPAD command plays the wheel's) reports them apart (JOY,
## PAD lines): the d-pad up (the menus' up, button 11 by default) holds ui_up and not the view bound to the wheel's
## own button 11 (RAW + 11), and the other way round; both let go; the labels; nothing told apart once the helper is
## gone. godot --headless --path godot_r4 -s res://tests/wheel_dpad_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var n := 0
var bad := false


func _initialize() -> void:
	WheelInput.fake = {"axes": [0.0, -1.0, -1.0], "buttons": [], "name": "Test Racing Wheel"}
	WheelInput.enabled = true
	WheelInput.ff_enabled = false   # (the helper runs for the d-pad all the same)
	WheelInput.helper_args = ["--dry"]
	WheelInput.buttons["view"] = WheelInput.RAW + 11
	PlayerInputs.choice[0] = "dev:Test Racing Wheel#0"
	PadInput.setup_actions()
	WheelInput.start()


func _check(what: String, ok: bool) -> void:
	bad = bad or not ok
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _state() -> String:
	return "button 11 %s, own button 11 %s, ui_up %s, r4_view %s" % [WheelInput.button(11),
			WheelInput.button(WheelInput.RAW + 11), Input.is_action_pressed("ui_up"), Input.is_action_pressed("r4_view")]


func _process(_d: float) -> bool:
	n += 1
	WheelInput.sync_buttons()
	WheelInput.update_pad()
	match n:
		30:
			_check("helper started with the force feedback off, the wheel's joystick told apart (status '%s')" %
					WheelInput.status, WheelInput.split())
			_check("labels: %s / %s" % [WheelInput.button_label(11), WheelInput.button_label(WheelInput.RAW + 11)],
					WheelInput.button_label(11) == "d-pad up" and WheelInput.button_label(WheelInput.RAW + 11) == "button 11")
			WheelInput._line("DRYPAD 1 0")
		45:
			_check("d-pad up: %s" % _state(), WheelInput.button(11) and not WheelInput.button(WheelInput.RAW + 11)
					and Input.is_action_pressed("ui_up") and not Input.is_action_pressed("r4_view"))
			WheelInput._line("DRYPAD 0 1")
		60:
			_check("own button 11: %s" % _state(), not WheelInput.button(11) and WheelInput.button(WheelInput.RAW + 11)
					and not Input.is_action_pressed("ui_up") and Input.is_action_pressed("r4_view"))
			WheelInput._line("DRYPAD 0 0")
		75:
			_check("both let go: %s" % _state(), not WheelInput.button(11) and not WheelInput.button(WheelInput.RAW + 11)
					and not Input.is_action_pressed("ui_up") and not Input.is_action_pressed("r4_view"))
			WheelInput.shutdown()
		80:
			_check("the helper gone: nothing told apart (%s)" % WheelInput.button_label(11),
					not WheelInput.split() and WheelInput.button_label(11) == "button 11")
			WheelInput.fake = {}
			return TestExit.end(self, true, 1 if bad else 0)
	return false
