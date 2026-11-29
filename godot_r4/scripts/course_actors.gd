## Course actors (course child 007, tools/godot_actors.py): the scripted objects of a course, animated airplanes,
## helicopter, seagulls, start / goal banners, lap boards and the blinking / chase lights. Ported from
## FUN_800720f0 (activation by game mode, lap and the camera's path segment), FUN_800738c4 (keyframe clock and
## flip-books), FUN_80072644 (keyframe interpolation) and FUN_80074ad8 (rendering by kind and behaviour), in the
## game's integer arithmetic at 30 Hz, with the actor sounds of FUN_80074ad8 (read by RaceAudio) and the fireworks
## of render kind 5 (Fireworks), the effect styles of record [3] (ActorEffects) and the hidden runner of behaviour
## 13 (HEAVEN AND HELL, Grand Prix; the game wants a button sequence during the countdown, here F3: Race.secret).
class_name CourseActors
extends Node3D

## Actor state (the 44-B records at _DAT_8010ede4).
class Actor:
	var timer := 0                  # +0x00, frames
	var anim := 0                   # +0x04, flip-book: 100 + frame (15-34 loop), 200 + frame (0-44, rests at 0)
	var board := 0                  # +0x08, lap board row (behaviour 10)
	var pos := Vector3i()           # +0x0c, render units
	var rot := Vector3i()           # +0x1c, rx, ry, rz
	var active := 0                 # +0x24: 1 shown, 0 off, -1 one-shot done
	var key := 0                    # +0x28, keyframe offset
	var node: Node3D
	var parts := {}                 # name -> MeshInstance3D
	var models := {}                # part -> ArrayMesh with this instance's lit materials


var recs: Array = []
var keys: Array = []
var objects: Array = []
var model_files: Array = []
var colour_tables: Array = []
var lap_counts: Array = []
var lap_frames: Array = []
var model_lights: Array = []
var light_dirs: Array[Vector3i] = []
var light_ambient := Vector3.ZERO
var course_index := 0
var actors: Array[Actor] = []
var seg := 0                        # FUN_80026954 of the camera position
var fireworks: Fireworks            # render kind 5 (course 8)
var effects: ActorEffects           # effect styles of record [3]
var path: CoursePath
# behaviour 13 (FUN_800738c4): the runner's three path segments, speed, place between them (/128) and heading
var runner_seg := PackedInt32Array([0x37, 0x36, 0x35])   # _DAT_8010e8d8 / dc / e0
var runner_speed := 0x20                                  # _DAT_8010e8e4
var runner_frac := 0                                      # DAT_800a4248
var runner_yaw := 0                                       # _DAT_8010e8e8

# Sound requests of the actors (FUN_80074ad8), played by RaceAudio:
#  - the looped actor voice (SPU voice 6, FUN_80051b00 -> FUN_80051be8): VAB slot 1 (0748) program, pitch
#    (note << 7 | fine), volume 0..127 (centre pan); kept as last set, like the game, until the race restarts
var loop_prog := 0                  # _DAT_800f696c
var loop_pitch := 0                 # _DAT_800f6964
var loop_vol := 0                   # _DAT_800f6960 / 6962 before the pan curve
var loop_key := 0                   # bumped when the voice must be keyed on again (program change, after a stop)
#  - the ambience (voices 8 / 9, FUN_80051840 -> FUN_8005185c): VAB slot 0 (0746) program 5, left / right volume
var ambient := Vector2i.ZERO        # _DAT_800f6924 / 6928 (channel 0; channel 1 is the mirror pass)
#  - one-shot effects (FUN_8004f520): [id, volume]
var sfx: Array = []
var _prev_cam := Vector3i()         # _DAT_8010e9f8: camera at the previous rotor update (doppler)
var _prev_dist := 0                 # _DAT_8010e970

var _dir := ""
var _tex_dir := ""
## Texels cleared from a page (not in the game): SHOOTING HOOPS' Galaga screen is backed by a quad of the whole
## picture (192 x 128, CLUT 0x16e9) whose lines 90-119 hold the other sprites' CLUTs and the overlaid words (one
## CLUT each); seen through this CLUT they were noise at the bottom left of the screen. The fighters left (lines
## 120-127) stay.
const TEX_MASKS := {"tp000a_cl16e9": [Rect2i(0, 90, 192, 30)]}
var _meshes := {}                   # object index -> ArrayMesh (plain objects)
var _models := {}                   # bank model -> [ArrayMesh, [ShaderMaterial]]
var _world := {}                    # actor index -> MeshInstance3D of a world-space kind (2/3/4)
var _anim_mats: Array[ShaderMaterial] = []
var _debug := OS.get_cmdline_user_args().has("--actordebug")

## Largest move of an actor in one 30 Hz frame that is still interpolated (m); the airplanes do about 3.
const JUMP := 20.0

static var _glow_shader: Shader
static var _car_shader: Shader


