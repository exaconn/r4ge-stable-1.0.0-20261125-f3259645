## The VS BATTLE (VsRace) without the menu: HELTER SKELTER, 3 laps, 4 cars (2 rivals, level 1), both players on
## the autopilot (`demo`): the split views (captured vs_race.png 10 s after GO, with display), the grid, the running
## order and laps every 15 s, the winner at the end (vs_finished), the two pads' bytes read apart.
## With `--players=3` or `4`: players 3 and 4 too (cars 0098, 0138; the screen in four), the cars `--cars=N`
## (default 4 with 2 players, players + 2 else); their laps and places printed with the others'.
## godot --path godot_r4 -s res://tests/vs_test.gd [-- --short: 2 laps] [--players=4] [--cars=6]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var bad := false   # a check failed (the test's exit code)

var race: VsRace
var n := 0
var go := -1
var done := false


func _initialize() -> void:
	race = VsRace.new()
	race.course_id = 1
	race.car_entry = "0018"
	race.car2_entry = "0058"
	race.vs_laps = 2 if OS.get_cmdline_user_args().has("--short") else 3
	var players := 2
	var cars := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--players="):
			players = int(a.substr(10))
		elif a.begins_with("--cars="):
			cars = int(a.substr(7))
	for k in range(2, players):
		var st := VsRace.Seat.new()
		st.entry = ["0098", "0138"][k - 2]
		race.more.append(st)
	race.vs_cars = cars if cars > 0 else (4 if players == 2 else players + 2)
	race.vs_level = 1
	race.demo = true
	race.vs_finished.connect(func(w): print("vs_finished: winner player ", w + 1, " at frame ", race.frame); done = true)
	root.add_child(race)


func _physics_process(_d: float) -> bool:
	n += 1
	if n == 5:
		print("grid: P1 seg %d lat %d  P2 seg %d lat %d  rivals %s  cars %d  pads %d / %d" % [race.car.seg, race.car.lat,
				race.car2.seg, race.car2.lat, race.ai.rivals.map(func(r): return [r.seg, r.lat]), race.ai.cars.size(),
				race.pad.device, race.pad2.device])
	if race == null or race.car == null:
		return TestExit.end(self, n > 60)
	if race.state >= 2 and go < 0:
		go = n
	if go > 0 and n - go == 290:
		# the music player: in no view; with 3 players in the quarter no view uses (the whole screen's HUD)
		var views: Array = [race.hud1, race.hud2] + race.more.map(func(st): return st.hud)
		var shown: Array = views.map(func(h: RaceHud): return h.get("_info").text != "" and h.get("_info").is_visible_in_tree())
		var whole: String = race.hud.get("_info").text if race.hud.get("_info").is_visible_in_tree() else ""
		var want := race.players() == 3 and race.song_title != ""
		bad = bad or shown.has(true) or (whole != "") != want
		print("%s music player: song '%s', whole screen '%s' (at x %.0f), views %s" % [
				"ok  " if not shown.has(true) and (whole != "") == want else "FAIL", race.song_title, whole,
				race.hud.get("_info").global_position.x, shown])
	if go > 0 and n - go == 300 and DisplayServer.get_name() != "headless":
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/vs_race.png")
		print("views: window %s  viewports %s" % [root.get_window().size, race.get("_vps").map(func(v): return v.size)])
	if go > 0 and (n - go) % 450 == 0 and race.state >= 2:
		var line := "t %ds: P1 lap %d pos %d speed %d | P2 lap %d pos %d speed %d" % [(n - go) / 30, race.lap,
				race.race_pos, race.car.speed, race.lap2, race.race_pos2, race.car2.speed]
		for k in race.more.size():
			var st: VsRace.Seat = race.more[k]
			line += " | P%d lap %d pos %d speed %d" % [k + 3, st.lap, st.race_pos, st.car.speed]
		print(line + " | state %d" % race.state)
	# (the music player's check failed, or the race never ended: exit 1)
	return TestExit.end(self, done or n > 30 * 400, 0 if done and not bad else 1)
