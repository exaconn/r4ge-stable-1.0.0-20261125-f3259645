## data/gp/truck (tools/godot_truck.py): the delivery truck in its 16 liveries (team t, maker m: livery_t_m/): its
## models (0879/000 bank, model_K.bin) and its objects (0879/001 list, object_K.obj, objects.mtl), their pages from
## the livery's card VRAM (0863 + 4 t + m, child 000's TIMs), the palettes' unused magenta (0xfc1f) transparent;
## the captions (0863/001 TIM 0 through the font's palette); truck.json (the EXE's curves, layouts, sprites,
## timeline; the camera sequences of 0879/002, tools/r4_tables.py cameras).
class_name RebuildTruck
extends RefCounted


static func run(rb: R4Rebuild) -> bool:
	var bank := rb.arc.leaf("0879/000")
	var list := RebuildObj.list_obj(rb.arc.leaf("0879/001"), "x")
	for t in 4:
		for m in 4:
			var dir := "gp/truck/livery_%d_%d/" % [t, m]
			var used := {}
			var files := RebuildModels.models(rb, bank, dir, "truck", used)
			for k in files.size():
				DirAccess.rename_absolute(rb.out.path_join(dir + files[k]), rb.out.path_join(dir + "model_%d.bin" % k))
			var card := "%04d/000" % (863 + 4 * t + m)
			var vram := R4Vram.new()
			var tl: Array = rb.tims(card)
			for e in tl:
				vram.load_tim(e["data"])
			var pairs := used.keys()
			pairs.sort()
			for p: Array in pairs:
				rb.write_png(dir + "model_tex/tp%04x_cl%04x.png" % [p[0], p[1]], vram.page_image_keyed(p[0], p[1], 0xfc1f))
			var mats: Dictionary = list[1]
			var keys := mats.keys()
			keys.sort()
			var mtl := ""
			for mm: String in keys:
				var e: Array = mats[mm]
				if e[0] == "tex":
					rb.write_png(dir + "object_tex/%s.png" % mm, vram.page_image_keyed(e[1][0], e[1][1], 0xfc1f))
					mtl += "newmtl %s\nKd 1 1 1\nmap_Kd object_tex/%s.png\n\n" % [mm, mm]
				else:
					mtl += "newmtl %s\nKd %s\n\n" % [mm, " ".join((e[1] as Array).map(func(c): return "%.3f" % minf(c / 128.0, 1.0)))]
			RebuildObj._text(rb, dir + "objects.mtl", mtl)
			_split(rb, (list[0] as String).replace("mtllib x.mtl", "mtllib objects.mtl"), dir)
	var font: Dictionary = rb.tims("0658")[0]
	rb.write_png("gp/truck/captions.png", RebuildMenu._tim4(rb.tims("0863/001")[0]["data"], RebuildMenu._clut16(font["data"])))
	var seqs := _cameras(rb.arc.leaf("0879/002"))
	var cams := []
	for s: Array in seqs.slice(0, 3):
		var keep := []
		for i in s.size():
			var later := false
			for x: Dictionary in s.slice(i):
				if x["time_x6_frames"] > 0:
					later = true
			if i == 0 or later:
				keep.append(s[i])
		cams.append(keep)
	var data := {"light_dirs": [[0x1c1, -0xdf8, -0x79a], [0xb9a, -0xadb, 0x1e2], [-0xa4d, -0x642, 0xa86]],
			"light_colours": [[0x80, 0x80, 0x80], [0x40, 0x40, 0x40], [0x20, 0x20, 0x20]], "back_colour": [0x40, 0x40, 0x40],
			"doors": _curve(rb, 0x800a0f1c), "ramp_angle": _curve(rb, 0x800a0f28), "deck_z": _curve(rb, 0x800a0f34),
			"deck_y": _curve(rb, 0x800a0f40), "car_z": _curve(rb, 0x800a0f4c), "door_x": 192, "deck_length": [0xa9, 0xca],
			"long_deck": range(4).map(func(k): return _u32(rb, 0x800a1168 + 4 * k)),
			"sprites": range(32).map(func(i): return Array(rb.exe_bytes(0x800a0f80 + 4 * i, 4))),
			"heat_layouts": range(3).map(func(k): return _layout(rb, _u32(rb, 0x800a10d8 + 4 * k))),
			"team_layouts": range(4).map(func(k): return _layout(rb, _u32(rb, 0x800a1144 + 4 * k))),
			"timeline": rb.exe_s16(0x800a1154, 10), "bonus_mph": Array(rb.exe_bytes(0x8009f24c, 4)),
			"sequence_of_heat": Array(rb.exe_bytes(0x8009f9f4, 4)),
			"end_view": {"offset": rb.exe_s16(0x800a1178, 1) + rb.exe_s16(0x800a117c, 1) + rb.exe_s16(0x800a1180, 1),
				"angles": rb.exe_s16(0x800a1188, 3), "projection": rb.exe_bytes(0x800a1190, 4).decode_s32(0)},
			"cameras": cams}
	rb.write_json("gp/truck/truck.json", data)
	return true


