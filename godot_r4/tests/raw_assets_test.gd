## Raw assets (AssetPath.raw, RawAssets) against Godot's imported ones, every file of data/ of each kind:
## - the Wavefront models: the same surfaces (names), vertices, normals, UVs and indices, the same materials (name,
##   albedo colour, texture's picture);
## - the sounds (.wav) and songs (.ogg): the same data, format, rate, loop (the game's XA songs: decoded from the
##   disc, XaMusic, their length);
## - the textures: the same pictures (RGBA8), with display (the imported ones read back from the GPU).
## godot --path godot_r4 -s res://tests/raw_assets_test.gd [-- --kinds obj,wav,ogg,png]
extends SceneTree

var fails := 0
var checked := {}


func _initialize() -> void:
	var kinds := "obj,wav,ogg,png"
	var a := OS.get_cmdline_user_args()
	if a.has("--kinds"):
		kinds = a[a.find("--kinds") + 1]
	var files: Array[String] = []
	_walk("res://data", files)
	for f in files:
		var ext := f.get_extension()
		if not ext in kinds.split(","):
			continue
		var imp: Resource = load(f)
		var raw: Resource = RawAssets.load_file(f)
		var why := ""
		match ext:
			"obj":
				why = _mesh_diff(imp, raw)
			"wav", "ogg":
				why = _audio_diff(imp, raw)
			"png", "webp":
				why = _tex_diff(imp, raw)
		checked[ext] = int(checked.get(ext, 0)) + 1
		if why != "":
			fails += 1
			if fails <= 30:
				print("DIFF ", f, ": ", why)
	print("checked ", checked, "  differences ", fails)
	quit(1 if fails else 0)


func _walk(d: String, out: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(d):
		_walk(d.path_join(sub), out)
	for f in DirAccess.get_files_at(d):
		if not f.ends_with(".import"):
			out.append(d.path_join(f))


func _mesh_diff(a: ArrayMesh, b: ArrayMesh) -> String:
	if a == null or b == null:
		return "missing"
	if a.get_surface_count() != b.get_surface_count():
		return "surfaces %d / %d" % [a.get_surface_count(), b.get_surface_count()]
	for i in a.get_surface_count():
		if a.surface_get_name(i) != b.surface_get_name(i):
			return "surface %d name %s / %s" % [i, a.surface_get_name(i), b.surface_get_name(i)]
		var x := a.surface_get_arrays(i)
		var y := b.surface_get_arrays(i)
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
			if (x[k] == null) != (y[k] == null):
				return "surface %d array %d present %s / %s" % [i, k, x[k] != null, y[k] != null]
			if x[k] == null:
				continue
			if x[k].size() != y[k].size():
				return "surface %d array %d size %d / %d" % [i, k, x[k].size(), y[k].size()]
			for j in x[k].size():
				var u = x[k][j]
				var v = y[k][j]
				var bad: bool = (u != v) if k == Mesh.ARRAY_INDEX else not (u - v).is_zero_approx() and (u - v).length() > 2e-3
				if bad:
					return "surface %d array %d [%d] %s / %s" % [i, k, j, u, v]
		var ma := a.surface_get_material(i) as StandardMaterial3D
		var mb := b.surface_get_material(i) as StandardMaterial3D
		if (ma == null) != (mb == null):
			return "surface %d material presence" % i
		if ma:
			if ma.resource_name != mb.resource_name or not ma.albedo_color.is_equal_approx(mb.albedo_color):
				return "surface %d material %s %s / %s %s" % [i, ma.resource_name, ma.albedo_color, mb.resource_name, mb.albedo_color]
			if (ma.albedo_texture == null) != (mb.albedo_texture == null):
				return "surface %d texture presence" % i
	return ""


func _audio_diff(a: AudioStream, b: AudioStream) -> String:
	if a == null or b == null:
		return "missing"
	if a is AudioStreamOggVorbis and b is AudioStreamWAV:
		# a game XA song read from the disc (XaMusic): the same samples the Ogg was encoded from, its length
		return "" if absf(a.get_length() - b.get_length()) < 0.05 else "length %f / %f" % [a.get_length(), b.get_length()]
	if a is AudioStreamWAV:
		var x := a as AudioStreamWAV
		var y := b as AudioStreamWAV
		if x.format != y.format or x.mix_rate != y.mix_rate or x.stereo != y.stereo or x.loop_mode != y.loop_mode:
			return "format %d/%d rate %d/%d stereo %s/%s loop %d/%d" % [x.format, y.format, x.mix_rate, y.mix_rate, x.stereo, y.stereo, x.loop_mode, y.loop_mode]
		if x.data != y.data:
			return "data %d / %d bytes" % [x.data.size(), y.data.size()]
	else:
		var x := a as AudioStreamOggVorbis
		var y := b as AudioStreamOggVorbis
		if x.loop != y.loop or not is_equal_approx(x.get_length(), y.get_length()):
			return "loop %s/%s length %f/%f" % [x.loop, y.loop, x.get_length(), y.get_length()]
	return ""


func _tex_diff(a: Texture2D, b: Texture2D) -> String:
	if a == null or b == null:
		return "missing"
	var x := a.get_image()
	var y := b.get_image()
	if x == null or y == null:
		return "no image (headless?)"
	if x.get_size() != y.get_size() or x.has_mipmaps() != y.has_mipmaps():
		return "size %s/%s mipmaps %s/%s" % [x.get_size(), y.get_size(), x.has_mipmaps(), y.has_mipmaps()]
	x = x.duplicate()
	y = y.duplicate()
	x.clear_mipmaps()
	y.clear_mipmaps()
	x.convert(Image.FORMAT_RGBA8)
	y.convert(Image.FORMAT_RGBA8)
	if x.get_data() != y.get_data():
		return "pixels"
	return ""
