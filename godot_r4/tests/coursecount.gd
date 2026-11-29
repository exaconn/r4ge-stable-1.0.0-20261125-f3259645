## The courses by their triangles (scenery chunks, sprites, models; BenchmarkRace.SCENES), and the brightness of
## their reflection horizon (course_NNNN_env.png).
## godot --headless --path godot_r4 -s res://tests/coursecount.gd
extends SceneTree
func _tris(f: String) -> int:
	var m: Mesh = R4Mesh.load_mesh(f, true)[0]
	var t := 0
	for i in m.get_surface_count():
		t += (m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return t
func _initialize() -> void:
	for c in range(1, 16, 2):
		var d := "res://data/courses/course_%04d/" % c
		var chunks := 0
		var models := 0
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".bin") and f.contains("_chunk"):
				chunks += _tris(d + f)
			elif f.ends_with(".bin") and f.contains("_model_"):
				models += _tris(d + f)
		var boards := 0
		if FileAccess.file_exists(d + "course_%04d_billboards.json" % c):
			var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(d + "course_%04d_billboards.json" % c))
			for k in j:
				boards += (j[k] as Array).size() / 3
		var img := Image.load_from_file(ProjectSettings.globalize_path(d + "course_%04d_env.png" % c))
		img.resize(16, 16)
		var lum := 0.0
		for y in 16:
			for x in 16:
				lum += img.get_pixel(x, y).get_luminance()
		print("%2d chunks %6d  boards %5d  models %5d  total %6d  env %.2f" % [c, chunks, boards, models, chunks + boards + models, lum / 256.0])
	quit()
