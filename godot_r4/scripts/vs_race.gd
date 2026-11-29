## The VS BATTLE: two players on one screen split top / bottom (game modes 2 and 3, overlay 0661 FUN_801151fc).
##
## As the game, one 30 Hz frame: both pads read (FUN_8002961c ports 0 and 1), both driving models, the AI rivals with
## the two-player rubber band (mode 3), the physics phases and the car / car contacts for every car (FUN_800382ac
## cases 2 / 3); then each player's laps (FUN_80114a54) and two views, player 1 on top, player 2 below
## (FUN_8006f2b0 views 2 and 3: 320 x 120 each, centre 160, 60 / 180, projection H 290), each with its own chase /
## in-car camera, intro swing (FUN_80033974 for the first 0x5a frames) and HUD (FUN_80021614...).
## - The menu (VsMenu, overlay 0661): the course, the laps (2-9, 3), the cars (2-4: 0-2 AI rivals, mode 3 from 3)
##   and the rivals' level (0-3: their setup R4.BIN 797 + 4 x course + level, `vs_setups`, template 0).
## - The grid (FUN_80038060): mode 2 player 1 in slot 0, player 2 in slot 1; mode 3 the rivals in slots 0..n-3, then
##   player 1, player 2.
## - The end (FUN_80114a54): the first car to finish its laps wins and ends the race (state 4, 0x5a frames), then
##   `vs_finished` (the menu counts the wins, its WON).
## Not in the game: the rivals' cars (the game's choice of models is not traced: the Grand Prix's rule on player
## 1's car), the second player's keys on one keyboard (PadInput.KEYSETS), each player's input chosen in OPTIONS >
## Input (PlayerInputs), the HUD at two thirds of its size, the screen split left / right (`vertical`: each view
## the full height, the full screen's vertical field of view, half its width; the HUD at 0.57); three or four
## players (`more`: players 3 and 4, a Seat each), the screen in four (2 x 2, player 1 top left, 2 top right, 3
## bottom left, 4 bottom right; with three the last quarter black), each view the full screen's field of view, the
## HUD at half its size, the rivals' rubber band on all the players, every car's lights a set per view; each
## player's car its own reflection cube, SPLIT_CUBE pixels at most, the rivals' SPLIT_RIVAL_CUBE at SPLIT_RIVAL_RATE
## at most (four views drawn); the frame rate (OPTIONS > Video "Show FPS") once, in the middle of the screen (not in
## player 1's view).
class_name VsRace
extends Race

signal vs_finished(winner: int)

const P2_LAYER := 4          # player 2's car (player 1's: PLAYER_LAYER), hidden from its own in-car camera
const MORE_LAYERS := [128, 256]   # players 3 and 4's cars
const SKY_LAYERS := [8, 16, 512, 1024]   # each view's sky, centred on its own camera
const LIGHT_LAYERS := [32, 64, 2048, 4096]  # each view's set of car lights, facing its own camera (CarView.split_lights)
const AFTER_END := 0x5a      # _DAT_800ac788 at the end
const SPLIT_CUBE := 128      # (not in the game) the players' reflection cubes' size at most (OPTIONS > Video)
const SPLIT_RIVAL_CUBE := 64 # ... the rivals' (RivalCubes)
const SPLIT_RIVAL_RATE := 30.0


## Players 3 and 4 (not in the game): what VsRace keeps of player 2 in its own fields, for each of them.
class Seat:
	var entry := "0018"
	var paint := -1
	var team := ""
	var manual := false
	var json: Dictionary
	var car: CarPhysics
	var view := CarView.new()
	var cam := R4Camera.new()
	var pad := PadInput.new()
	var reflections: CarReflections   # the cube round its car
	var camera: Camera3D
	var hud: RaceHud
	var sky: Node3D
	var lap := 0
	var lap_start := 0
	var lap_times: Array[int] = []
	var best_lap := -1
	var race_pos := 1
	var chase_back := 0
	var rear := false
	var cam_mode := []

var car2_entry := "0018"
var car2_paint := -1
var car2_team := ""
var manual2 := false
var vs_laps := 3
var vs_cars := 2             # 2..4 (_DAT_800ac754)
var vs_level := 0            # 0..3 (_DAT_800ac080)
var vertical := false         # the views side by side (not in the game)
var winner := -1
var more: Array[Seat] = []   # players 3 and 4 (set before the race is added)

var car2: CarPhysics
var car2_json: Dictionary
var view2 := CarView.new()
var cam2 := R4Camera.new()
var pad2 := PadInput.new()
var camera2: Camera3D
var hud1: RaceHud
var hud2: RaceHud
var sky2: Node3D
var _vps: Array[SubViewport] = []
var _views: Array[TextureRect] = []
var _reflections2: CarReflections   # the cube around player 2's car (split views)
var _views_built := false
var _split := false             # the views split by _build_split (not NetRace's one view)
# player 2's race (player 1's: Race's own fields)
var lap2 := 0
var lap_start2 := 0
var lap_times2: Array[int] = []
var best_lap2 := -1
var race_pos2 := 1
var chase_back2 := 0
var _rear2 := false
var _cam_mode2 := []
var _lead_lap := 0             # the highest lap reached (the announcer's lap calls, once each)


