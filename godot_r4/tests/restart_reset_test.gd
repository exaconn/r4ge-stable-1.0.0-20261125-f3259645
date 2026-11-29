## Race.restart (Pause > RETRY, R): nothing of the race before kept. A Grand Prix on HELTER SKELTER driven by the demo
## pilot past frame 0x168 (the rear-view mirror armed and slid in), a best lap and the result page's NEW RECORD flags
## set as by a finish; after restart: no best lap, no record flags, the mirror back above the screen and not armed,
## and still not armed after GO (frame 0xd2), before frame 0x168.
## godot --path godot_r4 -s res://tests/restart_reset_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var fails := 0
var restarted := false


func _initialize() -> void:
	race = Race.new()
	race.course_id = 1
	race.grand_prix = true
	race.demo = true
	root.add_child(race)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _physics_process(_delta: float) -> bool:
	if not restarted and race.frame > 0x168 + 20:
		_check("before: mirror armed (%s) and slid in (y %d)" % [race._mirror_armed, race.mirror_y],
				race._mirror_armed and race.mirror_y > -0x24)
		race.best_lap = 1234
		race.new_lap_record = true
		race.new_total_record = true
		race.restart()
		restarted = true
		_check("best lap reset (%d)" % race.best_lap, race.best_lap == -1)
		_check("record flags reset (lap %s, total %s)" % [race.new_lap_record, race.new_total_record],
				not race.new_lap_record and not race.new_total_record)
		_check("mirror back above (y %d), not armed (%s)" % [race.mirror_y, race._mirror_armed],
				race.mirror_y == -0x24 and not race._mirror_armed)
	elif restarted and race.frame == 0xd2 + 30:
		_check("after GO, before 0x168: mirror not armed (%s, y %d)" % [race._mirror_armed, race.mirror_y],
				not race._mirror_armed and race.mirror_y == -0x24)
		print("FAILS %d" % fails)
		TestExit.finish(self, 1 if fails else 0)
	return false
