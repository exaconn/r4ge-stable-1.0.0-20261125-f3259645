## The game's settings, autoload `Settings`: OPTIONS (Game, Video, Audio, Input, Wheel), the players' names and their
## inputs, kept in user://settings.cfg (a ConfigFile: sections video, race, audio, players, input, wheel). Each value
## is read by its "section/key" (get_value; its default in DEFAULTS when the file has none), changed with set_value
## and written with save. apply puts the values where the game reads them (the classes' statics: HudBloom,
## CarLights, PadRumble, RaceHud, Announcer, AudioBuses, PadInput, PlayerInputs, WheelInput); save takes back the
## values the Input and Wheel pages change on those statics themselves. Not in the game.
extends Node

const PATH := "user://settings.cfg"
const HUD_STYLES := ["modern", "classic", "digital"]   # (the options' list, in this order; "template" not offered)
const TAIL_LENGTHS := [3, 4, 5, 6]
## Every setting with its default; audio/announcer_<kind> (true) and audio/volume_<bus> (1.0) are per kind / bus,
## the fixes' (on or off, their shortcut keys) in RenderFixes.defaults.
const DEFAULTS := {
	"cars/stickers": {},          # CarView.stickers: entry -> a decal per slot (Time Attack, Ⓧ)
	"video/resolution": Vector2i(1280, 720),
	"video/fullscreen": false,
	"video/vsync": 0,             # OPTIONS > Video "Vertical sync": 0 off, 1 on, 3 adaptive (Main.VSYNC_MODES; 2, mailbox, no more)
	"video/fps_limit": 480,
	"video/menu_fps_limit": 240,
	"video/tail_trails": 100,
	"fixes/cam_roll_smooth": true,       # OPTIONS > Game "Smooth chase camera roll" (R4Camera.smooth_roll)
	"fixes/wheels_follow_path": true,   # OPTIONS > Game "Front wheels follow the car's path" (CarView.wheels_follow_path)
	"fixes/course_uv_x": 100,     # OPTIONS > Fixes, "Course textures shift" (scenery, sky, sprites), % of a texel
	# (-50 .. 150); the cars' and their lights' are each model's (CarView.tex_shift)
	"fixes/course_uv_y": 100,
	"fixes/shadow_opacity": 70,   # OPTIONS > Fixes, "Shadow opacity" of the soft / projected car shadows, % (0 .. 100)
	"video/tail_trail_frames": 4,
	"video/hud_bloom_baked": true,
	"video/msaa": 0,
	"video/wheel_detail": 0,
	"video/car_shadows": 2,       # CarView.shadow_style: 0 the game's, 1 soft, 2 projected
	"video/shadow_resolution": 512,  # CarView.shadow_res: the shadow masks' texels across (128, 256, 512)
	"video/shadow_resolution_rivals": 256,  # CarView.shadow_res_rivals: the rivals' (128, 256, 512)
	"video/projected_max": CarView.PROJECTED_DEFAULT,     # OPTIONS > Video "Projected shadows (max)": cars with it at most (CarView.projected_count)
	"fixes/draw_distance_m": 750,  # OPTIONS > Fixes, "Scenery draw distance", metres (500 .. 1000; the game: 287)
	"fixes/fog_distance_m": 1000,  # OPTIONS > Fixes, "Fog distance": where the fog is whole, metres (100 .. 1000; the game: 500)
	"fixes/lighter_rival_lights": true,  # OPTIONS > Fixes, "Lighter rival lights" (Race.lighter_rival_lights)
	"video/car_lod": 100,         # CarView.set_lod_setting: 75 low, 100 normal, 150 high (CarView.LOD_PRESETS: 125 / 250 / 500 m)
	"video/reflection_size": 256,
	"video/car_reflections": 4,    # OPTIONS > Video, "Car reflections": 0 none, n the player's and n - 1 rivals' own (RivalCubes)
	"video/rival_reflection_size": 128,   # OPTIONS > Video "Reflection quality (rivals)" (RivalCubes.size): 64 .. 512
	"video/rival_reflection_rate": 30,    # OPTIONS > Video "Reflection rate (rivals)" (RivalCubes.rate): 15, 30, 60
	"video/headlights": 6,         # OPTIONS > Video, "Headlights": the cars whose headlights light the road (0 none .. 8)
	"video/show_fps": false,
	"race/mirror": true,
	"race/vibration": true,
	"race/reflections_rate": 60,
	"race/view": 0,
	"race/hood_up": R4Camera.HOOD_UP,
	"race/hood_fwd": R4Camera.HOOD_FWD,
	"race/hud": "classic",
	"race/hud_bloom": 40,
	"music/menu_shuffle": true,
	"music/menu_off": [],
	"music/menu_order": [],
	"music/race_shuffle": false,
	"music/race_off": [],
	"music/race_order": [],
	"players/name_1": "",
	"players/name_2": "",
	"players/name_3": "",
	"players/name_4": "",
	"input/steer_deadzone": PadInput.DEADZONE,
	"input/steer_deadzone2": PadInput.DEADZONE,
	"input/steer_deadzone3": PadInput.DEADZONE,
	"input/steer_deadzone4": PadInput.DEADZONE,
	"input/trigger_curve": [1.0, 1.0],
	"input/trigger_curve2": [1.0, 1.0],
	"input/trigger_curve3": [1.0, 1.0],
	"input/trigger_curve4": [1.0, 1.0],
	"input/trigger_range": [1.0, 1.0],
	"input/trigger_range2": [1.0, 1.0],
	"input/trigger_range3": [1.0, 1.0],
	"input/trigger_range4": [1.0, 1.0],
	"input/pad_layouts": ["classic", "classic", "classic", "classic"],
	"input/stick_negcon": [false, false, false, false],
	"input/players": ["none", "none", "none", "none"],
	"input/menu_deadzone": PadInput.MENU_DEADZONE,
}

