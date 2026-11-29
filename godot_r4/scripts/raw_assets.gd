## The game's assets read from their raw files at run time (AssetPath.raw), without Godot's import (the .import files
## and the .godot/imported copies the editor makes): what a game exported without the original assets needs, its
## data rebuilt from the disc image (the files as tools/rebuild_assets.sh writes them). Each kind made as the
## importer made it (data/**/*.import):
## - textures (.png, .webp): ImageTexture of the picture, lossless, no mipmaps (the Grand Prix's HD cards and the
##   white title logo with them: MIPMAPPED), the transparent texels' colour taken from their neighbours as the
##   importer's "fix alpha border" (Image.fix_alpha_edges);
## - sounds (.wav): AudioStreamWAV, QOA-compressed (compress/mode 2), no loop; songs (.ogg): AudioStreamOggVorbis,
##   no loop; the game's XA songs (XaMusic.TRACKS) decoded from the disc image instead when it is there (GameDisc:
##   16-bit PCM, the samples their Ogg files were encoded from);
## - Wavefront models (.obj, the trophies, the R logo, the truck's objects): ArrayMesh as the OBJ importer builds it,
##   through a SurfaceTool: a surface at each usemtl / g / o, the faces fanned as (1, 0, 2), (2, 0, 3)..., UV
##   v flipped, indexed, smooth normals made when the file has none, tangents; one StandardMaterial3D per material of
##   the .mtl (Kd -> albedo_color, map_Kd -> albedo_texture, read as above), shared by its surfaces.
## Each asset is read once while in use (a weak cache: the same texture page shared by every material).
class_name RawAssets
extends RefCounted

const MIPMAPPED := ["/gp/cards/hd_"]

static var _cache := {}                     # path -> WeakRef
## The cache also read and written by a worker thread (SongLoader: a song read ahead while the main thread loads the
## race's textures): a dictionary is not safe for that, so under this lock (the file itself read outside it).
static var _lock := Mutex.new()


## The asset at `path` (an actual file: AssetPath.of already applied), null when it cannot be read.
static func load_file(path: String) -> Resource:
	_lock.lock()
	var w: WeakRef = _cache.get(path)
	var known: Resource = w.get_ref() if w != null else null
	_lock.unlock()
	if known != null:
		return known
	var r: Resource
	match path.get_extension().to_lower():
		"png", "webp", "jpg":
			r = texture(path)
		"wav":
			var b := FileAccess.get_file_as_bytes(path)
			if not b.is_empty():
				# (the songs, the SEQ ones R4Rebuild renders, kept as they are: the sounds QOA as imported)
				var mode := 0 if path.contains("/sound/music/") else 2
				r = AudioStreamWAV.load_from_buffer(b, {"compress/mode": mode, "edit/loop_mode": 0})
		"ogg":
			if XaMusic.has(path):
				r = XaMusic.stream(path)
				if r != null:
					_keep(path, r)
					return r
			var b := FileAccess.get_file_as_bytes(path)
			if not b.is_empty():
				var s := AudioStreamOggVorbis.load_from_buffer(b)
				if s:
					s.loop = false
				r = s
		"obj":
			r = obj_mesh(path)
		_:
			r = ResourceLoader.load(path)
	if r != null:
		r.resource_path = ""
		_keep(path, r)
	return r


static func _keep(path: String, r: Resource) -> void:
	_lock.lock()
	_cache[path] = weakref(r)
	_lock.unlock()


static func texture(path: String) -> Texture2D:
	var img := image(path)
	return ImageTexture.create_from_image(img) if img else null


## The picture of a texture file as the importer makes it (texture: fix alpha border, mipmaps), null when it cannot be
## read; also Race._course_pages' pages, straight into its array (no texture of each sent to the GPU and read back).
## `fix_alpha` false: the transparent texels' colour left as it is (the course pages: read texel by texel, those
## texels discarded, their colour never seen; the fix was 160 ms of a course's 270 pages).
static func image(path: String, fix_alpha := true) -> Image:
	var b := FileAccess.get_file_as_bytes(path)
	if b.is_empty():
		return null
	var img := Image.new()
	var err: Error
	match path.get_extension().to_lower():
		"webp":
			err = img.load_webp_from_buffer(b)
		"jpg":
			err = img.load_jpg_from_buffer(b)
		_:
			err = img.load_png_from_buffer(b)
	if err != OK:
		return null
	if fix_alpha and img.detect_alpha() != Image.ALPHA_NONE:
		img.fix_alpha_edges()
	for m: String in MIPMAPPED:
		if path.contains(m):
			img.generate_mipmaps()
	return img


