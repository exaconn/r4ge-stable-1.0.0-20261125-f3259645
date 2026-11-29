## Car shadows Projected by the level of detail (CarView.pick_shadows): a Grand Prix race on course 1 with the demo
## pilot (`--count=N`: OPTIONS > Video "Projected shadows (max)", CarView.projected_count, 1 .. 8; 8 without); at a few
## ticks each car's shadow (projected and its mask's texels, or soft) by its distance to the camera and its level of
## detail, the projected masks being drawn, the shared soft masks; "rules broken" counts the cars not as the options
## say (the player's car not projected, a rival projected not drawn whole or past the count, a mask not at its full
## size, _shadow_res).
## godot --path godot_r4 -s res://tests/shadow_lod_test.gd -- [--count=N]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0


func _initialize() -> void:
	CarView.shadow_style = CarView.SHADOW_PROJECTED
	CarView.projected_count = CarView.PROJECTED_DEFAULT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--count="):
			CarView.projected_count = clampi(int(a.substr(8)), 1, CarView.PROJECTED_MAX)
	race = Race.new()
	race.course_id = 1
	race.demo = true
	race.grand_prix = true
	root.add_child(race)


func _physics_process(_d: float) -> bool:
	n += 1
	if n in [30, 400, 900]:
		_report()
	return TestExit.end(self, n >= 900)


func _report() -> void:
	var rivals := 0
	var drawn := 0
	var bad := 0
	var broken := 0
	for v: CarView in [race.view] + race.rival_views:
		var d := race.camera.global_position.distance_to(v.body_centre())
		var player := v == race.view
		if v._projected:
			if not player:
				rivals += 1
				if v.lod != 0 or rivals > CarView.projected_count - 1:
					broken += 1
			if v._proj_vp.size.x != v._shadow_res:
				broken += 1
		elif player:
			broken += 1
		if v._proj_vp and v._projected and v._shown and v.lod <= 1:
			drawn += 1   # (its mask kept up to date: drawn again each tick it moved, CarView._mark_mask)
		# the mask read must be the projected one's or the shared soft one's
		var tex: Texture2D = v._shadow_mat().get_shader_parameter(&"mask")
		if v._shadow_vp == null or tex != v._shadow_vp.get_texture() or v._projected != (v._shadow_vp == v._proj_vp):
			bad += 1
		print("  %-5s %5.1f m  lod %d  %s" % [v._entry, d, v.lod, "projected %d" % v._proj_vp.size.x if v._projected else "soft"])
	var masks: Dictionary = race.get_meta(&"r4_soft_masks", {})
	print("tick %d: %d rivals projected (%d masks live), %d shared soft masks, %d wrong masks, %d rules broken" % [n,
			rivals, drawn, masks.size(), bad, broken])
