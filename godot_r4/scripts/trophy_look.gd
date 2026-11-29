## The trophies' look (GP win page, garage): their models (922 + n, tools/godot_gp.py OBJ) as the PS1 draws them,
## both sides (their faces are wound either way), texels unfiltered (the texture is the whole VRAM page: smoothing
## bleeds the neighbouring pictures in), texel 0 transparent, polished (a sharp highlight); the untextured faces
## (flat_7f7f7f: the game's neutral 0x7f, lit by the GTE) shining gold (gold(): the game's gold reflection map read
## by the normal) rather than the import's white, which the lights blew out. `won` false: the shape alone, dark.
class_name TrophyLook
extends RefCounted


static func apply(mi: MeshInstance3D, won := true) -> void:
	mi.mesh = _plate_out(mi.mesh)
	var mesh := mi.mesh
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as StandardMaterial3D
		if m == null:
			continue
		m = m.duplicate() as StandardMaterial3D
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		R4Mesh.shift_uv(m)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if not won:
			m.albedo_color = Color(0.12, 0.12, 0.13)
			m.albedo_texture = null
			mi.set_surface_override_material(i, m)
			continue
		if m.albedo_texture:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
			m.roughness = 0.22
			m.metallic_specular = 0.9
			mi.set_surface_override_material(i, m)
		else:
			mi.set_surface_override_material(i, gold())


## The plate on the socle (its one face of clut 0x2098, PLATE) lying on a face of the socle (0x2058): the game draws it
## over by its ordering table; here, in the same plane, they fought over the depth buffer (flickering). Moved
## PLATE_OUT model units out from the trophy's axis (of about 820 high: a few millimetres). A copy of the mesh.
const PLATE := "tp0006_cl2098"
const PLATE_OUT := 1.5


static func _plate_out(mesh: Mesh) -> Mesh:
	var am := mesh as ArrayMesh
	if am == null:
		return mesh
	var k := -1
	for i in am.get_surface_count():
		if am.surface_get_name(i) == PLATE:
			k = i
	if k < 0:
		return mesh
	var out := ArrayMesh.new()
	for i in am.get_surface_count():
		var a := am.surface_get_arrays(i)
		if i == k:
			var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n := (pos[1] - pos[0]).cross(pos[2] - pos[0]).normalized()
			var mid := Vector3.ZERO
			for v in pos:
				mid += v / pos.size()
			if n.dot(Vector3(mid.x, 0.0, mid.z)) < 0.0:
				n = -n
			for j in pos.size():
				pos[j] += n * PLATE_OUT
			a[Mesh.ARRAY_VERTEX] = pos
		out.add_surface_from_arrays(am.surface_get_primitive_type(i), a)
		out.surface_set_name(i, am.surface_get_name(i))
		out.surface_set_material(i, am.surface_get_material(i))
	return out


## The shining gold (gold_env.gdshader).
static func gold() -> ShaderMaterial:
	var g := ShaderMaterial.new()
	g.shader = preload("res://shaders/gold_env.gdshader")
	g.set_shader_parameter("env", AssetPath.res("res://data/gp/rules/gold.png"))
	return g


## The model scaled and centred to stand in a view `height` units high, turning: as wide as `width` at most
## whichever way it faces (its widest diagonal across).
static func frame(mi: MeshInstance3D, height := 1.8, width := 1.6) -> void:
	var box := mi.mesh.get_aabb()
	var diag := Vector2(box.size.x, box.size.z).length()
	var k := minf(height / maxf(box.size.y, 1e-3), width / maxf(diag, 1e-3))
	mi.scale = Vector3.ONE * k
	mi.position = -box.get_center() * k


## A view's SubViewport at the window's own pixel size for `box` (the interface is scaled from 1280 x 720).
static func fit(vp: SubViewport, box: Vector2, from: CanvasItem) -> void:
	var px := Vector2i((box * from.get_viewport_transform().get_scale()).round()).max(Vector2i(16, 16))
	if vp.size != px:
		vp.size = px
