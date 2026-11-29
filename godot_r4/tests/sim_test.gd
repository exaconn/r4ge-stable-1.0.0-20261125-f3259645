## Headless check of the physics port: drives a lap with the game's own post-finish autopilot steering
## (state >= 4 branch of FUN_80022d0c) but full throttle, and prints telemetry.
## godot --headless --path godot_r4 -s res://tests/sim_test.gd -- [course] [car] [frames]
extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var course := int(args[0]) if args.size() > 0 else 1
	var car_entry := args[1] if args.size() > 1 else "0018"
	var frames := int(args[2]) if args.size() > 2 else 3000
	var demo := args.size() > 3 and args[3] == "demo"
	var pad := PadInput.new()
	R4.load_tables()
	var p := CoursePath.load_course("res://data/courses/course_%04d/course.json" % course)
	var cj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % car_entry))
	var c := CarPhysics.new()
	c.setup(cj, p)
	print("course %d: %d segs, lap %d, start seg %d | car %s top_gear %d vmax %d  seg=%d yaw=%d prog=%d" % [
		course, p.n, p.lap_length, p.start_segment, c.car_name, c.top_gear, c.vmax, c.seg, c.yaw, c.progress()])
	c.race_state = 1
	var t0 := Time.get_ticks_usec()
	var lap_frame := -1
	var walls := 0
	var drifts := 0
	var max_kmh := 0
	for f in frames:
		if f == 60:
			c.start_launch()
			c.race_state = 2
		var pm := c.mode
		if demo:
			if c.race_state >= 2:
				pad.autopilot(c)
			c.step()
		else:
			if c.race_state >= 2:
				c.race_state = 4
			c.in_thr = 0xff
			c.in_brk = 0
			c.in_flags = 0x20
			c.step()
			c.race_state = 2
		if c.wall_hit:
			walls += 1
		if c.mode == 2 and pm != 2:
			drifts += 1
		max_kmh = maxi(max_kmh, c.kmh())
		if lap_frame < 0 and c.progress() >= p.lap_length:
			lap_frame = f
		if f % 150 == 0:
			print("f%5d seg %3d lat %5d spd %4d (%3d km/h) g%d rpm %5d mode %d yaw %4d vdir %4d tgt %4d pitch %4d roll %4d y %6d prog %6d wall %d" % [
				f, c.seg, c.lat, c.speed, c.kmh(), c.gear, c.rpm, c.mode, c.yaw, c.vdir, c.yaw_tgt, c.pitch, c.roll, c.r_y, c.progress(), c.wall_hit])
	var us := Time.get_ticks_usec() - t0
	print("done: %d frames in %.1f ms (%.1f us/frame); lap at frame %d (%.2f s); max %d km/h; wall frames %d; drifts %d" % [
		frames, us / 1000.0, float(us) / frames, lap_frame, lap_frame / 30.0, max_kmh, walls, drifts])
	quit()
