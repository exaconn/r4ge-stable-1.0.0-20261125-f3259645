## OPTIONS > Cheat: locked (the password's box shown, the cheats hidden), a wrong password refused, the right one
## ("lalilulelo") opens it; Unlock All Cars asks first: No changes nothing, Yes unlocks every car (the garage 320 and
## the PAC-MAN: 321 in the garage's count). godot --path godot_r4 -s res://tests/cheat_tab_test.gd -- --notitle
extends SceneTree

var main: Node
var n := 0
var bad := false


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	n += 1
	var opts = main.get("_options")
	if n == 5:
		main.call("_show_home")
		main.call("_open_options")
	elif n == 10:
		var tb: Array = opts.tab_buttons
		(tb[8] as Button).pressed.emit()   # Cheat
	elif n == 15:
		var ct: CheatTab = opts.cheat_tab
		_check("locked: the password's box shown, the cheats hidden", ct.is_visible_in_tree()
				and (ct.get_node("%Locked") as Control).visible and not (ct.get_node("%Body") as Control).visible)
		var pw := ct.get_node("%Password") as LineEdit
		# Q (A on an AZERTY keyboard: L1, the tab before) typed in the password: a letter, the tab kept
		pw.grab_focus()
		for p in [true, false]:
			var k := InputEventKey.new()
			k.physical_keycode = KEY_Q
			k.keycode = KEY_Q
			k.unicode = "a".unicode_at(0)
			k.pressed = p
			Input.parse_input_event(k)
		set_meta("pw", pw)
	elif n == 16:
		var ct: CheatTab = opts.cheat_tab
		var pw: LineEdit = get_meta("pw")
		_check("a letter typed in the password: the tab kept (%d), the text %s" % [opts.tabs.current_tab, pw.text],
				opts.tabs.current_tab == 8 and pw.text == "a")
		pw.text = "metal gear"
		pw.text_submitted.emit(pw.text)
		_check("a wrong password refused", not CheatTab.unlocked and (ct.get_node("%Wrong") as Label).text != "")
		pw.text = "lalilulelo"
		pw.text_submitted.emit(pw.text)
		_check("the password opens it", CheatTab.unlocked and (ct.get_node("%Body") as Control).visible)
		(ct.get_node("%UnlockCars") as Button).pressed.emit()
		_check("Unlock All Cars asks first", (ct.get_node("%Confirm") as Control).visible)
		(ct.get_node("%No") as Button).pressed.emit()
		_check("No: nothing unlocked", GpProgress.garage_entries().size() == 0 and not GpProgress.pacman_open())
		(ct.get_node("%UnlockCars") as Button).pressed.emit()
		(ct.get_node("%Yes") as Button).pressed.emit()
		var cars := GpProgress.garage_entries().size()
		_check("Yes: %d cars in the garage (expected 320) and the PAC-MAN %s" % [cars, GpProgress.pacman_open()],
				cars == 320 and GpProgress.pacman_open())
		var g := GarageMenu.make()
		root.add_child(g)
		g.open()
		var count := (g.get_node("%CarsCount") as Label).text
		_check("the garage's count: %s (expected 321 / 321)" % count, count == "321 / 321")
		g.queue_free()
	elif n == 18:
		root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/cheat_tab.png")
	elif n == 20:
		if bad:
			quit(1)
		return true
	return false


func _check(what: String, ok: bool) -> void:
	bad = bad or not ok
	print("%s %s" % ["ok  " if ok else "FAIL", what])
