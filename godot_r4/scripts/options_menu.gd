## OPTIONS (scenes/options_menu.tscn: its layout, texts and lists are edited in the scene), over the main menu or the
## race's pause, in the main menu's style: the tabs on the left as the main menu's buttons (outlined by GlowLayer,
## the open one red), Back under them, the page in a lit frame on the right, the keys at the bottom (KeysBar).
## Every control stands for a Settings key: shown from Settings (refresh), a change applied where the game reads it,
## written (Settings.set_value, Settings.save) and announced (changed); the lists' items carry their values as ids
## (the resolutions: width * 10000 + height). Music, Input, Wheel and Cheat are their own scenes (MusicTab, InputTab,
## WheelTab, CheatTab: music_tab.tscn, input_tab.tscn, wheel_tab.tscn, cheat_tab.tscn), made in their pages.
## Main opens it (open), hears close_requested (Back, B on the tabs), video_changed (resolution, window, frame rate,
## antialiasing: Main._apply_video), changed (the other keys), name_requested (a player's name: NameEntry) and
## benchmark_requested (Benchmark's Run: Main._start_benchmark, which shows the result here, show_benchmark).
class_name OptionsMenu
extends Control

signal close_requested
signal video_changed
signal changed(key: String)
signal name_requested(player: int)
signal benchmark_requested(scene: int)

const SCENE := "res://scenes/options_menu.tscn"
const KEYS := "▲ ▼ choose   ·   ◀ ▶ change   ·   Ⓐ confirm   ·   L1 R1 tab   ·   Ⓑ back"
const FRAME_MARGIN := Vector2(24, 14)            # the lit frame round the pages' panel
const SCROLL_SPEED := 900.0                      # px / s: the right stick fully over

var sound: UiSound                               # the menus' sounds (Main's)
var tab_buttons: Array[Button] = []              # Game, Video, Fixes, Audio, Music, Input, Wheel, Benchmark, Cheat, Back
var volumes := {}                                # bus -> its slider (AudioBuses)
var calls := {}                                  # Announcer kind -> its check box
var name_buttons: Array[Button] = []
var music_tab: MusicTab
var input_tab: InputTab
var wheel_tab: WheelTab
var cheat_tab: CheatTab
var _focus: Control                              # the last control focused (gui_focus_changed)
var fix_boxes := {}                              # RenderFixes id -> its check box
var uv_sliders := {}                             # "fixes/course_uv_x" / "_y" -> its slider (Course textures shift)
var shadow_opacity: HSlider                       # Shadow opacity (the soft / projected car shadows)
var draw_slider: HSlider                          # Scenery draw distance, metres
var fog_slider: HSlider                           # Fog distance, metres
var lighter_rival: CheckBox                       # Lighter rival lights
var fix_keys := {}                               # ... -> its shortcut's button
var _binding := ""                               # the fix whose shortcut the next key press sets ("" none)

@onready var tabs: TabContainer = %Tabs
@onready var dim: ColorRect = %Dim
@onready var view: OptionButton = %View
@onready var mirror: CheckBox = %Mirror
@onready var rumble: CheckBox = %Rumble
@onready var smooth_roll: CheckBox = %SmoothRoll
@onready var wheels_path: CheckBox = %WheelsPath
@onready var hud_style: OptionButton = %HudStyle
@onready var hud_bloom: HSlider = %HudBloom
@onready var resolution: OptionButton = %Resolution
@onready var fullscreen: CheckBox = %Fullscreen
@onready var vsync: OptionButton = %VSync   # Off / On / Adaptive (Main.VSYNC_MODES)
@onready var fps_limit: HSlider = %FpsLimit
@onready var menu_fps_limit: HSlider = %MenuFpsLimit
@onready var show_fps: CheckBox = %ShowFps
@onready var tail_gain: HSlider = %TailGain
@onready var tail_length: OptionButton = %TailLength
@onready var bloom_mode: OptionButton = %BloomMode
@onready var msaa: OptionButton = %Msaa
@onready var wheel_detail: OptionButton = %WheelDetail
@onready var car_lod: OptionButton = %CarLod
@onready var car_shadows: OptionButton = %CarShadows
@onready var projected_max: HSlider = %ProjectedMax   # Projected shadows (max): cars with it at most, 1 .. 8
@onready var shadow_res: OptionButton = %ShadowRes
@onready var shadow_res_rivals: OptionButton = %ShadowResRivals
@onready var car_refl: HSlider = %CarRefl         # Car reflections: 0 none .. 8 cars with their own
@onready var refl_rate: OptionButton = %ReflRate
@onready var refl_size: OptionButton = %ReflSize
@onready var rival_refl_size: OptionButton = %RivalReflSize
@onready var rival_refl_rate: OptionButton = %RivalReflRate
@onready var headlights: HSlider = %Headlights      # Headlights: the cars lighting the road, 0 .. 8


