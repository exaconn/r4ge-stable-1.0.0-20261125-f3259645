## The result of a time attack or an Extra Trial race, after it (the Grand Prix shows its own in its menu): the
## split-flap board of the Grand Prix's result page (GpResultBoard) over black, silent; A / Start / B / a click goes
## back to the menu (`done`).
## Time attack: TIME ATTACK, the new race / lap records; Extra Trial: the trial, the place in the duel (YOU WIN! /
## YOU LOSE...); each lap (the best red) and the total.
## The layout is scenes/race_result_screen.tscn (edited in the scene): the board %Board, the keys %Keys.
class_name RaceResultScreen
extends Control

signal done

const SCENE := "res://scenes/race_result_screen.tscn"

var _left := false


static func make() -> RaceResultScreen:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	(%Keys as KeysBar).set_keys("Ⓐ continue")


## `result`: Main's (place, time_ms, laps_ms, new_lap, new_total); `trial`: the Extra Trial's maker name, "" in the
## time attack; `course`: the course's name.
func setup(result: Dictionary, trial: String, course: String) -> void:
	var board: GpResultBoard = get_node("%Board")   # (before it is in the tree: Main sets it up first)
	var lines: Array[String] = []
	var laps: Array = result.get("laps_ms", [])
	if trial == "":
		lines.append("TIME ATTACK")
		if result.get("new_total", false):
			lines.append("NEW COURSE RECORD!")
		if result.get("new_lap", false):
			lines.append("NEW LAP RECORD!")
		board.setup_lines("Time Attack  /  Course \"%s\"" % course, lines, laps, int(result.get("time_ms", -1)))
	else:
		var place := int(result.get("place", 0))
		lines.append(GpResultBoard.place_text(place))
		lines.append_array(["CONGRATULATIONS!!!", "YOU WIN!"] if place == 1 else ["SORRY...", "YOU LOSE..."])
		board.setup_lines("%s Trial  /  Course \"%s\"" % [trial, course], lines, laps, int(result.get("time_ms", -1)))


func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or _left:
		return
	if ev.is_action_pressed("ui_accept") or ev.is_action_pressed("ui_cancel") or ev.is_action_pressed("r4_menu") \
			or (ev is InputEventMouseButton and ev.pressed):
		get_viewport().set_input_as_handled()
		UiSound.cue(self, UiSound.DECIDE)
		_left = true
		done.emit()
