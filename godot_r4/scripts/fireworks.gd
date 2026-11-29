## Fireworks of course 8 (entry 15, course actors of render kind 5): five bursts of 255 sparks, each drawn as a
## semi-transparent additive LINE_G2 from the spark's head (scripted colour) to its tail (black). Ported from
## FUN_80070c58 (burst reset), FUN_80070ec8 (spawn, clock, colour scripts) and FUN_8006de30 (spark motion and the
## line list), in the game's integer arithmetic at 30 Hz. The actor update (CourseActors) places and starts the
## bursts; not ported: the scene light the two first bursts add (_DAT_800ad720, max with the BK colour).
class_name Fireworks
extends MeshInstance3D

const SPARKS := 255                 # [2]
const SPAWN_PER_FRAME := 10
const START := 0x20                 # [10]: frames from the end of the spawn to the burst
const END := 0xb5                   # [11]
const TAIL_DELAY := 15              # the tails start moving 15 frames after the burst
const GROUP := 15                   # sparks per colour (5 line triples)
## Line width on screen, in 240-line PS1 pixels.
const WIDTH_PS1_PX := 1.0

## One burst (0xf8-B record at _DAT_8010e8bc).
class Burst:
	var origin := Vector3i()        # [0x32..0x34], half geometry units
	var colours := 0                # [0xf]: colour script
	var spawned := 0                # [4]
	var clock := 0                  # [5]
	var head_f := 0x1000            # [8]: speed factors (4096 = 1)
	var tail_f := 0x1000            # [9]
	var head_i := 0                 # [0xd]: colour script entry and frame in it
	var head_t := 0                 # [6]
	var tail_i := 0                 # [0xe]
	var tail_t := 0                 # [7]
	var head_ring: Array[Color] = []    # [0x12..0x21]: colours of the last 16 frames
	var tail_ring: Array[Color] = []    # [0x22..0x31]
	var drawn := false              # the line list of this frame ([0x3c + buffer] != 0)
	# sparks (36 B at [0] + 0x24 i): s16 head, tail, velocity (the tail's own copy is the same vector)
	var head := PackedInt32Array()
	var tail := PackedInt32Array()
	var vel := PackedInt32Array()
	var prev_head := PackedInt32Array()   # the positions one frame earlier (rebuild: the shader's blend)
	var prev_tail := PackedInt32Array()

	func reset() -> void:
		spawned = 0
		clock = 0
		head_f = 0x1000
		tail_f = 0x1000
		head_i = 0
		head_t = 0
		tail_i = 0
		tail_t = 0
		head_ring.clear()
		tail_ring.clear()
		for k in 16:
			head_ring.append(Color.BLACK)
			tail_ring.append(Color.BLACK)
		drawn = false


var head_scripts: Array = []
var tail_scripts: Array = []
var bursts: Array[Burst] = []
var _mesh := ArrayMesh.new()
# rebuild's arrays, kept from frame to frame
var _verts := PackedVector3Array()
var _other := PackedVector3Array()
var _prev := PackedVector3Array()
var _prev_other := PackedVector3Array()
var _cols := PackedColorArray()
var _uvs := PackedVector2Array()
var _idx := PackedInt32Array()


func setup(scripts: Dictionary) -> void:
	name = "Fireworks"
	head_scripts = scripts["head"]
	tail_scripts = scripts["tail"]
	for k in 5:
		var b := Burst.new()
		b.reset()
		bursts.append(b)
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/ps1_line_add.gdshader")
	sm.set_shader_parameter("width", WIDTH_PS1_PX)
	material_override = sm
	# the vertices are in world space and the sparks fly far: never culled
	custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)


func reset() -> void:
	for b in bursts:
		b.reset()


## FUN_80070c58(n, 7, origin, script): a new burst at `origin` (actor position) with colour script `colours`.
func start(n: int, origin: Vector3i, colours: int) -> void:
	var b := bursts[n]
	b.origin = origin
	b.colours = colours
	b.reset()


