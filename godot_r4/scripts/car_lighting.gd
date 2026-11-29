## Car lighting picked per path segment, like FUN_800138fc (called by the car renderer FUN_8002d630 every frame).
## The race setup maps segment ranges to a pair of course light presets (A = bits 0-3, B = bits 4-7, 0x800553a8);
## the lane selectors of course child 006 give an A->B weight across the road and along the segment (GTE INTPL),
## so the light changes smoothly at tunnel mouths and under the tunnel lamps. Every register the routine leaves is
## kept in integers: light directions (0x800ac088, s16 world vectors -> LLM), colours x16 (LCM) and ambient x16 (BK).
class_name CarLighting
extends RefCounted

var presets: Array = []
var ranges: Array = []
var weights := PackedInt32Array()   # EXE 0x8009e208 + 16 * course index: weight per 3-bit selector
var lanes := PackedInt32Array()     # child 006, s16 per segment
var headlights_always := false      # _DAT_800ac0a8 (night courses)

var pair := -1                      # preset pair of the current segment
var weight := 0                     # A->B blend, 0..4096
var dirs: Array[Vector3i] = [Vector3i.ZERO, Vector3i.ZERO, Vector3i.ZERO]
var colours: Array[Vector3i] = [Vector3i.ZERO, Vector3i.ZERO, Vector3i.ZERO]
var ambient := Vector3i.ZERO
var flags := 0                      # preset +2 | _DAT_800ac0a8: bit 0 = headlights
## The presets as integers, read each tick by update (the JSON's dictionaries and floats were): per preset the three
## directions (9), the three colours x16 (9), the ambient x16 (3) and the flags.
var _packed: Array[PackedInt32Array] = []


static func from_course(d: Dictionary) -> CarLighting:
	var l := CarLighting.new()
	var cl: Dictionary = d["car_lighting"]
	l.presets = cl["presets"]
	l.ranges = cl["ranges"]
	l.weights = PackedInt32Array(cl["weights"])
	l.lanes = PackedInt32Array(cl["lanes"])
	l.headlights_always = cl["headlights_always"]
	for p: Dictionary in l.presets:
		var q := PackedInt32Array()
		for k in 3:
			for v in p["dirs"][k]:
				q.append(int(v))
		for k in 3:
			for v in p["colours"][k]:
				q.append(int(v) << 4)
		for v in p["ambient"]:
			q.append(int(v) << 4)
		q.append(int(p["flags"]))
		l._packed.append(q)
	return l


## FUN_800552ac: the ranges are sorted by decreasing first segment (racing direction); the binary search takes the
## last range starting at or above `seg`, which must also end at or below it. -1 when no range covers it.
func pair_at(seg: int) -> int:
	var n := 0
	while n < ranges.size() and int(ranges[n][0]) >= seg:
		n += 1
	if n == 0:
		return -1
	var r: Array = ranges[n - 1]
	if seg < int(r[1]):
		return -1
	return int(r[2])


## GTE INTPL / DPCS: ir + (fc - ir) * t, t in 4.12.
static func _intpl(ir: int, fc: int, t: int) -> int:
	return (ir * 4096 + (fc - ir) * t) >> 12


func _lane_word(i: int) -> int:
	return lanes[clampi(i, 0, lanes.size() - 1)]


func update(c: CarPhysics) -> void:
	var v := c.lat_norm * 8 + 0x2000
	var lane := (v + (0xfff if v < 0 else 0)) >> 12
	var sh := (lane * 3) & 31
	var sh1 := (lane * 3 + 3) & 31
	var frac := v & 0xfff
	var w0 := _lane_word(c.seg)
	var w1 := _lane_word(c.seg + 1)
	var across0 := _intpl(weights[(w0 >> sh) & 7], weights[(w0 >> sh1) & 7], frac)
	var across1 := _intpl(weights[(w1 >> sh) & 7], weights[(w1 >> sh1) & 7], frac)
	weight = _intpl(across0, across1, c.along_frac << 2)
	pair = pair_at(c.seg)
	var a := _packed[pair & 15]
	var b := _packed[(pair >> 4) & 15]
	var w := weight
	for k in 3:
		var o := k * 3
		dirs[k] = Vector3i(_intpl(a[o], b[o], w), _intpl(a[o + 1], b[o + 1], w), _intpl(a[o + 2], b[o + 2], w))
		o += 9
		colours[k] = Vector3i(_intpl(a[o], b[o], w), _intpl(a[o + 1], b[o + 1], w), _intpl(a[o + 2], b[o + 2], w))
	ambient = Vector3i(_intpl(a[18], b[18], w), _intpl(a[19], b[19], w), _intpl(a[20], b[20], w))
	flags = a[21] | (1 if headlights_always else 0)


## LLM = L * R (FUN_80090af0 in 0x8002d630): the light directions brought into the car's model space with the
## chassis rotation, so every part (wheels included, whatever their spin) is lit the same way as on the PS1.
## Returned as Godot-axis rows / 4096 for the car shader.
func light_rows(chassis_m: PackedInt32Array) -> Array[Vector3]:
	var m := chassis_m
	var rows: Array[Vector3] = []
	for k in 3:
		# row k of R4.mul(L, m), written out (each element >> 12 and saturated as MulMatrix does)
		var d := dirs[k]
		var r0 := clampi((d.x * m[0] + d.y * m[3] + d.z * m[6]) >> 12, -0x8000, 0x7fff)
		var r1 := clampi((d.x * m[1] + d.y * m[4] + d.z * m[7]) >> 12, -0x8000, 0x7fff)
		var r2 := clampi((d.x * m[2] + d.y * m[5] + d.z * m[8]) >> 12, -0x8000, 0x7fff)
		rows.append(Vector3(r0, -r1, -r2) / 4096.0)
	return rows


## LCM (columns = light colours) and BK, as the GTE's 4.12 values.
func colour_matrix() -> Basis:
	return Basis(Vector3(colours[0]) / 4096.0, Vector3(colours[1]) / 4096.0, Vector3(colours[2]) / 4096.0)


func back_colour() -> Vector3:
	return Vector3(ambient) / 4096.0
