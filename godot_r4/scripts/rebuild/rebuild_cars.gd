## data/cars (tools/godot_export.py export_cars, export_wheels_medium / low, export_fix_variants, --lods,
## export_decals, export_paint_atlas; tools/r4_car2obj.py textures and paint; R4Car): every car of the four teams
## (entries 0018-0337), the street versions (0338-0657) whose child 000 / 001 / 002 are new, the PAC-MAN (0517):
## car_NNNN/ car.json, the textures (car_NNNN_tex: one per CLUT of the page, a street car's palette block painted in
## colour 1), the mesh parts (full, _med and _low wheels, _orig wheels, lod1 / lod2, a street car's decal laid on its
## body), the lights' list and pictures (lights_tex), a street car's paint (page_idx.png, its swatches); index.json,
## paint_atlas.png, decals/decal_NN.png.
class_name RebuildCars
extends RefCounted

const TEAMS := ["DRT", "MMM", "PRC", "RTS"]
const TEAM_NAMES := ["Dig Racing Team", "Racing Club Micro Mouse Mappy", "Pac Racing Club", "Racing Team Solvalou"]
const MAKERS := ["Assoluto", "Lizard", "Terrazi", "Age Solo"]
const STREET_FIRST := 338
const BONUS_PACMAN := "0517"
const STREET_DECAL := ["clut_1018"]


