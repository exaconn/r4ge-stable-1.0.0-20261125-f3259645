## The Grand Prix rules presentation, played when a new Grand Prix starts (table 0 screens 1 / 2: FUN_8001c0f0,
## FUN_8001c144; data tools/godot_gp_rules.py, data/gp/rules): the narration (XA 0), the rules text typed in the
## box page after page at its own pace (0728 message 0, each page held its duration at 60 Hz, from the narration's
## second 1: FUN_80032e24 in its timed mode), and the scene the game times on the same clock (page times
## 0x8009e6c8), ported state by state:
## - the title: three chevrons sliding together (FUN_8001b8a8) and REAL RACING ROOTS '99, over the 8 races as 8
##   boxes seen from above, the view gliding along them;
## - each heat (1st-Heat R1 / R2, 2nd-Heat R3 / R4, Final GP R1-R4 with their circuits and dates) by its boxes,
##   turning over (FUN_8001bd38: 0x20 a frame, coming to rest on a quarter turn), the view moving from heat to
##   heat (camera keys 0x8009e71c, eased over 32 frames);
## - the whole season, the row of arrows (FUN_8001bc7c) and each race's box turning in turn (the chances);
## - each heat's qualifying place over its red chevrons, then the winner (1st everywhere), then the trophy turning
##   (0931/001) and REAL RACING ROOTS '99, then the waving flag (FUN_800420b8, set up by FUN_80041f1c(0, 1, 3,
##   0xb4, 0x60): the chevron picture, 0677 TIM 2 at 0x8009ff84, over a sheet of 6 x 6 cells, 3 points a cell
##   across, 180 x 96 units; each point pushed out by 8 x (sin(0x40 t + 0x200 x its column) + sin(0x40 t + 0x100 x
##   its row)) of 4096 a turn, shaded by its depth; fading in from black by +0x9a, 8 a frame, from state 0x33).
## The sprites (FUN_8001baf0: the menu screen's 320 x 480, additive, their level 0..0x80 fading by steps), the
## underlines (FUN_8001bbbc: 2 rows growing to their width), the models lit from black (FUN_8001b680: the
## colour 1 - cos, the back sin of their level / 4). Start (or A) ends it: the team choice comes next.
## Port choices: the 3D at the window's own pixel size and 16:9 (the game's vertical view, wider), the menu screen
## (320 x 480 at its 4:3) centred on it; the sprites' words (TEXTS) written with the menu font over the ink box of
## the game's letters; the text's frame (DialogueBox) lit by its own GlowLayer as the menus' boxes.
## The stage is scenes/gp_rules_scene.tscn (edited in the scene): the 3D world %Viewport (its light, the camera
## %Camera, %World at game units: the boxes, chevrons and trophy added from the rules' data) shown by %View, the
## waving flag %Flag and the sprites %Overlay (additive) drawn here, the text box %Dialogue (a DialogueBox) lit by
## %Glow, the narration %Narration.
class_name GpRulesScene
extends Control

signal finished

const SCENE := "res://scenes/gp_rules_scene.tscn"
const DIR := "res://data/gp/rules/"
const FPS := 60.0
const TEXT_START := 60                         # the text box's first page (frames of the narration)
const K := 0.01                                # game units -> metres
const PXS := Vector2(3.0, 1.5)                 # a pixel of the menu screen (320 x 480 on the 960 x 720 4:3)
const LEFT := 160.0                            # its left edge on the 1280 x 720 layout
const TROPHY_Z := 2800.0                       # its depth in the view (0x8009ea68 + 8)
const TROPHY_CENTRE_Y := 200.0                 # its window's centre row (72 + 256 / 2, of 480)
const ChevronShapes := preload("res://scripts/chevron_shapes.gd")
const ARROW := [Vector2(0, 2), Vector2(4, 7.5), Vector2(0, 13)]   # the arrow (_arrow_row), in the sheet's pixels
## The words of the sprite page (by the u, v of the sprite; a line each, top to bottom), as the game's letters.
const TEXTS := {
	Vector2i(80, 0): ["REAL RACING ROOTS '99"], Vector2i(64, 20): ["1st"], Vector2i(88, 20): ["2nd-Heat"],
	Vector2i(116, 20): ["-Heat"], Vector2i(64, 48): ["Final"], Vector2i(120, 48): ["GP RRR'99"],
	Vector2i(64, 76): ["The winner of"],
	Vector2i(0, 112): ["1st Place"], Vector2i(36, 112): ["2nd Place"], Vector2i(76, 112): ["3rd Place"],
	Vector2i(0, 128): ["R1 / Circuit \"Helter Skelter\"", "05/01 (sat) 11:30 Yokohama,Japan"],
	Vector2i(0, 156): ["R2 / Circuit \"Wonderhill\"", "05/15 (sat) 17:30 Fukuoka,Japan"],
	Vector2i(0, 184): ["R3 / Circuit \"Edge of the earth\"", "07/01 (Thu) 20:45 New York,U.S.A."],
	Vector2i(0, 212): ["R4 / Circuit \"Out of Blue\"", "07/15 (Thu) 06:30 Yokohama,Japan"],
	Vector2i(116, 128): ["R1 / Circuit \"Phantomile\"", "09/24 (Fri) 12:00 Yokohama,Japan"],
	Vector2i(116, 156): ["R2 / Circuit \"Brightest nite\"", "10/22 (Fri) 21:45 New York,U.S.A."],
	Vector2i(116, 184): ["R3 / Circuit \"Heaven and hell\"", "11/26 (Fri) 15:00 Fukuoka,Japan"],
	Vector2i(116, 212): ["R4 / Circuit \"Shooting Hoops\"", "12/31 (Fri) 23:45 Los Angeles,U.S.A."],
	Vector2i(0, 240): ["1st - Heat"], Vector2i(36, 240): ["2nd - Heat"], Vector2i(76, 240): ["Final GP"],
	Vector2i(108, 240): ["Qualify"],
}

