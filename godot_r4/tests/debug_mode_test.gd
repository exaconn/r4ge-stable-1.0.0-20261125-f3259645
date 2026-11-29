## Debug mode (Settings.debug) from the main menu (with display, -- --notitle [--no-debug]): OPTIONS' tabs (Fixes
## only in debug mode, the buttons under it moved up, the pad's up / down and L1 / R1 past it), the DEBUG menu (Shift+F5) and a fix's shortcut (Ctrl+3: back_depth) only in debug mode; out
## of it a Fixes setting stored is read as its default (Settings.LOCKED, RenderFixes.FIXES' keys).
## godot --path godot_r4 -s res://tests/debug_mode_test.gd -- --notitle [--no-debug]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var main: Node
var n := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _key(code: Key, shift := false, ctrl := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)


func _process(_d: float) -> bool:
	n += 1
	var st: Node = root.get_node("Settings")
	var dbg: bool = st.get("debug")
	var opts = main.get("_options")
	if n == 5:
		print("debug mode: ", dbg)
		main.call("_show_home")
		main.call("_open_options")
	elif n == 10:
		var tb: Array = opts.tab_buttons
		var fixes: Button = tb[2]
		_check("Fixes tab shown %s" % fixes.visible, fixes.visible == dbg)
		var audio: Button = tb[3]
		_check("Audio tab at %d (Video at %d)" % [audio.position.y, (tb[1] as Button).position.y],
				(audio.position.y - (tb[1] as Button).position.y < 60.0) == not dbg)
		var video: Button = tb[1]
		var below := video.get_node(video.focus_neighbor_bottom) as Button
		_check("below Video: %s" % below.name, below.name == ("TabFixes" if dbg else "TabAudio"))
		opts.tabs.current_tab = 1
		var ev := InputEventAction.new()
		ev.action = "r4_team_next"
		ev.pressed = true
		opts._input(ev)
		_check("R1 from Video: tab %d" % opts.tabs.current_tab, opts.tabs.current_tab == (2 if dbg else 3))
		main.call("_close_options")
	elif n == 14:
		_key(KEY_F5, true)
	elif n == 18:
		var menu: Control = main.get("_menu")
		_check("DEBUG menu shown %s" % menu.visible, menu.visible == dbg)
		if menu.visible:
			main.call("_show_home")
		var before: bool = st.call("get_value", "fixes/back_depth")
		_key(KEY_3, false, true)
		var after: bool = st.call("get_value", "fixes/back_depth")
		_check("Ctrl+3 back_depth %s -> %s" % [before, after], (after != before) == dbg)
		if after != before:
			st.call("set_value", "fixes/back_depth", before)
		# a Fixes setting stored: read as stored in debug mode, as its default out of it
		var keep: Variant = st.call("get_value", "fixes/draw_distance_m")
		st.call("set_value", "fixes/draw_distance_m", 500)
		var got: int = st.call("get_value", "fixes/draw_distance_m")
		_check("draw distance stored 500, read %d" % got, got == (500 if dbg else 750))
		st.call("set_value", "fixes/draw_distance_m", keep)
		_check("defaults: barriers both sides %s, front face wins %s" % [
				RenderFixes.defaults()["fixes/barrier_double_sided"], RenderFixes.defaults()["fixes/back_depth"]],
				RenderFixes.defaults()["fixes/barrier_double_sided"] and not RenderFixes.defaults()["fixes/back_depth"])
		print("FAILS %d" % fails)
		TestExit.finish(self, 1 if fails else 0)
	return false
