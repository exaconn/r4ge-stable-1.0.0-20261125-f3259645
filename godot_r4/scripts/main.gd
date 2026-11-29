## Entry point: a small menu that starts a race, chosen in the order of the game: mode (time attack / Grand Prix /
## Extra Trial), course, team (Grand Prix: the player's team, which picks the AI template), then the car (CarPicker:
## the model itself) from the list these leave.
extends Node

const SETTINGS := "user://settings.cfg"   # Settings.PATH (the tests read the file)

var _menu: DebugMenu           # DEBUG (Shift+F5): the race set-up (scenes/debug_menu.tscn)
var _race: Race
var _cursor := true             # the mouse cursor shown (_process)
var _fix_note: Label            # a fix's shortcut: its name and on / off, a moment at the top (fix_key)
var _fix_note_until := 0          # ... until then (ticks, ms)
var _options: OptionsMenu       # OPTIONS (scenes/options_menu.tscn), over the menu or the race's pause
var _lounge_vp: SubViewport     # the lounge's viewport and demonstration (_update_lounge)
var _lounge_race: Race
var _mode_music := false        # Time Attack, Extra Trial, VS and Link Battle: the main menu's playlist through their menus
## 3D anti-aliasing (MSAA) of the race view and the car preview; 2x by default (project.godot). Off roughly halves
## the GPU time of the race view at 1080p.
## OPTIONS > Video "Anti-aliasing" (video/msaa): 0-2 MSAA off / 2x / 4x (3, the former 8x: 4x), 4 FXAA alone (a screen-space pass on the 3D
## render, nearly free, softer), 5 FXAA + MSAA 2x.
const MSAA_LEVELS := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X, Viewport.MSAA_DISABLED,
		Viewport.MSAA_2X]
const FXAA_LEVELS := [4, 5]
## OPTIONS > Video "Vertical sync": off; on (classic, FIFO: a frame late waits for the next refresh: on a 240 Hz screen
## the frame rate fell to about 220); adaptive (on, off for a late frame: tearing then). Mailbox (2) is no longer offered
## (often not available: Vulkan falls back to on; Settings.vsync_mode reads it as off).
const VSYNC_MODES := [DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_MAILBOX,
		DisplayServer.VSYNC_ADAPTIVE]
var _home: HomeMenu            # the main menu after the title: TIME ATTACK (_ta), DEBUG (_menu) and OPTIONS
var _ta: TimeAttackMenu        # the Time Attack menu: course, then car
var _from_ta := false          # the race was started from the Time Attack menu (back there after it)
var _vs: VsMenu                # the VS BATTLE menu: settings, course, each player's car
var _from_vs := false          # the race is a VS BATTLE (back to its menu after it, the wins counted)
var _net: NetMenu              # the LINK BATTLE menu: host / join, the lobby
var _link := NetLink.new()     # its connection (kept from the lobby to the race and back)
var _from_net := false         # the race is a LINK BATTLE
var _from_et := false          # ... from the Extra Trial menu
var _et: ExtraTrialMenu        # main menu > EXTRA TRIAL
var _et_cars: TimeAttackMenu   # ... its car page (TimeAttackMenu.open_extra_trial)
var _et_run := {}              # the Extra Trial being raced (from its menu)
var _result_screen: RaceResultScreen   # a time attack's or an Extra Trial's result, after the race
var _garage: GarageMenu        # main menu > GARAGE
var _gp: GrandPrixMenu         # the Grand Prix menu: rules, team, welcome, maker
var _from_gp := false          # the race is one of the Grand Prix season's (its result back to _gp after it)
var _open_opts: Button
@onready var _music: MusicPlayer = $MusicPlayer      # all the music: the menus' moods, the playlist, the race's
var _wait: MenuWait          # the R logo back from a race to its menu, and after PRESS START (over the menus)
@onready var ui_sound: UiSound = $UiSound          # the menus' sound effects
var _test_layer: CanvasLayer  # a test animation (OPTIONS > Tests) over everything
var _held_test_mood := ""
var _benchmark: Race           # OPTIONS > Benchmark's run (_start_benchmark: BenchmarkRace or BenchmarkVsRace)
var _cars: Array = []       # the 632 cars (team cars, street cars, bonus), by maker, model, tuning (stage), team