func _ready() -> void:
	car2_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % car2_entry))
	chase_back2 = chase_back
	for st in more:
		st.json = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % st.entry))
		st.chase_back = chase_back
	_assign_pads()
	# a pad that drops out and comes back (a battery, a cable) may get another device number: each player's found again
	# (the choices are by name), else its player could no longer drive (Race: player 1's looked up every tick)
	Input.joy_connection_changed.connect(_on_joy_changed)
	super._ready()
	_build_split()
	if hud1 != hud:
		hud.gauges(false)      # the full-screen HUD keeps the pause and the messages
	restart()


## Each player's pad (PadInput.device) and keys: two pads, one each (player 1 also W A S D); one pad, player 1 the
## keyboard (W A S D) and player 2 the pad; none, player 1 W A S D and player 2 the arrows. The vibration goes to
## each player's pad (PadRumble.devices).
func _assign_pads() -> void:
	PlayerInputs.count = players()
	var inputs := PlayerInputs.resolve()
	pad.device = inputs[0][0]
	pad.keys = inputs[0][1]
	pad2.device = inputs[1][0]
	pad2.keys = inputs[1][1]
	pad2.player = 1
	pad.player = 0
	PadRumble.devices = [pad.device if pad.device >= 0 else -2, pad2.device if pad2.device >= 0 else -2]
	for i in more.size():
		var st := more[i]
		st.pad.device = inputs[i + 2][0]
		st.pad.keys = inputs[i + 2][1]
		st.pad.player = i + 2
		PadRumble.devices.append(st.pad.device if st.pad.device >= 0 else -2)
	# the wheel's force for the car of the player who drives with it (none: no one)
	WheelInput.port = -1
	var pads := [pad, pad2] + more.map(func(st): return st.pad)
	for k in pads.size():
		if WheelInput.connected() and (pads[k] as PadInput).device == WheelInput.device():
			WheelInput.port = k
			break


## The players: 2, 3 or 4.
func players() -> int:
	return 2 + more.size()


func _build_car() -> void:
	super._build_car()
	var env_page: Texture2D = AssetPath.res("res://data/courses/course_%04d/course_%04d_env.png" % [course_id, course_id])
	view2.build(car2_json, car2_entry, self, course_json)
	view2.set_paint(car2_paint)
	view2.set_layer(P2_LAYER)
	view2.set_env_style(false, env_page)
	view2.set_env_off(reflections_off)
	for i in more.size():
		var st := more[i]
		st.view.build(st.json, st.entry, self, course_json)
		st.view.set_paint(st.paint)
		st.view.set_layer(MORE_LAYERS[i])
		st.view.set_env_style(false, env_page)
		st.view.set_env_off(reflections_off)
	if rival_count() == 0:
		return
	rival_models = _pick_rival_models().slice(0, rival_count())
	for n in range(1, rival_count() + 1):
		var m: Array = rival_models[(n - 1) % rival_models.size()]
		var v := CarView.new()
		v.rival = true
		v.build(m[0], m[1], self, course_json)
		v.build_lods()
		v.set_env_style(false, env_page)
		v.set_env_off(reflections_off)
		rival_views.append(v)