func build(dir: String, course_id: int, course_json: Dictionary) -> void:
	name = "Actors"
	_dir = dir
	_tex_dir = dir + "course_%04d_tex/" % course_id
	course_index = (course_id - 1) / 2
	var f := dir + "course_%04d_actors.json" % course_id
	if not FileAccess.file_exists(f) or OS.get_cmdline_user_args().has("--noactors"):
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f))
	recs = d["actors"]
	keys = d["keys"]
	objects = d["objects"]
	model_files = d["models"]
	colour_tables = d["colour_tables"]
	lap_counts = d["lap_frames"]["counts"]
	lap_frames = d["lap_frames"]["frames"]
	model_lights = d["model_lights"]
	effects = ActorEffects.new()
	effects.setup(course_index, d.get("contrail_colours", []))
	add_child(effects)
	if d.has("fireworks"):
		fireworks = Fireworks.new()
		fireworks.setup(d["fireworks"])
		add_child(fireworks)
	# bank models (kind 1) are lit by light preset 0 (child 005, _DAT_800f4f40) with the course's own colour table;
	# courses 2, 3 and 7 flip the light directions upwards
	var p0: Dictionary = course_json["car_lighting"]["presets"][0]
	for k in 3:
		var v: Array = p0["dirs"][k]
		light_dirs.append(Vector3i(int(v[0]), -int(v[1]) if course_index in [2, 3, 7] else int(v[1]), int(v[2])))
	var a: Array = p0["ambient"]
	light_ambient = Vector3(int(a[0]) << 4, int(a[1]) << 4, int(a[2]) << 4) / 4096.0
	if _glow_shader == null:
		_glow_shader = load("res://shaders/ps1_glow.gdshader")
		# the car shader with the back faces culled: the bank models' renderers (0x8005f7e8 .. 0x8005fdc8) keep a
		# polygon when its NCLIP is > 0, like the course; the zeppelins' and planes' fins are pairs of quads back to
		# back, both drawn (cull_disabled, the cars') they fought over the depth buffer, flickering
		var sh := Shader.new()
		sh.code = (load("res://shaders/ps1_car.gdshader") as Shader).code.replace("cull_disabled", "cull_back") \
				.replace("#include \"", "#include \"res://shaders/")
		_car_shader = sh
	for i in recs.size():
		var ac := Actor.new()
		ac.node = Node3D.new()
		ac.node.name = "actor_%02d" % i
		ac.node.visible = false
		add_child(ac.node)
		actors.append(ac)
	reset()


## Every actor's meshes, nodes and materials built at the course's loading, hidden (not in the game): built when the
## actor first showed, they took up to 41 ms of a frame (the helicopter's lit models and their own materials): a
## stutter as a plane or a helicopter came into play. The flip-books' frames and the lap boards' too.
func prepare() -> void:
	for i in recs.size():
		var ac := actors[i]
		var r: Array = recs[i]
		_draw_actor(i, ac, r, false)
		ac.node.visible = false
		if _world.has(i):
			(_world[i] as Node3D).visible = false
		if int(r[1]) % 10 != 0:
			continue
		var idx := int(r[0])
		var frames := {}
		for k in range(int(r[9]), int(r[9]) + int(r[10])):
			if k >= 0 and k < keys.size():
				var book := int(keys[k][2]) / 10
				if book == 4:
					for f in range(15, 35):
						frames[f] = true
				elif book == 5:
					for f in 45:
						frames[f] = true
		if int(r[2]) == 10:
			for f in lap_frames:
				frames[int(f)] = true
		for f: int in frames:
			if idx + f >= 0 and idx + f < objects.size():
				_object_mesh(idx + f)


## Race start: FUN_80077ff4 clears the state records.
func reset() -> void:
	seg = 0
	for ac in actors:
		ac.timer = 0
		ac.anim = 0
		ac.board = 0
		ac.pos = Vector3i()
		ac.rot = Vector3i()
		ac.active = 0
		ac.key = 0
		ac.node.visible = false
	loop_prog = 0
	loop_pitch = 0
	loop_vol = 0
	ambient = Vector2i.ZERO
	sfx.clear()
	_prev_cam = Vector3i()
	_prev_dist = 0
	if fireworks:
		fireworks.reset()
	if effects:
		effects.reset()
	runner_seg = PackedInt32Array([0x37, 0x36, 0x35])
	runner_speed = 0x20
	runner_frac = 0
	runner_yaw = 0


# --- FUN_800720f0: activation ---------------------------------------------------------------------------------

func _activate(race: Race) -> void:
	# _DAT_800ac35a: the player's lap counter, 0 on the grid, 1 once over the start line (like Race.lap; the records'
	# lap field [6] counts from 1: e.g. WONDERHILL's helicopter on lap 2 of a 2-lap Grand Prix)
	var lap0 := race.lap
	var dist := race.car.progress() if race.state >= 2 else 0   # _DAT_800ac234
	var lap_len := race.path.lap_length                   # _DAT_800f3068
	for i in recs.size():
		var r: Array = recs[i]
		var ac := actors[i]
		var lapf := int(r[6])
		if lapf >= 0 and lapf != lap0:
			if int(r[4]) > 0:
				ac.active = 0
			continue
		var mask := int(r[11])
		if mask != 0x3f and not (mask & (1 if race.grand_prix else 4)):
			continue
		var from := int(r[7])
		var to := int(r[8])
		if int(r[1]) == 10 and int(r[2]) == 0 and int(r[4]) == 1 and lapf == -1:
			# static scenery (kind 10, no keyframes: SHOOTING HOOPS' two towers, a building of PHANTOMILE): the
			# game shows it only while the camera is outside its segment window, its own draw-order fix with no
			# depth buffer, and it popped up in front of the player (the towers at 22 segments before the line);
			# here always on (not in the game)
			ac.active = 1
			continue
		if int(r[4]) < 1:
			if int(r[5]) > 0 and ac.active == 0 and from == seg:
				ac.active = 1
			_goal_check(r, ac, dist, lap_len, race.laps())
		elif lapf != -3:
			var inside := (from < seg and seg <= to) if from < to else (from < seg or seg < to)
			if inside and lapf != -2:
				ac.active = 0
				continue
			ac.active = 1
			_goal_check(r, ac, dist, lap_len, race.laps())
		else:
			if (lap0 < 6 and dist <= lap_len * 4 + (lap_len * 0x3b >> 6)) or (from < seg and seg <= to):
				ac.active = 0
				ac.board = 0
			else:
				ac.active = 1


## Object 1 (the goal banner) only shows from 29/32 of the last lap.
func _goal_check(r: Array, ac: Actor, dist: int, lap_len: int, laps: int) -> void:
	if int(r[0]) == 1 and int(r[1]) % 10 == 0 and dist < (laps - 1) * lap_len + (lap_len * 0x1d >> 5):
		ac.active = 0


