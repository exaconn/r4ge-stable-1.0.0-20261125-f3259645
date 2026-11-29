## OPTIONS (with display, -- --notitle): each tab captured (options_tab_K.png), then each test animation started and left after a few seconds (options_test_NAME.png), back to the
## options each time; the music volume set to 40 % and read back from the settings (and its bus).
## godot --path godot_r4 -s res://tests/options_test.gd -- --notitle
extends SceneTree

var main: Node
var n := 0
var step := 0
var tests := ["rules", "truck", "title"]


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _process(_d: float) -> bool:
	n += 1
	var tabs: TabContainer = main.get("_options").tabs
	if n == 5:
		main.call("_show_home")
		main.call("_open_options")
	elif n >= 10 and n < 10 + 5 * 13 and (n - 10) % 13 == 0:
		tabs.current_tab = (n - 10) / 13
	elif n >= 10 and n < 10 + 5 * 13 and (n - 10) % 13 == 10:
		_shot("options_tab_%d.png" % tabs.current_tab)
	elif n == 80:
		(main.get("_options").volumes[AudioBuses.MUSIC] as HSlider).value = 40
	elif n == 110:
		root.get_node("Settings").call("_flush_save")   # (written at the frame's end: Settings.save_soon)
		var cfg := ConfigFile.new()
		cfg.load(main.SETTINGS)
		print("saved music volume: ", cfg.get_value("audio", "volume_music", "?"), "  bus dB ",
				AudioServer.get_bus_volume_db(AudioServer.get_bus_index(AudioBuses.MUSIC)))
		(main.get("_options").volumes[AudioBuses.MUSIC] as HSlider).value = 100
	elif n > 120 and not tests.is_empty():
		if main.get("_test_layer") == null and step == 0:
			main.call("_run_test", tests[0], main.get("_menu").tests.args())
			step = n
		elif step > 0 and n - step == 120:
			_shot("options_test_%s.png" % tests[0])
			print("test ", tests[0], " running: ", main.get("_test_layer") != null)
			main.call("_end_test")
			tests.pop_front()
			step = 0
	elif tests.is_empty():
		print("options still open ", main.get("_options").visible)
		return true
	return false
