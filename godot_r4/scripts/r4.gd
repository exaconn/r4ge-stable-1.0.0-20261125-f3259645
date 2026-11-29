## Fixed-point helpers shared by the R4 port. Everything mirrors the PS1 code bit for bit:
## angles are 12-bit (4096 = 360 deg), trig returns 4096 = 1.0 and comes from the EXE's own tables.
class_name R4
extends RefCounted

const TABLES := "res://data/tables.json"
## One geometry unit in metres (gravity 0x800/900 per frame^2 at 30 Hz gives 10.2 m/s^2 with this value).
const UNIT := 0.02
## The game logic runs once per 30 Hz frame.
const TICK_HZ := 30

static var _sin_q: PackedInt32Array
static var _atan: PackedInt32Array


static func load_tables() -> void:
	if not _sin_q.is_empty():
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLES))
	_sin_q = PackedInt32Array(d["sin_q"])
	_atan = PackedInt32Array(d["atan"])
	R4Native.set_tables(_sin_q, _atan, PackedInt32Array(d["atan_ai"]))   # the native physics' copy (R4CarCore)


## FUN_80090600 (rsin)
static func sin_(a: int) -> int:
	if a < 0:
		return -_sin_pos(-a & 0xfff)
	return _sin_pos(a & 0xfff)


static func _sin_pos(a: int) -> int:
	if a < 0x801:
		if a < 0x401:
			return _sin_q[a]
		return _sin_q[0x800 - a]
	if a < 0xc01:
		return -_sin_q[a - 0x800]
	return -_sin_q[0x1000 - a]


## FUN_800906d0 (rcos)
static func cos_(a: int) -> int:
	if a < 0:
		a = -a
	a &= 0xfff
	if a < 0x801:
		if a < 0x401:
			return _sin_q[0x400 - a]
		return -_sin_q[a - 0x400]
	if a < 0xc01:
		return -_sin_q[0xc00 - a]
	return _sin_q[a - 0xc00]


## FUN_8006e68c: atan2 with (x, y) -> 0 for +x, 0x400 for +y. Range -0x400..0xc00 (not wrapped).
static func atan2_(x: int, y: int) -> int:
	if x == 0:
		if y == 0:
			return 0
		return 0x400 if y > 0 else -0x400
	if x < 0:
		var ax := -x
		if y < 0:
			var ay := -y
			if ay <= ax:
				return _atan[(ay * 1024) / ax] + 0x800
			return 0xc00 - _atan[(ax * 1024) / ay]
		if ax < y:
			return _atan[(ax * 1024) / y] + 0x400
		return 0x800 - _atan[(y * 1024) / ax]
	if y < 0:
		var ay := -y
		if x < ay:
			return _atan[(x * 1024) / ay] - 0x400
		return -_atan[(ay * 1024) / x]
	if x < y:
		return 0x400 - _atan[(x * 1024) / y]
	return _atan[(y * 1024) / x]


## FUN_80025f78: signed shortest turn from a to b (b - a wrapped into -0x800..0x800).
static func angdiff(a: int, b: int) -> int:
	a &= 0xfff
	b &= 0xfff
	var lt := a < b
	var d := (b - a) if lt else (a - b)
	if d > 0x800:
		d = 0x1000 - d
		lt = not lt
	return d if lt else -d


## C-style shift of a signed value toward zero (the compiler's "x<0 ? x+(1<<n)-1 : x" >> n idiom).
static func tsr(x: int, n: int) -> int:
	if x < 0:
		x += (1 << n) - 1
	return x >> n


## 16-bit wrap ((short) casts).
static func s16(x: int) -> int:
	x &= 0xffff
	return x - 0x10000 if x & 0x8000 else x


## ApplyMatrix (FUN_800910a0): same product read back from MAC1-3 (32-bit, no saturation).
static func apply(m: PackedInt32Array, vx: int, vy: int, vz: int) -> Vector3i:
	return Vector3i((m[0] * vx + m[1] * vy + m[2] * vz) >> 12,
			(m[3] * vx + m[4] * vy + m[5] * vz) >> 12,
			(m[6] * vx + m[7] * vy + m[8] * vz) >> 12)


static func _sat(v: int) -> int:
	return clampi(v, -0x8000, 0x7fff)


## FUN_8006e3c0: [[c,0,-s],[0,1,0],[s,0,c]]
static func rot_y(a: int) -> PackedInt32Array:
	var s := sin_(a)
	var c := cos_(a)
	return PackedInt32Array([c, 0, -s, 0, 4096, 0, s, 0, c])


## FUN_8006e42c: [[1,0,0],[0,c,-s],[0,s,c]]
static func rot_x(a: int) -> PackedInt32Array:
	var s := sin_(a)
	var c := cos_(a)
	return PackedInt32Array([4096, 0, 0, 0, c, -s, 0, s, c])


