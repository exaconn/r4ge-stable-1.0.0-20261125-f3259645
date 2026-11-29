## Car/car contacts (FUN_80038b74) in a Grand Prix race driven by the autopilot, the player's car shoved on (speed
## 1800, 250 ticks out of 300) to ram the cars ahead: every push given (FUN_8002c598, bounce_on 2 started this tick)
## with its size, and the rivals' speeds sent below 0 by a hit, over 4000 ticks.
## godot --headless --path godot_r4 -s res://tests/collision_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var pushes: Array[int] = []
var reversed := 0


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
		# the player's car shoved on to ram the cars ahead
		race.car.speed = maxi(race.car.speed, 1800)
	if race.ai:
		for c: CarPhysics in race.ai.cars:
			if c.bounce_on == 2 and c.bounce_t == 0xf:
				pushes.append(int(Vector2(c.bounce_x, c.bounce_z).length()))
			if c != race.car and c.speed < -50:
				reversed += 1
	if n >= 4000:
		pushes.sort()
		var tot := 0
		for p in pushes:
			tot += p
		print("pushes %d  mean %d  median %d  max %d  big(>=512) %d  rival ticks reversing %d" % [pushes.size(),
				tot / maxi(pushes.size(), 1), pushes[pushes.size() / 2] if pushes.size() else 0,
				pushes.back() if pushes.size() else 0, pushes.filter(func(p): return p >= 512).size(), reversed])
		return TestExit.finish(self)
	return false
