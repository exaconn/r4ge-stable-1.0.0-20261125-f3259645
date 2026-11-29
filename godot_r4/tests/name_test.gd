## The players' names (with display): the first start (no name saved), the title, Start: the name asked over the
## main menu (NameEntry), typed A C E then Enter; saved, on the garage's card (its top band); OPTIONS > Game, player
## 2's button: typed with the pad's directions (up twice: B, right, up: A) and Start; the button shows it, the VS
## BATTLE's settings too.
## godot --path godot_r4 -s res://tests/name_test.gd
extends SceneTree

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var t := 0.0
var step := 0
var t_step := 0.0


func _initialize() -> void:
	DirAccess.remove_absolute(OS.get_user_data_dir() + "/settings.cfg")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _entry() -> NameEntry:
	for c in main.get_children():
		if c is NameEntry:
			return c
	return null


func _next(dt: float) -> void:
	step += 1
	t_step = t + dt


func _process(d: float) -> bool:
	t += d
	if t < t_step:
		return false
	match step:
		0:
			_next(10.0)
		1:
			TestInput.act("ui_accept")      # PRESS START
			_next(3.0)
		2:
			print("first start: name asked %s  home visible %s" % [_entry() != null, main.get("_home").visible])
			TestInput.key(KEY_A, false, 97)
			TestInput.key(KEY_C, false, 99)
			TestInput.key(KEY_E, false, 101)
			TestInput.key(KEY_ENTER)
			_next(0.5)
		3:
			var cfg := ConfigFile.new()
			cfg.load(OS.get_user_data_dir() + "/settings.cfg")
			print("typed: name '%s'  saved '%s'  entry gone %s" % [PlayerInputs.names[0], cfg.get_value("players", "name_1", "?"),
					_entry() == null])
			(main.get("_home") as HomeMenu).buttons[HomeMenu.GARAGE].pressed.emit()
			_next(1.5)
		4:
			var g: GarageMenu = main.get("_garage")
			var band: KeysBar = g.get("_band")
			print("garage band: ", (band.get("_text") as RichTextLabel).get_parsed_text().left(40))
			TestInput.act("ui_cancel")
			_next(1.5)
		5:
			main.call("_open_options")
			(main.get("_options").name_buttons as Array)[1].pressed.emit()
			_next(0.5)
		6:
			TestInput.act("ui_up")
			TestInput.act("ui_up")
			TestInput.act("ui_right")
			TestInput.act("ui_up")
			TestInput.act("r4_menu")
			_next(0.5)
		7:
			print("player 2: '%s'  button '%s'" % [PlayerInputs.names[1], (main.get("_options").name_buttons as Array)[1].text])
			main.call("_close_options")
			(main.get("_home") as HomeMenu).buttons[HomeMenu.VS_BATTLE].pressed.emit()
			_next(1.0)
		8:
			if main.get("_title") != null:
				TestInput.act("ui_accept")
				t_step = t + 1.0
				return false
			var vs: VsMenu = main.get("_vs")
			print("VS players: ", (vs.get("_players") as Array).map(func(l): return l.text))
			main.call("_quit")
			step = 9
	return false