## A Wavefront OBJ as Godot's OBJ importer makes it (see above).
static func obj_mesh(path: String) -> ArrayMesh:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var dir := path.get_base_dir()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var mats := {}                           # name -> StandardMaterial3D
	var mesh := ArrayMesh.new()
	# the surface being made: its SurfaceTool, its material's name, whether its faces gave normals / UVs, vertices
	var sf := {"st": _begin(), "mat": "", "n": false, "uv": false, "count": 0}
	while not f.eof_reached():
		var l := f.get_line().strip_edges()
		if l.begins_with("v "):
			var p := l.split(" ", false)
			verts.append(Vector3(p[1].to_float(), p[2].to_float(), p[3].to_float()))
		elif l.begins_with("vt "):
			var p := l.split(" ", false)
			uvs.append(Vector2(p[1].to_float(), p[2].to_float()))
		elif l.begins_with("vn "):
			var p := l.split(" ", false)
			normals.append(Vector3(p[1].to_float(), p[2].to_float(), p[3].to_float()))
		elif l.begins_with("f "):
			var p := l.split(" ", false)
			var st: SurfaceTool = sf["st"]
			var face: Array = [p[1].split("/"), p[2].split("/"), PackedStringArray()]
			for i in range(2, p.size() - 1):
				face[2] = p[i + 1].split("/")
				for j in 3:
					var c: PackedStringArray = face[(1 ^ j) if j < 2 else j]
					if c.size() == 3 and c[2] != "":
						st.set_normal(normals[_index(c[2], normals.size())])
						sf["n"] = true
					if c.size() >= 2 and c[1] != "":
						var t: Vector2 = uvs[_index(c[1], uvs.size())]
						st.set_uv(Vector2(t.x, 1.0 - t.y))
						sf["uv"] = true
					st.add_vertex(verts[_index(c[0], verts.size())])
					sf["count"] += 1
				face[1] = face[2]
		elif l.begins_with("usemtl ") or l.begins_with("g ") or l.begins_with("o "):
			_commit(sf, mesh, mats)
			if l.begins_with("usemtl "):
				sf["mat"] = l.substr(7).strip_edges()
		elif l.begins_with("mtllib "):
			_read_mtl(dir.path_join(l.substr(7).strip_edges()), mats)
	_commit(sf, mesh, mats)
	return mesh


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## The surface made so far added to `mesh` (as the importer: indexed, normals and tangents), a new one begun.
static func _commit(sf: Dictionary, mesh: ArrayMesh, mats: Dictionary) -> void:
	if sf["count"] == 0:
		return
	var st: SurfaceTool = sf["st"]
	st.index()
	if not sf["n"]:
		st.generate_normals()
	if sf["uv"]:
		st.generate_tangents()
	var nm: String = sf["mat"]
	if mats.has(nm):
		st.set_material(mats[nm])
	var n := mesh.get_surface_count()
	st.commit(mesh)
	if mesh.get_surface_count() > n:
		mesh.surface_set_name(n, nm)
	sf["st"] = _begin()
	sf["n"] = false
	sf["uv"] = false
	sf["count"] = 0


static func _index(s: String, n: int) -> int:
	var i := s.to_int()
	return i - 1 if i > 0 else n + i


static func _read_mtl(path: String, mats: Dictionary) -> void:
	var f := FileAccess.open(AssetPath.of(path), FileAccess.READ)
	if f == null:
		return
	var m: StandardMaterial3D
	while not f.eof_reached():
		var l := f.get_line().strip_edges()
		if l.begins_with("newmtl "):
			m = StandardMaterial3D.new()
			m.resource_name = l.substr(7).strip_edges()
			mats[m.resource_name] = m
		elif m == null:
			continue
		elif l.begins_with("Kd "):
			var p := l.split(" ", false)
			m.albedo_color = Color(p[1].to_float(), p[2].to_float(), p[3].to_float())
		elif l.begins_with("map_Kd "):
			var tp := path.get_base_dir().path_join(l.substr(7).strip_edges())
			m.albedo_texture = load_file(AssetPath.of(tp)) as Texture2D
