## The barriers beside the road (OPTIONS > Fixes "Barriers beside the road visible from both sides": the course
## materials named *_bar, chosen polygon by polygon by tools/godot_course.py road_barriers), one picture each, to
## check which ones are not barriers (with display). For course `--course=N` (1, 3 .. 15): each _bar material (its
## _occ / _hid variants with it) gets its texture's piece (tex/<name>.png: the page cropped to its triangles' UV box,
## 3x), a view of the course at its largest polygon with every one of its triangles within RANGE metres tinted magenta
## (shot/<name>.jpg; both sides of the barriers drawn), and a line in barriers.json: triangles, polygons' place,
## whether the same texture is also used off the barriers. Into user://barriers/course_NNNN/.
## godot --path godot_r4 -s res://tests/barrier_shots.gd -- --course=1
extends SceneTree

const RANGE := 60.0          # metres around the shot's polygon, its material tinted
const BACK := 7.0            # the camera, metres from the polygon along its normal
const SHOT := Vector2i(560, 315)

var race: Race
var n := 0
var course_id := 1
var mats := {}               # base name -> {"tris": PackedVector3Array (course units), "uv": PackedVector2Array, "names": {}}
var plain := {}              # base names (texture + window) used off the barriers
var order: Array = []
var k := 0
var cam: Camera3D
var tint: MeshInstance3D
var out := ""
var lines: Array = []
var waiting := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--course="):
			course_id = int(a.substr(9))
	Race.barrier_double_sided = true
	race = Race.new()
	race.course_id = course_id
	race.demo = true
	root.add_child(race)
	out = OS.get_user_data_dir() + "/barriers/course_%04d/" % course_id
	DirAccess.make_dir_recursive_absolute(out + "tex")
	DirAccess.make_dir_recursive_absolute(out + "shot")
	_read_chunks()


## Every chunk's surfaces: the _bar ones' triangles by material, the others' names.
func _read_chunks() -> void:
	var dir := "res://data/courses/course_%04d/" % course_id
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "course.json"))
	for ch in d["chunks"]:
		var res := R4Mesh.load_mesh(dir + ch["file"], true, true)
		var mesh: ArrayMesh = res[0]
		var names: Array = res[1]
		for i in names.size():
			var nm: String = names[i]
			var base := nm.trim_suffix("_occ").trim_suffix("_hid")
			if not base.contains("_bar"):
				plain[base] = true
				continue
			if not mats.has(base):
				mats[base] = {"tris": PackedVector3Array(), "uv": PackedVector2Array(), "names": {}}
				order.append(base)
			var m: Dictionary = mats[base]
			m["names"][nm] = true
			var a := mesh.surface_get_arrays(i)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var tris: PackedVector3Array = m["tris"]
			var uvs: PackedVector2Array = m["uv"]
			if idx.is_empty():
				tris.append_array(v)
				uvs.append_array(uv)
			else:
				for j in idx:
					tris.append(v[j])
					uvs.append(uv[j])
			m["tris"] = tris
			m["uv"] = uvs
	order.sort()


func _process(_d: float) -> bool:
	n += 1
	if n < 200:
		return false
	if n == 200:
		# (past the race's fade in from black; its fade tile hidden all the same)
		race.process_mode = Node.PROCESS_MODE_DISABLED
		var fade := race.get("_fade") as CanvasItem
		if fade:
			fade.visible = false
		var hud: Node = race.get("hud")
		if hud:
			hud.set("visible", false)   # (a CanvasLayer or a Control)
		cam = Camera3D.new()
		cam.fov = 60.0
		cam.far = 4000.0
		root.add_child(cam)
		cam.make_current()
		return false
	if waiting > 0:
		waiting -= 1
		if waiting == 0:
			var img := root.get_viewport().get_texture().get_image()
			img.resize(SHOT.x, SHOT.y)
			img.save_jpg(out + "shot/" + order[k] + ".jpg", 0.6)
			k += 1
		return false
	if k >= order.size():
		var f := FileAccess.open(out + "barriers.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"course": course_id, "name": Race.COURSE_NAMES[(course_id - 1) / 2],
				"materials": lines}, "\t"))
		f.close()
		print("course %d: %d barrier materials" % [course_id, order.size()])
		return true
	_shoot(order[k])
	return false


