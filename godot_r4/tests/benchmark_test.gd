## OPTIONS > Benchmark's race (BenchmarkRace) run alone: scene `--scene=N` (0), its cars on the longer grid at the
## start, the finish after its laps, the stats printed (BenchmarkRace.stats_text). `--fast`: the time 4x (the
## physics ticks at that rate, the figures meaningless but the run checked).
## `--shot=T`: at tick T a picture (user://bench_<T>.png) and the run stopped.
## `--grip=G`, `--look=B,D`: BenchPilot's tuning; `--events`: each wall hit and touch printed.
## A split screen scene (BenchmarkVsRace): its players' and rivals' cars, their cubes, then the stats (`--refl`: the
## reflections while racing and the frame rate shown, as Main's settings).
## godot --path godot_r4 -s res://tests/benchmark_test.gd -- [--scene=N] [--fast] [--shot=T] [--grip=G] [--look=B,D]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: BenchmarkRace
var vs: BenchmarkVsRace
var last_tick := -1
var walls := [0, 0, 0, 0]
var was_wall := [false, false, false, false]
var contacts := [0, 0, 0, 0]
var touched_at := [0, 0, 0, 0]
var slow := [0, 0, 0, 0]
var n := 0


func _initialize() -> void:
	var k := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			k = int(a.substr(8))
	for a in OS.get_cmdline_user_args():
		# (BenchPilot's tuning)
		if a.begins_with("--grip="):
			BenchPilot.grip = float(a.substr(7))
		elif a.begins_with("--steer="):
			BenchPilot.steer_k = float(a.substr(8))
		elif a.begins_with("--inside="):
			BenchPilot.inside = float(a.substr(9))
		elif a.begins_with("--correct="):
			BenchPilot.correct = float(a.substr(10))
		elif a.begins_with("--look="):
			BenchPilot.look_base = int(a.get_slice("=", 1).get_slice(",", 0))
			BenchPilot.look_div = int(a.get_slice("=", 1).get_slice(",", 1))
	root.get_node(^"Settings").call("apply")   # (the settings' defaults where the game reads them, as Main does: the sandbox has no file)
	if OS.get_cmdline_user_args().has("--fast"):
		Engine.time_scale = 4.0
	if BenchmarkRace.SCENES[k].has("players"):
		vs = BenchmarkRace.make(k) as BenchmarkVsRace
		if OS.get_cmdline_user_args().has("--refl"):
			# (as Main's settings: the reflections while racing, the frame rate shown)
			vs.reflections_in_race = true
			vs.show_fps = true
		vs.finished.connect(func(st: Dictionary):
			print(BenchmarkRace.stats_text(st))
			print("finish: frame %d  winner %d  places %s" % [vs.frame, vs.winner,
					[vs.race_pos, vs.race_pos2] + vs.more.map(func(x): return x.race_pos)])
			var all: Array = vs.player_cars() + vs.ai.rivals
			print("players: walls %s  contact ticks %s  ticks under 100 %s  progress %s" % [walls, contacts, slow,
					all.map(func(c): return c.progress())])
			TestExit.finish(self))
		root.add_child(vs)
		return
	race = BenchmarkRace.new()
	race.setup(k)
	race.log_events = OS.get_cmdline_user_args().has("--events")
	race.finished.connect(func(st: Dictionary):
		print(BenchmarkRace.stats_text(st))
		print("finish: frame %d  lap %d  place %d  walls %d  pushes %d (%d from behind)  side %d" % [race.frame,
				race.lap, race.race_pos, race.wall_hits, race.touches, race.from_behind, race.side_touches])
		TestExit.finish(self))
	root.add_child(race)


func _physics_process(_d: float) -> bool:
	n += 1
	if vs:
		if n == 2:
			print("vs: players %d, rivals %d, views %d, cars %s" % [vs.players(), vs.ai.rivals.size(), vs.car_views().size(),
					[vs.car_entry, vs.car2_entry] + vs.more.map(func(x): return x.entry)])
			print("cubes: players %s, rivals at most %d px %.0f fps; FPS shown: screen %s, player 1's view %s" % [
					[vs._reflections, vs._reflections2].map(func(c): return c.face_size())
					+ vs.more.map(func(x): return x.reflections.face_size()), vs._rival_cubes.max_size,
					vs._rival_cubes.max_rate, vs.hud.show_fps, vs.hud1.show_fps])
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shot=") and vs.frame == int(a.substr(7)):
				root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/bench_%d.png" % vs.frame)
				return TestExit.finish(self)
		# each player's walls hit, contacts and ticks nearly stopped; every car's progress
		if vs.state == 2 and vs.frame != last_tick:
			last_tick = vs.frame
			var cs := vs.player_cars()
			for i in cs.size():
				var w := cs[i].wall_hit & 7 != 0
				if w and not was_wall[i]:
					walls[i] += 1
				was_wall[i] = w
				var t: bool = cs[i].touched != touched_at[i]
				touched_at[i] = cs[i].touched
				if t:
					contacts[i] += 1
				if cs[i].speed < 100:
					slow[i] += 1
		if n % 600 == 0:
			var all: Array = vs.player_cars() + vs.ai.rivals
			print("tick %d  state %d  progress %s  speeds %s" % [vs.frame, vs.state,
					all.map(func(c): return c.progress()), all.map(func(c): return c.speed)])
		return TestExit.end(self, n > 20000)
	if n == 2:
		print("cars %d (rivals %d)  laps %d  player slot %d  grid %d" % [race.rival_views.size() + 1, race.ai.rivals.size(),
				race.laps(), race.player_slot(), race.path.grid.size()])
		var pts := [race.car] + race.ai.rivals
		var close := 0
		for i in pts.size():
			for j in range(i + 1, pts.size()):
				var a: CarPhysics = pts[i]
				var b: CarPhysics = pts[j]
				if absi(a.p_x - b.p_x) + absi(a.p_z - b.p_z) < 300:
					close += 1
		print("start: %d pairs of cars closer than 300 units, segments %s" % [close, pts.map(func(c): return c.seg)])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") and race.frame == int(a.substr(7)):
			root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/bench_%d.png" % race.frame)
			return TestExit.finish(self)
	if n % 150 == 0:
		print("tick %d  state %d  lap %d  place %d  speed %d  lat %d -> %d  target speed %d  walls %d  touches %d" % [
				race.frame, race.state, race.lap, race.race_pos, race.car.speed, race.car.lat, race.pilot.target_lat,
				race.pilot.target_speed, race.wall_hits, race.touches])
	return TestExit.end(self, n > 20000)
