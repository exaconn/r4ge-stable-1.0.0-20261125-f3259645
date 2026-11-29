## Pause menu and rear-view mirror: a Grand Prix in the in-car view (demo pilot); at frame 700 Start opens the
## pause (the race clock must stop), a picture is saved (pause_menu.png), Start closes it (CONTINUE) and the clock
## runs again; mirror.png is saved a little later with the mirror shown. Then the pause again, OPTIONS: the menu's panel
## over the race (pause_options.png), the HUD FPS ticked, B closes it (the pause back, the setting applied). Down
## held on one pad, pressed on another: the cursor moves (the pause reads each device's presses).
## godot --path godot_r4 -s res://tests/pause_test.gd -- --gp --incar --autopilot [--course=N]
extends SceneTree

var main: Node
var step := 0
var t0 := 0
var held := 0
var bad := false


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _press(action: String) -> void:
	Input.action_press(action)
	held = 2


func _dpad(dev: int, on: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = dev
	e.button_index = JOY_BUTTON_DPAD_DOWN
	e.pressed = on
	Input.parse_input_event(e)


func _shot(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(OS.get_user_data_dir() + "/" + name)
	print("saved ", OS.get_user_data_dir() + "/" + name)


func _physics_process(_delta: float) -> bool:
	if held > 0:
		held -= 1
		if held == 0:
			Input.action_release("r4_menu")
			Input.action_release("ui_down")
	step += 1
	if step == 5:
		main.call("_start")
		return false
	var race: Race = main.get("_race")
	if race == null:
		return false
	match race.frame:
		700:
			if not race.paused and t0 == 0:
				t0 = step
				_press("r4_menu")
	if t0 > 0:
		var k := step - t0
		if k == 10:
			print("paused ", race.paused, " frame ", race.frame)
			_press("ui_down")
		elif k == 14:
			# down held on one pad (a wheel's shifter in gear), then pressed on another: the second press moves the
			# cursor too (the action's state stays pressed: no "just pressed"; Race.pressed reads the events)
			_dpad(1, true)
		elif k == 16:
			set_meta("sel_held", race.pause_sel)
			_dpad(2, true)
		elif k == 18:
			var ok: bool = int(get_meta("sel_held")) == 2 and race.pause_sel == 3
			bad = bad or not ok
			print("%s down held on pad 1 then pressed on pad 2: cursor %d then %d (expected 2 then 3)" % [
					"ok  " if ok else "FAIL", get_meta("sel_held"), race.pause_sel])
			_dpad(1, false)
			_dpad(2, false)
			race.pause_sel = 1
		elif k == 20:
			print("cursor ", race.pause_sel, " (1 = RETRY)")
			_shot("pause_menu.png")
			race.pause_sel = 0
			print("frame still ", race.frame)
			_press("r4_menu")
		elif k == 40:
			print("resumed ", not race.paused, " frame ", race.frame)
		elif k == 140:
			_shot("mirror.png")
			_press("r4_menu")
		elif k == 150:
			race.pause_sel = 2
			_press("r4_menu")
		elif k == 160:
			print("options from the pause ", main.get("_options").visible, " in_options ", race.in_options,
					" still paused ", race.paused)
			(main.get("_options").show_fps as CheckBox).button_pressed = true
			_shot("pause_options.png")
			for p in [true, false]:
				var e := InputEventJoypadButton.new()
				e.button_index = JOY_BUTTON_B
				e.pressed = p
				Input.parse_input_event(e)
		elif k == 170:
			print("closed ", not main.get("_options").visible, " paused ", race.paused, " sel ", race.pause_sel,
					" hud fps ", race.hud.show_fps)
			(main.get("_options").show_fps as CheckBox).button_pressed = false
			if bad:
				quit(1)
			return true
	return false
