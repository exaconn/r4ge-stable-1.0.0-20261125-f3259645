## Debug (not in the suite): the rivals' levels of detail (CarView.set_lod) seen close: a Grand Prix race, the
## camera 5 m from rival 1 (beside and ahead of it), user://lod_0.png .. lod_3.png at each level forced.
## godot --path godot_r4 -s res://tests/lod_view.gd -- [--course=N]
extends SceneTree

var main: Node
var n := 0
var t := -1    # frames since the race was ready


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	n += 1
	if n == 5:
		main.get("_menu").mode.select(1)
		main.call("_start")
	var race: Race = main.get("_race")
	if race == null or race.rival_views.is_empty() or race.frame < 200:
		return n > 3000
	t += 1
	var v: CarView = race.rival_views[0]
	var body := v.parts["body"] as Node3D
	var at := body.global_position
	var side := body.global_basis.x.normalized()
	var fwd := -body.global_basis.z.normalized()
	race.set("_look_at", [at, at + (side * 0.7 + fwd * 0.7).normalized() * 5.0 + Vector3.UP * 1.2])
	var k := t / 20
	CarView.force_lod = k if k < 4 else -1
	if t % 20 == 19 and k < 4:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/lod_%d.png" % k)
		if k == 3:
			return true
	return false
