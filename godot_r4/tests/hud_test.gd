## The race HUD: a time attack (demo pilot) with the course's records set far off (the lap record and its
## splits): the line of lap 2 must show NEW RECORD (hud_record.png), not a gap; the song playing bottom
## left (its title, after the equaliser); the tachometer's glow on when the headlights are (printed each time they change; hud_night.png on the
## first lit frame); the announcer's "best lap" turned off (Announcer.off) must not be queued.
## godot --path godot_r4 -s res://tests/hud_test.gd -- --race --autopilot --course=9 --noloading
extends SceneTree

var main: Node
var _primed := false
var _glow := false
var _record_seen := false
var _night_shot := false


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(OS.get_user_data_dir() + "/" + name)
	print("saved ", OS.get_user_data_dir() + "/" + name)


func _physics_process(_delta: float) -> bool:
	var race: Race = main.get("_race")
	if race == null or race.splits_best.size() != 3:
		return false
	var hud: RaceHud = race.hud
	if not _primed:
		_primed = true
		race.record_lap_ms = 9999999
		race.splits_best = [9999999, 9999999, 9999999]
		Announcer.off["best_lap"] = true
	var gauges: HudGauges = hud.get("_gauges")
	if gauges.glow != _glow:
		_glow = gauges.glow
		print("frame %d headlights %d tach glow %s" % [race.frame, race.view.lighting.flags & 1, _glow])
		if _glow and not _night_shot:
			_night_shot = true
			_shot("hud_night.png")
	if race.split_record and race.split_show == 55 and not _record_seen:
		_record_seen = true
		var diff: Label = hud.get("_split_diff")
		print("lap %d line: split_record %s  text '%s'  colour %s  ref %d now %d" % [race.lap, race.split_record,
				diff.text, diff.get_theme_color("font_color"), race.split_ref, race.split_time])
		print("song: '", (hud.get("_info") as Label).text, "'  race song '", race.song_title, "'  equaliser ", (hud.get("_eq") as Control).visible)
		print("announcer queue ", race.announcer.words, "  best lap phrase words ", race.announcer.phrases[9])
		_shot("hud_record.png")
	if race.split_show == 55 and not race.split_record and race.lap >= 2:
		print("lap %d split %d: '%s'" % [race.lap, race.split_last, (hud.get("_split_diff") as Label).text])
	if race.lap >= 3:
		Announcer.off.clear()
		print("done")
		quit()
	return false