func _ready() -> void:
	# a game exported without the original game's data, its first start: the data rebuilt from the disc image, then
	# the game started again (R4Assets, RebuildScreen)
	var assets := get_node_or_null(^"/root/R4Assets")
	if assets and assets.get("rebuild_needed"):
		set_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		var rs := RebuildScreen.new()
		add_child(rs)
		rs.done.connect(func():
			assets.set("rebuild_needed", false)
			if _args().has("--rebuild-quit"):
				print("R4GE: data rebuilt from the disc")
				get_tree().quit()
				return
			get_tree().reload_current_scene())
		return
	if _args().has("--music-check"):
		# debug: the game's songs of the screens (MusicPlayer.MOODS) and the GP rules' narration (XA 0), found and read
		for m: String in MusicPlayer.MOODS:
			var d: Array = MusicPlayer.MOODS[m]
			if d[0] == "xa":
				var f := MusicPlayer.xa(d[1])
				var st := XaMusic.stream(f)
				print("music-check %s (XA %d, %s): found %s, %.1f s" % [m, d[1], f, AssetPath.exists(MusicPlayer.DIR + f),
						st.get_length() if st else -1.0])
		var nf := MusicPlayer.xa(0)
		print("music-check narration (XA 0, %s): found %s" % [nf, AssetPath.exists(MusicPlayer.DIR + nf)])
		get_tree().quit()
		return
	# quit in two steps (see _notification): stop the audio first, let the AudioServer drop its playbacks
	get_tree().auto_accept_quit = false
	PadInput.setup_actions()
	_cars = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/index.json"))
	var team_order := DebugMenu.TEAMS.map(func(t): return t[0])
	_cars.sort_custom(func(a, b): return [a["maker"], a["name"], a["stage"], a["max_speed_kmh"], team_order.find(a["team"])] \
			< [b["maker"], b["name"], b["stage"], b["max_speed_kmh"], team_order.find(b["team"])])
	_build_menu()
	_load_settings()
	var args := _args()
	for a in args:
		if a.begins_with("--res="):
			var wh := a.substr(6).split("x")
			var r := Vector2i(int(wh[0]), int(wh[1]))
			if _options.has_resolution(r):
				Settings.set_value("video/resolution", r)   # this run only (written with the next change)
		elif a == "--fullscreen":
			Settings.set_value("video/fullscreen", true)
			Settings.save()
		elif a.begins_with("--course="):
			_menu.choose_course_id(int(a.substr(9)))
		elif a == "--gp":
			_menu.mode.select(1)
		elif a == "--extra":
			_menu.mode.select(2)
		elif a.begins_with("--extra="):
			# --extra=N: Extra Trial race N (1-17, DebugMenu.extra_trials order; 17 the PAC-MAN)
			_menu.choose_extra_trial(int(a.substr(8)) - 1)
	_menu.on_mode()
	for a in args:
		if a.begins_with("--team="):
			_menu.choose_team(a.substr(7).to_upper())
	for a in args:
		if a.begins_with("--car="):
			_menu.choose_entry(a.substr(6))
		elif a == "--incar":
			Settings.set_value("race/view", 3)
		elif a == "--autopilot":
			_demo = true
		elif a.begins_with("--hud="):
			RaceHud.style = a.substr(6)   # modern / classic
		elif a.begins_with("--shots="):
			# debug: save screenshots at the given 30 Hz frames, then quit (--shots=60,120,300)
			for f in a.substr(8).split(","):
				_shots.append(int(f))
	_options.refresh()
	_apply_video()
	# the loading screen is left out of the quick starts (and --noloading)
	_no_loading = args.has("--race") or not _shots.is_empty() or args.has("--noloading")
	if args.has("--race") or not _shots.is_empty():
		_start()
	elif args.has("--homeshot"):
		_show_home()
	elif not (args.has("--menushot") or args.has("--notitle")):
		# WELCOME, then the yellow title; the main menu after PRESS START
		_title = TitleScreen.make()
		add_child(_title)
		# silent up to PRESS START: the title's music starts with the main menu
		_menu.visible = false
		# PRESS START: the R logo's wait (MenuWait) over the title's fade out, the main menu built at black
		_title.started.connect(func(): _menu_wait().play(Callable()))
		_title.finished.connect(func():
			_title = null
			_show_home()
			# the first start: the player's name, asked over the main menu
			if PlayerInputs.names[0] == "":
				_ask_name(0))
		for a in args:
			if a.begins_with("--titleshot="):
				# debug: the sequence at these times (s), saved as title_T.png, then quit
				for t in a.substr(12).split(","):
					_title_shots.append(float(t))


## The command line's arguments, after `--` or not (`R4GE.x86_64 --notitle` as `R4GE.x86_64 -- --notitle`): the
## ones before it are Godot's (the engine's own options in it too; none of this file's is one of them).
static func _args() -> PackedStringArray:
	return OS.get_cmdline_args() + OS.get_cmdline_user_args()


var _shots: Array[int] = []
var _title: TitleScreen
var _title_shots: Array[float] = []
var _demo := false
var _no_loading := false
## The demonstrations (Race.demonstration: the demo driver under the replay's TV cameras) run as the main menu's
## background (the lounge), not after a while on it as in the game.
var _demo_courses: Array = []   # the demonstration's courses still to come (0x8010e374)
var _loading: RaceLoading       # the race's loading screen, before it starts
var _quitting := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


## Every audio player stopped and its stream let go (the quit; and the main scene leaving the tree however the
## program ends, a test's script returning: playbacks left with the AudioServer were reported as leaked at exit).
func _stop_players() -> void:
	for n in get_tree().root.find_children("*", "AudioStreamPlayer", true, false) + \
			get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		n.stop()
		n.stream = null
	RaceAudio.clear_cache()


## Clean exit: stop every audio player, drop the race and the cached sound banks, wait for the AudioServer to
## release the playbacks, then quit (quitting with live playbacks / cached streams can crash at shutdown).
func _quit() -> void:
	Settings.call("_flush_save")   # (a change of this frame's options not written yet: Settings.save_soon)
	_stop_players()
	if _race:
		_race.queue_free()
		_race = null
	RaceAudio.clear_cache()
	WheelInput.shutdown()
	_link.close(true)
	if _quitting:
		return
	_quitting = true
	# in case the frames below never come (window hidden or suspended by the editor), quit from a timer anyway
	get_tree().create_timer(0.5, true, false, true).timeout.connect(get_tree().quit)
	# two frames and 150 ms: the sounds' playbacks go back to the audio server a frame later, at its own thread's pace
	# (later on a busy machine: reported as leaked at exit otherwise; tests/test_exit.gd waits the same)
	var t0 := Time.get_ticks_msec()
	await get_tree().process_frame
	await get_tree().process_frame
	while Time.get_ticks_msec() - t0 < 150:
		await get_tree().process_frame
	get_tree().quit()


## Engine.max_fps: "FPS limit" everywhere, "FPS limit in menu" (the lower of the two) while no race runs.
func _limit_fps() -> void:
	var f: int = Settings.get_value("video/fps_limit")
	var m: int = Settings.get_value("video/menu_fps_limit")
	if _race == null and m > 0:
		f = m if f == 0 else mini(f, m)
	if _benchmark:
		f = 0   # (the benchmark: none)
	if Engine.max_fps != f:
		Engine.max_fps = f


func _process(_delta: float) -> void:
	if _options:
		_limit_fps()
	# no mouse cursor in a race, but in the options (and the material view, picked by clicks: F2; the textures
	# shift panel: F9)
	var cursor := _race == null or _race.matid or (_race.tex_panel != null and _race.tex_panel.open) \
			or (_options != null and _options.visible)
	if cursor != _cursor:
		_cursor = cursor
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if cursor else Input.MOUSE_MODE_HIDDEN
	if _fix_note and _fix_note.visible and Time.get_ticks_msec() > _fix_note_until:
		_fix_note.visible = false
	if _lounge_vp and _lounge_vp.size != get_window().size:
		_lounge_vp.size = get_window().size
	if _title and not _title_shots.is_empty() and Engine.get_process_frames() % 3 == 0:
		if _title.has_meta("shot_wait"):
			get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/title_%s.png" % _title_shots[0])
			_title.remove_meta("shot_wait")
			_title_shots.pop_front()
			if _title_shots.is_empty():
				get_tree().quit()
		else:
			_title.seek(_title_shots[0])
			_title.set_meta("shot_wait", true)
	var shot := _args().has("--menushot") or _args().has("--homeshot")
	var at := 40
	for a in _args():
		if a.begins_with("--shotframe="):
			at = int(a.substr(12))   # debug: the frame of --homeshot / --menushot
	if _race == null and shot and Engine.get_process_frames() == at:
		get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() +
				("/home.png" if _home.visible and not _menu.visible else "/menu.png"))
		get_tree().quit()
	if _race == null or _shots.is_empty():
		return
	if _race.frame >= _shots[0]:
		var dir := OS.get_user_data_dir()
		var img := get_viewport().get_texture().get_image()
		var f := dir + "/shot_%04d.png" % _race.frame
		img.save_png(f)
		# camera eye and a point 10 m ahead in course geometry units, for --lookat
		var xf := _race.camera.global_transform
		var e := xf.origin / R4.UNIT
		var t := (xf.origin - xf.basis.z * 10.0) / R4.UNIT
		print("saved ", f, "  --lookat=%d,%d,%d,%d,%d,%d" % [t.x, -t.y, -t.z, e.x, -e.y, -e.z])
		_shots.pop_front()
		if _shots.is_empty():
			get_tree().quit()