static func make() -> OptionsMenu:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	(%Keys as KeysBar).set_keys(KEYS)
	for n in ["TabGame", "TabVideo", "TabFixes", "TabAudio", "TabMusic", "TabInput", "TabWheel", "TabBenchmark",
			"TabCheat", "TabBack"]:
		tab_buttons.append(get_node("%" + n))
	# out of debug mode (Settings.debug) no Fixes: its button left out, the ones under it moved up into its place
	if not Settings.debug:
		var fb := tab_buttons[FIXES_TAB]
		var step := tab_buttons[FIXES_TAB + 1].position.y - fb.position.y
		fb.visible = false
		for i in range(FIXES_TAB + 1, tab_buttons.size()):
			tab_buttons[i].position.y -= step
	var shown := _shown_tabs()
	for i in tab_buttons.size():
		var tb := tab_buttons[i]
		if not tb.visible:
			continue
		var j := shown.find(i)
		# (the mouse over a tab does not open it: a click does)
		if i < tabs.get_tab_count():
			tb.focus_entered.connect(_on_tab_focus.bind(i))
			tb.pressed.connect(func():
				_open_tab(i)
				MenuFont.focus(_page_first(i)))
		else:
			tb.pressed.connect(close_requested.emit)
		tb.focus_neighbor_top = tab_buttons[shown[posmod(j - 1, shown.size())]].get_path()
		tb.focus_neighbor_bottom = tab_buttons[shown[(j + 1) % shown.size()]].get_path()
		tb.focus_neighbor_left = tb.get_path()
	(%Glow as GlowLayer).cream_width = GlowLayer.THIN_CREAM
	(%Glow as GlowLayer).draw_fn = func(g: GlowLayer):
		var panel := %Panel as Control
		g.outline(Rect2(panel.position - FRAME_MARGIN, panel.size + FRAME_MARGIN * 2.0), false, 0.2)
		if overlay:
			return
		for i in tab_buttons.size():
			var tb := tab_buttons[i]
			if not tb.visible:
				continue
			var on := tb.has_focus() if i == tab_buttons.size() - 1 else i == tabs.current_tab
			g.outline(Rect2(tb.position, tb.size), on, i * 0.37)
	get_viewport().gui_focus_changed.connect(func(c: Control): _focus = c)
	# Game
	_on_option(view, "race/view")
	_on_check(mirror, "race/mirror")
	_on_check(rumble, "race/vibration", func(on: bool):
		PadRumble.enabled = on
		PadRumble.stop())
	_on_check(smooth_roll, "fixes/cam_roll_smooth", func(on: bool): R4Camera.smooth_roll = on)
	_on_check(wheels_path, "fixes/wheels_follow_path", func(on: bool): CarView.wheels_follow_path = on)
	_on_option(hud_style, "race/hud", func(id: int): return Settings.HUD_STYLES[id],
			func(v: String): RaceHud.style = v)
	_on_slider(hud_bloom, "race/hud_bloom", func(v: float): HudBloom.strength = v / 100.0)
	for k in 4:   # (a 2 x 2 grid)
		var nb: Button = get_node("%%Name%d" % (k + 1))
		nb.pressed.connect(name_requested.emit.bind(k))
		name_buttons.append(nb)
	# Audio
	for s: HSlider in (%AudioPage as Node).find_children("*", "HSlider", true, false):
		if s.has_meta("bus"):
			var bus := StringName(s.get_meta("bus"))
			volumes[bus] = s
			s.value_changed.connect(func(v: float):
				AudioBuses.set_volume(bus, v / 100.0)
				_pct(s)
				Settings.save())
	for c: CheckBox in (%AudioPage as Node).find_children("*", "CheckBox", true, false):
		if c.has_meta("announcer"):
			var kind := String(c.get_meta("announcer"))
			calls[kind] = c
			_on_check(c, "audio/announcer_%s" % kind, func(on: bool): Announcer.off[kind] = not on)
	# Music: the main menu's songs (MusicTab); Input: each player's input and dead zones (InputTab); Wheel: the steering
	# wheel (WheelTab)
	music_tab = MusicTab.make()
	music_tab.setting_changed.connect(func(k: String): changed.emit(k))
	%MusicPage.add_child(music_tab)
	input_tab = InputTab.make()
	input_tab.changed.connect(Settings.save_soon)
	%InputPage.add_child(input_tab)
	wheel_tab = WheelTab.make()
	wheel_tab.changed.connect(Settings.save_soon)
	%WheelPage.add_child(wheel_tab)
	# Cheat: locked by its password (CheatTab)
	cheat_tab = CheatTab.make()
	%CheatPage.add_child(cheat_tab)
	# Video
	_on_option(resolution, "video/resolution", func(id: int): return Vector2i(id / 10000, id % 10000))
	_on_check(fullscreen, "video/fullscreen")
	_on_option(vsync, "video/vsync")
	_on_slider(fps_limit, "video/fps_limit", func(_v): pass)
	_on_slider(menu_fps_limit, "video/menu_fps_limit", func(_v): pass)
	_on_check(show_fps, "video/show_fps")
	_on_slider(tail_gain, "video/tail_trails", func(v: float): CarLights.tail_gain = v / 100.0)
	_on_option(tail_length, "video/tail_trail_frames", Callable(), func(v: int): CarLights.tail_len = v)
	_on_option(bloom_mode, "video/hud_bloom_baked", func(id: int): return id == 0, func(v: bool): HudBloom.baked = v)
	_on_option(msaa, "video/msaa")
	_on_option(wheel_detail, "video/wheel_detail", Callable(), func(v: int): CarView.wheels_detail = v)
	_on_option(car_lod, "video/car_lod", Callable(), func(v: int): CarView.set_lod_setting(v))
	_on_option(car_shadows, "video/car_shadows", Callable(), func(v: int): CarView.shadow_style = v)
	_on_slider(projected_max, "video/projected_max", func(v: float): CarView.projected_count = int(v))
	_on_option(shadow_res, "video/shadow_resolution", Callable(), func(v: int): CarView.shadow_res = v)
	_on_option(shadow_res_rivals, "video/shadow_resolution_rivals", Callable(), func(v: int): CarView.shadow_res_rivals = v)
	_build_fixes()
	_on_slider(car_refl, "video/car_reflections", func(v: float):
		CarPicker.reflections_off = int(v) == 0
		RivalCubes.count = maxi(int(v) - 1, 0)
		_refl_enabled.call_deferred())
	_on_option(refl_rate, "race/reflections_rate")
	_on_option(refl_size, "video/reflection_size", Callable(), func(v: int): CarReflections.size = v)
	_on_option(rival_refl_size, "video/rival_reflection_size", Callable(), func(v: int): RivalCubes.size = v)
	_on_option(rival_refl_rate, "video/rival_reflection_rate", Callable(), func(v: int): RivalCubes.rate = float(v))
	_on_slider(headlights, "video/headlights", func(v: float): Race.set_headlights(int(v)))
	# Benchmark: its scenes (BenchmarkRace.SCENES), Run
	var bs := %BenchScene as OptionButton
	for k in BenchmarkRace.SCENES.size():
		bs.add_item(BenchmarkRace.SCENES[k]["name"], k)
	(%BenchRun as Button).pressed.connect(func(): benchmark_requested.emit(bs.get_selected_id()))
	refresh_benchmarks()
	# the mouse wheel scrolls the page, never a slider's value (the tabs' sliders too, and those made later)
	for s: Node in find_children("*", "Slider", true, false):
		(s as Slider).scrollable = false
	get_tree().node_added.connect(func(n: Node):
		if n is Slider and is_ancestor_of(n):
			(n as Slider).scrollable = false)