var loaded := false                  # the file was read (none yet: every value its default)
## Debug mode (not in the game): the DEBUG menu (Shift+F5), OPTIONS > Fixes, its shortcut keys and F10 over a race,
## the cars' textures shifts of the DEBUG preview. On in a debug build (the editor, a debug export) or with
## --r4-debug (or -- --debug); otherwise the settings of LOCKED are their defaults, whatever the file holds.
## -- --no-debug: off even so (a release export as seen from the editor: tests/debug_mode_test.gd).
var debug := (OS.is_debug_build() or OS.get_cmdline_args().has("--r4-debug") or OS.get_cmdline_user_args().has("--debug")
		or OS.get_cmdline_user_args().has("--r4-debug")) and not OS.get_cmdline_user_args().has("--no-debug")
## OPTIONS > Fixes' settings but its fixes' own (RenderFixes.FIXES' keys): their defaults out of debug mode.
const LOCKED := ["fixes/course_uv_x", "fixes/course_uv_y", "fixes/shadow_opacity", "fixes/draw_distance_m",
		"fixes/fog_distance_m", "fixes/lighter_rival_lights"]
var _cfg := ConfigFile.new()
const SafeConfig := preload("res://scripts/safe_config.gd")   # (a damaged file copied aside, the saves atomic)


## The file read again (Main, as it starts): `loaded` whether there was one.
func load_file() -> void:
	_cfg = ConfigFile.new()
	loaded = SafeConfig.load_into(_cfg, PATH) == OK
	# a car model's textures shifts set as its reference ones (CarView.TEX_SHIFTS): nothing of the player's
	if _cfg.has_section("tex_models"):
		for m: String in _cfg.get_section_keys("tex_models"):
			if _cfg.get_value("tex_models", m) == CarView.TEX_SHIFTS.get(m, CarView.TEX_SHIFT_DEFAULT):
				_cfg.erase_section_key("tex_models", m)
	# the former "One frame in flight"
	for k in ["video/frame_queue_1", "fixes/frame_queue_1"]:
		erase_value(k)
	_clear_frame_queue()


