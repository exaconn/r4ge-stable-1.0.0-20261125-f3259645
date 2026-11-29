## OPTIONS > Benchmark (not in the game): a race run the same way each time to measure the frame rate with the
## current settings. Scene SCENES[scene]: a Grand Prix race on its course with its cars (the heaviest models: the
## most triangles, body and wheels), more than the game's 8 (the start grid continued backwards, the AI setup's 7
## rivals' records used again), the player's car last on the grid and driven by BenchPilot; no Grand Prix intro,
## the time attack's opening swing and countdown (a standing start), no start boost for the rivals (restart), then
## `laps` laps, the chase view. These cars are the paintable decal-set versions (entries 338-657, exported in
## colour 1, a dark grey): each painted a colour of its own (PAINT_TARGETS). Measured from GO to the finish line: each frame's
## time (frame limiter and V-Sync off: Main), draw calls and primitives; `finished` gives the stats (stats_text) and
## the race ends there (no replay). Main runs it (_start_benchmark) and keeps every run (add_history,
## user://benchmark_history.json; the Benchmark tab lists them). A scene with "players" is a VS BATTLE's split screen
## instead (BenchmarkVsRace): those cars each a player's view, driven by the demo pilot, and "rivals" the AI's; make
## gives the race of either kind. The frames measured by Frames, the figures by figures (both kinds).
class_name BenchmarkRace
extends Race

signal finished(stats: Dictionary)

## name, course (R4.BIN entry), laps, the player's car, the rivals' cars (entries). 12 models, none twice: the
## player's the TERRAZI DECISION of MMM (0474: the decal set of 0154, painted green), the rivals' the 11 heaviest
## others (triangles counted by tests/polycount.gd --models), leaving out the Assoluto CAVALIERE and INFINITO and the
## Lizard BONFIRE: STARLIGHT 2264, RECKLESS 2252, AVERSE 2202, WISDOM 2190, MEGERE 2156, DETECTOR 2110, RUMOR 2090,
## AMBITIOUS 2074, SUPERNOVA 2050, TROOP 2016, ESTASI 1998 (the DECISION 1888). The courses' triangles (scenery, sprites, models; counted by
## tests/coursecount.gd): WONDERHILL 23940 (the heaviest; at sunset), OUT OF BLUE 23304, HEAVEN AND HELL 23100,
## EDGE OF THE EARTH 22572 (the heaviest by night: its lighting presets with the headlights on from the start, as
## BRIGHTEST NITE's 21996 and SHOOTING HOOPS' 13250), HELTER SKELTER 20948, PHANTOMILE 13686.
const HEAVY_RIVALS := ["0469", "0376", "0648", "0441", "0566", "0531", "0552", "0623", "0416", "0624", "0595"]
const SCENES := [
	{"name": "EDGE OF THE EARTH (heaviest night course): 12 cars, 2 laps", "course": 5, "laps": 2, "player": "0474",
			"rivals": HEAVY_RIVALS},
	{"name": "WONDERHILL (heaviest course): 12 cars, 2 laps", "course": 9, "laps": 2, "player": "0474",
			"rivals": HEAVY_RIVALS},
	{"name": "WONDERHILL, 4 players split screen (AI): 8 cars, 2 laps", "course": 9, "laps": 2,
			"players": ["0474", "0469", "0376", "0648"], "rivals": ["0441", "0566", "0531", "0552"]},
]
## The colour wanted for each car (the player's first, then the rivals'): each car takes the nearest of its own 16
## paint swatches (car.json paint.swatches; not every car has every colour), one not taken yet by another car if it
## can.
const PAINT_TARGETS := ["309840", "901818", "3830a8", "c0c0c0", "c06820", "c0a828", "8830b0", "48a898", "c098a8",
		"6898b8", "600018", "282878", "c0b8b0"]

var scene := 0
var pilot := BenchPilot.new()
var wall_hits := 0                     # the player's car: walls hit, rivals pushed or pushing it (end to end)
var touches := 0
var _was_wall := false
var _was_touch := false
var _touched_at := 0
var from_behind := 0                   # touches the rival behind made
var side_touches := 0                  # side by side contacts (not counted in `touches`, the pushes)
var log_events := false                # (tests/benchmark_test.gd --events: each wall and touch printed)
var frames := Frames.new()             # each frame's time, draw calls and primitives from GO
var _done := false


