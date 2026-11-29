## Scripted drift check: full speed on the start straight, then a brake tap while turning right.
## godot --headless --path godot_r4 --quit-after 5 -s res://tests/drift_test.gd -- [course] [car] [brake|lift]
extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var course := int(args[0]) if args.size() > 0 else 1
	var car_entry := args[1] if args.size() > 1 else "0018"
	var how := args[2] if args.size() > 2 else "brake"
	R4.load_tables()
	var p := CoursePath.load_course("res://data/courses/course_%04d/course.json" % course)
	var cj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % car_entry))
	var c := CarPhysics.new()
	c.setup(cj, p)
	c.race_state = 1
	for f in 420:
		if f == 60:
			c.start_launch()
			c.race_state = 2
		c.in_flags = 0x20
		c.in_thr = 0xff
		c.in_brk = 0
		if f >= 250 and f < 272:
			c.in_flags |= 2
			if how == "brake" and f >= 256 and f < 259:
				c.in_brk = 0x90 + (f - 256) * 4
			if how == "lift" and f >= 250 and f < 268:
				c.in_thr = 0
		if f >= 285 and f < 305:
			c.in_flags |= 1  # counter-steer
		c.step()
		if f >= 245 and f < 380 and f % 3 == 0:
			print("f%4d mode %d spd %4d (%3d) g%d rpm %5d acc %4d pc %3d bt %2d thr %3d yaw %4d slip %5d drift_e %6d rate %6d lift %2d lat %5d wall %d" % [
				f, c.mode, c.speed, c.kmh(), c.gear, c.rpm, c.accel, c.power_cut, c.bounce_t, c.throttle, c.yaw, R4.angdiff(c.yaw, c.vdir),
				c.drift_e, c.drift_rate, c.lift_t, c.lat, c.wall_hit])
	quit()