# --- FUN_800738c4: clock, keyframes, flip-books -----------------------------------------------------------------

## One 30 Hz frame, after the cars moved and the camera followed.
func step(race: Race) -> void:
	if recs.is_empty():
		return
	var cp := race.cam.pos
	if not race._look_at.is_empty():
		# --lookat: the segment of the fixed eye (geometry + 0x8000, like render units >> 2)
		var e: Vector3 = race._look_at[1] / R4.UNIT
		cp = Vector3i(int(e.x) + 0x8000 << 2, int(-e.y) << 2, int(-e.z) + 0x8000 << 2)
	path = race.path
	seg = race.path.locate(cp.x >> 2, cp.z >> 2)   # FUN_80026954 of the camera, every frame
	_activate(race)
	for i in recs.size():
		var ac := actors[i]
		if ac.active != 1:
			continue
		var r: Array = recs[i]
		if int(r[2]) == 10 and ac.board == 0:
			ac.board = 0xb
			if race.grand_prix:
				if course_index == 7:
					if race.lap > 0:
						ac.board = race.lap + 10
				elif race.lap >= 1 and not (course_index == 6 and race.lap < 2):
					ac.board = 0xc if race.race_pos == 1 else (0xb if race.race_pos <= 3 else 0xd)
		if int(r[1]) == 5:
			_firework_update(r, ac, cp)
			continue
		var r9 := int(r[9])
		var k := r9 + ac.key
		if k < keys.size() and ac.timer == int(keys[k][0]) * 6 and k < int(r[10]) + r9:
			ac.key += 1
			if ac.timer == int(r[4]) * 6:
				ac.timer = 0
				ac.key = 1
				k = r9
			k += 1
			if k < keys.size():
				var f := int(keys[k][2]) / 10
				if f == 1:
					ac.anim = ac.anim % 100 + 300
				elif f == 0:
					ac.anim = ac.anim % 100
				elif f == 4:
					ac.anim = ac.anim % 100 + 100
				elif f == 5:
					ac.anim = ac.anim % 100 + 200
		if k <= 0 or k >= keys.size():
			ac.active = 0
			continue
		var kk: Array = keys[k]
		if int(r[4]) == 1:
			ac.pos = Vector3i(int(kk[3]), int(kk[4]), int(kk[5]))
			ac.rot = Vector3i(int(kk[6]), int(kk[7]), int(kk[8]))
			continue
		if ac.anim / 100 == 1:
			ac.anim = 0x73 if ac.anim == 0x86 else ac.anim + 1
		elif ac.anim / 100 == 2 and ac.anim != 200:
			ac.anim = 200 if ac.anim == 0xf4 else ac.anim + 1
		ac.timer += 1
		var kp: Array = keys[k - 1]
		var dur := (int(kk[0]) - int(kp[0])) * 6
		var t := ac.timer - int(kp[0]) * 6
		if dur == 0:
			ac.active = 0
			continue
		var p3 := 1
		var p4 := 1
		var p5 := t
		var p6 := dur
		var p7 := t
		var p8 := dur
		match int(kk[2]) % 10:
			1, 4:
				pass
			2, 5:
				p3 = -1
				p4 = 0
				p5 = dur - t
				p7 = p5
			3:
				var h := dur / 2
				p6 = h
				p8 = h
				if t < h:
					p3 = 2
				else:
					p3 = -2
					p4 = 0
					p5 = h * 2 - t
					p7 = p5
			_:
				p7 = 1
				p8 = 1
		_interpolate(i, k, p3, p4, p5, p6, p7, p8)
		if int(r[3]) != 0 and int(keys[k][2]) / 10 == 1:
			effects.record(int(r[3]), ac)
		if int(r[2]) == 13:
			_runner(ac, race)
		if int(r[5]) > 0 and ac.timer == int(r[5]) * 6:
			ac.active = -1
	_sounds(cp)
	_firework_draw()
	if _debug and race.frame % 30 == 0:
		var on := []
		for i in recs.size():
			if actors[i].active == 1:
				var g := R4.render_to_godot(actors[i].pos.x, actors[i].pos.y, actors[i].pos.z)
				on.append("%d@%d,%d,%d" % [i, g.x, g.y, g.z])
		print("frame %d seg %d lap %d cam %s actors %s sound loop %d/%d amb %d" % [race.frame, seg, race.lap,
				race.camera.global_position, on, loop_prog, loop_vol, ambient.x + ambient.y])


## FUN_800738c4, render kind 5: (re)start the burst rec[0] at a random place of the box key rec[9] + [0, key
## rec[9] + 1) with a random colour script (board = script + 1); bursts 1.. restart at random (1 / (8 n + 20) per
## frame), burst 0 at once. At frame 60, about when it bursts, the delay of its sound from the distance (anim).
func _firework_update(r: Array, ac: Actor, cam: Vector3i) -> void:
	if fireworks == null:
		return
	var n := int(r[0])
	if ac.board == 0 or ac.timer > 0xd0:
		if n > 0 and _rand() % (n * 8 + 20) != 0:
			ac.board = 0
			return
		var k0: Array = keys[int(r[9])]
		var k1: Array = keys[int(r[9]) + 1]
		var x := int(k0[3]) + _rand() % int(k1[3])
		var y := int(k0[4]) + _rand() % int(k1[4])
		var z := int(k0[5]) + _rand() % int(k1[5])
		ac.pos = Vector3i(x, y, z)
		var s := _rand()
		ac.board = s % 6 + 1
		fireworks.start(n, ac.pos, s % 6)
		ac.timer = 0
	elif ac.timer == 0x3c:
		var dx := (ac.pos.x - cam.x) >> 10
		var dz := (ac.pos.z - cam.z) >> 10
		ac.anim = (int(sqrt(float(dx * dx + dz * dz >> 8)) * 64.0) >> 4) - 0x46
	ac.timer += 1


