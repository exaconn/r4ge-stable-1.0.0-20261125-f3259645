## End-of-race replay, as the game does it (FUN_8002a390 / FUN_8002a464): the cars' states saved at the start are
## restored (FUN_8002938c) and the race is simulated again from the recorded pad bytes, the physics being exact
## integer code; here the save is taken when the countdown starts and holds every script variable of the player's
## car, the rivals and the AI, a car's native state in one array (R4CarCore.snapshot) and the AI's native properties
## (R4AiCore; the ones set once at the start left out, NATIVE_SKIP). The camera is the
## TV camera of the course nearest to the player's segment
## (FUN_8004448c mode 2, cameras of race setup child 003 +0xc20, tools/godot_intro.py).
class_name RaceReplay
extends RefCounted

## Race variables saved with the cars.
const RACE_VARS := ["frame", "state", "lap", "lap_times", "best_lap", "lap_start", "race_start", "finish_frame",
		"race_pos"]
const NATIVE_STATE := "__native"
## Native classes whose properties are saved with the script's (a car's: R4CarCore.snapshot), and their read-only ones.
const NATIVE := ["R4CarCore", "R4AiCore"]
## (and those that do not change once the race is set up: copied for nothing, 10 ms at the countdown)
const NATIVE_SKIP := ["order", "line", "rubber", "overtake_t", "npath", "e", "chassis", "rec", "tmpl", "gears"]
## Frames after the finish before the replay starts (the game: 0x5a, then the result screen).
const AFTER_FINISH := 150

var saved: Array = []               # [object, {property: value}]
var pads := PackedInt32Array()      # 4 bytes per frame: steer, throttle, brake, flags
var checks := PackedInt32Array()    # player position per recorded frame (determinism check)
var playing := false
var i := 0                          # replayed frame
var drift_frame := -1               # first frame where the replay left the recorded run
var cameras: Array = []
var cam_index := -1                 # _DAT_800ac854
var cam_frames := 0                 # _DAT_800ac850
var cut := false
var follows := false                # place_camera: the camera on the car (mode 0, FUN_800340ec: _DAT_8010733c = 1)
var _aim := Vector3i()              # _DAT_800ac828: point aimed at, render units

static var _data: Dictionary


func _init(course_index: int) -> void:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/intro/intro.json"))
	cameras = _data["tv_cameras"][course_index]


## Save the race when the countdown starts.
func save(race: Race) -> void:
	saved.clear()
	pads.clear()
	checks.clear()
	for o: Object in _objects(race):
		saved.append([o, _snap(o)])
	var rv := {}
	for k in RACE_VARS:
		rv[k] = _copy(race.get(k))
	# taken in the frame the countdown starts: replayed from the frame before, which steps into it again
	rv["frame"] -= 1
	rv["state"] = 0
	saved.append([race, rv])


func record(c: CarPhysics) -> void:
	if saved.is_empty() or playing:
		return
	pads.append_array([c.in_steer, c.in_thr, c.in_brk, c.in_flags])
	checks.append(c.r_x ^ c.r_z)


## Restore the saved race and play the recording from its first frame.
func start(_race: Race) -> void:
	for e in saved:
		var o: Object = e[0]
		var d: Dictionary = e[1]
		for k: String in d:
			if k == NATIVE_STATE:
				(o as R4CarCore).restore(d[k])
				continue
			var cur = o.get(k)
			if cur is RandomNumberGenerator:
				(cur as RandomNumberGenerator).state = d[k]
			elif cur is Array:
				# in place: an array may be shared between objects; set back too (a native property's getter, as
				# R4CarCore.gears, gives a new array each time)
				(cur as Array).assign(_copy(d[k]))
				o.set(k, cur)
			else:
				o.set(k, _copy(d[k]))
	playing = true
	i = 0
	cam_index = -1
	cam_frames = 0


## The recorded pad bytes of this frame; false at the end of the recording.
func feed(c: CarPhysics) -> bool:
	if i * 4 >= pads.size():
		return false
	c.in_steer = pads[i * 4]
	c.in_thr = pads[i * 4 + 1]
	c.in_brk = pads[i * 4 + 2]
	c.in_flags = pads[i * 4 + 3]
	return true


## After the frame's simulation: compare with the recorded run.
func check(c: CarPhysics) -> void:
	if drift_frame < 0 and i < checks.size() and checks[i] != c.r_x ^ c.r_z:
		drift_frame = i
		push_warning("replay: differs from the race from frame %d" % i)
	i += 1


