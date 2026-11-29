## The delivery frozen (with display): stepped to cinematic frames 300 and 700, then the car and the truck's rear
## seen from fixed views (truck_detail_F_K.png) to check the parts' places.
## godot --path godot_r4 -s res://tests/truck_detail_test.gd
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
		for f in [300, 700]:
			for k in 4:
				shots.append([f, k])
	if n < 3:
		return false
	if shots.is_empty():
		return true
	var s: Array = shots[0]
	if not scene.has_meta("posed"):
		while scene.frame < s[0]:
			scene.call("_step")
		var holder: Node3D = scene.get("_car_holder")
		var cam: Camera3D = scene.get("_cam")
		var c := holder.global_position + Vector3(0, 0.4, 0)
		var dirs := [Vector3(3, 1.5, 2), Vector3(-3, 1, -1), Vector3(0, 0.6, 4), Vector3(2.5, 0.3, 0)]
		cam.fov = 40.0
		cam.look_at_from_position(c + dirs[s[1]], c)
		scene.set_meta("posed", true)
		return false
	if n % 3 == 0:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/truck_detail_%d_%d.png" % s)
		scene.remove_meta("posed")
		shots.pop_front()
	return false
