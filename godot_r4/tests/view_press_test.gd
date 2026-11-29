## The view's button (with display, `-- --race --noloading --autopilot`): a press that bounces (down, up two ticks, down)
## changes the view once; a press after 300 ms up changes it again.
## godot --path godot_r4 -s res://tests/view_press_test.gd -- --race --noloading --autopilot
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var main: Node
var n := -1
var at := 0
var start := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	var race: Race = main.get("_race")
	if race == null or race.state != 2:
		return false
	var ms := Time.get_ticks_msec()
	if n < 0:
		n = 0
		start = race.chase_back
		at = ms + 200
	if ms < at:
		return false
	n += 1
	at = ms + 70   # (two or three ticks of the race)
	match n:
		1:
			Input.action_press("r4_view")
		2:
			Input.action_release("r4_view")
		3:
			Input.action_press("r4_view")
		4:
			Input.action_release("r4_view")
		6:
			print("a bouncing press: view %d -> %d" % [start, race.chase_back])
			start = race.chase_back
			at = ms + 300
		7:
			Input.action_press("r4_view")
		8:
			Input.action_release("r4_view")
		10:
			print("a press 300 ms later: view %d -> %d" % [start, race.chase_back])
			return TestExit.finish(self)
	return false