## FUN_80074ad8, render kind 5: the bursts of the shown actors move and draw; the bang (effect 0x27) when the timer
## reaches the delay set at frame 60.
func _firework_draw() -> void:
	if fireworks == null:
		return
	for b in fireworks.bursts:
		b.drawn = false
	for i in recs.size():
		var ac := actors[i]
		if ac.active != 1 or int(recs[i][1]) % 10 != 5 or ac.board == 0:
			continue
		if ac.anim + 100 == ac.timer:
			sfx.append([0x27, 0x7f])
		fireworks.tick(int(recs[i][0]))
	fireworks.rebuild()


## Behaviour 13: during the countdown the runner waits on segment 0x36 and stays only if the sequence was entered
## (board 4: F3 here); racing, it runs along the course from there, its key animation added on top, 250 units above
## the road, speeding up on straights (to 0x2c / 128 segment per frame) and slowing in turns.
func _runner(ac: Actor, race: Race) -> void:
	if race.state == 1:
		ac.board = 4 if race.secret else 0
		runner_seg = PackedInt32Array([0x37, 0x36, 0x35])
		runner_speed = 0x20
		if race.frame == 0xd2 and ac.board != 4:
			ac.active = -1
		return
	runner_frac += runner_speed
	if runner_frac > 0x7f:
		runner_frac -= 0x80
		for j in 3:
			runner_seg[j] = path.idx(runner_seg[j] - 1)
	var a := runner_seg[0]
	var b := runner_seg[1]
	var c := runner_seg[2]
	var p := Vector3i(((path.x[b] - path.x[a]) * runner_frac >> 5) + path.x[a] * 4,
			((path.h[8][b] - path.h[8][a]) * runner_frac >> 7) + path.h[8][a],
			((path.z[b] - path.z[a]) * runner_frac >> 5) + path.z[a] * 4)
	var d := Vector3i(((path.x[c] - path.x[b]) * runner_frac >> 5) + path.x[b] * 4 - p.x,
			((path.h[8][c] - path.h[8][b]) * runner_frac >> 7) + path.h[8][b] - p.y,
			((path.z[c] - path.z[b]) * runner_frac >> 5) + path.z[b] * 4 - p.z)
	ac.pos += Vector3i(p.x, p.y - 0xfa, p.z)
	var yaw := 0x400 - R4.atan2_(d.x, d.z)
	if yaw == runner_yaw:
		runner_speed += 1 if runner_speed < 0x2c else 0
	elif yaw >> 4 == runner_yaw >> 4:
		if runner_speed <= 0x25:
			runner_speed += 1
		elif runner_speed > 0x26:
			runner_speed -= 1
	else:
		runner_speed -= 0 if runner_speed < 0x22 else 1
	runner_yaw = yaw
	ac.rot = Vector3i(0x400 - R4.atan2_(d.y, R4.isqrt(d.x * d.x + d.z * d.z)), yaw, 0)


## rand() of the PS1 library: 0..0x7fff.
static func _rand() -> int:
	return randi() & 0x7fff


static func _i32(v: int) -> int:
	return ((v + 0x80000000) & 0xffffffff) - 0x80000000


## FUN_80072644: keyframe k-1 -> k at time p5 of p6 frames. Position: ((d / p3) * (100 - ease) / 100) * p5 * p7
## / p6 / p8 from key k - p4 (ease-in, ease-out, in-out or linear by the target key's mode), with the ease % as a
## linear share for modes 4 / 5; mode 8 keys blend the velocities of the two segments over 10 frames each side of
## the key (integrated). Rotation always by the formula.
func _interpolate(i: int, k: int, p3: int, p4: int, p5: int, p6: int, p7: int, p8: int) -> void:
	var ac := actors[i]
	var r: Array = recs[i]
	var kk: Array = keys[k]
	var kp: Array = keys[k - 1]
	var ease_pc := int(kk[1])
	var smooth := false
	var it := int(kk[2])
	if it - (it / 10) * 10 == 8 and k + 1 < int(r[10]) + int(r[9]) and k + 1 < keys.size():
		var kn: Array = keys[k + 1]
		if int(kk[0]) * 6 < ac.timer + 10:
			var dn := (int(kn[0]) - int(kk[0])) * 6
			var j := ac.timer - (int(kk[0]) * 6 - 10)
			var a := 20 - j
			if dn != 0 and p6 != 0:
				for ax in 3:
					var vp := (int(kk[3 + ax]) - int(kp[3 + ax])) / p6
					var vn := (int(kn[3 + ax]) - int(kk[3 + ax])) / dn
					ac.pos[ax] += ((vp * a >> 1) + (vn * j >> 1)) / 10
				smooth = true
	if not smooth and k - 1 >= int(r[9]) and k >= 2:
		var ip := int(kp[2])
		var kq: Array = keys[k - 2]
		if ip - (ip / 10) * 10 == 8 and not (int(kp[0]) * 6 < ac.timer - 10):
			var dq := (int(kp[0]) - int(kq[0])) * 6
			if dq != 0 and p6 != 0:
				for ax in 3:
					var vc := (int(kk[3 + ax]) - int(kp[3 + ax])) / p6
					var vq := (int(kp[3 + ax]) - int(kq[3 + ax])) / dq
					ac.pos[ax] += ((vc * (p5 + 9) >> 1) + (vq * (11 - p5) >> 1)) / 10
				smooth = true
	var base: Array = keys[k - p4]
	if not smooth:
		for ax in 3:
			var d := int(kk[3 + ax]) - int(kp[3 + ax])
			var v := _i32(_i32(((d / p3) * (100 - ease_pc)) / 100 * p5) * p7)
			ac.pos[ax] = _i32(int(base[3 + ax]) + v / p6 / p8)
	for ax in 3:
		var d := int(kk[6 + ax]) - int(kp[6 + ax])
		var v := _i32(_i32(((d / p3) * (100 - ease_pc)) / 100 * p5) * p7)
		ac.rot[ax] = R4.s16(int(base[6 + ax]) + R4.s16(v / p6 / p8))
	var m := it % 10
	if ease_pc != 0 and (m == 4 or m == 5):
		for ax in 3:
			var d := int(kk[3 + ax]) - int(kp[3 + ax])
			ac.pos[ax] += ((d / p3) * p5 / p6) * ease_pc / 100
			var dr := int(kk[6 + ax]) - int(kp[6 + ax])
			ac.rot[ax] = R4.s16(ac.rot[ax] + R4.s16(((dr / p3) * p5 / p6) * ease_pc / 100))