## The controls shown from Settings (and the classes it applies to: the volumes, the players' names).
func refresh() -> void:
	refresh_fixes()
	_select(view, Settings.get_value("race/view"))
	mirror.set_pressed_no_signal(Settings.get_value("race/mirror"))
	rumble.set_pressed_no_signal(Settings.get_value("race/vibration"))
	smooth_roll.set_pressed_no_signal(Settings.get_value("fixes/cam_roll_smooth"))
	wheels_path.set_pressed_no_signal(Settings.get_value("fixes/wheels_follow_path"))
	_select(hud_style, maxi(Settings.HUD_STYLES.find(Settings.get_value("race/hud")), 0))
	_slider_set(hud_bloom, Settings.get_value("race/hud_bloom"))
	for k: String in calls:
		(calls[k] as CheckBox).set_pressed_no_signal(Settings.get_value("audio/announcer_%s" % k))
	for b in volumes:
		_slider_set(volumes[b], AudioBuses.volumes[b] * 100.0)
	var r: Vector2i = Settings.get_value("video/resolution")
	_select(resolution, r.x * 10000 + r.y)
	fullscreen.set_pressed_no_signal(Settings.get_value("video/fullscreen"))
	_select(vsync, Settings.vsync_mode(), 0)
	_slider_set(fps_limit, Settings.get_value("video/fps_limit"))
	_slider_set(menu_fps_limit, Settings.get_value("video/menu_fps_limit"))
	show_fps.set_pressed_no_signal(Settings.get_value("video/show_fps"))
	_slider_set(tail_gain, Settings.get_value("video/tail_trails"))
	_select(tail_length, CarLights.tail_len)
	_select(bloom_mode, 0 if Settings.get_value("video/hud_bloom_baked") else 1)
	_select(msaa, Settings.get_value("video/msaa"), 2)
	_select(wheel_detail, Settings.get_value("video/wheel_detail"))
	_select(car_lod, Settings.get_value("video/car_lod"), CarView.LOD_DEFAULT)
	_select(car_shadows, Settings.get_value("video/car_shadows"), 0)
	_slider_set(projected_max, clampi(int(Settings.get_value("video/projected_max")), 1, CarView.PROJECTED_MAX))
	_select(shadow_res, Settings.get_value("video/shadow_resolution"), 128)
	_select(shadow_res_rivals, Settings.get_value("video/shadow_resolution_rivals"), 128)
	_slider_set(car_refl, Settings.car_reflections())
	_select(refl_rate, Settings.get_value("race/reflections_rate"), 30)
	_select(refl_size, Settings.get_value("video/reflection_size"), 128)
	_select(rival_refl_size, Settings.get_value("video/rival_reflection_size"), 128)
	_select(rival_refl_rate, Settings.get_value("video/rival_reflection_rate"), 30)
	_slider_set(headlights, clampi(int(Settings.get_value("video/headlights")), 0, Race.LAMPS))
	_refl_enabled()
	refresh_names()
	if music_tab:
		music_tab.refresh()
	if input_tab:
		input_tab.refresh()
	if wheel_tab:
		wheel_tab.refresh()


