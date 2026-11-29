## OPTIONS > Music and R1 (with display, -- --notitle): the sections' lists (a file of Music/Race, written for the test
## and removed, among them), Select all / none, a song moved, the shuffle's start and none ticked (MusicList), R1
## short then long in a race (the next song in the list's order, then one at random), a song of the player's read and
## playing, its end under shuffle; the tab captured (music_tab.png). The settings left in user://, the runner's to clear.
extends SceneTree

const FILE := "_test_song.wav"
var main: Node
var n := 0
var race: Race
var tab: Node


func _initialize() -> void:
	var w := FileAccess.open(MusicList.folder("race").path_join(FILE), FileAccess.WRITE)
	var pcm := PackedByteArray()
	pcm.resize(22050)   # half a second, 22 kHz, 8 bits: silence
	pcm.fill(128)
	w.store_buffer("RIFF".to_ascii_buffer())
	w.store_32(36 + pcm.size())
	w.store_buffer("WAVEfmt ".to_ascii_buffer())
	w.store_32(16); w.store_16(1); w.store_16(1); w.store_32(44100); w.store_32(44100); w.store_16(1); w.store_16(8)
	w.store_buffer("data".to_ascii_buffer())
	w.store_32(pcm.size())
	w.store_buffer(pcm)
	w.close()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_d: float) -> bool:
	n += 1
	if n == 10:
		var o: Control = main.get("_options")
		tab = o.get("music_tab")
		tab.refresh()
		var race_list: VBoxContainer = tab.get("_lists")["race"]
		var menu_list: VBoxContainer = tab.get("_lists")["menu"]
		print("rows: menu ", menu_list.get_child_count(), " race ", race_list.get_child_count())
		print("file in Race ", race_list.get_children().any(func(r): return r.get_meta("key") == "file:" + FILE),
				"  in Menu ", menu_list.get_children().any(func(r): return r.get_meta("key") == "file:" + FILE))
		# select none, then all
		tab.call("_select_all", "race")
		print("none: off ", (root.get_node("Settings").call("get_value", "music/race_off") as Array).size(), "  start '", MusicList.race_start(), "'")
		tab.call("_select_all", "race")
		print("all: off ", (root.get_node("Settings").call("get_value", "music/race_off") as Array).size(), "  start ", MusicList.race_start())
		# the file moved to the top
		var row: Control = race_list.get_child(race_list.get_child_count() - 1)
		while row.get_index() > 0:
			tab.call("_move", "race", row, -1)
		tab.call("_move", "race", row, -1)   # (already first: nothing)
		print("first now ", MusicList.scan("race")[0]["key"], "  second ", MusicList.scan("race")[1]["key"])
		root.get_node("Settings").call("set_value", "music/race_shuffle", true)
		var picks := {}
		for i in 40:
			picks[MusicList.race_start()] = true
		print("shuffle: ", picks.size(), " different starts in 40")
		root.get_node("Settings").call("set_value", "music/race_shuffle", false)
		print("no shuffle: start ", MusicList.race_start())
	if n == 20:
		var o: Control = main.get("_options")
		o.visible = true
		(o.find_child("Tabs", true, false) as TabContainer).current_tab = 4
	if n == 40:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/music_tab.png")
		tab.call("_select_all", "race")
	if n == 44:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/music_tab_none.png")
		tab.call("_select_all", "race")
	if n == 46:
		(main.get("_options") as Control).visible = false
		race = Race.new()
		race.course_id = 1
		race.car_entry = "0018"
		root.add_child(race)
	if n == 60:
		print("race starts on ", race._music_file())
		race._music_file()
		race.music_track = MusicList.scan("race")[1]["track"]
		print("from ", race.music_track)
		Input.action_press("r4_next_music")
	if n == 61:
		Input.action_release("r4_next_music")
	if n == 63:
		print("short press: ", race.music_track, " (the list's third ", MusicList.scan("race")[2]["track"], ")")
		Input.action_press("r4_next_music")
	if n == 80:
		print("held 17 ticks: ", race.music_track)
		Input.action_release("r4_next_music")
	if n == 82:
		print("after the release, no other song: ", race.music_track)
		race.music_track = MusicList.scan("race")[-1]["track"]
		race.next_music()   # the list loops round to the first: the file
		print("next from the last: ", race.music_track.get_file())
	if n == 90:
		print("file playing ", race.audio.music.playing, " ", race.audio.music.stream)
		race.music_shuffle = true
		race.audio.play_music(race.music_track, false)
	if n == 125:
		print("after its end under shuffle: ", race.music_track.get_file(), "  playing ", race.audio.music.playing)
		DirAccess.remove_absolute(MusicList.folder("race").path_join(FILE))
		return true
	return false