# --- FUN_80074ad8: sounds --------------------------------------------------------------------------------------

## The sound part of the renderer's behaviour switch, for the shown actors. `cam`: camera position (render units).
## Distances are SquareRoot12 of the squared offsets >> 4 (render units / 16, 8 cm).
func _sounds(cam: Vector3i) -> void:
	for i in recs.size():
		var ac := actors[i]
		if ac.active != 1:
			continue
		var r: Array = recs[i]
		var beh := int(r[2])
		var d := 0
		if beh in [1, 6, 8, 9]:
			var o := (ac.pos - cam) / 16
			d = int(sqrt(float((o.x * o.x + o.y * o.y + o.z * o.z) >> 12)) * 64.0)
		match beh:
			1:
				# rotor: program 5, louder within 176 m, pitch raised while the camera closes in
				var vol := 0 if d > 0x898 else (0x898 - d) / 0x14
				var dc := cam - _prev_cam
				var sp := int(sqrt(float((dc.x * dc.x + dc.y * dc.y + dc.z * dc.z) >> 10)) * 64.0) >> 2
				if d < _prev_dist:
					sp = -sp
				if sp >= -799 and sp < 800:
					_loop(5, ((0x4c8 - sp / 3) * 0x1e00) / 0x4c8, vol)
				_prev_cam = cam
				_prev_dist = d
			6, 9:
				# airplane engines: program 6, keyed once the actor comes near (state +8: 0 idle, 1 on, 2 done),
				# stopped for good when it gets far
				var far := 0xdb6 if beh == 6 else 0x119e
				var vol := (far - d) / 0xd
				var quiet := vol < (0x74 if beh == 6 else 0x22)
				if d > far:
					_loop(6, 0x1e00, 0)
					vol = 0
					if ac.board == 1:
						ac.board = 2
					quiet = true
				if (not quiet and ac.board == 0) or ac.board == 1:
					ac.board = 1
					_loop(6, 0x1e00, vol)
			8:
				# fly-by: one-shot 0x26 within 134 m
				if (0xc80 - d) / 0x19 > 0x3c and ac.board == 0:
					ac.board = 1
					sfx.append([0x26, 0x7f])
			11, 12:
				# ambience zone between the x of two keys (behaviour 11: keys + 2 on courses 3 / 4 west of
				# x 0x21ef8), full volume inside, faded over 54 m outside
				var k := int(r[9]) + (2 if beh == 11 and course_index in [2, 3] and cam.x < 0x21ef8 else 0)
				if k + 1 >= keys.size():
					continue
				var d0 := cam.x - int(keys[k][3])
				var d1 := cam.x - int(keys[k + 1][3])
				var vol := 0x6c
				if d0 >= 1:
					vol = (0x2a30 - d0) / 100
				elif d1 < 0:
					vol = (d1 + 0x2a30) / 100
				vol = maxi(vol, 0)
				# (the game pans behaviour 11 by the zone's bearing; both channels summed here)
				ambient = Vector2i(vol * 0x40 * 0x200 >> 16, vol * 0x40 * 0x200 >> 16)
			15:
				ambient = Vector2i.ZERO


## FUN_80051b00: the looped actor voice; a new program re-keys it, volume 0 stops it.
func _loop(prog: int, pitch: int, vol: int) -> void:
	if prog != loop_prog:
		loop_prog = prog
		loop_key += 1
	if vol == 0 and loop_vol != 0:
		loop_key += 1
	loop_pitch = pitch
	loop_vol = vol


# --- FUN_80074ad8: rendering ----------------------------------------------------------------------------------

## Object matrix of FUN_80077d20: RotZ(-rz) * RotX(-rx) * RotY(-ry) (world <- object).
static func _matrix(rot: Vector3i) -> PackedInt32Array:
	return R4.mul(R4.rot_z(-rot.z), R4.mul(R4.rot_x(-rot.x), R4.rot_y(-rot.y)))


func update_visuals(race: Race) -> void:
	if recs.is_empty():
		return
	for sm in _anim_mats:
		sm.set_shader_parameter("anim_frame", race.frame)
	for i in recs.size():
		var ac := actors[i]
		var r: Array = recs[i]
		var on := ac.active == 1 and not _to_sentinel(i)
		var was_on := ac.node.visible
		ac.node.visible = on
		if _world.has(i):
			(_world[i] as Node3D).visible = on
		if not on:
			continue
		_draw_actor(i, ac, r, was_on)
	effects.draw(self, race.cam.pos, false)


