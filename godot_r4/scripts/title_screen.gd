## Start of the game, before the menu, timed on a capture of the original (lengthened by 2 s here), with the game's
## font (font.png, FUN_8001f5ac): black, then "WELCOME" (2.1 s), the caption of the menu backdrop (EXE 0x800a2180),
## drawn by FUN_8005c7f0 as 8 copies a pixel or two apart (it shimmers); streaks of light cross the screen from 3.1 s,
## all going right, cream like head lights or red like tail lights (RED of them, more than on the capture), drawn
## like the sparks of the SHOOTING HOOPS fireworks (Fireworks, FUN_8006de30): additive lines from the head (its
## colour, a glowing lamp) to the tail (black), the tail starting 15 frames after the head on the same path, both
## slowing down by 3/64 a frame; then the title page fades in over them (T_LOGO - T_TITLE), as the game's
## (captures/main-title.png): the R4 / RIDGE RACER TYPE 4 logo on the game's yellow, *PRESS START BUTTON (T_PRESS:
## the star flashing) under it, then the copyright between two lines, laid out on the capture's 4:3 picture
## centred, the yellow over the whole screen. The logo at a high resolution, "R4GE" (not in the game:
## data/menu/title_logo_r4ge_hd.png, a G and an E after the R4 in its style, one of the project's own files): its
## four letters alone (no TM, no RIDGE RACER TYPE 4), as wide for their height as the R4's in the capture's box; the
## texts in the menu font, fitted to theirs. Start /
## Enter / a click skips to the title, then leaves (`started`, then `finished`): the music waits for it.
## Port choices: the sparks are drawn between the 30 Hz frames (their age interpolated, at the display's rate), as the
## menus' streaks (GlowLayer.draw_trail / draw_lamp: the game's banded trail and its lamp picture, added, no blur); "WELCOME", PRESS START BUTTON and its star
## (the game's pictures 0729/002 title_press / title_star) are written with the menu font (MenuFont). Sound: the
## voice "R FOUR!" of the title's own VAB (0729/000-001, program 0: vag 1, note 60 on centre 72, so an octave down)
## once the yellow title page is fully shown (T_TITLE); PRESS START plays the menus' "choice made" (UiSound.DECIDE).
## The same opening for the Grand Prix (TitleScreen.grand_prix(), main menu > GRAND PRIX): "GRAND PRIX" for the
## caption, the sparks at once, then it fades out by itself (no picture, no voice); A / Start skips it; the Extra
## Trial's with "EXTRA TRIAL" (opening).
## The layout is scenes/title_screen.tscn (edited in the scene): the caption %Welcome (drawn here), the sparks
## %Streaks (drawn here, added, filtered), the title page %TitlePage (the
## yellow, then %Page, 1280 wide and centred: %Logo, %Line0-1, %Copyright, %Star and %Press, the voice %Voice; the
## sequence's times and the sparks' settings exported here.
class_name TitleScreen
extends Control

signal started          # PRESS START pressed (the menu's music may start)
signal finished

const SCENE := "res://scenes/title_screen.tscn"
## Times (s).
@export var T_WELCOME := 2.1
@export var T_STREAKS := 3.1
@export var T_LOGO := 7.0            # the caption goes, the title picture fades in
@export var T_TITLE := 8.1           # the picture fully shown
@export var T_PRESS := 8.8
@export var SPAWN := 0.3             # new sparks per 30 Hz frame (mean)
@export var RED := 0.8               # share of the red (tail light) sparks
const TAIL_DELAY := 15               # frames (Fireworks.TAIL_DELAY)
const LIFE := 60                     # frames before a spark goes out
const WELCOME_TEXT := "\"WELCOME\""
@export var WELCOME_Y := 336.0
## The caption's pixel on 1280 x 720: the font is drawn on the game's 640 x 480 interlaced screen (its 8 x 16 cells
## are not tall characters), so 1.5 high; 2.2 wide as on the capture.
@export var WELCOME_PX := Vector2(2.2, 1.5)
@export var WELCOME_SIZE := 46       # menu font size of the caption (about the game's caption width)
@export var STREAK_GAIN := 2.2       # the sparks' brightness (GlowLayer's colours: GlowLayer.GAIN full)
@export var STREAK_WIDTH := 2.0      # their trails' width (x GlowLayer.BANDS)
@export var LAMP_R := 14.0           # their lamps' size (GlowLayer.draw_lamp)

