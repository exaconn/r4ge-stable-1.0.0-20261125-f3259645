## Start of the game: the title sequence shows first (menu hidden), Start skips the welcome, Start again opens the
## main menu (focus on Grand Prix), A on Debug opens DEBUG; B goes back to the main menu, A again; L1 / R1 (Q / E, and the pad's shoulder buttons) then change the team of the Grand Prix list, and the
## tuning of the time attack list. The pad in the menu: the focus is on Start when the menu shows, the d-pad moves it,
## the Marque filter; Extra Trial: the rival's car alone, race 17 the PAC-MAN; then B back to the main menu, its
## Options button, A opens the options, B closes them.
## godot --path godot_r4 -s res://tests/title_test.gd
extends SceneTree

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var n := 0


func _initialize() -> void:
	# no name to ask (name_test does that): Main reads it from the settings file, so on a first launch (no file:
	# tests/run_suite.sh gives each test an empty user://) one is written with the name alone
	if not FileAccess.file_exists("user://settings.cfg"):
		var cfg := ConfigFile.new()
		cfg.set_value("players", "name_1", "TESTER")
		cfg.save("user://settings.cfg")
	PlayerInputs.names[0] = "TESTER"
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_delta: float) -> bool:
	n += 1
	match n:
		10:
			print("title shown ", main.get("_title") != null, "  menu visible ", main.get("_menu").visible)
			TestInput.key(KEY_ENTER)
		20:
			print("after Start: still title ", main.get("_title") != null)
			TestInput.key(KEY_ENTER)
		40:
			var home: HomeMenu = main.get("_home")
			print("home visible ", home.visible, "  menu visible ", main.get("_menu").visible, "  title gone ",
					main.get("_title") == null)
			print("focus on Grand Prix ", root.get_viewport().gui_get_focus_owner() == home.buttons[0])
		42:
			TestInput.key(KEY_F5, true)   # DEBUG: Shift+F5 (not listed in the main menu)
		44:
			print("pad A: DEBUG visible ", main.get("_menu").visible, "  home hidden ", not main.get("_home").visible)
			TestInput.pad(JOY_BUTTON_B)
		57:
			# (the main menu gives the focus to Grand Prix once shown, deferred: after it, Debug)
			print("pad B: home visible ", main.get("_home").visible)
			TestInput.key(KEY_F5, true)   # DEBUG: Shift+F5 (not listed in the main menu)
		60:
			print("menu visible ", main.get("_menu").visible)
			var f := root.get_viewport().gui_get_focus_owner()
			print("focus on Start ", f == main.get("_menu").start)
			TestInput.pad(JOY_BUTTON_DPAD_LEFT)
		62:
			var f2 := root.get_viewport().gui_get_focus_owner()
			print("d-pad left: focus moved ", f2 != null and f2 != main.get("_menu").start)
			main.get("_menu").mode.select(1)
			main.get("_menu").refresh_cars()
			print("team ", main.get("_menu").team_sel)
			TestInput.key(KEY_E)
		65:
			print("after R1 team ", main.get("_menu").team_sel)
			TestInput.key(KEY_Q)
			TestInput.key(KEY_Q)
		70:
			print("after 2 x L1 team ", main.get("_menu").team_sel)
			TestInput.pad(JOY_BUTTON_RIGHT_SHOULDER)
		75:
			print("after pad R1 team ", main.get("_menu").team_sel)
			TestInput.pad(JOY_BUTTON_LEFT_SHOULDER)
		80:
			print("after pad L1 team ", main.get("_menu").team_sel)
			# time attack: L1 / R1 change the tuning (MMM, PRC, DRT, RTS, EXTRA)
			main.get("_menu").mode.select(0)
			main.get("_menu").refresh_cars()
			print("time attack tuning ", main.get("_menu").ta_tuning, " cars ", main.get("_menu").car_list.size())
			TestInput.key(KEY_Q)
		85:
			print("after L1 tuning ", main.get("_menu").ta_tuning, " cars ", main.get("_menu").car_list.size())
			main.get("_menu").maker.select(4)
			main.get("_menu").refresh_cars()
			print("Age Solo cars ", main.get("_menu").car_list.size(), " list icon ", main.get("_menu").cars.get_item_icon(0) != null,
					" no filter icon ", main.get("_menu").maker.get_item_icon(4) == null,
					" preview title ", main.get("_menu").picker.get("_title").text)
			main.get("_menu").mode.select(2)
			main.get("_menu").on_mode()
			for n_et in [0, 16]:
				main.get("_menu").course.select(n_et)
				main.get("_menu").refresh_cars()
				var cl: Array = main.get("_menu").car_list
				print("extra trial ", n_et + 1, ": ", main.get("_menu").course.get_item_text(n_et), "  cars ", cl.size(),
						" = ", main.get("_cars")[cl[0]]["entry"], " rival ", main.get("_menu").extra_trials()[n_et]["rival"])
			main.get("_menu").mode.select(0)
			main.get("_menu").on_mode()
			TestInput.pad(JOY_BUTTON_B)
		100:
			# (the Debug menu's car lists load heavily: physics frames can run before the key reaches it)
			print("B: home visible ", main.get("_home").visible)
			main.get("_open_opts").grab_focus()
			TestInput.pad(JOY_BUTTON_A)
		110:
			print("pad A: options open ", main.get("_options").visible, "  focus on the Game tab ",
					root.get_viewport().gui_get_focus_owner() == main.get("_options").tab_buttons[0])
			TestInput.pad(JOY_BUTTON_B)
		120:
			print("pad B: options open ", main.get("_options").visible, "  focus on Options ",
					root.get_viewport().gui_get_focus_owner() == main.get("_open_opts"))
			main.call("_quit")   # as the game's EXIT: the music stopped before the end (nothing left playing)
	return false