## A run's frames (BenchmarkRace, BenchmarkVsRace): each one's time (s), draw calls and primitives.
class Frames:
	var times := PackedFloat32Array()
	var draws := PackedInt32Array()
	var prims := PackedInt32Array()
	var last_us := -1

	func clear() -> void:
		times.clear()
		draws.clear()
		prims.clear()
		last_us = -1

	## A frame drawn: its time since the one before (`measuring`; else the clock stopped: paused, not raced yet).
	func step(measuring: bool) -> void:
		if not measuring:
			last_us = -1
			return
		var now := Time.get_ticks_usec()
		if last_us >= 0:
			times.append((now - last_us) / 1e6)
			draws.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			prims.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		last_us = now


## Scene k's race: a BenchmarkRace, or a BenchmarkVsRace for a split screen's ("players"); set up, not added.
static func make(k: int) -> Race:
	k = clampi(k, 0, SCENES.size() - 1)
	if SCENES[k].has("players"):
		var v := BenchmarkVsRace.new()
		v.setup(k)
		return v
	var r := BenchmarkRace.new()
	r.setup(k)
	return r


## Before the race is added: the scene's course, cars and mode.
func setup(k: int) -> void:
	scene = clampi(k, 0, SCENES.size() - 1)
	var s: Dictionary = SCENES[scene]
	course_id = int(s["course"])
	car_entry = s["player"]
	grand_prix = true
	demo = true
	start_in_car = false
	chase_back = 0
	music_track = "auto"
	replay_track = ""


func scene_name() -> String:
	return SCENES[scene]["name"]


## BenchPilot instead of the demo pilot (the cruise past the finish as before); its walls and touches counted.
func _pilot(cruise: bool) -> void:
	if cruise:
		super._pilot(cruise)
		return
	pilot.drive(car, ai.rivals)
	var w := car.wall_hit & 7 != 0   # (| 8: a car contact, CarPhysics.collide)
	if w and not _was_wall:
		wall_hits += 1
		if log_events:
			print("wall: seg %d speed %d (target %d) lat %d (target %d) wl %d wr %d" % [car.seg, car.speed,
					pilot.target_speed, car.lat, pilot.target_lat, path.h[12][car.seg] + path.h[23][car.seg],
					path.h[13][car.seg] + path.h[22][car.seg]])
	_was_wall = w
	# a contact (CarPhysics.collide) with a rival: counted once while it lasts; `from_behind` those the rival made
	var t := car.touched != _touched_at
	_touched_at = car.touched
	if t and not _was_touch:
		# the rival touched: the nearest; a push (end to end) or a side contact
		var lap_len := path.lap_length
		var best_d := 1 << 30
		var dl_b := 0
		var dlat_b := 0
		for b: CarPhysics in ai.rivals:
			var dl := (b.lap_pos + lap_len - car.lap_pos) % lap_len
			if dl > lap_len / 2:
				dl -= lap_len
			var d := absi(dl) + absi(b.lat - car.lat)
			if d < best_d:
				best_d = d
				dl_b = dl
				dlat_b = absi(b.lat - car.lat)
		if absi(dl_b) * 10 > dlat_b * 13:
			touches += 1
			if dl_b < 0:
				from_behind += 1
		else:
			side_touches += 1
		if log_events:
			for b: CarPhysics in ai.rivals:
				var dl := (b.lap_pos + lap_len - car.lap_pos) % lap_len
				if dl > lap_len / 2:
					dl -= lap_len
				if absi(dl) < 400:
					print("touch: seg %d speed %d (target %d) lat %d (target %d)  rival dl %d lat %d speed %d" % [
							car.seg, car.speed, pilot.target_speed, car.lat, pilot.target_lat, dl, b.lat, b.speed])
	_was_touch = t


func rival_count() -> int:
	return (SCENES[scene]["rivals"] as Array).size()


func laps() -> int:
	return int(SCENES[scene]["laps"])


func player_slot() -> int:
	return path.grid.size() - 1


func _records_mode() -> String:
	return ""   # (no records)


func _pick_rival_models() -> Array:
	var out := []
	for e: String in SCENES[scene]["rivals"]:
		out.append([JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % e)), e])
	return out


