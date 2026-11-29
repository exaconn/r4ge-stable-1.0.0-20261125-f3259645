## The lounge (with display, `-- --notitle`): on the main menu, a demonstration runs behind it (captured
## lounge.png), its music and not the menu's; R1 (r4_next_music) the next song, its title shown; left alone 45 s,
## no DEMONSTRATION starts; its end (forced) goes on to the next one; TIME ATTACK stops it (the menu's music back),
## B back to the main menu starts one again; OPTIONS > Music, section Menu, none selected: no song (the
## demonstration's own always muted), all selected again: a song back.
## godot --path godot_r4 -s res://tests/lounge_test.gd -- --notitle
extends SceneTree

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var t := 0.0
var step := 0
var t_step := 0.0
var first: Race


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _next(dt: float) -> void:
	step += 1
	t_step = t + dt


func _process(d: float) -> bool:
	t += d
	if t < t_step:
		return false
	var home: HomeMenu = main.get("_home")
	var race: Race = main.get("_lounge_race")
	var music: MusicPlayer = main.get("_music")
	match step:
		0:
			main.call("_show_home")
			_next(8.0)
		1:
			root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/lounge.png")
			first = race
			print("lounge: race %s demonstration %s lounge %s state %d  home lounge %s  menu music '%s'  race music %s" % [
					race != null, race.demonstration, race.lounge, race.state, home.lounge, music.mood,
					race.audio.music.playing])
			TestInput.act("r4_next_music")
			_next(1.0)
		2:
			print("R1: shown '%s'  (playlist: %s)" % [main.call("_menu_song"), main.get("_music").playlist_title()])
			_next(45.0)
		3:
			print("idle 45 s: no DEMONSTRATION over it: race %s  title %s" % [main.get("_race"), main.get("_title")])
			race.set("_demo_t", Race.DEMO_FRAMES - 5)
			_next(4.0)
		4:
			print("demo end: next race %s  same as before %s" % [race != null, race == first])
			home.buttons[HomeMenu.TIME_ATTACK].pressed.emit()
			_next(1.0)
		5:
			if main.get("_title") != null:
				TestInput.act("ui_accept")   # the mode's opening
				_next(1.0)
				step = 5
				return false
			print("TIME ATTACK: lounge viewport %s  menu music '%s'" % [main.get("_lounge_vp"), music.mood])
			TestInput.act("ui_cancel")
			_next(2.0)
		6:
			print("back: home visible %s  lounge race %s" % [home.visible, race != null])
			main.get("_options").music_tab.call("_select_all", "menu")
			_next(1.0)
		7:
			race = main.get("_lounge_race")
			print("none selected: lounge music muted %s  menu music '%s'  playlist active %s  song '%s'" % [
					race.audio.music_muted, music.mood, main.get("_music").playlist_active, main.get("_music").playlist_title()])
			main.get("_options").music_tab.call("_select_all", "menu")
			print("all selected: playlist songs %d" % main.get("_music").get("_order").size())
			main.call("_quit")
			step = 8
	return false
