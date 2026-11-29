## DEBUG over the main menu (with display, `-- --notitle`): Shift+F5 leaves the lounge and its song going on behind it
## (debug_overlay.png), the song not started again, R1 the team, not the song; B back on the main menu, a button chosen;
## its Start: the lounge and its song stopped, the race; R1 there the next song, its title in the same pop-up as the
## main menu's (race_music_popup.png); the race over, DEBUG over the lounge again, the song back.
## godot --path godot_r4 -s res://tests/debug_overlay_test.gd -- --notitle
extends SceneTree

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var t := 0.0
var step := 0
var t_step := 0.0
var pos := 0.0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shift_f5() -> void:
	for p in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_F5
		e.physical_keycode = KEY_F5
		e.shift_pressed = true
		e.pressed = p
		Input.parse_input_event(e)


func _next(dt: float) -> void:
	step += 1
	t_step = t + dt


func _shot(f: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + f)


func _process(d: float) -> bool:
	t += d
	if t < t_step:
		return false
	var home: HomeMenu = main.get("_home")
	var menu: Control = main.get("_menu")
	var music: Node = main.get("_music")
	var player: AudioStreamPlayer = music.get("_list")
	var race: Race = main.get("_race")
	match step:
		0:
			main.call("_show_home")
			_next(6.0)
		1:
			pos = player.get_playback_position()
			print("home: song '%s' active %s playing %s at %.1f" % [music.playlist_title(), music.playlist_active, player.playing, pos])
			_shift_f5()
			_next(2.0)
		2:
			print("DEBUG: visible %s  over home %s  home covered %s  lounge %s  song '%s' active %s paused %s from %.1f to %.1f  mood '%s'" % [
					menu.visible, menu.get_index() > home.get_index(), home.covered, main.get("_lounge_race") != null,
					music.playlist_title(), music.playlist_active, player.stream_paused, pos, player.get_playback_position(),
					main.get("_music").mood])
			print("focus: ", root.get_viewport().gui_get_focus_owner())
			_shot("debug_overlay.png")
			pos = player.get_playback_position()
			TestInput.act("r4_next_music")
			_next(1.0)
		3:
			print("R1 in DEBUG: song '%s'" % music.playlist_title())
			TestInput.act("ui_cancel")
			_next(1.0)
		4:
			print("B: DEBUG visible %s  covered %s  focus %s" % [menu.visible, home.covered, root.get_viewport().gui_get_focus_owner()])
			_shift_f5()
			_next(1.0)
		5:
			menu.get("start").pressed.emit()
			_next(1.0)
		6:
			if race == null or race.state < 2:
				t_step = t + 0.5
				return false
			print("race: home visible %s  lounge %s  song active %s  DEBUG %s" % [home.visible,
					main.get("_lounge_race") != null, music.playlist_active, menu.visible])
			Input.action_press("r4_next_music")
			_next(0.1)
		7:
			Input.action_release("r4_next_music")
			_next(0.4)
		8:
			var info: Label = race.hud.get("_info")
			print("R1 in the race: track %s  HUD song '%s' (race '%s')  equaliser %s" % [race._music_file(), info.text,
					race.song_title, (race.hud.get("_eq") as Control).visible])
			_shot("race_music_popup.png")
			_next(3.5)
		9:
			print("HUD song after 3.5 s '%s'" % (race.hud.get("_info") as Label).text)
			main.call("_after_race", {"place": 1})
			race.queue_free()
			main.set("_race", null)
			_next(3.0)
		10:
			print("back: DEBUG %s  home covered %s  lounge %s  song active %s  mood '%s'" % [menu.visible, home.covered,
					main.get("_lounge_race") != null, music.playlist_active, main.get("_music").mood])
			_shot("debug_after_race.png")
			quit()
			return true
	return false
