## Main menu > VS BATTLE (with display, `-- --notitle`, no pad: player 1 W A S D, player 2 the arrows): the settings
## page (captured vs_menu.png; the course one to the right, laps up to 4, STAGE 2, players 2, cars up to 3: one rival,
## level 2, the screen left / right), A: the car page (captured vs_cars.png), each player on their own keys: player 1
## S (next car), C (R2: next team) and D (next colour), player 2 the down arrow (next car); the cars listed are the
## stage's; player 1 Space (ready), Escape (not ready), Space again,
## player 2 Enter: the race (a VsRace with those settings, side by side, captured vs_split.png 4 s in), Escape: the
## pause, its EXIT: back on the VS menu's settings.
## `--four`: four players (the car page in four quarters, vs_cars_four.png), then the test ends.
## godot --path godot_r4 -s res://tests/vs_menu_test.gd -- --notitle [--four]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var n := 0
var step := 0
var wait := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _car(vs: VsMenu, k: int) -> String:
	var p: VsCarPanel = (vs.get("_panels") as Array)[k]
	var c: Dictionary = p.chooser.selected_car()
	return "%s %s (%s) paint %d, %d listed, ready %s" % [p.picker().shown_entry(), c.get("name", "—"),
			TimeAttackMenu.STAGES[TimeAttackMenu.stage_of(c)] if not c.is_empty() else "", p.picker().paint,
			p.chooser.list.size(), p.is_ready]


func _physics_process(_d: float) -> bool:
	n += 1
	if n == 2:
		PlayerInputs.names = ["P1", "P2", "", ""]   # (no name asked on this first start: after Main read its settings)
		PlayerInputs.choice = ["keys1", "keys2", "none", "none"]   # (none by default: the VS BATTLE would wait)
	if n > 6000:
		print("timeout at step ", step)
		return TestExit.finish(self)
	if wait > 0:
		wait -= 1
		return false
	var ts: TitleScreen = main.get("_title")
	if ts and step >= 1:
		# the mode's opening: A skips it
		if n % 20 == 0:
			TestInput.act("ui_accept")
		return false
	var vs: VsMenu = main.get("_vs")
	match step:
		0:
			if n == 5:
				main.call("_show_home")
			if n == 12:
				(main.get("_home") as HomeMenu).buttons[HomeMenu.VS_BATTLE].pressed.emit()
				wait = 20
				step = 1
		1:
			print("VS menu visible ", vs.visible)
			TestInput.act("ui_right")            # the next course
			TestInput.act("ui_down")
			TestInput.act("ui_right")            # laps 4
			TestInput.act("ui_down")
			TestInput.act("ui_right")            # STAGE 2
			TestInput.act("ui_down")
			if OS.get_cmdline_user_args().has("--four"):
				TestInput.act("ui_right")
				TestInput.act("ui_right")        # players 4
			TestInput.act("ui_down")             # (players: 2)
			TestInput.act("ui_right")            # cars 3
			TestInput.act("ui_down")
			TestInput.act("ui_right")
			TestInput.act("ui_right")            # level 2
			TestInput.act("ui_down")
			TestInput.act("ui_right")            # left / right
			wait = 20
			step = 2
		2:
			_shot("vs_menu.png")
			print("settings: course %d laps %d stage %s cars %d level %d vertical %s" % [vs.course, vs.laps,
					TimeAttackMenu.STAGES[vs.stage], vs.cars, vs.level, vs.vertical])
			print("players: ", (vs.get("_players") as Array).map(func(l): return l.text))
			TestInput.act("ui_accept")
			wait = 90
			step = 3
		3:
			print("car page ", vs.choosing())
			# a pad's trigger and stick as MenuStick gives them (an action with the pad's device): that player's
			var ev := InputEventAction.new()
			ev.action = "r4_maker_next"
			ev.pressed = true
			ev.device = 3
			print("menu actions of device 3's R2: player 2 (pad 3) %s, player 1 (keys) '%s'" % [
					PlayerInputs.menu_action(1, ev, [[-1, 1], [3, 0]]), PlayerInputs.menu_action(0, ev, [[-1, 1], [3, 0]])])
			TestInput.key(KEY_C)                 # player 1: the next team (R2)
			TestInput.key(KEY_S)                 # player 1: the next car
			TestInput.key(KEY_D)                 # player 1: the next colour
			TestInput.key(KEY_DOWN)              # player 2: the next car
			wait = 40
			step = 4
		4:
			_shot("vs_cars_four.png" if vs.players == 4 else "vs_cars.png")
			if vs.players == 4:
				return TestExit.finish(self)
			print("P1 ", _car(vs, 0), "  team ", (vs.get("_panels") as Array)[0].team)
			print("P2 ", _car(vs, 1), "  team ", (vs.get("_panels") as Array)[1].team)
			TestInput.key(KEY_SPACE)             # player 1 ready
			wait = 5
			step = 5
		5:
			print("P1 ready ", (vs.get("_panels") as Array)[0].is_ready)
			TestInput.key(KEY_ESCAPE)            # not ready
			wait = 5
			step = 6
		6:
			print("P1 after Escape: ready ", (vs.get("_panels") as Array)[0].is_ready, "  car page ", vs.choosing())
			TestInput.key(KEY_SPACE)
			TestInput.key(KEY_ENTER)             # player 2 ready: the race
			wait = 10
			step = 9
		9:
			var r = main.get("_race")
			if r is VsRace and r.state >= 1 and r.frame > 120:
				_shot("vs_split.png")
				print("race: VsRace course %d laps %d cars %d level %d vertical %s  P1 %s  P2 %s  rivals %d  views %s" % [
						r.course_id, r.laps(), r.vs_cars, r.vs_level, r.vertical, r.car_entry, r.car2_entry,
						r.ai.rivals.size(), r.get("_vps").map(func(v): return v.size)])
				var e := InputEventKey.new()
				e.physical_keycode = KEY_ESCAPE
				e.pressed = true
				Input.parse_input_event(e)
				wait = 10
				step = 10
		10:
			var up := InputEventKey.new()
			up.physical_keycode = KEY_ESCAPE
			Input.parse_input_event(up)
			var r = main.get("_race")
			print("paused ", r.paused)
			r.pause_sel = 3
			TestInput.act("ui_accept")
			wait = 30
			step = 11
		11:
			print("back: race ", main.get("_race"), "  VS menu visible ", vs.visible, "  settings ", not vs.choosing(),
					"  wins ", vs.wins)
			return TestExit.finish(self)
	return false