## The start grid continued backwards to a slot a car (each new slot as far behind the one two before as that one is
## behind the one two before it: the grid's two staggered files).
func _build_car() -> void:
	var g: Array = path.grid.duplicate(true)
	while g.size() < rival_count() + 1:
		var a: Dictionary = g[g.size() - 2]
		var b: Dictionary = g[g.size() - 4]
		g.append({"x": int(a["x"]) * 2 - int(b["x"]), "z": int(a["z"]) * 2 - int(b["z"])})
	path.grid = g
	var used := {}
	car_paint = _paint_for(car_json, 0, used)
	super._build_car()
	for k in rival_views.size():
		rival_views[k].set_paint(_paint_for(rival_models[k][0], k + 1, used))


## Car `json`'s paint swatch nearest PAINT_TARGETS[k] (RGB distance), one of a colour not in `used` first; -1 none.
static func _paint_for(json: Dictionary, k: int, used: Dictionary) -> int:
	var sw: Array = json.get("paint", {}).get("swatches", [])
	var want := Color.html(PAINT_TARGETS[k % PAINT_TARGETS.size()])
	var best := -1
	var best_d := INF
	for i in sw.size():
		var c := Color.html(sw[i])
		var d := Vector3(c.r - want.r, c.g - want.g, c.b - want.b).length() + (10.0 if used.has(sw[i]) else 0.0)
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		used[sw[best]] = true
	return best


## No Grand Prix intro: the time attack's swing and countdown. No start boost for the rivals (RivalCar.rubber: the
## Grand Prix's +20 % top speed fading over 15 s left them 100 m ahead of the player's car at once, the field out of
## sight); their rubber band stays.
func restart() -> void:
	super.restart()
	if intro:
		intro.queue_free()
		intro = null
	for r: RivalCar in ai.rivals:
		r.ramp_t = 0
	frames.clear()
	_done = false
	wall_hits = 0
	touches = 0
	from_behind = 0
	side_touches = 0
	_touched_at = car.touched
	pilot = BenchPilot.new()


func _process(delta: float) -> void:
	super._process(delta)
	if _done or paused:
		frames.step(false)
		return
	if state >= 2 and state < 4:
		frames.step(true)
	elif state >= 4:
		_done = true
		finished.emit(stats())


## The run's figures: frames, time, the frame rate (average, the 1 % and 0.1 % lows: the average of the slowest
## frames' times; the slowest frame), frame times (median, 99th percentile), draw calls and primitives (average,
## most), video memory, the machine and the settings.
func stats() -> Dictionary:
	var st := figures(self, frames, SCENES[scene]["name"])
	st.merge({"wall_hits": wall_hits, "touches": touches, "from_behind": from_behind, "side_touches": side_touches})
	return st


## Race `r`'s run (its frames `f`, scene `title`): the figures (stats), the machine and the settings.
static func figures(r: Race, f: Frames, title: String) -> Dictionary:
	var n := f.times.size()
	var total := 0.0
	for t in f.times:
		total += t
	var sorted := f.times.duplicate()
	sorted.sort()
	var win := r.get_window()
	var st := {"scene": title, "frames": n, "seconds": total,
			"date": Time.get_datetime_string_from_system(false, true),
			"gpu": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_video_adapter_api_version(),
			"cpu": "%s (%d threads)" % [OS.get_processor_name(), OS.get_processor_count()],
			"resolution": "%d x %d" % [win.size.x * win.scaling_3d_scale, win.size.y * win.scaling_3d_scale],
			"window": "%d x %d" % [win.size.x, win.size.y],
			"vram_mb": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
			"settings": settings_text(r)}
	if n == 0:
		return st
	st["avg_fps"] = n / maxf(total, 1e-6)
	st["low1_fps"] = 1.0 / _mean_top(sorted, 0.01)
	st["low01_fps"] = 1.0 / _mean_top(sorted, 0.001)
	st["min_fps"] = 1.0 / maxf(sorted[n - 1], 1e-6)
	st["median_ms"] = sorted[n / 2] * 1000.0
	st["p99_ms"] = sorted[mini(int(n * 0.99), n - 1)] * 1000.0
	st["max_ms"] = sorted[n - 1] * 1000.0
	var dsum := 0
	for d in f.draws:
		dsum += d
	var psum := 0
	for p in f.prims:
		psum += p
	st["draws_avg"] = float(dsum) / n
	st["draws_max"] = Array(f.draws).max()
	st["prims_avg"] = float(psum) / n
	st["prims_max"] = Array(f.prims).max()
	return st


