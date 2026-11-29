## The left stick in the menus (with display, `-- --notitle`): on the main menu the stick is held down for 1 s, a
## motion event every frame (as a pad's jitter gives), then let go: the focus steps once, then after MenuStick.DELAY
## every MenuStick.REPEAT (about 6 steps, not one a frame); then Shift+F5 opens
## DEBUG and Shift+F5 again closes it; then a node added to the root (as the main scene again after the data's\n## rebuild): MenuStick moved behind it (else the menus read the stick twice); then a right click gives ui_cancel.
## godot --path godot_r4 -s res://tests/menu_stick_test.gd -- --notitle
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var n := 0
var steps := 0
var last: Control
var t0 := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _motion(v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = JOY_AXIS_LEFT_Y
	e.axis_value = v
	Input.parse_input_event(e)


func _process(_d: float) -> bool:
	n += 1
	if n == 5:
		main.call("_show_home")
	if n == 30:
		last = root.get_viewport().gui_get_focus_owner()
		t0 = Time.get_ticks_msec()
	if n >= 30 and Time.get_ticks_msec() - t0 < 1000:
		_motion(0.97 + 0.03 * sin(n))
		var f := root.get_viewport().gui_get_focus_owner()
		if f != last:
			steps += 1
			last = f
	elif n >= 30 and t0 > 0 and steps >= 0 and not has_meta("let_go"):
		set_meta("let_go", true)
		_motion(0.0)
		print("stick held 1 s: ", steps, " steps (a frame each before: ", n - 30, " frames)")
		TestInput.key(KEY_F5, true)
		set_meta("f5", n)
	elif has_meta("f5") and n == int(get_meta("f5")) + 10:
		print("Shift+F5: DEBUG visible ", main.get("_menu").visible, "  home covered ", main.get("_home").covered)
		TestInput.key(KEY_F5, true)
	elif has_meta("f5") and n == int(get_meta("f5")) + 20:
		print("Shift+F5 again: home visible ", main.get("_home").visible, "  DEBUG hidden ", not main.get("_menu").visible)
		# a scene put in later (the main scene again after the data's rebuild): MenuStick moved behind it
		root.add_child(Node.new())
	elif has_meta("f5") and n == int(get_meta("f5")) + 23:
		var ok := root.get_child(-1) == root.get_node(^"MenuStick")
		print("%s MenuStick the root's last child after a scene added (%s)" % ["ok  " if ok else "FAIL", root.get_child(-1).name])
		set_meta("ok", ok)
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_RIGHT
		m.pressed = true
		m.position = Vector2(200, 200)
		Input.parse_input_event(m)
	elif has_meta("f5") and n == int(get_meta("f5")) + 24:
		var back := Input.is_action_just_pressed("ui_cancel")
		var ok: bool = get_meta("ok") and back
		print("%s the right click gives ui_cancel (back): %s" % ["ok  " if back else "FAIL", back])
		TestExit.finish(self, 0 if ok else 1)
	return false