## The cube maps' settings: nothing to refresh without reflections (style None), nor a rivals' rate without their cubes.
func _refl_enabled() -> void:
	var psx := int(car_refl.value) == 0   # (no reflection)
	refl_rate.disabled = psx
	refl_size.disabled = psx
	rival_refl_size.disabled = int(car_refl.value) <= 1
	rival_refl_rate.disabled = int(car_refl.value) <= 1


func refresh_names() -> void:
	for k in name_buttons.size():
		name_buttons[k].text = "Player %d name: %s   (change…)" % [k + 1, PlayerInputs.player_name(k)]


## Whether `r` is one of the resolutions offered.
func has_resolution(r: Vector2i) -> bool:
	return resolution.get_item_index(r.x * 10000 + r.y) >= 0


## Shown over the main menu (opaque) or the race's pause (`over_race`: the race faintly through), the focus on the
## open tab's button.
## F10 in a race (Main): the Fixes page alone, floating on the right over the race, which goes on (not in the game).
## No tab column, title, key bar nor dimmed screen; the page takes no focus (the pad and the keyboard keep driving),
## the mouse sets it; F10 or Escape closes it (close_overlay).
var overlay := false
const FOG_OFF := 75   # the fog slider's first step: Off
const OVERLAY_RECT := Rect2(800, 40, 450, 430)   # (above the tachometer: the page scrolls)
const FIXES_TAB := 2                              # (Game, Video, Fixes, ...)
var _panel_rect := Rect2()
var _overlay_bg: ColorRect


