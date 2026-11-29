## The Extra Trial and Garage menus (with display, `-- --notitle`): a progress is written first (the player's own is
## kept aside and put back at the end): MMM's and RTS's Extra Trial open, garage cars of MMM (Assoluto 3, Lizard 2,
## Terrazi 1) and RTS (Lizard 1, Age Solo 4), trophies 1 (x2) and 5, 3 Grand Prix won. Main menu > EXTRA TRIAL: its
## opening (captured et_opening.png), the team page (captured et_team.png: DRT, PRC grey), right to RTS, A: the wait
## (the R logo), the maker page (captured et_maker.png), right to Lizard, A: the car page, the time attack's
## (TimeAttackMenu.open_extra_trial: the player's RTS Lizard cars, no team or maker choice; captured et_car.png),
## A: the race's loading screen, the
## race (an Extra Trial in the player's RTS Lizard car against RTS's Lizard STAGE 4 EXTRA, on its course) left at
## once, back on the car page (the trial WON); the time attack's lists (the garage's cars only: its STAGE 4 EXTRA the
## won trials' cars; BONUS: the PAC-MAN, the 16th trial won); B, B to the main menu; GARAGE: the dashboard (captured
## garage.png), right twice (trophy 3, captured garage_trophy.png), B.
## godot --path godot_r4 -s res://tests/extra_trial_test.gd -- --notitle
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

const BACKUP := "user://gp_progress.cfg.test_backup"

var main: Node
var n := 0
var step := 0
var wait := 0


func _initialize() -> void:
	var dir := DirAccess.open("user://")
	if FileAccess.file_exists(GpProgress.PROGRESS):
		dir.rename(GpProgress.PROGRESS, BACKUP)
	var cfg := ConfigFile.new()
	cfg.set_value("garage", "1_0", 0b111)
	cfg.set_value("garage", "1_1", 0b11)
	cfg.set_value("garage", "1_2", 0b1)
	cfg.set_value("garage", "3_1", 0b1)
	cfg.set_value("garage", "3_3", 0b1111)
	cfg.set_value("extra_trial", "MMM", true)
	cfg.set_value("extra_trial", "RTS", true)
	cfg.set_value("trophies", "1", 2)
	cfg.set_value("trophies", "5", 1)
	cfg.set_value("grand_prix", "wins", 3)
	# 15 trials won, all but RTS Lizard's (3_1): the race below wins it, the 16th
	for t in 4:
		for m in 4:
			if not (t == 3 and m == 1):
				cfg.set_value("extra_trial_won", "%d_%d" % [t, m], true)
	cfg.save(GpProgress.PROGRESS)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _end() -> bool:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GpProgress.PROGRESS))
	if FileAccess.file_exists(BACKUP):
		DirAccess.open("user://").rename(BACKUP, GpProgress.PROGRESS)
	return true


