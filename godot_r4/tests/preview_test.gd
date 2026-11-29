## Car preview of the menu: a mouse drag on the picture orbits the view (the car stops turning), the wheel zooms, a
## double click returns to the game's view, the full-screen button puts the picture over the window and Esc brings
## it back. Saves user://preview_*.png. godot --path godot_r4 -s res://tests/preview_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var main: Node
var n := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/preview_%s.png" % name)


func _mouse(ev: InputEvent) -> void:
	var picker: CarPicker = main.get("_menu").picker
	picker._frame_input(ev)


func _process(_d: float) -> bool:
	n += 1
	var picker: CarPicker = main.get("_menu").picker
	match n:
		5:
			main.get("_title").queue_free()
			main.set("_title", null)
			main.get("_menu").visible = true
		20:
			var m := InputEventMouseMotion.new()
			m.button_mask = MOUSE_BUTTON_MASK_LEFT
			m.relative = Vector2(-120, 40)
			_mouse(m)
			for k in 3:
				var w := InputEventMouseButton.new()
				w.button_index = MOUSE_BUTTON_WHEEL_UP
				w.pressed = true
				_mouse(w)
			print("orbit yaw %.2f pitch %.2f zoom %.2f user %s" % [picker._orbit_yaw, picker._orbit_pitch, picker._zoom,
					picker._user_view])
		30:
			_shot("orbit")
			picker.set_full_screen(true)
		45:
			print("full screen ", picker._full_layer != null, " frame ", picker._frame.size)
			_shot("full")
			var e := InputEventAction.new()
			e.action = "ui_cancel"
			e.pressed = true
			Input.parse_input_event(e)
		55:
			print("back ", picker._full_layer == null, " frame ", picker._frame.size)
			var d := InputEventMouseButton.new()
			d.button_index = MOUSE_BUTTON_LEFT
			d.pressed = true
			d.double_click = true
			_mouse(d)
			print("reset user ", picker._user_view, " zoom ", picker._zoom)
		60:
			_shot("back")
			return TestExit.finish(self)
	return false
