## data/gp/rules (tools/godot_gp_rules.py): the Grand Prix rules' presentation, R4.BIN 0931: its VRAM (002 TIM 0,
## the 003 TIM), the sprites', box's and gold's pages, the models (000: box, chevrons_2, chevrons_4), the trophy
## (001 list, tools/r4_tables.py export_list, as trophy.obj / .mtl), rules.json (the EXE's times, keys, boxes...).
class_name RebuildRules
extends RefCounted


static func run(rb: R4Rebuild) -> bool:
	var vram := R4Vram.new()
	vram.load_tim(rb.tims("0931/002")[0]["data"])
	vram.load_tim(rb.arc.leaf("0931/003"))
	rb.write_png("gp/rules/sprites.png", vram.page_image(0x9, 0x1ba4))
	rb.write_png("gp/rules/box.png", vram.page_image(0x9, 0x1b24))
	rb.write_png("gp/rules/gold.png", vram.page_image(0x6, (128 << 6) | (384 / 16)))
	var files := RebuildModels.models(rb, rb.arc.leaf("0931/000"), "gp/rules/", "rules", {})
	var names := ["box", "chevrons_2", "chevrons_4"]
	for i in files.size():
		if i < names.size():
			DirAccess.rename_absolute(rb.out.path_join("gp/rules/" + files[i]), rb.out.path_join("gp/rules/%s.bin" % names[i]))
	var name := "objects_0931_001"
	var obj := RebuildObj.list_obj(rb.arc.leaf("0931/001"), name)
	var mats: Dictionary = obj[1]
	var keys := mats.keys()
	keys.sort()
	var mtl := ""
	for m: String in keys:
		var e: Array = mats[m]
		if e[0] == "tex":
			mtl += "newmtl %s\nKd 1 1 1\nmap_Kd %s_tex/%s.png\n\n" % [m, name, m]
		else:
			mtl += "newmtl %s\nKd %s\n\n" % [m, " ".join((e[1] as Array).map(func(c): return "%.3f" % minf(c / 128.0, 1.0)))]
	RebuildObj._text(rb, "gp/rules/trophy.mtl", mtl)
	RebuildObj._text(rb, "gp/rules/trophy.obj", (obj[0] as String).replace(name + ".mtl", "trophy.mtl"))
	var sprites := []
	for k in 37:
		var b := rb.exe_bytes(0x8009e7bc + 12 * k, 12)
		var xy := b.decode_u32(0)
		var wh := b.decode_u32(4)
		var uv := b.decode_u32(8)
		sprites.append([xy & 0xffff, xy >> 16, wh & 0xffff, wh >> 16, uv & 0xff, uv >> 8 & 0xff])
	var i32 := func(a: int, n: int) -> Array:
		var bb := rb.exe_bytes(a, 4 * n)
		var o := []
		for j in n:
			o.append(bb.decode_s32(4 * j))
		return o
	rb.write_json("gp/rules/rules.json", {"page_times": rb.exe_s16(0x8009e6c8, 17),
			"camera_keys": range(9).map(func(k): return i32.call(0x8009e71c + 16 * k, 3)),
			"trophy_view": i32.call(0x8009e79c, 3), "end_view": i32.call(0x8009e7ac, 3), "start_angles": i32.call(0x800101c4, 3),
			"boxes": range(8).map(func(k): return rb.exe_s16(0x8001013c + 16 * k, 3)),
			"chevrons": [0x8009e6ec, 0x8009e6fc, 0x8009e70c].map(func(a): return rb.exe_s16(a, 3)),
			"trophy": rb.exe_s16(0x8009ea68, 3), "arrows_x": rb.exe_s16(0x8009ea50, 11), "sprites": sprites,
			"projection": 290, "centre": [160, 176]})
	return true
