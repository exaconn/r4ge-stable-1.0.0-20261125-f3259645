## Main menu > GRAND PRIX then straight back, three times (with display, `-- --notitle`): the opening skipped (A),
## the rules presentation and its narration started, B back to the main menu; after each, the presentations left
## (GpRulesScene: none), the narration voices playing (none) and the Grand Prix menu hidden; then a fourth time left
## alone 4 s: one presentation only, its narration alone.
## godot --path godot_r4 -s res://tests/gp_back_test.gd -- --notitle
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var n := 0
var step := 0
var wait := 0
var rnd := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _narrations() -> int:
	var k := 0
	for s in root.find_children("*", "GpRulesScene", true, false):
		for p in s.find_children("*", "AudioStreamPlayer", true, false):
			if (p as AudioStreamPlayer).playing:
				k += 1
	return k


func _physics_process(_d: float) -> bool:
	n += 1
	if n > 30 * 90:
		print("timeout at step ", step)
		return TestExit.finish(self)
	if wait > 0:
		wait -= 1
		return false
	var gp: GrandPrixMenu = main.get("_gp")
	match step:
		0:
			if n == 5:
				GpProgress.clear_season()
				main.call("_show_home")
			if n == 12:
				(main.get("_home") as HomeMenu).buttons[HomeMenu.GRAND_PRIX].pressed.emit()
				step = 1
		1:
			if main.get("_title") != null:
				if n % 15 == 0:
					TestInput.act("ui_accept")      # skips the opening
				return false
			wait = 60                      # into the rules, the narration on
			step = 2
		2:
			var scenes := root.find_children("*", "GpRulesScene", true, false).size()
			print("round %d: page %d  presentations %d  narrations playing %d" % [rnd, gp.page, scenes, _narrations()])
			if rnd == 3:
				wait = 120
				step = 4
				return false
			TestInput.act("ui_cancel")
			wait = 20
			step = 3
		3:
			var scenes := root.find_children("*", "GpRulesScene", true, false).size()
			print("  back: GP visible %s  home visible %s  presentations %d  narrations %d" % [gp.visible,
					main.get("_home").visible, scenes, _narrations()])
			rnd += 1
			(main.get("_home") as HomeMenu).buttons[HomeMenu.GRAND_PRIX].pressed.emit()
			step = 1
		4:
			var scenes := root.find_children("*", "GpRulesScene", true, false).size()
			print("after 4 s: page %d  presentations %d  narrations playing %d" % [gp.page, scenes, _narrations()])
			return TestExit.finish(self)
	return false
