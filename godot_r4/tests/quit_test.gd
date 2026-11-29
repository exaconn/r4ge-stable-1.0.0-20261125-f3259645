## Lifecycle check (Grand Prix): main scene, race started, back to the menu (frees the race), second race, then a window close
## request (NOTIFICATION_WM_CLOSE_REQUEST, what the window manager sends) to quit.
## godot --path godot_r4 -s res://tests/quit_test.gd
extends SceneTree

var n := 0
var main: Node


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_delta: float) -> bool:
	n += 1
	match n:
		5:
			main.get("_menu").mode.select(1)
			main.call("_start")
		120:
			Input.action_press("r4_menu")
		122:
			Input.action_release("r4_menu")
		130:
			main.get("_menu").mode.select(1)
			main.call("_start")
		250:
			print("quit request")
			root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	return n > 400
