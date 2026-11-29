## Main menu frame rate (with display): the main menu shown for 300 frames, then the frame rate, the 3D view's size
## (the window's pixels), the process time and the GPU / CPU render times of the window and of the 3D view.
## godot --path godot_r4 -s res://tests/home_fps.gd -- --notitle [--res=WxH]
extends SceneTree

var main: Node
var n := 0
var t0 := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	n += 1
	if n == 30:
		var home: Node = main.get("_home")
		main.get("_menu").visible = false
		if main.get("_title"):
			main.get("_title").queue_free()
			main.set("_title", null)
		home.visible = true
		t0 = Time.get_ticks_usec()
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		RenderingServer.viewport_set_measure_render_time(main.get("_lounge_vp").get_viewport_rid(), true)
	if n == 330:
		var dt := (Time.get_ticks_usec() - t0) / 300.0
		var vp: SubViewport = main.get("_lounge_vp")
		print("frames %.1f us avg -> %.1f fps; engine fps %d; window %s; 3D view %s" % [dt, 1e6 / dt,
				Engine.get_frames_per_second(), root.get_window().size, vp.size])
		print("process %.1f ms  physics %.1f ms  root gpu %.2f ms cpu %.2f ms  lounge gpu %.2f ms cpu %.2f ms  draw calls %d" % [
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000,
				RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()),
				RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()),
				RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()),
				RenderingServer.viewport_get_measured_render_time_cpu(vp.get_viewport_rid()),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		return true
	return false