## One actor drawn as it is now (update_visuals; prepare: every part built ahead).
func _draw_actor(i: int, ac: Actor, r: Array, was_on: bool) -> void:
	var kind := int(r[1]) % 10
	var beh := int(r[2])
	var m := _matrix(ac.rot)
	var origin := R4.render_to_godot(ac.pos.x, ac.pos.y, ac.pos.z)
	var jump := not was_on or ac.node.global_position.distance_to(origin) > JUMP
	ac.node.global_transform = Transform3D(R4.basis_from(m) * Basis.from_scale(Vector3.ONE * R4.UNIT), origin)
	if jump:
		# shown again, or a loop restarting at its first key: no physics interpolation from the old place,
		# which would sweep the model across the scenery (and through the camera) for a frame
		ac.node.reset_physics_interpolation()
	var shown := {}
	match kind:
		0:
			var idx := int(r[0])
			if ac.board / 10 == 1:
				var row := ac.board + (course_index % 4) * 3 - 0xb
				if row >= 0 and row < lap_counts.size():
					var n := maxi(int(lap_counts[row]), 1)
					idx += int(lap_frames[row * 12 + (ac.timer / 6) % n])
				_show(ac, "main", _object_mesh(idx), Transform3D.IDENTITY, shown)
				_hide_rest(ac, shown)
				return
			if ac.anim / 100 in [1, 2]:
				idx += ac.anim % 100
			_show(ac, "main", _object_mesh(idx), Transform3D.IDENTITY, shown)
		1:
			_show_model(ac, "main", int(r[0]), m, Transform3D.IDENTITY, shown)
		2, 3, 4:
			_world_kind(i, kind, r)
			_hide_rest(ac, shown)
			return
		5:
			_hide_rest(ac, shown)
			return
	match beh:
		1, 14:
			# rotor: bank model 1 spun by timer x 0x188 about the actor's own axes
			var rr := Vector3i(ac.rot.x, (ac.timer * 0x188) % 0x1000, ac.rot.z)
			var mr := _matrix(rr)
			var local := Transform3D(R4.basis_from(R4.mul(_transpose(m), mr)), Vector3.ZERO)
			_show_model(ac, "rotor", 1, mr, local, shown)
		2, 3:
			var mo := _matrix(Vector3i(0, 0x400 if beh == 2 else 0, 0))
			_show(ac, "obj2", _object_mesh(2), Transform3D(R4.basis_from(R4.mul(_transpose(m), mo)), Vector3.ZERO), shown)
		4, 7:
			var inv := Transform3D(R4.basis_from(_transpose(m)), Vector3.ZERO)
			var first := 2 if beh == 4 else 0x2f
			for j in 4:
				_show(ac, "obj%d" % (first + j), _object_mesh(first + j), inv, shown)
		5, 6:
			_show(ac, "lights1", _sprite_mesh(int(r[0]) + 1, 1.0, 2, true), Transform3D.IDENTITY, shown)
			_show(ac, "lights2", _sprite_mesh(int(r[0]) + 2, 1.0, 2, false), Transform3D.IDENTITY, shown)
	_hide_rest(ac, shown)


## Blinking actors (start / goal banners) hide by moving to a sentinel key at raw (0, 131000, 0), far below the
## course corner; the game's 6-frame slide there sweeps the object across the scenery, so it is not drawn while its
## current keyframe segment starts or ends on such a key.
func _to_sentinel(i: int) -> bool:
	var r: Array = recs[i]
	if int(r[4]) == 1:
		return false
	var k := int(r[9]) + actors[i].key
	for kk in [k - 1, k]:
		if kk >= 0 and kk < keys.size():
			var key: Array = keys[kk]
			if int(key[3]) == 0 and int(key[5]) == 0 and absi(int(key[4])) > 0x10000:
				return true
	return false


static func _transpose(m: PackedInt32Array) -> PackedInt32Array:
	return PackedInt32Array([m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8]])


func _show(ac: Actor, part: String, mesh: Mesh, local: Transform3D, shown: Dictionary) -> void:
	shown[part] = true
	if mesh == null:
		return
	var mi: MeshInstance3D = ac.parts.get(part)
	if mi == null:
		mi = MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ac.node.add_child(mi)
		ac.parts[part] = mi
	if mi.mesh != mesh:
		mi.mesh = mesh
	mi.transform = local
	mi.visible = true


func _hide_rest(ac: Actor, shown: Dictionary) -> void:
	for p in ac.parts:
		if not shown.has(p):
			(ac.parts[p] as Node3D).visible = false


# --- meshes ---------------------------------------------------------------------------------------------------

func _object_mesh(idx: int) -> ArrayMesh:
	if idx < 0 or idx >= objects.size():
		return null
	if not _meshes.has(idx):
		_meshes[idx] = _build_object(objects[idx], false)
	return _meshes[idx]


func _add_vertex(st: Dictionary, v: Vector3, uv: Vector2, c: Color, custom := Vector4.ZERO) -> void:
	st["pos"].append(v)
	st["uv"].append(uv)
	st["col"].append(c)
	st["custom"].append_array([custom.x, custom.y, custom.z, custom.w])


func _surface(surfs: Dictionary, key: String) -> Dictionary:
	if not surfs.has(key):
		surfs[key] = {"pos": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(),
				"custom": PackedFloat32Array()}
	return surfs[key]


static func _gv(v: Array) -> Vector3:
	return Vector3(int(v[0]), -int(v[1]), -int(v[2]))


