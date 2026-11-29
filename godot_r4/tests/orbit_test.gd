## Right-stick camera orbit: simulates the stick (right, then up, then released) on course 1 with the demo pilot
## and prints the camera orbit angles; with a display and "shots", saves user://orbit_NNN.png.
## godot --path godot_r4 -s res://tests/orbit_test.gd -- [shots]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var race: Race
var n := 0


func _initialize() -> void:
	race = Race.new()
	race.course_id = 1
	race.demo = true
	root.add_child(race)


func _physics_process(_delta: float) -> bool:
	n += 1
	if n == 300:
		TestInput.stick(1.0, 0.0)
	if n == 340:
		TestInput.stick(0.0, 1.0)   # down: the view raised (the vertical inverted)
	if n == 380:
		TestInput.stick(0.0, 0.0)
	if n % 20 == 0 and n >= 280:
		print("f%d orbit yaw %d pitch %d  cam yaw %d pitch %d" % [race.frame, race.cam.orbit_yaw, race.cam.orbit_pitch,
				race.cam.yaw, race.cam.pitch])
	if OS.get_cmdline_user_args().has("shots") and n in [330, 370, 420]:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/orbit_%03d.png" % n)
	return TestExit.end(self, n >= 430)
