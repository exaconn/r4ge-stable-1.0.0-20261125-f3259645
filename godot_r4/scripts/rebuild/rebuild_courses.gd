## data/courses (tools/godot_export.py export_courses / export_ai, tools/godot_course.py): per course 1, 3 ... 15
## (R4.BIN entry c; its VRAM: the TIMs of entry c - 1), course_NNNN/:
## - course.json: the path's segments (child 004: 60 bytes each from 0x808, s32 x, z at +8, u32 dist at +0x24, all
##   30 s16), its 32 x 32 grid, the race setup's start grid, bumps, reverb and side echo; the chunks; the car
##   lighting (child 005 presets, child 006 lanes, the setup's ranges, EXE 0x8009e208 weights); the far colour (EXE
##   0x800a3cf0); the sky's fade and objects (EXE 0x8009e3b0 / 0x8009e400); the visibility lists (child 000 p[2])
##   and the mirror's caps (child 009); the AI (racing line, setup 001; the GP / Extra Trial / demonstration / VS
##   rival setups);
## - the geometry (R4Course.geometry): chunkNNN.bin, billboards.json, course_NNNN.mtl and its pages (_tex);
## - the sky (child 001: dome and horizon panorama, _sky.bin and _sky_tex), the reflection page (_env.png).
class_name RebuildCourses
extends RefCounted

const COURSES := [1, 3, 5, 7, 9, 11, 13, 15]
const GP_SETUP_BASE := [0, 6, 2, 17, 1, 24, 10, 31]
const SCRIPT_SIZES := {0: 16, 1: 28, 3: 20, 4: 12, 5: 24, 6: 8, 7: 20, 8: 28, 9: 20, 10: 24, 11: 32, 12: 40, 14: 28,
		15: 36, 16: 36}


static func run(rb: R4Rebuild) -> bool:
	for k in COURSES.size():
		if not course(rb, k):
			return false
	return true


## The VRAM of course c: every TIM of entry c - 1, in the lab's order (its files' sorted paths).
static func vram_of(rb: R4Rebuild, entry: int) -> R4Vram:
	var list := []
	var root := "%04d" % entry
	for leaf in rb.arc.leaves():
		if leaf == root or leaf.begins_with(root + "/"):
			var t: Array = rb.tims(leaf)
			for i in t.size():
				list.append(["%s.tim%03d.tim" % [leaf, i], t[i]["data"]])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var v := R4Vram.new()
	for e: Array in list:
		v.load_tim(e[1])
	return v


static func course(rb: R4Rebuild, k: int) -> bool:
	var c: int = COURSES[k]
	var name := "course_%04d" % c
	var dir := "courses/%s/" % name
	var e := "%04d" % c
	var path_d := rb.arc.leaf(e + "/004")
	var segs := []
	for i in path_d.decode_s32(0x804):
		var o := 0x808 + i * 60
		var h := []
		for j in 30:
			h.append(path_d.decode_s16(o + 2 * j))
		segs.append({"h": h, "x": path_d.decode_s32(o + 8), "z": path_d.decode_s32(o + 12), "dist": path_d.decode_u32(o + 0x24)})
	var grid := []
	for i in 1024:
		grid.append(path_d.decode_s16(4 + 2 * i))
	var tables := RebuildSetups.segment_tables(rb, k)
	var meta := {"course": c, "segments": segs, "start_grid": RebuildSetups.start_grid(rb, k), "grid32": grid}
	var jf := {}
	for t: Dictionary in tables["bump_forward"]:
		jf[str(t["segment"])] = t["value"]
	var jr := {}
	for t: Dictionary in tables["bump_reverse"]:
		jr[str(t["segment"])] = t["value"]
	meta["jumps_forward"] = jf
	meta["jumps_reverse"] = jr
	meta["reverb_depth"] = tables["reverb_depth"].map(func(t): return [t["seg_from"], t["seg_to"], t["value"]])
	meta["side_echo"] = tables["side_echo"].map(func(t): return [t["seg_from"], t["seg_to"], t["value"]])
	# the geometry
	var vram := vram_of(rb, c - 1)
	var d0 := rb.arc.leaf(e + "/000")
	var g := R4Course.geometry(d0, segs, vram)
	var chunks := []
	for ch: Dictionary in g["chunks"]:
		var fn := "%s_chunk%03d.bin" % [name, ch["index"]]
		rb.write_bytes(dir + fn, ch["mesh"])
		chunks.append({"file": fn, "sections": ch["sections"], "runs": ch["runs"]})
	meta["chunks"] = chunks
	rb.write_json(dir + name + "_billboards.json", g["billboards"])
	var mats: Dictionary = g["mats"]
	var mtl := ""
	var keys := mats.keys()
	keys.sort()
	var written := {}
	for m: String in keys:
		var page: String = mats[m]
		mtl += "newmtl %s\nKd 1 1 1\nmap_Kd %s_tex/%s.png\n\n" % [m, name, page]
		if not written.has(page):
			written[page] = true
			rb.write_png(dir + "%s_tex/%s.png" % [name, page], vram.page_image(page.substr(2, 4).hex_to_int(), page.substr(9, 4).hex_to_int()))
	rb.write_text(dir + name + ".mtl", mtl)
	_sky(rb, c, name, dir, vram)
	rb.write_png(dir + name + "_env.png", vram.page_image(0x2a, 0x1feb))
	meta["car_lighting"] = _car_lighting(rb, c, k, tables)
	meta["far_colour"] = [rb.exe_bytes(0x800a3cf0 + 12 * k, 4).decode_s32(0), rb.exe_bytes(0x800a3cf4 + 12 * k, 4).decode_s32(0),
			rb.exe_bytes(0x800a3cf8 + 12 * k, 4).decode_s32(0)]
	meta["sky"] = _sky_tables(rb, k)
	# the visibility lists (p[2]: blocks x 8 pointers from 0x50, u32 n then n u16) and the mirror's caps (child 009)
	var nb := d0.decode_u32(0) & 0x1fffffff
	var vis := []
	var caps := []
	var d9 := rb.arc.leaf(e + "/009")
	for b in nb:
		var hs := []
		for hd in 8:
			var p := d0.decode_u32(0x50 + b * 32 + 4 * hd)
			var l := []
			for j in d0.decode_u32(p):
				l.append(d0.decode_u16(p + 4 + 2 * j))
			hs.append(l)
		vis.append(hs)
		caps.append(Array(d9.slice(b * 8, b * 8 + 8)))
	meta["visibility"] = vis
	meta["mirror_cap"] = caps
	meta["ai"] = _ai(rb, k)
	rb.write_json(dir + "course.json", meta)
	return true


