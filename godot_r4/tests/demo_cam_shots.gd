## Demonstration cameras (debug, not in the suite): the demonstration of one course, a screenshot each `--every=N`
## frames with the TV camera taken (index, mode, segment) and the camera's place, to user://demo_cam/.
## godot --path godot_r4 -s res://tests/demo_cam_shots.gd -- --democourse=4 --every=30 --until=3000
extends SceneTree

var main: Node
var race: Race
var n := 0
var k := 4
var every := 30
var until := 3000
var last := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--democourse="):
			k = int(a.substr(13))
		elif a.begins_with("--every="):
			every = int(a.substr(8))
		elif a.begins_with("--until="):
			until = int(a.substr(8))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir() + "/demo_cam")


func _process(_d: float) -> bool:
	n += 1
	if n == 10:
		main.set("_demo_courses", [k])
		var d: Dictionary = main.call("_demo_pick")
		race = Race.new()
		race.course_id = DebugMenu.COURSES[d["k"]]
		race.car_entry = d["entries"][0]
		race.car_paint = -1
		race.car_team = d["car"]["team"]
		race.grand_prix = true
		race.music_track = "auto"
		race.replay_track = "auto"
		main.call("_race_settings", race)
		main.call("_demo_prep", race, d)
		main.get("_home").visible = false
		main.get("_menu").visible = false
		root.add_child(race)
	if race == null or not is_instance_valid(race):
		return n > 20
	if race.frame >= until:
		return true
	if race.frame / every != last and race.frame > 0:
		last = race.frame / every
		var rp := race.replay
		var tv: Dictionary = rp.cameras[rp.cam_index] if rp.cam_index >= 0 else {}
		var f := OS.get_user_data_dir() + "/demo_cam/c%d_%05d.png" % [k, race.frame]
		race.get_viewport().get_texture().get_image().save_png(f)
		var p := race.camera.global_position / R4.UNIT
		print("shot %05d cam %d mode %s seg %s camseg %d yaw %d campos %d,%d,%d" % [race.frame, rp.cam_index,
				tv.get("mode", "-"), tv.get("segment", "-"), race.actors.seg, (race.get("cam") as R4Camera).yaw,
				p.x, -p.y, -p.z])
	return false
