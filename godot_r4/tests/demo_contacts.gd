## Car-to-car contacts in a demonstration (debug, not in the suite): R4CarCore.get_contacts() over the demonstration of
## course --democourse=K (0..7), until frame --until=N.
## godot --path godot_r4 -s res://tests/demo_contacts.gd -- --democourse=4 --until=4000
extends SceneTree

var main: Node
var race: Race
var n := 0
var k := 4
var until := 4000


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--democourse="):
			k = int(a.substr(13))
		elif a.begins_with("--until="):
			until = int(a.substr(8))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_d: float) -> bool:
	n += 1
	if n == 10:
		seed(1234)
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
		R4CarCore.set_contacts(0)
	if race == null or not is_instance_valid(race):
		return n > 20
	if race.frame >= until:
		print("course %d contacts %d by frame %d" % [k, R4CarCore.get_contacts(), race.frame])
		return true
	return false
