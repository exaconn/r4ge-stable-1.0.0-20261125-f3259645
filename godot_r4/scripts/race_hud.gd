## Race HUD: the countdown, the time attack's split gap, messages, the pause, the mirror, the car's lines, plus an F1
## debug panel showing the raw car-state fields the physics port works with, and the control mode (control_line). Its gauges (speed: the game's km/h
## formula speed * 0xa0 / 0x490, gear, tachometer, laps, times, place) in two styles (OPTIONS > Game > HUD,
## `style`): "modern" (HudModern), "classic" (HudClassic, the game's own rebuilt), "digital" (HudDigital) and
## "template" (HudTemplate: a new style's skeleton, not in the options).
class_name RaceHud
extends CanvasLayer

const AMBER := Color(1.0, 0.78, 0.18)
const RED := Color(1.0, 0.25, 0.2)
const YELLOW := Color(1.0, 0.9, 0.15)
const MIRROR_LIFT := 30.0
const MIRROR_EDGE := 3.0             # the mirror's black frame (canvas pixels; the game's: 2 PS1 pixels, 6 here)

var debug := false
var hidden := false                  # select / H in a one-player race: the gauges, the split gap and the song hidden
var show_fps := false
static var style := "classic"        # the gauges' style for the HUDs made from now on: modern / classic / digital

