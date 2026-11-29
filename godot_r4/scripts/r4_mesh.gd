## Loader for the binary meshes written by tools/r4mesh.py (course chunks, car parts): one ArrayMesh surface per
## material name. Vertex colour alpha = the PS1 ordering-table bias of the polygon (signed byte), turned into a
## small depth offset by the shaders (ps1_course / ps1_car).
class_name R4Mesh
extends RefCounted


const UV_RECT_FORMAT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT

## The course's textures shift, in texels (OPTIONS > Fixes "Course textures shift", global r4_tex_uv_course; set by
## Settings.apply_tex_uv), for the models drawn with Godot's own materials (trophies, the truck, the rules scene):
## shift_uv (the materials made from then on).
static var shift := Vector2(1.0, 0.5)
## OPTIONS > Fixes "Course textures shift" (RenderFixes tex_course): off, no shift (the materials made from then on).
static var shift_on := true


## A standard material on a game texture (UVs in 256ths of its page) shifted as the game shaders' textures.
static func shift_uv(m: BaseMaterial3D) -> void:
	m.uv1_offset = Vector3.ZERO if not shift_on else Vector3(shift.x / 256.0, shift.y / 256.0, 0.0)


## CUSTOM1 of a triangle list: each triangle's texel rectangle (umin, vmin, umax, vmax + 512), see load_mesh.
static func uv_rects_of(uvv: PackedVector2Array) -> PackedFloat32Array:
	var rc := PackedFloat32Array()
	rc.resize(uvv.size() * 4)
	for i in range(0, uvv.size() - 2, 3):
		var lo := uvv[i].min(uvv[i + 1]).min(uvv[i + 2]) * 256.0
		var hi := uvv[i].max(uvv[i + 1]).max(uvv[i + 2]) * 256.0
		for j in 3:
			var b := (i + j) * 4
			rc[b] = lo.x
			rc[b + 1] = lo.y
			rc[b + 2] = hi.x
			rc[b + 3] = hi.y + 512.0
	return rc


## Returns [ArrayMesh, Array of material names (one per surface)].
## uv_rects: also store each triangle's texel rectangle in CUSTOM1 (umin, vmin, umax, vmax + 512) for ps1_course:
## the PS1 never samples outside a polygon's UVs, but with MSAA the edge pixels are shaded at their centre, outside
## the triangle, and the extrapolated UV would fetch the neighbouring image of the texture page (or a transparent
## texel: a crack showing the sky).
## flat_normals: each triangle's normal when the file has none (the course: the flat polygons' depth, ot_bias.gdshaderinc).
## The material names of a mesh file alone (its vertices skipped: Race._course_pages, 260 ms less per race than
## load_mesh for its names).
static func surface_names(path: String) -> Array[String]:
	var d := FileAccess.get_file_as_bytes(AssetPath.of(path))
	var names: Array[String] = []
	if d.size() < 12 or d.slice(0, 4).get_string_from_ascii() != "R4M1":
		return names
	var has_n := d.decode_u32(4) & 1 != 0
	var o := 12
	for s in d.decode_u32(8):
		if o + 2 > d.size():
			break
		var ln := d.decode_u16(o)
		names.append(d.slice(o + 2, o + 2 + ln).get_string_from_utf8())
		o += 2 + ln
		var nv := d.decode_u32(o)
		o += 4 + nv * (12 + (12 if has_n else 0) + 8 + 4)
	return names


static func load_mesh(path: String, uv_rects := false, flat_normals := false) -> Array:
	var d := FileAccess.get_file_as_bytes(AssetPath.of(path))
	var mesh := ArrayMesh.new()
	var names: Array[String] = []
	if d.size() < 12 or d.slice(0, 4).get_string_from_ascii() != "R4M1":
		return [mesh, names]
	var has_n := d.decode_u32(4) & 1 != 0
	var ns := d.decode_u32(8)
	var o := 12
	for s in ns:
		var ln := d.decode_u16(o)
		var nm := d.slice(o + 2, o + 2 + ln).get_string_from_utf8()
		o += 2 + ln
		var nv := d.decode_u32(o)
		o += 4
		var pos := d.slice(o, o + nv * 12).to_float32_array()
		o += nv * 12
		var nrm := PackedFloat32Array()
		if has_n:
			nrm = d.slice(o, o + nv * 12).to_float32_array()
			o += nv * 12
		var uv := d.slice(o, o + nv * 8).to_float32_array()
		o += nv * 8
		var col := d.slice(o, o + nv * 4)
		o += nv * 4
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var pv := PackedVector3Array()
		pv.resize(nv)
		var uvv := PackedVector2Array()
		uvv.resize(nv)
		var cv := PackedColorArray()
		cv.resize(nv)
		for i in nv:
			pv[i] = Vector3(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2])
			uvv[i] = Vector2(uv[i * 2], uv[i * 2 + 1])
			cv[i] = Color8(col[i * 4], col[i * 4 + 1], col[i * 4 + 2], col[i * 4 + 3])
		arrays[Mesh.ARRAY_VERTEX] = pv
		if has_n:
			# the GTE lighting of the car renderers (ps1_car.gdshader) and the bodywork reflections need them
			var nv3 := PackedVector3Array()
			nv3.resize(nv)
			for i in nv:
				nv3[i] = Vector3(nrm[i * 3], nrm[i * 3 + 1], nrm[i * 3 + 2])
			arrays[Mesh.ARRAY_NORMAL] = nv3
		elif flat_normals:
			var fn := PackedVector3Array()
			fn.resize(nv)
			for i in range(0, nv - 2, 3):
				var n := (pv[i + 1] - pv[i]).cross(pv[i + 2] - pv[i]).normalized()
				fn[i] = n
				fn[i + 1] = n
				fn[i + 2] = n
			arrays[Mesh.ARRAY_NORMAL] = fn
		arrays[Mesh.ARRAY_TEX_UV] = uvv
		arrays[Mesh.ARRAY_COLOR] = cv
		var fmt := 0
		if uv_rects:
			arrays[Mesh.ARRAY_CUSTOM1] = uv_rects_of(uvv)
			fmt = UV_RECT_FORMAT
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
		names.append(nm)
	return [mesh, names]