func open_overlay() -> void:
	if visible:
		return
	overlay = true
	var panel := %Panel as Control
	_panel_rect = Rect2(panel.position, panel.size)
	# against the right edge of the screen shown (its width: 1280 or more, stretch "expand"), its frame inside it
	var rect := Rect2(Vector2(get_viewport().get_visible_rect().size.x - OVERLAY_RECT.size.x - FRAME_MARGIN.x - 6.0,
			OVERLAY_RECT.position.y), OVERLAY_RECT.size)
	panel.position = rect.position
	panel.size = rect.size
	# (its contents may want it wider than asked: placed from the size it took)
	panel.position.x = get_viewport().get_visible_rect().size.x - panel.size.x - FRAME_MARGIN.x - 6.0
	rect = Rect2(panel.position, panel.size)
	if _overlay_bg == null:
		_overlay_bg = ColorRect.new()
		_overlay_bg.color = Color(0, 0, 0, 0.6)
		_overlay_bg.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_overlay_bg)
		move_child(_overlay_bg, panel.get_index())
	_overlay_bg.position = rect.position - FRAME_MARGIN
	_overlay_bg.size = rect.size + FRAME_MARGIN * 2.0
	_overlay_bg.visible = true
	for n: Control in [dim, $Title as Control, %Keys as Control] + tab_buttons:
		n.visible = false
	_open_tab(FIXES_TAB)
	refresh_fixes()
	visible = true


func close_overlay() -> void:
	if not overlay:
		return
	overlay = false
	visible = false
	var panel := %Panel as Control
	panel.position = _panel_rect.position
	panel.size = _panel_rect.size
	_overlay_bg.visible = false
	for n: Control in [dim, $Title as Control, %Keys as Control]:
		n.visible = true
	for i in tab_buttons.size():
		tab_buttons[i].visible = i != FIXES_TAB or Settings.debug
	var f := get_viewport().gui_get_focus_owner()
	if f and is_ancestor_of(f):
		f.release_focus()


func open(over_race: bool) -> void:
	visible = true
	(%BenchRun as Button).disabled = over_race   # (not from a race's pause)
	dim.color.a = 0.95 if over_race else 1.0
	MenuFont.focus(tab_buttons[tabs.current_tab])


## Benchmark: the last run's result (BenchmarkRace.stats_text), its page open.
func show_benchmark(text: String) -> void:
	(%BenchResult as Label).text = text
	refresh_benchmarks()
	_open_tab(tabs.get_tab_idx_from_control(tabs.get_node("Benchmark")))   # (by its page: Cheat comes after it)
	MenuFont.focus(%BenchRun as Button)


## Benchmark's history (BenchmarkRace.load_history), the newest first: date, scene (its course), average fps, 1 % and
## 0.1 % lows, the 3D render's size; a row's full result (its settings, GPU...) in its tooltip; the last one shown
## under LAST RUN if none this session.
func refresh_benchmarks() -> void:
	var grid := %BenchHistory as GridContainer
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	var h := BenchmarkRace.load_history()
	var head := ["Date", "Scene", "Average", "1 % low", "0.1 % low", "3D render"]
	if h.is_empty():
		head = ["No run yet.", "", "", "", "", ""]
	for t in head:
		var l := Label.new()
		l.text = t
		l.add_theme_color_override("font_color", Color(1, 0.94, 0.74, 0.8))
		grid.add_child(l)
	for i in range(h.size() - 1, -1, -1):
		var st: Dictionary = h[i]
		var tip := BenchmarkRace.stats_text(st)
		for t in [str(st.get("date", "")).replace("T", " ").left(16), str(st.get("scene", "")).get_slice(":", 0),
				"%.1f fps" % float(st.get("avg_fps", 0.0)), "%.1f fps" % float(st.get("low1_fps", 0.0)),
				"%.1f fps" % float(st.get("low01_fps", 0.0)), str(st.get("resolution", ""))]:
			var l := Label.new()
			l.text = t
			l.tooltip_text = tip
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			grid.add_child(l)
	var last := %BenchResult as Label
	if last.text == "No run yet." and not h.is_empty():
		last.text = BenchmarkRace.stats_text(h[h.size() - 1])


## The right stick scrolls the open page (the pad's d-pad / left stick move the focus, the page following it).
func _process(delta: float) -> void:
	if not visible:
		return
	var v := PadInput.solo_axis(JOY_AXIS_RIGHT_Y)
	if absf(v) > PadInput.menu_deadzone:
		var page := tabs.get_current_tab_control() as ScrollContainer
		page.scroll_vertical += int(signf(v) * ceilf(absf(v) * SCROLL_SPEED * delta))


