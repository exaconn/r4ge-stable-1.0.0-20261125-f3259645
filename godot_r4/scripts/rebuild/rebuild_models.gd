## Shared readers of the steps: the model banks (car mesh layout, tools/godot_actors.py models: u32 n, vertex and
## normal offsets, n section offsets; per section {u16 type, u16 count} groups of 24-byte flat (type 2) or 32-byte
## textured (type 3) quads, vertex and normal indices; written one r4mesh per model, with normals), and the stream
## walker's chain (tools/r4_course_objects.py parse_chain: the sizes chosen so that the chain ends where it should).
class_name RebuildModels
extends RefCounted

## r4_course_objects.py SIZES (static course objects) and SCRIPT_SIZES (animated-object streams)
const SIZES := {0: [16], 1: [28, 32], 2: [32, 36], 6: [8], 7: [20], 11: [32, 28]}
const SCRIPT_SIZES := {0: [16], 1: [28], 3: [20], 4: [12], 5: [24], 6: [8], 7: [20], 8: [28], 9: [20], 10: [24],
		11: [32], 12: [40], 14: [28], 15: [36], 16: [36]}


## The models of bank `d` written as `<dir><name>_model_K.bin`; their file names. `used` gets the (tpage, clut) pairs.
static func models(rb: R4Rebuild, d: PackedByteArray, dir: String, name: String, used: Dictionary) -> Array:
	var n := d.decode_u32(0)
	var vo := d.decode_u32(4)
	var no := d.decode_u32(8)
	var secs := []
	for i in n:
		secs.append(d.decode_u32(12 + 4 * i))
	secs.append(vo)
	var nv := (no - vo) / 8
	var nn := (d.size() - no) / 8
	var files := []
	for k in n:
		var surfaces := {}
		var order := []
		var o: int = secs[k]
		var end: int = secs[k + 1] - 4
		while o < end:
			var t := d.decode_u16(o)
			var c := d.decode_u16(o + 2)
			o += 4
			for _i in c:
				var size := 24 if t == 2 else 32
				var vi := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6)]
				var ni := [d.decode_u16(o + 8), d.decode_u16(o + 10), d.decode_u16(o + 12), d.decode_u16(o + 14)]
				if vi.max() >= nv or ni.max() >= nn:
					o += size
					continue
				var m := ""
				var uv := []
				var rgb := []
				var bias := 0
				if t == 3:
					var clut := d.decode_u16(o + 18)
					var tp := d.decode_u16(o + 22)
					m = "tp%04x_cl%04x" % [tp, clut]
					uv = [[d[o + 16], d[o + 17]], [d[o + 20], d[o + 21]], [d[o + 24], d[o + 25]], [d[o + 26], d[o + 27]]]
					rgb = [255, 255, 255]
					bias = d.decode_s8(o + 29)
					used[[tp, clut]] = true
				else:
					rgb = [d[o + 16], d[o + 17], d[o + 18]]
					m = "flat_%02x%02x%02x" % rgb
					uv = [[0, 0], [0, 0], [0, 0], [0, 0]]
					bias = d.decode_s8(o + 21)
				if not surfaces.has(m):
					surfaces[m] = [[], [], [], [], []]
					order.append(m)
				var s: Array = surfaces[m]
				for j in [0, 1, 3, 0, 3, 2]:
					var vp: int = vo + vi[j] * 8
					var np_: int = no + ni[j] * 8
					s[0].append([d.decode_s16(vp), -d.decode_s16(vp + 2), -d.decode_s16(vp + 4)])
					s[4].append([d.decode_s16(np_) / 4096.0, -d.decode_s16(np_ + 2) / 4096.0, -d.decode_s16(np_ + 4) / 4096.0])
					s[1].append([uv[j][0] / 256.0, uv[j][1] / 256.0])
					s[2].append(rgb)
					s[3].append(bias)
				o += size
		var arr := []
		for m: String in order:
			var s: Array = surfaces[m]
			arr.append([m, s[0], s[1], s[2], s[3], s[4]])
		var f := "%s_model_%d.bin" % [name, k]
		rb.write_bytes(dir + f, R4Course.mesh(arr))
		files.append(f)
	return files


## parse_chain: [[type, [record offsets], size]] of the chain at `pp` ending at `end` (the sizes of types 1, 2 and 11
## chosen so that it ends there; else the first that parses).
static func chain(d: PackedByteArray, pp: int, end: int, sizes: Dictionary) -> Array:
	var best: Variant = null
	for s1: int in sizes.get(1, [0]):
		for s2: int in sizes.get(2, [0]):
			for s11: int in sizes.get(11, [0]):
				var r := _walk(d, pp, {1: s1, 2: s2, 11: s11}, sizes)
				if r[0] != null and (r[1] == end or best == null):
					best = r[0]
				if r[0] != null and r[1] == end:
					return r[0]
	return best if best != null else []


static func _walk(d: PackedByteArray, o: int, choice: Dictionary, sizes: Dictionary) -> Array:
	var out := []
	while o + 4 <= d.size():
		var t := d.decode_u16(o)
		var k := d.decode_u16(o + 2)
		if t == 0 and k == 0:
			return [out, o + 4]
		if not sizes.has(t):
			return [null, o]
		var sz: int = choice.get(t, sizes[t][0])
		var recs := []
		for i in k:
			recs.append(o + 4 + i * sz)
		out.append([t, recs, sz])
		o += 4 + sz * k
	return [null, o]


## The ends of the entries' streams: each entry's {vertex pointer, count, polygon pointer} and the sorted bounds.
static func entries(d: PackedByteArray) -> Array:
	var n := d.decode_s32(0)
	var ents := []
	var bounds := {d.size(): true}
	for i in n:
		var e := [d.decode_s32(4 + i * 12), d.decode_s32(8 + i * 12), d.decode_s32(12 + i * 12)]
		ents.append(e)
		bounds[e[0]] = true
		bounds[e[2]] = true
	var bl := bounds.keys()
	bl.sort()
	var out := []
	for e: Array in ents:
		var end := d.size()
		for b: int in bl:
			if b > e[2]:
				end = b
				break
		out.append([e[0], e[1], e[2], end])
	return out
