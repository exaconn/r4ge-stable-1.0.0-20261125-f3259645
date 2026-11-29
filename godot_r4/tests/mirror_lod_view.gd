## Debug (not in the suite): the cars in the rear-view mirror at the race view's levels of detail. A Grand Prix race
## in the in-car view, the demo driver at the wheel (--autopilot); every 2 s the rivals' levels and their distance to
## the camera printed, and the mirror's picture saved (user://mirror_N.png) while it shows.
## godot --path godot_r4 -s res://tests/mirror_lod_view.gd -- --incar --autopilot
extends SceneTree

var main: Node
var n := 0
var shots := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	n += 1
	if n == 5:
		main.get("_menu").mode.select(1)
		main.call("_start")
	var race: Race = main.get("_race")
	if race == null or race.state < 2 or n % 120 != 0:
		return n > 9000 or shots >= 12
	var vp := race.get("_mirror_vp") as SubViewport
	var on := vp.render_target_update_mode != SubViewport.UPDATE_DISABLED
	var line := "frame %d mirror %s:" % [race.frame, on]
	for k in race.rival_views.size():
		var v: CarView = race.rival_views[k]
		line += " [%d %.0f]" % [v.lod, Race.lod_distance(race.camera, race.ai.rivals[k])]
	print(line)
	if on:
		vp.get_texture().get_image().save_png(OS.get_user_data_dir() + "/mirror_%d.png" % shots)
		shots += 1
	return n > 9000 or shots >= 12
