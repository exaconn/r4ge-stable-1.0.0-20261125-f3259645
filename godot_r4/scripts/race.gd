## A race: course + player car (+ the 7 AI rivals of a Grand Prix), run at the original 30 Hz with Godot's physics
## interpolation smoothing the display. Race flow follows the time attack job (overlay 0660, rec_8011729c):
## frames 0-89 intro swing camera, countdown until frame 210, GO, then laps. In a Grand Prix the player starts
## from the last grid slot (FUN_8002293c(player, 0, 7)) and the rivals from slots 0-6.
class_name Race
extends Node3D

signal exit_requested

## Grand Prix laps of menu courses 1..8 (0x8009fadc[8 + course]; time attack and Extra Trial: LAPS_TA).
const LAPS_GP := [2, 3, 3, 3, 2, 3, 3, 6]
## Course names (the game's s_HELTER_SKELTER_800a19e8 table, 0x18 bytes each), by menu course.
const COURSE_NAMES := ["HELTER SKELTER", "OUT OF BLUE", "EDGE OF THE EARTH", "BRIGHTEST NITE", "WONDERHILL",
		"HEAVEN AND HELL", "PHANTOMILE", "SHOOTING HOOPS"]
## The song list (0x800a0e54: XA tracks, the titles at 0x800a0b14 + 32 XA) and the teams' playlists (by course).
const SONGS := [23, 14, 11, 20, 18, 12, 22, 16, 21, 19, 17, 13, 15, 24, 25]
const TEAM_SONGS := [[0, 3, 10, 7, 1, 11, 9, 13], [0, 8, 6, 2, 1, 11, 9, 13], [0, 3, 2, 10, 1, 12, 9, 13],
		[0, 3, 1, 10, 7, 12, 9, 13]]
const TEAM_NAMES := {"MMM": "Racing Club Micro Mouse Mappy", "PRC": "Pac Racing Club", "RTS": "Racing Team Solvalou",
		"DRT": "Dig Racing Team"}
const INTRO_END := 0x5a
## Render layer of the player's car (left out of the rear-view mirror, like FUN_8002e554(1)).
const PLAYER_LAYER := 2
const LAMPS := 8
const LAMP_SHOWN := 300.0   # metres: only the cars within that of the camera (drawn whole or simplified, LOD 0 / 1)
const LAMP_AT: Array[StringName] = [&"r4_lamp0", &"r4_lamp1", &"r4_lamp2", &"r4_lamp3", &"r4_lamp4", &"r4_lamp5", &"r4_lamp6",
		&"r4_lamp7", &"r4_lamp8", &"r4_lamp9", &"r4_lamp10", &"r4_lamp11", &"r4_lamp12", &"r4_lamp13", &"r4_lamp14",
		&"r4_lamp15"]
const LAMP_DIR: Array[StringName] = [&"r4_lamp0_dir", &"r4_lamp1_dir", &"r4_lamp2_dir", &"r4_lamp3_dir", &"r4_lamp4_dir",
		&"r4_lamp5_dir", &"r4_lamp6_dir", &"r4_lamp7_dir"]
const LAMP_COL: Array[StringName] = [&"r4_lamp0_col", &"r4_lamp1_col", &"r4_lamp2_col", &"r4_lamp3_col", &"r4_lamp4_col",
		&"r4_lamp5_col", &"r4_lamp6_col", &"r4_lamp7_col"]
const TAIL_AT: Array[StringName] = [&"r4_tail0", &"r4_tail1", &"r4_tail2", &"r4_tail3", &"r4_tail4", &"r4_tail5",
		&"r4_tail6", &"r4_tail7"]
const LAMP_MID := 10.0     # metres before a car: the middle of its beam, for the choice of the lit cars
const LAMP_FADE := 6.0     # a beam coming into the lit set or leaving it: 1/6 s
static var lighter_rival_lights := false   # OPTIONS > Fixes "Lighter rival lights" (CarLights.update offscreen)
static var headlight_beams := true   # OPTIONS > Video "Headlights" > 0
static var headlights := LAMPS       # ... its value: the cars whose headlights light the road (0 .. LAMPS)


## OPTIONS > Video "Headlights" (Settings video/headlights): at most `n` cars light the road, the player's first.
static func set_headlights(n: int) -> void:
	headlights = clampi(n, 0, LAMPS)
	headlight_beams = headlights > 0
static var far_colour := Vector3()   # the latest course's r4_far (CarPicker: put back after its own picture)
## Render layer 17: the rivals' headlights for the mirror and the reflections (CarLights.build_rear), not the race camera's.
const REAR_LAYER := 65536
## Rear-view mirror (FUN_80070a58 / FUN_80070788 / FUN_800709dc): a 128 x 32 window of the 320 x 240 screen at
## x 96, sliding from y -36 to 18 (+1 per frame) once the race clock passes 0x168, in the Grand Prix while racing;
## here only in the in-car view (where a mirror belongs) and if the menu option is on, with the projection H of the
## race view (the game: 320) and 160 wide (the game: 128), so that it shows more.
const MIRROR_H := 290.0
const MIRROR_RECT := Rect2(80, 0, 160, 32)
const MIRROR_WIDEN := 1.12                      # the mirror's field of view, a little wider than the game's
const MIRROR_SUPERSAMPLE := 2.0                 # its picture at twice the window's pixels (then MSAA)
const GO_FRAME := 0xd2
const ORBIT_DEADZONE := 0.15

var course_id := 1
var car_entry := "0018"
var manual := false
var start_in_car := false
var cue_scale := 1.0                # projection H / 290 of this frame (depth cue, ot_bias.gdshaderinc)
var chase_back := 0                 # chase view 0..2: "Chase" (the game's), "Chase 2", "Chase 3" (R4Camera.CHASE_BACK); 3 the hood (R4Camera.HOOD)
var mirror_enabled := true          # menu: the rear-view mirror at all
var reflections_in_race := false    # menu: the RRO reflection pass also while racing (not in the game)
var car_paint := -1                  # menu: paint colour (CarView.set_paint) of a decal-set car, -1 = none
var car_team := ""                   # menu: team of the car ("" = from the entry), a painted car being a decal-set one
var reflections_rate := 30           # menu: refreshes per second of the reflection cube, 60 / 30 / 15 (CarReflections)
var reflections_off := false         # OPTIONS "Reflection style" None: no reflection pass (no cube to render; the game's
                                     # horizon-picture style, PSX, no longer offered)
var show_fps := false               # menu: frames per second in the HUD
var demo := false
## Time attack MODE "BEST LAP" (not in the game; TimeAttackMenu): laps without end (laps() BEST_LAP_LAPS), each lap
## under the lap record kept at once (_save_best_lap: the race time is not), the race left from the pause.
var best_lap_mode := false
const BEST_LAP_LAPS := 999
## The time attack's top 10 of each course (not in the game; the Time Attack menu's table, top_records): "race" the
## game's laps' race times (_save_records), "lap" BEST LAP's, each run's best lap (kept as it improves: `_run`).
const TOP := 10
var _run := ""                       # this BEST LAP run (its top 10 entry replaced as its best lap improves)
## The main menu's DEMONSTRATION, as the game's (game mode 5: FUN_8005dc98 sets it up, FUN_8005e118 runs it):
## no player car (FUN_80038060 case 5 clears it), the 7 rivals alone (FUN_80046260(7)) on the course's demonstration
## setup (FUN_8004d940 mode 5: R4.BIN 845 + course, `demo_setup`), driving the 4 models of `demo_entries` (rival n:
## (n - 1) % 4); no intro, no countdown: the race is already on when it shows (DEMO_PREROLL frames run before), no
## race sound, only the music; the TV camera (FUN_8004448c mode 2) on one rival, the one 2 before every
## DEMO_SWITCH frames; no HUD, no records; DEMO_FRAMES or a button: a fade to black of 0x40 frames, the music fading
## out with it, the menu. Not in the game: DEMO_FRAMES 2 min 30 s (the game's 0xe10, 2 min), the music's fade.
var demonstration := false
## The lounge (OPTIONS > Game, Main): a demonstration as the main menu's background, in its own viewport; no key read
## (the menu's), the end of the demonstration going on to the next (exit_requested). Not in the game.
var lounge := false
var demo_entries: Array = []          # the 4 models (entries) of the demonstration
const DEMO_FRAMES := 4500
const DEMO_SWITCH := 0x1c2
const DEMO_PREROLL := 300
var _demo_follow := 0                 # the rival the camera follows (0..6)
var _demo_t := 0
var grand_prix := false   # 7 AI rivals (mode 1)
## Grand Prix field (FUN_8002fa98, FUN_8003224c): the player's car is car c (0..18) of a team and maker, entry
## 18 + (team * 4 + maker) * 20 + c; rival n (grid slot n, 1..7) drives car c of team 0x8009f600[team * 8 + n - 1],
## of the player's maker when it is the player's team, else of 0x8009f5fc[its team] (0x8009f5fc[the player's team]
## when that is the player's maker). Its AI setup is file 0x800a0454[course] + race + 30 (FUN_8004d940 mode 1), race
## = c - 1 for c 1..4, (c - 5) % 7 from 5 (0 for car 0), and the difficulty template the player's team's
## (FUN_80046260 case 0: _DAT_800ad6d8, game order DRT, MMM, PRC, RTS).
const GP_RIVAL_TEAMS := [[3, 2, 1, 0, 3, 2, 1], [3, 2, 0, 1, 3, 2, 0], [3, 1, 0, 2, 3, 1, 0], [2, 1, 0, 3, 2, 1, 0]]
const GP_TEAM_MAKER := [1, 3, 2, 0]
## Extra Trial (game mode 6, overlay 0666; menu mode 2): a duel against the extra car (slot 0x13) of the player's
## team and maker, `extra_rival`, on the course of EXTRA_TRIAL_COURSES; the player starts second (FUN_80038060 case
## 6: grid slot 1, one rival), on the time attack's laps (0x8009fadc[course]). The menu sets grand_prix (rivals,
## intro, announcer); the rival drives the course's Extra Trial AI setup (FUN_8004d940
## mode 6: R4.BIN 829 + 2 * course, `et_setup`) with its maker's template (FUN_80046260 case 5; here the fastest, all the time), much faster than the
## Grand Prix ones (HELTER SKELTER: top speed 1533 against 1015-1299).
var extra_trial := false
var extra_rival := ""        # car entry of the rival
## DEBUG's Custom Race (an addition, with grand_prix): custom_laps laps, custom_cars cars in all (the player last on
## the grid, behind custom_cars - 1 rivals), the rivals on the Grand Prix team template custom_level (0 Easy MMM, 1
## Normal PRC, 2 Hard RTS, 3 Expert DRT); no records kept.
var custom := false
var custom_laps := 3
var custom_cars := 8
var custom_level := 1
const CUSTOM_TEMPLATES := [1, 2, 3, 0]   # custom_level -> the AI templates' team (game order DRT, MMM, PRC, RTS)
## Custom Race: the rivals' pace. A course's Grand Prix setups are made for its stage's cars (DebugMenu.COURSE_STAGE)
## and for the course (rival 1 at 82 % of its stage's cars' top speed on HELTER SKELTER, ~60 % on BRIGHTEST NITE where
## they never reach it): here the setup (custom_speed, _scaled_setup: the rivals' top and shift speeds; the rubber band
## and the start boost as the Grand Prix's) is scaled by the player's car's top speed over the course's stage's cars' mean (STAGE_TOP_KMH: the
## team cars, extras aside), times CUSTOM_BOOST[custom_level] (Easy: the Grand Prix's pace for that car; Expert: rival 1
## at about the car's own top speed on HELTER SKELTER).
const STAGE_TOP_KMH := [169.0, 192.0, 215.0, 305.0]
const CUSTOM_BOOST := [1.0, 1.07, 1.12, 1.14]
## Custom Race: the rubber band's reach by level (_scaled_setup): the templates it blends the rivals' records towards
## brought that much of the way from rival 1's record (1: the Grand Prix's; Expert, its rivals already at the car's
## pace: half, a rival passed no longer leaps back past the player).
const CUSTOM_RUBBER := [1.0, 1.0, 1.0, 0.5]
# the level's rivals quicker without a higher top speed: their gears' acceleration (words 4-9) and their turn rate in
# the bends (turn_cap, word 16, FUN_80047ff0) times this (Easy as the Grand Prix)
const CUSTOM_GRIP := [1.0, 1.1, 1.2, 1.3]
var extra_maker := 0         # maker of the race (0 Assoluto .. 3 Age Solo): the game's AI template
## 0x80117098 (overlay 0666): Extra Trial course per [team][maker] (game team order DRT, MMM, PRC, RTS; makers
## Assoluto, Lizard, Terrazi, Age Solo), menu indices turned into courses by 0x8009f828 (FUN_800332ac); as R4.BIN
## course entries (1 HELTER SKELTER .. 15 SHOOTING HOOPS)
const EXTRA_TRIAL_COURSES := {"DRT": [11, 9, 11, 11], "MMM": [1, 1, 1, 3], "PRC": [13, 13, 15, 13],
		"RTS": [7, 5, 5, 5]}
## 0x8009fadc[course] outside the Grand Prix (time attack, Extra Trial)
const LAPS_TA := [3, 3, 3, 3, 3, 3, 3, 6]

var path: CoursePath
var car: CarPhysics
var cam := R4Camera.new()
var pad := PadInput.new()
var car_json: Dictionary
var announcer: Announcer
var intro: RaceIntro                # Grand Prix scripted intro (state 0), null in time attack
var replay: RaceReplay
var secret := false                 # F3: the hidden runner of HEAVEN AND HELL (Grand Prix, armed before GO)

var frame := 0          # _DAT_800f2f94
var state := 0          # _DAT_800ff860
var lap := 0
var lap_start := 0
var race_start := 0
var lap_times: Array[int] = []
var finish_laps: Array[int] = []      # the laps of the race run (the replay runs them again)
var best_lap := -1
var finish_frame := -1
var new_lap_record := false          # the finish set a new lap / race record (the result page tells it)
var new_total_record := false
var finish_pos := 0                 # the player's place on crossing the finish line (the Grand Prix season reads it)
var finish_time := -1               # frames from GO to the finish line (-1: not finished)
## Records (FUN_8003cfbc / FUN_8003c740), per course, in the game's milliseconds (FUN_8002b9d0, without its random
## 0-31 ms): the lap record (_DAT_800f4e24, from 0x800acde0 in time attack, 0x800f3cb0 in a Grand Prix), which the
## "best lap" call beats, and in time attack the best race time (0x800f4e98) and the record lap's three split times
## (0x800f39e8). Kept in RECORDS (the game: the memory card), saved at the finish; the first time, EXE 0x8009ebe0
## (RECORD_LAP_MS; race time (lap - 765) x laps + laps x 1000 + 765, the three splits = the lap record). The Extra
## Trial keeps the race's own best lap.
const RECORDS := "user://records.cfg"
const RECORD_LAP_MS := [[85765, 88765, 86765, 78765, 112765, 88765, 41765, 40765],     # Grand Prix
		[84765, 92765, 90765, 94765, 111765, 102765, 49765, 60765]]                     # time attack
var record_lap_ms := -1
## Time attack split times (FUN_8003c740, drawn by FUN_8003c4b4): the lap in thirds (0x8010c270: lap length / 3,
## 2 / 3, 1); at 1/3 and 2/3 and on the line, the time of this lap there against the record lap's, shown 60 frames
## (with the call 0x15 faster / 0x16 slower at the two thirds).
var splits_best: Array = []         # 0x8010c228
var splits_now: Array = []          # 0x8010c250: this lap's (the third being driven: its running time)
var split := 2                      # _DAT_8010c25c: the third being driven
var split_show := 0                 # _DAT_8010c244: frames the last split stays shown
var split_last := 0                 # _DAT_8010c234
var split_time := 0                 # _DAT_8010c238
var split_ref := 0                  # _DAT_8010c23c
var split_record := false           # the split shown is the line of a new lap record: NEW RECORD, not the gap

