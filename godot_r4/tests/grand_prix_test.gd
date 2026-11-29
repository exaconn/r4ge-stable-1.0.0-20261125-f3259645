## Grand Prix season (with display): the opening ("GRAND PRIX", TitleScreen.grand_prix: captured gp_opening.png at
## 2 s) waited for, then a saved season
## first (PRC Age Solo, race 5): the Grand Prix opens on it
## (captured gp_resume.png), left then A starts a new one; the progress file is cleared before. Then the rules presentation (A
## passes it), the team
## page (right: MMM; captured gp_team.png), A to the welcome (captured gp_intro.png), A through it, the maker page
## (right: Lizard; captured gp_maker.png), A: the manager's word on it (message 25), then the races: each one's card
## (GpHeatCard: the first captured gp_heat_0.png once its rows are up, the next ones passed with A at once), then its page
## (the first captured gp_race.png) starts a real race through Main (A); the test then sets its finish (place,
## time, laps) and leaves it (each race after its loading screen, RaceLoading: the first captured gp_loading.png,
## then A; the result's board captured once it has settled): race 1 sixth (not passed: captured gp_result_fail.png, one chance used), A again, then first
## everywhere: the manager's reactions (B skips them), the new cars after races 2, 4, 7 (the first captured
## gp_new_car.png; the season saved by itself: it resumes at race 3, car 0122); before each new car the
## transporter's delivery (the first captured
## gp_truck.png at its frame 420, A skips it, the others skipped after 60 frames); the music moods (MusicPlayer) are
## logged as they change; the Grand Prix won (its trophy
## turning, captured gp_won.png; the saved season cleared), A back to the main menu. The pages' waits (MenuWait, the R
## logo: the first captured gp_wait.png at its frame 30) are waited for.
## godot --path godot_r4 -s res://tests/grand_prix_test.gd -- --notitle
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var gp: GrandPrixMenu
var n := 0
var wait := 0
var shots := {}
var log_ := []
var races := 0


func _initialize() -> void:
	if FileAccess.file_exists(GpProgress.PROGRESS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GpProgress.PROGRESS))
	var sv := GpSeason.new(2, 3)
	sv.race = 4
	sv.car = 7
	GpProgress.save_season(sv.to_dict())
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	if shots.has(name):
		return
	shots[name] = true
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


var _pending := ""


## True while waiting 60 frames on a new page before its capture `name` (once).
func _snap(name: String) -> bool:
	if shots.has(name):
		return false
	if _pending == name:
		_shot(name)
		_pending = ""
		return false
	_pending = name
	wait = 60
	return true


func _page() -> String:
	return GrandPrixMenu.Page.keys()[gp.page]


