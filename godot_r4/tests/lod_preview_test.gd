## DEBUG's car preview in full screen, its LOD button (CarPicker.set_lod_level; with display, `-- --notitle`): each
## level shown in turn, the button's text (level, triangles) printed, a picture each (user://lod_preview_<k>.png); the
## level back to 0 out of full screen; the button not offered in the other previews.
## godot --path godot_r4 -s res://tests/lod_preview_test.gd -- --notitle
extends SceneTree

var main: Node
var t := 0.0
var t_step := 3.0
var step := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(d: float) -> bool:
	t += d
	if t < t_step:
		return false
	t_step = t + 1.0
	var m: Node = main.get("_menu")
	var p: Node = m.get("picker") if m else null
	if step >= 3 and step <= 6:
		var k := step - 3
		var cv := p.get("_view") as CarView
		var shown := []
		for nm: String in cv.parts:
			if (cv.parts[nm] as Node3D).is_visible_in_tree():
				shown.append(nm)
		for lk: int in cv.lods:
			if (cv.lods[lk] as Node3D).is_visible_in_tree():
				shown.append("lod%d" % lk)
		print("  picker visible %s  vp mode %s  angle %s" % [(p as Control).is_visible_in_tree(),
				(p.get("_vp") as SubViewport).render_target_update_mode, p.get("_angle")])
		print("level %d: %s  (view lod %d; shown %s)" % [k, (p.get("_lod_btn") as Button).text, cv.lod, shown])
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/lod_preview_%d.png" % k)
	match step:
		0:
			main.call("_show_debug")   # (DEBUG over the main menu, as Shift+F5)
			print("debug shown ", (main.get("_menu") as Control).is_visible_in_tree(), "  home ", (main.get("_home") as Control).visible)
		1:
			p = main.get("_menu").get("picker")
			p.call("set_full_screen", true)
			print("button shown ", (p.get("_lod_btn") as Button).is_visible_in_tree())
		2, 3, 4, 5:
			var k := step - 2
			p.call("set_lod_level", k)
		6:
			p.call("set_full_screen", false)
			print("out of full screen: level %d  button shown %s" % [p.get("lod_level"),
					(p.get("_lod_btn") as Button).is_visible_in_tree()])
			quit()
			return true
	step += 1
	return false