## Two views (FUN_8006f2b0 views 2 and 3): the race camera into the top one, a second camera in the bottom one,
## both on the race's world; a HUD in each; each its own sky.
func _build_split() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	# black between the views (the window's viewport draws no 3D under them: its clear colour, grey, showed)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(back)
	var box: Container
	if more.size() > 0:
		# three or four players: the screen in four
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 2)
		g.add_theme_constant_override("v_separation", 2)
		box = g
	elif vertical:
		box = HBoxContainer.new()
	else:
		box = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	if box is BoxContainer:
		box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	var root_vp := get_viewport()
	for k in players():
		# the view's picture, its viewport at the window's own pixel size (_fit_views; a SubViewportContainer's would
		# be at the 1280 x 720 layout's, scaled up)
		var c := TextureRect.new()
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_SCALE
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(c)
		_views.append(c)
		var vp := SubViewport.new()
		vp.size = Vector2i(1280, 359)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.msaa_3d = root_vp.msaa_3d
		vp.screen_space_aa = root_vp.screen_space_aa
		vp.scaling_3d_mode = root_vp.scaling_3d_mode
		vp.scaling_3d_scale = root_vp.scaling_3d_scale
		vp.audio_listener_enable_3d = true
		c.add_child(vp)
		c.texture = vp.get_texture()
		_vps.append(vp)
	if players() == 3:
		var black := ColorRect.new()
		black.color = Color.BLACK
		black.size_flags_vertical = Control.SIZE_EXPAND_FILL
		black.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		black.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(black)
	camera.reparent(_vps[0], false)
	# the views draw the world: the window's own viewport only puts their pictures together (left on, it still drew
	# the 3D without a camera of its own: 1.1 ms of GPU a frame in 1080p, 4 players); back on when the race goes
	get_viewport().disable_3d = true
	camera2 = Camera3D.new()
	camera2.keep_aspect = Camera3D.KEEP_HEIGHT
	camera2.near = camera.near
	camera2.far = camera.far
	_vps[1].add_child(camera2)
	for i in more.size():
		var st := more[i]
		st.camera = Camera3D.new()
		st.camera.keep_aspect = Camera3D.KEEP_HEIGHT
		st.camera.near = camera.near
		st.camera.far = camera.far
		_vps[i + 2].add_child(st.camera)
	# 120 lines at H 290 (the 16:9 half keeps the full view's width of view); side by side or in four, the full
	# screen's 240
	for cm in _cameras():
		cm.fov = R4Camera.FOV_DEG if vertical or more.size() > 0 else rad_to_deg(2.0 * atan(60.0 / 290.0))
		cm.current = true
	hud1 = RaceHud.new()
	hud1.show_fps = false   # (the whole screen's HUD shows it, in the middle: the corners are the views' HUDs)
	hud.fps_centred()
	_vps[0].add_child(hud1)
	hud2 = RaceHud.new()
	_vps[1].add_child(hud2)
	for i in more.size():
		more[i].hud = RaceHud.new()
		_vps[i + 2].add_child(more[i].hud)
	# the music player: not in the views (2 or 4 players: nowhere); with 3, in the quarter no view uses (bottom right),
	# by the whole screen's HUD
	for h in [hud1, hud2] + more.map(func(st: Seat): return st.hud):
		h.song_on = false
	if players() == 3:
		hud.song_in_quarter()
	else:
		hud.song_on = false
	# no mirror in the VS BATTLE (the game's is a Grand Prix one)
	for h in [hud, hud1, hud2] + more.map(func(st: Seat): return st.hud):
		h.show_mirror(false, Rect2())
	_hud_scale.call_deferred()
	sky2 = sky.duplicate() as Node3D
	add_child(sky2)
	_set_layers(sky, SKY_LAYERS[0])
	_set_layers(sky2, SKY_LAYERS[1])
	for i in more.size():
		more[i].sky = sky.duplicate() as Node3D
		add_child(more[i].sky)
		_set_layers(more[i].sky, SKY_LAYERS[i + 2])
	for v in [view, view2] + more.map(func(st: Seat): return st.view) + rival_views:
		v.split_lights(LIGHT_LAYERS.slice(0, players()))
		# each view's trails built once a tick in its camera's view space, not again on every rendered frame
		for l: CarLights in [v.lights] + v.light_sets:
			if l and l.overlay:
				l.trails_in_view_space(-1)
	# each player's car reflects its own surroundings: a cube around each of players 2, 3 and 4's cars, read by its
	# pass alone (CarView.use_cube); each cube sees its own player's sky and lights, not its own car
	_reflections.set_cull_mask(_others_mask(0) & ~PLAYER_LAYER)
	_reflections2 = CarReflections.new()
	_reflections2.global = false
	add_child(_reflections2)
	_reflections2.build(_others_mask(1) & ~P2_LAYER)
	_reflections2.rate = reflections_rate
	view2.use_cube(_reflections2.textures())
	for i in more.size():
		var st := more[i]
		st.reflections = CarReflections.new()
		st.reflections.global = false
		st.reflections.own_size = mini(CarReflections.size, SPLIT_CUBE)
		add_child(st.reflections)
		st.reflections.build(_others_mask(i + 2) & ~int(MORE_LAYERS[i]))
		st.reflections.rate = reflections_rate
		st.view.use_cube(st.reflections.textures())
	_split = true
	_split_cubes()
	_views_built = true


## The split screen's cube sizes and rates (SPLIT_CUBE, SPLIT_RIVAL_CUBE, SPLIT_RIVAL_RATE), from OPTIONS' (again
## after OPTIONS from the pause).
func _split_cubes() -> void:
	if not _split:
		return   # (NetRace: one view, its own _build_split)
	for c in [_reflections, _reflections2] + more.map(func(st: Seat): return st.reflections):
		if c:
			(c as CarReflections).own_size = mini(CarReflections.size, SPLIT_CUBE)
			(c as CarReflections).rate = reflections_rate
	if _rival_cubes:
		_rival_cubes.max_size = SPLIT_RIVAL_CUBE
		_rival_cubes.max_rate = SPLIT_RIVAL_RATE


## Each view's HUD laid out on 1920 x 540, shown at the view's size: two thirds of the full screen's; in four, on
## 1280 x 720, half the full screen's (once the views have their size: a zero-sized one has no 2D transform).
func _hud_scale() -> void:
	for vp in _vps:
		if more.size() > 0:
			vp.size_2d_override = Vector2i(1280, 720)
		else:
			vp.size_2d_override = Vector2i(1120, 1260) if vertical else Vector2i(1920, 540)
		vp.size_2d_override_stretch = true


## The players' cameras, player 1's first.
func car_views() -> Array[CarView]:
	var out: Array[CarView] = [view, view2]
	for st in more:
		out.append(st.view)
	out.append_array(rival_views)
	return out