func _build_menu() -> void:
	# DEBUG (DebugMenu, scenes/debug_menu.tscn): the race set-up; its Start and its tests' animations run here
	_menu = DebugMenu.make()
	_menu.setup(_cars)
	add_child(_menu)
	_menu.start.pressed.connect(_start)
	_menu.tests.run.connect(_run_test)
	# the main menu (HomeMenu, scenes/home_menu.tscn: DEBUG = this menu, OPTIONS)
	_home = HomeMenu.make()
	_home.visible = false
	add_child(_home)
	move_child(_menu, _home.get_index())   # (DEBUG over the main menu: _show_debug)
	_ta = TimeAttackMenu.make()
	_ta.visible = false
	add_child(_ta)
	_home.time_attack_pressed.connect(func():
		_opening("TIME ATTACK", func():
			_ta.setup(_cars, _menu.manual())
			_ta.visible = true))
	_ta.back.connect(func():
		_ta.visible = false
		_show_home())
	_ta.start.connect(_start_time_attack)
	_ta.music_next.connect(_music_step.bind(1))
	_ta.music_prev.connect(_music_step.bind(-1))
	_vs = VsMenu.make()
	_vs.visible = false
	add_child(_vs)
	_home.vs_pressed.connect(func():
		_opening("VS BATTLE", func():
			_vs.setup(_cars, _menu.manual())
			_vs.visible = true))
	_vs.back.connect(func():
		_vs.visible = false
		_show_home())
	_vs.start.connect(_start_vs)
	_vs.music_next.connect(_music_step.bind(1))
	_vs.music_prev.connect(_music_step.bind(-1))
	_net = NetMenu.make()
	_net.link = _link
	_net.visible = false
	add_child(_net)
	_home.link_pressed.connect(func():
		_opening("LINK BATTLE", func():
			_net.setup(_cars, _menu.manual())
			_net.visible = true))
	_net.back.connect(func():
		_link.close()
		_net.visible = false
		_show_home())
	_net.start.connect(_start_net)
	_net.music_next.connect(_music_step.bind(1))
	_net.music_prev.connect(_music_step.bind(-1))
	_gp = GrandPrixMenu.make()
	_gp.visible = false
	_gp.music_changed.connect(func(m: String, fade: float):
		if _race == null:
			_music.play_mood(m, fade))
	add_child(_gp)
	_home.grand_prix_pressed.connect(func():
		# the Grand Prix's opening first (the title's sparks, "GRAND PRIX"), silent
		if _title:
			return
		_home.visible = false
		_music.play_mood("")
		_title = TitleScreen.grand_prix()
		add_child(_title)
		_title.finished.connect(func():
			_title = null
			_gp.manual = _menu.manual()
			_gp.open(_cars)
			_gp.visible = true))
	_gp.back.connect(func():
		_gp.close()
		_gp.visible = false
		_show_home())
	_gp.race_requested.connect(_start_grand_prix)
	# EXTRA TRIAL: its opening ("EXTRA TRIAL", the title's sparks), then the team and the car (ExtraTrialMenu)
	_et = ExtraTrialMenu.make()
	_et.visible = false
	add_child(_et)
	_home.extra_trial_pressed.connect(func():
		_opening("EXTRA TRIAL", func():
			_et.open(_cars)
			_et.visible = true))
	_et.back.connect(func():
		_et.visible = false
		_show_home())
	# ... its car page: the time attack's (the player's cars of the team, the trial by the car's maker), as the game
	_et_cars = TimeAttackMenu.make()
	_et_cars.visible = false
	add_child(_et_cars)
	_et_cars.music_next.connect(_music_step.bind(1))
	_et_cars.music_prev.connect(_music_step.bind(-1))
	_et.team_chosen.connect(func(t: int, m: int):
		_et_cars.open_extra_trial(_cars, t, m, _et.manual)
		_et.visible = false
		_et_cars.visible = true)
	_et_cars.car_back.connect(func():
		_et_cars.visible = false
		_et.back_to_makers()
		_et.visible = true)
	_et_cars.et_start.connect(func(et: Dictionary, car: Dictionary, entry: String, paint: int, manual: bool):
		_et.manual = manual
		_start_extra_trial(et, car, manual, entry, paint))
	# GARAGE: the progress dashboard (GarageMenu)
	_garage = GarageMenu.make()
	_garage.visible = false
	add_child(_garage)
	# over the main menu: its lounge (the demonstration and its music) goes on behind
	_home.garage_pressed.connect(func():
		_home.set_covered(true)
		_garage.open()
		_garage.visible = true)
	_garage.back.connect(func():
		_garage.visible = false
		_home.set_covered(false, HomeMenu.GARAGE))
	_home.options_pressed.connect(_open_options)
	_home.exit_pressed.connect(_quit)
	# the lounge runs while the main menu shows; R1 its next song
	_home.visibility_changed.connect(_update_lounge)
	_home.music_next.connect(_music_step.bind(1))
	_home.music_prev.connect(_music_step.bind(-1))
	_home.music_random.connect(func(): _music.random_song())
	# the menus' keys bars: the song playing on their left
	KeysBar.song_source = _menu_song
	tree_exiting.connect(func():
		KeysBar.song_source = Callable()
		StickerList.clear()
		TimeAttackMenu.clear_thumbs()
		_stop_players())
	# OPTIONS (OptionsMenu, scenes/options_menu.tscn), in its own layer: over the car preview (its viewport picture is
	# drawn late) and, a child of Main, over the race from its pause
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_options = OptionsMenu.make()
	_options.sound = ui_sound
	layer.add_child(_options)
	_options.close_requested.connect(_close_options)
	_options.video_changed.connect(_apply_video)
	_options.name_requested.connect(_ask_name)
	_options.benchmark_requested.connect(_start_benchmark)
	_options.changed.connect(_on_option_changed)
	_open_opts = _home.buttons[HomeMenu.OPTIONS]
	_menu.blocked_by = _options
	_fix_note = Label.new()
	_fix_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_fix_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_fix_note.position.y = 12
	_fix_note.add_theme_font_size_override("font_size", 18)
	_fix_note.add_theme_color_override("font_color", Color(1, 0.94, 0.74))
	_fix_note.add_theme_color_override("font_outline_color", Color.BLACK)
	_fix_note.add_theme_constant_override("outline_size", 6)
	_fix_note.visible = false
	layer.add_child(_fix_note)