## FUN_80070ec8 for one burst and frame (running: the game is not paused).
func tick(n: int) -> void:
	var b := bursts[n]
	b.drawn = false
	if b.spawned < SPARKS:
		for k in SPAWN_PER_FRAME:
			if b.spawned >= SPARKS:
				break
			b.head.resize(SPARKS * 3)
			b.tail.resize(SPARKS * 3)
			b.vel.resize(SPARKS * 3)
			var j := b.spawned * 3
			for c in 3:
				b.head[j + c] = 0
				b.tail[j + c] = 0
			# (0, 0, 256) turned by three random angles (FUN_8006e3c0 / 8006e42c / 8006e354)
			randi()   # +0x20: a random phase & 0xf, not read by the draw
			var v := _turn(Vector3i(0, 0, 0x100), randi() & 0xfff, randi() & 0xfff, randi() & 0xfff)
			b.vel[j] = v.x
			b.vel[j + 1] = v.y
			b.vel[j + 2] = v.z
			b.spawned += 1
		return
	var slot := (b.clock - START) & 0xf
	if b.clock > END:
		b.reset()
		return
	if b.clock < START:
		b.clock += 1
		return
	b.clock += 1
	b.head_ring[slot] = _script_colour(head_scripts[b.colours], b, true)
	b.tail_ring[slot] = _script_colour(tail_scripts[b.colours], b, false)
	_move(b)
	b.drawn = true


## The colour of a script this frame, then one frame on (DPCS toward the next entry's colour).
func _script_colour(s: Array, b: Burst, head: bool) -> Color:
	var i := b.head_i if head else b.tail_i
	var t := b.head_t if head else b.tail_t
	var e: Array = s[mini(i, s.size() - 1)]
	var frames := int(e[3])
	if frames == -1:
		return Color8(int(e[0]), int(e[1]), int(e[2]))
	var nx: Array = s[mini(i + 1, s.size() - 1)]
	var f := (t << 12) / frames
	var c := Color8(int(e[0]) + ((int(nx[0]) - int(e[0])) * f >> 12), int(e[1]) + ((int(nx[1]) - int(e[1])) * f >> 12),
			int(e[2]) + ((int(nx[2]) - int(e[2])) * f >> 12))
	t += 1
	if frames <= t:
		t = 0
		i += 1
	if head:
		b.head_i = i
		b.head_t = t
	else:
		b.tail_i = i
		b.tail_t = t
	return c


## FUN_8006de30: heads (and, 15 frames after the burst, tails) move by their velocity times a factor losing 3/64
## per frame, and fall 12 units per frame.
func _move(b: Burst) -> void:
	var tail_still := b.clock < START + TAIL_DELAY
	var hf := b.head_f
	var tf := b.tail_f
	b.prev_head = b.head.duplicate()
	b.prev_tail = b.tail.duplicate()
	b.head_f = hf - ((hf >> 5) + (hf >> 6))
	if not tail_still:
		b.tail_f = tf - ((tf >> 5) + (tf >> 6))
	for j in range(0, SPARKS * 3, 3):
		for c in 3:
			b.head[j + c] = _s16(b.head[j + c] + (b.vel[j + c] * hf >> 12) + (12 if c == 1 else 0))
		if not tail_still:
			for c in 3:
				b.tail[j + c] = _s16(b.tail[j + c] + (b.vel[j + c] * tf >> 12) + (12 if c == 1 else 0))


