## The new car's delivery (with display): MMM / LIZARD's transporter after heat 1 (bracket 0, car 4: OFFICER, entry
## 0122), captured at (or just after) frames 40, 200, 300, 420, 470, 620, 700, 820 (truck_NNN.png); the frame it ends at.
## `--projected`: Car shadows Projected (its mask viewport under the car, whose copies once moved the car 200 m away:
## the car must be by the camera, "car on the deck" printed at frame 420).
## godot --path godot_r4 -s res://tests/truck_test.gd [-- --projected]
extends SceneTree

var scene: TruckScene
var n := 0
var ended := -1
const SHOTS := [40, 200, 300, 420, 470, 620, 700, 820]
var shots := SHOTS.duplicate()


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("--projected"):
		CarView.shadow_style = CarView.SHADOW_PROJECTED
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	scene = TruckScene.make()
	ui.add_child(scene)
	scene.finished.connect(func(): ended = scene.frame)


func _process(_d: float) -> bool:
	n += 1
	if n == 2:
		scene.build(1, 1, "0122", 4, 0, 0, 1)
	if n > 2 and shots.size() == 5 and scene.frame >= shots[0]:
		# at 420: the car's body against the camera (a few metres: on the deck, in the view)
		var body := (scene.get("_car_view") as CarView).parts.get("body") as Node3D
		var cam := scene.get("_cam") as Camera3D
		var d := cam.global_position.distance_to(body.global_position)
		var ok := d < 20.0 and cam.is_position_in_frustum(body.global_position)
		print("car on the deck %s: %.1f m from the camera, in its view %s" % [ok, d,
				cam.is_position_in_frustum(body.global_position)])
		if not ok:
			quit(1)
	if n > 2 and not shots.is_empty() and scene.frame >= shots[0]:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/truck_%03d.png" % shots.pop_front())
	if ended >= 0 or n > 4000:
		print("ended at frame ", ended, "  truck frame ", scene.truck_t)
		return true
	return false
