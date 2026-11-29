## Headless check of the car lights (FUN_80015f60 port): night course, throttle held, brake held for 20 frames;
## prints the tail / brake light levels, the headlight flag, the number of trail ribbons and the afterimage state
## (armed for the test).
## godot --headless --path godot_r4 -s res://tests/lights_test.gd -- [course] [shots]
## (with a display and "shots": saves user://lights_NNN.png while braking)
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var max_ribbons := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	race = Race.new()
	race.course_id = int(args[0]) if args.size() > 0 else 15
	root.add_child(race)


func _physics_process(_delta: float) -> bool:
	n += 1
	if n == 1:
		Input.action_press("r4_gas")
		if OS.get_cmdline_user_args().has("shots"):
			root.size = Vector2i(1920, 1080)   # also checks the trails against the canvas_items stretch
	if n == 400:
		Input.action_press("r4_brake")
	if n == 420:
		Input.action_release("r4_brake")
	if OS.get_cmdline_user_args().has("shots") and n in [398, 404, 408, 412]:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/lights_%03d.png" % n)
	var l := race.view.lights
	max_ribbons = maxi(max_ribbons, (l.overlay.sv.size() / 4))
	if n % 5 == 0 and n >= 395 and n <= 470:
		print("f%d brake(0x2a2) %d flags %d tail(0x18) %d brake(0x19) %d head trail %d tail trail %d ribbons %d  afterimage state %d count %d" % [
			race.frame, race.car.brake, race.view.lighting.flags, l.tail_level, l.brake_level, l.head_count, l.tail_count,
			(l.overlay.sv.size() / 4), l.ghost_state, l.ghost_count])
	if n >= 1200:
		print("max ribbons in a frame: ", max_ribbons)
		return TestExit.finish(self)
	return false
