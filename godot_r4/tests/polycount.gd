## The cars by their triangles (body, wheels, hubs, decal squares; BenchmarkRace.SCENES): the 60 heaviest entries,
## their model and body file (MD5: the same mesh).
## `--models`: one line a model, its heaviest paintable (decal-set) entry.
## godot --headless --path godot_r4 -s res://tests/polycount.gd [-- --models]
extends SceneTree
func _initialize() -> void:
	var out := []
	var seen := {}
	for d in DirAccess.get_directories_at("res://data/cars"):
		if not d.begins_with("car_"):
			continue
		var e := d.substr(4)
		var dir := "res://data/cars/%s/" % d
		if not FileAccess.file_exists(dir + "car.json"):
			continue
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "car.json"))
		var tris := 0
		for p in ["body", "rear_wheels", "rear_hubs", "front_left", "front_left_hub", "front_right", "front_right_hub", "decal"]:
			var f := dir + "car_%s_%s.bin" % [e, p]
			if not FileAccess.file_exists(f):
				continue
			var m: Mesh = R4Mesh.load_mesh(f, true)[0]
			for i in m.get_surface_count():
				tris += (m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var md5 := FileAccess.get_md5(dir + "car_%s_body.bin" % e)
		out.append([tris, e, j.get("name", "?"), md5])
	out.sort_custom(func(a, b): return a[0] > b[0])
	if OS.get_cmdline_user_args().has("--models"):
		# one line a model: its heaviest paintable entry
		var seen_m := {}
		for o in out:
			if not seen_m.has(o[2]) and int(o[1]) >= 338:
				seen_m[o[2]] = true
				print("%6d %s %s" % [o[0], o[1], o[2]])
		quit()
		return
	for o in out.slice(0, 60):
		print("%6d %s %-20s %s" % [o[0], o[1], o[2], o[3].substr(0, 8)])
	quit()