static var _data: Dictionary

var t := 0                                     # +0x46: frames since the narration started
var _state := 4                                # 0x8010c0ac
var _local := 0                                # +0x44
var _page_i := 0                               # +0x40: the next page time
var _lv := PackedInt32Array()                  # +0x48..+0x54: sprite levels; +0x74..+0x80 their steps
var _lv_step := PackedInt32Array()
var _bar := PackedInt32Array()                 # +0x56..+0x5c: underline levels, +0x5e..+0x64 widths,
var _bar_w := PackedInt32Array()               # +0x82..+0x88 their steps
var _bar_step := PackedInt32Array()
var _m := PackedInt32Array()                   # +0x66..+0x72: model levels (boxes 0-1, 2-3, 4-7, chevrons x 3,
var _m_step := PackedInt32Array()              # trophy), +0x8a..+0x96 their steps
var _flash := 0                                # +0x9a / +0x98: the flag's level (0..0x100)
var _flag_t := 0                                # its frame counter (FUN_800420b8's +0, a byte)
var _flash_step := 0
var _title_scale := 0x1000                     # +0x9c
var _key := 0                                  # +0x9e / +0xa0: the camera key, its blend from the last
var _blend := 0
var _turning := 0                              # +0xa2: which boxes turn
var _moving := 0                               # +0xa4: boxes still turning
var _arrows := 0                               # +0xa6
var _trophy_turn := 0                          # +0xa8
var _box_turn := PackedInt32Array()            # +0xaa..: the boxes' angles
var _cam_pos := Vector3i.ZERO                  # 0x1f800008
var _cam_rot := Vector3i.ZERO                  # 0x1f800018: x, y, z
var _clock := 0.0                              # frames, smooth (the narration's clock followed: _process)
var _frac := 0.0                               # the display between the last two frames (0..1)
var _prev := {}                                # the moving parts one frame before (_snapshot)
var _done := false
var _boxes: Array[MeshInstance3D] = []
var _chevrons: Array[MeshInstance3D] = []
var _trophy: MeshInstance3D
var _sheet: Texture2D
var _page_ends := PackedInt32Array()           # the text's page ends (frames)
var _words: SpriteText


@onready var _vp: SubViewport = %Viewport       # then the window's pixel size (_process)
@onready var _cam: Camera3D = %Camera
@onready var _world: Node3D = %World
@onready var _flag: Control = %Flag             # the waving flag (_draw_flag)
@onready var _overlay: Control = %Overlay
@onready var _dialogue: DialogueBox = %Dialogue
@onready var _narration: AudioStreamPlayer = %Narration


static func make() -> GpRulesScene:
	return (load(SCENE) as PackedScene).instantiate()


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "rules.json"))
	return _data


func _init() -> void:
	for a in [_lv, _lv_step]:
		a.resize(7)
	for a in [_bar, _bar_w, _bar_step]:
		a.resize(4)
	for a in [_m, _m_step]:
		a.resize(7)
	_box_turn.resize(8)


