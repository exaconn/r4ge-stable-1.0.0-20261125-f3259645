## data/intro (tools/godot_intro.py): intro.json (per race setup 0751-0758, child 003: the GP intro's cameras per
## team, 16 keys of 40 bytes from t * 0x280; the race queens' poses at 0xa20; the TV cameras from 0xc20; the second
## queen of each course, EXE 0x800a0018), the five race queens' models (R4.BIN 0853 ... 0861, model 0) and their
## pages (VRAM: the TIMs of the entry after).
class_name RebuildIntro
extends RefCounted


static func run(rb: R4Rebuild) -> bool:
	var second := rb.exe_s16(0x800a0018, 8)
	var cams := []
	var queens := []
	var tv := []
	for k in 8:
		var d := rb.arc.leaf("%04d/003" % (751 + k))
		var ct := []
		var qt := []
		for t in 4:
			var keys := []
			for j in 16:
				keys.append(_key(d, t * 0x280 + j * 40))
			ct.append(keys)
			qt.append([_pose(d, 0xa20 + t * 0x80), _pose(d, 0xa20 + t * 0x80 + 0x40)])
		cams.append(ct)
		queens.append(qt)
		tv.append(_tv(d))
	rb.write_json("intro/intro.json", {"cameras": cams, "queens": queens, "second_queen": second.map(func(s): return s == 7),
			"tv_cameras": tv})
	for e in [853, 855, 857, 859, 861]:
		var used := {}
		var name := "queen_%04d" % e
		var files := RebuildModels.models(rb, rb.arc.leaf("%04d" % e), "intro/", name, used)
		DirAccess.rename_absolute(rb.out.path_join("intro/" + files[0]), rb.out.path_join("intro/%s.bin" % name))
		for f in files.slice(1):
			DirAccess.remove_absolute(rb.out.path_join("intro/" + f))
		var vram := R4Vram.new()
		for t: Dictionary in rb.tims("%04d" % (e + 1)):
			vram.load_tim(t["data"])
		for p: Array in used.keys():
			rb.write_png("intro/%s_tex/tp%04x_cl%04x.png" % [name, p[0], p[1]], vram.page_image(p[0], p[1]))
	return true


static func _key(d: PackedByteArray, o: int) -> Dictionary:
	return {"target": [d.decode_s32(o), d.decode_s32(o + 4), d.decode_s32(o + 8)], "pitch": d.decode_s16(o + 16),
			"yaw": d.decode_s16(o + 18), "roll": d.decode_s16(o + 20), "follow_car": d.decode_s32(o + 24) == 0,
			"distance": d.decode_s32(o + 28), "projection": d.decode_s32(o + 32), "time": d.decode_s32(o + 36)}


static func _pose(d: PackedByteArray, o: int) -> Dictionary:
	var cols := []
	var dirs := []
	for j in 3:
		cols.append(Array(d.slice(o + 0x18 + 4 * j, o + 0x1b + 4 * j)))
		dirs.append([d.decode_s16(o + 0x24 + 8 * j), d.decode_s16(o + 0x26 + 8 * j), d.decode_s16(o + 0x28 + 8 * j)])
	return {"pos": [d.decode_s32(o), d.decode_s32(o + 4), d.decode_s32(o + 8)],
			"rot": [d.decode_s16(o + 0x10), d.decode_s16(o + 0x12), d.decode_s16(o + 0x14)], "colours": cols, "dirs": dirs,
			"ambient": Array(d.slice(o + 0x3c, o + 0x3f))}


static func _tv(d: PackedByteArray) -> Array:
	var out := []
	var o := 0xc20
	while o + 0x44 <= d.size():
		var seg := d.decode_s16(o + 0x32)
		if seg == -1:
			break
		out.append({"mode": d.decode_u16(o + 0x30) & 15, "segment": seg,
				"pos": [d.decode_s32(o), d.decode_s32(o + 4), d.decode_s32(o + 8)],
				"angles": [d.decode_s32(o + 0x10), d.decode_s32(o + 0x14), d.decode_s32(o + 0x18)],
				"ramp": [d.decode_s16(o + 0x20), d.decode_s16(o + 0x22), d.decode_s16(o + 0x24)],
				"projection": d.decode_s32(o + 0x28), "tracking": d.decode_s32(o + 0x2c)})
		o += 0x44
	return out
