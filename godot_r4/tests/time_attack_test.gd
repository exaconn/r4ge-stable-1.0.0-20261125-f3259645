## Time Attack menu (with display): main menu > TIME ATTACK (A on its second button), the course page (right: the
## next course; down, right: MODE BEST LAP; down, right: STAGE 2; captured ta_course.png), A to the car page (the
## list of the stage's cars of the team, captured ta_car.png; the mouse wheel over it scrolls it, the car kept): R2 (or Page Down) the team, R1 the next song (music_next), down the
## next car, right the colour (1: the palette under the car), X the decal row in its place (right x 5: the
## decal 4 on the first slot, ta_custom.png; X: put back (the decal set by hand before kept), the palette again; A keeps; opened again, a decal tried, B: put back;
## the team livery: square does nothing), Y the gearbox (captured ta_car2.png), A starts the race (course, car entry, time attack, BEST LAP: laps
## without end), its exit back to the car page, B to the course, B to the main menu. Then DEBUG: R2 / L2 step its
## Marque filter.
## godot --path godot_r4 -s res://tests/time_attack_test.gd -- --notitle
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var ta: TimeAttackMenu
var n := 0
var songs := 0
var bad := false


func _initialize() -> void:
	TimeAttackMenu.all_cars = true   # (every car, not the garage's: the steps below choose by team, maker and stage)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _trigger(axis: JoyAxis) -> void:
	for v in [1.0, 0.0]:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = v
		Input.parse_input_event(e)


func _wheel(at: Vector2, b: MouseButton) -> void:
	for p in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = b
		e.pressed = p
		Input.parse_input_event(e)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _car() -> String:
	var l: Array = ta.get("_list")
	if l.is_empty():
		return "%s %s: no car" % [ta.TEAMS[ta.team], ta.STAGES[ta.stage]]
	var c: Dictionary = l[ta.picker().selected]
	return "%s %s %s %s (%s), %d listed" % [ta.TEAMS[ta.team], c["maker"], ta.STAGES[TimeAttackMenu.stage_of(c)],
			c["name"], c["entry"], l.size()]


## The mode's opening (skipped with A) and the menus' Wait hold the schedule.
func _held() -> bool:
	if n == 10 and not (main.get("_ta") as TimeAttackMenu).visible:
		# the opening ("TIME ATTACK") on its way or on: A skips it (the title's, still there here, too); the main menu
		# again: A on Time Attack
		if Engine.get_physics_frames() % 20 == 0:
			var home: HomeMenu = main.get("_home")
			if main.get("_title") == null and home.visible:
				home.buttons[HomeMenu.TIME_ATTACK].grab_focus()
			TestInput.pad(JOY_BUTTON_A)
		return true
	if ta and (ta.get("_wait") as MenuWait).busy():
		return true
	var w: MenuWait = main.get("_wait")
	return w != null and w.busy()