func _ready() -> void:
	(%View as TextureRect).texture = _vp.get_texture()
	_flag.draw.connect(_draw_flag)
	_overlay.draw.connect(_draw_overlay)
	# the text's frame lit as the menus' (GlowLayer)
	(%Glow as GlowLayer).draw_fn = func(g: GlowLayer): g.outline_shape(_dialogue.shape(), false, 0.15)
	_narration.bus = AudioBuses.bus(AudioBuses.MUSIC)
	var d := data()
	_sheet = AssetPath.res(DIR + "sprites.png")
	_words = SpriteText.new(_sheet)
	var box_mesh := _mesh("box.bin", AssetPath.res(DIR + "box.png"))
	for p: Array in d["boxes"]:
		var mi := MeshInstance3D.new()
		mi.mesh = box_mesh.duplicate()
		_dup_materials(mi)
		mi.position = _godot(p)
		_world.add_child(mi)
		_boxes.append(mi)
	var models := ["chevrons_2.bin", "chevrons_2.bin", "chevrons_4.bin"]
	for k in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh(models[k], null)
		_dup_materials(mi)
		mi.position = _godot(d["chevrons"][k])
		_world.add_child(mi)
		_chevrons.append(mi)
	_trophy = MeshInstance3D.new()
	_trophy.mesh = AssetPath.res(DIR + "trophy.obj")
	# polished gold: the game's gold reflection map read by the normal (gold_env.gdshader), both sides drawn
	_trophy.material_override = TrophyLook.gold()
	# FUN_8001bef0 > FUN_800197c0: drawn in the view's own space, 2800 ahead (0x8009ea68 as the translation), in the
	# window 0x800101e4 (96, 72, 128 x 256 of the 320 x 480 screen) centred on it: 12 rows (of 240) under the view's
	# centre (176 / 2)
	_trophy.position = Vector3(0.0, -(TROPHY_CENTRE_Y - float(d["centre"][1])) / 2.0 * TROPHY_Z / float(d["projection"]),
			-TROPHY_Z) * K
	_cam.add_child(_trophy)
	var msg := GpData.message(GpData.RULES, 0)
	var end := TEXT_START
	for p: Dictionary in msg.get("pages", []):
		end += int(p["duration"])
		_page_ends.append(end)
	_dialogue.play(0, msg)
	_dialogue.auto = true
	_cam_pos = _v3(d["camera_keys"][0])
	var a: Array = d["start_angles"]
	_cam_rot = Vector3i(int(a[0]), int(a[1]), int(a[2]))
	var f := MusicPlayer.xa(0)
	if f != "" and AssetPath.exists(MusicPlayer.DIR + f):
		var s := MusicPlayer.looped(AssetPath.res(MusicPlayer.DIR + f) as AudioStream, false)
		_narration.stream = s
		_narration.play()
	_apply()


func _mesh(file: String, page: Texture2D) -> ArrayMesh:
	var res := R4Mesh.load_mesh(DIR + file, true)
	var mesh: ArrayMesh = res[0]
	var names: Array = res[1]
	for i in names.size():
		var m := StandardMaterial3D.new()
		var nm: String = names[i]
		if nm.begins_with("flat_"):
			var rgb := nm.substr(5, 6).hex_to_int()
			m.albedo_color = Color8(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255)
		else:
			m.albedo_texture = page
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			R4Mesh.shift_uv(m)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(i, m)
	return mesh


## Each instance its own materials (they fade on their own).
func _dup_materials(mi: MeshInstance3D) -> void:
	for i in mi.mesh.get_surface_count():
		mi.mesh.surface_set_material(i, mi.mesh.surface_get_material(i).duplicate())


static func _v3(a: Array) -> Vector3i:
	return Vector3i(int(a[0]), int(a[1]), int(a[2]))


static func _godot(a: Array) -> Vector3:
	return Vector3(float(a[0]), -float(a[1]), -float(a[2]))


func _process(delta: float) -> void:
	if _done:
		return
	var px := Vector2i((size * get_viewport_transform().get_scale()).round())
	if px.x > 0 and px.y > 0 and px != _vp.size:
		_vp.size = px
	# the narration's clock (XA position), followed smoothly: the position moves by the audio's mix blocks (about
	# 20 ms: 0, 1 or 2 frames at a time, a jerky 30-odd frames a second); the frames counted from the display's own
	# time, drawn towards the narration's (snapped when far off)
	_clock += delta * FPS
	if _narration.playing:
		var pos := (_narration.get_playback_position() + AudioServer.get_time_since_last_mix()
				- AudioServer.get_output_latency()) * FPS
		_clock = pos if absf(pos - _clock) > 6.0 else _clock + (pos - _clock) * minf(1.0, delta * 4.0)
	var target := int(_clock)
	var n := 0
	while t < target and n < 8 and not _done:
		_prev = _snapshot()
		_step()
		n += 1
	if t < target:
		t = target
		_clock = float(t)
	# drawn a frame late, between the last two frames (the display's rate, not the game's 60 Hz)
	_frac = clampf(_clock - t, 0.0, 1.0)
	_dialogue.show_page(_text_page())
	_apply()
	_overlay.queue_redraw()
	_flag.queue_redraw()


## The text's page at frame t (its pages held their duration from TEXT_START).
func _text_page() -> int:
	for k in _page_ends.size():
		if t < _page_ends[k]:
			return k
	return _page_ends.size() - 1


## Start / A: the presentation ends there (the game fades out to the team choice).
func skip() -> void:
	if _done:
		return
	_done = true
	_narration.stop()
	finished.emit()