## The mean of the slowest `share` of the frame times (`sorted` ascending; one frame at least).
static func _mean_top(sorted: PackedFloat32Array, share: float) -> float:
	var k := maxi(int(sorted.size() * share), 1)
	var s := 0.0
	for i in range(sorted.size() - k, sorted.size()):
		s += sorted[i]
	return maxf(s / k, 1e-6)


## The settings that weigh on the frame rate, in a line or two (as race `r` reads them).
static func settings_text(r: Race) -> String:
	var msaa := {Viewport.MSAA_DISABLED: "off", Viewport.MSAA_2X: "2x", Viewport.MSAA_4X: "4x", Viewport.MSAA_8X: "8x"}
	var shadows := ["game", "soft", "projected"]
	return ("MSAA %s, car shadows %s (projected: %s, %d px, rivals %d px), reflections %s %d px, rival reflections %d (%d px, %d fps), "
			+ "scenery %s, car detail %s, wheels %s, mirror %s, headlight beams %s") % [
			str(msaa.get(r.get_viewport().msaa_3d, "?")) + (" + FXAA" if r.get_viewport().screen_space_aa
					== Viewport.SCREEN_SPACE_AA_FXAA else ""), shadows[CarView.shadow_style],
			"%d cars at most" % CarView.projected_count, CarView.shadow_res, CarView.shadow_res_rivals,
			"none" if r.reflections_off else "modern", CarReflections.size, RivalCubes.count,
			RivalCubes.size, int(RivalCubes.rate),
			"no limit" if Race.draw_scale <= 0.0 else "%d m" % int(Race.draw_scale * Race.DRAW_GAME_M), CarView.lod_text(),
			["high", "medium", "low"][clampi(CarView.wheels_detail, 0, 2)], "on" if r.mirror_enabled else "off",
			"on" if Race.headlight_beams else "off"]


const HISTORY := "user://benchmark_history.json"
const HISTORY_MAX := 200


## The runs kept (oldest first): their stats (stats()).
static func load_history() -> Array:
	if not FileAccess.file_exists(HISTORY):
		return []
	var a: Variant = JSON.parse_string(FileAccess.get_file_as_string(HISTORY))
	return a if a is Array else []


## A run added to the history (the oldest dropped past HISTORY_MAX).
static func add_history(st: Dictionary) -> void:
	var h := load_history()
	h.append(st)
	while h.size() > HISTORY_MAX:
		h.pop_front()
	var f := FileAccess.open(HISTORY, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(h, " "))


## The stats as the Benchmark tab shows them.
static func stats_text(st: Dictionary) -> String:
	if not st.has("avg_fps"):
		return "%s: stopped before the finish, no result." % st.get("scene", "Benchmark")
	return ("%s   (%s)\n" % [st["scene"], st["date"]]
			+ "Average %.1f fps   ·   1 %% low %.1f fps   ·   0.1 %% low %.1f fps   ·   slowest frame %.1f fps\n" % [
					st["avg_fps"], st["low1_fps"], st["low01_fps"], st["min_fps"]]
			+ "Frame time: median %.2f ms, 99th percentile %.2f ms, longest %.2f ms\n" % [st["median_ms"], st["p99_ms"],
					st["max_ms"]]
			+ "%d frames in %.1f s   ·   draw calls %.0f average, %d most   ·   primitives %.0f k average, %.0f k most\n" % [
					st["frames"], st["seconds"], st["draws_avg"], st["draws_max"], st["prims_avg"] / 1000.0,
					st["prims_max"] / 1000.0]
			+ "Video memory %.0f MB   ·   3D render %s (window %s)\n" % [st["vram_mb"], st["resolution"], st["window"]]
			+ "%s (%s)   ·   %s\n" % [st["gpu"], st["driver"], st["cpu"]]
			+ "Settings: %s" % st["settings"]
			+ ("\nDriving: %d walls hit, %d pushes (end to end), %d side contacts" % [st["wall_hits"], st["touches"],
					st.get("side_touches", 0)] if st.has("wall_hits") else ""))