## L1 / R1: the tab (not Q / E while a text is typed). A shortcut being chosen takes the next key first.
func _input(ev: InputEvent) -> void:
	if _binding != "" and visible:
		_bind_key(ev)
		return
	if overlay or not visible or not (ev.is_action_pressed("r4_team_prev") or ev.is_action_pressed("r4_team_next")):
		return
	if ev is InputEventKey and get_viewport().gui_get_focus_owner() is LineEdit:
		return   # (a text typed: Q / E are letters there, A on an AZERTY keyboard; the Cheat's password)
	var shown := _shown_tabs()
	shown.resize(shown.size() - 1)   # (Back)
	var i: int = shown[posmod(shown.find(tabs.current_tab) + (-1 if ev.is_action_pressed("r4_team_prev") else 1),
			shown.size())]
	tabs.current_tab = i
	MenuFont.focus(tab_buttons[i])
	if sound:
		sound.play_sound(UiSound.CURSOR)
	get_viewport().set_input_as_handled()


## B on a page: back to its tab's button; on the tabs: closed.
func _unhandled_input(ev: InputEvent) -> void:
	if not visible or not ev.is_action_pressed("ui_cancel"):
		return
	if overlay:
		close_overlay()
		get_viewport().set_input_as_handled()
		return
	var f := get_viewport().gui_get_focus_owner()
	if f and tabs.is_ancestor_of(f):
		MenuFont.focus(tab_buttons[tabs.current_tab])
	else:
		close_requested.emit()
	get_viewport().set_input_as_handled()


## A tab's button focused (the pad up / down the column, a click) opens its page; come back from a page (left), the
## focus goes to the open tab's button instead.
func _on_tab_focus(i: int) -> void:
	var from := _focus
	if i != tabs.current_tab and from != null and tabs.is_ancestor_of(from):
		MenuFont.focus.call_deferred(tab_buttons[tabs.current_tab])
		return
	_open_tab(i)


## The tab buttons shown (Fixes in debug mode only), Back last.
func _shown_tabs() -> Array[int]:
	var out: Array[int] = []
	for i in tab_buttons.size():
		if i != FIXES_TAB or Settings.debug:
			out.append(i)
	return out


func _open_tab(i: int) -> void:
	tabs.current_tab = i
	for k in tabs.get_tab_count():
		var first := _page_first(k)
		tab_buttons[k].focus_neighbor_right = first.get_path() if k == i and first else NodePath()


## The first control of tab i's page that takes the focus (null: none).
func _page_first(i: int) -> Control:
	var page := tabs.get_child(i) as Control
	for c in page.find_children("*", "Control", true, false):
		var cc := c as Control
		if cc.focus_mode == Control.FOCUS_ALL and cc.is_visible_in_tree():
			return cc
	return null


