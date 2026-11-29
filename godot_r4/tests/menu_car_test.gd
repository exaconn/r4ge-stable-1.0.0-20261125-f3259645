## The menus' car (with display): CarPicker, the modern reflections in SHOOTING HOOPS' sky (menu_car.png), the stick's
## orbit and zoom simulated by its variables moved (menu_car2.png), no reflection (menu_car_off.png).
## godot --path godot_r4 -s res://tests/menu_car_test.gd
extends SceneTree

var p: CarPicker
var t := 0.0
var step := 0
var t_step := 1.5


func _initialize() -> void:
	PadInput.setup_actions()   # the game's actions, as Main makes them (the menus read them on any input event)
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	p = CarPicker.new()
	ui.add_child(p)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _process(d: float) -> bool:
	t += d
	if t > 0.2 and p.selected < 0 or (t > 0.2 and p.get("_view") == null):
		p.set_items([{"entry": "0118", "title": "TEST", "info": "", "maker": "Assoluto"}], 0)
	if t < t_step:
		return false
	t_step = t + 1.0
	match step:
		0:
			_shot("menu_car.png")
			var faces: Array = (p.get("_cube") as CarReflections).textures()
			for k in faces.size():
				var im: Image = faces[k].get_image()
				var mean := im.duplicate()
				mean.resize(1, 1, Image.INTERPOLATE_BILINEAR)
				im.save_png(OS.get_user_data_dir() + "/menu_face%d.png" % k)
				print("face %d %s mean %s" % [k, im.get_size(), mean.get_pixel(0, 0)])
			p.set("_orbit_yaw", 2.0)
			p.set("_zoom", 0.6)
			p.set("_user_view", true)
		1:
			_shot("menu_car2.png")
			CarPicker.reflections_off = true
		2:
			_shot("menu_car_off.png")
			quit()
			return true
	step += 1
	return false
