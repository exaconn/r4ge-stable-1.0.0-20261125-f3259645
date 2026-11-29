## R4Rebuild against the Python tools' data (godot_r4/data, tools/rebuild_assets.sh): the steps given (all by
## default) rebuilt from the disc image into user://rebuild, then every file written compared with data/'s (through
## data/dedup.json): JSON the same content, PNG the same pixels (RGBA8), any other file the same bytes; and the files
## of data/ the steps make that were not written (EXPECTED: each step's folders and files).
## godot --headless --path godot_r4 -s res://tests/rebuild_test.gd [-- --steps tables,menu]
extends SceneTree

## the files of data/ each step makes (prefixes; "!" before one: left out, not from the disc)
const EXPECTED := {
	"tables": ["tables.json"],
	"menu": ["menu/", "!menu/menu_theme.tres", "!menu/options_theme.tres", "!menu/title_logo_r4ge"],
	"sound": ["sound/", "!sound/music/ch", "!sound/music/seq_"],
	"courses": ["courses/"],
	"intro": ["intro/"],
	"gp": ["gp/", "!gp/rules/", "!gp/truck/", "!gp/cards/hd_"],
	"truck": ["gp/truck/"],
	"rules": ["gp/rules/"],
	"cars": ["cars/", "!cars/car_0869", "!cars/car_0794", "!cars/custom_cars.json"],
	"custom": ["cars/car_0869", "cars/car_0794", "cars/custom_cars.json"],
}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var steps: Array = Array(a[a.find("--steps") + 1].split(",")) if a.has("--steps") else R4Rebuild.STEPS.keys()
	var out := ProjectSettings.globalize_path("user://rebuild")
	var rb := R4Rebuild.new(out)
	if not rb.open():
		print("FAIL: no disc")
		quit(1)
		return
	var failed := rb.run(steps)
	var fails := failed.size()
	var dedup: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dedup.json"))
	var written := {}
	_walk(out, "", written)
	var n := 0
	for rel: String in written:
		var res: String = "res://data/" + rel
		var ref: String = dedup.get(res, res)
		var why := _diff(out.path_join(rel), ref)
		n += 1
		if why != "":
			fails += 1
			if fails < 25:
				print("DIFF ", rel, ": ", why)
	# the files of data/ these steps make, not written
	var want := {}
	_walk(ProjectSettings.globalize_path("res://data"), "", want)
	for k: String in dedup:
		want[k.trim_prefix("res://data/")] = true
	var missing := 0
	for rel: String in want:
		if rel.ends_with(".import") or written.has(rel):
			continue
		for s: String in steps:
			if _expected(EXPECTED.get(s, []), rel):
				missing += 1
				if missing < 15 or OS.has_environment("ALL_MISSING"):
					print("MISSING ", rel)
				break
	fails += missing
	print("steps %s: %d files compared, %d missing, FAILS %d" % [steps, n, missing, fails])
	quit(1 if fails else 0)


static func _expected(pre: Array, rel: String) -> bool:
	var hit := false
	for p: String in pre:
		if p.begins_with("!") and rel.begins_with(p.substr(1)):
			return false
		if not p.begins_with("!") and rel.begins_with(p):
			hit = true
	return hit


static func _walk(base: String, rel: String, out: Dictionary) -> void:
	var d := base.path_join(rel)
	for f in DirAccess.get_files_at(d):
		out[rel.path_join(f) if rel != "" else f] = true
	for s in DirAccess.get_directories_at(d):
		_walk(base, rel.path_join(s) if rel != "" else s, out)