var camera: Camera3D
var sky: Node3D
var _sky_pano: MeshInstance3D
var _f3_down := false
var mirror_y := -0x24              # _DAT_800f4e90
var _mirror_armed := false         # _DAT_8010e860
var _mirror_shown := false         # the mirror on screen (_mirror_step; the hood view's orbit: none then)
var _reflections: CarReflections   # surroundings of the player's car for the bodywork reflections
var _env_cube := false            # the modern reflection pass shows (its cube is rendered)
var _rival_cubes: RivalCubes       # the nearest rivals' own cubes
var _mirror_vp: SubViewport
var _mirror_cam: Camera3D
var _mirror_eye: Camera3D              # the hood view: the in-car eye, placed for the mirror, drawing nothing
var _mirror_eye_at := R4Camera.new()
var _lamp_cars: Array = []                # Race._update_lamps: the car of each beam slot (null: none)
var _lamp_fade := PackedFloat32Array()     # and its level, fading in and out
var _lamp_pitch := PackedFloat32Array()   # each beam slot's pitch, smoothed (LAMP_PITCH_TIME)
## The beam's pitch follows the body's through a low-pass of this time constant (s): not every dip and rebound of the
## suspension (the beam's cut-off swept the road to and fro), the climbs and descents all the same.
const LAMP_PITCH_TIME := 0.35
var _lamp_eye := Vector3.INF               # the camera's last place (a jump: a cut)
var _mirror_rel := Basis.IDENTITY      # FUN_8006e4d0: RotX(2 car+0x1ac) RotY(0x800), in the view's frame
var _mirror_rel_prev := Basis.IDENTITY
var sky_fade := 0                   # FUN_80017cb8 IR0 of this frame (0..4096)
var view := CarView.new()
var actors: CourseActors   # scripted course objects (child 007)
var course_json: Dictionary
var ai: RivalAI
var rival_views: Array[CarView] = []
var rival_models: Array = []   # [car.json, entry] of each rival (rival n: rival_models[n - 1])
var race_pos := 1         # running order of the player (Grand Prix)
var _front_cam := OS.get_cmdline_user_args().has("--frontcam")
var _look_actor := -1
var matid := false          # debug view: one flat colour per course material (F2)
var _f2_down := false
const TexShiftPanel := preload("res://scripts/tex_shift_panel.gd")
const SafeConfig := preload("res://scripts/safe_config.gd")   # the player's files read and written safely
var tex_panel: TexShiftPanel   # F9: a course material's textures shift (DEBUG mode)
var _f12_down := false
var _look_dist := 60.0
var _look_at: Array = []
var hud: RaceHud
## Pause (overlay 0659 FUN_80114a38: Start toggles _DAT_800f4e18; the race, its clock and the sounds stop).
const PAUSE_ITEMS := ["CONTINUE", "RETRY", "OPTIONS", "EXIT"]   # OPTIONS: the menu's panel (not in the game)
signal options_requested
var in_options := false     # the OPTIONS panel is open over the pause (Main)
var _pause_hold := 0        # ticks the pause ignores the pad after the panel closes (the closing press)
var paused := false
var pause_sel := 0          # _DAT_800f318c
var audio: RaceAudio
var _rear_view := false
var _following := false             # the camera on the player's car this frame (cam.follow: the hood view applies)
var _hood_moved := false            # the hood camera moved (keypad): saved once let go
var _hood_slot_down := false        # keypad 7 or 9 held
var _cam_mode := []   # [in-car, chase view, rear view] last placed: a change is a cut, not a glide (_update_visuals)
var _fade: ColorRect                # full-screen fade tile (FUN_800207d4)
var _warm := 0                      # ticks held behind the black at the start (_warm_hold)
var _warm_done := false
var _last_delta := 0.0              # the last frame's time (_process), seconds
const WARM_MIN := 6
const WARM_MAX := 30
const WARM_SLOW_MS := 25.0
var _exit_fade := -1                # _DAT_800ac788 in the replay: frames to the menu (fade to black), -1 = none
var music_fade_in := 0.0   # s: the first music fades in (the lounge, the main menu opened: Main), not in the game
var held := false   # built but not started (behind the loading screen): release() starts it
var music_track := "auto"   # "auto" (by course), "" (none), a file of data/sound/music/tracks.json or a player's file (its whole path)
var music_shuffle := false  # OPTIONS > Music: the race's songs at random, one after the other
var _music_key := MusicKey.new()
var song_title := ""        # the song playing (_play_song; the HUD's bottom left, RaceHud.update)
var _shuffled: Array[Dictionary] = []   # the order R1 follows when shuffled, drawn once for the race
var replay_track := "auto"  # the replay's music: "auto" (the game's), "" (none) or a file
var season_race := -1        # the Grand Prix season's race (0..7), -1 elsewhere
var gp_first_try := false   # its first try: the course's speech over the intro (FUN_80059470), the music after it
var _random_song := -1       # RANDOM PLAY: the XA track drawn for this race
var _speech := false        # the speech is playing (over the intro)
var _music_at_go := false   # the music starts at GO (the countdown over), as the original's
var _music_from := -1.0     # where it starts again after a restart (-1: from its start)


func _ready() -> void:
	# held: built behind the loading screen (Main, RaceLoading), started by release()
	process_mode = Node.PROCESS_MODE_DISABLED if held else Node.PROCESS_MODE_PAUSABLE
	set_matid(OS.get_cmdline_user_args().has("--matid"))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--lookactor="):
			var w := arg.substr(12).split(",")
			_look_actor = int(w[0])
			if w.size() > 1:
				_look_dist = float(w[1])
		elif arg.begins_with("--lookat="):
			# debug: camera at eye, looking at target, both in course geometry units (--lookat=tx,ty,tz,ex,ey,ez)
			var w := arg.substr(9).split(",")
			_look_at = [Vector3(float(w[0]), -float(w[1]), -float(w[2])) * R4.UNIT,
					Vector3(float(w[3]), -float(w[4]), -float(w[5])) * R4.UNIT]
	_hood_at_start()
	R4.load_tables()
	PadInput.setup_actions()
	# course.json read once: the path, then the world (_build_world)
	course_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/courses/course_%04d/course.json" % course_id))
	path = CoursePath.from_json(course_json)
	car_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % car_entry))
	_build_world()
	# F9 (DEBUG mode): a course material's own textures shift (TexShiftPanel), its values in the shaders' table
	TexShiftPanel.apply(course_id)
	tex_panel = TexShiftPanel.new()
	tex_panel.race = self
	add_child(tex_panel)
	_build_car()
	camera = Camera3D.new()
	camera.fov = R4Camera.FOV_DEG
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.2
	camera.far = 6000.0
	camera.cull_mask = 0xfffff & ~REAR_LAYER
	add_child(camera)
	camera.current = true
	hud = RaceHud.new()
	hud.show_fps = show_fps
	add_child(hud)
	var st := get_node_or_null("/root/Settings")
	if not lounge and st != null and st.debug:
		add_child(StutterLog.new(self))   # (a diagnosis, debug mode only: user://stutters.txt, at the race's end)
	_build_mirror()
	var fl := CanvasLayer.new()
	fl.layer = 8   # over the HUD (the game links its tile at the front of the ordering table)
	add_child(fl)
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.material = CanvasItemMaterial.new()
	# black from the start: the frames drawn before the first physics tick placed the camera (still at the world's
	# origin, under the course) stay hidden; the race's own fade-in (state 0, _step_fade) takes over
	(_fade.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
	_fade.color = Color.WHITE
	_fade.visible = true
	fl.add_child(_fade)
	_reflections = CarReflections.new()
	add_child(_reflections)
	_reflections.build(0xfffff & ~PLAYER_LAYER & ~TRAIL_LAYER)
	_reflections.rate = reflections_rate
	_rival_cubes = RivalCubes.new(self)
	_rival_cubes.full = lounge
	add_child(_rival_cubes)
	restart()


## A held race started (the loading screen gone).
func release() -> void:
	held = false
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _build_world() -> void:
	# the material names are VRAM positions (tpage, CLUT): every course reuses them with its own images
	_ps1_cache.clear()
	_matid_names.clear()
	_matid_ids.clear()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.45, 0.5)
	e.ambient_light_energy = 1.0
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	# no Godot fog: the PS1 shaders depth-cue toward the course's far colour (global r4_far)
	e.fog_enabled = false
	env.environment = e
	add_child(env)
	var dir := "res://data/courses/course_%04d/" % course_id
	var d := course_json
	var far: Array = d.get("far_colour", [0, 0, 0])
	far_colour = Vector3(far[0], far[1], far[2]) / 255.0
	RenderingServer.global_shader_parameter_set("r4_far", far_colour)
	var course := Node3D.new()
	course.name = "Course"
	course.scale = Vector3.ONE * R4.UNIT
	add_child(course)
	add_chunks(course, dir, course_id, d)
	# the sprites cut on the same grid (a sprite's vertices all at its origin: its two triangles in one cell)
	var boards := _billboards(dir + "course_%04d_billboards.json" % course_id, dir + "course_%04d_tex/" % course_id)
	if boards.mesh == null:
		course.add_child(boards)
	else:
		var bm: Array[ArrayMesh] = [boards.mesh as ArrayMesh]
		for cell: Array in _cells(bm, cell_size()):
			var bmi := MeshInstance3D.new()
			bmi.name = "Billboards"
			bmi.mesh = cell[0]
			bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# the vertices move with the camera: the culling box grown by the largest sprite
			var box := (cell[1] as AABB).grow(1500.0)
			bmi.custom_aabb = box
			bmi.set_meta("cell_radius", box.size.length() * 0.5 * R4.UNIT)
			course.add_child(bmi)
			_set_draw_distance(bmi)
		boards.free()   # (its mesh's surfaces copied into the cells; never in the tree)
	actors = CourseActors.new()
	add_child(actors)
	actors.build(dir, course_id, d)
	actors.prepare()   # (every actor built now: none at its first showing, a stutter)
	sky = build_sky(dir, course_id)
	_sky_pano = sky.get_child(1)
	sky.visible = not OS.get_cmdline_user_args().has("--nosky")
	add_child(sky)


## The polygons of a course under `to` (Node3D at R4.UNIT's scale), cut on a grid (_cells).
static func add_chunks(to: Node3D, dir: String, id: int, d: Dictionary) -> void:
	load_barriers(id)
	# (debug --unmerged: one surface and material a material name, as before the merge, to compare)
	var unmerged := OS.get_cmdline_user_args().has("--unmerged")
	var pages := {} if unmerged else _course_pages(dir, id, d)
	if unmerged:
		_pages = {}
		_pages_id = -1
	var merged: Array[ArrayMesh] = []
	var keys: Array = []
	for ch in d["chunks"]:
		# binary chunk (tools/godot_course.py): vertex colour alpha = the polygons' ordering-table bias
		var res := R4Mesh.load_mesh(dir + ch["file"], true, true)
		if unmerged:
			var names: Array = res[1]
			for i in names.size():
				var nm: String = names[i]
				(res[0] as ArrayMesh).surface_set_material(i, _ps1_material(nm, AssetPath.res(dir + "course_%04d_tex/" % id + nm.substr(0, 13) + ".png"), false))
			var mi := MeshInstance3D.new()
			mi.mesh = res[0]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			to.add_child(mi)
		else:
			var k: Array = []
			merged.append(_merged_chunk(res[0], res[1], pages, dir, id, ch.get("runs", {}), k))
			keys.append(k)
	# the merged chunks cut again on a grid (_cells): pieces of the course of their own place, culled one by one
	# (out of the view, beyond the draw distance)
	for cell: Array in _cells(merged, cell_size()):
		var mi := MeshInstance3D.new()
		mi.name = "Cell"
		mi.mesh = cell[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("cell_radius", (cell[1] as AABB).size.length() * 0.5 * R4.UNIT)
		to.add_child(mi)
		_set_draw_distance(mi)
	# the materials' own textures shifts (F9: TexShiftPanel) by the ids just given
	TexShiftPanel.apply(id)


## The custom channels' formats of a surface format (to make a surface of the same layout).
static func _custom_format(fmt: int) -> int:
	var out := 0
	for c in 4:
		var sh := Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS
		out |= fmt & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << sh)
	return out


## OPTIONS > Fixes, "Scenery draw distance" (Settings fixes/draw_distance_m, draw_scale = metres / DRAW_GAME_M; not in the game's terms: it drops the polygons
## beyond an ordering-table depth of 448 << 5, 14336 geometry units, 287 m ahead): the course's cells and sprites
## hidden beyond DRAW_GAME_M times this (Godot's visibility range, from each camera: the mirror's and the
## reflections' too), the cell's half size added (a cell shows as long as a part of it may be in range); 0: no limit.
const DRAW_GAME_M := 14336.0 * R4.UNIT
static var draw_scale := 2.0


static func _set_draw_distance(gi: GeometryInstance3D) -> void:
	var r: float = gi.get_meta("cell_radius", 0.0)
	gi.visibility_range_end = 0.0 if draw_scale <= 0.0 else DRAW_GAME_M * draw_scale + r


## The draw distance (draw_scale) changed: the course's cells and sprites of this race again.
func apply_draw_distance() -> void:
	var c := get_node_or_null("Course")
	if c == null:
		return
	for n in c.get_children():
		if n is GeometryInstance3D and n.has_meta("cell_radius"):
			_set_draw_distance(n)


## The course's cells (not in the game, which draws its sections from per-block visibility lists): CELL_M metres
## square on the ground (debug: --cell=M), each triangle in the cell of its middle, each material its surface.
const CELL_M := 256.0   # (measured on WONDERHILL: 64 m and 128 m cells more draw calls than the chunks, 256 m fewer)


static func cell_size() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cell="):
			return maxf(float(a.substr(7)), 8.0)
	return CELL_M


## [mesh, AABB (mesh units), key] a cell of `meshes`' triangles; the surfaces of a material (the same ShaderMaterial,
## the same format) of every mesh together in each cell. `keys` (else the grid): keys[mesh][surface] the key (the
## section) of each of its triangles, a PackedInt32Array, the triangles of a key together whatever their place.
static func _cells(meshes: Array[ArrayMesh], cell_m: float, keys: Array = []) -> Array:
	var cs := cell_m / R4.UNIT
	var tris := {}      # cell (Vector2i, or the int key) -> {material slot -> PackedInt32Array of [source, first vertex]}
	var slots: Array = []   # [material, format, [source arrays...]]
	var slot_of := {}
	for mi in meshes.size():
		var m := meshes[mi]
		var mk: Array = keys[mi] if not keys.is_empty() else []
		for i in m.get_surface_count():
			var sk: PackedInt32Array = mk[i] if i < mk.size() else PackedInt32Array()
			var mat := m.surface_get_material(i)
			var fmt := m.surface_get_format(i)
			var key := "%d %d" % [mat.get_instance_id() if mat else 0, fmt]
			if not slot_of.has(key):
				slot_of[key] = slots.size()
				slots.append([mat, fmt, []])
			var slot: int = slot_of[key]
			var srcs: Array = slots[slot][2]
			var src := srcs.size()
			var a := m.surface_get_arrays(i)
			srcs.append(a)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for t in range(0, v.size() - 2, 3):
				var k: Variant
				if not keys.is_empty():
					k = sk[t / 3] if t / 3 < sk.size() else -1
				else:
					var c := (v[t] + v[t + 1] + v[t + 2]) / 3.0
					k = Vector2i(floori(c.x / cs), floori(c.z / cs))
				if not tris.has(k):
					tris[k] = {}
				var per: Dictionary = tris[k]
				if not per.has(slot):
					per[slot] = PackedInt32Array()
				var lst: PackedInt32Array = per[slot]
				lst.append(src)
				lst.append(t)
				per[slot] = lst
	var out := []
	for k: Variant in tris:
		var mesh := ArrayMesh.new()
		var box := AABB()
		var first := true
		var per: Dictionary = tris[k]
		for slot: int in per:
			var lst: PackedInt32Array = per[slot]
			var srcs: Array = slots[slot][2]
			var a0: Array = srcs[lst[0]]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			for att in Mesh.ARRAY_MAX:
				if a0[att] == null or att == Mesh.ARRAY_INDEX or att == Mesh.ARRAY_TANGENT:
					continue   # (no tangents: the course shaders do not read them)
				# the attribute's values a vertex (4 for the custom channels, 1 for the rest)
				var w := 4 if att >= Mesh.ARRAY_CUSTOM0 and att <= Mesh.ARRAY_CUSTOM3 else 1
				var dst: Variant = (a0[att] as Variant).duplicate()
				dst.resize(lst.size() / 2 * 3 * w)
				var o := 0
				for e in range(0, lst.size(), 2):
					var sa: Variant = (srcs[lst[e]] as Array)[att]
					var t := lst[e + 1] * w
					for j in 3 * w:
						dst[o] = sa[t + j]
						o += 1
				arrays[att] = dst
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, _custom_format(slots[slot][1]))
			mesh.surface_set_material(mesh.get_surface_count() - 1, slots[slot][0])
			for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				if first:
					box = AABB(p, Vector3.ZERO)
					first = false
				else:
					box = box.expand(p)
		out.append([mesh, box, k])
	return out


