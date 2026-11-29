## Effect styles of the course actors (record [3] % 10, end of FUN_80074ad8): additive gouraud triangles and quads
## (FUN_80071c64 / FUN_80071e80, tpage 0x20: B + F) rebuilt every frame while the actor's intensity anim % 100 is
## not 0 (it rises by 10 up to 50 on "fade" keys, anim 3xx, and falls by 5 back to 0 on the others):
##  1  searchlight of the helicopters (and, not in the game, its light on the road and the cars: `_publish_spots`,
##     ot_bias.gdshaderinc spot_beam, with OPTIONS > Video « Headlights and searchlights light the road »): four light planes from the lamp under the body down to a spot on the ground
##     (8-sided, half its height wide, ahead of the helicopter, turning with the timer), the spot itself and its rim;
##     the spot on the ground is drawn by the course shader (ps1_course.gdshaderinc spots_glow);
##  2, 5  coloured smoke of the fighters (variant [3] / 10: white, red, blue): two crossed ribbons along the last
##     20 positions of the actor (FUN_800738c4 shifts them every 2 frames on fade keys, render units / 8), dimmer
##     with age;
##  3  contrail of the airliners: a vertical ribbon along the last 40 positions (every 12 frames), widening with age,
##     colour EXE 0x800a4240 + 4 * (course index - 4), joined to the airliner;
##  4  sky searchlight (SHOOTING HOOPS): a beam from the lamp up into the sky, swinging with record +8 (+-0x20 per
##     frame), narrower and dimmer with the distance from the camera (three shapes below 900, 3300, beyond).
## The flicker adds rand() % 10 to the intensity (not while paused).
## Not in the game (`trail_improved`, on): the trails of styles 2, 5 and 3 as the game's ribbons improved
## (_glow_trail, shaders/trail_glow.gdshader): the same additive colours and widths, TRAIL_GAIN times as bright, one
## ribbon facing the camera instead of fixed in the world (seen edge on, a line), along a smooth curve through the
## positions (Catmull-Rom, TRAIL_SUB pieces a segment) from the plane as drawn, faded in just behind it and out
## smoothly at its end.
class_name ActorEffects
extends MeshInstance3D

const SMOKE := 20                   # positions per smoke slot (3 slots)
const CONTRAIL := 40
const TRAIL_GAIN := 5.0           # (not in the game) the improved trails' colours x this
const TRAIL_SUB := 4              # ... pieces a segment of their curve
## (not in the game) the planes' trails improved (_glow_trail); off: the game's (tests/contrail_test.gd)
static var trail_improved := true
const SPOTS := 2                   # searchlights lighting the scene (r4_spot0-1)
const SPOT_AT: Array[StringName] = [&"r4_spot0", &"r4_spot1"]
const SPOT_DIR: Array[StringName] = [&"r4_spot0_dir", &"r4_spot1_dir"]

var trail := PackedInt32Array()     # DAT_8010ea18: 64 x {x, y, z} in render units / 8
var course_index := 0
var contrail_colour := Color.BLACK

var _pos := PackedVector3Array()
var _col := PackedColorArray()
var _mat := ShaderMaterial.new()
var _mesh := ArrayMesh.new()
var _spots: Array = []              # this frame's searchlights: [lamp, spot centre, tan of half angle, level]
var _trails := MeshInstance3D.new()  # the improved trails (trail_improved)
var _trails_mesh := ArrayMesh.new()
var _trails_mat := ShaderMaterial.new()
var _tv := PackedVector3Array()
var _tuv := PackedVector2Array()
var _tc := PackedColorArray()
var _tt := PackedFloat32Array()


func setup(ci: int, colours: Array) -> void:
	name = "ActorEffects"
	course_index = ci
	trail.resize(64 * 3)
	if ci >= 4 and ci - 4 < colours.size():
		var c: Array = colours[ci - 4]
		contrail_colour = Color8(int(c[0]), int(c[1]), int(c[2]))
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shader = preload("res://shaders/ps1_glow.gdshader")
	custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	_trails_mat.shader = preload("res://shaders/trail_glow.gdshader")
	_trails.mesh = _trails_mesh
	_trails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trails.custom_aabb = custom_aabb
	_trails.top_level = true
	add_child(_trails)