func _page_reached() -> bool:
	var pt: Array = data()["page_times"]
	return _page_i < pt.size() and t >= int(pt[_page_i])


func _next_page() -> void:
	_page_i += 1


## One 60 Hz frame of FUN_8001c144 from its state 4 (the narration started).
func _step() -> void:
	var d := data()
	match _state:
		4:
			_lv[0] = 0x80
			_title_scale = 0x1000
			_lv[1] = 0
			_page_i = 0
			t = 0
			_local = 0
			_state = 5
		5:
			if t > 0xb3:
				if _title_scale > 0:
					_title_scale -= 0x100
				if t >= 0xe4 and t - 0xe4 < 0xed:
					_cam_pos.x += 3
				match t:
					0xd4: _lv_step[1] = 4
					0xe4: _set_m_step([0, 1, 2], 0x80)
					0x1b0: _set_m_step([0, 1, 2], -0x80)
					0x1c0:
						_lv_step[0] = -4
						_lv_step[1] = -4
				if _page_reached():
					_next_page()
					_state = 6
					_local = 0
		6:
			if _local >= 0x20:
				_cam_rot = Vector3i.ZERO
				_cam_pos = _v3(d["camera_keys"][1])
				_heat_start(3)
				_m_step[0] = 0x80
				for k in 3:
					_m[k] = 0
				_state = 7
		7, 10:
			_heat_cues(0x38, [0, 1, 2])
		8, 11, 14:
			if _page_reached():
				_next_page()
				_lv_steps_to([0, 1, 2] if _state != 14 else [0, 1, 2, 3, 4], -4)
				_bar_step[0] = -8
				match _state:
					8:
						_turning = 0xc
						_move_to(2)
						_m_step[0] = -0x80
						_m_step[1] = 0x80
					11:
						_turning = 0xf0
						_move_to(3)
						_m_step[1] = -0x80
						_m_step[2] = 0x80
					14:
						_m_step[0] = 0x80
						_m_step[1] = 0x80
						_move_to(4)
						_turning = 0
				_state += 1
				_local = 0
		9, 12:
			if _local >= 0x20:
				_heat_start(-1)
				if _state == 9:
					_box_turn[0] = 0
					_box_turn[1] = 0
				else:
					_box_turn[2] = 0
					_box_turn[3] = 0
				_state += 1
		13:
			_heat_cues(0x50, [0, 1, 2, 3, 4])
		15:
			if _local >= 0x20 and _moving == 0:
				_bar[0] = 0x100
				_bar_w[0] = 0
				_lv[1] = 0
				_lv[0] = 0
				for k in [3, 4, 5]:
					_m[k] = 0
				_lv_step[0] = 4
				_local = 0
				_state = 16
		16:
			if _local < 0x38:
				match _local:
					8: _bar_step[0] = 0x200
					0xc: _set_m_step([3, 4, 5], 0x40)
					0x18: _lv_step[1] = 4
			else:
				_arrows = 0xfff
				_local = 0
				_state = 17
		17:
			if _page_reached():
				_next_page()
				_state = 19
				_arrows = 0
				_turning = 1
				_local = 0
		19:
			if _page_reached():
				_next_page()
				_state = 21
				_arrows = 1
				_turning = 2
				_local = 0
		21:
			if _page_reached():
				_next_page()
				_state = 23
				_arrows = 0
				_turning = 0
				_local = 0
		23:
			if _moving == 0:
				_lv_step[1] = -4
				_set_m_step([0, 1, 2, 3, 4, 5], -0x40)
				_local = 0
				_state = 24
		24:
			if _local >= 0x20:
				_local = 0
				_state = 27
		27:
			if _page_reached():
				_next_page()
				for k in 3:
					_bar[k] = 0x100
					_bar_w[k] = 0
				_set_m_step([3, 4, 5], 0x40)
				for k in 7:
					_lv[k] = 0
				_lv_step[0] = 8
				_local = 0
				_state = 25
		25:
			if _local == 0x20:
				_set_m_step([3, 4, 5], 0)
			if _page_reached():
				_next_page()
				_m_step[3] = 0x40
				_local = 0
				_state = 28
		28, 30, 32:
			# 0x1c / 0x1e / 0x20: a heat's qualifying place, its texts and underline in turn
			var k := (_state - 28) / 2
			if _local < 0x44:
				match _local:
					0x10: _lv_step[1 + 2 * k] = 4
					0x18: _bar_step[k] = 0x200
					0x24: _lv_step[2 + 2 * k] = 4
			else:
				_local = 0
				_state += 1
		29, 31:
			if _page_reached():
				_next_page()
				_m_step[4 if _state == 29 else 5] = 0x40
				_local = 0
				_state += 1
		33:
			if _page_reached():
				_next_page()
				_lv_steps_to([0, 1, 2, 3, 4, 5, 6], -4)
				for k in 3:
					_bar_step[k] = -8
				_local = 0
				_state = 34
		34, 38, 43:
			# 0x22 / 0x26 / 0x2b: the view to the heat's chevrons
			if _local >= 0x20:
				_move_to({34: 5, 38: 6, 43: 7}[_state])
				_local = 0
				_state = {34: 35, 38: 40, 43: 44}[_state]
		35, 40, 44:
			# 0x23 / 0x28 / 0x2c: the winner's texts and underline from black
			if _local >= 0x20:
				_bar[0] = 0x100
				_lv[0] = 0
				_bar_w[0] = 0
				_lv_step[0] = 4
				_local = 0
				_state += 1
		36, 41, 45:
			if _local < 0x44:
				match _local:
					0x10: _lv_step[1] = 4
					0x18: _bar_step[0] = 0x200
					0x24: _lv_step[2] = 4
			else:
				_local = 0
				_state += 1
		37, 42, 46:
			if _page_reached():
				_next_page()
				_lv_steps_to([0, 1, 2], -4)
				_bar_step[0] = -8
				_m_step[{37: 3, 42: 4, 46: 5}[_state]] = -0x80
				_local = 0
				_state += 1
		47:
			# 0x2f: the trophy
			if _local >= 0x20:
				_bar[0] = 0x100
				_bar_w[0] = 0x1000
				_lv_step[1] = 4
				_lv[0] = 0x80
				_lv[1] = 0
				_m[6] = 0
				_m_step[6] = 0x80
				_cam_pos = _v3(d["trophy_view"])
				_local = 0
				_state = 48
		48:
			if _local >= 0x20:
				_local = 0
				_state = 49
		49:
			if _page_reached():
				_next_page()
				_lv_step[0] = -4
				_lv_step[1] = -4
				_bar_step[0] = -8
				_m_step[6] = -0x80
				_local = 0
				_state = 50
		50:
			if _local >= 0x20:
				_cam_rot = Vector3i(0x400, 0, 0)
				_cam_pos = _v3(d["end_view"])
				_lv[0] = 0
				_lv_step[0] = 8
				_flash_step = 8
				_local = 0
				_state = 51
		51:
			if _local > 0x1f:
				_local = 0
				_state = 52
		52:
			if _page_reached():
				_state = 53
				skip()
	_local += 1
	t += 1
	_tick()