## The texture pages of a course (course_NNNN_tex/tpXXXX_clXXXX.png, 256 x 256) in one array for the merged chunks
## (ps1_course.gdshaderinc `paged`): {"array": Texture2DArray, "layer": {page name: layer}}. Kept for the course
## shown (the menus' scene reuses its own).
static var _pages := {}
static var _pages_id := -1


static func _course_pages(dir: String, id: int, d: Dictionary) -> Dictionary:
	if _pages_id == id and not _pages.is_empty():
		return _pages
	var names: Array[String] = []
	for ch in d["chunks"]:
		for nm: String in R4Mesh.surface_names(dir + ch["file"]):
			if not nm.substr(0, 13) in names:
				names.append(nm.substr(0, 13))
	# the sprites' pages too (_billboards)
	var bj := dir + "course_%04d_billboards.json" % id
	if FileAccess.file_exists(bj):
		var bd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(bj))
		for nm: String in bd:
			if not nm.ends_with("_glow") and not nm.substr(0, 13) in names:
				names.append(nm.substr(0, 13))
	var images: Array[Image] = []
	var layer := {}
	for nm in names:
		# the picture read from its file when there is one (the editor, the data rebuilt from the disc): 160 ms for
		# 270 pages, its transparent texels as they are (ps1_course discards them); else the imported texture's, sent
		# to the GPU and read back (400 ms)
		var p := AssetPath.of(dir + "course_%04d_tex/" % id + nm + ".png")
		var img: Image = RawAssets.image(p, false) if FileAccess.file_exists(p) else null
		if img == null:
			var tex: Texture2D = AssetPath.res(p)
			if tex == null:
				continue
			img = tex.get_image()
		img.convert(Image.FORMAT_RGBA8)
		layer[nm] = images.size()
		images.append(img)
	var arr := Texture2DArray.new()
	if not images.is_empty():
		arr.create_from_images(images)
	_pages = {"array": arr, "layer": layer}
	_pages_id = id
	return _pages


## A chunk's surfaces (one a material: tpXXXX_clXXXX[_wXXXXX][_bar][_occ | _hid]) merged into one a shader group
## (normal / _occ / _hid, barrier or not: _paged_material): each vertex carrying its material's page layer, texture
## window and debug id in CUSTOM2. A chunk of 30 surfaces or so (30 draw calls) becomes 1 to 6.
const PAGED_FORMAT := R4Mesh.UV_RECT_FORMAT | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)


## `runs` (course.json, a chunk's): {surface name: [[section, triangles], ...]}; `keys` (given): filled with the
## section of each triangle of each surface made (_cells' keys).
static func _merged_chunk(src: ArrayMesh, names: Array, pages: Dictionary, dir: String, id: int, runs := {},
		keys: Array = []) -> ArrayMesh:
	var groups := {}   # group key -> [vertex, normal, uv, colour, uv rect, page info]
	var group_keys := {}   # group key -> PackedInt32Array, the section of each triangle
	var order: Array[String] = []
	var layers: Dictionary = pages["layer"]
	var out := ArrayMesh.new()
	for i in names.size():
		var nm: String = names[i]
		var page := nm.substr(0, 13)
		if not layers.has(page):
			# (a page missing from the array: its own material, as before)
			var a0 := src.surface_get_arrays(i)
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a0, [], {}, R4Mesh.UV_RECT_FORMAT)
			out.surface_set_material(out.get_surface_count() - 1, _ps1_material(nm, AssetPath.res(dir + "course_%04d_tex/" % id + page + ".png"), false))
			keys.append(_run_keys(runs.get(nm, [])))
			continue
		var key := ("bar" if is_barrier(nm) else "") + ("_occ" if nm.ends_with("_occ") else "_hid" if nm.ends_with("_hid") else "")
		if not groups.has(key):
			groups[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray(),
					PackedFloat32Array(), PackedFloat32Array()]
			order.append(key)
			group_keys[key] = PackedInt32Array()
		var g: Array = groups[key]
		var gk: PackedInt32Array = group_keys[key]
		gk.append_array(_run_keys(runs.get(nm, [])))
		group_keys[key] = gk
		var a := src.surface_get_arrays(i)
		var n: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		# (a packed array out of an Array is a copy: each written back)
		var gv: PackedVector3Array = g[0]
		gv.append_array(a[Mesh.ARRAY_VERTEX])
		g[0] = gv
		var gn: PackedVector3Array = g[1]
		gn.append_array(a[Mesh.ARRAY_NORMAL])
		g[1] = gn
		var gu: PackedVector2Array = g[2]
		gu.append_array(a[Mesh.ARRAY_TEX_UV])
		g[2] = gu
		var gc: PackedColorArray = g[3]
		gc.append_array(a[Mesh.ARRAY_COLOR])
		g[3] = gc
		var gr: PackedFloat32Array = g[4]
		gr.append_array(a[Mesh.ARRAY_CUSTOM1])
		g[4] = gr
		var w := 0
		var k := nm.find("_w")
		if k >= 0:
			w = nm.substr(k + 2, 5).hex_to_int()
		var info := PackedFloat32Array([float(layers[page]), float(w), float(_matid_of(nm)), 0.0])
		var pi: PackedFloat32Array = g[5]
		for j in n:
			pi.append_array(info)
		g[5] = pi
	for key in order:
		var g: Array = groups[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g[0]
		arrays[Mesh.ARRAY_NORMAL] = g[1]
		arrays[Mesh.ARRAY_TEX_UV] = g[2]
		arrays[Mesh.ARRAY_COLOR] = g[3]
		arrays[Mesh.ARRAY_CUSTOM1] = g[4]
		arrays[Mesh.ARRAY_CUSTOM2] = g[5]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, PAGED_FORMAT)
		out.surface_set_material(out.get_surface_count() - 1, _paged_material(key, pages["array"]))
		keys.append(group_keys[key])
	return out


## [[section, triangles], ...] as the section of each triangle.
static func _run_keys(runs: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for r: Array in runs:
		for j in int(r[1]):
			out.append(int(r[0]))
	return out


## The debug view's id of a course material name (F2: matid_at), given once.
static var _matid_ids := {}


## The course materials' names of the debug view, id - 1 -> name (TexShiftPanel.apply).
static func matid_names() -> Array[String]:
	return _matid_names


static func _matid_of(nm: String) -> int:
	if not _matid_ids.has(nm):
		_matid_names.append(nm)
		_matid_ids[nm] = _matid_names.size()
	return _matid_ids[nm]


## The shared material of a merged chunks' group ("", "_occ", "_hid", "bar", "bar_occ", "bar_hid"): the course
## shader of _ps1_material, `paged` on the course's pages.
static func _paged_material(key: String, pages: Texture2DArray) -> ShaderMaterial:
	var ck := "@paged%d%s" % [pages.get_instance_id(), key]
	if _ps1_cache.has(ck):
		return _ps1_cache[ck]
	_ps1_material("", null, false)   # (the shaders loaded)
	var barrier := key.begins_with("bar")
	var sm := ShaderMaterial.new()
	if barrier:
		sm.set_meta("barrier", true)
	sm.shader = _sided(_occ_shader if key.ends_with("_occ") else _hid_shader if key.ends_with("_hid") else _ps1_shader,
			barrier)
	sm.set_shader_parameter("paged", true)
	sm.set_shader_parameter("pages", pages)
	if key.ends_with("_hid"):
		# over the crossed walls, the hillside still hides the ones far behind it
		var far := sm.duplicate() as ShaderMaterial
		far.shader = _sided(_hid_far_shader, barrier)
		sm.next_pass = far
	_ps1_cache[ck] = sm
	return sm


## The sky of a course: its dome and, child 1, its horizon panorama (the menus' reflections take SHOOTING HOOPS').
static func build_sky(dir: String, id: int) -> Node3D:
	var n := Node3D.new()
	n.name = "Sky"
	var smi := MeshInstance3D.new()
	# dome (sky_glow) and horizon panorama (tools/godot_course.py export_sky)
	var sres := R4Mesh.load_mesh(dir + "course_%04d_sky.bin" % id, true)
	var snames: Array = sres[1]
	for i in snames.size():
		var nm: String = snames[i]
		var f := dir + "course_%04d_sky_tex/" % id + nm.trim_suffix("_sub") + ".png"
		var tex: Texture2D = AssetPath.res(f) if AssetPath.exists(f) else null
		if nm.ends_with("_sub"):
			# cloud bands, subtracted from the sky (PS1 ABR mode 2)
			var sub := ShaderMaterial.new()
			sub.shader = preload("res://shaders/ps1_sky_sub.gdshader")
			sub.set_shader_parameter("page", tex)
			(sres[0] as ArrayMesh).surface_set_material(i, sub)
		else:
			(sres[0] as ArrayMesh).surface_set_material(i, _ps1_material(nm, tex, true))
	# the horizon panorama (child 001 object 2, the only opaque textured sky surfaces) in its own mesh: some
	# courses draw it only on part of the lap (FUN_80017cb8, course.json 'sky')
	var dome := ArrayMesh.new()
	var pano := ArrayMesh.new()
	var src: ArrayMesh = sres[0]
	for i in snames.size():
		var nm: String = snames[i]
		var dst := pano if nm.begins_with("tp") and not nm.ends_with("_sub") else dome
		var fmt := 0   # keep the custom channel formats (uv_rect in CUSTOM1)
		for c in 4:
			var sh := Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS
			fmt |= src.surface_get_format(i) & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << sh)
		dst.add_surface_from_arrays(src.surface_get_primitive_type(i), src.surface_get_arrays(i), [], {}, fmt)
		dst.surface_set_material(dst.get_surface_count() - 1, src.surface_get_material(i))
	smi.mesh = dome
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(smi)
	var pmi := MeshInstance3D.new()
	pmi.mesh = pano
	pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(pmi)
	n.scale = Vector3.ONE * R4.UNIT * 60.0
	return n


func _build_car() -> void:
	var env_page: Texture2D = AssetPath.res("res://data/courses/course_%04d/course_%04d_env.png" % [course_id, course_id])
	if demonstration:
		# the demonstration's player car is never shown (place(.., hidden), out of sight): nothing of it built (its
		# meshes, materials and lights were about 300 ms of the lounge's switch from one demonstration to the next)
		view.build_bare(course_json)
	else:
		view.build(car_json, car_entry, self, course_json)
		view.build_lods()   # (the replay: every car by its distance)
		view.set_paint(car_paint)
		view.set_layer(PLAYER_LAYER)
		view.set_env_style(false, env_page)
		view.set_env_off(reflections_off)
	if not grand_prix:
		_trails_view_space()
		return
	rival_models = _pick_rival_models()
	if OS.get_cmdline_user_args().has("--printsetup"):
		print("setup course %d laps %d gp race %d template %d extra trial %s rivals %s" % [course_id, laps(), gp_race(),
				team_index(), extra_trial,
				rival_models.map(func(m): return m[0]["name"] + " " + m[1])])
	for n in range(1, rival_count() + 1):
		var m: Array = rival_models[(n - 1) % rival_models.size()]
		var v := CarView.new()
		v.rival = true
		v.build(m[0], m[1], self, course_json)
		v.build_lods()
		v.set_env_style(false, env_page)
		v.set_env_off(reflections_off)
		v.lights.build_rear(REAR_LAYER)
		rival_views.append(v)
	_trails_view_space()


## The cars' light trails in the race camera's view space, on TRAIL_LAYER (CarLights.trails_in_view_space): neither the
## mirror nor the reflections see them (screen effects of the race camera); the VS BATTLE keeps its own per view.
const TRAIL_LAYER := 32   # (layer 6: the VS BATTLE's first view's lights, VsRace.LIGHT_LAYERS; free in a race)


func _trails_view_space() -> void:
	if self is VsRace:
		return
	for v: CarView in [view] + rival_views:
		if v and v.lights and v.lights.overlay:
			v.lights.trails_in_view_space(TRAIL_LAYER)


## Rival cars (Extra Trial: the extra car alone; Grand Prix: GP_RIVAL_TEAMS / GP_TEAM_MAKER, car c of the player).
func _pick_rival_models() -> Array:
	var entries: Array = [extra_rival] if extra_trial else []
	if demonstration:
		entries = demo_entries.duplicate()
	elif not extra_trial:
		var k := gp_slot()
		var team := k / 80
		var maker := k / 20 % 4
		for n in 7:
			var rt: int = GP_RIVAL_TEAMS[team][n]
			var rm: int = maker if rt == team else GP_TEAM_MAKER[rt]
			if rt != team and rm == maker:
				rm = GP_TEAM_MAKER[team]
			entries.append("%04d" % (18 + (rt * 4 + rm) * 20 + k % 20))
	var jsons := {}
	var out := []
	for e: String in entries:
		if not jsons.has(e):
			jsons[e] = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % e))
		out.append([jsons[e], e])
	return out


## The player's car as (team * 4 + maker) * 20 + car (the decal set 338-657 repeats the layout 320 further).
func gp_slot() -> int:
	return posmod(int(car_entry) - 18, 320)


## GP race index of the course's setups (FUN_8002fa98: from the car number c, see GP_RIVAL_TEAMS).
func gp_race() -> int:
	var c := gp_slot() % 20
	return 0 if c == 0 else (c - 1 if c < 5 else (c - 5) % 7)


## PS1 materials of the course meshes. The material name carries the texture window (tpXXXX_clXXXX_wXXXXX, see
## tools/godot_course.py).
static var _ps1_shader: Shader
static var _occ_shader: Shader   # suffix _occ: walls crossed by hillsides, _hid: those hillsides (see the shaders)
static var _hid_shader: Shader
static var _hid_far_shader: Shader
static var _sky_shader: Shader
static var _ps1_cache := {}   # material name -> ShaderMaterial, for the current course only (see _build_world)
static var _matid_names: Array[String] = []   # debug view: id - 1 -> material name
## Options menu: the course's polygons (track, scenery, actor quads) drawn from both sides; the game skips the faces
## turned away (cull_back here). The bank models (helicopters, ...) and the race queens are both sides anyway.
static var course_double_sided := false
## Options menu: the same for the barriers beside the road alone: the materials of BARRIERS_FILE (by course, the names
## the F2 view shows; tools/godot_course.py road_barriers marks with _bar the polygons shaped like one, far too many:
## the list says which are).
static var barrier_double_sided := false
const BARRIERS_FILE := "res://config/barriers.json"
static var _barriers := {}       # material name (no _occ / _hid) -> true, the course being built's (load_barriers)


