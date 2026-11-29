## OPTIONS > Video, the reflections (with display, `-- --notitle`): the main menu's demonstration at the size and rate set
## for every car, whatever "Rival reflections"; in a Grand Prix, every rival's cube at "Reflection quality (rivals)" and
## "Reflection rate (rivals)" whatever its distance, measured at 30 then 15; Off: no modern pass on the rivals; DEBUG's
## BONUS; the pages' moves; no FLAC.
## godot --path godot_r4 -s res://tests/refl_rates_test.gd -- --notitle --autopilot
extends SceneTree

var main: Node
var t := 0.0
var step := 0
var t_step := 0.0
var counts: Array = []
var t_count := 0.0
var grid_checks := 0
var grid_bad := 0
var grid_changes := 0
var grid_last := ""
var swapped := false


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _next(dt: float) -> void:
	step += 1
	t_step = t + dt


func _pick(option: String, i: int) -> void:
	var o: OptionButton = (main.get("_options") as Control).get(option)
	o.select(i)
	o.item_selected.emit(i)


func _cubes(race: Race) -> Array:
	return race.get("_rival_cubes").get("_cubes")


func _show(what: String, race: Race) -> void:
	var sizes := []
	var rates := []
	for c in _cubes(race):
		sizes.append((c as CarReflections).get("_views")[0].size.x)
		rates.append((c as CarReflections).rate)
	print("%s: player %d at %d  cubes %d  sizes %s  rates %s" % [what, race.get("_reflections").get("_views")[0].size.x,
			race.reflections_rate, sizes.size(), sizes, rates])


## The rivals, nearest first, with the cube each has (-1 none).
func _ranks(race: Race) -> String:
	var rc: Node = race.get("_rival_cubes")
	var out := []
	for v: CarView in race.rival_views:
		out.append([snappedf(race.camera.global_position.distance_to(v.body_centre()), 0.1), (rc.get("_cars") as Array).find(v)])
	out.sort()
	return str(out.slice(0, 5))


func _start_count(race: Race) -> void:
	counts = _cubes(race).map(func(c): return (c as Object).get("_cubes"))
	t_count = t


func _measured(race: Race) -> String:
	var out := []
	var cubes := _cubes(race)
	for j in cubes.size():
		out.append(snappedf(((cubes[j] as Object).get("_cubes") - counts[j]) / (t - t_count), 0.1))
	return "cubes begun per second %s  (%d fps)" % [out, Engine.get_frames_per_second()]


func _off_shown(race: Race) -> Array:
	var off := 0
	for v: CarView in race.rival_views:
		var slot: Array = v.get("_env_slots")[0]
		var sm := (slot[0] as ArrayMesh).surface_get_material(slot[1]) as ShaderMaterial
		if sm.shader.resource_path.ends_with("_off.gdshader"):
			off += 1
	return [off, race.rival_views.size()]


## A cube's rate under the budget of faces (CarReflections.step): its cubes begun in 30 s of ticks, its centre moving.
func _budget_rates() -> void:
	for rate in [30.0, 15.0, 7.5, 3.75, 1.875]:
		var c := CarReflections.new()
		c.global = false
		c.in_turn = true
		c.rate = rate
		root.add_child(c)
		c.build(1)
		for k in 900:
			c.step(Vector3(k, 0, 0), true)
			(c.get("_pending") as Array).clear()
		print("rate %s: %s cubes a second" % [rate, snappedf(c.get("_cubes") / 30.0, 0.01)])
		c.free()


## In the grid's views: each cube's car on that cube's layer, the others on layer 1, the ranks by distance.
func _check_ranks(race: Race) -> void:
	var rc: Node = race.get("_rival_cubes")
	if rc == null or race.camera == null:
		return
	var cars: Array = rc.get("_cars")
	var cubes: Array = rc.get("_cubes")
	if cubes.is_empty():
		return
	for v: CarView in race.rival_views:
		var j := cars.find(v)
		var want: int = RivalCubes.LAYERS[j] if j >= 0 else 1
		grid_checks += 1
		if (v.parts["body"] as VisualInstance3D).layers != want:
			grid_bad += 1
	for j in cars.size():
		if cars[j] != null:
			var mask: int = (cubes[j] as CarReflections).get_cull_mask()
			if mask & RivalCubes.LAYERS[j]:
				grid_bad += 1
	if not swapped and not cars.has(null):
		# the camera next to the third car: the ranks turned over, each car on its new cube's layer
		swapped = true
		var saved := race.camera.global_transform
		var before := cars.duplicate()
		race.camera.global_position = (cars[2] as CarView).body_centre()
		rc.call("_pick", race.get("_reflections").get_cull_mask())
		var ok := true
		for j in cars.size():
			ok = ok and cars[j] != null and (cars[j] as CarView).parts["body"].layers == RivalCubes.LAYERS[j]
		print("swap: %s to %s  layers %s  sizes kept %s" % [before.map(func(v): return race.rival_views.find(v)),
				cars.map(func(v): return race.rival_views.find(v)), ok, cubes.map(func(c): return (c as CarReflections).face_size())])
		race.camera.global_transform = saved
	var held := str(cars.map(func(v): return race.rival_views.find(v)))
	if held != grid_last:
		grid_last = held
		grid_changes += 1
		var dist := cars.map(func(v): return -1.0 if v == null else snappedf(race.camera.global_position.distance_to((v as CarView).body_centre()), 0.1))
		if grid_changes <= 6:
			print("grid: cars %s at %s m" % [held, dist])