## OPTIONS changed `key`: what Main itself shows from it (the lounge's music, the car previews' reflections).
func _on_option_changed(key: String) -> void:
	if key == "race/vibration" and _benchmark:
		PadRumble.enabled = false   # (none during a benchmark: _start_benchmark)
		PadRumble.stop()
	if key == "race/reflections_rate" and _lounge_race:
		_lounge_race.reflections_rate = Settings.get_value(key)
		_lounge_race.apply_options()
	elif key == "music/menu_shuffle" or key == "music/menu_off":
		_music.refresh()
	elif key == "music/menu_order" or key == "music/race_order":
		_music.reorder()
	elif RenderFixes.FIXES.any(func(f: Dictionary): return f["key"] == key):
		# the car previews, the lounge's race and the race now (OPTIONS > Fixes, a shortcut)
		for p in _pickers():
			p.apply_sides()
		for r: Race in [_lounge_race, _race]:
			if r:
				r.apply_fixes()


func _show_note(text: String) -> void:
	_fix_note.text = text
	_fix_note.visible = true
	_fix_note.reset_size()
	_fix_note.position.x = (_fix_note.get_parent_area_size().x - _fix_note.size.x) * 0.5
	_fix_note_until = Time.get_ticks_msec() + 2000


## A fix's shortcut (RenderFixes, OPTIONS > Fixes), anywhere: the fix turned over, saved, applied, its name shown.
func fix_key(ev: InputEvent) -> bool:
	if not Settings.debug or not (ev is InputEventKey and ev.pressed) or _options.binding():
		return false
	var keys := {}
	for f: Dictionary in RenderFixes.FIXES:
		keys[f["id"]] = Settings.get_value(RenderFixes.key_setting(f["id"]))
	var id := RenderFixes.of_key(ev, keys)
	if id == "":
		return false
	var f := RenderFixes.find(id)
	var on := not bool(Settings.get_value(f["key"]))
	RenderFixes.apply(id, on)
	Settings.set_value(f["key"], on)
	Settings.save()
	_on_option_changed(f["key"])
	_options.refresh_fixes()
	_show_note("%s: %s" % [f["short"], "ON" if on else "OFF"])
	return true


## OPTIONS: from its button in the menu, or from the pause of the race (Race.options_requested).
func _open_options() -> void:
	_options.close_overlay()
	# the pad's directions stay in the panel
	_menu.page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_home.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_options.open(_race != null)


## OPTIONS closed (Retour, B / Escape): the focus back on its button of the main menu, or the race's pause with the
## new settings.
func _close_options() -> void:
	_options.visible = false
	_menu.page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_home.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if _race:
		_race_settings()
		_race.options_closed()
	else:
		MenuFont.focus(_open_opts)


## B (ui_cancel) closes the options panel, or goes from DEBUG back to the main menu; an open list takes it first (its
## popup has the focus).
## The menus' sound effects for the pad / keyboard (FUN_8004f554): the cursor, a choice, back. A test animation
## (OPTIONS > Tests) takes A / Start (passed as in the game) and B (back to the options).
func _input(ev: InputEvent) -> void:
	if fix_key(ev):
		get_viewport().set_input_as_handled()
		return
	# F10 in a race: the Fixes page floating over it (OptionsMenu.open_overlay), again to close it
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F10 and _options and Settings.debug:
		if _options.overlay:
			_options.close_overlay()
			get_viewport().set_input_as_handled()
			return
		if _race != null and _race.is_inside_tree() and not _options.visible:
			_options.open_overlay()
			get_viewport().set_input_as_handled()
			return
	# F12 out of a race (the menus, the truck's delivery, a loading screen; debug mode only): the screen as shown (a
	# race takes its own, Race.capture, with the material view)
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F12 and Settings.debug \
			and not (_race != null and _race.is_inside_tree()):
		get_viewport().set_input_as_handled()
		_menu_capture()
		return
	if _test_layer != null:
		if ev.is_action_pressed("ui_accept") or ev.is_action_pressed("r4_menu"):
			var n: Node = _test_layer.get_child(-1)
			if n.has_method("skip"):
				n.call("skip")
			else:
				_end_test()
			get_viewport().set_input_as_handled()
		elif ev.is_action_pressed("ui_cancel"):
			_end_test()
			get_viewport().set_input_as_handled()
		return
	if _race != null or _title != null or _result_screen != null or _loading != null or not ev.is_pressed():
		return
	if (_gp and _gp.is_visible_in_tree()) or (_et and _et.is_visible_in_tree()) or (_garage and _garage.is_visible_in_tree()) \
			or (_vs and _vs.choosing()):
		return   # these menus play their own (their keys are taken before this)
	if ev.is_action_pressed("ui_accept"):
		ui_sound.play_sound(UiSound.DECIDE)
	elif ev.is_action_pressed("ui_cancel"):
		ui_sound.play_sound(UiSound.CANCEL)
	elif ev.is_action_pressed("ui_left", true) or ev.is_action_pressed("ui_right", true) \
			or ev.is_action_pressed("ui_up", true) or ev.is_action_pressed("ui_down", true):
		ui_sound.play_sound(UiSound.CURSOR)


