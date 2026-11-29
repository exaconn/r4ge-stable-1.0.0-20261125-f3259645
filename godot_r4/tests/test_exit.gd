## A test's end without leaks: `return TestExit.finish(self)` (or `finish(self, code)`) in place of `return true` or
## quit(); `return TestExit.end(self, condition)` in place of `return condition`. Quitting in the frame a race is
## freed left its sounds' playbacks held (docs/rendering.md, "Sound memory leaks on exit": the engine gives them back
## a frame later), reported as leaked objects at exit. Here every player stops, every node under the root but the
## autoloads goes, and the test's script is swapped (deferred: not while its own function runs) for this one, which
## waits FRAMES frames and WAIT_MS (the audio's thread gives the playbacks back at its own pace: later on a busy
## machine, several tests at once) and quits with the code.
extends SceneTree

const FRAMES := 3
const WAIT_MS := 150

var _left := FRAMES
var _t0 := Time.get_ticks_msec()


static func finish(tree: SceneTree, code := 0) -> bool:
	if tree.has_meta(&"r4_exit_code"):
		return false   # (already on its way out)
	tree.set_meta(&"r4_exit_code", code)
	for n in tree.root.find_children("*", "AudioStreamPlayer", true, false) \
			+ tree.root.find_children("*", "AudioStreamPlayer3D", true, false):
		n.stop()
		n.stream = null
	for c in tree.root.get_children():
		if not ProjectSettings.has_setting("autoload/" + String(c.name)):
			c.queue_free()
	tree.set_script.call_deferred(load("res://tests/test_exit.gd"))
	return false


## finish() once `cond` holds; false either way (the test's loop goes on, or this script's takes over).
static func end(tree: SceneTree, cond: bool, code := 0) -> bool:
	if cond:
		finish(tree, code)
	return false


func _process(_delta: float) -> bool:
	_left -= 1
	if _left <= 0 and Time.get_ticks_msec() - _t0 >= WAIT_MS:
		quit(int(get_meta(&"r4_exit_code", 0)))
	return false


func _physics_process(_delta: float) -> bool:
	return false