static func _objects(race: Race) -> Array:
	var out: Array = [race.car]
	if race.ai:
		out.append(race.ai)
		out.append_array(race.ai.rivals)
	return out


## The properties saved of each script's objects (_snap), listed once.
static var _names := {}


static func _snap(o: Object) -> Dictionary:
	var d := {}
	# a car's native state in one array (R4CarCore.snapshot: its fields, gears, corners, generators)
	if o is R4CarCore:
		d[NATIVE_STATE] = (o as R4CarCore).snapshot()
	# the script's variables, and those of its native class (R4CarCore, R4AiCore: the physics' state)
	var key: Variant = o.get_script()
	if not _names.has(key):
		var names: Array[String] = []
		for p in o.get_property_list():
			if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE != 0:
				names.append(p["name"])
		if o.get_class() in NATIVE and not o is R4CarCore:
			for p in ClassDB.class_get_property_list(o.get_class(), true):
				names.append(p["name"])
		_names[key] = names.filter(func(nm: String): return not nm in NATIVE_SKIP)
	for nm: String in _names[key]:
		var v = o.get(nm)
		d[nm] = (v as RandomNumberGenerator).state if v is RandomNumberGenerator else _copy(v)
	return d


## Containers copied, nested ones too (packed arrays are references in Godot 4, like arrays); the objects they hold
## (cars, the course path) are kept as references and restored in place.
static func _copy(v: Variant) -> Variant:
	match typeof(v):
		TYPE_ARRAY:
			var a: Array = (v as Array).duplicate()
			for j in a.size():
				a[j] = _copy(a[j])
			return a
		TYPE_DICTIONARY:
			var d: Dictionary = (v as Dictionary).duplicate()
			for k in d:
				d[k] = _copy(d[k])
			return d
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, \
				TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, \
				TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_VECTOR4_ARRAY:
			return v.duplicate()
	return v


# --- FUN_8004448c: TV cameras ----------------------------------------------------------------------------------

## Place `cam` for the player's car `c` on course `path`; returns the projection H.
func place_camera(cam: R4Camera, c: CarPhysics, path: CoursePath) -> int:
	# FUN_80043a3c: the camera whose segment is nearest to the car's (around the lap)
	var best := 0x7fffffff
	var k := 0
	for j in cameras.size():
		var d := absi(int(cameras[j]["segment"]) - c.seg)
		if path.n / 2 < d:
			d = path.n - d
		if d < best:
			best = d
			k = j
	cam_frames += 1
	cut = false
	if k != cam_index:
		if cam_frames > 0x1e or cam_index < 0:
			cam_frames = 0
		cam_index = k
		cut = true
	var tv: Dictionary = cameras[k]
	cam.fine = false
	var pos: Array = tv["pos"]
	var a: Array = tv["angles"]
	var h := int(tv["projection"])
	var p := Vector3i(int(pos[0]), int(pos[1]), int(pos[2]))
	# FUN_80043cc8: the point 256 units ahead of the car body
	var m := R4.mul(R4.mul(R4.rot_y(0x800 - c.body_yaw), R4.rot_x(c.body_pitch)), R4.rot_z(c.body_roll))
	var off := R4.apply(m, 0, 0, -0x100)
	_aim = Vector3i(c.r_x + off.x, c.r_y + off.y, c.r_z + off.z)
	follows = int(tv["mode"]) == 0
	match int(tv["mode"]):
		0:
			cam.follow(c)
			return 290
		1:
			# fixed point turned to the car
			cam.pos = p * 4
			_look(cam, _aim)
		2:
			# FUN_8004448c case 2: on the line from the car to the fixed point, a quarter of the way out (iVar2 =
			# iVar3 / 4, at most 8 x 0x400000 / projection short of it), turned to the car; H = iVar2 x projection
			# x 16 >> 12 within 0x118..0x400. iVar3: FUN_80043f20 >> 4, the distance (geometry units / 4) x 2 >> 4.
			# The share taken unrounded (not in the game): iVar3 / 4 in integers jumped between 0.18 and 0.25 as
			# the distance changed, the camera with it
			var proj := maxi(int(tv["projection"]), 1)
			var dg := Vector3(_aim) / 4.0 - Vector3(p)
			var d3 := (dg / 4.0).length() * 2.0 / 16.0
			if d3 > 0.0:
				var d2 := maxf(d3 / 4.0, d3 - 8.0 * (0x400000 / proj))
				var back := dg * (d2 / d3) * 4.0
				cam.pos = _aim - Vector3i(back)
				h = clampi(int(d2 * proj * 16.0) >> 12, 0x118, 0x400)
				_look(cam, _aim, Vector3(_aim) - back)
			else:
				cam.pos = p * 4
				h = 0x118
				_look(cam, _aim)
		3:
			cam.pos = p * 4
			cam.pitch = int(a[0])
			cam.yaw = int(a[1])
		4:
			# fixed point aiming between its own sight line and the car (tracking / 1024)
			cam.pos = p * 4
			var v := R4Camera.new()
			v.pitch = -int(a[0])
			v.yaw = int(a[1])
			var vm := v.view_matrix()
			var l := p - Vector3i(vm[6] * int(a[2]) >> 12, vm[7] * int(a[2]) >> 12, vm[8] * int(a[2]) >> 12)
			var track_mode := int(tv["tracking"])
			var g := _aim / 4
			_look(cam, (l + (g - l) * track_mode / 1024) * 4)
		5:
			# on the track, `pos` around the car's place along the path, fixed angles, `tracking` back
			var anchor := _path_point(path, c, p)
			cam.pitch = -int(a[0])
			cam.yaw = int(a[1])
			cam.roll = int(a[2])
			var vm := cam.view_matrix()
			var dist := int(tv["tracking"])
			cam.pos = anchor - Vector3i(vm[6] * dist >> 12, vm[7] * dist >> 12, vm[8] * dist >> 12)
		6:
			cam.pos = _path_point(path, c, p)
			_look(cam, _aim)
	cam.roll = _ramp(tv)
	return h


