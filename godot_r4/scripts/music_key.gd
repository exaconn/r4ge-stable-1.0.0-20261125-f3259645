## The next-song button (R1 or M, not in the game's sense of it): a short press the next song, a long one a song at
## random. Read once a tick or frame: `step` says what to do now.
class_name MusicKey
extends RefCounted

const NONE := 0
const NEXT := 1
const RANDOM := 2
const LONG_MS := 400

var _since := -1                 # when it was pressed (ms), -1 up
var _long := false


func step() -> int:
	var down := Input.is_action_pressed("r4_next_music")
	var now := Time.get_ticks_msec()
	if down and _since < 0:
		_since = now
		_long = false
	elif down and not _long and now - _since >= LONG_MS:
		_long = true
		return RANDOM
	elif not down and _since >= 0:
		_since = -1
		if not _long:
			return NEXT
	return NONE