func _lamp_players() -> Array:
	return [view, view2] + more.map(func(st: Seat): return st.view)


func _cameras() -> Array:
	return [camera, camera2] + more.map(func(st: Seat): return st.camera)


## Every layer but the other views' skies and lights (view k's camera, its cube).
func _others_mask(k: int) -> int:
	var m := 0xfffff
	for i in players():
		if i != k:
			m &= ~int(SKY_LAYERS[i]) & ~int(LIGHT_LAYERS[i])
	return m


## Each view's viewport at its picture's size in the window's pixels (the interface is scaled from 1280 x 720).
func _fit_views() -> void:
	for k in _views.size():
		var px := Vector2i((_views[k].size * get_viewport().get_final_transform().get_scale()).round())
		if px.x > 0 and px.y > 0 and px != _vps[k].size:
			_vps[k].size = px


static func _set_layers(n: Node, layer: int) -> void:
	for v in [n] + n.find_children("*", "VisualInstance3D", true, false):
		if v is VisualInstance3D:
			(v as VisualInstance3D).layers = layer


## Each camera sees the other players' cars, its own only from outside (the in-car view hides it), and its own sky.
func _cull(k: int, incar: bool) -> int:
	var m: int = _others_mask(k)
	if incar:
		m &= ~int(([PLAYER_LAYER, P2_LAYER] + MORE_LAYERS)[k])
	return m


## The AI rivals: the cars but the players (the game: 2-4 cars, two players; here up to 8).
func rival_count() -> int:
	return clampi(vs_cars, players(), 8) - players()


func laps() -> int:
	return vs_laps


## The rivals' cars: the Grand Prix's rule on player 1's car (the game's own choice is not traced).
func _pick_rival_models() -> Array:
	var keep := extra_trial
	extra_trial = false
	var out := super._pick_rival_models()
	extra_trial = keep
	return out


func restart() -> void:
	if not _views_built:
		return              # Race._ready's call: the views come first
	_exit_fade = -1
	winner = -1
	# the grid: the rivals first, then the players (two players and two rivals: slots 2 and 3)
	var r0 := rival_count()
	car = CarPhysics.new()
	car.setup(car_json, path, r0)
	car.manual = 1 if manual else 0
	car.race_state = 0
	car.port = 0
	car2 = CarPhysics.new()
	car2.setup(car2_json, path, r0 + 1)
	car2.manual = 1 if manual2 else 0
	car2.race_state = 0
	car2.port = 1
	for i in more.size():
		var st := more[i]
		st.car = CarPhysics.new()
		st.car.setup(st.json, path, r0 + 2 + i)
		st.car.manual = 1 if st.manual else 0
		st.car.race_state = 0
		st.car.port = 2 + i
		st.cam = R4Camera.new()
		st.lap = 0
		st.lap_times.clear()
		st.best_lap = -1
	_drop_ai()
	ai = RivalAI.new()
	var su := _ai_setup()
	ai.setup(course_json, car, su["templates"][0], false)
	if rival_count() > 0:
		var models := []
		for m in rival_models:
			models.append(m[0])
		ai.add_rivals(course_json, path, 0, 0, models, rival_count(), su)
	ai.add_player(car2)
	for st in more:
		ai.add_player(st.car)
	announcer = Announcer.new(false, course_index())
	replay = RaceReplay.new(course_index())
	_vs_sound()
	cam = R4Camera.new()
	cam2 = R4Camera.new()
	frame = 0
	state = 0
	lap = 0
	lap2 = 0
	lap_times.clear()
	lap_times2.clear()
	best_lap = -1
	best_lap2 = -1
	_lead_lap = 0
	finish_frame = -1
	finish_pos = 0
	finish_time = -1
	splits_now = []            # no time attack splits
	if actors:
		actors.reset()
	_update_visuals()
	reset_physics_interpolation()
	for v in [view, view2] + rival_views:
		v.reset_interpolation()
	for st in more:
		st.view.reset_interpolation()
	for cm in _cameras():
		cm.reset_physics_interpolation()


## The rivals' AI setup: the VS level's (R4.BIN 797 + 4 x course + level; only its first two rivals' records drive,
## the game's VS has two rivals at most; BenchmarkVsRace: a Grand Prix's).
func _ai_setup() -> Dictionary:
	return course_json["ai"]["vs_setups"][clampi(vs_level, 0, 3)]


## The sounds: player 1's as the race's, the others' engine and squeal (RaceAudio.add_second_player).
func _vs_sound() -> void:
	_build_sound()
	audio.add_second_player(car2_entry)
	for st in more:
		audio.add_second_player(st.entry)


func _physics_process(_delta: float) -> void:
	_take_presses()
	if paused:
		_pause_step()
		return
	pad.poll()
	pad2.poll()
	var start := pad2.just("start")
	for st in more:
		st.pad.poll()
		start = start or st.pad.just("start")
	if pressed("r4_menu") or start:
		_set_paused(true)
		return
	if Input.is_action_just_pressed("r4_restart"):
		restart()
		return
	_music_keys()
	_hood_keys()
	_begin_frame()
	pad.read(car, state < 4)
	pad2.read(car2, state < 4)
	for st in more:
		st.pad.read(st.car, state < 4)
	_end_frame(pad.just("view"), pad2.just("view"))


