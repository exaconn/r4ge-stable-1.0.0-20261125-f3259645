## OPTIONS > Fixes (RenderFixes, with display, -- --notitle): a street car (0338: its decal slots), a car without hubs
## (0069) and PAC-MAN (0517) built, their surfaces counted; the Fixes tab captured (fixes_tab.png); a shortcut chosen
## for "barrier_sides" (F7) and pressed (the fix turned on, Main.fix_key), then Ctrl+8 (its old key: none now); the
## settings left as they were. The Shadow opacity slider moved to 40 % (stored), then back.
## godot --path godot_r4 -s res://tests/fixes_test.gd -- --notitle
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var main: Node
var n := 0


func _initialize() -> void:
	var course: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/courses/course_0001/course.json"))
	for e in ["0338", "0069", "0517"]:
		var car: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % e))
		var v := CarView.new()
		var holder := Node3D.new()
		get_root().add_child(holder)
		v.build(car, e, holder, course)
		print(e, " parts ", _counts(v), " decal slots ", v.sticker_slots())
		holder.queue_free()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)


func _counts(v: CarView) -> Dictionary:
	var c := {}
	for p: String in v.parts:
		c[p] = (v.parts[p] as MeshInstance3D).mesh.get_surface_count()
	return c


func _key(code: Key, ctrl := false) -> InputEventKey:
	var k := InputEventKey.new()
	k.pressed = true
	k.physical_keycode = code
	k.keycode = code
	k.ctrl_pressed = ctrl
	return k


func _process(_d: float) -> bool:
	n += 1
	var o = main.get("_options")
	if n == 5:
		main.call("_show_home")
		main.call("_open_options")
		o.tabs.current_tab = 2
	elif n == 20:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/fixes_tab.png")
		(o.fix_keys["barrier_sides"] as Button).pressed.emit()
	elif n == 22:
		Input.parse_input_event(_key(KEY_F7))
	elif n == 25:
		print("barrier_sides key ", (o.fix_keys["barrier_sides"] as Button).text, "  binding ", o.binding())
		print("F7 ", main.call("fix_key", _key(KEY_F7)), "  box ", (o.fix_boxes["barrier_sides"] as CheckBox).button_pressed)
		print("Ctrl+8 ", main.call("fix_key", _key(KEY_8, true)), "  Ctrl+1 ", main.call("fix_key", _key(KEY_1, true)))
		main.call("fix_key", _key(KEY_F7))
		main.call("fix_key", _key(KEY_1, true))
		# Shadow opacity: the slider stored (its shader global set with it: tests/shadow_view.gd shows it), then back
		var so: HSlider = o.shadow_opacity
		print("shadow opacity slider ", so.value)
		so.value = 40
		print("shadow opacity 40 -> stored ", root.get_node("Settings").call("get_value", "fixes/shadow_opacity"))
		so.value = 70
		var s: Node = root.get_node("Settings")
		s.call("set_value", "fixes_keys/barrier_sides", RenderFixes.default_key(7))
		s.call("save")
		TestExit.finish(self)
	return false