var _t := 0.0
var _leaving := -1.0
## The sequence's caption and times (the title's, or the Grand Prix's: grand_prix).
var caption := WELCOME_TEXT
var title := true              # the title picture, PRESS START and the voice
var _t_caption := -1.0         # (below 0: the exported times, set on ready)
var _t_streaks := -1.0
var _t_logo := -1.0
var _t_title := -1.0
## Sparks in screen units of the capture: [x of the start, y, speed (px / frame), age (frames), colour]; the head and
## the tail travel the same course, the tail TAIL_DELAY frames behind.
var _streaks: Array = []
var _acc := 0.0                # time towards the next 30 Hz frame
var _rng := RandomNumberGenerator.new()
var _font: Texture2D
var _font_cells: Array = []
var _font_widths: Array = []
var _press_on := false
var _star_on := false

@onready var _welcome: Control = %Welcome
@onready var _lines: Control = %Streaks
@onready var _picture_bg: Control = %TitlePage       # the title page
@onready var _voice: AudioStreamPlayer = %Voice


static func make() -> TitleScreen:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_font = AssetPath.res("res://data/menu/font.png")
	var fj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/menu/font.json"))
	_font_cells = fj["cells"]
	_font_widths = fj["widths"]
	_welcome.draw.connect(_draw_welcome)
	_lines.draw.connect(_draw_streaks)
	_voice.bus = AudioBuses.bus(AudioBuses.UI)
	_voice.stream = AssetPath.res("res://data/sound/bank_0729/vag001.wav")   # (the game's: not in the scene)
	if not title:
		_picture_bg.visible = false
		_voice.stream = null
	if _t_caption < 0.0:
		_t_caption = T_WELCOME
		_t_streaks = T_STREAKS
		_t_logo = T_LOGO
		_t_title = T_TITLE
	_rng.seed = 4
	_update()


## The Grand Prix's opening: "GRAND PRIX", the sparks, then away by itself (`finished`).
static func grand_prix() -> TitleScreen:
	return opening("GRAND PRIX")


## The same opening for a mode of the main menu ("GRAND PRIX", "EXTRA TRIAL").
static func opening(text: String) -> TitleScreen:
	var t := TitleScreen.make()
	t.caption = text
	t.title = false
	t._t_caption = 0.3
	t._t_streaks = 0.5
	t._t_logo = 3.4
	t._t_title = 4.0
	return t


## FUN_8005c7f0: the caption in 2 x 4 copies, a pixel apart across and up to 2 down, each pass with its own random
## offset (x -8..7, y -3..2 on the 0x9e / 0xe4 centre) and a brightness that follows the fade; written here with the
## menu font.
func _draw_welcome() -> void:
	var a := _welcome.modulate.a
	if a <= 0.0:
		return
	var font := MenuFont.bold()
	var w := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, WELCOME_SIZE).x
	var base := Vector2(640.0 - w * 0.5, WELCOME_Y + font.get_ascent(WELCOME_SIZE))
	var still := _t > _t_caption + 0.9
	for p in 2:
		var j := Vector2.ZERO if still else Vector2(_rng.randi_range(-8, 7), _rng.randi_range(-3, 2)) * 0.5
		for k in 4:
			var o := (Vector2(k >> 1, (k & 1) * 2) * 0.5 + j) * WELCOME_PX
			_welcome.draw_string(font, base + o, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, WELCOME_SIZE,
					Color(1, 1, 1, 0.35))


## A spark launched from the left edge, in the band of the screen the title is in.
func _spawn() -> void:
	var red := _rng.randf() < RED
	var col := Color(1.0, 0.13, 0.07) if red else Color(1.0, 0.94, 0.74)
	var v := _rng.randf_range(55.0, 105.0)
	_streaks.append([-20.0, _rng.randf_range(0.30, 0.70) * 720.0, v, 0, col])


## Distance covered after `t` frames by a spark launched at speed v, slowing by 3/64 a frame (FUN_8006de30).
static func _travel(v: float, t: float) -> float:
	if t <= 0.0:
		return 0.0
	var k := 1.0 - 3.0 / 64.0
	return v * (1.0 - pow(k, t)) / (1.0 - k)


