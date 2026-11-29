## The lab's Wavefront exports the game still reads (tools/r4_course_objects.py export_list / export_bank /
## write_obj, copied by tools/godot_export.py copy_obj): the trophies, the R logo and the truck's objects, the same
## text (vertices x, -y, -z; UVs u / 256, 1 - v / 256 to 5 decimals; flat colours c / 128 to 3), their pages.
class_name RebuildObj
extends RefCounted

const SCRIPT_UV := {1: 12, 11: 20, 12: 24, 14: 16, 15: 20, 16: 20}


## A VRAM from the TIMs of `leaves` prefixes (each "NNNN": the leaf NNNN and the leaves under it), in the order given
## by `order`: "sorted" all of them sorted as the lab's file paths, "each" each prefix's sorted in turn.
static func vram(rb: R4Rebuild, prefixes: Array, each := false) -> R4Vram:
	var all := []
	for pre: String in prefixes:
		var list := []
		for leaf in rb.arc.leaves():
			if leaf == pre or leaf.begins_with(pre + "/"):
				var t: Array = rb.tims(leaf)
				for i in t.size():
					list.append(["%s.tim%03d.tim" % [leaf, i], t[i]["data"]])
		if each:
			list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		all.append_array(list)
	if not each:
		all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var v := R4Vram.new()
	for e: Array in all:
		v.load_tim(e[1])
	return v


## export_list (script streams): [obj text, materials]
static func list_obj(d: PackedByteArray, name: String) -> Array:
	var V := []
	var VT := []
	var F := PackedStringArray()
	var mats := {}
	var i := 0
	for en: Array in RebuildModels.entries(d):
		var vp: int = en[0]
		var vc: int = en[1]
		var base := V.size()
		for j in vc:
			V.append([d.decode_s16(vp + 8 * j), d.decode_s16(vp + 8 * j + 2), d.decode_s16(vp + 8 * j + 4)])
		F.append("g object_%03d\n" % i)
		for g: Array in RebuildModels.chain(d, en[2], en[3], RebuildModels.SCRIPT_SIZES):
			var t: int = g[0]
			for o: int in g[1]:
				if t == 6:
					continue
				if t == 7:
					var tri := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4)]
					if tri.max() >= vc:
						continue
					var m := "glow_%02x%02x%02x" % [d[o + 16], d[o + 17], d[o + 18]]
					mats[m] = ["rgb", [d[o + 16], d[o + 17], d[o + 18]]]
					F.append("usemtl %s\nf %s\n" % [m, " ".join(tri.map(func(j): return str(base + j + 1)))])
					continue
				if t in [5, 10]:
					var vv := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6)]
					if vv.max() < vc:
						var m := "flat_%02x%02x%02x" % [d[o + 16], d[o + 17], d[o + 18]]
						mats[m] = ["rgb", [d[o + 16], d[o + 17], d[o + 18]]]
						F.append("usemtl %s\nf %s\n" % [m, " ".join([0, 1, 3, 2].map(func(j): return str(base + vv[j] + 1)))])
					continue
				if t == 8:
					var vv := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6)]
					if vv.max() < vc:
						var rgb := []
						for kk in 3:
							var s := 0
							for j in 4:
								s += d[o + 8 + 4 * j + kk]
							rgb.append(s / 4)
						var m := "flat_%02x%02x%02x" % rgb
						mats[m] = ["rgb", rgb]
						F.append("usemtl %s\nf %s\n" % [m, " ".join([0, 1, 3, 2].map(func(j): return str(base + vv[j] + 1)))])
					continue
				if not t in [0, 1, 3, 4] and not SCRIPT_UV.has(t):
					continue
				var idx := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6)]
				if idx.max() >= vc:
					continue
				var order := [0, 1, 3, 2] if idx[2] != idx[3] else [0, 1, 2]
				if t in [3, 4]:
					var m := "light_%d" % t
					mats[m] = ["rgb", [200, 200, 120]]
					F.append("usemtl %s\nf %s\n" % [m, " ".join(order.map(func(j): return str(base + idx[j] + 1)))])
				elif t == 0:
					var m := "flat_%02x%02x%02x" % [d[o + 8], d[o + 9], d[o + 10]]
					mats[m] = ["rgb", [d[o + 8], d[o + 9], d[o + 10]]]
					F.append("usemtl %s\nf %s\n" % [m, " ".join(order.map(func(j): return str(base + idx[j] + 1)))])
				else:
					var u: int = o + SCRIPT_UV[t]
					var m := "tp%04x_cl%04x" % [d.decode_u16(u + 6), d.decode_u16(u + 2)]
					mats[m] = ["tex", [d.decode_u16(u + 6), d.decode_u16(u + 2)]]
					var tb := VT.size()
					VT.append_array([[d[u], d[u + 1]], [d[u + 4], d[u + 5]], [d[u + 8], d[u + 9]], [d[u + 10], d[u + 11]]])
					F.append("usemtl %s\nf %s\n" % [m, " ".join(order.map(func(j): return "%d/%d" % [base + idx[j] + 1, tb + j + 1]))])
		i += 1
	return [_obj_text(name, V, VT, F), mats]