## Fixes: a row a fix of RenderFixes.FIXES (its heading first when it has one): its check box, its shortcut's button
## (pressed: the next key pressed is its shortcut; Escape keeps the one it had, Delete / Backspace none).
func _build_fixes() -> void:
	var page := %FixesPage as VBoxContainer
	var note := Label.new()
	note.text = "Each fix on or off at any time with its key (the race too); a key's button, then the new key (Delete: none)."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Color(1, 0.94, 0.74, 0.8))
	page.add_child(note)
	for f: Dictionary in RenderFixes.FIXES:
		var id: String = f["id"]
		if f["head"] != "":
			page.add_child(HSeparator.new())
			var h := Label.new()
			h.text = f["head"]
			h.add_theme_font_size_override("font_size", 15)
			h.add_theme_color_override("font_color", Color(1, 0.94, 0.74, 1))
			page.add_child(h)
		var row := HBoxContainer.new()
		var c := CheckBox.new()
		c.text = f["text"]
		c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.custom_minimum_size.x = 200
		_on_check(c, f["key"], func(on: bool): RenderFixes.apply(id, on))
		var b := Button.new()
		b.custom_minimum_size = Vector2(120, 0)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func():
			_binding = id
			b.text = "Press a key...")
		row.add_child(c)
		row.add_child(b)
		page.add_child(row)
		fix_boxes[id] = c
		fix_keys[id] = b
	# the course's textures shift: two sliders, -50 % .. 150 % of a texel across and up and down (Settings.tex_uv;
	# the cars' and their lights' are each model's, set in the DEBUG preview: CarView.tex_shift)
	page.add_child(HSeparator.new())
	var th := Label.new()
	th.text = "COURSE TEXTURES SHIFT"
	th.add_theme_font_size_override("font_size", 15)
	th.add_theme_color_override("font_color", Color(1, 0.94, 0.74, 1))
	page.add_child(th)
	for axis: Array in [["Across", "x"], ["Up and down", "y"]]:
		var key := "fixes/course_uv_%s" % axis[1]
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = axis[0]
		l.custom_minimum_size.x = 200
		var sl := HSlider.new()
		sl.min_value = -50
		sl.max_value = 150
		sl.step = 1
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var v := Label.new()
		v.custom_minimum_size.x = 60
		row.add_child(l)
		row.add_child(sl)
		row.add_child(v)
		page.add_child(row)
		uv_sliders[key] = sl
		_on_slider(sl, key, func(_v): _apply_tex_uv("course"))
	# the soft / projected car shadows' opacity (OPTIONS > Video, Car shadows): 0 .. 100 %, at once
	page.add_child(HSeparator.new())
	var sh := Label.new()
	sh.text = "CAR SHADOWS (SOFT, PROJECTED)"
	sh.add_theme_font_size_override("font_size", 15)
	sh.add_theme_color_override("font_color", Color(1, 0.94, 0.74, 1))
	page.add_child(sh)
	var srow := HBoxContainer.new()
	var sl_label := Label.new()
	sl_label.text = "Shadow opacity"
	sl_label.custom_minimum_size.x = 200
	shadow_opacity = HSlider.new()
	shadow_opacity.min_value = 0
	shadow_opacity.max_value = 100
	shadow_opacity.step = 1
	shadow_opacity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shadow_opacity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sv := Label.new()
	sv.custom_minimum_size.x = 60
	srow.add_child(sl_label)
	srow.add_child(shadow_opacity)
	srow.add_child(sv)
	page.add_child(srow)
	_on_slider(shadow_opacity, "fixes/shadow_opacity", func(v: float):
		RenderingServer.global_shader_parameter_set("r4_shadow_opacity", v / 100.0))
	# the scenery's draw distance and the fog's, metres (500 .. 1000, steps of 25), at once
	page.add_child(HSeparator.new())
	var dh := Label.new()
	dh.text = "DISTANCES"
	dh.add_theme_font_size_override("font_size", 15)
	dh.add_theme_color_override("font_color", Color(1, 0.94, 0.74, 1))
	page.add_child(dh)
	draw_slider = _metres_row(page, "Scenery draw distance")
	_on_slider(draw_slider, "fixes/draw_distance_m", func(v: float):
		Race.draw_scale = v / Race.DRAW_GAME_M
		for r in get_tree().root.find_children("*", "Node3D", true, false):
			if r is Race:
				(r as Race).apply_draw_distance())
	# (its first step, 75, "Off": no fog, stored as is, Settings.fog_distance_m 0)
	fog_slider = _metres_row(page, "Fog distance", FOG_OFF)
	_on_slider(fog_slider, "fixes/fog_distance_m", func(v: float):
		RenderingServer.global_shader_parameter_set("r4_fog_scale", 0.0 if v < 100.0 else v / 500.0))
	# performance: the rivals' lights out of view
	page.add_child(HSeparator.new())
	var ph := Label.new()
	ph.text = "PERFORMANCE"
	ph.add_theme_font_size_override("font_size", 15)
	ph.add_theme_color_override("font_color", Color(1, 0.94, 0.74, 1))
	page.add_child(ph)
	lighter_rival = CheckBox.new()
	lighter_rival.text = "Lighter rival lights (the trails and flares of a rival out of view not computed)"
	# (wrapped: unwrapped, the page took the line's width and the F10 overlay ran off the screen)
	lighter_rival.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lighter_rival.custom_minimum_size.x = 200
	page.add_child(lighter_rival)
	_on_check(lighter_rival, "fixes/lighter_rival_lights", func(on: bool): Race.lighter_rival_lights = on)
	refresh_fixes()


## A texture shift from its two sliders (called before the value is stored): `part` course.
func _apply_tex_uv(part: String) -> void:
	Settings.apply_tex_uv(part, Vector2((uv_sliders["fixes/%s_uv_x" % part] as HSlider).value,
			(uv_sliders["fixes/%s_uv_y" % part] as HSlider).value) / 100.0)


## A fix's shortcut being chosen (Main leaves the keys to it meanwhile).
func binding() -> bool:
	return _binding != ""