## The barriers of course `id` (BARRIERS_FILE: {"<id>": [names]}), read before its chunks are built.
static func load_barriers(id: int) -> void:
	_barriers = {}
	if not FileAccess.file_exists(BARRIERS_FILE):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(BARRIERS_FILE))
	if d is Dictionary:
		for nm in (d as Dictionary).get(str(id), []):
			_barriers[String(nm)] = true


## Whether material `nm` (a course surface's name) is a barrier of the course being built.
static func is_barrier(nm: String) -> bool:
	return _barriers.has(nm.trim_suffix("_occ").trim_suffix("_hid"))
const BACK_DEPTH := 0.9995       # (a back face's depth, of its fragment's: under the front face's)
static var _twin := {}          # "course shader id, back depth" -> its cull_disabled copy
static var _original := {}      # a copy -> its course shader

## Shared PS1 course material for a material name tpXXXX_clXXXX[_wXXXXX] (texture window parsed from the name).
static func _ps1_material(mat_name: String, tex: Texture2D, sky_layer: bool) -> ShaderMaterial:
	if _ps1_shader == null:
		_ps1_shader = load("res://shaders/ps1_course.gdshader")
		_occ_shader = load("res://shaders/ps1_course_occ.gdshader")
		_hid_shader = load("res://shaders/ps1_course_hid.gdshader")
		_hid_far_shader = load("res://shaders/ps1_course_hid_far.gdshader")
		_sky_shader = load("res://shaders/ps1_sky.gdshader")
	if mat_name == "":
		return null   # (_paged_material: the shaders loaded)
	var barrier := not sky_layer and is_barrier(mat_name)
	var key := mat_name + ("@sky" if sky_layer else "") + ("@bar" if barrier else "")
	if not _ps1_cache.has(key):
		var sm := ShaderMaterial.new()
		if barrier:
			sm.set_meta("barrier", true)
		sm.shader = _sky_shader if sky_layer else _sided(_ps1_shader, barrier)
		if not sky_layer and mat_name.ends_with("_occ"):
			sm.shader = _sided(_occ_shader, barrier)
		elif not sky_layer and mat_name.ends_with("_hid"):
			sm.shader = _sided(_hid_shader, barrier)
		sm.set_shader_parameter("page", tex)
		sm.set_shader_parameter("textured", tex != null)
		var w := 0
		var k := mat_name.find("_w")
		if k >= 0:
			w = mat_name.substr(k + 2, 5).hex_to_int()
		sm.set_shader_parameter("window", Vector4i(w & 31, w >> 5 & 31, w >> 10 & 31, w >> 15 & 31))
		# debug view (F2): every material gets an id, shown as a flat colour (Race.matid_at decodes it)
		_matid_names.append(key)
		sm.set_shader_parameter("debug_id", _matid_names.size())
		if sm.shader == _sided(_hid_shader, barrier):
			# over the crossed walls, the hillside still hides the ones far behind it
			var far := sm.duplicate() as ShaderMaterial
			far.shader = _sided(_hid_far_shader, barrier)
			sm.next_pass = far
		_ps1_cache[key] = sm
	return _ps1_cache[key]


## The course shader `sh` (one of the cull_back ones) or its twin, as course_double_sided wants (a barrier's: or
## barrier_double_sided).
## Its twin with the back faces a hair behind the front ones (OPTIONS > Fixes, CarView.back_depth: BACK_DEPTH,
## ps1_course.gdshaderinc) or not.
static func _sided(sh: Shader, barrier := false) -> Shader:
	var one: Shader = _original.get(sh, sh)
	if not course_double_sided and not (barrier and barrier_double_sided):
		return one
	var key := "%d %s" % [one.get_instance_id(), CarView.back_depth]
	if not _twin.has(key):
		var two := Shader.new()
		var define := "#define BACK_DEPTH %s\n" % BACK_DEPTH if CarView.back_depth else ""
		two.code = one.code.replace("cull_back", "cull_disabled").replace('#include "',
				define + '#include "res://shaders/')   # (one include a shader)
		_twin[key] = two
		_original[two] = one
	return _twin[key]


## course_double_sided changed: every course material of this race (cached or copied) on the right shader.
func apply_course_sides() -> void:
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as ShaderMaterial
			while m != null:
				if m.shader in [_ps1_shader, _occ_shader, _hid_shader, _hid_far_shader] or _original.has(m.shader):
					m.shader = _sided(m.shader, m.has_meta("barrier"))
				m = m.next_pass as ShaderMaterial


## Course sprites (types 12/19, tools/godot_course.py): one surface per material, the origin in VERTEX and the
## local offset in CUSTOM0 for the billboard mode of ps1_course.gdshader; the lamp halos (material name ending in
## _glow) use the additive ps1_sprite_add.gdshader.
func _billboards(json_path: String, tex_dir: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Billboards"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not FileAccess.file_exists(json_path):
		return mi
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	var mesh := ArrayMesh.new()
	var aabb := AABB()
	# the sprites of the pages in the course's array (_course_pages) in one surface (paged), the halos apart
	var layers: Dictionary = _pages.get("layer", {}) if _pages_id == course_id else {}
	var merged := [PackedVector3Array(), PackedFloat32Array(), PackedVector2Array(), PackedColorArray(),
			PackedFloat32Array()]
	for m: String in d:
		var vs: Array = d[m]
		var pos := PackedVector3Array()
		var off := PackedFloat32Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		var gpu_size := 0.0
		for j in vs.size():
			var v: Dictionary = vs[j]
			var o: Array = v["o"]
			var l: Array = v["l"]
			pos.append(Vector3(o[0], -o[1], -o[2]))
			# the quad's size against the GPU's largest primitive (1023 x 511 pixels, ps1_course.gdshaderinc): its 6
			# vertices (two triangles) in a row
			if j % 6 == 0:
				var lo := Vector2(INF, INF)
				var hi := -lo
				for e in range(j, mini(j + 6, vs.size())):
					var le: Array = (vs[e] as Dictionary)["l"]
					lo = lo.min(Vector2(le[0], le[1]))
					hi = hi.max(Vector2(le[0], le[1]))
				gpu_size = maxf((hi.x - lo.x) / 1024.0, (hi.y - lo.y) / 512.0)
			off.append_array([l[0], l[1], l[2], gpu_size])
			uv.append(Vector2(v["uv"][0], v["uv"][1]) / 256.0)
			col.append(Color8(v["c"][0], v["c"][1], v["c"][2], int(v.get("b", 0)) & 0xff))
		for p in pos:
			aabb = AABB(p, Vector3.ZERO) if aabb.size == Vector3.ZERO and aabb.position == Vector3.ZERO else aabb.expand(p)
		if not m.ends_with("_glow") and layers.has(m.substr(0, 13)):
			var mp: PackedVector3Array = merged[0]
			mp.append_array(pos)
			merged[0] = mp
			var mo: PackedFloat32Array = merged[1]
			mo.append_array(off)
			merged[1] = mo
			var mu: PackedVector2Array = merged[2]
			mu.append_array(uv)
			merged[2] = mu
			var mc: PackedColorArray = merged[3]
			mc.append_array(col)
			merged[3] = mc
			var w := 0
			var k := m.find("_w")
			if k >= 0:
				w = m.substr(k + 2, 5).hex_to_int()
			var info := PackedFloat32Array([float(layers[m.substr(0, 13)]), float(w), float(_matid_of(m)), 0.0])
			var pi: PackedFloat32Array = merged[4]
			for j in pos.size():
				pi.append_array(info)
			merged[4] = pi
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_COLOR] = col
		arrays[Mesh.ARRAY_CUSTOM0] = off
		arrays[Mesh.ARRAY_CUSTOM1] = R4Mesh.uv_rects_of(uv)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | R4Mesh.UV_RECT_FORMAT)
		var tex: Texture2D = AssetPath.res(tex_dir + m.substr(0, 13) + ".png")
		var sm: ShaderMaterial
		if m.ends_with("_glow"):
			sm = ShaderMaterial.new()
			sm.shader = preload("res://shaders/ps1_sprite_add.gdshader")
			sm.set_shader_parameter("page", tex)
		else:
			sm = _ps1_material(m, tex, false).duplicate() as ShaderMaterial
			sm.set_shader_parameter("billboard", 1)
		mesh.surface_set_material(mesh.get_surface_count() - 1, sm)
	if not (merged[0] as PackedVector3Array).is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = merged[0]
		arrays[Mesh.ARRAY_TEX_UV] = merged[2]
		arrays[Mesh.ARRAY_COLOR] = merged[3]
		arrays[Mesh.ARRAY_CUSTOM0] = merged[1]
		arrays[Mesh.ARRAY_CUSTOM1] = R4Mesh.uv_rects_of(merged[2])
		arrays[Mesh.ARRAY_CUSTOM2] = merged[4]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | PAGED_FORMAT)
		var bm := _paged_material("", _pages["array"]).duplicate() as ShaderMaterial
		bm.set_shader_parameter("billboard", 1)
		mesh.surface_set_material(mesh.get_surface_count() - 1, bm)
	mi.mesh = mesh
	# the vertices move with the camera: grow the culling box by the largest sprite
	mi.custom_aabb = aabb.grow(1500.0)
	return mi


## (Re)built at each restart: the rival engines hang on the rivals of this race.
func _build_sound() -> void:
	var music_pos := -1.0
	if audio:
		if audio.music.playing and not _speech:
			music_pos = audio.music.get_playback_position()
		for n in audio.find_children("*", "AudioStreamPlayer", true, false):
			n.stop()
		audio.queue_free()
		for v in rival_views + [view]:
			if v.parts.has("body"):
				for n in (v.parts["body"] as Node).find_children("*", "AudioStreamPlayer3D", false, false):
					n.queue_free()
	audio = RaceAudio.new()
	add_child(audio)
	audio.setup(self)
	audio.music_fade_in = music_fade_in
	music_fade_in = 0.0
	audio.music_ended.connect(_music_ended)
	if _music_file() != "" and not _music_file().is_absolute_path():
		SongLoader.prepare(RaceAudio.DIR + "music/" + _music_file())   # read while the race loads: there at the GO
	# the music waits for GO (Grand Prix, time attack, Extra Trial), from where it was on a restart
	_music_at_go = true
	_music_from = music_pos
	_speech = false
	if gp_first_try and intro != null and music_pos < 0.0:
		# FUN_80059470: on the first try the intro has the course's speech (XA 3 + course), the music after it
		gp_first_try = false
		_speech = true
		_play_music(MusicPlayer.xa(3 + course_index()), false)


## GO: the race's music.
func _start_music() -> void:
	_music_at_go = false
	_speech = false
	_play_music(_music_file(), not music_shuffle, _music_from)


## R1 (race and replay; MusicKey): its short and long presses.
func _music_keys() -> void:
	match _music_key.step():
		MusicKey.NEXT:
			next_music()
		MusicKey.RANDOM:
			random_music()


## The next song of OPTIONS > Music's list for the races (the songs ticked, in its order; shuffled, in an order drawn
## once for the race), kept for the restarts of this race. Returns its title ("" none).
func next_music(d := 1) -> String:
	var all := MusicList.scan("race")
	var list := MusicList.playable("race", all)
	if list.is_empty():
		return ""
	if music_shuffle:
		if _shuffled.size() != list.size():
			_shuffled = list.duplicate()
			_shuffled.shuffle()
		list = _shuffled
	var now := _music_file()
	var k := list.find_custom(func(s: Dictionary) -> bool: return s["track"] == now)
	if k >= 0:
		return _play_song(list[posmod(k + d, list.size())])
	# the course's song, not ticked: the next one ticked after its place in the whole list
	var at := all.find_custom(func(s: Dictionary) -> bool: return s["track"] == now)
	for n in range(1, all.size() + 1):
		var s := all[posmod(at + d * n, all.size())]
		if list.has(s):
			return _play_song(s)
	return ""


## R1 held: a song at random of the same list (not the one playing). Returns its title ("" none).
func random_music() -> String:
	var now := _music_file()
	var list := MusicList.playable("race", MusicList.scan("race")).filter(
			func(s: Dictionary) -> bool: return s["track"] != now)
	return _play_song(list[randi_range(0, list.size() - 1)]) if not list.is_empty() else ""


func _play_song(s: Dictionary) -> String:
	music_track = s["track"]
	_music_at_go = false
	_play_music(music_track, not music_shuffle)
	song_title = s["title"]
	return s["title"]


## The race's music player started on `file` (RaceAudio.play_music), its title kept for the HUD (song_title: the
## game's songs by their titles, MusicPlayer.TITLES, the player's own by their file names; the intro's speech none).
func _play_music(file: String, loop := true, from := -1.0) -> void:
	audio.play_music(file, loop, from)
	song_title = ""
	if file.is_absolute_path():
		song_title = file.get_file().get_basename()
	else:
		for i: int in MusicPlayer.TITLES:
			if MusicPlayer.xa(i) == file:
				song_title = String(MusicPlayer.TITLES[i])


## A song over, not looped: shuffled, the next one (not the intro's speech, which ends before the GO).
func _music_ended() -> void:
	if music_shuffle and not _speech and not _music_at_go:
		next_music()


## Music file for this race: the chosen track, or the game's (FUN_8005961c, FUN_80059470): on the Grand Prix (mode
## 1) the team's playlist (0x800a1bf8 DRT, 0x800a1bb8 MMM, 0x800a1b98 PRC, 0x800a1bd8 RTS: per course, an index of
## the song list 0x800a0e54); elsewhere (time attack, Extra Trial) the PAC-MAN's own song with the PAC-MAN (team
## PRC, maker 0, car 0x27: song 15, XA 25 EAT 'EM UP!), else RANDOM PLAY (XA 11 + rand % 14), drawn once for the
## race.
func _music_file() -> String:
	if music_track != "auto":
		return music_track
	if grand_prix and not extra_trial:
		return MusicPlayer.xa(SONGS[TEAM_SONGS[team_index()][course_index()]])
	if car_json.get("bonus", false):
		return MusicPlayer.xa(SONGS[14])
	if _random_song < 0:
		_random_song = 11 + randi() % 14
	return MusicPlayer.xa(_random_song)


## Stop every player before the node goes: otherwise the AudioServer still holds playbacks at exit
## ("ObjectDB instances leaked": AudioStreamWAV + AudioStreamPlaybackWAV) while the engine shuts down.
func _exit_tree() -> void:
	# the projected shadows' viewports freed first (left to the race's own freeing, a race freed a frame after it was
	# built, the lounge demo left for GRAND PRIX, had the renderer read freed materials: "Parameter "material" is null")
	for v in car_views():
		if v:
			v.free_shadow_map()
	for a in LAMP_AT + TAIL_AT:
		RenderingServer.global_shader_parameter_set(a, Vector4())
	for n in find_children("*", "AudioStreamPlayer", true, false) + find_children("*", "AudioStreamPlayer3D", true, false):
		n.stop()
		n.stream = null
	_drop_ai()
	PadRumble.active = false
	PadRumble.stop()
	WheelInput.active = false
	WheelInput.stop()


## RivalCar.ai <-> RivalAI.rivals is a reference cycle: break it.
func _drop_ai() -> void:
	if ai:
		for r in ai.rivals:
			r.ai = null
		ai.rivals.clear()
		ai.cars.clear()
		ai = null


