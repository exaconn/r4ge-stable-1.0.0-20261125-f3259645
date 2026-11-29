## Bodywork reflections in daylight: a time attack with the reflections shown in the race (demo pilot); the
## right stick turns the camera to the side and the back of the car, user://refl_NN_FFF.png are saved.
## godot --path godot_r4 -s res://tests/refl_test.gd -- [course] [car]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var race: Race
var n := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	race = Race.new()
	race.course_id = int(args[0]) if args.size() > 0 else 1
	race.car_entry = args[1] if args.size() > 1 else "0018"
	race.demo = true
	race.reflections_in_race = true
	root.add_child(race)


func _physics_process(_delta: float) -> bool:
	n += 1
	if n == 320:
		TestInput.stick(1.0, 0.0)
	if n in [300, 330, 345, 360]:
		var f := OS.get_user_data_dir() + "/refl_%02d_%03d.png" % [race.course_id, n]
		root.get_viewport().get_texture().get_image().save_png(f)
		print("saved ", f)
	return TestExit.end(self, n >= 361)
