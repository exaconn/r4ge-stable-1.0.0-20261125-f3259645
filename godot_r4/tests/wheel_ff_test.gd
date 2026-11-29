## The steering wheel's force feedback (WheelInput, tools/r4_ffb --dry: no device, every force echoed) in a Grand
## Prix race driven by the autopilot, the car shoved on (as collision_test) to hit cars and walls: the game's Jog Con
## motor frame by frame (direction, strength) summed up by the race's phase (grid: held; racing: the pull back to
## the centre, the shakes), the helper's answers (OK dry, PLAY lines), then the pause (force 0) and the helper
## stopped at the end; each effect's own strength (ff_effects); braking pushes to no side; none past the line; the hold made by the game without a damper; the pull's parts. godot --headless --path godot_r4 -s res://tests/wheel_ff_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var grid := {}
var racing := {}
var max_s := 0
var kinds := {}


func _initialize() -> void:
	WheelInput.enabled = true
	WheelInput.ff_enabled = true
	WheelInput.helper_args = ["--dry"]
	WheelInput.start()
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
	var key := "dir %d" % WheelInput._dir
	var tbl := grid if race.state < 2 else racing
	tbl[key] = int(tbl.get(key, 0)) + 1
	if race.state == 2:
		kinds[WheelInput._kind] = int(kinds.get(WheelInput._kind, 0)) + 1
		max_s = maxi(max_s, WheelInput._strength)
		var sk := "strength %d" % WheelInput._strength
		racing[sk] = int(racing.get(sk, 0)) + 1
	if n == 2400:
		print("grid: ", grid)
		print("racing: ", racing, "  max strength ", max_s, "  effects ", kinds)
		print("helper: ", WheelInput.status, "  last lines ", WheelInput.replies.slice(-4))
		race.call("_set_paused", true)
	if n == 2420:
		WheelInput.poll()
		print("paused, last lines ", WheelInput.replies.slice(-2))
		# each effect's own strength: a rumble strip's 15 to the right at 50 %, a hold at 0 %, the pull at 200 %
		# (8 x 2 = 16 / 15: clamped to full)
		WheelInput.active = true
		WheelInput.ff_effects = {"pull": 2.0, "kerb": 0.5, "hit": 1.0, "hold": 0.0}
		for t in [[1, 15, "kerb"], [0, 15, "hold"], [1, 8, "pull"]]:
			WheelInput._dir = t[0]
			WheelInput._strength = t[1]
			WheelInput._kind = t[2]
			WheelInput.flush()
		# the hold without a damper (the dry helper's FEAT 1 0): a force against the wheel's turning, none held still
		WheelInput.fake = {"axes": [0.0], "buttons": [], "name": "Test Racing Wheel"}
		WheelInput.steer_axis = 0
		WheelInput.steer_invert = false
		WheelInput.ff_effects["hold"] = 1.0
		WheelInput._dir = 0
		WheelInput._strength = 15
		WheelInput._kind = "hold"
		WheelInput.flush()
		WheelInput.fake["axes"][0] = 0.005      # turned right half the full-strength speed
		WheelInput.flush()
		WheelInput.flush()                      # held still
		WheelInput.fake = {}
		# the minimum force 20 %: a pull of 1 / 15 to the left starts at 20 %, nothing stays nothing
		WheelInput.ff_min = 0.2
		WheelInput.ff_effects["pull"] = 1.0
		WheelInput._kind = "pull"
		WheelInput._dir = 2
		WheelInput._strength = 1
		WheelInput.flush()
		WheelInput._strength = 0
		WheelInput.flush()
		WheelInput.ff_min = 0.0
		# the end stops: the wheel at its right end (axis 1) under a pull to the right of 1 / 15: the wall to the
		# left, full; half way into the zone half of it
		WheelInput.fake = {"axes": [1.0], "buttons": [], "name": "Test Racing Wheel"}
		WheelInput.ff_stops = 1.0
		WheelInput._dir = 1
		WheelInput._strength = 1
		WheelInput.flush()
		WheelInput.fake["axes"][0] = 1.0 - WheelInput.STOP_ZONE / 2.0
		WheelInput.flush()
		WheelInput.fake = {}
		WheelInput.active = false
	if n == 2425:
		WheelInput.poll()
		var last := WheelInput.replies.slice(-10, -7)
		var ok := last == ["PLAY 16383 0", "PLAY 0 0", "PLAY 32767 0"]
		print("%s effects' strengths: %s (expected PLAY 16383 0, PLAY 0 0, PLAY 32767 0)" % ["ok  " if ok else "FAIL", last])
		var held := WheelInput.replies.slice(-7, -4)
		var low := WheelInput.replies.slice(-4, -2)
		var stops := WheelInput.replies.slice(-2)
		var ok7 := stops == ["PLAY -32767 0", "PLAY -16383 0"]
		print("%s end stops: %s (expected PLAY -32767 0, PLAY -16383 0)" % ["ok  " if ok7 else "FAIL", stops])
		var want := "PLAY %d 0" % -int(0.2 * 32767.0 + 0.8 * int(32767.0 / 15.0))
		var ok6 := low == [want, "PLAY 0 0"]
		print("%s minimum force 20 %%: %s (expected %s, PLAY 0 0)" % ["ok  " if ok6 else "FAIL", low, want])
		var ok4 := held == ["PLAY 0 0", "PLAY -16383 0", "PLAY 0 0"] and not WheelInput.damper
		print("%s hold without a damper: %s (expected PLAY 0 0, PLAY -16383 0, PLAY 0 0), damper %s" % [
				"ok  " if ok4 else "FAIL", held, WheelInput.damper])
		ok = ok and ok4 and ok6 and ok7
		# braking, the wheel straight, a car with the braking's share (e[5] > 0): no push to a side (the game's
		# signed sum pushed the Jog Con one way); steered, it lessens the pull
		var c := race.car
		var e := c.e
		e[5] = 256
		c.e = e
		c.speed = 300
		c.mode = 0
		c.air = 0
		c.shake_t = 0x10
		c.shake_type = 1
		c.lon_acc = 65
		c.steer = 0
		var straight := WheelInput.game_force(c, 0x1000)
		c.steer = 0x800
		c.lon_acc = 20
		var braking := WheelInput.game_force(c, 0x1000)
		c.lon_acc = 0
		var free := WheelInput.game_force(c, 0x1000)
		# the pull's parts: the braking's share none (as without braking), the centring doubled
		c.lon_acc = 20
		WheelInput.pull_parts["brake"] = 0.0
		var no_brake := WheelInput.game_force(c, 0x1000)
		WheelInput.pull_parts["brake"] = 1.0
		c.lon_acc = 0
		WheelInput.pull_parts["centre"] = 2.0
		var doubled := WheelInput.game_force(c, 0x1000)
		WheelInput.pull_parts["centre"] = 1.0
		var ok5 := no_brake == free and doubled.x == free.x and doubled.y == free.y * 2
		print("%s pull parts: braking's share 0 %s (expected %s), centring x2 %s" % ["ok  " if ok5 else "FAIL", no_brake, free, doubled])
		var ok2 := straight.y == 0 and braking.x == free.x and braking.y < free.y and ok5
		print("%s braking: straight %s (expected strength 0), steered %s, without braking %s" % [
				"ok  " if ok2 else "FAIL", straight, braking, free])
		# past the line (race_state 4): no force left held from the last frame
		c.lon_acc = 0
		WheelInput.set_force(c, 0x1000)
		var before := WheelInput._strength
		var rs := c.race_state
		c.race_state = 4
		WheelInput.set_force(c, 0x1000)
		c.race_state = rs
		var ok3 := before > 0 and WheelInput._strength == 0
		print("%s past the line: strength %d before, %d after (expected 0)" % ["ok  " if ok3 else "FAIL", before, WheelInput._strength])
		if not (ok and ok2 and ok3):
			TestExit.finish(self, 1)
		WheelInput.shutdown()
		print("after shutdown: ", WheelInput.status)
		return TestExit.finish(self)
	return false
