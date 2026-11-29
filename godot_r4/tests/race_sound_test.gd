## Race sound (headless): HELTER SKELTER driven by the demo driver for 2 laps' worth of frames; logs the reverb depth
## as the player's segment goes through the course's zones (course.json reverb_depth, AudioBuses.RACE_REVERB's wet),
## how often the side echo plays (its two voices) and its loudest volumes, and that the engine voices and the squeal
## are on the reverb bus (their tones have the reverb bit).
## godot --headless --path godot_r4 -s res://tests/race_sound_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var depths := {}
var echo_frames := 0
var echo_max := Vector2.ZERO
var last_depth := -99


func _initialize() -> void:
	PadInput.setup_actions()
	race = Race.new()
	race.course_id = 1
	race.car_entry = "0018"
	race.demo = true
	root.add_child(race)


func _physics_process(_d: float) -> bool:
	n += 1
	if race.audio == null or race.state < 2:
		return false
	var d: int = race.audio.get("_reverb_depth")
	if d != last_depth:
		last_depth = d
		depths[d] = int(depths.get(d, 0)) + 1
	var echo: Array = race.audio.get("_echo")
	var on := false
	for i in 2:
		var p: AudioStreamPlayer = echo[i]
		if p.stream != null and p.volume_db > -80.0 and p.playing:
			on = true
	if on:
		echo_frames += 1
	if n == 2400:
		var bus := AudioServer.get_bus_index(AudioBuses.RACE_REVERB)
		print("reverb depths met (value: times entered): ", depths)
		print("reverb wet now ", (AudioServer.get_bus_effect(bus, 0) as AudioEffectReverb).wet, " (depth ", last_depth, ")")
		print("side echo playing on ", echo_frames, " frames of ", n)
		var eng: Array = race.audio.player_engine.players
		print("engine voices' buses: ", eng.map(func(p): return String(p.bus)))
		print("squeal bus: ", race.audio.skid.bus, "  lap ", race.lap, "  seg ", race.car.seg)
		return TestExit.finish(self)
	return false