## export_bank (model banks): [obj text, materials]
static func bank_obj(d: PackedByteArray, name: String) -> Array:
	var n := d.decode_u32(0)
	var vo := d.decode_u32(4)
	var no := d.decode_u32(8)
	var secs := []
	var ends := {vo: true, no: true, d.size(): true}
	for i in n:
		secs.append(d.decode_u32(12 + 4 * i))
		ends[secs[i]] = true
	var el := ends.keys()
	el.sort()
	var V := []
	for j in (no - vo) / 8:
		V.append([d.decode_s16(vo + 8 * j), d.decode_s16(vo + 8 * j + 2), d.decode_s16(vo + 8 * j + 4)])
	var VT := []
	var F := PackedStringArray()
	var mats := {}
	for k in secs.size():
		var s: int = secs[k]
		F.append("g model_%d\n" % k)
		var e := 0
		for x: int in el:
			if x > s:
				e = x - 4
				break
		var o := s
		while o < e:
			var t := d.decode_u16(o)
			var c := d.decode_u16(o + 2)
			o += 4
			for _i in c:
				var vi := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6)]
				if t == 3:
					var m := "tp%04x_cl%04x" % [d.decode_u16(o + 22), d.decode_u16(o + 18)]
					mats[m] = ["tex", [d.decode_u16(o + 22), d.decode_u16(o + 18)]]
					var tb := VT.size()
					VT.append_array([[d[o + 16], d[o + 17]], [d[o + 20], d[o + 21]], [d[o + 24], d[o + 25]], [d[o + 26], d[o + 27]]])
					F.append("usemtl %s\nf %s\n" % [m, " ".join([0, 1, 3, 2].map(func(j): return "%d/%d" % [vi[j] + 1, tb + j + 1]))])
					o += 32
				else:
					var m := "flat_%02x%02x%02x" % [d[o + 16], d[o + 17], d[o + 18]]
					mats[m] = ["rgb", [d[o + 16], d[o + 17], d[o + 18]]]
					F.append("usemtl %s\nf %s\n" % [m, " ".join([0, 1, 3, 2].map(func(j): return str(vi[j] + 1)))])
					o += 24
	return [_obj_text(name, V, VT, F), mats]


static func _obj_text(name: String, V: Array, VT: Array, F: PackedStringArray) -> String:
	var s := PackedStringArray(["# Ridge Racer Type 4 %s\nmtllib %s.mtl\n" % [name, name]])
	for v: Array in V:
		s.append("v %d %d %d\n" % [v[0], -v[1], -v[2]])
	for t: Array in VT:
		s.append("vt %.5f %.5f\n" % [t[0] / 256.0, 1.0 - t[1] / 256.0])
	s.append_array(F)
	return "".join(s)


## write_obj + copy_obj: the OBJ and MTL as `<dir><new>.obj / .mtl` (their references renamed), the pages in
## <dir><new>_tex.
static func write(rb: R4Rebuild, obj: Array, name: String, dir: String, new: String, pages: R4Vram) -> void:
	var mats: Dictionary = obj[1]
	var keys := mats.keys()
	keys.sort()
	var mtl := ""
	for m: String in keys:
		var e: Array = mats[m]
		if e[0] == "tex":
			rb.write_png(dir + "%s_tex/%s.png" % [new, m], pages.page_image(e[1][0], e[1][1]))
			mtl += "newmtl %s\nKd 1 1 1\nmap_Kd %s_tex/%s.png\n\n" % [m, new, m]
		else:
			mtl += "newmtl %s\nKd %s\n\n" % [m, " ".join((e[1] as Array).map(func(c): return "%.3f" % minf(c / 128.0, 1.0)))]
	_text(rb, dir + new + ".mtl", mtl)
	_text(rb, dir + new + ".obj", (obj[0] as String).replace("mtllib %s.mtl" % name, "mtllib %s.mtl" % new))


static func _text(rb: R4Rebuild, rel: String, s: String) -> void:
	rb.write_text(rel, s)
