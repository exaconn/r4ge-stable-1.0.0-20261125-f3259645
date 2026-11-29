## DEBUG's "Unlock all cars" (the garage full, the PAC-MAN open); DEBUG's Custom Race (DebugMenu mode 3): its rows (laps, AI level, cars) shown in that mode alone, race_params
## carrying them; then a race of 1 lap, 3 cars (2 rivals) on the Expert template, driven by the demonstration pilot
## (--autopilot) to the finish: its laps, rivals, the player's grid slot (behind the rivals), the template, no records;
## a stage 3 car on HELTER SKELTER (stage 1), Expert: the AI setup scaled (Race.custom_speed, STAGE_TOP_KMH, CUSTOM_BOOST),
## the rubber band's reach halved (CUSTOM_RUBBER).
## godot --path godot_r4 -s res://tests/custom_race_test.gd -- --notitle --autopilot
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var main: Node
var fails := 0
var started := false
var frames := 0
var checked := false
var fastest := {}   # rival index -> [its highest speed, its car's top speed] (game units)
var boost_top := 0  # the highest speed of a rival during its start boost (allowed over its car's)


func _initialize() -> void:
	DirAccess.remove_absolute(OS.get_user_data_dir() + "/settings.cfg")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _done() -> void:
	print("FAILS %d" % fails)
	TestExit.finish(self, 1 if fails else 0)


func _rows(m: DebugMenu) -> bool:
	return [m.laps, m.ai_level, m.car_count].all(func(o: Control): return o.is_visible_in_tree())


