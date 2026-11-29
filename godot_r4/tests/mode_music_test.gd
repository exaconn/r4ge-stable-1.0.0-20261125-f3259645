## The main menu's playlist in the modes (with display, `-- --notitle`): through the opening and the menu of each of Time
## Attack, Extra Trial, VS and Link Battle, no mood of MusicPlayer; off in a Time Attack race and back after it; back on the
## main menu; the Grand Prix's menus keep their own music.
## godot --path godot_r4 -s res://tests/mode_music_test.gd -- --notitle
extends SceneTree

var main: Node
var t := 0.0
var step := 0
var t_step := 3.0
var modes := ["time_attack_pressed", "extra_trial_pressed", "vs_pressed", "link_pressed"]
var nodes := ["_ta", "_et", "_vs", "_net"]
var m := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _state(what: String) -> void:
	print("%s: playlist active %s  mood \"%s\"" % [what, main.get("_music").playlist_active, main.get("_music").mood])


func _process(d: float) -> bool:
	t += d
	if t < t_step:
		return false
	t_step = t + 0.5
	match step:
		0:
			main.call("_show_home")
			_state("home")
			step = 1
		1:
			main.get("_home").emit_signal(modes[m])
			_state(modes[m] + ", opening")
			step = 2
			t_step = t + 6.0
		2:
			_state(modes[m] + ", menu shown %s" % main.get(nodes[m]).visible)
			if m == 0:
				var cars: Array = main.get("_cars")
				main.call("_start_time_attack", 1, cars[0], cars[0]["entry"], -1, false)
				_state("race")
				step = 3
			else:
				main.get(nodes[m]).back.emit()
				_state("back home")
				m += 1
				step = 1 if m < modes.size() else 5
		3:
			_state("race, a moment later")
			main.call("_after_race", {"place": 1, "time_ms": 1000})
			_state("after the race, menu shown %s" % main.get("_ta").visible)
			step = 4
		4:
			main.get("_ta").back.emit()
			_state("back home")
			m += 1
			step = 1
		5:
			quit()
			return true
	return false