## One 30 Hz frame: ages, new sparks, spent ones out.
func _frame() -> void:
	var keep: Array = []
	for sp in _streaks:
		sp[3] += 1
		if sp[3] < LIFE:
			keep.append(sp)
	_streaks = keep
	if _t >= _t_streaks and _t < _t_title:
		if _rng.randf() < SPAWN:
			_spawn()


func _draw_streaks() -> void:
	var fade := 1.0 - clampf((_t - _t_logo) / (_t_title - _t_logo), 0.0, 1.0)
	if fade <= 0.0:
		return
	var k := _lines.size / Vector2(1280, 720)
	# between two 30 Hz frames: the age goes on smoothly (drawn at the display's rate)
	var sub := clampf(_acc * 30.0, 0.0, 1.0)
	for sp in _streaks:
		var age: float = sp[3] + sub
		var head := Vector2(sp[0] + _travel(sp[2], age), sp[1]) * k
		var tail := Vector2(sp[0] + _travel(sp[2], age - TAIL_DELAY), sp[1]) * k
		# the colour fades out over the last third of its life (the fireworks' colour scripts end in black)
		var c: Color = sp[4] * clampf((LIFE - age) / (LIFE / 3.0), 0.0, 1.0) * fade * STREAK_GAIN
		c.a = 1.0
		# the menus' streaks (GlowLayer: the game's banded trail, its lamp picture at the head)
		if head.distance_to(tail) > 0.5:
			GlowLayer.draw_trail(_lines, PackedVector2Array([head, tail]), PackedColorArray([c, Color.BLACK]),
					STREAK_WIDTH * k.y)
		GlowLayer.draw_lamp(_lines, head, c, LAMP_R * k.y, head - tail)


func _process(delta: float) -> void:
	if _t < T_TITLE and _t + delta >= T_TITLE and _voice.stream:
		_voice.play()
	_t += delta
	if not title and _t >= _t_title and _leaving < 0.0:
		_leaving = 0.0
	_acc += delta
	while _acc >= 1.0 / 30.0:
		_acc -= 1.0 / 30.0
		_frame()
	if _leaving >= 0.0:
		_leaving += delta
		modulate = Color(1, 1, 1, 1.0 - clampf(_leaving / 0.35, 0.0, 1.0))
		if _leaving >= 0.35:
			if _voice.playing:
				# the voice ends over the menu
				remove_child(_voice)
				get_parent().add_child(_voice)
				_voice.finished.connect(_voice.queue_free)
			finished.emit()
			queue_free()
	_update()


func _update() -> void:
	_lines.queue_redraw()
	# "WELCOME" fades in over 16 frames (FUN_8005cd98: _DAT_800acc48), out under the logo
	var w := 0.0
	if _t >= _t_caption:
		w = clampf((_t - _t_caption) / (16.0 / 30.0), 0.0, 1.0) * (1.0 - clampf((_t - _t_logo) / 0.4, 0.0, 1.0))
	_welcome.modulate.a = w
	_welcome.queue_redraw()
	_picture_bg.modulate.a = clampf((_t - T_LOGO) / (T_TITLE - T_LOGO), 0.0, 1.0)
	var press := title and _t >= T_PRESS
	# the star in front flashes: 0.2 s every 0.55 s (capture)
	var star := press and fmod(_t - T_PRESS, 0.55) < 0.2
	if press != _press_on or star != _star_on:
		_press_on = press
		_star_on = star
		(%Press as CanvasItem).visible = press
		(%Star as CanvasItem).visible = star


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		_press_start()
		accept_event()


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("r4_menu") or ev.is_action_pressed("ui_accept"):
		_press_start()
		get_viewport().set_input_as_handled()


func _press_start() -> void:
	if not title:
		if _leaving < 0.0:
			_leaving = 0.0
		return
	if _t < T_PRESS:
		if _t < T_TITLE and _voice.stream:
			_voice.play()
		_t = T_PRESS   # skip to the title
	elif _leaving < 0.0:
		_leaving = 0.0
		UiSound.cue(self, UiSound.DECIDE)
		started.emit()


## Debug: jump to a time (seconds) of the sequence, the sparks run up to it.
func seek(t: float) -> void:
	while _t < t:
		_t += 1.0 / 30.0
		_frame()
	_t = t
	_update()
