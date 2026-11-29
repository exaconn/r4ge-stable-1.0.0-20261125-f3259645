## The rear view (L1): the chase view turned round about the car, same distance and angles; back to the view ahead,
## the chase view's lag has run on (no settling over the next frames). Logs, per tick around the switches, the
## camera's distance to the car body's centre, its height over it and its heading against the car's (degrees).
## godot --path godot_r4 -s res://tests/cam_rear_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0


func _initialize() -> void:
	race = Race.new()
	race.course_id = 1
	race.car_entry = "0018"
	race.demo = true
	root.add_child(race)


func _log(tag: String) -> void:
	var xf := race.camera.global_transform
	var c := race.view.body_centre()
	var car := R4.basis_from(race.view.chassis_m)
	var d := xf.origin - c
	var fwd := -xf.basis.z
	var head := rad_to_deg(atan2(fwd.dot(car.x), fwd.dot(-car.z)))
	var pitch := rad_to_deg(asin(clampf(fwd.dot(car.y), -1, 1)))
	print("%s %d dist %.3f up %.3f heading %+.1f pitch %+.2f" % [tag, n, d.length(), d.dot(car.y.normalized()), head, pitch])


func _physics_process(_delta: float) -> bool:
	n += 1
	if n == 700:
		Input.action_press("r4_rear_view")
	if n == 760:
		Input.action_release("r4_rear_view")
	if n in range(696, 704) or n in range(756, 772):
		_log("rear" if race.get("_rear_view") else "ahead")
	return TestExit.end(self, n >= 775)