func restart() -> void:
	_exit_fade = -1
	car = CarPhysics.new()
	car.setup(car_json, path, player_slot())
	car.manual = 1 if manual else 0
	car.race_state = 0
	_drop_ai()
	if grand_prix:
		ai = RivalAI.new()
		var setups: Array = course_json["ai"]["gp_setups"]
		# which of the course's GP races: by the player's car number (a car of another stage: the nearest setup)
		var race_idx := clampi(gp_race(), 0, setups.size() - 1)
		var models := []
		for m in rival_models:
			models.append(m[0])
		if demonstration:
			# mode 5: the course's demonstration setup, its rivals alone (no rubber band: the player's progress 0)
			var su: Dictionary = course_json["ai"]["demo_setup"]
			ai.setup(course_json, car, su["templates"][0], false)
			ai.ghost = true
			ai.add_rivals(course_json, path, 0, 0, models, rival_count(), su)
			car.race_dist = -(1 << 28)
		elif extra_trial:
			# the course's Extra Trial setup with the race's maker's template (FUN_80046260 case 5), as the game: the
			# rival's record blended towards it by the rubber band (its gain 0 in the Extra Trial records: only with
			# the player far ahead); no start boost (none outside the GP)
			var tmpls: Array = course_json["ai"]["et_setup"]["templates"]
			var tm := clampi(extra_maker, 0, tmpls.size() - 1)
			ai.setup(course_json, car, tmpls[tm], false)
			ai.add_rivals(course_json, path, 0, tm, models, rival_count())
		else:
			var tm: int = CUSTOM_TEMPLATES[clampi(custom_level, 0, 3)] if custom else team_index()
			var su: Dictionary = setups[race_idx]
			if custom:
				su = _scaled_setup(su, custom_speed(su), CUSTOM_RUBBER[clampi(custom_level, 0, 3)])
				var grip: float = CUSTOM_GRIP[clampi(custom_level, 0, 3)]
				for rec: Array in su["rivals"] + su["templates"]:
					for i in range(4, 10):
						rec[i] = roundi(int(rec[i]) * grip)
					rec[16] = roundi(int(rec[16]) * grip)
			ai.setup(course_json, car, su["templates"][tm])
			ai.add_rivals(course_json, path, race_idx, tm, models, rival_count(), su)
			if custom:
				for r in ai.rivals:
					_cap_rival(r, (r.index - 1) % models.size(), models)
	announcer = Announcer.new(grand_prix, course_index())
	replay = RaceReplay.new(course_index())
	if intro:
		intro.queue_free()
		intro = null
	# (the Extra Trial: the time attack's intro, no race queens, as the game)
	if grand_prix and not demonstration and not extra_trial:
		intro = RaceIntro.new()
		intro.build(course_index(), team_index())
		add_child(intro)
	_build_sound()
	cam = R4Camera.new()
	frame = 0
	state = 0
	lap = 0
	lap_times.clear()
	best_lap = -1
	new_lap_record = false
	new_total_record = false
	split_record = false
	finish_frame = -1
	finish_pos = 0
	finish_time = -1
	# the mirror armed again after frame 0x168 of this race, slid in from above (FUN_80070a58)
	mirror_y = -0x24
	_mirror_armed = false
	_load_records()
	if actors:
		actors.reset()
	if demonstration:
		_demo_start()
	_update_visuals()
	reset_physics_interpolation()
	view.reset_interpolation()
	for v in rival_views:
		v.reset_interpolation()
	camera.reset_physics_interpolation()


## The debug keys, in debug mode only (Settings.debug, as F9 and F10): F2 the material view, F12 the capture, F1
## the debug panel, F3 HEAVEN AND HELL's hidden runner (armed before GO).
func _debug_keys() -> void:
	var st := get_node_or_null("/root/Settings")
	if st == null or not st.debug:
		return
	if Input.is_key_pressed(KEY_F2) != _f2_down:
		_f2_down = not _f2_down
		if _f2_down:
			set_matid(not matid)
			hud.message("Material view: the material under the mouse at the top, a click notes it, F2 to go back" if matid else "")
	if Input.is_key_pressed(KEY_F12) != _f12_down:
		_f12_down = not _f12_down
		if _f12_down:
			capture()
	if Input.is_action_just_pressed("r4_debug"):
		hud.debug = not hud.debug
	if Input.is_key_pressed(KEY_F3) != _f3_down:
		_f3_down = not _f3_down
		if _f3_down and grand_prix and course_id == 11 and state <= 1:
			secret = not secret
			hud.message("Heaven And Hell secret: %s" % ("on" if secret else "off"), 3.0)


## The DEMONSTRATION's start: the race already on (state 2 from GO), the rivals run DEMO_PREROLL frames first, the
## player's car out of sight, its music at once.
func _demo_start() -> void:
	state = 2
	frame = GO_FRAME + 1
	race_start = frame
	lap_start = frame
	_demo_t = 0
	_demo_follow = 0
	hud.visible = false
	for r in ai.rivals:
		r.race_state = 2
	for i in DEMO_PREROLL:
		ai.step_cars(2)
	_music_at_go = false
	_play_music(_music_file())


func _physics_process(_delta: float) -> void:
	_take_presses()
	if paused:
		_pause_step()
		return
	# the lounge (the main menu's background) takes no key: the menu has them
	if not lounge:
		var skip := replay.playing and pressed("ui_accept")   # A too (not in the game)
		if (pressed("r4_menu") or skip) and not demonstration:
			# the replay after the finish has no pause: Start (or A) leaves it (FUN_8002a268: 45 frames, the last 30
			# fading to black, then the menu)
			if replay.playing:
				if _exit_fade < 0:
					_exit_fade = 0x2d
			else:
				_set_paused(true)
				return
		if Input.is_action_just_pressed("r4_restart"):
			restart()
			return
		_music_keys()
		_debug_keys()
		_hood_keys()
	# the first frames drawn behind the black (not in the game): the race held on its first tick while the GPU makes
	# its pipelines, takes the textures and draws the first cubes and shadow masks (frames of 15 to 60 ms, seen as a
	# stutter as the picture faded in): at least WARM_MIN ticks, more while a frame takes over WARM_SLOW_MS, WARM_MAX
	# at most
	if _warm_hold():
		return
	# race flow (rec_8011729c)
	frame += 1
	var scripted := state == 0 and intro != null and intro.visible
	var cut := false
	if scripted and not intro.step(Input.is_action_pressed("r4_gas")):
		# FUN_80045b84 done: the race clock restarts at the countdown
		scripted = false
		cut = true
		frame = INTRO_END
	if state == 0 and frame >= INTRO_END and not scripted:
		state = 1
		if not start_in_car:
			car.flags &= ~0x100
		if not replay.playing:
			replay.save(self)
	if state == 1 and frame > GO_FRAME:
		car.start_launch()
		state = 2
		if _music_at_go and not replay.playing:
			_start_music()
		lap_start = frame
		race_start = frame
	car.race_state = state
	if replay.playing:
		# FUN_8002a268: 90 frames before the end of the recording the replay starts its way out
		if replay.i >= replay.pads.size() / 4 - 0x5a and _exit_fade < 0:
			_exit_fade = 0x2d
		if not replay.feed(car):
			exit_requested.emit()
			return
	else:
		pad.poll()   # (the gas, brake and gears by player 1's pad layout)
		pad.read(car, state < 4)
		# the demo driver; after the finish line the car drives on by itself (the pad is no longer read)
		if (demo and state >= 2) or state >= 4:
			_pilot(state >= 4)
		if demonstration:
			_demo_t += 1
			if _exit_fade < 0 and _demo_t >= DEMO_FRAMES:
				_demo_out()
			# FUN_8005e118: every 0x1c2 frames the camera goes to the rival 2 before
			if _demo_t % DEMO_SWITCH == 0:
				_demo_follow = posmod(_demo_follow - 2, ai.rivals.size())
		if pad.just("hud") and not demonstration:
			hud.hidden = not hud.hidden   # select / H: the HUD hidden or shown (RaceHud.hidden)
		var view_press := pad.just("view")   # (the keys and player 1's pads: PadInput.poll, its PressGuard)
		if view_press and (state == 2 or state == 3) and not lounge:
			# chase -> chase 2 -> chase 3 -> hood -> in-car -> chase
			if car.flags & 0x100:
				car.flags &= ~0x100
				chase_back = 0
			elif chase_back < R4Camera.HOOD:
				chase_back += 1
			else:
				car.flags |= 0x100
	# the pad's vibration: the player's car driven live (FUN_8004bbc0 after the frame's physics)
	PadRumble.active = not demonstration and not replay.playing
	WheelInput.active = PadRumble.active and PadInput.solo_wheel()
	if ai:
		for r in ai.rivals:
			r.race_state = state
		ai.step_cars(state)
		race_pos = 1
		for en in ai.order:
			if en[2] == car:
				break
			race_pos += 1
	else:
		car.step()
	PadRumble.step()
	WheelInput.flush()
	if replay.playing:
		replay.check(car)
	else:
		replay.record(car)
	_laps()
	if not replay.playing and not demonstration:
		_announce()
	var proj_h := 290.0
	cam.rear = false                                    # follow() alone sets it
	if demonstration:
		cam.orbit_yaw = 0
		cam.orbit_pitch = 0
		proj_h = maxf(replay.place_camera(cam, ai.rivals[_demo_follow], path), 1.0)
	elif replay.playing:
		cam.orbit_yaw = 0
		cam.orbit_pitch = 0
		proj_h = maxf(replay.place_camera(cam, car, path), 1.0)
	elif scripted:
		cam.orbit_yaw = 0
		cam.orbit_pitch = 0
		proj_h = maxf(intro.place_camera(cam, car), 1.0)
	elif state == 0 and frame < INTRO_END:
		cam.orbit_yaw = 0
		cam.orbit_pitch = 0
		cam.intro(car, frame)
	else:
		_orbit()
		cam.follow(car, chase_back, _rear_view)
		_following = true
	# projection H (FUN_800914b0): field of view and the depth cue (ot_bias.gdshaderinc)
	camera.fov = R4Camera.FOV_DEG if proj_h == 290.0 else rad_to_deg(2.0 * atan(120.0 / proj_h))
	# FUN_80014a84: the RRO reflection page is set from the race load (FUN_8003cfbc) to the countdown and again
	# for the replay (FUN_8002a390)
	var env := state == 0 or replay.playing or reflections_in_race
	RenderingServer.global_shader_parameter_set("r4_env", 1.0 if env else 0.0)
	cue_scale = proj_h / 290.0
	RenderingServer.global_shader_parameter_set("r4_cue_scale", cue_scale)
	actors.step(self)
	var tv := replay.playing or demonstration and state >= 2
	if cut or scripted and intro.new_key or tv and replay.cut:
		# FUN_800172d4 before the lights of this frame
		view.cut_trails()
		for v in rival_views:
			v.cut_trails()
	_update_visuals()
	if cut or scripted and intro.cut or tv and replay.cut:
		# a camera cut: the whole scene (camera, cars, their camera-facing flares and halos, actors) shows this tick
		# as is, so nothing is drawn between the old shot and the new one
		reset_physics_interpolation()
		view.reset_interpolation()
		for v in rival_views:
			v.reset_interpolation()
		camera.reset_physics_interpolation()
	_step_fade(scripted)
	hud.update(self)
	_mirror_step()
	_env_cube = env and not reflections_off
	if _reflections and reflections_rate < 60:
		# from the body's centre, rendered only while a reflecting pass is shown (60 Hz and up: _process)
		_reflections.step(_cube_centre(), _env_cube)
	_step_rival_cubes()
	if not replay.playing and state >= 4 and finish_frame >= 0 and frame - finish_frame == RaceReplay.AFTER_FINISH:
		_start_replay()


## Where the player's cube is rendered from: its car's body, or in a demonstration (no player car) the camera.
func _cube_centre(drawn := false) -> Vector3:
	if demonstration and camera:
		return camera.get_global_transform_interpolated().origin if drawn else camera.global_position
	return view.body_centre(drawn)


## The rivals' own cubes (RivalCubes), after the player's.
func _step_rival_cubes() -> void:
	if _rival_cubes and _reflections:
		_rival_cubes.step(_env_cube, _reflections.get_cull_mask(), reflections_rate)


## The demonstration's end: the fade to black (0x40 frames) and the music with it.
func _demo_out() -> void:
	_exit_fade = 0x40
	if audio:
		audio.fade_music(0x40 / 30.0)


## The pause's and its opening's actions, read by their presses (each device's: the actions' state is every
## device's together, so a button held on one, a wheel's shifter in gear, left no press to another).
const PRESS_ACTIONS := ["r4_menu", "ui_accept", "ui_up", "ui_down"]
var _presses := {}          # pressed since the last tick
var _tick_presses := {}     # this tick's (_take_presses)


## This tick's presses (at each _physics_process's start).
func _take_presses() -> void:
	_tick_presses = _presses
	_presses = {}


## The action was pressed (on any device, keys, pads, the wheel) since the last tick: by its event, or its state
## just pressed (Input.action_press, which gives no event).
func pressed(a: String) -> bool:
	return _tick_presses.has(a) or Input.is_action_just_pressed(a)


## The demonstration: any button (a key, a pad's button, a click) leaves it. The presses of PRESS_ACTIONS.
func _input(ev: InputEvent) -> void:
	for a: String in PRESS_ACTIONS:
		if ev.is_action_pressed(a):
			_presses[a] = true
	if not demonstration or lounge or not ev.is_pressed() or ev.is_echo():
		return
	if ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		if _exit_fade < 0:
			_demo_out()


func _set_paused(on: bool) -> void:
	paused = on
	# FUN_8004fd0c / FUN_8004fd58: the voices held and taken up again
	for n in find_children("*", "AudioStreamPlayer", true, false) + find_children("*", "AudioStreamPlayer3D", true, false):
		n.stream_paused = on
	# the music too: MusicPlayer's Race player, lent to the race but not under it
	if audio and audio.music:
		audio.music.stream_paused = on
	if on:
		PadRumble.stop()
		WheelInput.active = false
		WheelInput.flush()
		pause_sel = 0
		# the picture holds still on the last tick
		reset_physics_interpolation()
		view.reset_interpolation()
		for v in rival_views:
			v.reset_interpolation()
		camera.reset_physics_interpolation()
	hud.show_pause(on, _pause_items(), pause_sel)


## rec_80034d64: up / down move the cursor; Start (or confirm) closes the pause and FUN_80034e08 does the item:
## carry on, the race again from the start, or back to the menu.
func _pause_step() -> void:
	if in_options:
		return
	if _pause_hold > 0:
		_pause_hold -= 1
		return
	var items := _pause_items()
	if pressed("ui_up") and pause_sel > 0:
		pause_sel -= 1
	if pressed("ui_down") and pause_sel < items.size() - 1:
		pause_sel += 1
	hud.show_pause(true, items, pause_sel)
	if pressed("r4_menu") or pressed("ui_accept"):
		if items[pause_sel] == "OPTIONS":
			# the pause stays: the panel over it, back to the pause when it closes (options_closed)
			in_options = true
			hud.show_pause(false)
			options_requested.emit()
			return
		_set_paused(false)
		_pause_chosen(items[pause_sel])


## The pause's items (NetRace: without RETRY).
func _pause_items() -> Array:
	return PAUSE_ITEMS


## The pause's item `item` chosen, the pause closed (OPTIONS aside).
func _pause_chosen(item: String) -> void:
	match item:
		"RETRY":
			restart()
		"EXIT":
			exit_requested.emit()


## The OPTIONS panel closed over the pause: the settings Main has set on the race take effect (apply_options), the
## pause shows again.
func options_closed() -> void:
	in_options = false
	_pause_hold = 2
	apply_options()
	hud.show_pause(paused, _pause_items(), pause_sel)


## Settings changed during the race (OPTIONS from the pause): HUD FPS, reflections (style, rate), the cars' faces.
## The mirror, the reflections in race and the rate are read every tick; the view and the music stay those of the
## start.
func apply_options() -> void:
	hud.show_fps = show_fps
	if _reflections:
		_reflections.rate = reflections_rate
	var env_page: Texture2D = AssetPath.res("res://data/courses/course_%04d/course_%04d_env.png" % [course_id, course_id])
	for v in car_views():
		v.set_env_style(false, env_page)
		v.set_env_off(reflections_off)
		v.apply_sides()
	apply_course_sides()


## The cameras that hear the race (VsRace: each player's).
func _cameras() -> Array:
	return [camera]


## The cars whose headlights light the course first (_update_lamps): the player's (VsRace: every player's).
func _lamp_players() -> Array:
	return [view]


## Every car's view of this race (VsRace: the other players' too).
func car_views() -> Array[CarView]:
	var out: Array[CarView] = [view]
	out.append_array(rival_views)
	return out


