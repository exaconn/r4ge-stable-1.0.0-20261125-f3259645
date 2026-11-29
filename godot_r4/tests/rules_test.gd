## The Grand Prix rules presentation alone (with display): captured at frames (60 Hz) of its clock
## (rules_NNNN.png), the state and page reached, then the end.
## godot --path godot_r4 -s res://tests/rules_test.gd
extends SceneTree

var scene: GpRulesScene
var n := 0
var ended := false
const SHOTS := [150, 330, 800, 1000, 1250, 1500, 1750, 2100, 2500, 2900, 3200, 3600, 4000, 4350, 4560, 4760, 4950, 5050, 5250, 5450]
var shots := SHOTS.duplicate()


func _initialize() -> void:
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	scene = GpRulesScene.make()
	ui.add_child(scene)
	scene.finished.connect(func(): ended = true)


func _process(_d: float) -> bool:
	n += 1
	if not shots.is_empty() and scene.t >= shots[0]:
		var f: int = shots.pop_front()
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/rules_%04d.png" % f)
		print("t %d state %d page %d" % [scene.t, scene.get("_state"), scene.call("_text_page")])
	if ended or n > 20000:
		print("ended ", ended, " at t ", scene.t, " state ", scene.get("_state"))
		return true
	return false