## FUN_8006e354: [[c,-s,0],[s,c,0],[0,0,1]]
static func rot_z(a: int) -> PackedInt32Array:
	var s := sin_(a)
	var c := cos_(a)
	return PackedInt32Array([c, -s, 0, s, c, 0, 0, 0, 4096])


## MulMatrix (FUN_80090e80): a * b, every element >> 12 like the GTE does it.
static func mul(a: PackedInt32Array, b: PackedInt32Array) -> PackedInt32Array:
	var r := PackedInt32Array()
	r.resize(9)
	for i in 3:
		for j in 3:
			r[i * 3 + j] = _sat((a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j]) >> 12)
	return r


## mul(rot_y(y), mul(rot_x(x), rot_z(z))) written out (CarView.place, each car's parts each tick): the same values,
## each product's >> 12 kept, without the four matrices in between (no saturation can occur: |elements| <= 8192).
static func rot_yxz(y: int, x: int, z: int) -> PackedInt32Array:
	var sy := sin_(y)
	var cy := cos_(y)
	var sx := sin_(x)
	var cx := cos_(x)
	var sz := sin_(z)
	var cz := cos_(z)
	# mul(rot_x, rot_z): [[cz, -sz, 0], [cx sz, cx cz, -sx], [sx sz, sx cz, cx]] (products >> 12)
	var b10 := (cx * sz) >> 12
	var b11 := (cx * cz) >> 12
	var b20 := (sx * sz) >> 12
	var b21 := (sx * cz) >> 12
	# rot_y on the left: rows 0 and 2 mix rows 0 and 2, row 1 stays
	return PackedInt32Array([(cy * cz - sy * b20) >> 12, (cy * -sz - sy * b21) >> 12, (-sy * cx) >> 12,
			b10, b11, -sx,
			(sy * cz + cy * b20) >> 12, (sy * -sz + cy * b21) >> 12, (cy * cx) >> 12])


## mul(m, rot_x(a)) written out: column 0 stays, columns 1 and 2 turn.
static func mul_rx(m: PackedInt32Array, a: int) -> PackedInt32Array:
	var s := sin_(a)
	var c := cos_(a)
	return PackedInt32Array([m[0], (m[1] * c + m[2] * s) >> 12, (m[2] * c - m[1] * s) >> 12,
			m[3], (m[4] * c + m[5] * s) >> 12, (m[5] * c - m[4] * s) >> 12,
			m[6], (m[7] * c + m[8] * s) >> 12, (m[8] * c - m[7] * s) >> 12])


## mul(m, rot_y(a)) written out: column 1 stays, columns 0 and 2 turn.
static func mul_ry(m: PackedInt32Array, a: int) -> PackedInt32Array:
	var s := sin_(a)
	var c := cos_(a)
	return PackedInt32Array([(m[0] * c + m[2] * s) >> 12, m[1], (m[2] * c - m[0] * s) >> 12,
			(m[3] * c + m[5] * s) >> 12, m[4], (m[5] * c - m[3] * s) >> 12,
			(m[6] * c + m[8] * s) >> 12, m[7], (m[8] * c - m[6] * s) >> 12])


## Integer square root (the game's SquareRoot12 >> 6).
static func isqrt(v: int) -> int:
	if v <= 0:
		return 0
	return int(sqrt(float(v)))


# --- PS1 -> Godot conversion ---------------------------------------------------------------------------------
# PS1 world: x right, y down, z forward. Godot: x right, y up, -z forward. P = diag(1,-1,-1) keeps handedness.

## A position in the car/render space (0x10: 4 x path units, path xz = geometry + 0x8000) to Godot metres.
static func render_to_godot(x: float, y: float, z: float) -> Vector3:
	return Vector3((x * 0.25 - 0x8000) * UNIT, -(y * 0.25) * UNIT, -(z * 0.25 - 0x8000) * UNIT)


## A row-major PS1 rotation (4096 = 1) to a Godot Basis: B = P * M * P.
static func basis_from(m: PackedInt32Array) -> Basis:
	var k := 1.0 / 4096.0
	var p := [1.0, -1.0, -1.0]
	var cols: Array[Vector3] = []
	for j in 3:
		cols.append(Vector3(p[0] * m[j] * p[j] * k, p[1] * m[3 + j] * p[j] * k, p[2] * m[6 + j] * p[j] * k))
	return Basis(cols[0], cols[1], cols[2])


## basis_from(m) * Basis.from_scale(Vector3.ONE * s) in one go (CarView's parts): the same floats.
static func basis_scaled(m: PackedInt32Array, s: float) -> Basis:
	var k := 1.0 / 4096.0
	return Basis(Vector3(m[0] * k, -m[3] * k, -m[6] * k) * s, Vector3(-m[1] * k, m[4] * k, m[7] * k) * s,
			Vector3(-m[2] * k, m[5] * k, m[8] * k) * s)


## Transposed version (for the camera: the PS1 keeps world->view, Godot wants view->world).
static func basis_from_transposed(m: PackedInt32Array) -> Basis:
	return basis_from(PackedInt32Array([m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8]]))
