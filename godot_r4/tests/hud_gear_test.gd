## The gear on the race HUDs at night (with display): a demo race on BRIGHTEST NITE (the headlights on: the HUD's
## light, HudBloom), pictured at tick 240 (`--tick=T`) (hud_gear_<style>.png): the modern HUD's gear tab following the dial's
## round edge, lit with the dial; `--classic`: the classic HUD, its gear's digit lit; `--style=S`: the style S (digital, template...); `--nobloom`: without the light; `--live`: the light blurred each frame (HudBloom.baked off).
## godot --path godot_r4 -s res://tests/hud_gear_test.gd -- [--classic] [--style=S] [--nobloom] [--live] [--tick=T] [--rpm=N]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var tick := 240
var force_rpm := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tick="):
			tick = int(a.substr(7))
		elif a.begins_with("--rpm="):
			force_rpm = int(a.substr(6))
		elif a.begins_with("--style="):
			RaceHud.style = a.substr(8)
	if OS.get_cmdline_user_args().has("--classic"):
		RaceHud.style = "classic"
	if OS.get_cmdline_user_args().has("--nobloom"):
		HudBloom.strength = 0.0
	if OS.get_cmdline_user_args().has("--live"):
		HudBloom.baked = false
	race = Race.new()
	race.course_id = 7
	race.demo = true
	root.add_child(race)


func _process(_d: float) -> bool:
	if force_rpm >= 0 and race.hud:
		# the revs shown (the HUD's gauges, after the race fed them; `--rpm=N`: the red zone)
		var g: Variant = race.hud.get("_gauges")
		if g:
			g.rpm = force_rpm
			g.queue_redraw()
	return false


func _physics_process(_d: float) -> bool:
	if race.frame == tick:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/hud_gear_%s%s%s.png" % [RaceHud.style,
				"_nobloom" if HudBloom.strength == 0.0 else "", "" if HudBloom.baked else "_live"])
		var hb: HudBloom = race.hud.get("_bloom")
		print("rpm %d, gear %d, the HUD's light on %s, sprites %s" % [race.car.rpm, race.car.gear, hb.on, hb.get("_sprites").keys()])
	return TestExit.end(self, race.frame > tick)
