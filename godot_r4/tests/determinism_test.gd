## Determinism (what a networked race in lockstep needs): the same VS BATTLE (4 cars, both players on the autopilot)
## run twice, one after the other; every 150 ticks a checksum of every car's state (position, speed, yaw, segment,
## lateral offset) is compared between the two runs. godot --headless --path godot_r4 -s res://tests/determinism_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TICKS := 1500
var race: VsRace
var run := 0
var n := 0
var sums := [[], []]


func _initialize() -> void:
	_start()


func _start() -> void:
	race = VsRace.new()
	race.course_id = 3
	race.car_entry = "0018"
	race.car2_entry = "0058"
	race.vs_cars = 4
	race.vs_level = 2
	race.demo = true
	root.add_child(race)
	n = 0


static func checksum(r: VsRace) -> int:
	var h := 0
	for c: CarPhysics in r.ai.cars:
		for v in [c.r_x, c.r_y, c.r_z, c.speed, c.yaw, c.seg, c.lat, c.vdir, c.rpm]:
			h = (h * 1000003 + int(v)) & 0x7fffffffffff
	return h


func _physics_process(_d: float) -> bool:
	if race == null or race.car == null:
		return false
	n += 1
	if n % 150 == 0:
		sums[run].append(checksum(race))
	if n < TICKS:
		return false
	race.queue_free()
	race = null
	run += 1
	if run == 1:
		_start.call_deferred()
		return false
	var same := 0
	for i in sums[0].size():
		if sums[0][i] == sums[1][i]:
			same += 1
	print("checksums equal: %d / %d  %s" % [same, sums[0].size(), "DETERMINISTIC" if same == sums[0].size() else "DIVERGED"])
	return TestExit.finish(self, 0 if same == sums[0].size() and same > 0 else 1)