func _process(_d: float) -> bool:
	frames += 1
	if not started and frames == 30:
		var m: DebugMenu = main.get("_menu")
		# "Unlock all cars": the 16 teams and makers' 19 cars and their STAGE 4 EXTRA in the garage, the PAC-MAN open
		var before := GpProgress.garage_entries().size()
		(m.get("_unlock_cars") as Button).pressed.emit()
		_check("Unlock all cars: garage %d -> %d cars (320), PAC-MAN %s" % [before, GpProgress.garage_entries().size(),
				GpProgress.pacman_open()], GpProgress.garage_entries().size() == 320 and GpProgress.pacman_open())
		m.mode.select(1)
		m.on_mode()
		_check("Grand Prix: the custom rows hidden", not _rows(m))
		m.mode.select(DebugMenu.CUSTOM)
		m.on_mode()
		_check("Custom Race: the rows shown", _rows(m))
		_check("Custom Race: the time attack's car list (%d cars)" % m.car_list.size(), m.car_list.size() > 20)
		# a stage 3 car on HELTER SKELTER (course 1, stage 1)
		m.course.select(0)
		m.course.item_selected.emit(0)
		for i in m.car_list.size():
			if int(m.all_cars[m.car_list[i]]["stage"]) == 3:
				m.picker.select(i)
				break
		m.laps.select(0)
		m.ai_level.select(3)
		m.car_count.select(2)
		var p := m.race_params()
		_check("race_params: laps %s level %s cars %s" % [p.get("laps"), p.get("level"), p.get("cars")],
				p.get("laps") == 1 and p.get("level") == 3 and p.get("cars") == 3 and p["mode"] == DebugMenu.CUSTOM)
		main.call("_start")
		started = true
	elif started:
		var r: Race = main.get("_race")
		if r == null or not r.is_inside_tree():
			return false
		# no cheating: each rival under its own car's top speed, the whole race but the start boost (Race._cap_rival)
		for rv: RivalCar in r.ai.rivals:
			if r.state >= 2 and rv.ramp_t > 0:
				boost_top = maxi(boost_top, rv.speed)
			if r.state < 2 or rv.ramp_t > 0:
				continue
			var m: Dictionary = r.rival_models[(rv.index - 1) % r.rival_models.size()][0]
			var own := int(float(m["max_speed_kmh"]) * 0x490 / 0xa0)
			var was: Array = fastest.get(rv.index, [0, own])
			fastest[rv.index] = [maxi(was[0], rv.speed), own]
		if r.frame >= 10 and not checked:
			checked = true
			_check("race: custom, %d lap(s), %d rivals" % [r.laps(), r.rival_count()],
					r.custom and r.grand_prix and not r.extra_trial and r.laps() == 1 and r.rival_count() == 2)
			_check("AI: %d cars (the player and 2 rivals), %d rival views" % [r.ai.cars.size(), r.rival_views.size()],
					r.ai.cars.size() == 3 and r.rival_views.size() == 2)
			_check("player's grid slot %d (behind the rivals)" % r.player_slot(), r.player_slot() == 2)
			_check("no records (mode '%s')" % r._records_mode(), r._records_mode() == "")
			var top_u := roundi(float(r.car_json["max_speed_kmh"]) * 0x490 / 0xa0)
			var f := r.custom_speed(r.course_json["ai"]["gp_setups"][0])
			var want := 207.0 / Race.STAGE_TOP_KMH[0] * Race.CUSTOM_BOOST[3]
			_check("speed factor %.3f (REGALO 207 km/h on a stage 1 course, Expert: %.3f)" % [f, want],
					r.car_json["max_speed_kmh"] != 207 or absf(f - want) < 0.001)
			var base: Array = r.course_json["ai"]["gp_setups"][0]["rivals"][0]
			var v0 := (int(base[0]) & 0xffff) | (int(base[1]) << 16)
			var rv: PackedInt32Array = r.ai.rivals[0].rec
			var v1 := (rv[0] & 0xffff) | (rv[1] << 16)
			_check("rival 1's top speed %d (the course's %d x %.3f)" % [v1, v0, f], v1 == roundi(v0 * f))
			var t0: Array = r.course_json["ai"]["gp_setups"][0]["templates"][Race.CUSTOM_TEMPLATES[3]]
			var tv0 := (int(t0[0]) & 0xffff) | (int(t0[1]) << 16)
			var tv: PackedInt32Array = r.ai.rivals[0].tmpl
			var tv1 := (tv[0] & 0xffff) | (tv[1] << 16)
			var tw := roundi(v0 * f + (tv0 - v0) * Race.CUSTOM_RUBBER[3])
			# OUT OF BLUE (course 7, stage 3), the REGALO's GP race 2: rival 1 never above the car's top speed in Expert
			var blue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/courses/course_0007/course.json"))
			var bsu: Dictionary = blue["ai"]["gp_setups"][2]
			var keep := r.course_id
			r.course_id = 7
			var bf := r.custom_speed(bsu)
			r.course_id = keep
			var b1 := roundi(Race._word32(bsu["rivals"][0], 0) * bf)
			# (uncapped: its record x the car over the stage 3 cars' mean x the Expert bonus; capped at the car's)
			var braw := roundi(Race._word32(bsu["rivals"][0], 0) * 207.0 / Race.STAGE_TOP_KMH[2] * Race.CUSTOM_BOOST[3])
			_check("OUT OF BLUE, Expert: rival 1 at most the car's top speed (%d: min of %d and the car's %d)" % [b1,
					braw, top_u], r.car_json["max_speed_kmh"] != 207 or absi(b1 - mini(braw, top_u)) <= 1)
			_check("Expert's rubber band at half reach: template top %d (rival 1's %d + half of %d)" % [tv1, v1, tv0 - v0],
					tv1 == tw)
		if r.finish_frame >= 0:
			print("     (the start boost: up to %d)" % boost_top)
			_check("rivals never above their own car's top speed after the start boost (highest, top): %s" % [fastest.values()],
					fastest.values().all(func(v): return v[0] <= v[1]))
			_check("finished: %d lap time(s), place %d of 3" % [r.lap_times.size(), r.race_pos],
					r.lap_times.size() == 1 and r.race_pos >= 1 and r.race_pos <= 3)
			_done()
		elif r.frame > 30 * 60 * 4:
			_check("finished within 4 minutes of race", false)
			_done()
	return false