static func run(rb: R4Rebuild) -> bool:
	var tiers := Array(rb.exe_bytes(0x8009e1b4, 20))
	var choices := Array(rb.exe_bytes(0x8009e1c8, 64))
	var atlas_b := rb.arc.leaf("0912").slice(0, 128 * 180 * 2)
	var names := {}
	for i in range(18, 658):
		var d0 := rb.arc.leaf("%04d/000" % i)
		names["%04d" % i] = d0.slice(0x1f5, 0x200).get_string_from_ascii()
	var extra_names := {}
	for m in 4:
		extra_names[names["%04d" % (18 + m * 20 + 19)]] = true
	var index := []
	var street_seen := {}
	var team_tunings := {}
	for i in range(18, 658):
		var k := "%04d" % i
		var kk := (i - 18) % 320
		var team := kk / 80
		var maker := (kk / 20) % 4
		var car := kk % 20
		var street := i >= STREET_FIRST and k != BONUS_PACMAN
		var d0 := rb.arc.leaf(k + "/000")
		var d1 := rb.arc.leaf(k + "/001")
		var d2 := rb.arc.leaf(k + "/002")
		if street:
			var sig := d0 + d1 + d2
			if street_seen.has(sig):
				continue
			street_seen[sig] = k
		var name := "car_" + k
		var dir := "cars/%s/" % name
		var raw := rb.arc.leaf(k + "/004").slice(0, 32768)
		raw.resize(32768)
		var page := raw.duplicate()
		var special := car == 19 and team >= 2
		var paint_choices: Variant = null
		if not special:
			paint_choices = []
			for c in range(1, 17):
				paint_choices.append(_paint_block(atlas_b, tiers, choices, maker, car, c)[1])
		if i >= STREET_FIRST and not special:
			var blk: Array = _paint_block(atlas_b, tiers, choices, maker, car, 1)
			for r in 20:
				for c in 16:
					page.encode_u16(((216 + r) * 64 + 48 + c) * 2, blk[0][r][c])
		# the textures (every CLUT of the car's textured polygons)
		for m: String in _cluts(d2):
			rb.write_png(dir + "%s_tex/%s.png" % [name, m], R4Car.page_image(page, m.substr(5).hex_to_int()))
		var drop := STREET_DECAL if street else []
		_parts(rb, R4Car.mesh_parts(d2, page, {"drop": drop}), dir, name, "")
		_parts(rb, R4Car.mesh_parts(d2, page, {"drop": drop, "segments": 16, "wheels_only": true}), dir, name, "_med")
		_parts(rb, R4Car.mesh_parts(d2, page, {"drop": drop, "segments": 12, "wheels_only": true}), dir, name, "_low")
		var gears := []
		for g in 7:
			var a := []
			for j in 30:
				a.append(d0.decode_s16(4 + g * 60 + 2 * j))
			gears.append(a)
		var engine := []
		for j in 16:
			engine.append(d0.decode_s16(0x1c8 + 2 * j))
		var chassis := []
		for j in 5:
			chassis.append(d1.decode_s16(2 * j))
		chassis.append_array([d1[10], d1[11]])
		var cj := {"entry": k, "name": "PAC-MAN" if k == BONUS_PACMAN else names[k], "top_gear": d0.decode_s32(0),
				"gears": gears, "engine": engine, "max_speed_kmh": d0.decode_s16(0x1f0), "gp_stage": d0[0x1f3] + 1,
				"chassis": chassis, "team": null if street else TEAM_NAMES[team], "maker": MAKERS[maker],
				"gp_target_frames": [d0.decode_s32(0x1e8), d0.decode_s32(0x1ec)], "light_rgbc": Array(d1.slice(12, 15)),
				"lights": _lights(rb, rb.arc.leaf(k + "/003"), raw, dir), "bonus": k == BONUS_PACMAN, "street": street}
		if street and paint_choices != null and not (paint_choices as Array).is_empty():
			cj["paint"] = _paint(rb, d2, raw, atlas_b, paint_choices, dir)
		if not street and k != BONUS_PACMAN:
			var key := [cj["name"], d0]
			if not team_tunings.has(key):
				team_tunings[key] = TEAMS[team]
		var tuning: String = TEAMS[team]
		if street or k == BONUS_PACMAN:
			tuning = "EXTRA" if extra_names.has(cj["name"]) else team_tunings.get([cj["name"], d0], "EXTRA")
		rb.write_json(dir + "car.json", cj)
		index.append({"entry": k, "name": cj["name"], "stage": cj["gp_stage"], "grip": engine[5],
				"max_speed_kmh": cj["max_speed_kmh"], "maker": cj["maker"], "team": "" if street else TEAMS[team],
				"bonus": cj["bonus"], "street": street, "tuning": tuning})
		# what OPTIONS > Fixes turns back, the simplified bodies
		_parts(rb, R4Car.mesh_parts(d2, page, {"wheels_only": true, "original": true}), dir, name, "_orig")
		if street:
			var dec := R4Car.mesh_parts(d2, page, {"keep": STREET_DECAL})
			if dec.has("decal"):
				var body := FileAccess.get_file_as_bytes(rb.out.path_join(dir + name + "_body.bin"))
				rb.write_bytes(dir + name + "_decal.bin", R4Car.conform_decal(dec["decal"], body))
		_parts(rb, R4Car.mesh_parts(d2, page, {"drop": drop, "lods": true}), dir, name, "")
	# a team car's painted version (slots 0-18: entry + 320, same 000 / 001, its mesh with the decal square)
	for c: Dictionary in index:
		var e := int(c["entry"])
		if e < STREET_FIRST and (e - 18) % 20 != 19:
			var s := "%04d" % (e + 320)
			var sig := rb.arc.leaf(s + "/000") + rb.arc.leaf(s + "/001") + rb.arc.leaf(s + "/002")
			var se: String = street_seen.get(sig, "")
			if se != "" and FileAccess.file_exists(rb.out.path_join("cars/car_%s/page_idx.png" % se)):
				c["paint_entry"] = se
	rb.write_json("cars/index.json", index)
	# the paint atlas (0912, 128 x 180 colours, 0 transparent), the Garage's sample decals (0676 TIMs 0-23)
	var px := PackedByteArray()
	px.resize(128 * 180 * 4)
	for j in 128 * 180:
		var c := R4Rebuild.c15(atlas_b.decode_u16(2 * j))
		px[4 * j] = c[0]
		px[4 * j + 1] = c[1]
		px[4 * j + 2] = c[2]
		px[4 * j + 3] = c[3]
	rb.write_png("cars/paint_atlas.png", R4Rebuild.rgba(128, 180, px))
	for n in 24:
		var t := rb.tim_image("0676", n)
		var pg := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		pg.blit_rect(t, Rect2i(0, 0, t.get_width(), t.get_height()), Vector2i.ZERO)
		rb.write_png("cars/decals/decal_%02d.png" % n, pg)
	return true


## The parts R4Car.mesh_parts made, written as <name>_<part><suffix>.bin.
static func _parts(rb: R4Rebuild, parts: Dictionary, dir: String, name: String, suffix: String) -> void:
	for p: String in parts:
		rb.write_bytes(dir + "%s_%s%s.bin" % [name, p, suffix], parts[p])


## The CLUT materials of a car's textured polygons (every section).
static func _cluts(d: PackedByteArray) -> Array:
	var n := d.decode_u32(0)
	var vo := d.decode_u32(4)
	var no := d.decode_u32(8)
	var nv := (no - vo) / 8
	var nn := (d.size() - no) / 8
	var secs := []
	for i in n:
		secs.append(d.decode_u32(12 + 4 * i))
	secs.append(vo)
	var out := {}
	for s in n:
		var o: int = secs[s]
		var end: int = secs[s + 1] - 4
		while o < end:
			var t := d.decode_u16(o)
			var c := d.decode_u16(o + 2)
			o += 4
			for _i in c:
				var ok := true
				for j in 4:
					if d.decode_u16(o + 2 * j) >= nv or d.decode_u16(o + 8 + 2 * j) >= nn:
						ok = false
				if t == 3 and ok:
					out["clut_%04x" % d.decode_u16(o + 18)] = true
				o += 24 if t == 2 else 32
	return out.keys()