## FUN_800420b8: the waving flag, its 19 x 7 points projected from 300 units away (the sheet about 540 px wide,
## over the text box), each cell's quad textured with its part of the chevrons (the picture three times across, as
## the chevrons' icon) and shaded by its points' depth.
func _draw_flag() -> void:
	if _flash <= 0:
		return
	var tex := GpHeatCard.chevron()
	if tex == null:
		return
	const NX := 19
	const NY := 7
	const D := 300.0
	var k_scale := 3.0 * D
	var ft := _flag_t - (1.0 - _frac) if not _prev.is_empty() and _prev["flag"] != _flag_t else float(_flag_t)
	var centre := Vector2(640, 250)
	var pts := PackedVector2Array()
	var shade := PackedFloat32Array()
	for j in NY:
		for i in NX:
			var a1 := (0x40 * ft + 0x200 * i) / 4096.0 * TAU
			var a2 := (0x40 * ft + 0x100 * j) / 4096.0 * TAU
			var z := 8.0 * (sin(a1) + sin(a2))
			var p := Vector3(10.0 * (i - 9), 16.0 * (3 - j), z)
			var k := k_scale / (D + p.z)
			pts.append(centre + Vector2(p.x, -p.y) * k)
			shade.append(clampf(0.95 - z / 48.0, 0.4, 1.0))
	var lv := _flash / 256.0
	for j in NY - 1:
		for i in NX - 1:
			var idx := [j * NX + i, j * NX + i + 1, (j + 1) * NX + i + 1, (j + 1) * NX + i]
			var poly := PackedVector2Array()
			var uvs := PackedVector2Array()
			var cols := PackedColorArray()
			for n in idx:
				poly.append(pts[n])
				uvs.append(Vector2(3.0 * (n % NX) / (NX - 1), float(n / NX) / (NY - 1)))
				var c: float = shade[n] * lv
				cols.append(Color(c, c, c))
			_flag.draw_polygon(poly, cols, uvs, tex)


## A heat's page: its underline and first text (FUN_8001c144 states 6, 9, 12).
func _heat_start(turn: int) -> void:
	_bar[0] = 0x100
	_lv[0] = 0
	_bar_w[0] = 0
	_lv_step[0] = 4
	if turn >= 0:
		_turning = turn
	_local = 0