## A frame's start: the frame counted, the intro / countdown / GO states.
func _begin_frame() -> void:
	frame += 1
	if state == 0 and frame >= INTRO_END:
		state = 1
		if not start_in_car:
			car.flags &= ~0x100
			car2.flags &= ~0x100
			for st in more:
				st.car.flags &= ~0x100
	if state == 1 and frame > GO_FRAME:
		car.start_launch()
		car2.start_launch()
		for st in more:
			st.car.start_launch()
			st.lap_start = frame
		state = 2
		if _music_at_go:
			_start_music()
		lap_start = frame
		lap_start2 = frame
		race_start = frame
	car.race_state = state
	car2.race_state = state
	for st in more:
		st.car.race_state = state


## The rest of the frame, the pads read (`view1` / `view2`: each player's view button): the cars, the laps, the
## views (_render), the end.
func _end_frame(view1: bool, view2_pressed: bool) -> void:
	if (demo and state >= 2) or state >= 4:
		pad.autopilot(car, state >= 4)
		pad2.autopilot(car2, state >= 4)
		for st in more:
			st.pad.autopilot(st.car, state >= 4)
	if state == 2 or state == 3:
		if view1:
			chase_back = _next_view(car, chase_back)
		if view2_pressed:
			chase_back2 = _next_view(car2, chase_back2)
		for st in more:
			if st.pad.just("view"):
				st.chase_back = _next_view(st.car, st.chase_back)
	PadRumble.active = true
	WheelInput.active = WheelInput.port >= 0   # (the wheel's player: _assign_pads)
	for r in ai.rivals:
		r.race_state = state
	ai.step_cars(state)
	race_pos = _place(car)
	race_pos2 = _place(car2)
	for st in more:
		st.race_pos = _place(st.car)
	PadRumble.step()
	WheelInput.flush()
	for k in players():
		_vs_laps(k)
	if state != 0 and frame < 0x14c:
		announcer.countdown(frame)
	if state == 2:
		var lead := car if car.progress() >= car2.progress() else car2
		for st in more:
			if st.car.progress() > lead.progress():
				lead = st.car
		announcer.final_lap(lead.progress(), path.lap_length, laps(), lead.seg)
	_render()
	if state >= 4 and finish_frame >= 0 and frame - finish_frame == AFTER_END:
		vs_finished.emit(winner)
		exit_requested.emit()


## The frame's pictures: the cameras, the cars, the fades, the HUDs, the reflections.
func _render() -> void:
	for k in players():
		_place_camera(k)
	var env := state == 0 or reflections_in_race
	RenderingServer.global_shader_parameter_set("r4_env", 1.0 if env else 0.0)
	cue_scale = 1.0
	RenderingServer.global_shader_parameter_set("r4_cue_scale", cue_scale)
	actors.step(self)
	_update_visuals()
	_vs_fade()
	_huds()
	_env_cube = env and not reflections_off
	if _reflections and reflections_rate < 60:
		_reflections.step(view.body_centre(), _env_cube)
		if _reflections2:
			_reflections2.step(view2.body_centre(), _env_cube)
			view2.set_cube_centre(_reflections2.cube_centre)
		for st in more:
			if st.reflections:
				st.reflections.step(st.view.body_centre(), _env_cube)
				st.view.set_cube_centre(st.reflections.cube_centre)
	_step_rival_cubes()


## Player k's (2, 3: players 3 and 4's Seat; null for players 1 and 2).
func _seat(k: int) -> Seat:
	return more[k - 2] if k >= 2 else null


## The view button: chase -> chase 2 -> chase 3 -> hood -> in-car -> chase. Returns the chase view.
func _next_view(c: CarPhysics, back: int) -> int:
	if c.flags & 0x100:
		c.flags &= ~0x100
		return 0
	if back < R4Camera.HOOD:
		return back + 1
	c.flags |= 0x100
	return back


## The place of a car in the running order (1 = leading).
func _place(c: CarPhysics) -> int:
	for i in ai.order.size():
		if ai.order[i][2] == c:
			return i + 1
	return 1