static func _u32(rb: R4Rebuild, a: int) -> int:
	return rb.exe_bytes(a, 4).decode_u32(0)


static func _curve(rb: R4Rebuild, a: int) -> Array:
	var out := []
	while true:
		var b := rb.exe_bytes(a + 4 * out.size(), 4)
		out.append([b.decode_s16(0), b.decode_s16(2)])
		if b.decode_s16(2) < 0 or out.size() > 40:
			return out
	return out


static func _layout(rb: R4Rebuild, p: int) -> Array:
	var out := []
	while true:
		var e := rb.exe_s16(p + 8 * out.size(), 4)
		if e[2] < 0:
			return out
		out.append(e)
	return out


## camera_key of tools/r4_tables.py (44-byte keys), 24 a sequence of 0x420 bytes.
static func _cameras(d: PackedByteArray) -> Array:
	var out := []
	for b in d.size() / 0x420:
		var seq := []
		for k in 24:
			var o := b * 0x420 + k * 44
			seq.append({"target": [d.decode_s32(o), d.decode_s32(o + 4), d.decode_s32(o + 8)], "unread_0c": d.decode_s32(o + 12),
					"pitch": d.decode_s16(o + 0x10), "yaw": d.decode_s16(o + 0x12), "roll": d.decode_s16(o + 0x14),
					"follow_car": d.decode_s32(o + 0x18) == 0, "distance": d.decode_s32(o + 0x1c),
					"projection": d.decode_s32(o + 0x20), "time_x6_frames": d.decode_s32(o + 0x24),
					"cue_x12_frames": d.decode_s32(o + 0x28)})
		out.append(seq)
	return out


## split_obj: one OBJ per group (object_NNN), the MTL and the vertex lists shared.
static func _split(rb: R4Rebuild, text: String, dir: String) -> void:
	var lines := text.split("\n")
	if lines.size() > 0 and lines[lines.size() - 1] == "":
		lines.remove_at(lines.size() - 1)
	var mtl := PackedStringArray()
	var head := PackedStringArray()
	var groups := {}
	var order := []
	var cur := ""
	for l in lines:
		if l.begins_with("mtllib"):
			mtl.append(l)
		if l.begins_with("v ") or l.begins_with("vt ") or l.begins_with("vn "):
			head.append(l)
		if l.begins_with("g "):
			cur = l.split(" ", false)[1]
			groups[cur] = []
			order.append(cur)
		elif cur != "" and (l.begins_with("usemtl") or l.begins_with("f ") or l.begins_with("s ")):
			(groups[cur] as Array).append(l)
	for g: String in order:
		var k := g.get_slice("_", g.get_slice_count("_") - 1).to_int()
		RebuildObj._text(rb, dir + "object_%d.obj" % k, "\n".join(mtl + head + PackedStringArray(["g " + g]) + PackedStringArray(groups[g])) + "\n")