func reset() -> void:
	trail.fill(0)
	_spots.clear()
	_publish_spots()


func _exit_tree() -> void:
	_spots.clear()
	_publish_spots()


## The searchlights as shader globals (the nearest SPOTS ones are all the courses have: one helicopter at a time).
func _publish_spots() -> void:
	for i in SPOTS:
		var at := Vector4()
		var dir := Vector4(0, -1, 0, 0.5)
		if i < _spots.size():   # (the searchlights always light the road, whatever OPTIONS > Video "Headlights")
			var e: Array = _spots[i]
			var lamp: Vector3 = e[0]
			var d: Vector3 = (e[1] as Vector3) - lamp
			at = Vector4(lamp.x, lamp.y, lamp.z, e[3])
			dir = Vector4(d.normalized().x, d.normalized().y, d.normalized().z, e[2])
		RenderingServer.global_shader_parameter_set(SPOT_AT[i], at)
		RenderingServer.global_shader_parameter_set(SPOT_DIR[i], dir)


## FUN_800738c4 after the keyframe step, while key k has the fade flip-book (mode / 10 == 1): the position history.
func record(style: int, ac: CourseActors.Actor) -> void:
	var p := Vector3i(ac.pos.x >> 3, ac.pos.y >> 3, ac.pos.z >> 3)
	var kind := style % 10
	if kind == 3:
		if ac.timer == 1:
			for j in CONTRAIL:
				_tset(j, p)
		elif ac.timer % 12 == 1:
			_shift(0, CONTRAIL)
			_tset(0, p)
	elif kind == 2 or kind == 5:
		var base := (style / 10) * SMOKE
		if ac.timer == 1 or ac.anim == 300:
			for j in SMOKE:
				_tset(base + j, p)
		elif ac.timer % 2 == 1:
			_shift(base, SMOKE)
			_tset(base, p)


func _tset(j: int, p: Vector3i) -> void:
	trail[j * 3] = p.x
	trail[j * 3 + 1] = p.y
	trail[j * 3 + 2] = p.z


func _tget(j: int) -> Vector3i:
	return Vector3i(trail[j * 3], trail[j * 3 + 1], trail[j * 3 + 2])


func _shift(base: int, n: int) -> void:
	for j in range(base + n - 1, base, -1):
		_tset(j, _tget(j - 1))


## One frame: the intensity ramps and the shapes of every shown actor with an effect style.
func draw(ca: CourseActors, cam: Vector3i, paused: bool) -> void:
	_pos.clear()
	_col.clear()
	_spots.clear()
	_tv.clear()
	_tuv.clear()
	_tc.clear()
	_tt.clear()
	for i in ca.recs.size():
		var ac: CourseActors.Actor = ca.actors[i]
		if ac.active != 1:
			continue
		# LAB_80075dd8
		if ac.anim / 100 == 3:
			if ac.anim - 300 < 0x32:
				ac.anim += 10
		elif ac.anim / 100 == 0 and ac.anim > 0:
			ac.anim -= 5
		var style := int(ca.recs[i][3])
		if style == 0 or ac.anim % 100 == 0:
			continue
		var f := ac.anim % 100 + (0 if paused else CourseActors._rand() % 10)
		match style % 10:
			1:
				_searchlight(ca, ac, f)
			2, 5:
				if trail_improved:
					_smoke_improved(ac, style / 10)
				else:
					_smoke(style / 10)
			3:
				if trail_improved:
					_contrail_improved(ac)
				else:
					_contrail(ac)
			4:
				_sky_beam(ac, cam, f, paused, i)
	_publish_spots()
	_mesh.clear_surfaces()
	if not _pos.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _pos
		arr[Mesh.ARRAY_COLOR] = _col
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_mesh.surface_set_material(0, _mat)
	_trails_mesh.clear_surfaces()
	if not _tv.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _tv
		arr[Mesh.ARRAY_TEX_UV] = _tuv
		arr[Mesh.ARRAY_COLOR] = _tc
		arr[Mesh.ARRAY_CUSTOM0] = _tt
		_trails_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
				Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		_trails_mesh.surface_set_material(0, _trails_mat)


func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	_pos.append_array([a, b, c])
	_col.append_array([ca, cb, cc])