func get_value(key: String) -> Variant:
	var d: Variant = DEFAULTS.get(key)
	if not debug and locked(key):
		return d if d != null else (RenderFixes.defaults().get(key) if not key.begins_with("tex_models/") else [])
	if d == null:
		if key.begins_with("audio/announcer_"):
			d = true
		elif key.begins_with("audio/volume_"):
			d = 1.0
		elif key.begins_with("hood_cars/") or key.begins_with("hood_models/") or key.begins_with("tex_models/"):
			d = []
		else:
			d = RenderFixes.defaults().get(key)
	return _cfg.get_value(key.get_slice("/", 0), key.get_slice("/", 1), d)


## A setting of OPTIONS > Fixes (or a car model's textures shift, the DEBUG preview's): only debug mode changes it.
func locked(key: String) -> bool:
	if key in LOCKED or key.begins_with("tex_models/"):
		return true
	for f: Dictionary in RenderFixes.FIXES:
		if f["key"] == key:
			return true
	return false


## `key` removed (its default again; written by the next save).
func erase_value(key: String) -> void:
	if _cfg.has_section_key(key.get_slice("/", 0), key.get_slice("/", 1)):
		_cfg.erase_section_key(key.get_slice("/", 0), key.get_slice("/", 1))


## `key` set to `value` (written by the next save).
func set_value(key: String, value: Variant) -> void:
	_cfg.set_value(key.get_slice("/", 0), key.get_slice("/", 1), value)


## A texture shift of OPTIONS > Fixes, in texels: `part` "course" (fixes/course_uv_x / _y, % of a texel, -50 .. 150),
## the shader global r4_tex_uv_<part>.
func tex_uv(part: String) -> Vector2:
	return Vector2(clampf(float(get_value("fixes/%s_uv_x" % part)), -50.0, 150.0),
			clampf(float(get_value("fixes/%s_uv_y" % part)), -50.0, 150.0)) / 100.0


## A texture shift's global set (and the Godot materials' shift with the course's: R4Mesh.shift_uv).
func apply_tex_uv(part: String, v: Vector2) -> void:
	RenderingServer.global_shader_parameter_set("r4_tex_uv_" + part, v)
	if part == "course":
		R4Mesh.shift = v


## OPTIONS > Video "Vertical sync" (0 .. 3); a file from when it was a check box: true on.
func vsync_mode() -> int:
	var v: Variant = get_value("video/vsync")
	if v is bool:
		return 1 if v else 0
	var m := clampi(int(v), 0, 3)
	return 0 if m == 2 else m   # (mailbox, no longer offered: off)


## OPTIONS > Video "Car reflections" (0 .. 8): 0 none (the modern reflections off), n the player's car and n - 1 rivals
## with their own (RivalCubes.count).
func car_reflections() -> int:
	return clampi(int(get_value("video/car_reflections")), 0, 1 + RivalCubes.LAYERS.size())


## OPTIONS > Fixes "Scenery draw distance" (500 .. 1000 m) and "Fog distance" (Off, 100 .. 1000 m).
func draw_distance_m() -> float:
	return clampf(float(get_value("fixes/draw_distance_m")), 500.0, 1000.0)


## 0: the fog off (the slider's first step, "Off"; any value under 100 m).
func fog_distance_m() -> float:
	var v := float(get_value("fixes/fog_distance_m"))
	return 0.0 if v < 100.0 else minf(v, 1000.0)


## The former OPTIONS > Video "One frame in flight" (taken out): the renderer's frame queue at 1, written into
## override.cfg (beside project.godot from the editor, beside the executable once exported). Its key is taken out
## again (the file removed when nothing else is in it): the engine's 2 from the next start.
const FRAME_QUEUE_KEY := "rendering_device/vsync/frame_queue_size"


func override_path() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join("override.cfg")
	return ProjectSettings.globalize_path("res://override.cfg")


func _clear_frame_queue() -> void:
	var path := override_path()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section_key("rendering", FRAME_QUEUE_KEY):
		return
	cfg.erase_section_key("rendering", FRAME_QUEUE_KEY)
	if cfg.get_sections().is_empty():
		DirAccess.remove_absolute(path)
	else:
		cfg.save(path)