## F12 out of a race: user://captures/<date>/normal.png, and in infos.txt the screens shown (Main's children).
func _menu_capture() -> void:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var dir := "user://captures/" + stamp
	DirAccess.make_dir_recursive_absolute(dir)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/normal.png")
	var shown: Array[String] = []
	for n in get_children():
		if (n is CanvasItem and (n as CanvasItem).is_visible_in_tree()) or n is Node3D:
			shown.append(n.name)
	var f := FileAccess.open(dir + "/infos.txt", FileAccess.WRITE)
	f.store_line("menu capture  frame %d" % Engine.get_frames_drawn())
	f.store_line("shown: " + ", ".join(shown))
	f.close()
	var abs_path := ProjectSettings.globalize_path(dir)
	if _fix_note:
		_fix_note.text = "Capture saved to: " + abs_path
		_fix_note.visible = true
		_fix_note_until = Time.get_ticks_msec() + 5000
	print("capture: ", abs_path)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F5 and ev.shift_pressed:
		_open_debug()
		get_viewport().set_input_as_handled()
		return
	if not ev.is_action_pressed("ui_cancel"):
		return
	if _options and _options.visible:
		return   # OptionsMenu takes it
	if _race == null and _menu.visible and _title == null:
		_show_home()
		get_viewport().set_input_as_handled()


## The next demonstration (FUN_8005dc98, game mode 5): the courses in a shuffled order (0x8010e374, shuffled again
## after the 8, FUN_8005db8c), the four GP teams' cars of one level (0x800a22dc; car numbers round one drawn for all:
## 0..17, each -2..+1, 0..18; the music PRC's song of the course, _DAT_800f780c = 0x800a1b98[course] + 1), the four GP teams' cars of one level ({k: menu course,
## car, entries}), or {} (no such car).
func _demo_pick() -> Dictionary:
	if _demo_courses.is_empty():
		_demo_courses = [0, 1, 2, 3, 4, 5, 6, 7]
		_demo_courses.shuffle()
	var k: int = _demo_courses.pop_front()
	var teams := [0, 1, 2, 3]
	teams.shuffle()
	var base := randi() % 18
	var entries: Array = []
	for t: int in teams:
		var c := clampi(base + randi() % 4 - 2, 0, 18)
		entries.append("%04d" % (18 + (t * 4 + int(Race.GP_TEAM_MAKER[t])) * 20 + c))
	for c: Dictionary in _cars:
		if c["entry"] == entries[0]:
			return {"k": k, "car": c, "entries": entries}
	return {}


func _demo_prep(r: Race, d: Dictionary) -> void:
	r.demonstration = true
	r.demo_entries = d["entries"]
	r.music_track = MusicPlayer.xa(Race.SONGS[Race.TEAM_SONGS[2][d["k"]]])


## The lounge (OPTIONS > Game): the demonstrations one after the other behind the main menu (HomeMenu.set_lounge),
## in their own viewport at the window's pixel size; their music instead of the menu's (R1 the next song); while
## the main menu shows (its visibility), else stopped. Not in the game.
func _update_lounge() -> void:
	var want := _home.visible
	if want and _lounge_vp == null:
		_lounge_vp = SubViewport.new()
		_lounge_vp.own_world_3d = true
		_lounge_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_lounge_vp.msaa_3d = get_viewport().msaa_3d
		_lounge_vp.screen_space_aa = get_viewport().screen_space_aa
		_lounge_vp.size = get_window().size
		add_child(_lounge_vp)
		_home.set_lounge(_lounge_vp.get_texture())
		_music.play_mood("")
		_lounge_next(true)
		_lounge_music()
	elif not want and _lounge_vp != null:
		_lounge_vp.queue_free()
		_lounge_vp = null
		_lounge_race = null
		_home.set_lounge(null)
		_lounge_music()
		if _home.visible:
			_music.play_mood(_home_mood())


## The next demonstration of the lounge (the first, or the last one over).
func _lounge_next(first := false) -> void:
	if _lounge_vp == null:
		return
	if _lounge_race:
		_lounge_race.queue_free()
		_lounge_race = null
	var d := _demo_pick()
	if d.is_empty():
		return
	var r := Race.new()
	r.course_id = DebugMenu.COURSES[d["k"]]
	r.car_entry = d["entries"][0]
	r.car_paint = -1
	r.car_team = d["car"]["team"]
	r.grand_prix = true
	r.music_track = "auto"
	r.replay_track = "auto"
	_race_settings(r)
	_demo_prep(r, d)
	r.lounge = true
	r.exit_requested.connect(_lounge_next.call_deferred)
	if first:
		r.music_fade_in = HomeMenu.FADE_IN * 1.5   # the main menu opened: its music fades in with it
	_lounge_race = r
	_lounge_vp.add_child(r)
	_lounge_music()


## Shift+F5: the DEBUG menu (the race set-up menu), from the main menu (not listed there); Shift+F5 again goes back.
## Debug mode only (Settings.debug: a debug build, --r4-debug).
func _open_debug() -> void:
	if not Settings.debug or _race != null or _title != null or _loading != null or _result_screen != null:
		return
	if _menu.visible:
		_show_home()
		return
	if not _home.visible or _home.covered or (_options and _options.visible):
		return
	_show_debug()


## DEBUG over the main menu, covered (its lounge and its music go on behind, seen through DEBUG's background).
func _show_debug() -> void:
	_home.set_covered(true)
	_home.visible = true
	_menu.visible = true


## A mode's opening from the main menu (the title's light streaks, cream and red, and its name: TitleScreen.opening),
## then its menu (`then`), the main menu's playlist going on through them (not in its races).
func _opening(caption: String, then: Callable) -> void:
	if _title:
		return
	_home.visible = false
	_music.play_mood("")
	_mode_music = true
	_lounge_music()
	_title = TitleScreen.opening(caption)
	add_child(_title)
	_title.finished.connect(func():
		_title = null
		then.call())


## The main menu (after the title, B from DEBUG).
func _show_home() -> void:
	_menu.visible = false
	_home.visible = true
	_home.set_covered(false, HomeMenu.GRAND_PRIX)
	_music.play_mood(_home_mood())
	_mode_music = false
	_update_lounge()
	_lounge_music()


## The menus' own music on the main menu: none, the lounge's demonstration plays its own (_lounge_music).
func _home_mood() -> String:
	return ""


## The main menu's music is the playlist (MusicPlayer, OPTIONS > Music), heard while its lounge runs, the
## demonstration's own silent.
func _lounge_music() -> void:
	if _lounge_race and _lounge_race.audio:
		_lounge_race.audio.music_muted = true
	_music.playlist_active = _lounge_vp != null or _mode_music


## The song the menus play now (KeysBar.song_source: their keys bars' left), "" none.
func _menu_song() -> String:
	return _music.playlist_title() if _music.playlist_active else ""


