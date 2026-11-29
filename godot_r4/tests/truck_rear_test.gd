## The delivery's truck rear seen from fixed views at truck frames (truck_rear_T_K.png): the doors, the ramp and
## the deck against each other, and the car on the deck.
## godot --path godot_r4 -s res://tests/truck_rear_test.gd
extends SceneTree

var scene: TruckScene
var n := 0
var shots: Array = []


func _initialize() -> void:
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	scene = TruckScene.make()
	ui.add_child(scene)


func _process(_d: float) -> bool:
	n += 1
	if n == 2:
		scene.build(1, 1, "0122", 4, 0, 0, 1)
		scene.set_process(false)
		(scene.get("_captions") as Control).visible = false
		var body: MeshInstance3D = scene.get("_parts")["model_0"]
		print("truck aabb ", body.global_transform * body.get_aabb())
		scene.set("truck_t", 1100)
		var cp: Vector3i = scene.call("_pose")
		var deck: MeshInstance3D = scene.get("_parts")["object_3"]
		print("centre ", scene.get("_car_centre"), " car_off ", scene.get("_car_off"), " deck_len ", scene.get("_deck_len"), " car r4 ", cp,
				" deck aabb ", deck.global_transform * deck.get_aabb(), " car at ", R4.render_to_godot(cp.x, cp.y, cp.z))
		for t in [0, 200, 330, 400, 480, 700, 900, 1100]:
			for k in 2:
				shots.append([t, k])
	if n < 3:
		return false
	if shots.is_empty():
		return true
	var s: Array = shots[0]
	if not scene.has_meta("posed"):
		scene.set("truck_t", s[0])
		scene.set("frame", 0)
		scene.call("_pose")
		var cp: Vector3i = scene.call("_pose")
		var holder: Node3D = scene.get("_car_holder")
		holder.transform = Transform3D(scene.get("_car_turn"), R4.render_to_godot(cp.x, cp.y, cp.z)
				+ Vector3(0, scene.get("_car_lift"), 0))
		scene.call("_light")
		var body: MeshInstance3D = scene.get("_parts")["model_0"]
		var box: AABB = body.global_transform * body.get_aabb()
		var rear := Vector3(box.get_center().x, box.position.y + box.size.y * 0.4, box.end.z)
		var cam: Camera3D = scene.get("_cam")
		cam.fov = 50.0
		if s[1] == 0:
			cam.look_at_from_position(rear + Vector3(-2.2, 1.4, 3.2), rear)
		else:
			# from above, on the car
			var c := holder.global_position
			cam.look_at_from_position(c + Vector3(0, 9, 0.01), c)
		scene.set_meta("posed", true)
		return false
	if n % 3 == 0:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/truck_rear_%d_%d.png" % s)
		scene.remove_meta("posed")
		shots.pop_front()
	return false