## A G4 quad (v0 v1 v2 v3 in PS1 strip order: triangles 0 1 2, 1 3 2).
func _quad(v: Array, c: Array) -> void:
	_tri(v[0], v[1], v[2], c[0], c[1], c[2])
	_tri(v[1], v[3], v[2], c[1], c[3], c[2])


static func _rgb(r: int, g: int, b: int) -> Color:
	return Color8(clampi(r, 0, 255), clampi(g, 0, 255), clampi(b, 0, 255), 0)


## Actor-local geometry units (PS1 axes) -> Godot, through the actor's placement.
static func _local(ac: CourseActors.Actor, x: int, y: int, z: int) -> Vector3:
	return ac.node.global_transform * Vector3(x, -y, -z)


## Render units / 8 (trail positions) -> Godot.
static func _world8(p: Vector3i) -> Vector3:
	return R4.render_to_godot(p.x * 8.0, p.y * 8.0, p.z * 8.0)


func _searchlight(ca: CourseActors, ac: CourseActors.Actor, f: int) -> void:
	var path: CoursePath = ca.path
	if path == null:
		return
	var seg := path.locate(ac.pos.x >> 2, ac.pos.z >> 2)
	var h := (path.h[8][seg] - ac.pos.y) >> 2
	var ring: Array[Vector3i] = []
	for k in 8:
		var a := ac.timer * 0x39 + k * 0x200
		ring.append(Vector3i(R4.tsr((h >> 1) * R4.cos_(a), 12), h,
				R4.tsr((h >> 1) * R4.sin_(a), 12) + ((h >> 1) + 0xfa)))
	var black := _rgb(0, 0, 0)
	var lamp := _local(ac, 0, 0x14, 0x32)
	var cl := _rgb(f, f, f * 3 / 4)
	# its light: from the lamp to the middle of the outer ring (radius h / 2), at the planes' level
	var aim := _local(ac, 0, h, (h >> 1) + 0xfa)
	var radius := _local(ac, h >> 1, h, (h >> 1) + 0xfa).distance_to(aim)
	_spots.append([lamp, aim, radius / maxf(lamp.distance_to(aim), 0.1), clampf(f / 50.0, 0.0, 1.2)])
	for k in 4:
		var a := ring[k]
		var b := ring[k + 4]
		_tri(lamp, _local(ac, a.x >> 1, a.y >> 1, a.z >> 1), _local(ac, b.x >> 1, b.y >> 1, b.z >> 1), cl, black, black)
	# (its spot on the ground: drawn by the course shader, ps1_course.gdshaderinc spots_glow)


## Smoke colours of a variant: 18 steps, dimmer after the 9th (white is dimmer on HELTER SKELTER).
func _smoke_colour(v: int, k: int) -> Color:
	var c20 := -0x10 + 2 * k
	var c22 := -0x18 + 3 * k
	var c24 := -0x38 + 7 * k
	var young := k < 9
	match v:
		0:
			if course_index == 0:
				return _rgb(0x14 if young else 0x14 - c20, 0x14 if young else 0x14 - c20, 10 if young else 0x12 - k)
			return _rgb(0x1e if young else 0x1e - c22, 0x1e if young else 0x1e - c22, 0x14 if young else 0x14 - c20)
		1:
			return _rgb(0x46 if young else 0x46 - c24, 0x14 if young else 0x14 - c20, 0)
	return _rgb(0, 0x14 if young else 0x14 - c20, 0x1e if young else 0x1e - c22)


func _smoke(v: int) -> void:
	for k in 18:
		var p1 := _tget(v * SMOKE + k + 1)
		var p2 := _tget(v * SMOKE + k + 2)
		var w1 := 5 if k == 0 else 10
		var c_old := _smoke_colour(v, k - 1 if k > 0 else 0)
		var c_new := _smoke_colour(v, k)
		for q in 2:
			var s4 := q
			var s5 := 1 - q
			var w2 := 10 * q
			_quad([_world8(p1 - Vector3i(0, w1 * s4, w1 * s5)), _world8(p1 + Vector3i(0, w1 * s4, w1 * s5)),
					_world8(p2 - Vector3i(0, w2, 10 * s5)), _world8(p2 + Vector3i(0, w2, 10 * s5))],
					[c_old, c_old, c_new, c_new])


