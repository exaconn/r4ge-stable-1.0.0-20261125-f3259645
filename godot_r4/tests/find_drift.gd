## Prints the frames where the demo driver is drifting (mode 2) on a course, to pick screenshot frames.
extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	R4.load_tables()
	var p := CoursePath.load_course("res://data/courses/course_%04d/course.json" % int(args[0]))
	var cj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % args[1]))
	var c := CarPhysics.new()
	c.setup(cj, p)
	var pad := PadInput.new()
	c.race_state = 0
	var out := []
	for f in range(1, 2500):
		# same flow as Race: intro until 0x5a, GO after 0xd2
		if c.race_state == 0 and f >= 0x5a:
			c.race_state = 1
		if c.race_state == 1 and f > 0xd2:
			c.start_launch()
			c.race_state = 2
		if c.race_state >= 2:
			pad.autopilot(c)
		c.step()
		if c.mode == 2:
			out.append(f)
	print("drift frames: ", out)
	quit()