## OPTIONS > Fixes changed (a shortcut, the race running): the cars and the course shown with them at once.
func apply_fixes() -> void:
	for v in car_views():
		v.apply_sides()
	apply_course_sides()


## The rear-view mirror: the same world from a second camera, turned round (yaw + 0x800), flipped left-right
## (FUN_80070788 negates the x rows of the view matrices), as view 1 of FUN_8006f2b0's tables: clipped 2 pixels
## inside the black tile (28 lines); with the race view's projection H 290 here (the game: 320), so that it shows
## more, and 160 pixels wide (the game: 128).
func _build_mirror() -> void:
	_mirror_vp = SubViewport.new()
	_mirror_vp.name = "Mirror"
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mirror_vp.size = Vector2i(512, 96)
	_mirror_vp.msaa_3d = Viewport.MSAA_4X
	add_child(_mirror_vp)
	_mirror_cam = Camera3D.new()
	_mirror_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	# the game's half height of 14 lines at H 290, a little wider here (MIRROR_WIDEN)
	_mirror_cam.fov = rad_to_deg(2.0 * atan(14.0 * MIRROR_WIDEN / MIRROR_H))
	_mirror_cam.near = 0.2
	_mirror_cam.far = 6000.0
	_mirror_cam.cull_mask = 0xfffff & ~PLAYER_LAYER & ~TRAIL_LAYER
	_mirror_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mirror_vp.add_child(_mirror_cam)
	_mirror_eye = Camera3D.new()
	add_child(_mirror_eye)
	hud.set_mirror(_mirror_vp.get_texture())


## The game's fades between scenes: a full-screen grey tile, subtracted (tpage 0x45: to black) or added (0x25: to
## white), level clamped to 0..255 (FUN_800207d4). rec_8011729c: the race comes out of black over 30 frames, the time
## attack's opening flyby goes to white over frames 61-89 before the countdown; at the finish (state 4, _DAT_800ac788
## from 0x5a) the last 30 frames before the replay go to white, the replay (FUN_8002a464) comes out of white over its
## first 30 frames and goes to black over the last 30 of its way out (_exit_fade), then the menu.
func _step_fade(scripted: bool) -> void:
	var level := 0
	var white := false
	if demonstration and _exit_fade >= 0:
		# the demonstration's way out: to black, then the main menu
		if _exit_fade == 0:
			exit_requested.emit()
		_exit_fade -= 1
		level = (0x40 - maxi(_exit_fade, 0)) * 4
	elif replay.playing:
		if replay.i < 0x1f:
			level = (0x1e - replay.i) * 10
			white = true
		if _exit_fade >= 0:
			if _exit_fade == 0:
				exit_requested.emit()
			_exit_fade -= 1
			if _exit_fade >= 0 and _exit_fade < 0x1e:
				level = (0x1e - _exit_fade) * 10
				white = false
	elif state == 0:
		if frame < 0x1e:
			level = (0x1e - frame) * 10
		elif frame > 0x3c and frame < INTRO_END and not scripted:
			level = (frame - 0x3c) * 10
			white = true
	elif state >= 4 and finish_frame >= 0:
		var left := RaceReplay.AFTER_FINISH - (frame - finish_frame)
		if left >= 0 and left < 0x1e:
			level = (0x1e - left) * 10
			white = true
	level = clampi(level, 0, 255)
	_fade.visible = level > 0
	if level > 0:
		(_fade.material as CanvasItemMaterial).blend_mode = \
				CanvasItemMaterial.BLEND_MODE_ADD if white else CanvasItemMaterial.BLEND_MODE_SUB
		_fade.color = Color8(level, level, level)


## FUN_80070a58, once per frame: armed after frame 0x168, slides in (Grand Prix) and is drawn while racing.
func _mirror_step() -> void:
	if frame > 0x168:
		_mirror_armed = true
	if _mirror_armed:
		if grand_prix:
			mirror_y = mini(mirror_y + 1, 0x12)
		else:
			mirror_y = maxi(mirror_y - 1, -0x24)
	# FUN_8006e4d0 / FUN_80070788: the view matrix V of the race camera becomes RotX(2 x car+0x1ac) RotY(0x800) V
	# with its x row negated: the same eye turned round about its own up axis, the suspension pitch counted
	# twice more (the in-car view has it once, turned round it would tilt the wrong way), left-right mirrored
	# (here the picture is flipped by the HUD, Godot cameras cannot mirror)
	_mirror_rel_prev = _mirror_rel
	_mirror_rel = R4.basis_from_transposed(R4.mul(R4.rot_x(car.vis_1ac << 1), R4.rot_y(0x800))).orthonormalized()
	# (not while looking back from the in-car view: the mirror would show what is ahead)
	var on := mirror_enabled and _mirror_armed and grand_prix and state == 2 and not replay.playing and not demonstration \
			and (car.flags & 0x100 != 0 or chase_back == R4Camera.HOOD) and not _rear_view
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_mirror_shown = on
	if on and car.flags & 0x100 == 0:
		# the hood view: the same mirror as the in-car view's, from its eye
		_mirror_eye_at.in_car(car)
		_mirror_eye_at.apply_to(_mirror_eye)
	hud.show_mirror(on, Rect2(MIRROR_RECT.position.x, mirror_y - 2, MIRROR_RECT.size.x, MIRROR_RECT.size.y))


## The headlights lighting the course (OPTIONS > Video; not in the game, ps1_course.gdshaderinc): a beam from each
## headlight of LAMPS cars, where the car is drawn this frame: the player's (not in a demonstration, where it is not
## drawn) and the drawn cars whose beams the camera sees best: the nearest to the middle of the beam, those behind the
## camera last, a car already lit kept until another is clearly nearer (no flicker between two). A car leaving the
## set fades out, one coming in fades in, quickly; after a camera cut all of them are set at once.
func _update_lamps(delta: float) -> void:
	# every car's beam level, not only the lit ones': one coming into the set after a camera cut (replays, demos)
	# has its beam at once; a car's first level is set without fading in
	for v: CarView in car_views():
		if v == null or v.lighting == null or v.lights == null:
			continue
		var want := 1.0 if headlight_beams and v.lighting.flags & 1 != 0 else 0.0
		v.lights.beam = want if v.lights.beam < 0.0 else move_toward(v.lights.beam, want, delta * 3.0)
	if _lamp_cars.size() != LAMPS:
		_lamp_cars.resize(LAMPS)
		_lamp_fade.resize(LAMPS)
		_lamp_pitch.resize(LAMPS)
	for i in LAMPS:
		if _lamp_cars[i] != null and not is_instance_valid(_lamp_cars[i]):
			_lamp_cars[i] = null
	var want_cars: Array = []
	var cut_now := false
	var cams: Array = _cameras().filter(func(c): return c != null)
	if not cams.is_empty():
		var eye: Vector3 = cams[0].global_position
		cut_now = _lamp_eye == Vector3.INF or eye.distance_to(_lamp_eye) > 15.0 or replay != null and replay.cut
		_lamp_eye = eye
		# the LAMPS nearest (the players' cars first): their distances and cars, the smallest picked in turn; with
		# several views (VS BATTLE) each car by the camera that sees its beam best (the beams light the world: one set
		# for every view)
		var players := _lamp_players()
		var keys := PackedFloat32Array()
		var cars: Array[CarView] = []
		for v: CarView in car_views():
			if v == null or not v.parts.has("body") or v.lights == null or v.lights.beam <= 0.0:
				continue
			if v == view and demonstration:
				continue   # (not drawn)
			var own := v in players
			var body := v.parts["body"] as Node3D
			# drawn whole (LOD 0) or simplified (LOD 1: the body hidden, its level 1 mesh shown, the body still placed)
			var drawn := body.is_visible_in_tree() \
					or v.lod == 1 and v.lods.has(1) and (v.lods[1] as Node3D).is_visible_in_tree()
			var mid := body.global_position - body.global_basis.z.normalized() * LAMP_MID
			var d := INF
			var near := INF
			for cm: Camera3D in cams:
				var e := cm.global_position
				near = minf(near, body.global_position.distance_to(e))
				var dc := e.distance_to(mid)
				if (mid - e).dot(-cm.global_basis.z) < -LAMP_MID:
					dc += 1000.0
				d = minf(d, dc)
			if not own and (not drawn or near > LAMP_SHOWN):
				continue
			if v in _lamp_cars:
				d *= 0.8
			keys.append(-1.0 if own else d)
			cars.append(v)
		for _j in mini(headlights, cars.size()):
			var best := 0
			for k in range(1, keys.size()):
				if keys[k] < keys[best]:
					best = k
			want_cars.append(cars[best])
			keys[best] = INF
		if cut_now:
			_lamp_cars.fill(null)
	# the slots: a car stays in its own (its beam does not jump from one to another); one no longer wanted fades out
	for i in LAMPS:
		if _lamp_cars[i] != null and not _lamp_cars[i] in want_cars:
			_lamp_fade[i] = move_toward(_lamp_fade[i], 0.0, delta * LAMP_FADE)
			if _lamp_fade[i] <= 0.0:
				_lamp_cars[i] = null
	for v: CarView in want_cars:
		var i := _lamp_cars.find(v)
		if i < 0:
			i = _lamp_cars.find(null)
			if i < 0:
				# all taken: of those fading out, the faintest gives its place
				for k in LAMPS:
					if not _lamp_cars[k] in want_cars and (i < 0 or _lamp_fade[k] < _lamp_fade[i]):
						i = k
			_lamp_cars[i] = v
			_lamp_fade[i] = 1.0 if cut_now else 0.0
			_lamp_pitch[i] = INF   # (a new car in the slot: its own pitch at once)
		else:
			_lamp_fade[i] = move_toward(_lamp_fade[i], 1.0, delta * LAMP_FADE)
	for i in LAMPS:
		var fwd := Vector3.FORWARD
		var ats := [Vector4(), Vector4()]
		var tail := Vector4()
		var col := Vector3(1, 1, 0.667)
		var v: CarView = _lamp_cars[i] if _lamp_cars[i] != null and is_instance_valid(_lamp_cars[i]) else null
		if v != null and v.parts.has("body"):
			# the beam in its flares' colour (light_rgbc), its brightest channel 1
			var rgb := Vector3(v.lights.rgbc)
			col = rgb / maxf(maxf(rgb.x, rgb.y), maxf(rgb.z, 1.0))
			var xf := (v.parts["body"] as Node3D).get_global_transform_interpolated()
			fwd = -xf.basis.z.normalized()
			# the pitch smoothed (LAMP_PITCH_TIME), the heading as it is
			var pitch := asin(clampf(fwd.y, -1.0, 1.0))
			if not is_finite(_lamp_pitch[i]) or cut_now:
				_lamp_pitch[i] = pitch
			else:
				_lamp_pitch[i] = lerpf(_lamp_pitch[i], pitch, 1.0 - exp(-delta / LAMP_PITCH_TIME))
			var flat := Vector3(fwd.x, 0.0, fwd.z)
			if flat.length() > 1e-4:
				flat = flat.normalized()
				fwd = flat * cos(_lamp_pitch[i]) + Vector3.UP * sin(_lamp_pitch[i])
			# each headlight's own place (the flares' points: 2, or 1 on some cars)
			var pts := v.lights.head_points()
			for j in pts.size():
				var w: Vector3 = xf * pts[j]
				ats[j] = Vector4(w.x, w.y, w.z, maxf(v.lights.beam, 0.0) * _lamp_fade[i])
			# the tail lights' glow: from their middle (list 5), at their level (0x80 lit, 0xf0 braking)
			var tc := v.lights.tail_centre()
			if tc.is_finite():
				var tw: Vector3 = xf * tc
				tail = Vector4(tw.x, tw.y, tw.z, v.lights.tail_level / 240.0 * maxf(v.lights.beam, 0.0) * _lamp_fade[i])
		RenderingServer.global_shader_parameter_set(LAMP_AT[i * 2], ats[0])
		RenderingServer.global_shader_parameter_set(LAMP_AT[i * 2 + 1], ats[1])
		RenderingServer.global_shader_parameter_set(LAMP_DIR[i], fwd)
		RenderingServer.global_shader_parameter_set(LAMP_COL[i], col)
		RenderingServer.global_shader_parameter_set(TAIL_AT[i], tail)


func _process(delta: float) -> void:
	_last_delta = delta
	_update_lamps(delta)
	_update_hover()
	if _reflections and reflections_rate >= 60:
		_reflections.step_frame(_cube_centre(true), _env_cube, delta)
	if _rival_cubes:
		_rival_cubes.step_frame(_env_cube, delta)
	if _mirror_vp == null or _mirror_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	# the race camera as drawn this frame, turned round as _mirror_step computed
	var xf := (camera if car.flags & 0x100 else _mirror_eye).get_global_transform_interpolated()
	var rel := _mirror_rel_prev.slerp(_mirror_rel, Engine.get_physics_interpolation_fraction())
	_mirror_cam.global_transform = Transform3D(xf.basis.orthonormalized() * rel, xf.origin)
	# the window's own pixels (not the 1280 x 720 layout), supersampled
	var vs := Vector2(get_window().size) * MIRROR_SUPERSAMPLE
	# the tile less 2 pixels each side, at the screen's lines per PS1 line (the 16:9 view keeps the vertical scale)
	var pic := MIRROR_RECT.size - Vector2(4, 4)
	var want := Vector2i(maxi(int(vs.y * pic.x / 240.0), 16), maxi(int(vs.y * pic.y / 240.0), 4))
	if _mirror_vp.size != want:
		_mirror_vp.size = want


## FUN_8002a390: the race again from the countdown, replayed from the recorded pads under the TV cameras.
func _start_replay() -> void:
	replay.start(self)
	# FUN_8002a390 > FUN_800593e4: the replay's music, the team's on the Grand Prix's (mode 1) SHOOTING HOOPS (course
	# 7, its last race: XA 32 + team), else one of XA 26..31 (time attack, Extra Trial, the other GP races); OPTIONS >
	# Music Shuffle: the race's songs go on (the next one if none plays)
	if music_shuffle and not demonstration:
		if not audio.music.playing:
			next_music()
	elif replay_track == "auto":
		var final := grand_prix and not extra_trial and course_index() == 7
		_play_music(MusicPlayer.xa(32 + team_index() if final else 26 + randi() % 6))
	else:
		_play_music(replay_track)
	_exit_fade = -1
	view.cut_trails()
	for v in rival_views:
		v.cut_trails()
	if actors:
		actors.reset()
	_update_visuals()
	reset_physics_interpolation()
	view.reset_interpolation()
	for v in rival_views:
		v.reset_interpolation()
	camera.reset_physics_interpolation()


# --- debug tools: material view (F2), picking (click), capture (F12) ------------------------------------------

func set_matid(on: bool) -> void:
	matid = on
	RenderingServer.global_shader_parameter_set("r4_matid", on)


const NOTES_FILE := "user://materiaux_notes.txt"   # the materials clicked in the F2 view, a line each
var _hover: Label                   # F2 view: the material under the mouse, at the top of the screen
var _hover_at := Vector2(-1, -1)
var _hover_t := 0


## F2 view: the material under the mouse shown live (read at most 10 times a second, when the mouse moved).
func _update_hover() -> void:
	if not matid:
		if _hover:
			_hover.visible = false
		return
	if _hover == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		_hover = Label.new()
		_hover.add_theme_font_size_override("font_size", 22)
		_hover.add_theme_color_override("font_outline_color", Color.BLACK)
		_hover.add_theme_constant_override("outline_size", 6)
		_hover.position = Vector2(16, 8)
		layer.add_child(_hover)
	_hover.visible = true
	var mouse := get_viewport().get_mouse_position()
	if mouse == _hover_at or Time.get_ticks_msec() - _hover_t < 100:
		return
	_hover_at = mouse
	_hover_t = Time.get_ticks_msec()
	var img := get_viewport().get_texture().get_image()
	var vp := get_viewport().get_visible_rect().size
	var nm := matid_at(img, Vector2i(mouse * Vector2(img.get_size()) / vp))
	_hover.text = ("%s%s   (click: noted)" % [nm, "   BARRIER" if is_barrier(nm) else ""]) if nm != "" \
			else "(not a course material: car, sky or empty)"


