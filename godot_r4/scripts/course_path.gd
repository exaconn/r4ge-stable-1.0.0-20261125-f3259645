## The course path (course child 004): 60-byte segments the car physics is driven by.
## Field names are given by byte offset in the segment record, as in the decompiled code.
class_name CoursePath
extends RefCounted

var n := 0
var lap_length := 0           # _DAT_800f3068: sum of +0x1c
var x := PackedInt32Array()   # +0x08 s32
var z := PackedInt32Array()   # +0x0c s32
var dist := PackedInt32Array()  # +0x24 u32 cumulative distance
var h: Array[PackedInt32Array] = []  # h[k][seg] = s16 at byte 2k (k = 0..29)
var start_segment := 0
var grid: Array = []:         # [{x, z}] start slots (path units)
	set(v):
		grid = v
		_native = null
var grid32 := PackedInt32Array()   # child 004 +4: start segment per 2048-unit cell (FUN_80026954)
var jumps_forward := {}       # segment -> value (race setup table 0, read by FUN_8002d03c)
var jumps_reverse := {}
var _native: R4Path


static func load_course(path: String) -> CoursePath:
	return from_json(JSON.parse_string(FileAccess.get_file_as_string(path)))


## The path of a course.json already read (Race, CarPicker: the file parsed once, 3-5 ms).
static func from_json(d: Dictionary) -> CoursePath:
	var p := CoursePath.new()
	var segs: Array = d["segments"]
	p.n = segs.size()
	for k in 30:
		var a := PackedInt32Array()
		a.resize(p.n)
		p.h.append(a)
	p.x.resize(p.n)
	p.z.resize(p.n)
	p.dist.resize(p.n)
	for i in p.n:
		var s: Dictionary = segs[i]
		p.x[i] = int(s["x"])
		p.z[i] = int(s["z"])
		p.dist[i] = int(s["dist"])
		var w: Array = s["h"]
		for k in 30:
			p.h[k][i] = int(w[k])
		p.lap_length += p.h[14][i]
	var g: Dictionary = d["start_grid"]
	p.start_segment = int(g["start_segment"])
	p.grid = g["slots"]
	for v in d.get("grid32", []):
		p.grid32.append(int(v))
	for k in d["jumps_forward"]:
		p.jumps_forward[int(k)] = int(d["jumps_forward"][k])
	for k in d["jumps_reverse"]:
		p.jumps_reverse[int(k)] = int(d["jumps_reverse"][k])
	return p


## The same path for the native physics (R4CarCore), built on first use (again after `grid` changes).
func native() -> R4Path:
	if _native == null:
		_native = R4Path.new()
		_native.build(n, lap_length, x, z, h, start_segment, grid, jumps_forward, jumps_reverse)
	return _native


## s16 field at byte offset `off` of segment i.
func f(i: int, off: int) -> int:
	return h[off >> 1][i]


func heading(i: int) -> int:
	return h[9][i]


func length(i: int) -> int:
	return h[14][i]


func idx(i: int) -> int:
	return ((i % n) + n) % n


## FUN_80026954: the segment of a point (path units) with no previous one, searched from its grid cell's start
## segment (the zig-zag alone can stop on a far segment: the s16 differences of the test wrap).
func locate(px: int, pz: int) -> int:
	if grid32.size() < 1024:
		return find_segment(px, pz, 0)
	var cell := clampi((px >> 11) + (pz >> 11) * 32, 0, 1023)
	return find_segment(px, pz, idx(grid32[cell]))


## Point-in-segment test shared by FUN_80026178, FUN_80027954 and FUN_80026a30: the quad
## (left0, right0, right1, left1) built from the +0/+2 and +4/+6 edge offsets, tested with two NCLIPs.
func inside(i: int, px: int, pz: int) -> bool:
	# R4.s16 and the NCLIP winding test written out (the segment search's inner test, many times a tick):
	# s16(v) = ((v + 0x8000) & 0xffff) - 0x8000; nclip(a, b, c) = ax by + bx cy + cx ay - ax cy - bx ay - cx by
	var nx := (i + 1) % n
	var sx := ((x[i] + 0x8000) & 0xffff) - 0x8000
	var sz := ((z[i] + 0x8000) & 0xffff) - 0x8000
	var ptx := ((px - sx + 0x8000) & 0xffff) - 0x8000
	var ptz := ((pz - sz + 0x8000) & 0xffff) - 0x8000
	var dx := ((((x[nx] + 0x8000) & 0xffff) - 0x8000 - sx + 0x8000) & 0xffff) - 0x8000
	var dz := ((((z[nx] + 0x8000) & 0xffff) - 0x8000 - sz + 0x8000) & 0xffff) - 0x8000
	var h0 := h[0]
	var h1 := h[1]
	var h2 := h[2]
	var h3 := h[3]
	var ax := h0[i]
	var ay := h1[i]
	var bx := h2[i]
	var by := h3[i]
	if ax * by + bx * ptz + ptx * ay - ax * ptz - bx * ay - ptx * by < 0:
		return false
	ax = ((dx + h2[nx] + 0x8000) & 0xffff) - 0x8000
	ay = ((dz + h3[nx] + 0x8000) & 0xffff) - 0x8000
	bx = ((dx + h0[nx] + 0x8000) & 0xffff) - 0x8000
	by = ((dz + h1[nx] + 0x8000) & 0xffff) - 0x8000
	return ax * by + bx * ptz + ptx * ay - ax * ptz - bx * ay - ptx * by >= 0


## FUN_80026178 / FUN_80027954: zig-zag search (+1, -1, +2, -2, ...) from `start` for the segment containing p.
## The original loops until it finds one; we give up after a full lap and keep `start`.
func find_segment(px: int, pz: int, start: int) -> int:
	var s := start
	var k := 0
	while k <= n + 1:
		if inside(s, px, pz):
			return s
		k += 1
		var step := k if (k & 1) else -k
		s = idx(s + step)
	return start


## FUN_80025d54: position on the centre line of segment i at fraction t/1024 (x, y, z in path units).
func lerp_pos(i: int, t: int) -> Vector3i:
	var nx := (i + 1) % n
	var a := 0x400 - t
	return Vector3i(R4.tsr(a * x[i] + t * x[nx], 10),
			R4.tsr(a * h[8][i] + t * h[8][nx], 10),
			R4.tsr(a * z[i] + t * z[nx], 10))
