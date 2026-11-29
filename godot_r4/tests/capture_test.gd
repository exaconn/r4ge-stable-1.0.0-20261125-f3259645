## Debug tools check: F12 capture (normal + material view + infos.txt) and the material picker on the capture.
## godot --path godot_r4 -s res://tests/capture_test.gd -- --course=15
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var n := 0
var main: Node
var at := 400   # capture frame (--capat=N)
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capat="):
			at = int(a.substr(8))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_delta: float) -> bool:
	n += 1
	if n == 5:
		main.call("_start")
	if n == at:
		var race: Race = main.get("_race")
		race.capture()
	if n == at + 120:
		var race: Race = main.get("_race")
		race.set_matid(true)
	if n == at + 130:
		var race: Race = main.get("_race")
		var img := race.get_viewport().get_texture().get_image()
		print("centre material: ", race.matid_at(img, Vector2i(img.get_width() / 2, img.get_height() * 5 / 8)))
		# the player's car: none of its pixels a course material (the material view recolours the course alone:
		# rounded, a third of a car's colours read as some material, F9 then shifting one never clicked)
		var k := Vector2(img.get_size()) / race.get_viewport().get_visible_rect().size
		var c := race.camera.unproject_position(race.view.body_centre())
		var named := 0
		for dy in range(-30, 31, 6):
			for dx in range(-60, 61, 6):
				if race.matid_at(img, Vector2i((c + Vector2(dx, dy)) * k)) != "":
					named += 1
		print("%s the car's pixels named as a course material: %d of 231" % ["ok  " if named == 0 else "FAIL", named])
		if named > 0:
			fails += 1
		# the material under the mouse, live at the top of the screen (Race._update_hover)
		var vp := race.get_viewport().get_visible_rect().size
		race.get_viewport().warp_mouse(Vector2(vp.x / 2, vp.y * 5 / 8))
	if n == at + 140:
		var race: Race = main.get("_race")
		var hover: Label = race.get("_hover")
		print("hover: ", hover.text if hover else "(none)")
		# a click: noted in Race.NOTES_FILE
		var vp := race.get_viewport().get_visible_rect().size
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.position = Vector2(vp.x / 2, vp.y * 5 / 8)
		Input.parse_input_event(e)
	if n == at + 150:
		var notes := FileAccess.get_file_as_string(Race.NOTES_FILE).strip_edges().split("\n")
		print("notes: ", notes[-1] if notes.size() > 0 else "(none)")
	return TestExit.end(self, n > at + 155, 1 if fails > 0 else 0)