## The fixes' boxes and keys shown from Settings (Main: after a shortcut).
func refresh_fixes() -> void:
	for k: String in uv_sliders:
		_slider_set(uv_sliders[k], float(Settings.get_value(k)))
	if shadow_opacity:
		_slider_set(shadow_opacity, float(Settings.get_value("fixes/shadow_opacity")))
	if lighter_rival:
		lighter_rival.set_pressed_no_signal(Settings.get_value("fixes/lighter_rival_lights"))
	if draw_slider:
		_slider_set(draw_slider, Settings.draw_distance_m())
		_slider_set(fog_slider, maxf(Settings.fog_distance_m(), FOG_OFF))
	for f: Dictionary in RenderFixes.FIXES:
		var id: String = f["id"]
		if fix_boxes.has(id):
			(fix_boxes[id] as CheckBox).set_pressed_no_signal(Settings.get_value(f["key"]))
			(fix_keys[id] as Button).text = RenderFixes.key_name(Settings.get_value(RenderFixes.key_setting(id)))


## A shortcut being chosen (_binding): a key (not a modifier alone) sets it, Escape keeps the old one, Delete /
## Backspace clears it; a key another fix had is taken from it. Any other event is swallowed meanwhile.
func _bind_key(ev: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
		return
	var id := _binding
	_binding = ""
	if k.keycode != KEY_ESCAPE:
		var code := 0 if k.keycode in [KEY_DELETE, KEY_BACKSPACE] else k.get_physical_keycode_with_modifiers()
		for f: Dictionary in RenderFixes.FIXES:
			if code != 0 and f["id"] != id and int(Settings.get_value(RenderFixes.key_setting(f["id"]))) == code:
				Settings.set_value(RenderFixes.key_setting(f["id"]), 0)
		Settings.set_value(RenderFixes.key_setting(id), code)
		Settings.save()
	refresh_fixes()
	MenuFont.focus(fix_keys[id])


## `key` set to `value`, `apply(value)` first (the class that reads it), written and announced.
func _store(key: String, value: Variant, apply := Callable()) -> void:
	if apply.is_valid():
		apply.call(value)
	Settings.set_value(key, value)
	Settings.save_soon()   # (a slider dragged: one write a frame, not one a step)
	if key.begins_with("video/") and key in ["video/resolution", "video/fullscreen", "video/vsync", "video/fps_limit",
			"video/menu_fps_limit", "video/msaa"]:
		video_changed.emit()
	changed.emit(key)


func _on_check(c: CheckBox, key: String, apply := Callable()) -> void:
	c.toggled.connect(func(on: bool): _store(key, on, apply))


## A list: the chosen item's id (or `value(id)`) as the key's value.
func _on_option(o: OptionButton, key: String, value := Callable(), apply := Callable()) -> void:
	o.item_selected.connect(func(i: int):
		var id := o.get_item_id(i)
		_store(key, value.call(id) if value.is_valid() else id, apply))


## A slider, its value written after it (the row's third control): a percent, or the FPS limits' frames per second
## (0: none).
func _on_slider(s: HSlider, key: String, apply: Callable) -> void:
	s.value_changed.connect(func(v: float):
		_pct(s)
		_store(key, int(v), func(_x): apply.call(v)))


## A row of the Fixes page: `title`, a slider of `from` .. 1000 m in steps of 25, its value.
func _metres_row(page: Control, title: String, from := 500) -> HSlider:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 200
	var sl := HSlider.new()
	sl.min_value = from
	sl.max_value = 1000
	sl.step = 25
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := Label.new()
	v.custom_minimum_size.x = 60
	row.add_child(l)
	row.add_child(sl)
	row.add_child(v)
	page.add_child(row)
	return sl


func _pct(s: HSlider) -> void:
	var t := "%d %%" % int(s.value)
	if s == fps_limit or s == menu_fps_limit:
		t = "None" if s.value == 0 else "%d fps" % int(s.value)
	elif s == car_refl or s == headlights or s == projected_max:
		t = "Off" if s.value == 0 else ("1 car" if s.value == 1 else "%d cars" % int(s.value))
	elif s == fog_slider and s.value < 100:
		t = "Off"
	elif s == draw_slider or s == fog_slider:
		t = "%d m" % int(s.value)
	(s.get_parent().get_child(2) as Label).text = t


func _slider_set(s: HSlider, v: float) -> void:
	s.set_value_no_signal(v)
	_pct(s)


## The item of id `id` chosen (none such: `fallback`'s, else the first).
func _select(o: OptionButton, id: int, fallback := -1) -> void:
	var i := o.get_item_index(id)
	if i < 0:
		i = maxi(o.get_item_index(fallback), 0)
	o.select(i)