var _split_diff: Label     # the gap at the last split, 60 frames
var _center: Label
var _info: Label             # the song playing (Race.song_title)
var _eq: MusicEq
var _mirror: TextureRect
var _mirror_frame: ColorRect
var _fps: Label
var _pause: PauseBox
var _debug: Label
var _msg: Label
var _msg_left := 0.0                 # seconds
var _gauges: HudGauges               # the modern / classic gauges
var _gauges_on := true               # gauges(): the VS BATTLE's full-screen HUD has none
var song_on := true                  # the music player (equaliser and title) shown: not in the split screen's views
var _song_alone := false             # song_in_quarter(): shown without the gauges
var _bloom: HudBloom                 # the headlights' light blurred over the gauges (every style)
static var _orbitron: FontVariation


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# the time attack's gap at a split (FUN_8003c4b4: top left, the gap at 112, 88 of the 320 x 240 screen), top
	# centre here (the modern HUD; the classic one shows its sectors itself)
	_split_diff = _label(root, 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_split_diff.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_split_diff.offset_left = -300
	_split_diff.offset_right = 300
	_split_diff.offset_top = 96
	# rear-view mirror (Race._build_mirror): FUN_800709dc's black TILE, 128 x 32, behind the picture clipped 2 pixels
	# inside it (view 1: x 98-222, 28 lines), flipped left-right
	_mirror_frame = ColorRect.new()
	_mirror_frame.color = Color.BLACK
	_mirror_frame.visible = false
	_mirror_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_mirror_frame)
	_mirror = TextureRect.new()
	_mirror.flip_h = true
	_mirror.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # its supersampled picture brought down smooth
	_mirror.stretch_mode = TextureRect.STRETCH_SCALE
	_mirror.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mirror.visible = false
	_mirror.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_mirror)
	_fps = _label(root, 20, Color(0.7, 1.0, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps.offset_left = -200
	_fps.offset_right = -20
	_fps.offset_top = 12
	_fps.visible = false
	# car, team and course, bottom left
	# bottom left: the song playing, after its equaliser (as the menus' keys bar: KeysBar, MusicEq)
	_info = _label(root, 18, GlowLayer.CREAM, HORIZONTAL_ALIGNMENT_LEFT)
	_info.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_info.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_info.offset_left = 28 + MusicEq.WIDTH + 10
	_info.offset_top = -60
	_info.offset_right = 700
	_info.offset_bottom = -26
	_eq = MusicEq.new()
	_eq.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_eq.offset_left = 28
	_eq.offset_right = 28 + _eq.custom_minimum_size.x
	_eq.offset_top = -48
	_eq.offset_bottom = -32
	root.add_child(_eq)
	_center = _label(root, 120, AMBER, HORIZONTAL_ALIGNMENT_CENTER)
	_center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center.offset_left = -400
	_center.offset_right = 400
	_center.offset_top = -160
	_center.offset_bottom = -20
	_debug = _label(root, 17, Color(0.7, 1.0, 0.7), HORIZONTAL_ALIGNMENT_LEFT)
	_debug.position = Vector2(28, 290)
	_msg = _label(root, 20, Color(1.0, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	_msg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_msg.offset_left = -640
	_msg.offset_right = 640
	_msg.offset_top = 150
	_msg.add_theme_color_override("font_outline_color", Color.BLACK)
	_msg.add_theme_constant_override("outline_size", 6)
	match style:
		"classic":
			_gauges = HudClassic.new()
		"digital":
			_gauges = HudDigital.new()
		"template":
			_gauges = HudTemplate.new()
		_:
			_gauges = HudModern.new()
	root.add_child(_gauges)
	root.move_child(_gauges, 0)
	# the countdown, GO! and FINISH in Orbitron (every style)
	_center.add_theme_font_override("font", orbitron(900))
	_center.add_theme_font_size_override("font_size", 104)
	_split_diff.add_theme_font_override("font", orbitron(800))
	_split_diff.add_theme_font_size_override("font_size", 34)
	_bloom = HudBloom.new()
	_bloom.draw_fn = _gauges.draw_bloom
	_bloom.live_fn = _gauges.draw_bloom_live
	_gauges.bloom_sprites(_bloom)
	root.add_child(_bloom)
	# over the light: what stays in front of it (the classic HUD's needle)
	var top := Control.new()
	top.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.draw.connect(func():
		if _gauges.visible:
			_gauges.draw_top(top))
	_gauges.top_changed.connect(top.queue_redraw)
	_gauges.visibility_changed.connect(top.queue_redraw)
	root.add_child(top)
	# the song: the menus' keys bar font (BarlowCondensed-Regular), outlined
	_info.add_theme_font_override("font", MenuFont.regular())
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 6)
	_pause = PauseBox.make()
	_pause.visible = false
	_pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_pause)


## The frame rate in the middle of the screen (VsRace's split screen: its corners are the views' HUDs).
## The song playing (none: nothing; not over the intro nor the demonstration; over the replay, its song), after its
## equaliser; alone for the VS BATTLE's whole screen HUD with three players (VsRace._huds).
func update_song(r: Race) -> void:
	var replaying := r.replay != null and r.replay.playing or r.demonstration
	var in_replay := r.replay != null and r.replay.playing and not r.demonstration
	var playing := r.song_title != "" and r.audio != null and r.audio.music.playing and not r.demonstration \
			and (in_replay or r.state != 0 and not replaying) and song_on and not hidden
	_info.text = r.song_title if playing else ""
	_eq.visible = (_gauges_on or _song_alone) and playing
	_info.visible = _eq.visible   # (gauges(false) hid it)


## The music player at the bottom left of the screen's bottom right quarter (the VS BATTLE with three players: the
## quarter no view uses), the equaliser shown without the gauges.
func song_in_quarter() -> void:
	_song_alone = true
	for c: Control in [_info, _eq]:
		c.anchor_left = 0.5
		c.anchor_right = 0.5
	_info.anchor_right = 1.0                         # (a long title cut at the screen's right edge)
	_info.offset_right = -28
	_info.clip_text = true
	_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func fps_centred() -> void:
	_fps.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_fps.offset_left = -100
	_fps.offset_right = 100
	_fps.offset_top = -14
	_fps.offset_bottom = 14
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _label(parent: Control, size: int, color: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size / 10))
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## Orbitron (data/fonts, OFL) at a weight (100-900), as the HUDs use it.
static func orbitron(weight := 900) -> FontVariation:
	if _orbitron == null:
		_orbitron = FontVariation.new()
		_orbitron.base_font = load("res://data/fonts/Orbitron.ttf")
	var f := _orbitron.duplicate() as FontVariation
	f.variation_opentype = {"wght": weight}
	return f


## The game's milliseconds as 0'00"000 ("" below 0: nothing to show).
static func fmt_ms(ms: int) -> String:
	if ms < 0:
		return ""
	return "%d'%02d\"%03d" % [ms / 60000, ms / 1000 % 60, ms % 1000]


static func fmt_time(frames: int) -> String:
	var cs := frames * 100 / R4.TICK_HZ
	return "%d'%02d\"%02d" % [cs / 6000, (cs / 100) % 60, cs % 100]


func set_mirror(tex: Texture2D) -> void:
	_mirror.texture = tex


## Mirror window in PS1 screen pixels (320 x 240) on the 1280 x 720 canvas: 3 canvas pixels per PS1 line both
## ways (the 3D view keeps the PS1 vertical scale and widens to 16:9), centred like the PS1's x 96..224.
## `r`: the black tile in PS1 pixels; the picture is drawn 2 pixels inside it.
func show_mirror(on: bool, r: Rect2) -> void:
	_mirror.visible = on
	_mirror_frame.visible = on
	_mirror_frame.size = r.size * 3.0
	# a little higher than the PS1's (y 16): MIRROR_LIFT canvas pixels up
	_mirror_frame.position = Vector2(640.0 + (r.position.x + r.size.x * 0.5 - 160.0) * 3.0 - _mirror_frame.size.x * 0.5,
			r.position.y * 3.0 - MIRROR_LIFT)
	_mirror.size = _mirror_frame.size - Vector2(MIRROR_EDGE, MIRROR_EDGE) * 2.0
	_mirror.position = _mirror_frame.position + Vector2(MIRROR_EDGE, MIRROR_EDGE)


## The pause screen (Race.paused): `items` with the cursor on `sel`.
func show_pause(on: bool, items: Array = [], sel := 0) -> void:
	_pause.visible = on
	if on:
		_pause.items = items
		_pause.sel = sel
		_pause.refresh()


## The race's gauges and texts shown or not (the VS BATTLE's full-screen HUD keeps only the pause and messages).
func gauges(on: bool) -> void:
	for l: CanvasItem in [_split_diff, _center, _info, _eq]:
		l.visible = on
	_gauges_on = on
	_gauges.visible = on


## The centre text after update (the VS BATTLE: who won).
func set_center(text: String) -> void:
	_center.text = text


## A line of text at the top of the screen for `seconds` (debug tools).
func message(text: String, seconds := 8.0) -> void:
	_msg.text = text
	_msg_left = seconds


func _process(delta: float) -> void:
	_fps.visible = show_fps
	if show_fps:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
	if _msg_left > 0.0:
		_msg_left -= delta
		if _msg_left <= 0.0:
			_msg.text = ""


func update(r: Race) -> void:
	var c := r.car
	# the race HUD is drawn in states 1-3 only (overlay 0659): not over the intro
	var replaying := r.replay != null and r.replay.playing or r.demonstration   # the demonstration: no HUD
	_gauges.visible = _gauges_on and r.state != 0 and not replaying and not hidden
	if _gauges.visible:
		_gauges.feed(r)
	_bloom.on = _gauges.glow and r.state != 0 and not replaying and _gauges_on and not hidden
	_bloom.region = _gauges.bloom_rect()
	_update_splits(r, replaying)
	update_song(r)
	var center := ""
	if r.state == 1:
		var left := Race.GO_FRAME - r.frame
		if left < 90:
			center = str(left / 30 + 1)
	elif r.state >= 2 and r.frame - Race.GO_FRAME < 30 and r.lap <= 1:
		center = "GO!"
	elif r.state >= 4:
		center = "FINISH"
	if replaying:
		center = ""
	_center.text = center
	_debug.visible = debug
	if debug:
		_debug.text = ("mode(0x298) %d   speed(0x1d8) %d   rpm(0x27c) %d   gear %d   accel(0x1e0) %d\n" % [c.mode, c.speed, c.rpm, c.gear, c.accel]
				+ "yaw(0x54) %d   vdir(0x1d4) %d   slip %d   yaw_tgt(0x290) %d\n" % [c.yaw, c.vdir, R4.angdiff(c.yaw, c.vdir), c.yaw_tgt]
				+ "steer(0x200) %d   gain(0x22a) %d   lat_acc(0x1dc) %d   lon_acc(0x1de) %d\n" % [c.steer, c.steer_gain, c.lat_acc, c.lon_acc]
				+ "drift_e(0x24c) %d   rate(0x254) %d   lift(0x248) %d   recover(0x230) %d\n" % [c.drift_e, c.drift_rate, c.lift_t, c.recover_t]
				+ "seg(0xf0) %d   lat(0xf4) %d   lat_n(0x172) %d   wall(0x1a0) %d   air(0x1b8) %x\n" % [c.seg, c.lat, c.lat_norm, c.wall_hit, c.air]
				+ "pitch(0x50) %d   roll(0x58) %d   y(0x14) %d   progress %d / %d\n" % [c.pitch, c.roll, c.r_y, c.progress(), r.path.lap_length]
				+ "lighting: presets 0x%02x  weight %d  BK %s  headlights %d\n" % [r.view.lighting.pair & 0xff, r.view.lighting.weight, r.view.lighting.ambient, r.view.lighting.flags & 1]
				+ control_line(c))


## The debug panel's control line: the pad type the physics reads this frame (in_flags & 0xe0, FUN_80022d0c) and its
## full lock (the car's e[4] times 0x1400 / 0x1800 / 1000), the steering, throttle and brake bytes (what the physics
## reads: a throttle held short of 255 on another machine shows here).
static func control_line(c: CarPhysics) -> String:
	var t := c.in_flags & 0xe0
	var kind := "none"
	var lock := 0
	match t:
		0x20:
			kind = "digital (0x20)"
			lock = c.e[4] * 0x1400 / 1000
		0x40, 0x60:
			kind = "neGcon (0x%02x%s)" % [t, ", wheel" if WheelInput.enabled and WheelInput.connected() else ""]
			lock = c.e[4] * 0x1800 / 1000
		0x80:
			kind = "analog (0x80)"
			lock = c.e[4] * 0x1400 / 1000
	return "control: %s   full lock %d   steer byte %d   throttle %d / 255   brake %d / 255" % [kind, lock, c.in_steer,
			c.in_thr, c.in_brk]


## FUN_8003c4b4 (time attack, racing): the record lap's time at the end of this third and this lap's running
## time in it; for 60 frames after a split, the two times there and the gap (faster: blue, slower: red; a lap that
## sets the lap record: NEW RECORD in yellow at the line).
func _update_splits(r: Race, replaying: bool) -> void:
	# (the classic HUD shows them itself, top left: none in the middle; the modern one its sectors in its times'
	# box, the gap in the middle)
	var on := not r.grand_prix and r.state >= 2 and r.state < 4 and not replaying and r.splits_now.size() == 3 \
			and style != "classic"
	_split_diff.visible = on and r.split_show > 0 and not hidden
	if not on:
		return
	if r.split_show > 0:
		var d := r.split_time - r.split_ref
		if r.split_record:
			_split_diff.text = "NEW RECORD"
			_split_diff.add_theme_color_override("font_color", YELLOW)
		else:
			_split_diff.text = ("-" if d < 0 else "+") + fmt_ms(absi(d))
			_split_diff.add_theme_color_override("font_color", Color(0.45, 0.75, 1.0) if d < 0 else RED)
