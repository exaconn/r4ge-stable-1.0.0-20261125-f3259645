## The AI context of FUN_8004a488 (scratch block _DAT_800ac8f0): the player's speed along the path, the gap from
## the player to the rival being driven, the running order of all the cars, and the shared tables.
## Native (R4AiCore, native/src/r4_ai_core.cpp): the fields (player, players, cars, rivals, line, rubber, overtake_t,
## player_along, gap, near_gap, order [car index, progress, car] leader first, _gp, ghost) and the
## frame (step_cars: the drive of the players, the AI's update, the phases car by car, the contacts). The players'
## cars (FUN_80046260: _DAT_800ac81c, 1 in the Grand Prix, 2 in the VS BATTLE): the first is `player`; the second
## (VsRace) is put at the end of `cars`, after the rivals, so that a rival's index stays its place in `cars`.
class_name RivalAI
extends R4AiCore


static func load_tables() -> void:
	R4.load_tables()


## `ghost`: the DEMONSTRATION (game mode 5, FUN_80038060: the player's car struct cleared): no player car, the 7
## rivals alone; the player stays in `cars` (index 0, its progress far behind: no rubber band) but takes no part in
## the physics or the contacts, nor in the running order (`order`: the 7 rivals, car indices 0..6, as the game's).

## `gp`: Grand Prix (mode 1); false in Extra Trial (mode 6), where FUN_80046260 leaves the weight at gap -1000 at 800
## (0x800a002e) and the rivals' blocking gap and start boost as their record has them.
func setup(course_json: Dictionary, the_player: CarPhysics, template: Array, gp := true) -> void:
	load_tables()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(R4.TABLES))
	var rb := PackedInt32Array(d["rubber"])
	# Grand Prix (FUN_80046260, mode 1): the weight at gap -1000 comes from the difficulty template (+0x26)
	rb[3] = template[19] if gp else 800
	rubber = rb   # (native: set whole)
	overtake_t = PackedInt32Array(d["overtake"])
	line = course_json["ai"]["line"]
	player = the_player
	_gp = gp
	cars = [player]
	players = [player]


## The VS BATTLE's second player (FUN_80038060 case 3), after the rivals.
func add_player(c: CarPhysics) -> void:
	players.append(c)
	cars.append(c)


## Grand Prix field for a course: the setup for GP race `race_idx` and the team's difficulty template.
## `models`: car.json of the 3 rival models; rival n drives model (n - 1) % 3. Extra Trial (setup(..., false)): the
## course's own setup (`et_setup`, R4.BIN 829 + 2 * course) and the template of the race's maker (`difficulty`).
func add_rivals(course_json: Dictionary, course: CoursePath, race_idx: int, difficulty: int, models: Array,
		count := 7, setup_override := {}) -> void:
	var setups: Array = course_json["ai"]["gp_setups"]
	var su: Dictionary = setups[clampi(race_idx, 0, setups.size() - 1)] if _gp else course_json["ai"]["et_setup"]
	if not setup_override.is_empty():
		su = setup_override   # the DEMONSTRATION's (demo_setup)
	for n in range(1, count + 1):
		var r := RivalCar.new()
		# (BenchmarkRace: more than 7 rivals, the setup's 7 records again)
		r.setup_rival(models[(n - 1) % models.size()], course, n, su["rivals"][(n - 1) % su["rivals"].size()],
				su["templates"][difficulty], self, _gp)
		rivals.append(r)
		cars.append(r)
