## The headlights on the other cars (with display, `-- --notitle`): a Grand Prix's grid on a night course, paused, a camera
## behind a rival: a beam lit from 8 m behind it (car_beam_on.png), then off (car_beam_off.png), then a
## searchlight from 25 m above (car_spot_on.png); the car's brightness.
## godot --path godot_r4 -s res://tests/car_beam_test.gd -- --notitle
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var main: Node
var t := 0.0
var step := 0
var t_step := 3.0
var cam: Camera3D


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	var im := root.get_viewport().get_texture().get_image()
	im.save_png(OS.get_user_data_dir() + "/" + name)
	var part := im.get_region(Rect2i(400, 200, 480, 240))
	part.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	print("%s: middle of the screen %s" % [name, part.get_pixel(0, 0)])


func _process(d: float) -> bool:
	t += d
	if t < t_step:
		return false
	t_step = t + 1.0
	match step:
		0:
			main.call("_open_debug")
			step = 1
		1:
			var m: Control = main.get("_menu")
			(m.get("mode") as OptionButton).select(1)
			m.call("on_mode")
			(m.get("course") as OptionButton).select(3)   # BRIGHTEST NITE
			(m.get("start") as Button).pressed.emit()
			step = 2
		2:
			var r: Race = main.get("_race")
			if r == null or r.state < 1 or r.rival_views.is_empty():
				return false
			paused = true
			var v: CarView = r.rival_views[6]
			var body := v.parts["body"] as Node3D
			var fwd := -body.global_basis.z.normalized()
			var c := v.body_centre()
			cam = Camera3D.new()
			cam.fov = 40.0
			cam.far = 6000.0
			cam.process_mode = Node.PROCESS_MODE_ALWAYS
			r.add_child(cam)
			cam.global_position = c - fwd * 9.0 + Vector3.UP * 1.2
			cam.look_at(c)
			cam.current = true
			var lamp := c - fwd * 8.0
			# (the race paused: its _update_lamps no longer writes them) slot 0's two lamps, the others off
			for i in Race.LAMP_AT.size():
				RenderingServer.global_shader_parameter_set(Race.LAMP_AT[i], Vector4())
			for i in 2:
				var o := body.global_basis.x.normalized() * (0.7 if i == 0 else -0.7)
				RenderingServer.global_shader_parameter_set(Race.LAMP_AT[i], Vector4(lamp.x + o.x, lamp.y, lamp.z + o.z, 1.0))
			RenderingServer.global_shader_parameter_set(Race.LAMP_DIR[0], fwd)
			RenderingServer.global_shader_parameter_set(Race.LAMP_COL[0], Vector3(1, 1, 0.667))
			step = 3
		3:
			_shot("car_beam_on.png")
			for i in 2:
				RenderingServer.global_shader_parameter_set(Race.LAMP_AT[i], Vector4())
			step = 4
		4:
			_shot("car_beam_off.png")
			# a helicopter's searchlight 25 m above the car, a little ahead, aimed at it, its spot 4 m across
			var r: Race = main.get("_race")
			var c := r.rival_views[6].body_centre()
			var lamp := c + Vector3.UP * 25.0
			var aim := (c - lamp).normalized()
			RenderingServer.global_shader_parameter_set(&"r4_spot0", Vector4(lamp.x, lamp.y, lamp.z, 1.0))
			RenderingServer.global_shader_parameter_set(&"r4_spot0_dir", Vector4(aim.x, aim.y, aim.z, 4.0 / 25.0))
			step = 5
		5:
			_shot("car_spot_on.png")
			RenderingServer.global_shader_parameter_set(&"r4_spot0", Vector4())
			TestExit.finish(self)
			return TestExit.finish(self)
	return false