## R1 / L1 on the main menu: the next / previous song of the playlist (its title: the keys bar, KeysBar.song_source).
func _music_step(d: int) -> void:
	_music.step(d)


## Settings read again from its file, applied to the game when there is one (Settings.apply), shown on OPTIONS.
func _load_settings() -> void:
	Settings.load_file()
	Settings.apply()
	_pick_first_pad()
	_options.refresh()
	_music.refresh()
	WheelInput.start()   # the force feedback helper, when the wheel is on
	_names_changed()


## The first launch: player 1 on the first pad connected (PlayerInputs.pick_first_pad), now or once one is.
func _pick_first_pad() -> void:
	if PlayerInputs.pick_first_pad():
		Settings.save_soon()
		if _options and _options.input_tab:
			_options.input_tab.refresh()
	if not PlayerInputs.auto_pad:
		if Input.joy_connection_changed.is_connected(_on_first_pad):
			Input.joy_connection_changed.disconnect(_on_first_pad)
	elif PlayerInputs.auto_pad and not Input.joy_connection_changed.is_connected(_on_first_pad):
		Input.joy_connection_changed.connect(_on_first_pad)


func _on_first_pad(_d: int, _on: bool) -> void:
	_pick_first_pad.call_deferred()   # (after OPTIONS > Input has its list again)


## Window size (or full screen) for the chosen resolution (Settings video/*); the 3D render scale makes up the
## difference when the window is clamped to the screen or the screen has another resolution.
func _apply_video() -> void:
	var r: Vector2i = Settings.get_value("video/resolution")
	_limit_fps()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(VSYNC_MODES[Settings.vsync_mode()])
	var level := clampi(Settings.get_value("video/msaa"), 0, MSAA_LEVELS.size() - 1)
	if level == 3:
		level = 2   # (MSAA 8x, no longer offered: 4x)
	var aa: Viewport.MSAA = MSAA_LEVELS[level]
	var ssaa := Viewport.SCREEN_SPACE_AA_FXAA if level in FXAA_LEVELS else Viewport.SCREEN_SPACE_AA_DISABLED
	get_viewport().msaa_3d = aa
	get_viewport().screen_space_aa = ssaa
	if _lounge_vp:
		_lounge_vp.msaa_3d = aa
		_lounge_vp.screen_space_aa = ssaa
	if _menu:
		for p in _pickers():
			p.set_msaa(aa, ssaa)
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	var shown: Vector2i
	if Engine.is_embedded_in_editor():
		# run from the editor's Game view: the editor owns this window (X11 reparenting); resizing, moving or
		# switching it to full screen from the game fights the embedding and can freeze the editor
		shown = win.size
	elif Settings.get_value("video/fullscreen"):
		win.mode = Window.MODE_FULLSCREEN
		shown = DisplayServer.screen_get_size(win.current_screen)
	else:
		win.mode = Window.MODE_WINDOWED
		var usable := DisplayServer.screen_get_usable_rect(win.current_screen).size
		var k := minf(1.0, minf(float(usable.x) / r.x, float(usable.y) / r.y))
		shown = Vector2i(int(r.x * k), int(r.y * k))
		win.size = shown
		win.move_to_center()
	win.scaling_3d_scale = clampf(float(r.y) / maxf(shown.y, 1.0), 0.25, 2.0)


## OPTIONS > Tests: an animation of the menus over everything (`what`: rules, truck, movie, title).
func _run_test(what: String, a: Dictionary) -> void:
	_end_test()
	_test_layer = CanvasLayer.new()
	_test_layer.layer = 40
	add_child(_test_layer)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_test_layer.add_child(bg)
	_held_test_mood = _music.mood
	_music.playlist_active = false              # (DEBUG's playlist behind: the animation's own music)
	match what:
		"rules":
			_music.play_mood("")
			var r := GpRulesScene.make()
			r.finished.connect(_end_test)
			_test_layer.add_child(r)
		"truck":
			_music.play_mood("delivery")
			var t := TruckScene.make()
			_test_layer.add_child(t)
			var heat := int(a["heat"])
			var car: int = [4, 10, 17][heat]
			var team := int(a["team"])
			var maker := int(a["maker"])
			t.build(team, maker, "%04d" % (18 + (team * 4 + maker) * 20 + car), car, heat, 0, [1, 3, 6][heat])
			t.finished.connect(_end_test)
		"title":
			_music.play_mood("")
			var ts := TitleScreen.make()
			ts.started.connect(func(): _music.play_mood(_home_mood()))
			ts.finished.connect(_end_test)
			_test_layer.add_child(ts)


## OPTIONS > Benchmark's Run (from the main menu): its race (BenchmarkRace.make, scene `scene`) in place of the menus, the
## frame limiter, V-Sync and the pads' vibration off; at its finish (or left from the pause) back to the main menu, the options open on
## Benchmark with the result (kept in its history: BenchmarkRace.add_history).
func _start_benchmark(scene: int) -> void:
	if _race:
		return
	_close_options()
	_home.visible = false
	_update_lounge()
	_music.play_mood("")
	_music.playlist_active = false
	_benchmark = BenchmarkRace.make(scene)
	_race = _benchmark
	_race_settings()
	_race.music_track = MusicList.race_start()
	_race.music_shuffle = Settings.get_value("music/race_shuffle")
	_race.exit_requested.connect(_end_benchmark.bind({}))
	_race.options_requested.connect(_open_options)
	_benchmark.connect("finished", _end_benchmark)
	_limit_fps()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	PadRumble.enabled = false
	add_child(_race)


func _end_benchmark(stats: Dictionary) -> void:
	if _benchmark == null:
		return
	var text := BenchmarkRace.stats_text(stats if not stats.is_empty() else {"scene": _benchmark.call("scene_name")})
	if not stats.is_empty():
		BenchmarkRace.add_history(stats)
	_race.queue_free()
	_race = null
	_benchmark = null
	PadRumble.stop()
	PadRumble.enabled = Settings.get_value("race/vibration")
	_apply_video()   # (the frame limiter and V-Sync back)
	_show_home()
	_open_options()
	_options.show_benchmark(text)


## The test animation over: back to the options as they were.
func _end_test() -> void:
	if _test_layer == null:
		return
	for n in _test_layer.find_children("*", "VideoStreamPlayer", true, false):
		(n as VideoStreamPlayer).stop()
	_test_layer.queue_free()
	_test_layer = null
	if _race == null:
		_music.play_mood(_held_test_mood)
		_lounge_music()


