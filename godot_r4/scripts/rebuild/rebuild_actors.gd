## The courses' actors (tools/godot_actors.py): course_NNNN_actors.json (child 007's actors and keyframes, child
## 003's objects, the models' files, the EXE's colour tables, lap frames, model lights and contrail colours; child
## 010's fireworks), the model bank (child 002) as course_NNNN_model_K.bin, their pages into course_NNNN_tex.
class_name RebuildActors
extends RefCounted


static func run(rb: R4Rebuild) -> bool:
	for k in RebuildCourses.COURSES.size():
		_course(rb, k)
	return true


static func _course(rb: R4Rebuild, k: int) -> void:
	var c: int = RebuildCourses.COURSES[k]
	var name := "course_%04d" % c
	var dir := "courses/%s/" % name
	var e := "%04d/" % c
	var d7 := rb.arc.leaf(e + "007")
	var n := d7.decode_s32(0)
	var recs := []
	for i in n:
		var r := []
		for j in 12:
			r.append(d7.decode_s32(4 + i * 48 + 4 * j))
		recs.append(r)
	var ko := 4 + n * 48
	var keys := []
	for i in (d7.size() - ko) / 36:
		var o := ko + i * 36
		var kk := []
		for j in 6:
			kk.append(d7.decode_s32(o + 4 * j))
		for j in 3:
			kk.append(d7.decode_s16(o + 0x1c + 2 * j))
		keys.append(kk)
	var used := {}
	var objs := _objects(rb.arc.leaf(e + "003"), used)
	var mods := RebuildModels.models(rb, rb.arc.leaf(e + "002"), dir, name, used)
	var vram := RebuildCourses.vram_of(rb, c - 1)
	var pairs := used.keys()
	pairs.sort()
	for p: Array in pairs:
		var rel := dir + "%s_tex/tp%04x_cl%04x.png" % [name, p[0], p[1]]
		if not FileAccess.file_exists(rb.out.path_join(rel)):
			rb.write_png(rel, vram.page_image(p[0], p[1]))
	var lights := []
	for i in 3:
		lights.append(rb.exe_s16(0x800a4180 + 24 * k + 8 * i, 3))
	var data := {"actors": recs, "keys": keys, "objects": objs, "models": mods,
			"colour_tables": [_u32s(rb, 0x8009e448, 64), _u32s(rb, 0x8009e548, 64), _u32s(rb, 0x8009e648, 32)],
			"lap_frames": {"counts": _s32s(rb, 0x800a3e94, 15), "frames": _s32s(rb, 0x800a3ed0, 180)},
			"model_lights": lights,
			"contrail_colours": [Array(rb.exe_bytes(0x800a4240, 3)), Array(rb.exe_bytes(0x800a4244, 3))]}
	if rb.arc.has(e + "010"):
		data["fireworks"] = _fireworks(rb.arc.leaf(e + "010"))
	rb.write_json(dir + name + "_actors.json", data)


static func _u32s(rb: R4Rebuild, a: int, n: int) -> Array:
	var b := rb.exe_bytes(a, 4 * n)
	var out := []
	for i in n:
		out.append(b.decode_u32(4 * i))
	return out


static func _s32s(rb: R4Rebuild, a: int, n: int) -> Array:
	var b := rb.exe_bytes(a, 4 * n)
	var out := []
	for i in n:
		out.append(b.decode_s32(4 * i))
	return out


## Child 003's objects (godot_actors.objects): their vertices, polygons and points.
static func _objects(d: PackedByteArray, used: Dictionary) -> Array:
	var out := []
	for en: Array in RebuildModels.entries(d):
		var vp: int = en[0]
		var vc: int = en[1]
		var verts := []
		for j in vc:
			verts.append([d.decode_s16(vp + 8 * j), d.decode_s16(vp + 8 * j + 2), d.decode_s16(vp + 8 * j + 4)])
		var polys := []
		var points := []
		for g: Array in RebuildModels.chain(d, en[2], en[3], RebuildModels.SIZES):
			var t: int = g[0]
			var sz: int = g[2]
			for o: int in g[1]:
				if t == 6:
					points.append([d.decode_s16(o), d.decode_s16(o + 2), d.decode_s16(o + 4), d.decode_u16(o + 6)])
					continue
				if t == 7:
					var tri := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4)]
					var cs := []
					for j in 3:
						cs.append(Array(d.slice(o + 8 + 4 * j, o + 11 + 4 * j)))
					if tri.max() < vc:
						polys.append({"t": 7, "v": tri, "cs": cs, "code": d[o + 11], "bias": 0})
					continue
				var idx := [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6)]
				if idx.max() >= vc:
					continue
				var p := {"t": t, "v": idx, "c": Array(d.slice(o + 8, o + 11)), "code": d[o + 11]}
				if t == 0:
					p["bias"] = d.decode_s8(o + 13)
					p["phase"] = d[o + 12]
				else:
					var clut := d.decode_u16(o + 14)
					var tpage := d.decode_u16(o + 18)
					p["uv"] = [[d[o + 12], d[o + 13]], [d[o + 16], d[o + 17]], [d[o + 20], d[o + 21]], [d[o + 22], d[o + 23]]]
					p["m"] = "tp%04x_cl%04x" % [tpage, clut]
					p["phase"] = d[o + 0x18]
					p["bias"] = d.decode_s8(o + 0x19)
					used[[tpage, clut]] = true
					var win := d.decode_u32(o + 0x1c)
					if t == 2 and win >> 24 == 0xe2:
						p["m"] += "_w%05x" % (win & 0xfffff)
					elif sz >= 32:
						p["centre"] = [d.decode_s16(o + 0x1c), d.decode_s16(o + 0x1e), d.decode_s16(o + 0x1a)]
				polys.append(p)
		out.append({"v": verts, "polys": polys, "points": points})
	return out


static func _fireworks(d: PackedByteArray) -> Dictionary:
	var base := 0xb824 + 2 * 5 * 255 * 20
	var out := []
	for i in 18:
		var p := base + d.decode_s32(base + 4 * i)
		var script := []
		while true:
			var w := d.decode_u32(p)
			var f := d.decode_s32(p + 4)
			script.append([w & 0xff, w >> 8 & 0xff, w >> 16 & 0xff, f])
			p += 8
			if f == -1:
				break
		out.append(script)
	var head := []
	var tail := []
	for i in out.size():
		(head if i % 2 == 0 else tail).append(out[i])
	return {"head": head, "tail": tail}
