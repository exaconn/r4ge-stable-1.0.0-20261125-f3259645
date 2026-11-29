## OPTIONS > Wheel (with display, -- --notitle): the tab (captured wheel_tab.png); the on / off box ticked: the setting saved and the force feedback helper started (its state
## shown: no device here), then unticked: saved off, the helper stopped. Then a wheel of its own (WheelInput.fake: raw
## axes, the wheel 0 and three pedals resting at +1, as a wheel unknown as a gamepad gives them): each Detect in turn
## (the wheel turned right, the throttle and brake pressed, two gear buttons, the first still held when the second
## detection begins; the brake's axis not heard yet, read 0 until pressed), the wheel's axes read as no pad's (the
## race's camera, the menus), a pedal chosen by hand, a pedal not heard yet read at rest, the gear buttons no view's,
## the curves, a pedal's dead zone, an effect's strength and a pull part's; the wheel's own buttons (no pad's meaning:
## its 3 and 4 nothing, the view and Start chosen by Detect theirs, its d-pad the menus' directions); player 1's input over the wheel.
## godot --path godot_r4 -s res://tests/wheel_tab_test.gd -- --notitle
extends SceneTree

var main: Node
var n := 0
var bad := false
var brake_ok := false
var _dpad_wait := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	n += 1
	var tabs: TabContainer = main.get("_options").tabs
	var wt: WheelTab = main.get("_options").wheel_tab
	if n == 5:
		main.call("_show_home")
		main.call("_open_options")
	elif n == 10:
		for i in tabs.get_tab_count():   # the Wheel tab (its page holds the WheelTab)
			if tabs.get_tab_control(i) == wt or tabs.get_tab_control(i).is_ancestor_of(wt):
				tabs.current_tab = i
	elif n == 20:
		(wt.get("_on") as CheckBox).button_pressed = true
	elif n == 60:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/wheel_tab.png")
		root.get_node("Settings").call("_flush_save")   # (written at the frame's end: Settings.save_soon)
		var cfg := ConfigFile.new()
		cfg.load(main.SETTINGS)
		print("saved enabled ", cfg.get_value("wheel", "enabled", "?"), "  status: ", WheelInput.status)
		(wt.get("_on") as CheckBox).button_pressed = false
	elif n == 70:
		root.get_node("Settings").call("_flush_save")   # (written at the frame's end: Settings.save_soon)
		var cfg := ConfigFile.new()
		cfg.load(main.SETTINGS)
		print("saved enabled ", cfg.get_value("wheel", "enabled", "?"), "  status: ", WheelInput.status,
				"  rest of the tab shown ", (wt.get("_body") as Control).visible)
	elif n == 80:
		WheelInput.helper_args = ["--dry"]
		# the brake's axis 3 not heard yet (Godot reads it 0 until the pedal is first moved)
		WheelInput.fake = {"axes": [0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "buttons": [], "name": "Test Racing Wheel"}
		PlayerInputs.choice[0] = "dev:Test Racing Wheel#0"   # (player 1 drives with it: its race buttons too)
		(wt.get("_on") as CheckBox).button_pressed = true
		print("tab shown ", wt.is_visible_in_tree(), " (", tabs.get_tab_title(tabs.current_tab), ")  unset ", WheelInput.unset(), "  hint: ", (wt.get("_hint") as Label).text)
		_detect(wt, "steer")
	elif n == 100:
		_ax(0, 0.4)             # turned right
	elif n == 200:
		_ax(0, 0.0)
	elif n == 265:
		_detect(wt, "throttle")
	elif n == 280:
		_ax(2, -1.0)            # the throttle down
		_ax(0, 0.05)            # (the wheel nudged)
	elif n == 350:
		_ax(2, 1.0)
	elif n == 450:
		_detect(wt, "brake")
	elif n == 460:
		_ax(3, -1.0)            # the brake down
		_ax(2, 0.5)             # (the throttle half pressed: not the brake's)
	elif n == 520:
		_ax(3, 1.0)
		_ax(2, 1.0)
	elif n == 632:
		_detect(wt, "gear_up")
	elif n == 640:
		WheelInput.fake["buttons"] = [4]
	elif n == 660:
		_detect(wt, "gear_down")     # (button 4 still held: not taken)
	elif n == 662:
		print("hint at 662: ", (wt.get("_hint") as Label).text)
	elif n == 670:
		WheelInput.fake["buttons"] = []
	elif n == 680:
		WheelInput.fake["buttons"] = [5]
	elif n == 690:
		WheelInput.fake["buttons"] = []
		print("detected: steer axis ", WheelInput.steer_axis, " reversed ", WheelInput.steer_invert,
				"  throttle axis ", WheelInput.pedal_axis[0], " ", WheelInput.pedal_rest[0], "->", WheelInput.pedal_full[0],
				"  brake axis ", WheelInput.pedal_axis[1], " ", WheelInput.pedal_rest[1], "->", WheelInput.pedal_full[1],
				"  gears ", WheelInput.gear_buttons)
		print("hint: ", (wt.get("_hint") as Label).text)
		brake_ok = WheelInput.pedal_axis[1] == 3 and WheelInput.pedal_rest[1] == 1.0 and WheelInput.pedal_full[1] == -1.0
		_ax(0, -0.5)
		_ax(2, -1.0)
		_ax(3, 0.0)
		print("read: steering ", WheelInput.steering(), "  throttle ", WheelInput.pedal(0), "  brake ", WheelInput.pedal(1),
				"  bytes ", WheelInput.bytes(PackedInt32Array([0, 0, 0, 0x20])))
		print("as a pad: right stick ", WheelInput.pad_axis(0, JOY_AXIS_RIGHT_X), " ", WheelInput.pad_axis(0, JOY_AXIS_RIGHT_Y),
				"  left y ", WheelInput.pad_axis(0, JOY_AXIS_LEFT_Y), "  owns 0 ", WheelInput.owns(0), "  owns 1 ", WheelInput.owns(1))
		root.get_node("Settings").call("_flush_save")   # (written at the frame's end: Settings.save_soon)
		var cfg := ConfigFile.new()
		cfg.load(main.SETTINGS)
		print("saved: ", cfg.get_value("wheel", "pedal_axis", "?"), " ", cfg.get_value("wheel", "gear_buttons", "?"))
	elif n == 700:
		_ax(0, 0.0)
		_ax(2, 1.0)
		_ax(3, 1.0)
		var o: OptionButton = wt.get("_axis_boxes")["brake"]
		o.select(o.get_item_index(1))
		o.item_selected.emit(o.selected)          # the clutch's axis 1 (resting at +1) by hand
		print("by hand: brake axis ", WheelInput.pedal_axis[1], " ", WheelInput.pedal_rest[1], "->", WheelInput.pedal_full[1],
				"  (expected 1 -> -1)")
		(wt.get("_rev_boxes")["steer"] as CheckBox).button_pressed = true
		_ax(0, 0.5)
		print("steering reversed by hand ", WheelInput.steer_invert, "  steering ", WheelInput.steering())
	elif n == 705:
		# the device connected again: its axes read 0 until moved, the pedals at rest meanwhile (not half pressed)
		WheelInput._heard.clear()
		_ax(2, 0.0)
		var idle := WheelInput.pedal(0)
		_ax(2, -1.0)
		var down := WheelInput.pedal(0)
		var ok := idle == 0.0 and down == 1.0
		bad = bad or not ok
		print("%s throttle not heard yet: %.2f (expected 0), then pressed down: %.2f (expected 1)" % ["ok  " if ok else "FAIL", idle, down])
		print("detected brake (axis 3 not heard at its start): %s" % ["ok" if brake_ok else "FAIL"])
		bad = bad or not brake_ok
	elif n == 706:
		# a wheel is no pad: its button 4 (the gear up; a pad's Back, the view) and 3 (a pad's Y, the view) give
		# nothing; its own buttons chosen (Detect: the view on 7, Start on 9) give theirs
		_detect(wt, "btn_view")
	elif n == 707:
		WheelInput.fake["buttons"] = [7]
	elif n == 709:
		WheelInput.fake["buttons"] = []
		_detect(wt, "btn_start")
	elif n == 710:
		WheelInput.fake["buttons"] = [9]
	elif n == 712:
		WheelInput.fake["buttons"] = []
		_btn(4, true)
	elif n == 714:
		set_meta("gear_view", Input.is_action_pressed("r4_view"))
		# the gear up (4) as R2 in the menus
		var r2 := Input.is_action_pressed("r4_maker_next") and not Input.is_action_pressed("r4_maker_prev")
		bad = bad or not r2
		print("%s the wheel's gear up (4) gives r4_maker_next (R2) in the menus: %s" % ["ok  " if r2 else "FAIL", r2])
		_btn(4, false)
		_btn(3, true)
	elif n == 716:
		set_meta("y_view", Input.is_action_pressed("r4_view"))
		_btn(3, false)
		_btn(7, true)
		_btn(9, true)
		# the d-pad: from the helper, which tells it apart from the wheel's buttons 11-14 (WheelInput.split: Godot's
		# button 12 of the wheel left out)
		WheelInput._line("DRYPAD 4 0")
	elif n == 718:
		if not Input.is_action_pressed("ui_down") and _dpad_wait < 600:
			_dpad_wait += 1   # (the helper's answer in real time; the frames go faster)
			n -= 1
			OS.delay_msec(1)
			return false
		var own_view := Input.is_action_pressed("r4_view")
		var own_start := Input.is_action_pressed("r4_menu")
		var down := Input.is_action_pressed("ui_down")
		_btn(7, false)
		_btn(9, false)
		WheelInput._line("DRYPAD 0 0")
		var ok: bool = not bool(get_meta("gear_view")) and not bool(get_meta("y_view")) and own_view and own_start \
				and down and int(WheelInput.buttons["view"]) == 7 and int(WheelInput.buttons["start"]) == 9
		bad = bad or not ok
		print("%s the wheel's buttons: 4 (gear) view %s, 3 view %s (expected false, false); its own view (7) %s, start (9) %s, d-pad down %s (expected true, true, true; helper split %s)" % [
				"ok  " if ok else "FAIL", get_meta("gear_view"), get_meta("y_view"), own_view, own_start, down, WheelInput.split()])
	elif n == 719:
		# player 1's input chosen in OPTIONS > Input: the wheel chosen, the race reads it (the Jog Con's type 0x40); a
		# pad, the keyboard or none chosen, not (0x20)
		var p := PadInput.new()
		var types := {}
		for c: String in ["dev:Test Racing Wheel#0", "pad0", "keys1", "none"]:
			PlayerInputs.choice[0] = c
			types[c] = [PadInput.solo_wheel(), p.bytes()[3] & 0xe0]
		# a pad chosen: the wheel's race buttons no action's (its view, 7), its menus' still (its Start, 9)
		PlayerInputs.choice[0] = "pad0"
		WheelInput.sync_buttons()
		_btn(9, true)
		_btn(7, true)
		var ok: bool = types["dev:Test Racing Wheel#0"] == [true, 0x40] and types["pad0"] == [false, 0x20] \
				and types["keys1"] == [false, 0x20] and types["none"] == [false, 0x20]
		bad = bad or not ok
		print("%s player 1's input over the wheel: %s (expected the wheel [true, 64], pad0 / keys1 / none [false, 32])" % [
				"ok  " if ok else "FAIL", types])
	elif n == 720:
		var start := Input.is_action_pressed("r4_menu")
		var view := Input.is_action_pressed("r4_view")
		_btn(9, false)
		_btn(7, false)
		PlayerInputs.choice[0] = "dev:Test Racing Wheel#0"
		WheelInput.sync_buttons()
		bad = bad or not start or view
		print("%s a pad chosen for player 1: the wheel's Start (9) gives r4_menu %s, its view (7) r4_view %s (expected true, false)" % [
				"ok  " if start and not view else "FAIL", start, view])
		# the curves (sliders 0..2, higher quicker; the exponent 2^(1 - value)): the steering at 0.5 (half a turn
		# reads 0.5^sqrt(2)), the throttle at 0 (exponent 2: half pressed reads 0.25)
		for sl: HSlider in wt.find_children("*", "HSlider", true, false):
			if sl.get_meta("curve", "") == "steer":
				sl.value = 0.5
			elif sl.get_meta("curve", "") == "throttle":
				sl.value = 0.0
			elif sl.get_meta("effect", "") == "kerb":
				sl.value = 0.5
		WheelInput.steer_invert = false
		_ax(0, 0.5)
		_ax(2, 0.0)
		root.get_node("Settings").call("_flush_save")   # (written at the frame's end: Settings.save_soon)
		var cfg := ConfigFile.new()
		cfg.load(main.SETTINGS)
		var ok := is_equal_approx(WheelInput.steering(), pow(0.5, sqrt(2.0))) and is_equal_approx(WheelInput.pedal(0), 0.25) \
				and is_equal_approx(float(cfg.get_value("wheel", "steer_curve", 0.0)), sqrt(2.0)) \
				and is_equal_approx(float((cfg.get_value("wheel", "ff_effects", {}) as Dictionary).get("kerb", 0.0)), 0.5)
		bad = bad or not ok
		print("%s curves: steering %.3f (expected %.3f), throttle %.3f (expected 0.25); saved curve %s, rumble strips %s" % [
				"ok  " if ok else "FAIL", WheelInput.steering(), pow(0.5, sqrt(2.0)), WheelInput.pedal(0),
				cfg.get_value("wheel", "steer_curve", "?"), (cfg.get_value("wheel", "ff_effects", {}) as Dictionary).get("kerb", "?")])
	elif n == 721:
		# the throttle's dead zone at 20 % (its curve linear again): a tenth of its travel nothing, 60 % reads half;
		# a pull part's slider saved
		for sl: HSlider in wt.find_children("*", "HSlider", true, false):
			if sl.get_meta("curve", "") == "throttle":
				sl.value = 1.0
			elif sl.get_meta("curve", "") == "throttle_dz":
				sl.value = 0.2
			elif sl.get_meta("pull_part", "") == "brake":
				sl.value = 0.5
		_ax(2, 1.0 - 2.0 * 0.1)
		var low := WheelInput.pedal(0)
		_ax(2, 1.0 - 2.0 * 0.6)
		var mid := WheelInput.pedal(0)
		root.get_node("Settings").call("_flush_save")   # (written at the frame's end: Settings.save_soon)
		var cfg := ConfigFile.new()
		cfg.load(main.SETTINGS)
		var saved: Array = cfg.get_value("wheel", "pedal_deadzone", [])
		var parts: Dictionary = cfg.get_value("wheel", "pull_parts", {})
		var ok: bool = low == 0.0 and is_equal_approx(mid, 0.5) and saved.size() == 2 and is_equal_approx(float(saved[0]), 0.2) \
				and is_equal_approx(float(parts.get("brake", 0.0)), 0.5)
		bad = bad or not ok
		print("%s throttle dead zone 20 %%: 10 %% pressed reads %.3f (expected 0), 60 %% reads %.3f (expected 0.5); saved %s, pull parts %s" % [
				"ok  " if ok else "FAIL", low, mid, saved, parts])
	elif n == 722:
		# (the wheel's d-pad and Start pressed above moved the focus: the Wheel tab again, scrolled to its sliders)
		for i in tabs.get_tab_count():
			if tabs.get_tab_control(i) == wt or tabs.get_tab_control(i).is_ancestor_of(wt):
				tabs.current_tab = i
		var page := wt.get_parent()
		while page and not page is ScrollContainer:
			page = page.get_parent()
		if page:
			(page as ScrollContainer).ensure_control_visible(wt.get("_gain") as Control)
	elif n == 724:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/wheel_tab_setup.png")
		print("raw: ", (wt.get("_raw") as Label).text.replace("\n", " | "))
		WheelInput.fake = {}
		WheelInput.shutdown()
		if bad:
			quit(1)
		return true
	return false


func _ax(a: int, v: float) -> void:
	WheelInput.fake["axes"][a] = v


func _btn(b: int, on: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = b as JoyButton
	e.pressed = on
	Input.parse_input_event(e)


func _detect(wt: WheelTab, what: String) -> void:
	for b: Button in wt.find_children("*", "Button", true, false):
		if b.get_meta("detect", "") == what:
			b.pressed.emit()
