## The first start's RebuildScreen (with display): without the disc (its message, rebuild_nodisc.png), then rebuilding
## (its bar at 40 %, rebuild_progress.png); the texts and the bar in the middle of the window. GameDisc finding an
## "R4.bin" next to the executable as the game's disc (a link to the lab's image there, removed after).
## godot --path godot_r4 -s res://tests/rebuild_screen_test.gd
extends SceneTree

var rs: RebuildScreen
var n := 0


func _initialize() -> void:
	GameDisc._looked = true            # (no disc)
	GameDisc._path = ""
	rs = RebuildScreen.new()
	root.add_child(rs)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _process(_d: float) -> bool:
	n += 1
	if n == 10:
		_shot("rebuild_nodisc.png")
		var box := rs.get_child(1).get_child(0) as Control
		var c := box.get_global_rect().get_center()
		var w := Vector2(root.get_viewport().get_visible_rect().size)
		print("no disc: box centre %s, window centre %s" % [c, w / 2.0])
		# rebuilding (the screen's state as its worker reports it, nothing written)
		rs.set("_waiting_disc", false)
		(rs.get("_bar") as ProgressBar).visible = true
		rs.set("_task", 0)
		rs.call("_report", "courses (4 / 11)", 0.4)
	elif n == 20:
		_shot("rebuild_progress.png")
		var bar := rs.get("_bar") as ProgressBar
		print("rebuilding: bar centre x %.0f, window centre x %.0f" % [bar.get_global_rect().get_center().x,
				root.get_viewport().get_visible_rect().size.x / 2.0])
		rs.set("_task", -1)
		# R4.bin next to the executable
		var link := OS.get_executable_path().get_base_dir().path_join(GameDisc.SHORT_NAME)
		var da := DirAccess.open(link.get_base_dir())
		var can := da != null and da.create_link(ProjectSettings.globalize_path("res://../bin/" + GameDisc.NAME), link) == OK
		GameDisc._looked = false
		GameDisc._path = ""
		var found := GameDisc.path()
		print("R4.bin found: %s (%s)" % [found == link, found] if can else "R4.bin: the executable's folder cannot be written")
		if can:
			DirAccess.remove_absolute(link)
		quit()
	return false