func _contrail(ac: CourseActors.Actor) -> void:
	var black := _rgb(0, 0, 0)
	var c0 := contrail_colour
	var cols: Array[Color] = []
	for k in 38:
		if k < 0x15:
			cols.append(c0)
		else:
			var t := k - 0x14
			cols.append(Color8(int(c0.r8) - int(c0.r8) * t / 0x11, int(c0.g8) - int(c0.g8) * t / 0x11,
					int(c0.b8) - int(c0.b8) * t / 0x11, 0))
	for k in 38:
		var p1 := _tget(k + 1)
		var p2 := _tget(k + 2)
		var c := cols[k - 1] if k > 0 else cols[0]
		for q in 2:
			var s3 := (0x32 + 4 * k) * (1 - q)
			var s21 := 0x19 + 2 * k
			_quad([_world8(p1), _world8(p1 + Vector3i(0, s3 - s21, 0)), _world8(p2), _world8(p2 + Vector3i(0, s3 - s21, 0))],
					[c, black, c, black])
	var me := Vector3i(ac.pos.x >> 3, ac.pos.y >> 3, ac.pos.z >> 3)
	var p := _tget(1)
	for q in 2:
		_quad([_world8(me), _world8(me), _world8(p), _world8(p + Vector3i(0, (1 - q) * 0x32 - 0x19, 0))],
				[cols[1], black, cols[1], black])


func _sky_beam(ac: CourseActors.Actor, cam: Vector3i, f: int, paused: bool, index: int) -> void:
	var dx := (ac.pos.x - cam.x) >> 4
	var dz := (ac.pos.z - cam.z) >> 4
	var d := int(sqrt(float(dx * dx + dz * dz >> 12)) * 64.0)
	if not paused:
		ac.board = ((ac.board + (0x20 if index & 1 == 0 else 0xfe0)) % 0x1000 + 0x1000) % 0x1000
	var black := _rgb(0, 0, 0)
	var s := R4.sin_(ac.board)
	if d < 0xce4:
		var p: Array[Vector3i] = []
		for k in 2:
			p.append(Vector3i(0, -1000 - d, k * ((d - 500) / 7 + 400) + ((((d - 500) * 3 >> 2) + 900) * s >> 12) - 400))
		var lamp := _local(ac, 0, 0x14, 0x32)
		if d < 900:
			var cl := _rgb(f >> 1, f * 2 / 3, f * 2 / 3)
			_tri(lamp, _local(ac, p[0].x, p[0].y, p[0].z), _local(ac, p[1].x, p[1].y, p[1].z), cl, black, black)
			var b := 200 - (d - 500) / 0xe
			var a := b * 0x11 / 10
			var side := _local(ac, -a, p[0].y, p[0].z + b)
			for k in 2:
				_tri(lamp, _local(ac, p[k].x, p[k].y, p[k].z), side, cl, black, black)
		else:
			var cl := _rgb(f, f * 4 / 3, f * 4 / 3)
			_tri(lamp, _local(ac, p[0].x, p[0].y, p[0].z), _local(ac, p[1].x, p[1].y, p[1].z), cl, black, black)
		return
	# far: a world-space beam (render units / 8), fainter beyond 0x16a8
	if d > 0x16a8:
		f = f * 500 / (d - 0x14b4)
	var base := Vector3i(ac.pos.x >> 3, ac.pos.y >> 3, ac.pos.z >> 3)
	var ends: Array[Vector3] = []
	for k in 2:
		var z := k * 800 + (s * 3000 >> 12) - 400
		ends.append(_world8(base + Vector3i(0, -0x15e - (d >> 1), z >> 1)))
	_tri(_world8(base), ends[0], ends[1], _rgb(f, f * 4 / 3, f * 4 / 3), black, black)