func _physics_process(_delta: float) -> bool:
	n += 1
	if n > 6000:
		print("timeout at step ", step)
		return TestExit.end(self, _end())
	if wait > 0:
		wait -= 1
		return false
	var et: ExtraTrialMenu = main.get("_et")
	var home: HomeMenu = main.get("_home")
	match step:
		0:
			if n == 5:
				main.call("_show_home")
			if n == 10:
				home.buttons[HomeMenu.EXTRA_TRIAL].grab_focus()
				TestInput.pad(JOY_BUTTON_A)
				step = 1
		1:
			var ts: TitleScreen = main.get("_title")
			if ts and ts.get("_t") >= 2.0:
				_shot("et_opening.png")
				step = 2
		2:
			if et.visible and not et.waiting():
				wait = 60
				step = 3
		3:
			_shot("et_team.png")
			print("team page: team ", GpData.TEAMS[et.team], ", counts ", et.get("_counts").map(func(l): return l.text))
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
			wait = 10
			step = 4
		4:
			print("after right x2: ", GpData.TEAMS[et.team])
			TestInput.pad(JOY_BUTTON_A)
			wait = 10
			step = 5
		5:
			if et.page == ExtraTrialMenu.Page.MAKER and not et.waiting():
				wait = 60
				step = 6
		6:
			_shot("et_maker.png")
			print("maker page: ", GpData.MAKERS[et.maker], ", counts ", et.get("_counts").map(func(l): return l.text))
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
			wait = 10
			step = 7
		7:
			var cp: TimeAttackMenu = main.get("_et_cars")
			if et.page == ExtraTrialMenu.Page.MAKER and not cp.visible and not et.waiting():
				print("after right: ", GpData.MAKERS[et.maker])
				TestInput.pad(JOY_BUTTON_A)
				wait = 10
				return false
			if cp.visible and cp.page == 1 and not et.waiting():
				_shot("et_car.png")
				print("car page: ", cp.get("_titles")[0].text, " stage ", cp.stage, " (every stage): ",
						cp.get("_list").map(func(c): return c["name"]), "; ", cp.get("_ta_course").text)
				cp.call("_team_step", 1)
				print("L2/R2 ignored: ", cp.TEAMS[cp.team], " ", cp.MAKERS[cp.maker])
				TestInput.pad(JOY_BUTTON_A)
				wait = 10
				step = 8
		8:
			var loading: RaceLoading = main.get("_loading")
			var race: Race = main.get("_race")
			if loading:
				print("loading: ", loading.mode_line, " in ", loading.course)
				TestInput.pad(JOY_BUTTON_A)
				wait = 60
				step = 9
			elif race:
				step = 9
		9:
			var race: Race = main.get("_race")
			if race and race.state >= 1:
				print("race: extra trial ", race.extra_trial, ", course ", race.course_id, ", car ", race.car_entry,
						", rival ", race.extra_rival)
				print("before: trials won ", GpProgress.extra_trials_won(), ", PAC-MAN open ", GpProgress.pacman_open())
				race.finish_pos = 1
				race.finish_time = 9000
				race.exit_requested.emit()
				wait = 20
				step = 10
		10:
			# the race's result page first (captured et_result.png), A
			var rs: RaceResultScreen = main.get("_result_screen")
			if rs:
				if rs.get_node("%Board").t < 200:
					return false
				_shot("et_result.png")
				print("result page: ", rs.get_node("%Board").rows.map(func(r): return r[0]).filter(func(x): return x != ""))
				TestInput.pad(JOY_BUTTON_A)
				wait = 20
				return false
			var cp: TimeAttackMenu = main.get("_et_cars")
			print("back: ET car page visible ", cp.visible)
			print("after: trials won ", GpProgress.extra_trials_won(), ", PAC-MAN open ", GpProgress.pacman_open(),
					"  ", cp.get("_ta_course").text)
			# the time attack's BONUS class: the PAC-MAN alone
			var ta: TimeAttackMenu = main.get("_ta")
			ta.setup(main.get("_cars"))
			ta.show_page(1)
			ta.stage = TimeAttackMenu.BONUS
			ta.show_page(1)
			print("time attack BONUS: ", ta.get("_list").map(func(c): return c["name"]), "  STAGE 4 EXTRA of MMM: ",
					(func():
						ta.stage = 4
						ta.team = 0
						ta.show_page(1)
						return ta.get("_list").map(func(c): return c["name"])).call())
			# the garage's cars only: every team, maker and stage counted
			var n_ta := 0
			for t in 4:
				for m in 4:
					for st in 5:
						n_ta += TimeAttackMenu.car_list(main.get("_cars"), t, m, st, false, ta.call("_owned_now")).size()
			print("time attack cars offered: ", n_ta, " (garage ", GpProgress.garage_entries().size(), ")")
			ta.visible = false
			TestInput.pad(JOY_BUTTON_B)
			wait = 90
			step = 11
		11:
			# B until the main menu (the menus' Waits back from the race and to the team page take the keys a while)
			if not home.visible:
				TestInput.pad(JOY_BUTTON_B)
				wait = 30
				return false
			wait = 20
			step = 12
		12:
			print("home visible ", home.visible)
			home.buttons[HomeMenu.GARAGE].grab_focus()
			TestInput.pad(JOY_BUTTON_A)
			wait = 60
			step = 13
		13:
			_shot("garage.png")
			var g: GarageMenu = main.get("_garage")
			print("garage visible ", g.visible, ", trophy ", g.trophy + 1)
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
			wait = 40
			step = 14
		14:
			_shot("garage_trophy.png")
			print("trophy ", main.get("_garage").trophy + 1)
			TestInput.pad(JOY_BUTTON_B)
			wait = 20
			step = 15
		15:
			print("home visible ", home.visible)
			return TestExit.end(self, _end())
	return false