## godot_course.export_sky: child 001's objects (the script-stream walker: types 1, 7, 11), r4mesh, and their pages.
static func _sky(rb: R4Rebuild, c: int, name: String, dir: String, vram: R4Vram) -> void:
	var d := rb.arc.leaf("%04d/001" % c)
	var n := d.decode_s32(0)
	var ents := []
	var bounds := {d.size(): true}
	for i in n:
		var en := [d.decode_s32(4 + i * 12), d.decode_s32(8 + i * 12), d.decode_s32(12 + i * 12)]
		ents.append(en)
		bounds[en[0]] = true
		bounds[en[2]] = true
	var bl := bounds.keys()
	bl.sort()
	var surfaces := {}
	var order := []
	var pages := {}
	for en: Array in ents:
		var vp: int = en[0]
		var vc: int = en[1]
		var pp: int = en[2]
		var verts := []
		for j in vc:
			verts.append([d.decode_s16(vp + 8 * j), d.decode_s16(vp + 8 * j + 2), d.decode_s16(vp + 8 * j + 4)])
		for grp: Array in chain(d, pp):
			var t: int = grp[0]
			if not t in [1, 7, 11]:
				continue
			for o: int in grp[1]:
				var idx := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4)]
				if idx.max() >= vc:
					continue
				var cols := []
				var uo := 20
				var code := 0
				if t == 1:
					var w := d.decode_u32(o + 8)
					cols = [_rgb(w), _rgb(w), _rgb(w)]
					uo = 12
					code = d[o + 11]
				else:
					for j in 3:
						cols.append(_rgb(d.decode_u32(o + 8 + 4 * j)))
					code = d[o + 19]
				var clut := d.decode_u16(o + uo + 2)
				var tpage := d.decode_u16(o + uo + 6)
				var uv := [[d[o + uo], d[o + uo + 1]], [d[o + uo + 4], d[o + uo + 5]], [d[o + uo + 8], d[o + uo + 9]]]
				var m := ""
				if t == 7:
					m = "sky_glow"
					uv = [[0, 0], [0, 0], [0, 0]]
				else:
					m = "tp%04x_cl%04x" % [tpage, clut]
					pages[m] = [tpage, clut]
					if code & 2 and (tpage >> 5 & 3) == 2:
						m += "_sub"
				if not surfaces.has(m):
					surfaces[m] = [[], [], [], []]
					order.append(m)
				var s: Array = surfaces[m]
				for j in 3:
					var v: Array = verts[idx[j]]
					s[0].append([v[0], -v[1], -v[2]])
					s[1].append([uv[j][0] / 256.0, uv[j][1] / 256.0])
					s[2].append(cols[j])
					s[3].append(0)
	var arr := []
	for m: String in order:
		arr.append([m] + surfaces[m])
	rb.write_bytes(dir + name + "_sky.bin", R4Course.mesh(arr))
	for m: String in pages:
		rb.write_png(dir + "%s_sky_tex/%s.png" % [name, m], vram.page_image(pages[m][0], pages[m][1]))


