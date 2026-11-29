## A Grand Prix rival: the same 800-byte car state as the player (block 0x80107348 + 800 * (n - 1)) driven by the AI
## of FUN_8004a488 instead of the pad and FUN_80022b20. The AI steers the direction of travel 0x1d4 towards a point
## on the race setup's racing line (or on a side lane when overtaking / blocking), integrates its own speed 0x240
## with per-gear accelerations from the rival record, and sets the velocity the shared phases integrate. The
## rubber band (FUN_80049870 / FUN_80049540) blends each record with the difficulty template from the gap to the
## player. Fields are named after their offset; in the game they overlay the player's driving fields.
class_name RivalCar
extends CarPhysics

# The rival's fields (the record values copied at init, FUN_80046260, and blended every frame, FUN_80049540; the AI
# state) and its AI's steps (grid_rev, rubber, line_lateral, overtake, target_point, steer_and_throttle, slide,
# integrate_speed, wall_recover, project_position) are native, R4CarCore's (native/src/r4_rival.cpp).

var ai: RivalAI


static func _s32(r: PackedInt32Array, i: int) -> int:
	var v := (r[i] & 0xffff) | (r[i + 1] << 16)
	return v


## FUN_80046260 (+ FUN_8002ece4 / FUN_80037b3c): chassis from the car model, grid slot n - 1, record values.
func setup_rival(car_json: Dictionary, course: CoursePath, n: int, record: Array, template: Array, ctx: RivalAI,
		gp := true) -> void:
	R4.load_tables()
	path = course
	npath = course.native()
	ai = ctx
	_set_ai(ctx)
	index = n
	car_name = car_json["name"]
	_load_model(car_json)
	rec = PackedInt32Array(record)
	tmpl = PackedInt32Array(template)
	_rev_rng.seed = 0x5245 + n
	flags = n
	mode = 0
	ai_vmax = 0x100
	_init_chassis((n - 1) % path.grid.size())   # (slots 0-6; BenchmarkRace: a longer grid)
	ai_vmax = _s32(rec, 0) << 8
	gear_count = _s32(rec, 2)
	# (native arrays: built here, then set whole; an element set alone would not reach them)
	var ga := PackedInt32Array()
	var sh := PackedInt32Array()
	for k in 6:
		ga.append(rec[4 + k] << 2)
		sh.append(rec[10 + k])
	gear_accel = ga
	shift = sh
	turn_cap = rec[16]
	turn_fall = rec[17]
	ramp_frames = rec[18]
	ramp_t = absi(ramp_frames)
	ramp_gain = rec[19]
	launch_top = _s32(rec, 20)
	can_slide = rec[22]
	block_gap = 0
	hold_t = 0x1e + 0xf * (n - 1)
	project_position()
	line_mode = 10
	lane_cur = lat_norm
	# Grand Prix (mode 1): the template sets the blocking gap and stretches the start boost
	if not gp:
		return
	block_gap = tmpl[18]
	ramp_frames = R4.tsr(ramp_frames * tmpl[22], 10)
	ramp_t = absi(ramp_frames)
