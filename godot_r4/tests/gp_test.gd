## Headless Grand Prix check: the player (demo pilot, grid slot 7) and the 7 AI rivals on a course; prints the
## running order, speeds and AI states, and counts car/car contacts.
## godot --headless --path godot_r4 -s res://tests/gp_test.gd -- [course] [car] [frames] [difficulty 0-3]
extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var course := int(args[0]) if args.size() > 0 else 1
	var car_entry := args[1] if args.size() > 1 else "0018"
	var frames := int(args[2]) if args.size() > 2 else 3000
	var diff := int(args[3]) if args.size() > 3 else 0
	R4.load_tables()
	var cpath := "res://data/courses/course_%04d/course.json" % course
	var cj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(cpath))
	var p := CoursePath.load_course(cpath)
	var pj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % car_entry))
	var player := CarPhysics.new()
	player.setup(pj, p, 7)
	var ai := RivalAI.new()
	var su: Array = cj["ai"]["gp_setups"]
	ai.setup(cj, player, su[0]["templates"][diff])
	var models := []
	for e in ["0038", "0058", "0078"]:
		models.append(JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % e)))
	ai.add_rivals(cj, p, 0, diff, models)
	var pad := PadInput.new()
	var contacts := 0
	var t0 := Time.get_ticks_usec()
	for f in frames:
		var state := 1 if f < 60 else 2
		player.race_state = state
		if f == 60:
			player.start_launch()
		if state >= 2:
			pad.autopilot(player)
		ai.step_cars(state)
		for c: CarPhysics in ai.cars:
			if c.wall_hit & 8:
				contacts += 1
		if f % 300 == 0 or f == frames - 1:
			var line := "f%5d " % f
			for en in ai.order:
				var c: CarPhysics = en[2]
				line += "%s%d:%d/%d " % ["P" if c == player else "R", en[0], c.kmh(), int(en[1])]
			print(line)
	var us := Time.get_ticks_usec() - t0
	for r in ai.rivals:
		print("R%d seg %d lat %d spd %d km/h vmax %d gear %d mode %d lane %d/%d slide %d ramp %d" % [r.index, r.seg, r.lat_norm,
				r.kmh(), r.ai_vmax >> 8, r.ai_gear, r.line_mode, r.lane_cur, r.lane_tgt, r.slide_state, r.ramp_t])
	print("%d frames, %.1f us/frame, contacts %d" % [frames, float(us) / frames, contacts])
	# RivalCar.ai <-> RivalAI.rivals is a reference cycle (Race._drop_ai): broken, else all of it leaked at exit
	for r in ai.rivals:
		r.ai = null
	ai.rivals.clear()
	ai.cars.clear()
	quit()