## Rebuild the line list of the bursts drawn this frame. A spark of half-unit offset p from the origin o (half
## geometry units) is drawn at 2 (o + 2 p) geometry units (FUN_80070df0 halves the translation of the camera matrix,
## itself in half units: _DAT_800f3b6c = R * (-camera) >> 1). Each end also carries its place one frame earlier
## (CUSTOM1 / CUSTOM2): with set_blend, the shader draws the sparks between two 30 Hz frames (the main menu).
func rebuild() -> void:
	_mesh.clear_surfaces()
	var drawn := 0
	for b in bursts:
		if b.drawn:
			drawn += 1
	if drawn == 0:
		return
	var nv := drawn * SPARKS * 4
	_verts.resize(nv)
	_other.resize(nv)
	_prev.resize(nv)
	_prev_other.resize(nv)
	_cols.resize(nv)
	if _uvs.size() != nv:
		_uvs.resize(nv)
		_idx.resize(drawn * SPARKS * 6)
		for q in drawn * SPARKS:
			var vi := q * 4
			_uvs[vi] = Vector2(1, 0)
			_uvs[vi + 1] = Vector2(-1, 0)
			_uvs[vi + 2] = Vector2(1, 0)
			_uvs[vi + 3] = Vector2(-1, 0)
			var i := q * 6
			_idx[i] = vi
			_idx[i + 1] = vi + 1
			_idx[i + 2] = vi + 2
			_idx[i + 3] = vi + 1
			_idx[i + 4] = vi + 3
			_idx[i + 5] = vi + 2
	var v := 0
	var u := 2.0 * R4.UNIT
	for b in bursts:
		if not b.drawn:
			continue
		var slot := (b.clock - 1 - START) & 0xf
		var o := Vector3(b.origin.x, -b.origin.y, -b.origin.z)
		var hd := b.head
		var tl := b.tail
		var ph := b.prev_head if b.prev_head.size() == hd.size() else hd
		var pt := b.prev_tail if b.prev_tail.size() == tl.size() else tl
		for s in SPARKS:
			var j := s * 3
			var g := (slot - s / GROUP) & 0xf
			var ch := b.head_ring[g]
			var ct := b.tail_ring[g]
			# (o + 2 p) x 2 geometry units, y and z negated (Godot axes)
			var h := (o + Vector3(2 * hd[j], -2 * hd[j + 1], -2 * hd[j + 2])) * u
			var t := (o + Vector3(2 * tl[j], -2 * tl[j + 1], -2 * tl[j + 2])) * u
			var h0 := (o + Vector3(2 * ph[j], -2 * ph[j + 1], -2 * ph[j + 2])) * u
			var t0 := (o + Vector3(2 * pt[j], -2 * pt[j + 1], -2 * pt[j + 2])) * u
			# a screen-facing quad: two vertices at each end, pushed apart by the shader
			_verts[v] = h
			_verts[v + 1] = h
			_verts[v + 2] = t
			_verts[v + 3] = t
			_other[v] = t
			_other[v + 1] = t
			_other[v + 2] = h
			_other[v + 3] = h
			_prev[v] = h0
			_prev[v + 1] = h0
			_prev[v + 2] = t0
			_prev[v + 3] = t0
			_prev_other[v] = t0
			_prev_other[v + 1] = t0
			_prev_other[v + 2] = h0
			_prev_other[v + 3] = h0
			_cols[v] = ch
			_cols[v + 1] = ch
			_cols[v + 2] = ct
			_cols[v + 3] = ct
			v += 4
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _verts
	arr[Mesh.ARRAY_COLOR] = _cols
	arr[Mesh.ARRAY_TEX_UV] = _uvs
	arr[Mesh.ARRAY_CUSTOM0] = _other.to_byte_array().to_float32_array()
	arr[Mesh.ARRAY_CUSTOM1] = _prev.to_byte_array().to_float32_array()
	arr[Mesh.ARRAY_CUSTOM2] = _prev_other.to_byte_array().to_float32_array()
	arr[Mesh.ARRAY_INDEX] = _idx
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
			(Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
			| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
			| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT))


## Where the sparks are drawn between the last two frames: 0 = the earlier, 1 = the last (default: the race draws
## the 30 Hz frame itself).
func set_blend(f: float) -> void:
	(material_override as ShaderMaterial).set_shader_parameter("blend", clampf(f, 0.0, 1.0))


static func _s16(v: int) -> int:
	return ((v + 0x8000) & 0xffff) - 0x8000


## Rz(c) Rx(b) Ry(a) v, 4096 = 1 (the game composes RotMatrixX/Y/Z of three random angles the same way).
static func _turn(v: Vector3i, a: int, b: int, c: int) -> Vector3i:
	var r := Basis(Vector3.FORWARD, c * TAU / 4096.0) * Basis(Vector3.RIGHT, b * TAU / 4096.0) \
			* Basis(Vector3.UP, a * TAU / 4096.0)
	var w := r * Vector3(v)
	return Vector3i(int(w.x), int(w.y), int(w.z))
