## Grand Prix, the manager's page as the game's "*Mode : Comment" (with display): PRC's welcome (0696, the page typed,
## gp_comment.png), the maker choice over the manager's scene (gp_maker.png), the team choice (gp_team.png), the
## rules' box the same size (gp_rules.png, its rects printed). The rects of the page's frames printed.
## godot --path godot_r4 -s res://tests/gp_dialog_layout_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var menu: GrandPrixMenu
var t := 0.0
var step := 0
var t_step := 0.0


func _initialize() -> void:
	PadInput.setup_actions()   # the game's actions, as Main makes them (the menus read them on any input event)
	menu = GrandPrixMenu.make()
	root.add_child(menu)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _next(dt: float) -> void:
	step += 1
	t_step = t + dt


func _rect(n: String, box: DialogueBox) -> String:
	var c: Control = box.get_node("%" + n)
	return "%s %s" % [n, Rect2(c.position, c.size)]


func _process(d: float) -> bool:
	t += d
	if t < t_step:
		return false
	var box: DialogueBox = menu.get("_dialogue") if step < 9 else null
	match step:
		0:
			menu.team = 2
			menu.call("_show_now", GrandPrixMenu.Page.INTRO)
			_next(0.5)
		1:
			box.advance()
			_next(0.6)
		2:
			_shot("gp_comment.png")
			for n in ["PictureEdge", "Background", "Portrait", "Frame", "Text", "Prompt"]:
				print(_rect(n, box))
			print("band ", (menu.get("_band") as Control).visible, "  title ", (menu.get("_title") as Control).visible)
			menu.call("_show_now", GrandPrixMenu.Page.MAKER)
			_next(0.6)
		3:
			for m in 4:
				print("maker %d: %s" % [menu.maker, (menu.get("_band").get("_right") as RichTextLabel).get_parsed_text()])
				menu.call("_step", 1)
			box.advance()
			_next(0.6)
		4:
			_shot("gp_maker.png")
			menu.call("_show_now", GrandPrixMenu.Page.TEAM)
			_next(0.6)
		5:
			box.advance()
			_next(0.6)
		6:
			# the race page: its course over the map, its table under the car, X the gearbox
			var cars := {}
			var idx: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/index.json"))
			for c: Dictionary in (idx if idx is Array else idx["cars"]):
				cars[c["entry"]] = c
			menu.set("_cars", cars)
			menu.team = 2
			menu.maker = 3
			menu.season = GpSeason.new(2, 3)
			menu.manual = false
			menu.call("_show_now", GrandPrixMenu.Page.RACE)
			if not InputMap.has_action("r4_paint"):
				InputMap.add_action("r4_paint")       # (Main's, not loaded here)
			var key := InputEventAction.new()
			key.action = "r4_paint"
			key.pressed = true
			Input.parse_input_event(key)
			_next(1.5)
		7:
			var stats: Array = menu.get("_stats").get_children().map(func(l): return l.text)
			print("race page: manual ", menu.manual, "  map title ", menu.get("_map_title").text, "  ", stats)
			_shot("gp_race_page.png")
			_next(0.0)
		8:
			_shot("gp_team.png")
			for m in 4:
				print("team %d: %s" % [menu.team, (menu.get("_band").get("_right") as RichTextLabel).get_parsed_text()])
				menu.call("_step", 1)
			menu.queue_free()
			var rules := GpRulesScene.make()
			root.add_child(rules)
			var b: DialogueBox = rules.get("_dialogue")
			for n in ["Frame", "Text", "Prompt"]:
				print("rules ", _rect(n, b))
			print("rules tab ", b.TAB, " fill ", b.fill)
			_next(6.0)
		9:
			_shot("gp_rules.png")
			TestExit.finish(self)
			return TestExit.finish(self)
	return false
