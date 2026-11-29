## The order at the wheels (CarView._order_wheels): on every car, a wheel part at one bias, its brake disc behind it, its
## arch's plates behind them; the time a car takes to build (a race: up to 8).
## godot --path godot_r4 -s res://tests/wheel_order_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")


func _initialize() -> void:
	var course: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/courses/course_0001/course.json"))
	var holder := Node3D.new()
	var cars := 0
	var bad := 0
	var worst := 0
	var plates := 0
	for d in DirAccess.get_directories_at("res://data/cars"):
		if not d.begins_with("car_"):
			continue
		var e := d.substr(4)
		var txt := FileAccess.get_file_as_string("res://data/cars/%s/car.json" % d)
		var j = JSON.parse_string(txt)
		if j == null or not AssetPath.exists("res://data/cars/%s/car_%s_body.bin" % [d, e]):
			continue
		cars += 1
		var t0 := Time.get_ticks_usec()
		var v := CarView.new()
		v.build(j, e, holder, course)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		var bias: Dictionary = v.get("_wheel_bias")
		for part: String in bias:
			if not v.parts.has(part):
				continue
			var seen := {}
			var m: ArrayMesh = (v.parts[part] as MeshInstance3D).mesh
			for i in m.get_surface_count():
				for c: Color in m.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
					seen[CarView.bias_of(c)] = true
			if seen.keys() != [bias[part]]:
				bad += 1
				print("  %s %s: biases %s, not %d" % [e, part, seen.keys(), bias[part]])
			var hub: String = CarView.HUB_OF.find_key(part) if CarView.HUB_OF.find_key(part) != null else ""
			if hub != "" and v.parts.has(hub):
				var hm: ArrayMesh = (v.parts[hub] as MeshInstance3D).mesh
				for i in hm.get_surface_count():
					for c: Color in hm.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
						if CarView.bias_of(c) <= bias[part]:
							bad += 1
							print("  %s %s: disc %d in front of the wheel" % [e, hub, CarView.bias_of(c)])
							break
		# the plates: behind their wheel, slanted ones too
		var res := R4Mesh.load_mesh("res://data/cars/%s/car_%s_body.bin" % [d, e], true)
		v._order_wheels(res[0], res[1])
		var wheels: Array = v._plate_wheels()
		for i in (res[1] as Array).size():
			if not (res[1][i] as String) in CarView.PLATE_MATERIALS:
				continue
			var a := (res[0] as ArrayMesh).surface_get_arrays(i)
			var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
			for t in range(0, p.size() - 2, 3):
				var at := CarView._wheels_at(p[t], p[t + 1], p[t + 2], wheels, CarView.PLATE_SIDE, CarView.PLATE_REACH, CarView.PLATE_FLAT)
				if not at.is_empty():
					plates += 1
					if CarView.bias_of(col[t]) <= int(bias[at[0][0]]):
						bad += 1
						print("  %s: a plate in front of its wheel" % e)
		for n in holder.get_children():
			n.free()
	print("cars %d  plate faces %d  wrong %d  slowest build %.1f ms" % [cars, plates, bad, worst / 1000.0])
	holder.free()   # (never in the tree: left, it leaked at exit)
	TestExit.finish(self, 1 if bad > 0 or cars == 0 else 0)
