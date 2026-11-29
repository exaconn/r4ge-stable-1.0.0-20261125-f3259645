## Headless check of the car lighting (FUN_800138fc port): drives with the demo pilot and prints the preset pair,
## blend weight, ambient (BK) and first light colour each time the pair changes (tunnel mouths, lamps).
## godot --headless --path godot_r4 -s res://tests/lighting_test.gd -- [course] [frames]
extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var course := int(args[0]) if args.size() > 0 else 1
	var frames := int(args[1]) if args.size() > 1 else 3000
	R4.load_tables()
	var path_json := "res://data/courses/course_%04d/course.json" % course
	var p := CoursePath.load_course(path_json)
	var l := CarLighting.from_course(JSON.parse_string(FileAccess.get_file_as_string(path_json)))
	var c := CarPhysics.new()
	c.setup(JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_0018/car.json")), p)
	var pad := PadInput.new()
	c.race_state = 1
	var last := -2
	var last_w := -1
	for f in frames:
		if f == 60:
			c.start_launch()
			c.race_state = 2
		if c.race_state >= 2:
			pad.autopilot(c)
		c.step()
		l.update(c)
		if l.pair != last or (l.weight != last_w and l.pair & 15 != (l.pair >> 4) & 15):
			print("f%5d seg %3d lane-lat %5d along %4d  pair 0x%02x  w %4d  bk %s  c0 %s  flags %d" % [
				f, c.seg, c.lat_norm, c.along_frac, l.pair & 0xff, l.weight, l.ambient, l.colours[0], l.flags])
			last = l.pair
			last_w = l.weight
	quit()
