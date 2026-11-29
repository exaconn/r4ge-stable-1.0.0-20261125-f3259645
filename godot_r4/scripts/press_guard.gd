## A press that counts once (not in the game): a worn or bouncing button lets go and comes back in a few milliseconds,
## a second press for the game (the view changed twice). A press counts only after QUIET_MS with the button up.
class_name PressGuard
extends RefCounted

const QUIET_MS := 150

var _last_down := -QUIET_MS


## Once a tick: the button's state now and whether it was pressed this tick. Returns whether that press counts.
func step(down: bool, just: bool) -> bool:
	var now := Time.get_ticks_msec()
	var counts := just and now - _last_down >= QUIET_MS
	if down or just:
		_last_down = now
	return counts