## Polygons of a child-003 object in its own space (geometry units, Godot axes). Quads (v0, v1, v3, v2) like the
## course; type 7 glows go to an additive surface. `anim` > 0: per-polygon chase-light phase in CUSTOM0.w.
func _build_object(o: Dictionary, with_phase: bool) -> ArrayMesh:
	var verts: Array = o["v"]
	var surfs := {}
	for p: Dictionary in o["polys"]:
		var t := int(p["t"])
		var vi: Array = p["v"]
		if t == 7:
			var gs := _surface(surfs, "@glow")
			var cs: Array = p["cs"]
			for j in 3:
				var cc: Array = cs[j]
				_add_vertex(gs, _gv(verts[int(vi[j])]), Vector2.ZERO, Color8(int(cc[0]), int(cc[1]), int(cc[2]), 0))
			continue
		var key: String = p.get("m", null) if p.get("m", null) != null else "flat"
		var s := _surface(surfs, key)
		var c: Array = p["c"]
		var col := Color8(int(c[0]), int(c[1]), int(c[2]), int(p.get("bias", 0)) & 0xff)
		var uvs: Array = p.get("uv", [[0, 0], [0, 0], [0, 0], [0, 0]])
		var order := [0, 1, 3, 0, 3, 2] if int(vi[2]) != int(vi[3]) else [0, 1, 2]
		var ph := Vector4(0, 0, 0, int(p.get("phase", 0))) if with_phase else Vector4.ZERO
		for j in order:
			_add_vertex(s, _gv(verts[int(vi[j])]), Vector2(int(uvs[j][0]), int(uvs[j][1])) / 256.0, col, ph)
	return _commit(surfs, with_phase, 0)


## Sprite quads (32-B records with a centre, 0x8001a524 / 0x8001afb0): VERTEX = centre x `c_scale`, CUSTOM0 = the
## local corner offset x `scale` in view space (PS1 view axes -> Godot, metres), phase in CUSTOM0.w. 0x8001a524
## (kind 3) projects the centre through a rotation of 0x4000 on the diagonal: x 4 (c_scale 4; the runway lights of
## EDGE OF THE EARTH / BRIGHTEST NITE, taken as is, stood by the course's origin, out of sight).
func _sprite_mesh(idx: int, k_scale: float, table: int, blink: bool, c_scale := 1.0) -> ArrayMesh:
	var key := "s%d_%d_%d_%d" % [idx, table, int(blink), int(c_scale)]
	if _meshes.has(key):
		return _meshes[key]
	if idx < 0 or idx >= objects.size():
		return null
	var o: Dictionary = objects[idx]
	var verts: Array = o["v"]
	var surfs := {}
	for p: Dictionary in o["polys"]:
		if not p.has("centre") or p.get("m", null) == null:
			continue
		var s := _surface(surfs, p["m"])
		var ce := _gv(p["centre"]) * c_scale
		var col := Color8(128, 128, 128, int(p.get("bias", 0)) & 0xff)
		var vi: Array = p["v"]
		var uvs: Array = p["uv"]
		for j in [0, 1, 3, 0, 3, 2]:
			var lv: Array = verts[int(vi[j])]
			var off := Vector3(int(lv[0]), -int(lv[1]), -int(lv[2])) * k_scale * R4.UNIT
			_add_vertex(s, ce, Vector2(int(uvs[j][0]), int(uvs[j][1])) / 256.0, col,
					Vector4(off.x, off.y, off.z, int(p.get("phase", 0)) if blink else 0))
	var mesh := _commit(surfs, true, 2)
	for si in mesh.get_surface_count():
		var sm := mesh.surface_get_material(si) as ShaderMaterial
		_set_anim(sm, table, blink)
	_meshes[key] = mesh
	return mesh


## Colour tables: 0 = 0x8009e448[(frame - phase + 0x40) & 63] (0x8001a524), 1 = 0x8009e548[(frame + phase) & 63]
## (0x8001a8d4), 2 = 0x8009e648[(frame + phase) & 31] (0x8001afb0, first entry when not blinking).
func _set_anim(sm: ShaderMaterial, table: int, blink: bool) -> void:
	var tab: Array = colour_tables[table]
	var vals := PackedFloat32Array()
	for k in 64:
		vals.append(float(int(tab[k % tab.size()]) & 0xff) / 255.0)
	sm.set_shader_parameter("animated", true)
	sm.set_shader_parameter("anim_tab", vals)
	sm.set_shader_parameter("anim_dir", 1 if blink else 0)
	# table 0 indexes (frame - (phase - 0x40)): the phase enters negated
	sm.set_shader_parameter("anim_phase", -1 if table == 0 else 1)
	sm.set_shader_parameter("anim_add", 0x40 if table == 0 else 0)
	sm.set_shader_parameter("anim_mask", 31 if table == 2 else 63)
	_anim_mats.append(sm)


