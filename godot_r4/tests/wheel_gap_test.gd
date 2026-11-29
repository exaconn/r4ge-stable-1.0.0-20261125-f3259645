## The wheels completed (CarView._wheel_part), at every Wheels detail: on every car, no part of a wheel's turn missing
## (the CATARACT's rear, the PAC-MAN's); the faces of a turn of the STARLIGHT's front wheel (32, 16, 12); the inner rims
## of the DESTROYER (0076, all wheels) and the CATARACT (0135, its rear ones) from the STARLIGHT's sprite.
## godot --path godot_r4 -s res://tests/wheel_gap_test.gd
extends SceneTree


## The largest step of a tread's turn, in degrees, over the usual one.
func _gap(m: ArrayMesh, names: Array, side: float) -> Vector2:
	var angles := []
	for i in names.size():
		if (names[i] as String).get_slice("@", 1) == "tread":
			for p: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				if side == 0.0 or p.x * side > 0.0:
					angles.append(snappedf(atan2(p.z, p.y), 0.001))
	angles.sort()
	var turn := []
	for a: float in angles:
		if turn.is_empty() or a - float(turn[-1]) > 0.01:
			turn.append(a)
	if turn.size() < 3:
		return Vector2.ZERO
	if float(turn[-1]) - float(turn[0]) > TAU - 0.01:
		turn.pop_back()
	var steps := []
	for k in turn.size():
		steps.append(fposmod(float(turn[(k + 1) % turn.size()]) - float(turn[k]), TAU))
	steps.sort()
	return Vector2(rad_to_deg(steps[-1]), rad_to_deg(steps[steps.size() / 2]))


func _wheels(e: String) -> CarView:
	var v := CarView.new()
	v._dir = "res://data/cars/car_%s/" % e
	v._entry = e
	v._car_json = JSON.parse_string(FileAccess.get_file_as_string(v._dir + "car.json"))
	return v


func _initialize() -> void:
	for detail in 3:
		CarView.wheels_detail = detail
		var parts := 0
		var bad := 0
		for d in DirAccess.get_directories_at("res://data/cars"):
			if not d.begins_with("car_"):
				continue
			var txt := FileAccess.get_file_as_string("res://data/cars/%s/car.json" % d)
			if JSON.parse_string(txt) == null:
				continue
			var v := _wheels(d.substr(4))
			if int(v._car_json.get("chassis", [0, 0, 0, 0, 0, 0])[5]) == 1:
				continue      # (the VULCANO's roof fan)
			for part in ["front_left", "front_right", "rear_wheels"]:
				var res: Array = v._wheel_mesh(part)
				if res.is_empty():
					continue
				parts += 1
				for side: float in ([1.0, -1.0] if part == "rear_wheels" and d != "car_0517" else [0.0]):
					var g := _gap(res[0], res[1], side)
					if g.x > g.y * CarView.GAP_OVER:
						bad += 1
						print("  %s %s side %d: gap %.0f, usual %.0f" % [d, part, side, g.x, g.y])
		var front: Array = _wheels("0069")._wheel_mesh("front_left")
		var faces := 0
		for i in (front[1] as Array).size():
			if (front[1][i] as String).ends_with("@tread"):
				faces += (front[0] as ArrayMesh).surface_get_arrays(i)[Mesh.ARRAY_VERTEX].size() / 6
		print("detail %d: wheel parts %d  gaps %d  STARLIGHT's front wheel %d faces" % [detail, parts, bad, faces])
	CarView.wheels_detail = 0
	for w in [["DESTROYER", "0076"], ["CATARACT", "0135"]]:
		var v := _wheels(w[1])
		for part in ["front_left", "front_right", "rear_wheels"]:
			var res: Array = v._wheel_mesh(part)
			print("%s %s: %s" % [w[0], part, (res[1] as Array).filter(func(n: String): return "/" in n)])
	quit()