## Material name under screen pixel `p` of the current frame (debug view must be on), or "".
## Only a colour on the view's grid (each channel k x 17 of 255, MATID_SLACK off at most) is a material's: the
## cars, the lights and the sprites keep their own colours in that view, and a third of a car's pixels read as some
## course material once rounded (F9 then shifted a material never clicked).
const MATID_SLACK := 1


func matid_at(img: Image, p: Vector2i) -> String:
	if p.x < 0 or p.y < 0 or p.x >= img.get_width() or p.y >= img.get_height():
		return ""
	var c := img.get_pixelv(p)
	for v: int in [c.r8, c.g8, c.b8]:
		if absi(v - roundi(v / 17.0) * 17) > MATID_SLACK:
			return ""
	var id := roundi(c.r * 15.0) + 16 * roundi(c.g * 15.0) + 256 * roundi(c.b * 15.0)
	if id <= 0 or id > _matid_names.size():
		return ""
	return _matid_names[id - 1]


func _unhandled_input(event: InputEvent) -> void:
	if matid and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var vp := get_viewport().get_visible_rect().size
		var p := Vector2i((event as InputEventMouseButton).position * Vector2(img.get_size()) / vp)
		var nm := matid_at(img, p)
		var text := "pixel %d,%d : %s" % [p.x, p.y, nm if nm != "" else "(not a course material: car, sky or empty)"]
		if nm != "":
			# noted (NOTES_FILE, the player's list of materials, e.g. the barriers: config/barriers.json)
			var f := FileAccess.open(NOTES_FILE, FileAccess.READ_WRITE if FileAccess.file_exists(NOTES_FILE) else FileAccess.WRITE)
			if f:
				f.seek_end()
				f.store_line("course %d (%s): %s%s" % [course_id, course_name(), nm, "   [barrier]" if is_barrier(nm) else ""])
				f.close()
			text += "   noted in " + ProjectSettings.globalize_path(NOTES_FILE)
		hud.message(text, 15.0)
		print(text)


## F12: the frame as shown, the same frame in the material view, and where it was taken, in
## user://captures/<date>/ (the folder is shown on screen and printed in the output).
func capture() -> void:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var dir := "user://captures/" + stamp
	DirAccess.make_dir_recursive_absolute(dir)
	var was := matid
	get_tree().paused = true
	set_matid(false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/normal.png")
	set_matid(true)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir + "/materiaux.png")
	set_matid(was)
	get_tree().paused = false
	var used := {}
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var nm := matid_at(img, Vector2i(x, y))
			if nm != "":
				used[nm] = int(used.get(nm, 0)) + 1
	var f := FileAccess.open(dir + "/infos.txt", FileAccess.WRITE)
	f.store_line("course %d  car %s  %s  frame %d  lap %d  segment %d" % [course_id, car_entry,
			"in-car view" if car.flags & 0x100 else ("hood view" if chase_back == R4Camera.HOOD else
			("chase view %d" % (chase_back + 1) if chase_back > 0 else "chase view")), frame, lap, car.seg])
	f.store_line("camera %s  yaw %d pitch %d roll %d" % [cam.pos, cam.yaw, cam.pitch, cam.roll])
	f.store_line("visible materials (sample count):")
	var names := used.keys()
	names.sort_custom(func(a, b): return used[a] > used[b])
	for nm in names:
		f.store_line("  %s  %d" % [nm, used[nm]])
	f.store_line("all materials (id = color of the F2 view):")
	for i in _matid_names.size():
		f.store_line("  %d %s" % [i + 1, _matid_names[i]])
	f.close()
	var abs_path := ProjectSettings.globalize_path(dir)
	hud.message("Capture saved to:\n" + abs_path, 15.0)
	print("capture: ", abs_path)


## The start's hold behind the black (see _physics_process): true while the race waits (the first tick done: the
## camera and the cars placed). Not the main menu's background, nor a replay.
func _warm_hold() -> bool:
	if frame < 1:
		return false                     # (the first tick runs: it places the camera and the cars)
	if _warm_done or lounge or replay.playing:
		_warm_done = true
		return false
	_warm += 1
	if _warm <= WARM_MIN or (_last_delta * 1000.0 > WARM_SLOW_MS and _warm <= WARM_MAX):
		return true
	_warm_done = true
	return false


## The hood view (R4Camera.HOOD) on `cm`: fixed on the car's body (not in the in-car view or looking back: the chase
## view's rear view then), turned about its eye by `rc`'s right-stick orbit (_orbit: none while the mirror shows).
func _hood(cm: Camera3D, v: CarView, back: int, other: bool, rc: R4Camera = null) -> void:
	if back == R4Camera.HOOD and not other and v.parts.has("body"):
		var xf := v.hood_transform(R4Camera.hood_up, R4Camera.hood_fwd)
		cm.global_transform = rc.orbited(xf) if rc else xf


## The numeric keypad in the hood view (not in the game): 8 / 2 the camera up / down, 6 / 4 ahead / back (in steps of
## 0.5 % of the car's height and length while held), 5 back to the default; saved when let go. 7 keeps the position
## for this car's model (`hood_models/<model>`, CarView.model_of: the same for its teams and colours), 9 takes it back,
## as does the start of a race (_hood_at_start).
func _hood_keys() -> void:
	_hood_slot()
	var d := Vector2(float(Input.is_key_pressed(KEY_KP_8)) - float(Input.is_key_pressed(KEY_KP_2)),
			float(Input.is_key_pressed(KEY_KP_6)) - float(Input.is_key_pressed(KEY_KP_4)))
	var reset := Input.is_key_pressed(KEY_KP_5)
	if d == Vector2.ZERO and not reset:
		if _hood_moved:
			_hood_moved = false
			# (the autoload by its path: Race is compiled before the autoloads in the tests)
			var st := get_node_or_null("/root/Settings")
			if st:
				st.set_value("race/hood_up", R4Camera.hood_up)
				st.set_value("race/hood_fwd", R4Camera.hood_fwd)
				st.save()
		return
	if reset:
		R4Camera.hood_up = R4Camera.HOOD_UP
		R4Camera.hood_fwd = R4Camera.HOOD_FWD
	R4Camera.hood_up = clampf(R4Camera.hood_up + d.x * 0.005, 0.0, 2.0)
	R4Camera.hood_fwd = clampf(R4Camera.hood_fwd + d.y * 0.005, -0.6, 0.6)
	_hood_moved = true
	hud.message("Hood camera: height %d %%   ahead %d %%   (keypad 8 / 2, 6 / 4, 5 default)" % [
			roundi(R4Camera.hood_up * 100), roundi(R4Camera.hood_fwd * 100)], 2.0)


## The race's start: the position kept for this car's model, else the common one (`race/hood_up`, `race/hood_fwd`).
func _hood_at_start() -> void:
	var st := get_node_or_null("/root/Settings")
	if st == null:
		return
	var v: Variant = st.get_value("hood_models/" + CarView.model_of(car_entry))
	var kept: bool = v is Array and (v as Array).size() == 2
	R4Camera.hood_up = float(v[0]) if kept else float(st.get_value("race/hood_up"))
	R4Camera.hood_fwd = float(v[1]) if kept else float(st.get_value("race/hood_fwd"))


func _hood_slot() -> void:
	var save := Input.is_key_pressed(KEY_KP_7)
	var load_it := Input.is_key_pressed(KEY_KP_9)
	var was := _hood_slot_down
	_hood_slot_down = save or load_it
	if was or not _hood_slot_down or chase_back != R4Camera.HOOD or car.flags & 0x100:
		return
	var st := get_node_or_null("/root/Settings")
	if st == null:
		return
	var key := "hood_models/" + CarView.model_of(car_entry)
	if save:
		st.set_value(key, [R4Camera.hood_up, R4Camera.hood_fwd])
		st.save()
		hud.message("Hood camera: position saved for this car model (keypad 9 to load it)", 2.0)
		return
	var v: Variant = st.get_value(key)
	if v is Array and (v as Array).size() == 2:
		R4Camera.hood_up = float(v[0])
		R4Camera.hood_fwd = float(v[1])
		hud.message("Hood camera: position loaded for this car model", 2.0)
	else:
		hud.message("Hood camera: no position saved for this car model (keypad 7)", 2.0)


## Right stick: orbit the camera around the car (the chase views), or look around from the hood view's eye while the
## mirror is not shown (it would show the road behind a turned view); none in the in-car view. The stick position
## gives the angle (full right = half a turn, so the front of the car; up = from above), and the camera eases back
## behind the car when the stick is released (or the view no longer allows it).
func _orbit() -> void:
	# rear view (L1 held, not in the game): R4Camera.follow(..., rear), the chase view turned round about the car,
	# its lag kept running; cut in and out (_update_visuals resets the interpolation on the change)
	# (the keys and player 1's pads, PadInput.poll; the replay polls none: the actions)
	var rear := (Input.is_action_pressed("r4_rear_view") if replay.playing else pad.held("rear")) and state >= 1
	if rear != _rear_view:
		_rear_view = rear
		cam.orbit_yaw = 0
		cam.orbit_pitch = 0
	if rear:
		return
	var v := Vector2(PadInput.solo_axis(JOY_AXIS_RIGHT_X), PadInput.solo_axis(JOY_AXIS_RIGHT_Y))
	if car.flags & 0x100:
		cam.orbit_yaw = 0     # (the in-car view: none, at once)
		cam.orbit_pitch = 0
		return
	var hood := chase_back == R4Camera.HOOD
	if hood and _mirror_shown:
		v = Vector2.ZERO
	# past the dead zone from 0, squared: the stick's small movements turn the view little, fully over it goes as far
	var m := v.length()
	v = v / m * pow((m - ORBIT_DEADZONE) / (1.0 - ORBIT_DEADZONE), 2.0) if m > ORBIT_DEADZONE else Vector2.ZERO
	var ty := int(v.x * 0x800)
	# up and down inverted: the stick down raises the view (it looks down on the car), up lowers it
	v.y = -v.y
	var tp := int(-v.y * (0x300 if v.y < 0.0 else 0xc0))
	if hood:
		tp = int(-v.y * 0x200)   # (from the eye: as far up as down)
	cam.orbit_yaw += R4.tsr(ty - cam.orbit_yaw, 3)
	cam.orbit_pitch += R4.tsr(tp - cam.orbit_pitch, 3)


## Laps of this race (FUN_8003cfbc: 0x8009fadc): LAPS_GP in Grand Prix, LAPS_TA in time attack and Extra Trial
## (6 on SHOOTING HOOPS).
func laps() -> int:
	if best_lap_mode:
		return BEST_LAP_LAPS
	if custom:
		return maxi(custom_laps, 1)
	return LAPS_GP[course_index()] if grand_prix and not extra_trial else LAPS_TA[course_index()]


## FUN_8002b9d0: 30 Hz frames -> the game's milliseconds (its random 0-31 ms left out).
static func game_ms(frames: int) -> int:
	return frames / 30 * 1000 + frames % 30 * 100 / 3


func _records_mode() -> String:
	return "" if extra_trial or demonstration or custom else ("gp" if grand_prix else "ta")


func _load_records() -> void:
	var mode := _records_mode()
	record_lap_ms = -1
	split = 2
	split_show = 0
	splits_now = [0, 0, -1]
	if mode == "":
		return
	var k := course_index()
	var cfg := _records_cfg()
	record_lap_ms = cfg.get_value(mode, "lap_%d" % k, RECORD_LAP_MS[0 if mode == "gp" else 1][k])
	splits_best = cfg.get_value(mode, "splits_%d" % k, [record_lap_ms, record_lap_ms, record_lap_ms])


## RECORDS read (SafeConfig: a damaged file copied aside before anything is saved over it).
static func _records_cfg() -> ConfigFile:
	return SafeConfig.read(RECORDS)


## The finish (FUN_8003c740, in a place < 8, time attack and Grand Prix): the records kept.
func _save_records() -> void:
	var mode := _records_mode()
	if mode == "" or race_pos >= 8 or replay.playing:
		return
	var k := course_index()
	var cfg := _records_cfg()
	var total := 0
	for t in lap_times:
		total += game_ms(t)
	var d_lap: int = RECORD_LAP_MS[0 if mode == "gp" else 1][k]
	var d_total := (d_lap - 765) * laps() + laps() * 1000 + 765
	if total < int(cfg.get_value(mode, "total_%d" % k, d_total)):
		cfg.set_value(mode, "total_%d" % k, total)
		new_total_record = true
	var old_lap := int(cfg.get_value(mode, "lap_%d" % k, d_lap))
	new_lap_record = record_lap_ms >= 0 and record_lap_ms < old_lap
	cfg.set_value(mode, "lap_%d" % k, mini(record_lap_ms, old_lap))
	if mode == "ta":
		cfg.set_value(mode, "splits_%d" % k, splits_best)
	SafeConfig.save(cfg, RECORDS)
	if mode == "ta" and not best_lap_mode:
		add_top("race", k, total, String(car_json.get("name", car_entry)), PlayerInputs.player_name(0))


## BEST LAP: a lap under the record kept at once (the lap and its splits; the player leaves when they want).
func _save_best_lap() -> void:
	var k := course_index()
	var cfg := _records_cfg()
	cfg.set_value("ta", "lap_%d" % k, record_lap_ms)
	cfg.set_value("ta", "splits_%d" % k, splits_best)
	SafeConfig.save(cfg, RECORDS)
	new_lap_record = true


## The top 10 of menu course k, `kind` "race" (the game's laps) or "lap" (BEST LAP): [[game ms, car, player, run], ...]
## the fastest first.
static func top_records(kind: String, k: int) -> Array:
	var cfg := _records_cfg()
	var a: Variant = cfg.get_value("top", "%s_%d" % [kind, k], [])
	return a if a is Array else []


## A time into the top 10 (`run` not "": the entry of that run replaced); its place (0-based), -1 out of it.
static func add_top(kind: String, k: int, ms: int, car_name: String, who: String, run := "") -> int:
	var a := top_records(kind, k)
	if run != "":
		a = a.filter(func(e): return not (e is Array and e.size() > 3 and String(e[3]) == run))
	var entry := [ms, car_name, who, run]
	a.append(entry)
	a.sort_custom(func(x, y): return int(x[0]) < int(y[0]))
	a.resize(mini(a.size(), TOP))
	var cfg := _records_cfg()
	cfg.set_value("top", "%s_%d" % [kind, k], a)
	SafeConfig.save(cfg, RECORDS)
	return a.find(entry)


## Best race time of this course and mode (records), or -1.
func record_total_ms() -> int:
	var mode := _records_mode()
	return -1 if mode == "" else int(records(mode, course_index())[1])


## The records of menu course k in mode "ta" / "gp": [lap record, best race time], game milliseconds (RECORDS, or
## the EXE's starting values).
static func records(mode: String, k: int) -> Array:
	var cfg := _records_cfg()
	var d_lap: int = RECORD_LAP_MS[0 if mode == "gp" else 1][k]
	var n: int = LAPS_GP[k] if mode == "gp" else LAPS_TA[k]
	return [int(cfg.get_value(mode, "lap_%d" % k, d_lap)),
			int(cfg.get_value(mode, "total_%d" % k, (d_lap - 765) * n + n * 1000 + 765))]


## The demo pilot (or, past the finish, the car driving on by itself: `cruise`); BenchmarkRace has its own.
func _pilot(cruise: bool) -> void:
	pad.autopilot(car, cruise)


## The player's grid slot: last of 8 in the Grand Prix, second of 2 in the Extra Trial.
func player_slot() -> int:
	if custom:
		return rival_count()
	return 1 if extra_trial else (7 if grand_prix else 0)