## r4_car2obj.paint_block: the 20 x 16 block of paint colour `colour` (1..16) and its place in the atlas.
static func _paint_block(atlas: PackedByteArray, tiers: Array, choices: Array, maker: int, car: int, colour: int) -> Array:
	var b: int = choices[maker * 16 + colour - 1]
	var t: int = tiers[car]
	var tier := 60 if t > 3 and t < 7 else (120 if t >= 7 else 0)
	var y := (b >> 3) * 20 + tier
	var x := (b & 7) * 16
	var blk := []
	for r in 20:
		var row := []
		for c in 16:
			row.append(atlas.decode_u16(((y + r) * 128 + x + c) * 2))
		blk.append(row)
	return [blk, {"atlas_x": 832 + x, "atlas_y": y, "block": b, "tier": tier}]


## export_car_paint: page_idx.png, the 16 colours' blocks, the painted rows, and each colour's swatch.
static func _paint(rb: R4Rebuild, d2: PackedByteArray, raw: PackedByteArray, atlas: PackedByteArray, choices: Array, dir: String) -> Dictionary:
	rb.write_png(dir + "page_idx.png", R4Car.index_image(raw))
	var blocks := []
	for c: Dictionary in choices:
		blocks.append([int(c["atlas_x"]) - 832, int(c["atlas_y"])])
	var pal := []
	for b: Array in blocks:
		var p := []
		for r in 20:
			var row := []
			for i in 16:
				row.append(atlas.decode_u16(((b[1] + r) * 128 + b[0] + i) * 2))
			p.append(row)
		pal.append(p)
	var use: Array = R4Car.paint_use(d2, raw)
	var best := -2
	var br := 0
	var bi := 0
	for r in 20:
		for i in 16:
			var varies := false
			for c in pal.size():
				if pal[c][r][i] != pal[0][r][i]:
					varies = true
			var v: int = use[r][i] if varies else -1
			if v > best:
				best = v
				br = r
				bi = i
	var sw := []
	for c in pal.size():
		var v: int = pal[c][br][bi]
		sw.append("%02x%02x%02x" % [(v & 31) << 3, (v >> 5 & 31) << 3, (v >> 10 & 31) << 3])
	return {"blocks": blocks, "rows": [216, 236], "column": 48, "swatches": sw}


## export_car_lights: car child 003's 7 (or 12) lists, their textured quads' pictures (the car's own page, unpainted).
static func _lights(rb: R4Rebuild, d: PackedByteArray, raw: PackedByteArray, dir: String) -> Array:
	var lists := []
	var pages := {}
	for en: Array in RebuildModels.entries(d):
		var vp: int = en[0]
		var vc: int = en[1]
		var verts := []
		for j in vc:
			verts.append([d.decode_s16(vp + 8 * j), d.decode_s16(vp + 8 * j + 2), d.decode_s16(vp + 8 * j + 4)])
		var e := {"verts": verts, "points": [], "sections": [], "quads": [], "gquads": []}
		for g: Array in RebuildModels.chain(d, en[2], en[3], RebuildModels.SCRIPT_SIZES):
			var t: int = g[0]
			for o: int in g[1]:
				if t == 6:
					e["points"].append([d.decode_s16(o), d.decode_s16(o + 2), d.decode_s16(o + 4), d.decode_u16(o + 6), d.decode_s8(o + 7)])
				elif t == 4:
					e["sections"].append([d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6), d.decode_s8(o + 9)])
				elif t == 3:
					e["gquads"].append({"v": [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6)],
							"c": [d.decode_u16(o + 8), d.decode_u16(o + 10), d.decode_u16(o + 12), d.decode_u16(o + 14)]})
				elif t == 1:
					var tex := "tp%04x_cl%04x" % [d.decode_u16(o + 18), d.decode_u16(o + 14)]
					pages[tex] = true
					e["quads"].append({"v": [d.decode_u16(o), d.decode_u16(o + 2), d.decode_u16(o + 4), d.decode_u16(o + 6)],
							"uv": [d[o + 12], d[o + 13], d[o + 16], d[o + 17], d[o + 20], d[o + 21], d[o + 22], d[o + 23]],
							"tex": tex, "b": d.decode_s8(o + 25)})
		lists.append(e)
	for t: String in pages:
		rb.write_png(dir + "lights_tex/%s.png" % t, R4Car.page_image(raw, t.right(4).hex_to_int()))
	return lists