## The heat's texts lighting in turn, then its underline (states 7, 10, 13).
func _heat_cues(length: int, _rows: Array) -> void:
	if _local < length:
		match _local:
			8: _bar_step[0] = 0x200
			0xc: _lv_step[1] = 4
			0x18: _lv_step[2] = 4
			0x24: _lv_step[3] = 4
			0x30: _lv_step[4] = 4
	else:
		_local = 0
		_state += 1


func _lv_steps_to(ks: Array, v: int) -> void:
	for k in ks:
		_lv_step[k] = v


func _set_m_step(ks: Array, v: int) -> void:
	for k in ks:
		_m_step[k] = v


func _move_to(key: int) -> void:
	_key = key
	_blend = 0x1000


## The levels' steps, the camera's blend (FUN_8001b74c / 8001b7c0 / 8001b834, GTE INTPL), the boxes' turns.
func _tick() -> void:
	for k in 7:
		var mx := 0x80
		var r := _ramp(_lv[k], _lv_step[k], mx)
		_lv[k] = r.x
		_lv_step[k] = r.y
	for k in 4:
		if _bar_step[k] > 0:
			_bar_w[k] += _bar_step[k]
			if _bar_w[k] > 0xfff:
				_bar_w[k] = 0x1000
				_bar_step[k] = 0
		elif _bar_step[k] < 0:
			_bar[k] += _bar_step[k]
			if _bar[k] <= 0:
				_bar[k] = 0
				_bar_step[k] = 0
	for k in 7:
		var r := _ramp(_m[k], _m_step[k], 0x1000)
		_m[k] = r.x
		_m_step[k] = r.y
	var f := _ramp(_flash, _flash_step, 0x100)
	_flash = f.x
	_flash_step = f.y
	if _flash > 0:
		_flag_t = (_flag_t + 1) & 0xff
	if _blend != 0:
		_blend -= 0x80
		var keys: Array = data()["camera_keys"]
		var a := _v3(keys[_key - 1])
		var b := _v3(keys[_key])
		_cam_pos = b + (a - b) * _blend / 0x1000
	_moving = 0
	var groups := [[0, 1], [2, 3], [4, 5, 6, 7]]
	for g in 3:
		if _m[g] != 0:
			for k in groups[g]:
				_moving |= _turn_box(k, _turning & (1 << k) != 0)
	if _m[6] != 0:
		_trophy_turn += 0x20


## FUN_8001bd38: a box turns 0x20 a frame while asked, else on to its next quarter turn.
func _turn_box(k: int, on: bool) -> int:
	var a := _box_turn[k]
	if not on:
		if a == 0:
			return 0
		if a & 0x3ff < 0x21:
			_box_turn[k] = 0
			return 0
	a = (a + 0x20) & 0xfff
	_box_turn[k] = a
	return a


static func _ramp(level: int, step: int, mx: int) -> Vector2i:
	if step > 0:
		level += step
		if level >= mx:
			return Vector2i(mx, 0)
	elif step < 0:
		level += step
		if level <= 0:
			return Vector2i(0, 0)
	return Vector2i(level, step)


## The parts that move each frame (the camera, the boxes', the trophy's and the flag's turns), for the display between
## two frames (_apply, _draw_flag).
func _snapshot() -> Dictionary:
	return {"cam": _cam_pos, "boxes": _box_turn.duplicate(), "trophy": _trophy_turn, "flag": _flag_t}


## `a` (the frame before) to `b` (this one) at _frac; `turn` an angle of 4096 a turn (the short way round).
func _mix(a: float, b: float, turn := false) -> float:
	if turn:
		var d := fposmod(b - a + 2048.0, 4096.0) - 2048.0
		return b - d * (1.0 - _frac)
	return b + (a - b) * (1.0 - _frac)


