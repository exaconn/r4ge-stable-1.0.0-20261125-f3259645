## The helicopters' searchlights on the cars (with display): a demo race on course `--course=N` (7: BRIGHTEST NITE)
## run until a searchlight's spot (ActorEffects._spots) falls within 3 m of the player's car, then pictured
## (heli_spot_<tag><course>.png, `--tag=NAME`; the car's body lit by it: spots_on_car, SPOT_POWER_CAR).
## godot --path godot_r4 -s res://tests/heli_spot_test.gd -- [--course=N] [--tag=NAME]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var tag := ""
var seen := -1


func _initialize() -> void:
	var course := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6) + "_"
		elif a.begins_with("--course="):
			course = int(a.substr(9))
	race = Race.new()
	race.course_id = course
	race.demo = true
	root.add_child(race)


func _physics_process(_d: float) -> bool:
	if race.frame > 30 * 300:
		print("no searchlight near the car")
		return TestExit.finish(self)
	if seen >= 0:
		if race.frame >= seen + 2:
			root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/heli_spot_%s%d.png" % [tag,
					race.course_id])
			print("pictured at tick %d" % race.frame)
			return TestExit.finish(self)
		return false
	if race.actors == null or race.actors.effects == null or race.view == null or not race.view.parts.has("body"):
		return false
	var car := (race.view.parts["body"] as Node3D).global_position
	for e: Array in race.actors.effects.get("_spots"):
		var c: Vector3 = e[1]
		if float(e[3]) > 0.0 and Vector2(c.x - car.x, c.z - car.z).length() < 3.0:
			seen = race.frame
			print("spot on the car at tick %d" % seen)
	return false