## A player's camera: the intro swing (FUN_80033974) for the first 0x5a frames, then the chase / in-car view, the
## right stick's orbit and the rear view (its pad's L1) as the one-player race's.
func _place_camera(k: int) -> void:
	var st := _seat(k)
	var c: CarPhysics = st.car if st else (car if k == 0 else car2)
	var rc: R4Camera = st.cam if st else (cam if k == 0 else cam2)
	var p: PadInput = st.pad if st else (pad if k == 0 else pad2)
	rc.rear = false
	if state == 0 and frame < INTRO_END:
		rc.orbit_yaw = 0
		rc.orbit_pitch = 0
		rc.intro(c, frame)
		return
	var rear := p.held("rear") and state >= 1
	if st:
		if rear != st.rear:
			st.rear = rear
			rc.orbit_yaw = 0
			rc.orbit_pitch = 0
	elif k == 0:
		if rear != _rear_view:
			_rear_view = rear
			rc.orbit_yaw = 0
			rc.orbit_pitch = 0
	elif rear != _rear2:
		_rear2 = rear
		rc.orbit_yaw = 0
		rc.orbit_pitch = 0
	var dev := p.device if p.device != -2 else 0   # -2: the race's actions, every pad (the first pad's stick)
	if c.flags & 0x100:
		rc.orbit_yaw = 0     # (the in-car view: none)
		rc.orbit_pitch = 0
	elif not rear and dev >= 0:
		var v := Vector2(WheelInput.pad_axis(dev, JOY_AXIS_RIGHT_X), WheelInput.pad_axis(dev, JOY_AXIS_RIGHT_Y))
		var hood := (st.chase_back if st else (chase_back if k == 0 else chase_back2)) == R4Camera.HOOD
		if v.length() < ORBIT_DEADZONE:
			v = Vector2.ZERO   # (the hood view's from its eye: no mirror here)
		var ty := int(v.x * 0x800)
		# up and down inverted: the stick down raises the view (it looks down on the car), up lowers it
		v.y = -v.y
		var tp := int(-v.y * (0x300 if v.y < 0.0 else 0xc0))
		if hood:
			tp = int(-v.y * 0x200)
		rc.orbit_yaw += R4.tsr(ty - rc.orbit_yaw, 2)
		rc.orbit_pitch += R4.tsr(tp - rc.orbit_pitch, 2)
	rc.follow(c, st.chase_back if st else (chase_back if k == 0 else chase_back2), rear)


## FUN_80114a54 for player k: a lap counted on the line; the first to finish the race's laps wins and ends it
## (state 4, the 0x5a frames to the menu, the "goal" call 0x13); the lap calls once each, for the leading car.
func _vs_laps(k: int) -> void:
	if state < 2 or state >= 4:
		return
	if k >= 2:
		# players 3 and 4: their fields as player 1's for the count (winner k)
		var st := _seat(k)
		_swap_seat(st)
		_count_lap(0, k)
		_swap_seat(st)
		return
	_count_lap(k, k)


## _vs_laps of the player whose fields are player `f`'s (0 / 1), the winner being player `k`.
func _count_lap(f: int, who: int) -> void:
	var k := f
	var c := car if k == 0 else car2
	var l := floori(float(c.progress()) / path.lap_length) + 1
	var cur := lap if k == 0 else lap2
	if l <= cur:
		return
	if cur < 1:
		# the start line crossed: this player's clock starts here (as Race._laps: the run from the grid is not timed)
		if k == 0:
			lap_start = frame
		else:
			lap_start2 = frame
	if cur >= 1:
		var t := frame - (lap_start if k == 0 else lap_start2)
		if k == 0:
			lap_times.append(t)
			if best_lap < 0 or t < best_lap:
				best_lap = t
			lap_start = frame
		else:
			lap_times2.append(t)
			if best_lap2 < 0 or t < best_lap2:
				best_lap2 = t
			lap_start2 = frame
	if k == 0:
		lap = l
	else:
		lap2 = l
	if l > laps():
		state = 4
		winner = who
		finish_frame = frame
		# the winner's time: the sum of their laps (from the start line, the game's 0x800f4e14)
		finish_time = 0
		for lt: int in (lap_times if k == 0 else lap_times2):
			finish_time += lt
		finish_pos = 1
		announcer.finish(1)
		audio.fade_music(1.0)
	elif l > _lead_lap:
		_lead_lap = l
		announcer.new_lap(l, laps(), false)


