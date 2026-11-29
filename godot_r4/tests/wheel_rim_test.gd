## The wheels' inner rims in front of their own tyres (CarView._wheel_part): on every car's wheel part no rim is
## sorted behind the tyre's tread or bevel; then the rear wheels of the Terrazi STARLIGHT (car 0069, a rim 4 biases behind
## its tyre in the game's data) drawn from their inner side at 45 degrees, 3 m away: the rim green, the tyre magenta. The
## rim's visible area must be the whole of its ellipse (wheel_rim.png), no crescent of the tyre over it.
## `-- --supernova`: its rear wheels (outer rim -20, tyre -16: the far rim must not come through the tread).
## godot --path godot_r4 -s res://tests/wheel_rim_test.gd
extends SceneTree

var n := 0
var view: CarView
var cam: Camera3D


func _initialize() -> void:
	var bad := 0
	var parts := 0
	var cv := CarView.new()
	for d in DirAccess.get_directories_at("res://data/cars"):
		if not d.begins_with("car_"):
			continue
		var e := d.substr(4)
		cv._dir = "res://data/cars/%s/" % d
		cv._entry = e
		cv._car_json = JSON.parse_string(FileAccess.get_file_as_string(cv._dir + "car.json"))
		cv._disc_xs = {}
		for part in ["front_left", "front_right", "rear_wheels"]:
			var res: Array = cv._wheel_mesh(part)
			if res.is_empty():
				continue
			parts += 1
			var tyre := 127
			var rim := -128
			for i in (res[1] as Array).size():
				var role: String = (res[1][i] as String).get_slice("@", 1)
				if role in ["tread", "bevel", "rim", "rim_solid"]:
					for c: Color in (res[0] as ArrayMesh).surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
						var b: int = CarView.bias_of(c)
						if role in ["tread", "bevel"]:
							tyre = mini(tyre, b)
						else:
							rim = maxi(rim, b)
			if rim != -128 and tyre != 127 and rim > tyre:
				bad += 1
				print("  %s %s: rim %d behind tyre %d" % [e, part, rim, tyre])
	print("wheel parts %d  rim behind its tyre %d" % [parts, bad])
	var root3 := Node3D.new()
	get_root().add_child(root3)
	var course: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/courses/course_0001/course.json"))
	view = CarView.new()
	var entry := "0096" if "--supernova" in OS.get_cmdline_user_args() else "0069"
	view.build(JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % entry)), entry, root3, course)
	for p: String in view.parts:
		var mi: MeshInstance3D = view.parts[p]
		mi.visible = p == "rear_wheels"
		mi.scale = Vector3.ONE * CarView.SCALE
		if p != "rear_wheels":
			continue
		for i in mi.mesh.get_surface_count():
			var sm: ShaderMaterial = mi.mesh.surface_get_material(i)
			sm.set_shader_parameter("textured", false)
			sm.set_shader_parameter("bk", Vector3.ONE)
			sm.set_shader_parameter("lcm", Basis())
			sm.set_shader_parameter("base_colour", Vector3(0, 1, 0) if _is_rim(mi, i) else Vector3(1, 0, 1))
	cam = Camera3D.new()
	root3.add_child(cam)
	cam.current = true
	cam.fov = 10.0
	# the wheel at -x: its rim on the inner side (x = -97 units) looked at from the middle of the car
	var c := Vector3((-89.0 if entry == "0096" else -97.0) * CarView.SCALE, 0, 0)
	cam.look_at_from_position(c + Vector3(sin(deg_to_rad(45.0)), 0, cos(deg_to_rad(45.0))) * 3.0, c)
	var bg := WorldEnvironment.new()
	bg.environment = Environment.new()
	bg.environment.background_mode = Environment.BG_COLOR
	bg.environment.background_color = Color.BLACK
	root3.add_child(bg)


func _is_rim(mi: MeshInstance3D, i: int) -> bool:
	return i in view.rim_surfaces(mi)


func _process(_d: float) -> bool:
	n += 1
	if n < 12:
		return false
	var im := get_root().get_viewport().get_texture().get_image()
	im.save_png("user://wheel_rim.png")
	var size := im.get_size()
	var green := 0
	var lo := size
	var hi := Vector2i.ZERO
	for y in size.y:
		for x in size.x:
			var c := im.get_pixel(x, y)
			if c.g > 0.5 and c.r < 0.3:
				green += 1
				lo = lo.min(Vector2i(x, y))
				hi = hi.max(Vector2i(x, y))
	# the rim's own ellipse from its height, the wheel seen at 45 degrees: its width is that height * cos 45
	var h := float(hi.y - lo.y + 1)
	var whole := PI * h * 0.5 * h * 0.5 * cos(deg_to_rad(45.0))
	print("rim %d x %d  green %d  whole ellipse %.0f  shown %.3f" % [hi.x - lo.x + 1, hi.y - lo.y + 1, green, whole, green / whole])
	quit()
	return true