## AI rivals: 7 in the Grand Prix, 1 in the Extra Trial.
func rival_count() -> int:
	if custom:
		return clampi(custom_cars, 1, 8) - 1
	return 1 if extra_trial else 7


## Custom Race: the speed factor of the AI setup `su` (STAGE_TOP_KMH, CUSTOM_BOOST; 1 elsewhere). In Expert, rival 1's
## top speed at most the player's car's (its max_speed_kmh in speed units, x 0x490 / 0xa0 as RaceHud's): OUT OF
## BLUE's setups, the fastest of the stage 3 courses (BRIGHTEST NITE's), put it past the car.
func custom_speed(su: Dictionary) -> float:
	var top := float(car_json.get("max_speed_kmh", 0))
	if not custom or top <= 0.0:
		return 1.0
	var cs: int = DebugMenu.COURSE_STAGE[course_index()]
	var lv := clampi(custom_level, 0, 3)
	var f: float = top / STAGE_TOP_KMH[cs - 1] * CUSTOM_BOOST[lv]
	var base := float(_word32(su["rivals"][0], 0))
	if lv == 3 and base > 0.0:
		f = minf(f, top * 0x490 / 0xa0 / base)
	return f


## A copy of the AI setup `su` for a pace `f` (custom_speed): the rivals' top speed (record word 0) and shift speeds
## (words 10-15: each gear pulls over the same share of the top speed, else the top gear, the weakest, from the
## course's stage's speed on) scaled by `f`; the templates (what the rubber band blends the records towards) put at
## rival 1's record plus `reach` of their gap to it, in its top speed (the gap kept, not scaled: scaled, it grew by f),
## gears' pull (words 4-9), shift speeds and cornering (16-17); the launch top speed (word 20, the start boost: ~2800
## on every course, whatever its stage) left as it is.
## (The 32-bit words as RivalCar._s32 reads them: low 16 bits, then the high ones.)
## The words of an AI record that are speeds, scaled with its top speed (_scaled_setup): the gear changes' (10-15)
## and turn_fall (17: the speed from which the rival can hardly turn, FUN_80047ff0; left as it was, a rival made faster
## reached it sooner and slowed down far more in the bends than in the Grand Prix).
const SPEED_WORDS := [10, 11, 12, 13, 14, 15, 17]


static func _scaled_setup(su: Dictionary, f: float, reach := 1.0) -> Dictionary:
	var out := su.duplicate(true)
	var r1: Array = su["rivals"][0]
	var top1 := _word32(r1, 0)
	for rec: Array in out["rivals"]:
		_set_word32(rec, 0, roundi(_word32(rec, 0) * f))
		for i in SPEED_WORDS:
			rec[i] = roundi(int(rec[i]) * f)
	for rec: Array in out["templates"]:
		_set_word32(rec, 0, roundi(top1 * f + (_word32(rec, 0) - top1) * reach))
		for i in range(4, 18):
			var a := float(r1[i]) * (f if i in SPEED_WORDS else 1.0)
			var b := float(rec[i]) * (f if i in SPEED_WORDS else 1.0)
			rec[i] = roundi(a + (b - a) * reach)
	return out


## Custom Race: a rival never above its own car's top speed (no cheating) but during the start boost: its record's
## top speed (word 0) and the one of the profile the rubber band pulls it to (the template's word 0: the blend stays
## between the two) capped at the max_speed_kmh of the car it drives, in the game's units (km/h x 0x490 / 0xa0); the
## GP start boost's (word 20, launch_top, ~2,800 on every course) left as it is, over its ramp_frames. Its speed never
## goes over ai_vmax, made of these.
static func _cap_rival(r: RivalCar, k: int, models: Array) -> void:
	var kmh := float((models[k] as Dictionary).get("max_speed_kmh", 0))
	if kmh <= 0.0:
		return
	var top := int(kmh * 0x490 / 0xa0)
	var rec := Array(r.rec)
	var tmpl := Array(r.tmpl)
	_set_word32(rec, 0, mini(_word32(rec, 0), top))
	_set_word32(tmpl, 0, mini(_word32(tmpl, 0), top))
	r.rec = PackedInt32Array(rec)   # (native arrays: set whole)
	r.tmpl = PackedInt32Array(tmpl)
	r.ai_vmax = _word32(rec, 0) << 8


static func _word32(rec: Array, i: int) -> int:
	return (int(rec[i]) & 0xffff) | (int(rec[i + 1]) << 16)


static func _set_word32(rec: Array, i: int, v: int) -> void:
	rec[i] = v & 0xffff
	rec[i + 1] = v >> 16


## Menu course 0..7 of the R4.BIN entry (1, 3, .. 15).
func course_index() -> int:
	return clampi((course_id - 1) / 2, 0, 7)


func course_name() -> String:
	return COURSE_NAMES[course_index()]


func _laps() -> void:
	if state < 2 or state >= 4:
		return
	var l := floori(float(car.progress()) / path.lap_length) + 1
	var ta := not grand_prix
	if ta and lap >= 1 and lap <= laps():
		splits_now[split] = game_ms(frame - lap_start)
	if l > lap:
		var best := false
		var old_ref := -1
		if lap < 1:
			# the start line crossed: the clock starts here (FUN_8003c740: the car's lap, +0x2aa, goes from 0 to 1 when its
			# progress reaches 0; its lap's frames, 0x800f4d58[lap - 1], count only while lap > 0, and the race's time
			# 0x800f4e14 is their sum): the run from the grid, behind the line, is not timed
			lap_start = frame
			race_start = frame
		if lap >= 1:
			var t := frame - lap_start
			lap_times.append(t)
			if t < best_lap or best_lap < 0:
				best_lap = t
			# the "best lap" call: under the course's lap record (the Extra Trial: the race's best lap)
			best = t == best_lap if record_lap_ms < 0 else game_ms(t) < record_lap_ms
			if best and record_lap_ms >= 0:
				record_lap_ms = game_ms(t)
				if ta:
					old_ref = int(splits_best[2])
					splits_best = splits_now.duplicate()
				if best_lap_mode and not replay.playing:
					_save_best_lap()
			if best_lap_mode and t == best_lap and not replay.playing and _records_mode() == "ta":
				if _run == "":
					_run = str(Time.get_unix_time_from_system())
				add_top("lap", course_index(), game_ms(t), String(car_json.get("name", car_entry)),
						PlayerInputs.player_name(0), _run)
			lap_start = frame
		if ta:
			split_show = 0 if l == 1 else 60
			_split_event()
			if old_ref >= 0:
				split_ref = old_ref   # the record beaten (the splits already this lap's)
			split_record = old_ref >= 0
			split = 0
		lap = l
		if not replay.playing:
			announcer.new_lap(lap, laps(), best)
		if lap > laps():
			state = 4
			finish_frame = frame
			if not replay.playing:
				finish_pos = race_pos if ai else 1
				finish_time = frame - race_start
				finish_laps = lap_times.duplicate()
			_save_records()
			if not replay.playing:
				announcer.finish(race_pos)
				# the times board after the finish is silent: the music comes back with the replay (OPTIONS > Music
				# Shuffle: the songs go on, through the replay)
				if not music_shuffle:
					audio.fade_music(1.0)
	elif ta and split < 2 and lap >= 1 and car.progress() >= (lap - 1) * path.lap_length + (split + 1) * path.lap_length / 3:
		split_show = 60
		_split_event()
		split_record = false
		split += 1
	# FUN_8003c4b4, once a frame: the split shown counts down; its call at once, at the two thirds
	if split_show > 0:
		split_show -= 1
		if split_show == 59 and split_last < 2 and not replay.playing:
			announcer.say(0x15 if split_time < split_ref else 0x16)


func _split_event() -> void:
	split_last = split
	split_time = splits_now[split]
	split_ref = splits_best[split]


## Announcer calls that are not on the lap line (Announcer).
func _announce() -> void:
	if state != 0 and frame < 0x14c:
		announcer.countdown(frame)
	if state < 2 or state >= 4:
		return
	announcer.final_lap(car.progress(), path.lap_length, laps(), car.seg)
	if ai:
		var mine := car.progress()
		var behind := {}
		var leader := 0x7fffffff
		for en in ai.order:
			if en[2] == car:
				continue
			# every rival, ahead too (FUN_80049870 tests the gap of each, whatever its sign): those ahead are marked
			# as called out at once, so passing them says nothing; only one falling 6000 behind and coming back is
			behind[int(en[0])] = mine - int(en[1])
		if race_pos == 2:
			leader = mine - int(ai.order[0][1])
		announcer.rivals(behind, leader)


func _update_visuals() -> void:
	var c := car
	var incar := c.flags & 0x100 != 0 and state != 0 and not (replay and replay.playing)
	view.place(c, incar or demonstration)          # the demonstration: no player car
	if ai:
		for k in rival_views.size():
			rival_views[k].place(ai.rivals[k], false)
	# orbit pivot: centre of the body mesh (the model origin sits at the car's reference point, not its middle)
	cam.apply_to(camera, view.body_centre() if not incar else Vector3.INF, R4.basis_from(view.chassis_m).y)
	if _following:
		_following = false
		_hood(camera, view, chase_back, incar or _rear_view, cam)
	# view switch (in-car / chase 1-3 / hood / rear view): cut to the new place; reset after the new transform is set,
	# or the display still slides from the old one over the next frame
	var mode := [incar, chase_back, _rear_view]
	if mode != _cam_mode:
		if not _cam_mode.is_empty():
			camera.reset_physics_interpolation()
		_cam_mode = mode
	if _front_cam and view.parts.has("body"):
		# debug (--frontcam): look at the car from 5 m ahead, to see the headlights
		var body_xf := (view.parts["body"] as Node3D).global_transform
		var fwd := -body_xf.basis.z.normalized()
		camera.global_transform = Transform3D.IDENTITY.looking_at(-fwd, Vector3.UP).translated(body_xf.origin + fwd * 5.0 + Vector3.UP * 0.5)
	if _look_actor >= 0 and actors and _look_actor < actors.actors.size():
		# debug (--lookactor=N[,dist]): look at actor N from `dist` metres (default 60), once it is shown
		var ac: CourseActors.Actor = actors.actors[_look_actor]
		if ac.active == 1 or ac.node.visible:
			var at := R4.render_to_godot(ac.pos.x, ac.pos.y, ac.pos.z)
			if actors._world.has(_look_actor):
				at = (actors._world[_look_actor] as MeshInstance3D).get_aabb().get_center() * R4.UNIT
			camera.global_transform = Transform3D.IDENTITY.looking_at(Vector3(-0.6, -0.35, -0.7), Vector3.UP).translated(
					at + Vector3(0.6, 0.35, 0.7).normalized() * _look_dist)
	if not _look_at.is_empty():
		camera.global_transform = Transform3D.IDENTITY.translated(_look_at[1]).looking_at(_look_at[0], Vector3.UP)
	_car_lods()
	view.update_lights(c, camera, incar or demonstration)
	if ai:
		# (the demonstration: no player car, the reflections' cube at the camera: _cube_centre)
		var rear_eye := view.body_centre()
		if not rear_eye.is_finite():
			rear_eye = camera.global_position
		for k in rival_views.size():
			rival_views[k].lights.rear_viewer = rear_eye
			rival_views[k].update_lights(ai.rivals[k], camera, false, 0,
					lighter_rival_lights and not _in_view(rival_views[k], camera))
	sky.global_position = camera.global_position
	_sky_by_segment(actors.seg if actors else 0)
	actors.update_visuals(self)
	if audio and audio.player_engine and not demonstration:   # the demonstration: the music alone
		audio.update(self)


## Whether a car may show in `eye`'s view: its body's middle within IN_VIEW_R metres of the frustum (a car at the
## screen's edge keeps its trails).
const IN_VIEW_R := 4.0


static func _in_view(v: CarView, eye: Camera3D) -> bool:
	if not v.parts.has("body"):
		return false
	var p := (v.parts["body"] as Node3D).global_position
	for pl: Plane in eye.get_frustum():
		if pl.distance_to(p) > IN_VIEW_R:
			return false
	return true


## FUN_8002dc00's levels of detail (CarView.set_lod, OPTIONS > Video "Car detail distance"): racing, the rivals by
## their distance to the camera and the player's car always whole (FUN_8002d630); in the replay and the
## demonstration (FUN_8002e554(6)) every car, on the replay's farther thresholds.
func _car_lods() -> void:
	var tv := replay.playing or demonstration
	# the scripted intro (race queens): every car in full detail (not in the game). Its cameras stand far off and
	# zoom in (projection H up to 1340 against 290): by the distance the rivals came out at level 3, nothing but
	# their lights (the Extra Trial's rival, the player's car out of the shot: no car at all)
	if state == 0 and intro != null and intro.visible:
		view.set_lod(0)
		for v: CarView in rival_views:
			v.set_lod(0)
		CarView.pick_shadows([view], rival_views, [camera])
		return
	view.set_lod(view.lod_for(lod_distance(camera, car), CarView.LOD_REPLAY) if tv else 0)
	if ai:
		for k in rival_views.size():
			var v: CarView = rival_views[k]
			v.set_lod(v.lod_for(lod_distance(camera, ai.rivals[k]), CarView.LOD_REPLAY if tv else CarView.LOD_RACE))
	CarView.pick_shadows([view], rival_views, [camera])   # (Car shadows Projected: the nearest)


## FUN_8002dc00's distance of a car: |x| + |z| of its reference point in the camera's frame, in geometry units.
static func lod_distance(eye: Camera3D, c: CarPhysics) -> float:
	if eye == null:
		return 0.0
	var v := eye.global_transform.affine_inverse() * R4.render_to_godot(c.r_x, c.r_y, c.r_z)
	return (absf(v.x) + absf(v.z)) / R4.UNIT


## FUN_80017cb8: by the camera's segment, the sky's fade to black (tunnels) and whether the horizon panorama is
## drawn (only the first n objects of child 001); course.json 'sky' (tools/godot_course.py sky_tables).
func _sky_by_segment(seg: int) -> void:
	var st := sky_state(seg)
	sky_fade = st[0]
	RenderingServer.global_shader_parameter_set("r4_sky_fade", st[0] / 4096.0)
	_sky_pano.visible = st[1]


## The sky at a camera segment: [the fade to black (0-0x1000), the horizon panorama shown].
func sky_state(seg: int) -> Array:
	var t: Dictionary = course_json.get("sky", {})
	var fade := 0
	var f = t.get("fade")
	if f != null:
		var k := 0
		while k < f.size() - 1 and int(f[k][0]) < seg:
			k += 1
		var v := int(f[k][1])
		if k > 0:
			var pv := int(f[k - 1][1])
			if pv + v == 0x2000:
				v = 0x1000
			elif pv + v != 0 and seg != int(f[k][0]):
				var ir0 := (int(f[k][0]) - seg) * 0x1000 / (int(f[k][0]) - int(f[k - 1][0]))
				v += (pv - v) * ir0 >> 12
			elif pv + v == 0:
				v = 0
		fade = v
	var o = t.get("objects")
	var n := 3
	if o != null:
		var k := 0
		while k < o.size() - 1 and int(o[k][0]) < seg:
			k += 1
		n = int(o[k][1])
	return [fade, n > 2]


## Team 0..3 of the car entry (the decal set 338-657, e.g. the PAC-MAN car 517, repeats the layout 320 further).
func team_index() -> int:
	if car_team != "":
		return maxi(["DRT", "MMM", "PRC", "RTS"].find(car_team), 0)
	return clampi(((int(car_entry) - 18) % 320) / 80, 0, 3)


## Total time since the start line (the game's sum of the laps: 0 on the run from the grid), and time of the
## current lap (30 Hz frames).
func race_time() -> int:
	if state < 2 or lap < 1:
		return 0
	return (finish_frame if finish_frame >= 0 else frame) - race_start


func lap_time() -> int:
	if state < 2 or finish_frame >= 0 or lap < 1:
		return 0
	return frame - lap_start
