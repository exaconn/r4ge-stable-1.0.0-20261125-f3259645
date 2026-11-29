## The hood view's saved positions (Race._hood_slot), with display or headless: keypad 7 keeps the position for this car
## model (one each), the camera moved, keypad 9 takes it back; another car has none (its message, the camera left as it is);
## outside the hood view the keys do nothing. The start of a race: the position kept for its car, else the common one.
## godot --headless --path godot_r4 -s res://tests/hood_slot_test.gd -- --race --noloading --autopilot
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var n := 0
var entry := ""


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _physics_process(_d: float) -> bool:
	var race: Race = main.get("_race")
	if race == null or race.state < 1:     # (the intro: the car's in-car flag still set)
		return false
	n += 1
	match n:
		10:
			entry = race.car_entry
			root.get_node("Settings").set_value("hood_models/" + CarView.model_of(entry), [])
			race.chase_back = R4Camera.HOOD
			race.car.flags &= ~0x100           # (the saved settings may start in the in-car view)
			R4Camera.hood_up = 0.25
			R4Camera.hood_fwd = -0.1
			TestInput.hold(KEY_KP_7, true)
		14:
			TestInput.hold(KEY_KP_7, false)
			print("saved ", root.get_node("Settings").get_value("hood_models/" + CarView.model_of(entry)))
			R4Camera.hood_up = 0.9
			R4Camera.hood_fwd = 0.4
		18:
			TestInput.hold(KEY_KP_9, true)
		22:
			TestInput.hold(KEY_KP_9, false)
			print("loaded %.2f %.2f" % [R4Camera.hood_up, R4Camera.hood_fwd])
			R4Camera.hood_up = 0.5
			race.car_entry = "9999"
		26:
			TestInput.hold(KEY_KP_9, true)
		30:
			TestInput.hold(KEY_KP_9, false)
			print("other car: %.2f (left as it is)" % R4Camera.hood_up)
			race.car_entry = entry
			race.chase_back = 0
			R4Camera.hood_up = 0.7
		34:
			TestInput.hold(KEY_KP_9, true)
		38:
			TestInput.hold(KEY_KP_9, false)
			print("not the hood view: %.2f (left as it is)" % R4Camera.hood_up)
			R4Camera.hood_up = 0.6
			race.call("_hood_at_start")
			print("start with a position kept: %.2f %.2f" % [R4Camera.hood_up, R4Camera.hood_fwd])
			root.get_node("Settings").set_value("hood_models/" + CarView.model_of(entry), [])
			root.get_node("Settings").set_value("race/hood_up", 0.11)
			race.call("_hood_at_start")
			print("start without: %.2f" % R4Camera.hood_up)
			root.get_node("Settings").set_value("race/hood_up", R4Camera.HOOD_UP)
			R4Camera.hood_up = R4Camera.HOOD_UP
			R4Camera.hood_fwd = R4Camera.HOOD_FWD
			return TestExit.finish(self)
	return false