func _process(d: float) -> bool:
	t += d
	if step == 6 and main.get("_race") != null:
		_check_ranks(main.get("_race"))
	if t < t_step:
		return false
	match step:
		0:
			_budget_rates()
			main.call("_show_home")
			_next(5.0)
		1:
			var o: Control = main.get("_options")
			(main.get("_lounge_race") as Race).reflections_in_race = true   # (the cubes show while racing, the demonstration too)
			print("options: tail gain in %s  rival items %s  quality items %d" % [
					(o.get("tail_gain") as Node).get_parent().get_parent().name,
					"car reflections %d..%d" % [(o.get("car_refl") as HSlider).min_value, (o.get("car_refl") as HSlider).max_value],
					(o.get("refl_size") as OptionButton).item_count])
			print("formats ", MusicList.FORMATS)
			(o.get("car_refl") as HSlider).value = 1          # the player's alone (rivals Off): not the demonstration's
			print("rival items: quality %d  rate %d" % [(o.get("rival_refl_size") as OptionButton).item_count,
					(o.get("rival_refl_rate") as OptionButton).item_count])
			_next(2.0)
		2:
			var lr: Race = main.get("_lounge_race")
			_show("lounge, rivals Off", lr)
			print("lounge passes off ", _off_shown(lr))
			_pick("refl_rate", 0)
			_next(2.0)
		3:
			_show("lounge at 15", main.get("_lounge_race"))
			_pick("refl_rate", 2)
			_next(2.0)
		4:
			_show("lounge at 60", main.get("_lounge_race"))
			((main.get("_options") as Control).get("car_refl") as HSlider).value = 4
			main.call("_open_debug")
			_next(1.0)
		5:
			var m: Control = main.get("_menu")
			var page: Node = m.get("page")
			var st: OptionButton = m.get("stage")
			print("debug title gone ", not page.has_node("Title") and not page.has_node("Subtitle"))
			var names := func(): return m.get("car_list").map(func(k): return m.get("all_cars")[k]["name"])
			st.select(6)
			for tuning in 4:
				m.set("ta_tuning", tuning)
				m.call("refresh_cars")
				print("BONUS, tuning %d: %s" % [tuning, names.call()])
			st.select(5)
			m.set("ta_tuning", 1)
			m.call("refresh_cars")
			print("EXTRA, PRC: %s" % [names.call()])
			var md: OptionButton = m.get("mode")
			md.select(2)
			m.set("et_sel", 16)
			m.call("on_mode")
			print("trial 17: %s  stage %s" % [names.call(), st.get_item_text(st.selected)])
			m.set("et_sel", 0)
			md.select(1)
			m.call("on_mode")
			print("GP cars ", m.get("car_list").size())
			(m.get("start") as Button).pressed.emit()
			_next(1.0)
		6:
			var race: Race = main.get("_race")
			if race == null or race.state < 2 or race.rival_views.is_empty():
				t_step = t + 0.5
				return false
			print("grid: %d checks  %d wrong  %d changes" % [grid_checks, grid_bad, grid_changes])
			race.reflections_in_race = true
			race.reflections_rate = 60
			_next(4.0)
		7:
			var race: Race = main.get("_race")
			_show("race at 60", race)
			print(_ranks(race))
			_start_count(race)
			_next(4.0)
		8:
			var race: Race = main.get("_race")
			print(_measured(race))
			print(_ranks(race))
			race.reflections_rate = 30
			_next(0.5)
		9:
			var race: Race = main.get("_race")
			_show("race at 30", race)
			_start_count(race)
			_next(4.0)
		10:
			var race: Race = main.get("_race")
			print(_measured(race))
			RivalCubes.rate = 15.0
			_next(0.5)
		11:
			var race: Race = main.get("_race")
			_show("race at 30, rivals at 15", race)
			_start_count(race)
			_next(4.0)
		12:
			var race: Race = main.get("_race")
			print(_measured(race))
			RivalCubes.rate = 30.0
			print("passes off before Off ", _off_shown(race))
			print("fps with the cubes ", Engine.get_frames_per_second())
			RivalCubes.count = 0
			_next(2.5)
		13:
			var race: Race = main.get("_race")
			_show("race, Off", race)
			print("fps Off ", Engine.get_frames_per_second())
			print("passes off ", _off_shown(race))
			RivalCubes.count = 1
			_next(0.5)
		14:
			var race: Race = main.get("_race")
			_show("race, nearest only", race)
			print("passes off ", _off_shown(race))
			quit()
			return true
	return false