## The camera on material `base`'s largest polygon, its triangles near it tinted; the texture piece saved.
func _shoot(base: String) -> void:
	var m: Dictionary = mats[base]
	var tris: PackedVector3Array = m["tris"]
	var xf := (race.get_node("Course") as Node3D).global_transform
	var best := 0
	var best_area := -1.0
	for t in range(0, tris.size(), 3):
		var area := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t]).length()
		if area > best_area:
			best_area = area
			best = t
	var a := xf * tris[best]
	var b := xf * tris[best + 1]
	var c := xf * tris[best + 2]
	var centre := (a + b + c) / 3.0
	var nrm := (b - a).cross(c - a).normalized()
	if nrm.length() < 0.5:
		nrm = Vector3.FORWARD
	# (a barrier stands: the camera level with it, from the side its face looks to, a little above)
	var flat := Vector3(nrm.x, 0.0, nrm.z)
	flat = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
	cam.global_position = centre + flat * BACK + Vector3.UP * 1.6
	cam.look_at(centre, Vector3.UP)
	# the tint: its triangles within RANGE of the polygon
	var near := PackedVector3Array()
	var count := 0
	for t in range(0, tris.size(), 3):
		var p := xf * tris[t]
		if p.distance_to(centre) < RANGE:
			near.append(p)
			near.append(xf * tris[t + 1])
			near.append(xf * tris[t + 2])
		count += 1
	if tint:
		tint.free()
	tint = MeshInstance3D.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = near
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, blend_mix;\n" \
			+ "void fragment() { ALBEDO = vec3(1.0, 0.0, 0.85); ALPHA = 0.35; }\n"
	am.surface_set_material(0, sm)
	tint.mesh = am
	tint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tint)
	# the texture's piece: its page cropped to the triangles' UV box (UV in 0..1 of the 256 x 256 page)
	var uvs: PackedVector2Array = m["uv"]
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for u in uvs:
		lo = Vector2(minf(lo.x, u.x), minf(lo.y, u.y))
		hi = Vector2(maxf(hi.x, u.x), maxf(hi.y, u.y))
	var page_path := "res://data/courses/course_%04d/course_%04d_tex/%s.png" % [course_id, course_id, base.substr(0, 13)]
	var px := Rect2i()
	if ResourceLoader.exists(page_path):
		var page := (load(page_path) as Texture2D).get_image()
		page.decompress()
		var sz := Vector2(page.get_size())
		var r := Rect2i(Vector2i((lo * sz).floor()), Vector2i(((hi - lo) * sz).ceil()) + Vector2i.ONE)
		r = r.intersection(Rect2i(Vector2i.ZERO, page.get_size()))
		px = r
		if r.size.x > 0 and r.size.y > 0:
			var piece := page.get_region(r)
			var s := clampi(int(192.0 / maxf(r.size.x, r.size.y)), 1, 4)
			piece.resize(r.size.x * s, r.size.y * s, Image.INTERPOLATE_NEAREST)
			piece.save_png(out + "tex/" + base + ".png")
	var plain_name := base.replace("_bar", "")
	lines.append({"name": base, "variants": (m["names"] as Dictionary).keys(), "triangles": count,
			"also_off_barriers": plain.has(plain_name), "page": base.substr(0, 13), "texels": [px.position.x, px.position.y,
			px.size.x, px.size.y], "at_m": [snappedf(centre.x, 0.1), snappedf(centre.y, 0.1), snappedf(centre.z, 0.1)]})
	waiting = 3
