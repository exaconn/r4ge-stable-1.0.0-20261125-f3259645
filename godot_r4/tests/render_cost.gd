## Render cost of a race (debug, not in the suite): draw calls, objects and primitives of the frame, every 60 frames,
## in a Grand Prix race (--gp) or a time attack (the projected shadows' masks drawn); --carlod=N: CarView.lod_scale; --draw=N: Race.draw_scale; the rivals' levels of detail. godot --path godot_r4 -s res://tests/render_cost.gd -- --gp --course=9
extends SceneTree

var main: Node
var n := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	n += 1
	if n == 5:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--carlod="):
				CarView.lod_levels = PackedFloat32Array()   # (OPTIONS > Video, Car detail distance: the game's times N)
				CarView.lod_scale = float(a.substr(9))
			if a.begins_with("--shadows="):
				CarView.shadow_style = int(a.substr(10))   # (OPTIONS > Video, Car shadows)
			if a.begins_with("--draw="):
				Race.draw_scale = float(a.substr(7))     # (OPTIONS > Video, Scenery draw distance)
		if OS.get_cmdline_user_args().has("--gp"):
			main.get("_menu").mode.select(1)
		main.call("_start")
	var race: Race = main.get("_race")
	if race and n == 900:
		print("-- rivals hidden")
		for v: CarView in race.rival_views:
			for p: Node3D in v.parts.values():
				p.visible = false
	if race and n == 1100:
		print("-- course hidden too")
		for c in race.get_children():
			if c.name.begins_with("Course") or c is MeshInstance3D:
				(c as Node3D).visible = false
	if race and n == 1300:
		print("-- reflections off too")
		race.set("reflections_in_race", false)
	if race and race.frame > 0 and n % 60 == 0:
		var rs := RenderingServer
		var lv := race.rival_views.map(func(v: CarView): return v.lod)
		var masks := (race.rival_views + [race.view]).filter(func(v: CarView): return v._proj_vp != null and \
				v._projected and v._shown and v.lod <= 1).size()   # (masks live: drawn each tick they moved)
		print("frame %d  lods %s  projected masks %d  draw calls %d  objects %d  primitives %d  fps %d" % [race.frame, lv, masks,
				rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
				rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				Engine.get_frames_per_second()])
	return n > 1450