static func _diff(mine: String, ref: String) -> String:
	if mine.ends_with(".xa") and FileAccess.file_exists(ref.get_basename() + ".ogg"):
		# a song as the game's ADPCM (R4Rebuild): decoded, the Ogg's length (xa_music_test: the same samples as the disc)
		var frames := R4Disc.xa_decode(FileAccess.get_file_as_bytes(mine)).size() / 4
		var ogg := AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(ref.get_basename() + ".ogg"))
		return "" if absf(frames / 37800.0 - ogg.get_length()) < 0.05 else "length %f / %f" % [frames / 37800.0, ogg.get_length()]
	if mine.ends_with(".wav") and not FileAccess.file_exists(ref) and FileAccess.file_exists(ref.get_basename() + ".ogg"):
		# a song R4Rebuild writes as WAV (no Ogg Vorbis encoder in the game): the Ogg's length
		var wa := AudioStreamWAV.load_from_file(mine)
		var ob := AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(ref.get_basename() + ".ogg"))
		return "" if absf(wa.get_length() - ob.get_length()) < 0.05 else "length %f / %f" % [wa.get_length(), ob.get_length()]
	if not FileAccess.file_exists(ref):
		return "not in data/"
	match mine.get_extension():
		"json":
			# (R4Rebuild's songs are WAV where the Python's are Ogg)
			var text := FileAccess.get_file_as_string(mine)
			if mine.ends_with("game_music.json"):
				text = text.replace(".wav\"", ".ogg\"")
			var a: Variant = JSON.parse_string(text)
			var b: Variant = JSON.parse_string(FileAccess.get_file_as_string(ref))
			return "" if _same(a, b) else "content"
		"png":
			var a := Image.load_from_file(mine)
			var b := Image.load_from_file(ProjectSettings.globalize_path(ref))
			if a == null or b == null:
				return "unreadable"
			if a.get_size() != b.get_size():
				return "size %s / %s" % [a.get_size(), b.get_size()]
			a.convert(Image.FORMAT_RGBA8)
			b.convert(Image.FORMAT_RGBA8)
			return "" if a.get_data() == b.get_data() else "pixels"
	var mb := FileAccess.get_file_as_bytes(mine)
	var rb_ := FileAccess.get_file_as_bytes(ref)
	if mb == rb_:
		return ""
	if mine.ends_with(".bin") and mb.slice(0, 4).get_string_from_ascii() == "R4M1" and rb_.slice(0, 4).get_string_from_ascii() == "R4M1":
		return _mesh_diff(mb, rb_)
	var la := FileAccess.get_file_as_string(mine).split("\n")
	var lb := FileAccess.get_file_as_string(ref).split("\n")
	for i in mini(la.size(), lb.size()):
		if la[i] != lb[i]:
			return "bytes (line %d: '%s' / '%s')" % [i + 1, la[i].left(60), lb[i].left(60)]
	return "bytes (%d / %d lines)" % [la.size(), lb.size()]


## JSON values equal (numbers as floats: JSON.parse_string reads every number so).
static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _same(a[k], b[k]):
				return false
		return true
	if a is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if a is float:
		return is_equal_approx(a, b)
	return a == b


## Two r4mesh files: the same surfaces (names, order, vertex counts, colours and biases), positions, normals and UVs
## within 1e-3 (R4Rebuild's wheel geometry sums some floats in another order than the Python's sets).
static func _mesh_diff(a: PackedByteArray, b: PackedByteArray) -> String:
	if a.decode_u32(4) != b.decode_u32(4) or a.decode_u32(8) != b.decode_u32(8):
		return "mesh header"
	var o := 12
	var worst := 0.0
	for s in a.decode_u32(8):
		var ln := a.decode_u16(o)
		if a.slice(o, o + 2 + ln) != b.slice(o, o + 2 + ln):
			return "surface %d name %s / %s" % [s, a.slice(o + 2, o + 2 + ln).get_string_from_utf8(), b.slice(o + 2, o + 2 + b.decode_u16(o)).get_string_from_utf8()]
		o += 2 + ln
		var n := a.decode_u32(o)
		if n != b.decode_u32(o):
			return "surface %d vertices %d / %d" % [s, n, b.decode_u32(o)]
		o += 4
		var nf := n * (8 if a.decode_u32(4) & 1 else 5)
		for i in nf:
			var x := a.decode_float(o + 4 * i)
			var y := b.decode_float(o + 4 * i)
			worst = maxf(worst, absf(x - y) / maxf(1.0, absf(y)))
		o += nf * 4
		if a.slice(o, o + 4 * n) != b.slice(o, o + 4 * n):
			return "surface %d colours" % s
		o += 4 * n
	return "" if worst <= 1e-3 else "positions off by %f" % worst