func _physics_process(_delta: float) -> bool:
	n += 1
	if n == 5:
		main.call("_show_home")
		return false
	if n == 10:
		TestInput.pad(JOY_BUTTON_A)
		return false
	if n < 14:
		return false
	gp = main.get("_gp")
	if not gp.has_meta("logged"):
		gp.set_meta("logged", true)
		gp.music_changed.connect(func(m: String, _f: float):
			var mus: MusicPlayer = main.get("_music")
			if log_.is_empty() or log_.back() != "music " + m:
				log_.append("music %s (playing: %s)" % [m, mus.mood]))
	if n > 30000:
		print("timeout on page ", _page())
		return TestExit.finish(self)
	if wait > 0:
		wait -= 1
		return false
	if shots.has("gp_won.png") and not gp.visible:
		for l in log_:
			print(l)
		print("season won: home visible ", main.get("_home").visible, "  saved season left ", GpProgress.has_season(),
				"  won ", gp.get("_won"))
		return TestExit.finish(self)
	var loading: RaceLoading = main.get("_loading")
	if loading != null:
		# the race's loading screen: the first captured at its frame 120, then A (the others go on by themselves)
		if not shots.has("gp_loading.png"):
			if loading.t >= 120:
				_shot("gp_loading.png")
				log_.append("loading: %s, music %s" % [loading.course, loading.call("_title")])
				# a real loading: the race built behind it, held (not started) until it goes
				var held: Race = main.get("_race")
				log_.append("loading: race built behind %s, held %s, state %d, loaded %s" % [held.is_inside_tree(),
						held.held, held.state, loading.loaded])
				TestInput.pad(JOY_BUTTON_A)
		return false
	var race: Race = main.get("_race")
	if race != null:
		# a real race is running: give it its finish and leave it
		if race.state >= 1:
			races += 1
			var fail := races == 1
			race.finish_pos = 6 if fail else 1
			race.finish_time = 9000
			race.finish_laps.assign([3030, 2985, 2985] if fail else [2990, 2980, 3030])
			log_.append("race %d %s: %s" % [gp.season.race + 1, Race.COURSE_NAMES[gp.season.course()],
					"6th" if fail else "1st"])
			race.exit_requested.emit()
			wait = 4
		return false
	# the Grand Prix's opening, then the R logo between the pages
	if not gp.visible:
		var ts: TitleScreen = main.get("_title")
		if ts and ts.get("_t") >= 2.0:
			_shot("gp_opening.png")
		return false
	if gp.waiting():
		var w: MenuWait = gp.get("_wait")
		if w.t >= 30:
			_shot("gp_wait.png")
		return false
	match _page():
		"RESUME":
			if _snap("gp_resume.png"):
				return false
			if gp.get("_sel") == 1:
				log_.append("resume page: %s" % gp.get("_big").text)
				TestInput.pad(JOY_BUTTON_DPAD_LEFT)
			else:
				log_.append("resume page: left chosen (new season), A")
				TestInput.pad(JOY_BUTTON_A)
			wait = 4
		"TRUCK":
			var truck: TruckScene = gp.get("_truck")
			if not shots.has("gp_truck.png"):
				if truck.frame < 420:
					return false
				_shot("gp_truck.png")
			elif truck.frame < 64:
				return false
			log_.append("truck: skipped at frame %d" % truck.frame)
			TestInput.pad(JOY_BUTTON_A)
			wait = 4
		"RULES", "INTRO", "TALK":
			if _page() == "INTRO":
				wait = 50
				_shot("gp_intro.png")
				if not shots.has("intro_done"):
					shots["intro_done"] = true
					return false
			TestInput.pad(JOY_BUTTON_B if _page() == "TALK" and gp.season != null and gp.season.race > 0 else JOY_BUTTON_A)
			wait = 1
		"TEAM":
			if gp.team == 0:
				TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
				wait = 40
			else:
				_shot("gp_team.png")
				TestInput.pad(JOY_BUTTON_A)
				wait = 4
		"MAKER":
			if gp.maker == 0:
				TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
				wait = 40
			else:
				_shot("gp_maker.png")
				TestInput.pad(JOY_BUTTON_A)
				wait = 4
				log_.append("season: %s %s" % [GpData.TEAMS[gp.team], GpData.MAKERS[gp.maker]])
		"HEAT":
			var heat: GpHeatCard = gp.get("_heat")
			# the first card captured once its rows are up; the next ones passed with A at once (port choice)
			if heat.t < (heat.PRESS_FROM + 20 if gp.season.race == 0 else 20):
				return false
			if gp.season.race == 0:
				_shot("gp_heat_%d.png" % gp.season.race)
			log_.append("heat card %d: %s (A at frame %d)" % [gp.season.race + 1, Race.COURSE_NAMES[gp.season.course()],
					heat.t])
			TestInput.pad(JOY_BUTTON_A)
			wait = 40
		"RACE":
			if _snap("gp_race.png"):
				return false
			log_.append("race page %d: %s, car %s, chances %d" % [gp.season.race + 1, Race.COURSE_NAMES[gp.season.course()],
					gp.season.entry(), gp.season.chances()])
			TestInput.pad(JOY_BUTTON_A)
			wait = 6
		"RESULT":
			var board: GpResultBoard = gp.get("_board")
			if board.t < 200:
				return false
			_shot("gp_result.png" if gp.get("_passed") else "gp_result_fail.png")
			if not gp.get("_passed"):
				log_.append("result: not passed, chances %d" % gp.season.chances())
			TestInput.pad(JOY_BUTTON_A)
			wait = 4
		"NEW_CAR":
			if not shots.has("save_logged"):
				shots["save_logged"] = true
				var sv := GpProgress.load_season()
				log_.append("saved: resumes at race %d, car %s" % [sv.race + 1, sv.entry()])
			if _snap("gp_new_car.png"):
				return false
			log_.append("new car %s" % gp.season.entry())
			TestInput.pad(JOY_BUTTON_A)
			wait = 4
		"WON":
			if not shots.has("gp_won.png") and _pending == "":
				wait = 90
				_pending = "gp_won.png"
				return false
			if _snap("gp_won.png"):
				return false
			TestInput.pad(JOY_BUTTON_A)
			wait = 4
			return false
		"OVER":
			print("OVER")
			return TestExit.finish(self)
	return false