## parse_chain of r4_course_objects.py with SCRIPT_SIZES (one size a type): [[type, [record offsets]]].
static func chain(d: PackedByteArray, pp: int) -> Array:
	var out := []
	var o := pp
	while o + 4 <= d.size():
		var t := d.decode_u16(o)
		var k := d.decode_u16(o + 2)
		if t == 0 and k == 0:
			return out
		if not SCRIPT_SIZES.has(t):
			return out
		var sz: int = SCRIPT_SIZES[t]
		var recs := []
		for i in k:
			recs.append(o + 4 + i * sz)
		out.append([t, recs])
		o += 4 + sz * k
	return out


static func _rgb(w: int) -> Array:
	return [w & 0xff, w >> 8 & 0xff, w >> 16 & 0xff]


static func _car_lighting(rb: R4Rebuild, c: int, k: int, tables: Dictionary) -> Dictionary:
	var d5 := rb.arc.leaf("%04d/005" % c)
	var d6 := rb.arc.leaf("%04d/006" % c)
	var presets := []
	for i in d5.size() / 44:
		var o := i * 44
		var cols := []
		var dirs := []
		for j in 3:
			cols.append(Array(d5.slice(o + 4 + 4 * j, o + 7 + 4 * j)))
			dirs.append([d5.decode_s16(o + 0x10 + 8 * j), d5.decode_s16(o + 0x12 + 8 * j), d5.decode_s16(o + 0x14 + 8 * j)])
		presets.append({"flags": d5.decode_u16(o + 2), "colours": cols, "dirs": dirs,
				"ambient": Array(d5.slice(o + 0x28, o + 0x2b))})
	var lanes := []
	for i in d6.size() / 2:
		lanes.append(d6.decode_s16(2 * i))
	return {"presets": presets, "ranges": tables["lighting_presets"].map(func(t): return [t["seg_from"], t["seg_to"], t["value"]]),
			"weights": rb.exe_s16(0x8009e208 + 16 * k, 8), "lanes": lanes, "headlights_always": k in [2, 3, 4, 7]}


static func _sky_tables(rb: R4Rebuild, k: int) -> Dictionary:
	var out := []
	for base: int in [0x8009e3b0, 0x8009e400]:
		var p := rb.exe_bytes(base + 4 * k, 4).decode_u32(0)
		var pairs: Variant = null
		if p != 0:
			pairs = []
			while true:
				var b := rb.exe_bytes(p, 4)
				var seg := b.decode_s16(0)
				pairs.append([seg, b.decode_s16(2)])
				p += 4
				if seg >= 4096:
					break
		out.append(pairs)
	return {"fade": out[0], "objects": out[1]}


static func _ai(rb: R4Rebuild, k: int) -> Dictionary:
	var line_d := rb.arc.leaf("%04d/001" % (751 + k))
	var line := []
	for i in line_d.size() / 8:
		line.append([line_d.decode_s16(8 * i), line_d.decode_s16(8 * i + 2)])
	var ends: Array = GP_SETUP_BASE.duplicate()
	ends.sort()
	ends.append(GP_SETUP_BASE[7] + 7)
	var base: int = GP_SETUP_BASE[k]
	var count: int = ends[ends.find(base) + 1] - base
	var gp := []
	for j in count:
		gp.append(_setup(rb, 729 + 30 + base + j))
	var vs := []
	for lv in 4:
		vs.append(_setup(rb, 729 + 0x44 + 4 * k + lv))
	return {"line": line, "gp_setups": gp, "et_setup": _setup(rb, 729 + 100 + 2 * k), "demo_setup": _setup(rb, 729 + 0x74 + k),
			"vs_setups": vs}


static func _setup(rb: R4Rebuild, n: int) -> Dictionary:
	var d := rb.arc.leaf("%04d" % n)
	var rv := []
	for r in 7:
		var a := []
		for i in 24:
			a.append(d.decode_s16(48 * r + 2 * i))
		rv.append(a)
	var tp := []
	for r in 4:
		var a := []
		for i in 24:
			a.append(d.decode_s16(0x150 + 48 * r + 2 * i))
		tp.append(a)
	return {"entry": "%04d" % n, "rivals": rv, "templates": tp}