## FUN_800442cc: roll ramped from start to end over frames x 6 since the camera was taken.
func _ramp(tv: Dictionary) -> int:
	var r: Array = tv["ramp"]
	var n := int(r[2]) * 6
	var v := int(r[1])
	if n >= 1 and cam_frames < n:
		v = int(r[0]) + (int(r[1]) - int(r[0])) * cam_frames / n
	return R4.s16(v - (v / 0x1000) * 0x1000)


## Yaw / pitch from the camera to `at` (as FUN_80033974). The display's own unrounded angles too (R4Camera.fine),
## from `eye` when given (the unrounded place), else from cam.pos.
static func _look(cam: R4Camera, at: Vector3i, eye := Vector3.INF) -> void:
	var lx := at.x - cam.pos.x
	var ly := at.y - cam.pos.y
	var lz := at.z - cam.pos.z
	cam.yaw = 0x400 - R4.atan2_(lx, lz)
	cam.pitch = 0x400 - R4.atan2_(ly, R4.isqrt(lx * lx + lz * lz))
	var e := eye if eye.is_finite() else Vector3(cam.pos)
	var l := Vector3(at) - e
	cam.fine = true
	cam.fine_pos = e
	cam.fine_yaw = 1024.0 - atan2(l.z, l.x) * 4096.0 / TAU
	cam.fine_pitch = 1024.0 - atan2(Vector2(l.x, l.z).length(), l.y) * 4096.0 / TAU


## FUN_800440f0 / FUN_80047920: the point `p.z` behind the car along the path (1024 per segment), `p.x` / 1024 of
## the way to the road edge plus its margin (negative: the +4/+6 edge), `p.y` x 4 above the road; render units.
static func _path_point(path: CoursePath, c: CarPhysics, p: Vector3i) -> Vector3i:
	var s := c.seg * 0x400 + c.along_frac - p.z
	var seg := path.idx(s >> 10)
	var t := s & 0x3ff
	var ctr := path.lerp_pos(seg, t)
	var e0 := _edge(path, seg, p.x)
	var e1 := _edge(path, path.idx(seg + 1), p.x)
	var e := (e0 * (0x400 - t) + e1 * t) / 0x400
	var lat := absi(p.x)
	return Vector3i((ctr.x + e.x * lat / 1024) * 4, ctr.y + p.y * 4, (ctr.z + e.y * lat / 1024) * 4)


static func _edge(path: CoursePath, seg: int, side: int) -> Vector2i:
	var hw := path.h[12][seg] if side < 0 else path.h[13][seg]
	var mg := path.h[23][seg] if side < 0 else path.h[22][seg]
	var ex := path.h[2][seg] if side < 0 else path.h[0][seg]
	var ez := path.h[3][seg] if side < 0 else path.h[1][seg]
	if hw == 0:
		return Vector2i(ex, ez)
	return Vector2i(ex * (hw + mg) / hw, ez * (hw + mg) / hw)
