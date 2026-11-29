## Race buttons: select / H hide and show the HUD, the view button and L1 cut the camera (the frame after the switch shows the new place, no slide
## from the old one), L1 held turns the view round (rear_view.png saved), R1 plays the next music track, and Start during
## the replay goes back to the menu (no pause) after the game's 45 frames, the last 30 fading to black
## (fade_white.png: the replay's first frames out of white; fade_black.png: on the way out). godot --path godot_r4 -s res://tests/race_keys_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var exited := false
var watch := 0        # frames to check after a view switch: the drawn camera is already the new one
var cut_ok := true
var cuts := 0
var prev_pos := Vector3.ZERO   # camera placed on the tick before the last one
var last_pos := Vector3.ZERO


func _initialize() -> void:
	race = Race.new()
	race.course_id = 1
	race.car_entry = "0018"
	race.demo = true
	race.exit_requested.connect(func(): exited = true)
	root.add_child(race)


func _process(_delta: float) -> bool:
	if not is_instance_valid(race):
		n += 1
		return TestExit.end(self, n >= 393)
	if watch > 0:
		watch -= 1
		var a := race.camera.get_global_transform_interpolated().origin
		var b := race.camera.global_transform.origin
		# drawn between the last two placements: at most one tick of the car's own motion behind (a slide from the
		# old view is several metres)
		if a.distance_to(b) > prev_pos.distance_to(last_pos) + 0.3:
			cut_ok = false
			print("slide: drawn %s, placed %s" % [a, b])
	return false


func _physics_process(_delta: float) -> bool:
	if not is_instance_valid(race):
		return false   # (freed at the end: _process quits two frames later, the audio's playbacks let go)
	n += 1
	prev_pos = last_pos
	last_pos = race.camera.global_transform.origin
	if n in [250, 260, 270, 280]:
		Input.action_press("r4_view")   # chase 2, chase 3, in-car, chase
	if n in [251, 261, 271, 281]:
		Input.action_release("r4_view")
		cuts += 1
		watch = 3
	if n == 293:
		OS.delay_msec(200)   # (the HUD's button counts a press after 150 ms released: PressGuard)
	if n in [288, 294]:
		Input.action_press("r4_hud")   # select / H: the HUD hidden, then shown again
	if n in [289, 295]:
		Input.action_release("r4_hud")
	if n == 292 or n == 298:
		var g: Control = race.hud.get("_gauges")
		print("HUD hidden %s, gauges shown %s" % [race.hud.hidden, g.visible])
		if race.hud.hidden != (n == 292) or g.visible != (n == 298):
			push_error("select / H did not toggle the HUD")
	if n == 300:
		watch = 3
		Input.action_press("r4_rear_view")
	if n == 305:
		print("rear view orbit_yaw 0x%x" % race.cam.orbit_yaw)
		root.get_viewport().get_texture().get_image().save_png("user://rear_view.png")
		Input.action_release("r4_rear_view")
	if n == 307:
		print("released orbit_yaw 0x%x" % race.cam.orbit_yaw)
		print("music before ", race._music_file())
		Input.action_press("r4_next_music")
	if n == 308:
		Input.action_release("r4_next_music")
	if n == 310:
		print("music after ", race._music_file(), "  playing ", race.audio.music.playing)
		race._start_replay()
	if n == 313:
		root.get_viewport().get_texture().get_image().save_png("user://fade_white.png")
	if n == 340:
		Input.action_press("r4_menu")
	if n == 341:
		Input.action_release("r4_menu")
	if n == 345:
		print("after Start: paused ", race.paused, "  exit requested ", exited, " (not yet)")
	if n == 375:
		root.get_viewport().get_texture().get_image().save_png("user://fade_black.png")
	if n == 390:
		print("replay ", race.replay.playing, "  paused ", race.paused, "  exit requested ", exited)
		print("view switches %d, cut ok %s" % [cuts, cut_ok])
		var ok := exited and not race.paused and cut_ok
		print("PASS" if ok else "FAIL")
		race.queue_free()
	return false
