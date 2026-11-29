## The race's music starts at GO (headless): a time attack race and a Grand Prix race on its first try (the course's
## speech over the intro) are run up to the start; prints, for each, the frame the speech and the music (by their
## length) start at and
## the frame of GO (Race.state 2), then a restart before GO: the music waits for GO again.
## godot --headless --path godot_r4 -s res://tests/music_go_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var run := 0
var log_ := {}
var last := ""


func _initialize() -> void:
	PadInput.setup_actions()
	_new(false)


func _new(gp: bool) -> void:
	race = Race.new()
	race.course_id = 1
	race.car_entry = "0018"
	race.grand_prix = gp
	race.gp_first_try = gp
	root.add_child(race)
	n = 0
	log_ = {}
	last = ""


func _physics_process(_delta: float) -> bool:
	n += 1
	if race.audio == null:
		return false
	var f := ""
	# the stream set (headless, the player never reports playing)
	if race.audio.music.stream:
		f = "%.1f s long" % race.audio.music.stream.get_length()
	if f != last:
		log_["frame %d (state %d)" % [race.frame, race.state]] = f if f != "" else "(none)"
		last = f
	if race.state >= 2 and not log_.has("GO"):
		log_["GO"] = race.frame
	if log_.has("GO") and race.frame > int(log_["GO"]) + 5:
		print(["time attack", "grand prix", "restart"][run], ": ", log_)
		run += 1
		race.queue_free()
		if run == 3:
			return TestExit.finish(self)
		_new(run == 1)
		if run == 2:
			race.set_meta("restart", true)
	if run == 2 and race.has_meta("restart") and race.state == 1 and race.frame > 150:
		race.remove_meta("restart")
		race.call("restart")
		log_["restarted at"] = race.frame
	if n > 3000:
		print("timeout")
		return TestExit.finish(self)
	return false
