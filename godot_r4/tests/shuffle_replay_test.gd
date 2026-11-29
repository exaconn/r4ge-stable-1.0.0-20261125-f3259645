## OPTIONS > Music Shuffle at the replay: the race's song goes on (no replay song); without Shuffle the replay's own.
## godot --path godot_r4 -s res://tests/shuffle_replay_test.gd -- [--noshuffle]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var before := ""


func _initialize() -> void:
	race = Race.new()
	race.course_id = 1
	race.car_entry = "0018"
	race.demo = true
	race.music_shuffle = not OS.get_cmdline_user_args().has("--noshuffle")
	root.add_child(race)


## (physics ticks, not frames: the race well past GO at tick 400, at any frame rate)
func _physics_process(_delta: float) -> bool:
	n += 1
	if n == 400:
		before = _playing()
		print("racing: %s  playing %s  title %s" % [before, race.audio.music.playing, race.song_title])
		race._start_replay()
	if n == 430:
		var now := _playing()
		print("replay: %s  playing %s  title %s  same song %s" % [now, race.audio.music.playing, race.song_title,
				now == before])
		return TestExit.finish(self)
	return false


## The stream playing (its object: the songs are read from their files, no resource path).
func _playing() -> String:
	var s := race.audio.music.stream
	return str(s.get_instance_id()) if s else ""