## DEBUG's Start: its race (DebugMenu.race_params; painted, Couleur: the decal-set version of the car, 0x80012208,
## its team kept for the HUD and the intro).
func _start() -> void:
	var p := _menu.race_params()
	_home.visible = false
	var custom: bool = p["mode"] == DebugMenu.CUSTOM
	_launch(p["course_id"], p["car"], p["entry"], p["paint"], p["mode"], p["et"], p["manual"], -1, false, true,
			func(r: Race):
				r.custom = custom
				r.custom_laps = p["laps"]
				r.custom_level = p["level"]
				r.custom_cars = p["cars"])
	_from_ta = false
	_from_gp = false
	_menu.visible = false


## The Time Attack menu's race: time attack on `course_id` with that car (its painted version `entry`, `paint`) and
## its gearbox, its MODE (BEST LAP: Race.best_lap_mode); the view is the OPTIONS'.
func _start_time_attack(course_id: int, car: Dictionary, entry: String, paint: int, manual: bool) -> void:
	var endless := _ta.best_lap
	_launch(course_id, car, entry, paint, 0, {}, manual, -1, false, true, func(r: Race): r.best_lap_mode = endless)
	_from_ta = true
	_ta.visible = false


## The VS BATTLE menu's race: the players' cars on `course_id` (`more`: players 3 and 4's), its laps, cars (AI rivals)
## and their level.
func _start_vs(course_id: int, p1: Dictionary, p2: Dictionary, laps: int, cars: int, level: int, vertical := false,
		more := []) -> void:
	_launch(course_id, p1["car"], p1["entry"], p1["paint"], 0, {}, p1["manual"], -1, false, false,
			func(r: Race):
				var v := r as VsRace
				v.car2_entry = p2["entry"]
				v.car2_paint = p2["paint"]
				v.car2_team = p2["car"]["team"]
				v.manual2 = p2["manual"]
				v.vs_laps = laps
				v.vs_cars = cars
				v.vs_level = level
				v.vertical = vertical
				for p: Dictionary in more:
					var st := VsRace.Seat.new()
					st.entry = p["entry"]
					st.paint = p["paint"]
					st.team = p["car"]["team"]
					st.manual = p["manual"]
					v.more.append(st), true)
	_from_vs = true
	_from_ta = false
	_vs.visible = false


## The LINK BATTLE's race (NetMenu): the host player 1, the guest player 2, this machine's player `local`.
func _start_net(cfg: Dictionary) -> void:
	var p1: Dictionary = cfg["p1"]
	var p2: Dictionary = cfg["p2"]
	_launch(cfg["course_id"], p1["car"], p1["entry"], p1["paint"], 0, {}, p1["manual"], -1, false, false,
			func(r: Race):
				var v := r as NetRace
				v.car2_entry = p2["entry"]
				v.car2_paint = p2["paint"]
				v.car2_team = p2["car"]["team"]
				v.manual2 = p2["manual"]
				v.vs_laps = cfg["laps"]
				v.vs_cars = cfg["cars"]
				v.vs_level = cfg["level"]
				v.link = _link
				v.local = cfg["local"]
				v.delay = cfg["delay"]
				# the in-car start is the host's (both races the same)
				v.start_in_car = false, true, true)
	_from_net = true
	_from_vs = false
	_from_ta = false
	_net.visible = false


## The car previews the OPTIONS apply to: the Debug menu's and the Time Attack menu's.
func _pickers() -> Array[CarPicker]:
	var out: Array[CarPicker] = [_menu.picker]
	if _ta:
		out.append(_ta.picker())
	if _vs:
		out.append_array(_vs.pickers())
	if _net:
		out.append(_net.picker())
	if _gp:
		out.append(_gp.picker())
	if _et_cars:
		out.append(_et_cars.picker())
	return out


## An Extra Trial race from its menu: the trial `et` (its course, team, maker, the rival's entry), run in the trial's
## car `car` (the rival's); back to the menu after it.
func _start_extra_trial(et: Dictionary, car: Dictionary, manual: bool, entry := "", paint := -1) -> void:
	# the player's car (its entry raced: its painted version or itself), against the trial's (et rival)
	_launch(int(et["course"]), car, entry if entry != "" else String(car.get("entry", et["rival"])), paint, 2, et, manual)
	_et_run = et
	_from_ta = false
	_from_gp = false
	_from_et = true
	_et.visible = false
	_et_cars.visible = false


## A race of the Grand Prix season (GrandPrixMenu): course `course_id`, the season's car `entry`; its result goes
## back to the menu when it is over (_back).
func _start_grand_prix(course_id: int, entry: String) -> void:
	var car: Dictionary = {}
	for c: Dictionary in _cars:
		if c["entry"] == entry:
			car = c
	_launch(course_id, car, entry, -1, 1, {}, _gp.manual, _gp.season.race,
			_gp.season.tries[_gp.season.race] >= 3)
	_from_ta = false
	_from_gp = true
	_gp.visible = false