## The models and the camera as the state is (between the last two frames: _frac).
func _apply() -> void:
	var p: Dictionary = _prev if not _prev.is_empty() else _snapshot()
	var groups := [[0, 1], [2, 3], [4, 5, 6, 7]]
	for g in 3:
		for k in groups[g]:
			var mi := _boxes[k]
			mi.visible = _m[g] > 0
			mi.rotation = Vector3(0.0, -_mix(p["boxes"][k], _box_turn[k], true) * TAU / 4096.0, 0.0)
			_light(mi, _m[g])
	for k in 3:
		_chevrons[k].visible = _m[3 + k] > 0
		_light(_chevrons[k], _m[3 + k])
	_trophy.visible = _m[6] > 0
	# FUN_8001bef0: Rz(0xaa) Rx(0x100) Ry(turn), in the game's axes
	var m := Basis(Vector3.BACK, 0xaa * TAU / 4096.0) * Basis(Vector3.RIGHT, 0x100 * TAU / 4096.0) \
			* Basis(Vector3.UP, _mix(p["trophy"], _trophy_turn, true) * TAU / 4096.0)
	var flip := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1))
	_trophy.basis = (flip * m * flip).scaled(Vector3.ONE * K)
	(_trophy.material_override as ShaderMaterial).set_shader_parameter("bright", _bright(_m[6]))
	# the camera (FUN_8006e4d0: view = Rz Rx Ry (p - position)), H 290, centre 160, 176 of the 320 x 480 screen
	var ry := Basis(Vector3.UP, _cam_rot.y * TAU / 4096.0)
	var rx := Basis(Vector3.RIGHT, _cam_rot.x * TAU / 4096.0)
	var rz := Basis(Vector3.BACK, _cam_rot.z * TAU / 4096.0)
	var view := rz * rx * ry                   # R4 axes (y down, z ahead)
	var c := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1))
	var cam_r4 := view.transposed()
	_cam.basis = c * cam_r4 * c
	# (a cut to another key, a jump: not glided)
	var cp := Vector3(_cam_pos)
	if (Vector3(p["cam"]) - cp).length() < 200.0:
		cp = Vector3(_mix(p["cam"].x, _cam_pos.x), _mix(p["cam"].y, _cam_pos.y), _mix(p["cam"].z, _cam_pos.z))
	_cam.position = Vector3(cp.x, -cp.y, -cp.z) * K
	var h := float(data()["projection"])
	_cam.size = 2.0 * _cam.near * 120.0 / h
	_cam.frustum_offset = Vector2(0.0, -_cam.near * (120.0 - float(data()["centre"][1]) / 2.0) / h)


## FUN_8001b680: a model's light from its level (colour 1 - cos, back sin of level / 4).
static func _bright(m: int) -> float:
	var a := m / 4.0 * TAU / 4096.0
	return clampf((1.0 - cos(a)) * 0.75 + sin(a) * 0.35, 0.0, 1.0)


func _light(mi: MeshInstance3D, m: int) -> void:
	var b := _bright(m)
	for i in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
		var base: Color = mat.get_meta("base", mat.albedo_color)
		mat.set_meta("base", base)
		mat.albedo_color = Color(base.r * b, base.g * b, base.b * b)


# --- sprites (the menu screen, 320 x 480, on the 1280 x 720 layout) ------------------------------------------------

static func _at(x: float, y: float) -> Vector2:
	return Vector2(LEFT + x * PXS.x, y * PXS.y)


func _sprite(level: int, n: int) -> void:
	if level <= 0:
		return
	var s: Array = data()["sprites"][n]
	_blit(Rect2(s[4], s[5], s[2], s[3]), _at(s[0], s[1]), level)


func _blit(src: Rect2, at: Vector2, level: int) -> void:
	var c := clampf(level / 128.0, 0.0, 2.0)
	var key := Vector2i(src.position)
	if TEXTS.has(key):
		_words.draw(_overlay, TEXTS[key], src, at, PXS, Color(c, c, c))
		return
	if key == Vector2i(64, 0):
		_title_icon(at, c)
		return
	_overlay.draw_texture_rect_region(_sheet, Rect2(at, src.size * PXS), src, Color(c, c, c))


## The title's icon (sprite 0xd, 16 x 18: the red and white chevrons' icon), drawn from the game's best picture of
## it (GpHeatCard.chevron_icon: 0677 TIM 2 x 3), its own shape at the sprite's height, centred on the sprite.
func _title_icon(at: Vector2, c: float) -> void:
	var tex := GpHeatCard.chevron_icon()
	if tex == null:
		return
	var box := Vector2(16, 18) * PXS
	var w := box.y * tex.get_width() / tex.get_height()
	_overlay.draw_texture_rect(tex, Rect2(at + Vector2((box.x - w) / 2.0, 0), Vector2(w, box.y)), false, Color(c, c, c))


## FUN_8001bbbc: an underline 2 rows high growing to w x width / 0x1000.
func _bar_line(level: int, width: int, x: int, y: int, w: int) -> void:
	if level <= 0 or width <= 0:
		return
	var c := clampf(level / 255.0, 0.0, 1.0)
	_overlay.draw_rect(Rect2(_at(x, y), Vector2(w * width / 4096.0 * PXS.x, 3.0)), Color(c, c, c))


## FUN_8001b8a8: the title's three chevrons, apart by 16 x scale / 0x1000.
func _chevrons_title(level: int, k_scale: int) -> void:
	if level <= 0:
		return
	var i := k_scale * 16 / 4096
	var top := [[112 - 3 * i, 136 + i, 0], [144 - i, 136 + i, 0], [176 + i, 136 + i, 0],
			[112 - i, 136 - i, 32], [144 + i, 136 - i, 32], [176 + 3 * i, 136 - i, 32]]
	# drawn as shapes at the screen's resolution (ChevronShapes), the sprites' level as their colour (additive)
	var c := clampf(mini(level, 0xff) / 128.0, 0.0, 2.0)
	for p in top:
		if p[2] == 0:
			ChevronShapes.fill(_overlay, _at(p[0], p[1]), PXS, Color(c, c, c))
		else:
			ChevronShapes.line(_overlay, _at(p[0], p[1]), PXS, Color(c, c, c), Color(0, 0, 0))