func _physics_process(_delta: float) -> bool:
	if _held():
		return false
	n += 1
	match n:
		5:
			main.call("_show_home")
		10:
			var home: HomeMenu = main.get("_home")
			home.buttons[1].grab_focus()
			print("home: focus on Time Attack ", root.get_viewport().gui_get_focus_owner() == home.buttons[1])
			TestInput.pad(JOY_BUTTON_A)
		14:
			ta = main.get("_ta")
			ta.music_next.connect(func(): songs += 1)
			print("TA menu visible ", ta.visible, " page ", ta.page, " course ", Race.COURSE_NAMES[ta.course])
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
		18:
			print("right: course ", Race.COURSE_NAMES[ta.course])
			TestInput.pad(JOY_BUTTON_DPAD_DOWN)
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
		22:
			print("down, right: mode best lap ", ta.best_lap, "  info ", ta.get("_course_info").text)
			TestInput.pad(JOY_BUTTON_DPAD_DOWN)
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
		26:
			print("down, right: stage ", ta.STAGES[ta.stage], "  row ", ta.get("_crow"))
		40:
			_shot("ta_course.png")
			TestInput.pad(JOY_BUTTON_A)
		44:
			print("A: page ", ta.page, "  car ", _car())
			# the mouse wheel over the list: scrolled 3 rows, the car chosen kept
			var rows: Array = ta.chooser.get("_rows")
			var r: Control = rows[0]
			set_meta("sel", ta.picker().selected)
			_wheel(r.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
		45:
			var top := int(ta.chooser.get("_top"))
			var kept: bool = ta.picker().selected == int(get_meta("sel"))
			var rows: Array = ta.chooser.get("_rows")
			_wheel((rows[top] as Control).get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
			set_meta("down", [top, kept])
		46:
			var down: Array = get_meta("down")
			var ok: bool = down[0] == CarChooser.WHEEL_ROWS and down[1] and int(ta.chooser.get("_top")) == 0
			print("%s mouse wheel over the list: down to row %d (car kept %s), up to row %d (expected %d, then 0)" % [
					"ok  " if ok else "FAIL", down[0], down[1], ta.chooser.get("_top"), CarChooser.WHEEL_ROWS])
			if not ok:
				bad = true
		70:
			_shot("ta_car.png")
			TestInput.pad(JOY_BUTTON_RIGHT_SHOULDER)
		74:
			print("R1: next song ", songs, "  ", _car())
			_trigger(JOY_AXIS_TRIGGER_RIGHT)
			if ta.team == 0:
				TestInput.key(KEY_PAGEDOWN)   # (the trigger as a key: R2's, Page Down)
		78:
			print("R2: ", _car(), "  stage buttons gone ", ta.get_node_or_null("%Stage0") == null)
			TestInput.pad(JOY_BUTTON_DPAD_DOWN)
		82:
			print("down: ", _car(), "  maker card hidden ", not (ta.picker().get("_card") as Control).visible,
					"  arrows gone ", not String(ta.chooser.get("_name").text).contains("◀"))
			TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
		86:
			print("right: colour ", ta.picker().paint, " of ", ta.picker().paint_count(), "  palette ",
					ta.chooser.get("_palette").get_child_count(), "  ", _car())
			# a player's own sticker in Sticker/ (StickerList): 256 x 256, a red disc on transparency (removed at the end)
			var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
			for y in 256:
				for x in 256:
					var d := Vector2(x - 128, y - 128).length()
					img.set_pixel(x, y, Color(0.9, 0.1, 0.1, 1.0) if d < 100 else (Color.WHITE if d < 120 else Color(0, 0, 0, 0)))
			DirAccess.make_dir_recursive_absolute(StickerList.folder())   # (made by the game's first scan only)
			img.save_png(StickerList.folder().path_join("test_sticker_256.png"))
			TestInput.pad(JOY_BUTTON_X)
		88:
			print("X: decal row ", ta.chooser.decals, "  entry ", ta.picker().shown_entry(), "  decal slots ",
					ta.picker().sticker_slots(), "  row items ", ta.chooser.get("_palette").get_child_count())
		92:
			for i in 5:
				TestInput.pad(JOY_BUTTON_DPAD_RIGHT)
		110:
			var ids: Array = ta.chooser.get("_decal_ids")
			print("decals offered ", ids.size(), "  own sticker listed ", ids.has("file:test_sticker_256.png"))
			ta.picker().set_sticker(1, "file:test_sticker_256.png")
			print("decal on slot 0: ", ta.picker().sticker(0), "  kept ", CarView.stickers.get(ta.picker().shown_entry()))
			_shot("ta_custom.png")
			TestInput.pad(JOY_BUTTON_X)
		112:
			print("X (cancel): decal row ", ta.chooser.decals, "  palette back ", ta.chooser.get("_palette").get_child_count(),
					"  decal ", ta.picker().sticker(0))
			ta.chooser.decals_toggle()
			ta.chooser.decals_toggle()   # (A: kept)
			# B cancels: the row opened again, a decal changed, B: the one kept before back
			var kept: Variant = ta.picker().sticker(0)
			ta.chooser.decals_toggle()
			ta.chooser.call("_decal_step", 1)
			var tried: Variant = ta.picker().sticker(0)
			ta.chooser.decals_toggle(false)
			print("B cancels: kept ", kept, ", tried ", tried, ", after B ", ta.picker().sticker(0))
			# the team livery: square does nothing
			var p0: int = ta.picker().paint
			ta.picker().set_paint(-1)
			ta.chooser.decals_toggle()
			print("team livery: square opens the row ", ta.chooser.decals)
			ta.picker().set_paint(p0)
			# the car's right side and its hood turned to the camera (ta_decal.png)
			ta.picker().set("_user_view", true)
			ta.picker().set("_angle", 0.0)
		118:
			_shot("ta_decal.png")
			TestInput.pad(JOY_BUTTON_Y)
		92:
			print("Y: manual ", ta.manual, "  button ", ta.get("_car_info").text)
		120:
			_shot("ta_car2.png")
			TestInput.pad(JOY_BUTTON_A)
		130:
			var race: Race = main.get("_race")
			if race != null and race.state < 1:
				n -= 1   # (the race loading)
				return false
			print("A: race ", race != null, "  course ", race.course_id, "  entry ", race.car_entry, "  paint ",
					race.car_paint, "  manual ", race.manual, "  grand prix ", race.grand_prix, "  TA menu hidden ", not ta.visible)
			print("best lap mode ", race.best_lap_mode, "  laps ", race.laps())
			var pv: CarView = race.view
			var sl: Array = pv.get("_sticker_slots")
			print("race car decal slots ", pv.sticker_slots(), "  slot 0 shown ", (sl[0]["mi"] as Node3D).visible if sl.size() else false)
			race.exit_requested.emit()
		134:
			print("race exit: TA menu visible ", ta.visible, " page ", ta.page, "  picker shown ", ta.picker().visible)
			TestInput.pad(JOY_BUTTON_B)
		137:
			print("B: page ", ta.page)
			TestInput.pad(JOY_BUTTON_B)
		140:
			print("B: TA hidden ", not ta.visible, "  home visible ", main.get("_home").visible)
			TestInput.key(KEY_F5, true)   # DEBUG: Shift+F5 (not listed in the main menu)
		144:
			var mo: OptionButton = main.get("_menu").maker
			print("DEBUG visible ", main.get("_menu").visible, "  Marque ", mo.get_item_text(mo.selected))
			_trigger(JOY_AXIS_TRIGGER_RIGHT)
		147:
			var mo: OptionButton = main.get("_menu").maker
			print("R2: Marque ", mo.get_item_text(mo.selected), "  cars ", main.get("_menu").car_list.size())
			_trigger(JOY_AXIS_TRIGGER_LEFT)
			_trigger(JOY_AXIS_TRIGGER_LEFT)
		150:
			var mo: OptionButton = main.get("_menu").maker
			print("2 x L2: Marque ", mo.get_item_text(mo.selected))
			DirAccess.remove_absolute(StickerList.folder().path_join("test_sticker_256.png"))
			if bad:
				TestExit.finish(self, 1)
				return false
			main.call("_quit")   # as the game's EXIT: the music stopped before the end
	return false
