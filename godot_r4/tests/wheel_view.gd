## Debug: a car alone, its wheels turned by `wheel_spin` steps, a rear and a front wheel seen from the side, close;
## saves user://wheel_K.png ("back": from behind). godot --path godot_r4 -s res://tests/wheel_view.gd -- [entry] [back] [oblique]
extends SceneTree

var view: CarView
var car: CarPhysics
var cam: Camera3D
var n := 0
var shot := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var entry: String = args[0] if args.size() > 0 else "0018"
	R4.load_tables()
	var f := "res://data/courses/course_0001/course.json"
	var cj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f))
	var path := CoursePath.load_course(f)
	var car_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % entry))
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.3, 0.5, 0.3)
	we.environment = e
	root.add_child(we)
	var holder := Node3D.new()
	root.add_child(holder)
	view = CarView.new()
	view.build(car_json, entry, holder, cj)
	car = CarPhysics.new()
	car.setup(car_json, path, 0)
	for k in 30:
		car.step()
	cam = Camera3D.new()
	cam.fov = 30
	root.add_child(cam)


func _process(_d: float) -> bool:
	n += 1
	car.wheel_spin = (shot * 256) & 0xfff   # 1/16 turn per picture
	view.place(car, false)
	var rw := view.parts["rear_wheels"] as Node3D
	var side := rw.global_basis.x.normalized()
	if OS.get_cmdline_user_args().has("back"):
		side = (view.parts["body"] as Node3D).global_basis.z.normalized()
	var at := rw.global_position
	var dist := 2.2
	if OS.get_cmdline_user_args().has("oblique"):
		# ("oblique": from 50 degrees off the side, closer: the tyre's bevel and tread)
		# a front wheel, from ahead and its side
		rw = view.parts["front_left"] as Node3D
		at = rw.global_position
		side = rw.global_basis.x.normalized()
		side = (side * 0.64 - (view.parts["body"] as Node3D).global_basis.z.normalized() * 0.77).normalized()
		dist = 1.3
	cam.global_transform = Transform3D.IDENTITY.translated(at + side * dist + Vector3(0, 0.1, 0)).looking_at(at, Vector3.UP)
	if n % 3 == 2:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/wheel_%d.png" % shot)
		shot += 1
	return shot >= 9