## A race: mode 0 time attack, 1 Grand Prix, 2 Extra Trial (`et`: its race); `gp_race` the season's race (0..7) and
## whether it is its first try (the intro's speech), from the Grand Prix menu.
func _launch(course_id: int, car: Dictionary, entry: String, paint: int, mode: int, et: Dictionary,
		manual: bool, gp_race := -1, first_try := false, loading := true, prep := Callable(), vs := false,
		net := false) -> void:
	if _title:
		_title.queue_free()
		_title = null
	_music.play_mood("")
	_music.playlist_active = false              # (the race has its music; _after_race: back with the mode's menu)
	if _race:
		# (a race still there, a new one started over it: freed, not left orphaned)
		_race.queue_free()
	_race = (NetRace.new() if net else VsRace.new()) if vs else Race.new()
	_race.course_id = course_id
	_race.car_entry = entry
	_race.car_paint = paint
	_race.car_team = car["team"]
	_race.manual = manual
	var view: int = Settings.get_value("race/view")
	_race.start_in_car = view == 3
	_race.chase_back = R4Camera.HOOD if view == 4 else clampi(view, 0, 2)
	_race.demo = _demo
	_race_settings()
	_race.grand_prix = mode >= 1
	_race.extra_trial = mode == 2
	_race.extra_rival = et.get("rival", "")
	_race.extra_maker = maxi(int(et.get("maker", 0)), 0)   # the PAC-MAN: its maker, Assoluto
	# the game's music (Race._music_file; the replay's FUN_800593e4), unless changed on the loading screen
	_race.music_track = "auto"
	_race.replay_track = "auto"
	var ck := clampi((course_id - 1) / 2, 0, 7)
	_race.season_race = gp_race
	_race.gp_first_try = first_try and _race.music_track == "auto"
	# OPTIONS > Music, section Race: a song at random when shuffled, else the course's or the team's; none ticked: none
	_race.music_track = MusicList.race_start()
	_race.music_shuffle = Settings.get_value("music/race_shuffle")
	if _race.music_track == "":
		_race.replay_track = ""
	_race.exit_requested.connect(_back)
	_race.options_requested.connect(_open_options)
	if prep.is_valid():
		prep.call(_race)   # set before the race builds (the DEMONSTRATION)
	if not loading or _no_loading:
		add_child(_race)
		return
	# the loading screen first (RaceLoading: the race's date, heat and attempt or its mode, the course, the music to
	# choose), then the race with that music
	_loading = RaceLoading.make()
	var tries := 1
	if mode == 1 and _gp and _gp.season:
		tries = 5 - _gp.season.chances()
	_loading.setup(mode, gp_race, tries, int(et.get("maker", 0)), ck, _race.team_index(), car.get("bonus", false),
			_race.music_track)
	# over the race's layers (its HUD, its fade at 8): the race is built behind it, held (Race.held), once the page is
	# in, then started when the screen goes (its build, about a second, and its first frames' shaders in the loading)
	var ll := CanvasLayer.new()
	ll.layer = 9
	ll.add_child(_loading)
	add_child(ll)
	# (the race's id captured, not the race: a race left during its loading is freed, and a lambda holding a freed
	# object logs "Lambda capture at index 0 was freed")
	var race_id := _race.get_instance_id()
	var lo := _loading
	_loading.shown.connect(func():
		if _race != null and _race.get_instance_id() == race_id:
			_race.held = true
			add_child(_race)
		lo.loaded = true)
	_loading.finished.connect(func(track: String):
		ll.queue_free()
		_loading = null
		if _race == null or _race.get_instance_id() != race_id:
			return
		if track != _race.music_track:
			_race.music_track = track
		_race.release())


## The OPTIONS settings a race reads (at its start, and again from its pause: Race.apply_options).
func _race_settings(r: Race = null) -> void:
	if r == null:
		r = _race
	r.mirror_enabled = Settings.get_value("race/mirror")
	r.reflections_in_race = true   # (the body reflections always on while racing)
	r.reflections_rate = Settings.get_value("race/reflections_rate")
	r.reflections_off = Settings.car_reflections() == 0
	r.show_fps = Settings.get_value("video/show_fps")


func _back() -> void:
	if _race == null:
		return   # (a second exit_requested from the race freed in the same frame: it runs until the frame's end)
	# the Grand Prix's result: the place on the line and the race time (game ms), or left before the finish
	var result := {"place": _race.finish_pos if _race.finish_time >= 0 else 0,
			"time_ms": Race.game_ms(_race.finish_time) if _race.finish_time >= 0 else -1,
			"laps_ms": _race.finish_laps.map(func(t): return Race.game_ms(t)) if _race.finish_time >= 0 else [],
			"new_lap": _race.new_lap_record, "new_total": _race.new_total_record}
	var finished := _race.finish_time >= 0
	var course: String = GpHeatCard.NAMES[_race.course_index()]
	if _race is VsRace:
		result["winner"] = (_race as VsRace).winner
	_race.queue_free()
	_race = null
	_options.close_overlay()
	if _loading:
		_loading.get_parent().queue_free()
		_loading = null
	# a time attack or Extra Trial finished: its result page first (the Grand Prix shows its own)
	if finished and (_from_et or _from_ta):
		var m := int(_et_run.get("maker", -1)) if _from_et else -1
		_result_screen = RaceResultScreen.make()
		_result_screen.setup(result, (GpData.MAKERS[maxi(m, 0)] if m >= 0 else "PAC-MAN") if _from_et else "", course)
		add_child(_result_screen)
		_music.play_mood("")
		_result_screen.done.connect(func():
			_result_screen.queue_free()
			_result_screen = null
			_after_race(result))
		return
	_after_race(result)


## Player k's name typed (NameEntry, over everything), then saved; the options' buttons and the link's name follow.
func _ask_name(k: int) -> void:
	var e := NameEntry.make("ENTER YOUR NAME" if k == 0 and PlayerInputs.names[0] == "" else "PLAYER %d NAME" % (k + 1),
			PlayerInputs.names[k])
	e.done.connect(func(n: String):
		PlayerInputs.names[k] = n
		_names_changed()
		Settings.save())
	add_child(e)


func _names_changed() -> void:
	_options.refresh_names()
	if PlayerInputs.names[0] != "":
		_link.player_name = PlayerInputs.names[0].left(12)


## The menus' Wait over every menu (its own layer), made the first time.
func _menu_wait() -> MenuWait:
	if _wait == null:
		var wl := CanvasLayer.new()
		wl.layer = 20
		add_child(wl)
		_wait = MenuWait.make()
		wl.add_child(_wait)
	return _wait


## Back from a race (after its result page): to the menu it was started from, through the menus' Wait from black
## (the Grand Prix's menu has its own).
func _after_race(result: Dictionary) -> void:
	if not _from_gp:
		_menu_wait().play(Callable(), true)
	if _from_net:
		_from_net = false
		var w := int(result.get("winner", -1))
		if w >= 0:
			_net.wins[w] += 1
		_lounge_music()
		_net.show_lobby()
		_net.visible = true
	elif _from_vs:
		_from_vs = false
		var w := int(result.get("winner", -1))
		if w >= 0:
			_vs.wins[w] += 1
		_lounge_music()
		_vs.show_settings()
		_vs.visible = true
	elif _from_et:
		_from_et = false
		# the duel won (finished first): the trial is recorded (all 16 open the PAC-MAN in the time attack)
		if int(result["place"]) == 1 and int(_et_run.get("maker", -1)) >= 0:
			GpProgress.record_extra_trial(int(_et_run["team"]), int(_et_run["maker"]))
		_lounge_music()
		_et_cars.visible = true
		_et_cars.show_page(1)   # (the trial perhaps won: its car now the player's)
	elif _from_ta:
		_lounge_music()
		_ta.visible = true
	elif _from_gp:
		_from_gp = false
		_gp.visible = true
		_gp.race_done(result)
	else:
		_show_debug()
