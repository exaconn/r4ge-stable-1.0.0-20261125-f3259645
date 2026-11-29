## The recreation's own cars (tools/godot_custom_cars.py), with display: main menu > TIME ATTACK, STAGE 3 on the course
## page (down twice, right twice), A to the car page, L2: the team "Custom" (after RTS), the STAGE 3 Terrazi STARLIGHT
## drift alone, "CUSTOM" (captured ta_custom3.png); B, STAGE 4, A: the DECISION drift, the team kept (ta_custom4.png);
## B, STAGE 3, A, colour 1, A: the race (its car.json the drift handling, the base car's body), pictured at tick 200
## (ta_custom_race.png). The game's teams never list them; the VS BATTLE and
## the Extra Trial have no Custom team.
## godot --path godot_r4 -s res://tests/custom_cars_test.gd -- --notitle
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var ta: TimeAttackMenu
var n := 0
var race_ticks := 0
var fails := 0


func _initialize() -> void:
	TimeAttackMenu.all_cars = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _car() -> Dictionary:
	var l: Array = ta.get("_list")
	return l[ta.picker().selected] if ta.picker().selected >= 0 and ta.picker().selected < l.size() else {}


func _held() -> bool:
	if n == 10 and not (main.get("_ta") as TimeAttackMenu).visible:
		if Engine.get_physics_frames() % 20 == 0:
			var home: HomeMenu = main.get("_home")
			if main.get("_title") == null and home.visible:
				home.buttons[HomeMenu.TIME_ATTACK].grab_focus()
			TestInput.pad(JOY_BUTTON_A)
		return true
	if ta and (ta.get("_wait") as MenuWait).busy():
		return true
	var w: MenuWait = main.get("_wait")
	return w != null and w.busy()


func _physics_process(_delta: float) -> bool:
	if n >= 60:
		var r: Race = main.get("_race")
		if r == null:
			return false
		race_ticks += 1
		if race_ticks == 200:
			_shot("ta_custom_race.png")
			_check(r.car_entry == "0869", "race car entry %s" % r.car_entry)
			_check(int(r.car_json["engine"][5]) == 0, "race handling drift (engine[5] %s)" % r.car_json["engine"][5])
			_check(int(r.car_json["gp_stage"]) == 3, "race class STAGE %s" % r.car_json["gp_stage"])
			_check(CarView.model_of("0869") == CarView.model_of("0549"), "body model %s" % CarView.model_of("0869"))
			print("speed %d km/h at tick 200" % r.car.kmh())
			_finish()
		return false
	if _held():
		return false
	n += 1
	match n:
		5:
			main.call("_show_home")
		10:
			var home: HomeMenu = main.get("_home")
			home.buttons[HomeMenu.TIME_ATTACK].grab_focus()
			TestInput.pad(JOY_BUTTON_A)
		14:
			ta = main.get("_ta")
			for b in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_RIGHT]:
				TestInput.pad(b)
		17:
			_check(ta.STAGES[ta.stage] == "STAGE 3", "course page: %s" % ta.STAGES[ta.stage])
			TestInput.pad(JOY_BUTTON_A)
		20:
			_check(ta.page == 1, "car page")
			var all: Array = main.get("_cars")
			var leaks := 0
			for t in 4:
				for m in 4:
					for st in 6:
						for c: Dictionary in TimeAttackMenu.car_list(all, t, m, st, true):
							if c.get("custom", false):
								leaks += 1
			_check(not all.is_empty() and leaks == 0, "no custom car in the game's teams (%d cars)" % all.size())
			ta.call("_team_step", -1)   # (L2)
		24:
			var c := _car()
			_check(ta.TEAMS[ta.team] == "Custom", "L2: team %s" % ta.TEAMS[ta.team])
			_check(ta.STAGES[ta.stage] == "STAGE 3" and c.get("entry", "") == "0869" and ta.get("_list").size() == 1,
					"Custom STAGE 3: %s %s %s" % [ta.STAGES[ta.stage], c.get("entry"), c.get("name")])
			_check((ta.get("_team_label") as Label).text == "CUSTOM", "team label %s" % (ta.get("_team_label") as Label).text)
			_check(c.get("maker", "") == "Terrazi", "maker %s" % c.get("maker", ""))
		40:
			_shot("ta_custom3.png")
			TestInput.pad(JOY_BUTTON_B)
		42:
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
			TestInput.pad(JOY_BUTTON_A)
		44:
			var c := _car()
			_check(ta.STAGES[ta.stage] == "STAGE 4" and c.get("entry", "") == "0794" and ta.TEAMS[ta.team] == "Custom",
					"STAGE 4: %s %s %s" % [ta.STAGES[ta.stage], c.get("entry"), ta.TEAMS[ta.team]])
		56:
			_shot("ta_custom4.png")
			TestInput.pad(JOY_BUTTON_B)
		57:
			TestInput.pad(JOY_BUTTON_DPAD_LEFT)
			TestInput.pad(JOY_BUTTON_A)
		58:
			_check(_car().get("entry", "") == "0869", "STAGE 3 again")
			ta.picker().set_paint(0)
			_check(ta.picker().shown_entry() == "0869", "painted entry %s" % ta.picker().shown_entry())
			TestInput.pad(JOY_BUTTON_A)
		59:
			n = 60
	return false


func _finish() -> void:
	# the Extra Trial's and the VS BATTLE's car pages: no Custom team
	var et := TimeAttackMenu.make()
	root.add_child(et)
	et.open_extra_trial(main.get("_cars"), 0, 0, false)
	_check(et.call("_team_count") == 4, "Extra Trial teams %d" % et.call("_team_count"))
	var vs := TimeAttackMenu.make()
	vs.vs_player = 1
	_check(vs.call("_team_count") == 4, "VS teams %d" % vs.call("_team_count"))
	vs.free()
	print("FAILS %d" % fails)
	TestExit.finish(self, 1 if fails else 0)