func _update_visuals() -> void:
	if not _views_built:
		return
	var in1 := car.flags & 0x100 != 0 and state != 0
	var in2 := car2.flags & 0x100 != 0 and state != 0
	view.place(car, false)
	view2.place(car2, false)
	for st in more:
		st.view.place(st.car, false)
	for k in rival_views.size():
		rival_views[k].place(ai.rivals[k], false)
	cam.apply_to(camera, view.body_centre() if not in1 else Vector3.INF, R4.basis_from(view.chassis_m).y)
	cam2.apply_to(camera2, view2.body_centre() if not in2 else Vector3.INF, R4.basis_from(view2.chassis_m).y)
	var following := not (state == 0 and frame < INTRO_END)   # (the intro's swing: no hood view)
	if following:
		_hood(camera, view, chase_back, in1 or _rear_view, cam)
		_hood(camera2, view2, chase_back2, in2 or _rear2, cam2)
	camera.cull_mask = _cull(0, in1)
	camera2.cull_mask = _cull(1, in2)
	var m1 := [in1, chase_back, _rear_view]
	if m1 != _cam_mode:
		if not _cam_mode.is_empty():
			camera.reset_physics_interpolation()
		_cam_mode = m1
	var m2 := [in2, chase_back2, _rear2]
	if m2 != _cam_mode2:
		if not _cam_mode2.is_empty():
			camera2.reset_physics_interpolation()
		_cam_mode2 = m2
	# the rivals' levels of detail (FUN_8002dc00 mode 3, the split views'): by the nearest camera, the players' cars
	# whole (each one's FUN_8002d630 in its own view, a car of the other view a few metres away at most)
	var cams: Array[Camera3D] = [camera, camera2]
	for st in more:
		cams.append(st.camera)
	for k in rival_views.size():
		var d := INF
		for cm in cams:
			d = minf(d, lod_distance(cm, ai.rivals[k]))
		rival_views[k].set_lod(rival_views[k].lod_for(d, CarView.LOD_VS))
	var seats: Array = [view, view2]
	for st in more:
		seats.append(st.view)
	CarView.pick_shadows(seats, rival_views, cams)   # (Car shadows Projected: the nearest)
	# every car's lights face each camera (a set per view, CarView.split_lights; a player's own hidden from its
	# in-car view); without the second set (LINK BATTLE: one view) the first faces player 1's camera
	# (OPTIONS > Fixes "Lighter rival lights": a car out of a view's field, its lights for that view not worked out,
	# as Race does for the rivals; each view's frustum once a tick)
	_frusta.clear()
	for cm in cams:
		_frusta.append(cm.get_frustum())
	view.update_lights(car, camera, in1)
	view.update_lights(car, camera2, false, 1, _off(view, 1))
	view2.update_lights(car2, camera if view2.lights2 else camera2, false, 0, view2.lights2 != null and _off(view2, 0))
	view2.update_lights(car2, camera2, in2, 1)
	for k in rival_views.size():
		rival_views[k].update_lights(ai.rivals[k], camera, false, 0, _off(rival_views[k], 0))
		rival_views[k].update_lights(ai.rivals[k], camera2, false, 1, _off(rival_views[k], 1))
	if more.size() > 0:
		_more_visuals()
	sky.global_position = camera.global_position
	sky2.global_position = camera2.global_position
	# each sky by its own camera's segment (FUN_80017cb8): the fade to black in the tunnels, the horizon panorama
	_sky_by_segment(actors.seg if actors else 0)
	_sky2_by_segment()
	for st in more:
		st.sky.global_position = st.camera.global_position
		_sky2_by_segment(st.sky, st.cam)
	actors.update_visuals(self)
	if audio and audio.player_engine:
		audio.update(self, 60)
		audio.update_second(car2, state >= 4 and frame - finish_frame > 60)
		for i in more.size():
			audio.update_second(more[i].car, state >= 4 and frame - finish_frame > 60, i + 1)


var _frusta: Array = []   # each view's camera frustum this tick (_update_visuals)


## A car out of view k's field (Race._in_view on the frustum taken this tick), with "Lighter rival lights".
func _off(v: CarView, k: int) -> bool:
	if not lighter_rival_lights or k >= _frusta.size() or not v.parts.has("body"):
		return false
	var p := (v.parts["body"] as Node3D).global_position
	for pl: Plane in _frusta[k]:
		if pl.distance_to(p) > IN_VIEW_R:
			return true
	return false


## Each player's HUD, with Race's fields of that player (RaceHud reads the race); the end: who won.
func _huds() -> void:
	if hud.song_on:
		hud.update_song(self)   # (3 players: the music player in the unused quarter)
	hud1.update(self)
	_swap()
	hud2.update(self)
	_swap()
	for st in more:
		_swap_seat(st)
		st.hud.update(self)
		_swap_seat(st)
	if state >= 4 and winner >= 0:
		hud1.set_center("WIN" if winner == 0 else "LOSE")
		hud2.set_center("WIN" if winner == 1 else "LOSE")
		for i in more.size():
			more[i].hud.set_center("WIN" if winner == i + 2 else "LOSE")


## The second view's sky (sky2, a copy of the sky; or players 3 and 4's, `sk` by `rc`): its fade (the sky shaders'
## instance parameter view_fade, the first view's being the global r4_sky_fade) and its panorama, by its camera's
## segment.
func _sky2_by_segment(sk: Node3D = null, rc: R4Camera = null) -> void:
	if sk == null:
		sk = sky2
		rc = cam2
	if sk == null or sk.get_child_count() != sky.get_child_count():
		return
	var cp := rc.pos
	var st := sky_state(path.locate(cp.x >> 2, cp.z >> 2))
	var todo: Array = [sk]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).set_instance_shader_parameter("view_fade", float(st[0]) / 4096.0)
		todo.append_array(n.get_children())
	(sk.get_child(_sky_pano.get_index()) as Node3D).visible = st[1]


## OPTIONS from the pause: Race's, and player 2's car and reflection cube too.
func apply_options() -> void:
	super.apply_options()
	_split_cubes()
	var env_page: Texture2D = AssetPath.res("res://data/courses/course_%04d/course_%04d_env.png" % [course_id, course_id])
	view2.set_env_style(false, env_page)
	view2.set_env_off(reflections_off)
	view2.apply_sides()
	for st in more:
		st.view.set_env_style(false, env_page)
		st.view.set_env_off(reflections_off)
		st.view.apply_sides()


