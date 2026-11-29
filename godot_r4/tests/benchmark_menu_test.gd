## OPTIONS > Benchmark from the main menu (with display, -- --notitle): its page pictured (options_benchmark.png),
## Run pressed: the benchmark race with the frame limiter off (Engine.max_fps 0); `--abort`: left at tick 400 (the
## pause's Exit: no result), else run to its finish at 8x time (the figures meaningless); back on the main menu, the
## options open on Benchmark with the result (options_benchmark_done.png), the frame limiter back; the pads'
## vibration off while it runs, back after.
## godot --path godot_r4 -s res://tests/benchmark_menu_test.gd -- --notitle [--abort]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var main: Node
var n := 0
var ran := false
var abort := false


func _initialize() -> void:
	abort = OS.get_cmdline_user_args().has("--abort")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _process(_d: float) -> bool:
	n += 1
	var opts = main.get("_options")   # (untyped: OptionsMenu reads the Settings autoload, unknown when this compiles)
	if n == 5:
		main.call("_show_home")
		main.call("_open_options")
		opts.tabs.current_tab = opts.tabs.get_tab_idx_from_control(opts.tabs.get_node("Benchmark"))
	elif n == 20:
		_shot("options_benchmark.png")
		print("benchmark tab: %s, scenes %d, run enabled %s" % [opts.tabs.get_tab_title(opts.tabs.current_tab),
				(opts.get_node("%BenchScene") as OptionButton).item_count,
				not (opts.get_node("%BenchRun") as Button).disabled])
		(opts.get_node("%BenchRun") as Button).pressed.emit()
		if not abort:
			Engine.time_scale = 8.0
	elif n > 20 and not ran:
		var b = main.get("_benchmark")
		if b:
			ran = true
			print("running: options shown %s, home shown %s, max_fps %d, vibration %s" % [opts.visible,
					(main.get("_home") as Control).visible, Engine.max_fps, PadRumble.enabled])
	elif ran and abort and main.get("_benchmark") != null and (main.get("_benchmark") as Race).frame >= 400:
		(main.get("_benchmark") as Race).exit_requested.emit()
	elif ran and main.get("_benchmark") == null:
		Engine.time_scale = 1.0
		if n % 30 == 0:
			_shot("options_benchmark_done.png")
			if opts.tabs.get_current_tab_control().name != "Benchmark":
				push_error("back on the %s tab, not Benchmark" % opts.tabs.get_current_tab_control().name)
			print("back: options shown %s on %s, max_fps %d, vibration %s\nresult:\n%s" % [opts.visible,
					opts.tabs.get_tab_title(opts.tabs.current_tab), Engine.max_fps, PadRumble.enabled,
					(opts.get_node("%BenchResult") as Label).text])
			return TestExit.finish(self)
	return TestExit.end(self, n > 200000)