## The values onto the classes that read them (after load_file; the defaults on the first launch).
func apply() -> void:
	CarLights.tail_gain = minf(float(get_value("video/tail_trails")), 100.0) / 100.0
	apply_tex_uv("course", tex_uv("course"))
	R4Camera.smooth_roll = get_value("fixes/cam_roll_smooth")
	CarView.wheels_follow_path = get_value("fixes/wheels_follow_path")
	# (the cars' own: CarView.apply_tex_model; the globals of the bodies and lights only the shadows' masks' then)
	RenderingServer.global_shader_parameter_set("r4_shadow_opacity",
			clampf(float(get_value("fixes/shadow_opacity")), 0.0, 100.0) / 100.0)
	var tl: int = get_value("video/tail_trail_frames")
	CarLights.tail_len = clampi(tl, TAIL_LENGTHS[0], TAIL_LENGTHS[-1])
	HudBloom.baked = get_value("video/hud_bloom_baked")
	R4Camera.hood_up = float(get_value("race/hood_up"))
	R4Camera.hood_fwd = float(get_value("race/hood_fwd"))
	CarView.wheels_detail = clampi(int(get_value("video/wheel_detail")), 0, 2)
	CarView.shadow_style = clampi(int(get_value("video/car_shadows")), 0, 2)
	CarView.projected_count = clampi(int(get_value("video/projected_max")), 1, CarView.PROJECTED_MAX)
	var sr := int(get_value("video/shadow_resolution"))
	CarView.shadow_res = sr if sr in [128, 256, 512] else 128
	var srr := int(get_value("video/shadow_resolution_rivals"))
	CarView.shadow_res_rivals = srr if srr in [128, 256, 512] else 128
	CarView.set_lod_setting(int(get_value("video/car_lod")))
	Race.draw_scale = draw_distance_m() / Race.DRAW_GAME_M
	RenderingServer.global_shader_parameter_set("r4_fog_scale", fog_distance_m() / 500.0)
	Race.lighter_rival_lights = bool(get_value("fixes/lighter_rival_lights"))
	var rate: int = get_value("race/reflections_rate")
	if not rate in CarReflections.RATES:      # (a file from when 120 and 240 were offered)
		set_value("race/reflections_rate", 60 if rate > 60 else 30)
	var rs: int = get_value("video/reflection_size")
	if not rs in CarReflections.SIZES:        # (a file from when Ultra, 1024, was offered)
		rs = CarReflections.SIZES[-1] if rs > CarReflections.SIZES[-1] else CarReflections.SIZES[0]
		set_value("video/reflection_size", rs)
	CarReflections.size = rs
	RivalCubes.count = maxi(car_reflections() - 1, 0)
	var rsz := int(get_value("video/rival_reflection_size"))
	RivalCubes.size = rsz if rsz in RivalCubes.SIZES else 128
	var rrt := int(get_value("video/rival_reflection_rate"))
	RivalCubes.rate = float(rrt if rrt in CarReflections.RATES else 30)
	CarReflections.set_bilinear(false)   # (the reflections never filtered: each face's nearest texel)
	Race.set_headlights(clampi(int(get_value("video/headlights")), 0, Race.LAMPS))
	CarView.stickers = (get_value("cars/stickers") as Dictionary).duplicate(true)
	CarPicker.reflections_off = car_reflections() == 0
	for f: Dictionary in RenderFixes.FIXES:
		RenderFixes.apply(f["id"], get_value(f["key"]))
	HudBloom.strength = minf(float(get_value("race/hud_bloom")), 100.0) / 100.0
	PadRumble.enabled = get_value("race/vibration")
	var style: String = get_value("race/hud")
	RaceHud.style = style if style in HUD_STYLES or style == "template" else HUD_STYLES[0]
	PlayerInputs.names = [String(get_value("players/name_1")), String(get_value("players/name_2")),
			String(get_value("players/name_3")), String(get_value("players/name_4"))]
	var audio := _cfg.get_section_keys("audio") if _cfg.has_section("audio") else PackedStringArray()
	for k in audio:
		if k.begins_with("announcer_"):
			Announcer.off[k.trim_prefix("announcer_")] = not bool(_cfg.get_value("audio", k))
	for b in AudioBuses.volumes.keys():
		AudioBuses.set_volume(b, float(get_value("audio/volume_%s" % String(b).to_lower())))
	for g in 4:
		var suffix := "" if g == 0 else str(g + 1)
		PadInput.steer_deadzones[g] = float(get_value("input/steer_deadzone" + suffix))
		var tc: Array = get_value("input/trigger_curve" + suffix)
		PadInput.trigger_curve[g] = [clampf(float(tc[0]), 0.5, 2.0), clampf(float(tc[1]), 0.5, 2.0)] if tc.size() == 2 \
				else [1.0, 1.0]
		var rg: Array = get_value("input/trigger_range" + suffix)
		PadInput.trigger_range[g] = [clampf(float(rg[0]), PadInput.RANGE_MIN, 1.0),
				clampf(float(rg[1]), PadInput.RANGE_MIN, 1.0)] if rg.size() == 2 else [1.0, 1.0]
	var lays: Array = get_value("input/pad_layouts")
	for g in 4:
		PadInput.layouts[g] = lays[g] if g < lays.size() and lays[g] in PadInput.LAYOUTS else "classic"
	var neg: Array = get_value("input/stick_negcon")
	for g in 4:
		PadInput.stick_negcon[g] = g < neg.size() and bool(neg[g])
	var players: Array = get_value("input/players")
	if not _cfg.has_section_key("input", "players"):
		PlayerInputs.auto_pad = true   # (the first launch: player 1 gets the first pad seen, Main)
	for k in PlayerInputs.choice.size():
		var c := String(players[k]) if k < players.size() else "none"
		if c.begins_with("pad") and PlayerInputs.choice_device(c) >= 0:
			c = PlayerInputs.device_choice(PlayerInputs.choice_device(c))   # (the old "padN": its device by name)
		PlayerInputs.choice[k] = c if PlayerInputs.valid_choice(c) else "none"   # (the old "auto": none)
	PadInput.set_menu_deadzone(float(get_value("input/menu_deadzone")))
	WheelInput.load(_cfg)


