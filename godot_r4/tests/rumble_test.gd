## The pad's vibration (PadRumble, FUN_8004baf8 / FUN_8004bbc0) in a Grand Prix race driven by the autopilot, the
## player's car shoved on (as collision_test) to hit cars and walls: the ticks each motor ran, the patterns started
## (A: rumble strips, B: hits / landings / wheelspin), then the option off: the motors stay still.
## godot --headless --path godot_r4 -s res://tests/rumble_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var small := 0
var large := 0
var starts := {}
var off_moves := 0
var prev := [0, 0]


func _initialize() -> void:
	race = Race.new()
	race.course_id = 1
	race.car_entry = "0018"
	race.grand_prix = true
	race.demo = true
	root.add_child(race)


func _physics_process(_delta: float) -> bool:
	n += 1
	if race.ai and race.state == 2 and n % 300 < 250:
		race.car.speed = maxi(race.car.speed, 1800)
	var id: Array = PadRumble._id[0]
	for k in 2:
		if id[k] != 0 and (prev[k] != id[k] or PadRumble._count[0][k] == 1 and PadRumble._step[0][k] == 0):
			var key := "%s%d" % ["AB"[k], id[k] - 1]
			starts[key] = int(starts.get(key, 0)) + 1
	prev = id.duplicate()
	var out: Vector2i = PadRumble.output()
	if n == 2500:
		print("on: small motor ticks %d, large motor ticks %d, patterns started %s" % [small, large, starts])
		PadRumble.enabled = false
	if n > 2500 and out != Vector2i.ZERO:
		off_moves += 1
	if out.x:
		small += 1
	if out.y:
		large += 1
	if n >= 3500:
		print("off: ticks with a motor running %d" % off_moves)
		PadRumble.enabled = true
		return TestExit.finish(self)
	return false