## FUN_8001bc7c: the row of arrows (bit k: arrow k), scrolling: the game shows a 4 x 16 window of its sheet (0xd0 +
## the scroll, 0xf0), a white triangle pointing right (ARROW: its points in the sheet's pixels) going through it a
## pixel every 8 frames (coming in from the left, the window starting over every 4); drawn here as that triangle
## (sharp at any size, not the sheet's pixels blown up), cut to the window, the scroll smooth (between frames).
func _arrow_row(bits: int) -> void:
	var xs: Array = data()["arrows_x"]
	var scroll := fposmod(-(_local + _frac) / 8.0, 4.0)
	var tri := PackedVector2Array()
	for p in ARROW:
		tri.append(Vector2(p.x - scroll, p.y))
	for k in xs.size():
		if bits >> k & 1:
			var at := _at(xs[k], 0xa8)
			var win := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 16), Vector2(0, 16)])
			for poly in Geometry2D.intersect_polygons(tri, win):
				var pts := PackedVector2Array()
				for p in poly:
					pts.append(at + p * PXS)
				if not Geometry2D.triangulate_polygon(pts).is_empty():   # (a sliver at the window's edge: none)
					_overlay.draw_colored_polygon(pts, Color(0.95, 0.95, 0.95))


func _draw_overlay() -> void:
	var lv := _lv
	match _state:
		5, 6:
			_chevrons_title(lv[0], _title_scale)
			_sprite(lv[1], 0)
		7, 8, 9:
			for p in [[0, 1], [0, 2], [1, 3], [2, 4]]:
				_sprite(lv[p[0]], p[1])
			_bar_line(_bar[0], _bar_w[0], 0x18, 0x6c, 0x78)
		10, 11, 12:
			for p in [[0, 5], [1, 6], [2, 7]]:
				_sprite(lv[p[0]], p[1])
			_bar_line(_bar[0], _bar_w[0], 0x18, 0x6c, 0x78)
		13, 14, 15:
			for p in [[0, 8], [1, 9], [2, 10], [3, 11], [4, 12]]:
				_sprite(lv[p[0]], p[1])
			_bar_line(_bar[0], _bar_w[0], 0x18, 0x6c, 0x78)
		16, 17, 19, 21, 23, 24, 27:
			if _arrows != 0:
				_arrow_row(_arrows)
			_sprite(lv[0], 0xd)
			_sprite(lv[0], 0xe)
			_bar_line(_bar[0], _bar_w[0], 0x10, 0x68, 0x120)
			for n in [0xf, 0x10, 0x11]:
				_sprite(lv[1], n)
		25, 28, 29, 30, 31, 32, 33, 34, 35:
			for n in [0xf, 0x10, 0x11]:
				_sprite(lv[0], n)
			for k in 6:
				_sprite(lv[1 + k], 0x12 + k)
			_bar_line(_bar[0], _bar_w[0], 0x1c, 0xb0, 0x28)
			_bar_line(_bar[1], _bar_w[1], 0x70, 0xb0, 0x28)
			_bar_line(_bar[2], _bar_w[2], 0xe0, 0xb0, 0x28)
			_sprite(0x80, 0xd)
			_sprite(0x80, 0xe)
			_bar_line(0x100, 0x1000, 0x10, 0x68, 0x120)
		36, 37, 38, 40, 41, 42, 43, 44, 45, 46, 47:
			# the winner: 0x18 (1st-Heat 1st Place), 0x1c (2nd-Heat), 0x1f (Final GP)
			var first := 0x18 if _state <= 40 else (0x1c if _state <= 43 else 0x1f)
			_sprite(lv[0], first)
			if first == 0x18:
				_sprite(lv[0], first + 1)
				_sprite(lv[1], first + 2)
				_sprite(lv[2], first + 3)
			else:
				_sprite(lv[1], first + 1)
				_sprite(lv[2], first + 2)
			_bar_line(_bar[0], _bar_w[0], 0x8c, 0xe0, 0x28)
			_sprite(0x80, 0xd)
			_sprite(0x80, 0xe)
			_bar_line(0x100, 0x1000, 0x10, 0x68, 0x120)
		48, 49, 50:
			_sprite(lv[0], 0xd)
			_sprite(lv[0], 0xe)
			_sprite(lv[1], 0x22)
			_sprite(lv[1], 0x23)
			_bar_line(_bar[0], _bar_w[0], 0x10, 0x68, 0x120)
		51, 52, 53:
			_sprite(lv[0], 0x24)