## save() once, at the end of the frame, however many times it is asked for in it: a slider dragged gave a step per
## pixel, each one the whole file written (the options' pages: OptionsMenu._store, the Input and Wheel tabs).
func save_soon() -> void:
	if _save_pending:
		return
	_save_pending = true
	_flush_save.call_deferred()


var _save_pending := false


func _flush_save() -> void:
	if _save_pending:
		save()


## Written to the file, with the values the classes hold for the pages that change them directly (the players'
## names and inputs, the volumes, the wheel).
func save() -> void:
	_save_pending = false
	set_value("players/name_1", PlayerInputs.names[0])
	set_value("players/name_2", PlayerInputs.names[1])
	set_value("players/name_3", PlayerInputs.names[2])
	set_value("players/name_4", PlayerInputs.names[3])
	for b in AudioBuses.volumes:
		set_value("audio/volume_%s" % String(b).to_lower(), AudioBuses.volumes[b])
	for g in 4:
		var suffix := "" if g == 0 else str(g + 1)
		set_value("input/steer_deadzone" + suffix, PadInput.steer_deadzones[g])
		set_value("input/trigger_curve" + suffix, PadInput.trigger_curve[g])
		set_value("input/trigger_range" + suffix, PadInput.trigger_range[g])
	set_value("input/pad_layouts", PadInput.layouts)
	set_value("input/stick_negcon", PadInput.stick_negcon)
	set_value("input/players", PlayerInputs.choice)
	set_value("input/menu_deadzone", PadInput.menu_deadzone)
	WheelInput.save(_cfg)
	SafeConfig.save(_cfg, PATH)