func _commit(surfs: Dictionary, custom: bool, billboard: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: String in surfs:
		var s: Dictionary = surfs[key]
		if (s["pos"] as PackedVector3Array).is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s["pos"]
		arrays[Mesh.ARRAY_TEX_UV] = s["uv"]
		arrays[Mesh.ARRAY_COLOR] = s["col"]
		var fmt := 0
		if custom or billboard:
			arrays[Mesh.ARRAY_CUSTOM0] = s["custom"]
			fmt = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if key != "@glow":
			arrays[Mesh.ARRAY_CUSTOM1] = R4Mesh.uv_rects_of(s["uv"])
			fmt |= R4Mesh.UV_RECT_FORMAT
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
		var sm: ShaderMaterial
		if key == "@glow":
			sm = ShaderMaterial.new()
			sm.shader = _glow_shader
			sm.set_shader_parameter("billboard", billboard != 0)
		else:
			var tex: Texture2D = null
			if key != "flat":
				# (a texture window, "_w" + the E2 word: the page itself, the shader applies the window)
				var f := _tex_dir + key.get_slice("_w", 0) + ".png"
				tex = AssetPath.res(f) if AssetPath.exists(f) else null
				if tex and TEX_MASKS.has(key):
					var img := tex.get_image()
					img.decompress()
					for r: Rect2i in TEX_MASKS[key]:
						img.fill_rect(r, Color(0, 0, 0, 0))
					tex = ImageTexture.create_from_image(img)
			sm = Race._ps1_material(key, tex, false)
			if custom or billboard:
				sm = sm.duplicate() as ShaderMaterial
				sm.set_shader_parameter("billboard", billboard)
		mesh.surface_set_material(mesh.get_surface_count() - 1, sm)
	return mesh


## World-space kinds, one mesh per actor under the course: 2 = glow shape rec[0] at every point of rec[2]
## (0x8001ad98, offsets x 1 in view space), 3 = sprites rec[0] (0x8001a524, offsets x 4, table 0), 4 = world quads
## rec[0] (0x8001a8d4, table 1).
func _world_kind(i: int, kind: int, r: Array) -> void:
	if _world.has(i):
		return
	var mesh: ArrayMesh
	if kind == 2:
		mesh = _glow_points(int(r[0]), int(r[2]))
	elif kind == 3:
		mesh = _sprite_mesh(int(r[0]), 4.0, 0, true, 4.0)
	else:
		var idx := int(r[0])
		if idx >= 0 and idx < objects.size():
			mesh = _build_object(objects[idx], true)
			for si in mesh.get_surface_count():
				var sm := mesh.surface_get_material(si) as ShaderMaterial
				if sm.shader != _glow_shader:
					sm = sm.duplicate() as ShaderMaterial
					mesh.surface_set_material(si, sm)
					_set_anim(sm, 1, true)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * R4.UNIT
	if mesh:
		mi.custom_aabb = mesh.get_aabb().grow(2000.0)
	get_parent().add_child(mi)
	_world[i] = mi


func _glow_points(shape: int, pts: int) -> ArrayMesh:
	if shape < 0 or shape >= objects.size() or pts < 0 or pts >= objects.size():
		return null
	var so: Dictionary = objects[shape]
	var sv: Array = so["v"]
	var surfs := {}
	var s := _surface(surfs, "@glow")
	for pt: Array in objects[pts]["points"]:
		var at := _gv(pt)
		for p: Dictionary in so["polys"]:
			if int(p["t"]) != 7:
				continue
			var vi: Array = p["v"]
			var cs: Array = p["cs"]
			for j in 3:
				var lv: Array = sv[int(vi[j])]
				var off := Vector3(int(lv[0]), -int(lv[1]), -int(lv[2])) * R4.UNIT
				var c: Array = cs[j]
				_add_vertex(s, at, Vector2.ZERO, Color8(int(c[0]), int(c[1]), int(c[2]), int(pt[3]) & 0xff),
						Vector4(off.x, off.y, off.z, 0))
	return _commit(surfs, true, 2)


# --- bank models (kind 1, rotor) -------------------------------------------------------------------------------

func _model_mesh(k: int) -> Array:
	if _models.has(k):
		return _models[k]
	if k < 0 or k >= model_files.size():
		return []
	var res := R4Mesh.load_mesh(_dir + model_files[k], true)
	var mesh: ArrayMesh = res[0]
	var names: Array = res[1]
	var mats: Array = []
	for i in names.size():
		var nm: String = names[i]
		var sm := ShaderMaterial.new()
		sm.shader = _car_shader
		sm.set_shader_parameter("specular", false)   # NCDT / NCDS (flag 0 of FUN_8005f3f4)
		if nm.begins_with("flat_"):
			var rgb := nm.substr(5, 6).hex_to_int()
			sm.set_shader_parameter("textured", false)
			sm.set_shader_parameter("base_colour", Vector3(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255) / 255.0)
		else:
			var f := _tex_dir + nm + ".png"
			sm.set_shader_parameter("page", AssetPath.res(f) if AssetPath.exists(f) else null)
			sm.set_shader_parameter("textured", true)
		mesh.surface_set_material(i, sm)
		mats.append(sm)
	_models[k] = [mesh, mats]
	return _models[k]


## Each model instance gets its own materials (the light directions depend on its rotation).
func _show_model(ac: Actor, part: String, k: int, m: PackedInt32Array, local: Transform3D, shown: Dictionary) -> void:
	var mm := _model_mesh(k)
	if mm.is_empty():
		shown[part] = true
		return
	if not ac.models.has(part):
		var copy := (mm[0] as ArrayMesh).duplicate() as ArrayMesh
		for si in copy.get_surface_count():
			copy.surface_set_material(si, (copy.surface_get_material(si) as ShaderMaterial).duplicate())
		ac.models[part] = copy
	var mesh: ArrayMesh = ac.models[part]
	_show(ac, part, mesh, local, shown)
	for si in mesh.get_surface_count():
		_set_model_lights(mesh.surface_get_material(si) as ShaderMaterial, m)


## LLM = L * R (preset 0 directions brought into the model's space), LCM = EXE 0x800a4180 columns, BK = preset 0
## ambient (FUN_80091450): the same GTE lighting as the cars (ps1_car.gdshader).
func _set_model_lights(sm: ShaderMaterial, m: PackedInt32Array) -> void:
	var lm := PackedInt32Array()
	for k in 3:
		lm.append_array([light_dirs[k].x, light_dirs[k].y, light_dirs[k].z])
	var llm := R4.mul(lm, m)
	for k in 3:
		sm.set_shader_parameter("light%d" % k, Vector3(llm[k * 3], -llm[k * 3 + 1], -llm[k * 3 + 2]) / 4096.0)
	var c0: Array = model_lights[0]
	var c1: Array = model_lights[1]
	var c2: Array = model_lights[2]
	# the table holds 8-bit colours like the presets' (course 1: 1.5 x the preset colours), which the car lighting
	# shifts << 4 into the LCM; taken as 4.12 they gave about 0.1 and left the models in the ambient colour (dark)
	sm.set_shader_parameter("lcm", Basis(Vector3(int(c0[0]), int(c0[1]), int(c0[2])) / 256.0,
			Vector3(int(c1[0]), int(c1[1]), int(c1[2])) / 256.0, Vector3(int(c2[0]), int(c2[1]), int(c2[2])) / 256.0))
	sm.set_shader_parameter("bk", light_ambient)

