## Physics interpolation check: between two 30 Hz ticks, the rendered transforms of the camera and the player's car
## body must move smoothly. godot --path godot_r4 -s res://tests/interp_test.gd -- --course=1 --autopilot
extends SceneTree

var n := 0
var main: Node
var rows: Array[String] = []


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	n += 1
	if n == 5:
		main.call("_start")
	var race: Race = main.get("_race")
	if race and race.frame > 300 and rows.size() < 40:
		var body: Node3D = race.view.parts["body"]
		var cam := race.camera
		rows.append("tick %d frac %.2f  cam %s  body %s" % [race.frame, Engine.get_physics_interpolation_fraction(),
				cam.get_global_transform_interpolated().origin, body.get_global_transform_interpolated().origin])
	if rows.size() == 40:
		for r in rows:
			print(r)
		return true
	return false
