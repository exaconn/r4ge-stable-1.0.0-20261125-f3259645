## The road seen from very close (with display): a demo race on HELTER SKELTER in the hood view, pictured at ticks
## 240, 241, 242 (road_warp_<tick>.png): the texture of the road under the camera must not slide or bend (the depth
## bias of the PS1's drawing order, ot_bias.gdshaderinc, moved the vertices' w and with it the UVs' perspective).
## godot --path godot_r4 -s res://tests/road_warp_test.gd -- [--tag=NAME]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var tag := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6) + "_"
	race = Race.new()
	race.course_id = 1
	race.demo = true
	race.chase_back = R4Camera.HOOD
	root.add_child(race)


func _physics_process(_d: float) -> bool:
	if race.frame in [240, 241, 242]:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/road_warp_%s%d.png" % [tag, race.frame])
	return TestExit.end(self, race.frame > 242)