## (not in the game) The airliner's contrail improved: the game's colours (full for 21 positions, then down to black
## over 17) and half heights (0x19 + 2 k, render units / 8) on its 40 positions after the airliner as drawn.
func _contrail_improved(ac: CourseActors.Actor) -> void:
	var c0 := contrail_colour
	var pts: Array[Vector3] = [ac.node.global_position]
	var w := PackedFloat32Array([_metres8(0x19)])
	var cols: Array[Color] = [c0]
	for k in range(1, CONTRAIL - 1):
		pts.append(_world8(_tget(k)))
		w.append(_metres8(0x19 + 2 * (k - 1)))
		var t := clampi(k - 1 - 0x14, 0, 0x11)
		cols.append(Color(c0.r * (0x11 - t) / 0x11, c0.g * (0x11 - t) / 0x11, c0.b * (0x11 - t) / 0x11))
	_glow_trail(pts, w, cols, 0.0, 1.5)


## (not in the game) A fighter's smoke improved: the game's colours (_smoke_colour) and half widths (5, then 10) on
## slot v's 20 positions after the fighter as drawn; flat across its middle as the game's crossed ribbons.
func _smoke_improved(ac: CourseActors.Actor, v: int) -> void:
	var pts: Array[Vector3] = [ac.node.global_position]
	var w := PackedFloat32Array([_metres8(5)])
	var cols: Array[Color] = [_smoke_colour(v, 0)]
	for k in range(1, SMOKE - 1):
		pts.append(_world8(_tget(v * SMOKE + k)))
		w.append(_metres8(10))
		cols.append(_smoke_colour(v, k - 1))
	_glow_trail(pts, w, cols, 0.5, 1.0)


## Render units / 8 as metres.
static func _metres8(u: int) -> float:
	return u * 8.0 * 0.25 * R4.UNIT


## A camera-facing additive ribbon along a Catmull-Rom curve through `pts` (the plane first; a point at the same place
## as the one before left out), half width `w` and colour `cols` at each (x TRAIL_GAIN); `flat` the share of the
## width at full colour; faded in over the first `fade_in` points and out smoothly over the last third.
func _glow_trail(pts: Array[Vector3], w: PackedFloat32Array, cols: Array[Color], flat: float, fade_in: float) -> void:
	var p: Array[Vector3] = []
	var pw := PackedFloat32Array()
	var pc: Array[Color] = []
	for i in pts.size():
		if p.is_empty() or pts[i].distance_to(p[-1]) > 0.05:
			p.append(pts[i])
			pw.append(w[i])
			pc.append(cols[i])
	var n := p.size()
	if n < 2:
		return
	# the curve's points: TRAIL_SUB a segment, each with its place along (in points), width and colour
	var cv: Array[Vector3] = []
	var at := PackedFloat32Array()
	for i in n - 1:
		var a := p[maxi(i - 1, 0)]
		var b := p[i]
		var c := p[i + 1]
		var d := p[mini(i + 2, n - 1)]
		for j in TRAIL_SUB:
			var t := float(j) / TRAIL_SUB
			var t2 := t * t
			var t3 := t2 * t
			cv.append(0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2 + (3.0 * b - a - 3.0 * c + d) * t3))
			at.append(i + t)
	cv.append(p[n - 1])
	at.append(n - 1)
	var m := cv.size()
	var last := float(n - 1)
	var info: Array = []   # per curve point: [position, tangent, half width, colour]
	for i in m:
		var tg := (cv[mini(i + 1, m - 1)] - cv[maxi(i - 1, 0)]).normalized()
		var k := at[i]
		var i0 := mini(int(k), n - 1)
		var f := k - i0
		var i1 := mini(i0 + 1, n - 1)
		var col := pc[i0].lerp(pc[i1], f) * TRAIL_GAIN
		var age := k / last
		var fade := smoothstep(0.0, fade_in, k) * (1.0 - smoothstep(0.66, 1.0, age))
		info.append([cv[i], tg, lerpf(pw[i0], pw[i1], f), Color(col.r * fade, col.g * fade, col.b * fade)])
	for i in m - 1:
		var q0: Array = info[i]
		var q1: Array = info[i + 1]
		for e: Array in [[q0, -1.0], [q0, 1.0], [q1, -1.0], [q0, 1.0], [q1, 1.0], [q1, -1.0]]:
			var q: Array = e[0]
			var tg: Vector3 = q[1]
			_tv.append(q[0])
			_tuv.append(Vector2(flat, e[1]))
			_tc.append(q[3])
			_tt.append_array([tg.x, tg.y, tg.z, q[2]])