## Player 1's fields <-> player 2's (car, its model, its view, its laps and place).
func _swap() -> void:
	var t: Variant
	t = car; car = car2; car2 = t
	t = car_json; car_json = car2_json; car2_json = t
	t = car_entry; car_entry = car2_entry; car2_entry = t
	t = car_team; car_team = car2_team; car2_team = t
	t = view; view = view2; view2 = t
	t = lap; lap = lap2; lap2 = t
	t = lap_start; lap_start = lap_start2; lap_start2 = t
	t = lap_times; lap_times = lap_times2; lap_times2 = t
	t = best_lap; best_lap = best_lap2; best_lap2 = t
	t = race_pos; race_pos = race_pos2; race_pos2 = t


## Player 1's fields <-> player 3 or 4's (`st`; as _swap).
func _swap_seat(st: Seat) -> void:
	var t: Variant
	t = car; car = st.car; st.car = t
	t = car_json; car_json = st.json; st.json = t
	t = car_entry; car_entry = st.entry; st.entry = t
	t = car_team; car_team = st.team; st.team = t
	t = view; view = st.view; st.view = t
	t = lap; lap = st.lap; st.lap = t
	t = lap_start; lap_start = st.lap_start; st.lap_start = t
	t = lap_times; lap_times = st.lap_times; st.lap_times = t
	t = best_lap; best_lap = st.best_lap; st.best_lap = t
	t = race_pos; race_pos = st.race_pos; st.race_pos = t


## Players 3 and 4's views: their cameras, cull masks and camera cuts, and the lights' sets of views 3 and 4 (every
## car's) and of views 1 and 2 (players 3 and 4's cars).
func _more_visuals() -> void:
	var cams := _cameras()
	for i in more.size():
		var st := more[i]
		var k := i + 2
		var incar := st.car.flags & 0x100 != 0 and state != 0
		st.cam.apply_to(st.camera, st.view.body_centre() if not incar else Vector3.INF, R4.basis_from(st.view.chassis_m).y)
		if not (state == 0 and frame < INTRO_END):
			_hood(st.camera, st.view, st.chase_back, incar or st.rear, st.cam)
		st.camera.cull_mask = _cull(k, incar)
		var m := [incar, st.chase_back, st.rear]
		if m != st.cam_mode:
			if not st.cam_mode.is_empty():
				st.camera.reset_physics_interpolation()
			st.cam_mode = m
		var cars_views: Array = [[car, view], [car2, view2]]
		for j in more.size():
			cars_views.append([more[j].car, more[j].view])
		for cv in cars_views:
			var own: bool = cv[0] == st.car
			(cv[1] as CarView).update_lights(cv[0], st.camera, own and incar, k, not own and _off(cv[1], k))
		for k2 in rival_views.size():
			rival_views[k2].update_lights(ai.rivals[k2], st.camera, false, k, _off(rival_views[k2], k))
		# player 3 or 4's car in views 1 and 2
		st.view.update_lights(st.car, cams[0], false, 0, _off(st.view, 0))
		st.view.update_lights(st.car, cams[1], false, 1, _off(st.view, 1))


## The fades: out of black over the first 30 frames, to black over the last 30 before the menu.
func _vs_fade() -> void:
	var level := 0
	if state == 0 and frame < 0x1e:
		level = (0x1e - frame) * 10
	elif state >= 4 and finish_frame >= 0:
		var left := AFTER_END - (frame - finish_frame)
		if left < 0x1e:
			level = (0x1e - maxi(left, 0)) * 10
	level = clampi(level, 0, 255)
	_fade.visible = level > 0
	if level > 0:
		(_fade.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
		_fade.color = Color8(level, level, level)


func _set_paused(on: bool) -> void:
	super._set_paused(on)
	if on and camera2:
		view2.reset_interpolation()
		camera2.reset_physics_interpolation()
		for st in more:
			st.view.reset_interpolation()
			st.camera.reset_physics_interpolation()


func _process(delta: float) -> void:
	_fit_views()
	_update_lamps(delta)   # (Race._process's: the headlights and tail lights on the course, every player's first)
	if _rival_cubes:
		_rival_cubes.step_frame(_env_cube, delta)
	if _reflections and reflections_rate >= 60:
		_reflections.step_frame(view.body_centre(true), _env_cube, delta)
		if _reflections2:
			_reflections2.step_frame(view2.body_centre(true), _env_cube, delta)
			view2.set_cube_centre(_reflections2.cube_centre)
		for st in more:
			if st.reflections:
				st.reflections.step_frame(st.view.body_centre(true), _env_cube, delta)
				st.view.set_cube_centre(st.reflections.cube_centre)


func _on_joy_changed(_device: int, _connected: bool) -> void:
	_assign_pads()


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_changed):
		Input.joy_connection_changed.disconnect(_on_joy_changed)
	if _split:
		get_viewport().disable_3d = false   # (the window's 3D back: the menus, the next race)
	super._exit_tree()
	PadRumble.devices = [-1, -2]   # (the one-player races': player 1's pads)
	WheelInput.port = 0
