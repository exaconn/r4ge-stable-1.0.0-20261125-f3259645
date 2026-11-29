## The rivals' headlights for the mirror and the reflections (with display, `-- --notitle`): a Grand Prix race on a night
## course, paused; a camera in front of a rival looking back at it, as the player's mirror would. Its lights' set for the
## player (CarLights.build_rear) lit from there: rear_on.png; the same view with the race camera's mask (no REAR_LAYER):
## rear_off.png. The face_view quads face any camera: rear_side.png from the side.
## godot --path godot_r4 -s res://tests/rear_lights_test.gd -- --notitle
extends SceneTree

var main: Node
var t := 0.0
var step := 0
var t_step := 3.0
var cam: Camera3D
var v: CarView


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _process(d: float) -> bool:
	t += d
	if t < t_step:
		return false
	t_step = t + 0.3
	match step:
		0:
			main.call("_open_debug")
			step = 1
		1:
			var m: Control = main.get("_menu")
			(m.get("mode") as OptionButton).select(1)
			m.call("on_mode")
			(m.get("course") as OptionButton).select(3)   # BRIGHTEST NITE
			(m.get("start") as Button).pressed.emit()
			step = 2
		2:
			var r: Race = main.get("_race")
			if r == null or r.state < 2 or r.rival_views.is_empty():
				return false
			t_step = t + 3.0
			step = 3
		3:
			var r: Race = main.get("_race")
			paused = true
			v = r.rival_views[0]
			var body := v.parts["body"] as Node3D
			var fwd := -body.global_basis.z.normalized()
			cam = Camera3D.new()
			cam.fov = 30.0
			cam.far = 6000.0
			cam.process_mode = Node.PROCESS_MODE_ALWAYS
			r.add_child(cam)
			cam.global_position = v.body_centre() + fwd * 18.0 + Vector3.UP * 0.6
			cam.look_at(v.body_centre())
			cam.current = true
			v.lights.rear_viewer = cam.global_position
			var on: bool = v.lights.call("_update_rear", 1, false, body.global_transform, false, true)
			print("rear flares lit %s  race camera sees the layer %s" % [on, r.camera.cull_mask & Race.REAR_LAYER != 0])
			step = 4
		4:
			_shot("rear_on.png")
			cam.cull_mask = (main.get("_race") as Race).camera.cull_mask
			step = 5
		5:
			_shot("rear_off.png")
			cam.cull_mask = 0xfffff
			var body := v.parts["body"] as Node3D
			cam.global_position = v.body_centre() + body.global_basis.x * 12.0 + -body.global_basis.z * 6.0 + Vector3.UP * 0.6
			cam.look_at(v.body_centre())
			step = 6
		6:
			_shot("rear_side.png")
			quit()
			return true
	return false
