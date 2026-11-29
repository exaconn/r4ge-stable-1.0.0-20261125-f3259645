## The F11 performance overlay (with display): F11 pressed at frame 30, the overlay captured (perf_overlay.png) and
## its text printed at frame 240, F11 again hides it.
## godot --path godot_r4 -s res://tests/perf_overlay_test.gd -- --notitle   (or -- --race --autopilot --noloading)
extends SceneTree

var main: Node
var n := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _f11() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_F11
	ev.pressed = true
	Input.parse_input_event(ev)


func _process(_d: float) -> bool:
	n += 1
	if n == 30:
		_f11()
	if n == int(OS.get_environment("PERF_AT") if OS.get_environment("PERF_AT") != "" else "240"):
		var o: CanvasLayer = root.get_node("PerfOverlay")
		print("overlay shown ", o.visible)
		print(o.get("_text").get_parsed_text())
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/perf_overlay.png")
		_f11()
	if n == int(OS.get_environment("PERF_AT") if OS.get_environment("PERF_AT") != "" else "240") + 10:
		var o: CanvasLayer = root.get_node("PerfOverlay")
		print("overlay hidden ", not o.visible)
		main.call("_quit")
	return false
