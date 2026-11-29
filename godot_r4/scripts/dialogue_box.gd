## The Grand Prix story scene in this recreation's style, with the game's message timing (FUN_80032e24, FUN_8001fa40):
## - the message's background (its first picture: a scene of the team's bank, 576 x 288 as shown, 2:1) in a white edge,
##   its bottom under the message frame, dimmed; a new background fades in over the old one;
## - the manager's portrait (the picture of the current {face:n}: pictures[n]) in the middle of the background, changed
##   when the typing reaches the tag, as the game does; its caption (the manager's name, printed small in the picture's
##   last rows) cut off and written under it with the menu font (GpData.caption);
## - the text typed in the game's message frame (its "*Message" tab on the top left, a white edge: kept black with
##   white text here, outlined by the menu's GlowLayer through `shape()`) at the game's pace: one glyph
##   every n frames of 30 Hz ({speed:n}, 1 by default; the texts type at 2 and pause 20-40 frames before their
##   punctuation); once typed, a blinking prompt waits for A (the game draws its button there and waits, +7 = 1).
## A shows the rest of the page at once, else the next page, else the next message (play_messages), else
## `finished`; B (`skip`) ends the message sequence. Messages without pictures (prompts, descriptions) keep the
## scene as it is (keep_scene) or show the box alone.
## The layout is scenes/dialogue_box.tscn (edited in the scene), the game's page at its 4:3 in the middle of the screen,
## between the top and bottom bars (measured on the game's page, 0.794 x its 1260 x 945): the backgrounds %Background and
## %OldBackground, their edge %PictureEdge, the dim %Shade, the message frame %Frame (its rect the box; the frame and its
## tab drawn here), the portrait %Portrait (250 x 302, the picture cut above its caption band, stretched as the game
## shows it) and its %Caption, the text %Text and the prompt %Prompt. The rules' presentation has the same frame, see-through.
class_name DialogueBox
extends Control

signal finished
signal skipped

const SCENE := "res://scenes/dialogue_box.tscn"
@export var TAB := Vector2(175, 36)          # the "*Message" tab over the box's top left
@export var TAB_CUT := 10.0                  # its top right corner, cut
@export var tab_font_size := 24              # its word
@export var fill := Color.BLACK              # the frame's inside
const G_RAISE := 0.2                         # the tab's "g", of its font's size
const TAG := "\\{(face|t4|speed):(\\d+)\\}"
const FPS := 30.0
@export var FADE := 0.35                     # s, a new background

var box: Rect2:                              # the text box (the menu outlines it): %Frame's rect
	get:
		return Rect2(_frame.position, _frame.size)
var auto := false                            # timed pages (show_page, FUN_80032e24's timed mode): no prompt
var team := 0
var _queue: Array = []                       # messages still to show (play_messages)
var _pages: Array = []
var _pictures: Array = []
var _page := 0
var _plain := ""                             # the page's text without its tags
var _delays := PackedInt32Array()            # frames before each character of _plain shows
var _faces: Array = []                       # [character index, face n]
var _shown := 0                              # characters shown
var _wait := 0.0                             # frames waited for the next one
var _fade := 1.0
var _face := Vector2i(-1, -1)                # team, picture shown in the portrait
var _blink := 0.0
var _re := RegEx.create_from_string(TAG)

@onready var _bg: TextureRect = %Background
@onready var _bg_old: TextureRect = %OldBackground
@onready var _shade: ColorRect = %Shade      # behind a background only (_set_background): not over the rules' scene
@onready var _edge: ColorRect = %PictureEdge # the same
@onready var _frame: Control = %Frame
@onready var _portrait: TextureRect = %Portrait
@onready var _caption: Label = %Caption
@onready var _text: Label = %Text
@onready var _prompt: Label = %Prompt


static func make() -> DialogueBox:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_frame.draw.connect(_draw_frame)


## The frame's outline (layout units, closed): the box and its tab, clockwise from the tab's top left.
func shape() -> PackedVector2Array:
	var t := box.position.y - TAB.y
	return PackedVector2Array([Vector2(box.position.x, t), Vector2(box.position.x + TAB.x - TAB_CUT, t),
			Vector2(box.position.x + TAB.x, t + TAB_CUT), Vector2(box.position.x + TAB.x, box.position.y),
			Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y), Vector2(box.position.x, t)])


## The background's edge joined to the frame's tab (layout units, closed; nothing without a background).
func picture_shape() -> PackedVector2Array:
	if not _edge.visible:
		return PackedVector2Array()
	var r := Rect2(_edge.position, _edge.size)
	var t := box.position.y - TAB.y
	return PackedVector2Array([Vector2(r.position.x, t), r.position, Vector2(r.end.x, r.position.y), r.end,
			Vector2(box.position.x + TAB.x, r.end.y), Vector2(box.position.x + TAB.x, t), Vector2(r.position.x, t)])


## The game's message frame (as its menus draw it, %Frame's rect): filled black (`fill`), a white edge, the tab's "*Message"
## underlined.
func _draw_frame() -> void:
	var w := _frame.size.x
	var t := -TAB.y
	var pts := PackedVector2Array([Vector2(0, t), Vector2(TAB.x - TAB_CUT, t), Vector2(TAB.x, t + TAB_CUT),
			Vector2(TAB.x, 0), Vector2(w, 0), _frame.size, Vector2(0, _frame.size.y), Vector2(0, t)])
	_frame.draw_colored_polygon(pts, fill)
	_frame.draw_polyline(pts, Color(0.92, 0.92, 0.92), 2.0, true)
	# its "g" raised onto the line, as the game's font has it
	var font := MenuFont.regular()
	var x := 18.0
	for part: String in ["*Messa", "g", "e"]:
		var up := tab_font_size * G_RAISE if part == "g" else 0.0
		_frame.draw_string(font, Vector2(x, -11 - up), part, HORIZONTAL_ALIGNMENT_LEFT, -1, tab_font_size, Color.WHITE)
		x += font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, tab_font_size).x
	_frame.draw_line(Vector2(12, -5), Vector2(TAB.x - 22, -5), Color(0.92, 0.92, 0.92), 2.0)


## Shows message `msg` (GpData.message) of team `t`, its first page typing. `keep_scene`: a message without
## pictures leaves the background and portrait as they are (the maker descriptions over the manager's scene).
func play(t: int, msg: Dictionary, keep_scene := false) -> void:
	_queue.clear()
	_start(t, msg, keep_scene)


## Messages one after the other (the game's sequences: a reaction, then the next message), `finished` after them.
func play_messages(t: int, msgs: Array) -> void:
	_queue = msgs.filter(func(m): return not (m as Dictionary).is_empty())
	if _queue.is_empty():
		finished.emit()
		return
	_start(t, _queue.pop_front())


func _start(t: int, msg: Dictionary, keep_scene := false) -> void:
	team = t
	_pages = msg.get("pages", [])
	_pictures = msg.get("pictures", [])
	if not _pictures.is_empty():
		_set_background(GpData.background(team, int(_pictures[0])))
		_set_portrait(int(_pictures[1]) if _pictures.size() > 1 else -1)
	elif not keep_scene:
		_set_background(null)
		_set_portrait(-1)
	_page = 0
	_show_page()


func _set_background(tex: Texture2D) -> void:
	if tex == _bg.texture:
		return
	_bg_old.texture = _bg.texture
	_bg.texture = tex
	_fade = 0.0 if _bg_old.texture != null else 1.0
	_shade.visible = tex != null
	_edge.visible = tex != null


## The portrait shown or not (hidden under the menu's cards).
func show_portrait(on: bool) -> void:
	_portrait.visible = on
	_caption.visible = on


## Portrait n of the team's bank without its caption band, its caption under it (-1: none).
func _set_portrait(n: int) -> void:
	if _face == Vector2i(team, n) and _portrait.texture != null:
		return
	_face = Vector2i(team, n)
	if n < 0:
		_portrait.texture = null
		_caption.text = ""
		return
	var at := AtlasTexture.new()
	at.atlas = GpData.portrait(team, n)
	at.region = Rect2(0, 0, at.atlas.get_width(), GpData.CAPTION_ROW)
	_portrait.texture = at
	_caption.text = GpData.caption(team, n)


## Whether the page is all shown (A goes on).
func typed() -> bool:
	return _shown >= _plain.length()


## A: the rest of the page, else the next page, else the next message, else `finished`.
func advance() -> void:
	if not typed():
		_shown = _plain.length()
		_text.visible_characters = -1
		_apply_faces()
		return
	_page += 1
	if _page < _pages.size():
		_show_page()
	elif not _queue.is_empty():
		_start(team, _queue.pop_front())
	else:
		finished.emit()


## Page `i` of the message (timed pages: the caller's clock), typing from its start when it changes.
func show_page(i: int) -> void:
	if i != _page and i >= 0 and i < _pages.size():
		_page = i
		_show_page()


## B: the sequence ends here.
func skip() -> void:
	_queue.clear()
	_pages = []
	_plain = ""
	_text.text = ""
	skipped.emit()
	finished.emit()


## The page's text without its tags, each character's delay (the {speed:n} in force: n frames; a line break
## shows with the glyph before it, as the game's 0x1000 glyphs) and where the faces change.
func _show_page() -> void:
	var raw: String = _pages[_page]["text"] if _page < _pages.size() else ""
	_faces.clear()
	_delays = PackedInt32Array()
	_plain = ""
	var speed := 1
	var at := 0
	for m in _re.search_all(raw + "{t4:0}"):
		for ch in raw.substr(at, mini(m.get_start(), raw.length()) - at):
			_plain += ch
			_delays.append(0 if ch == "\n" else speed)
		match m.get_string(1):
			"face":
				_faces.append([_plain.length(), int(m.get_string(2))])
			"speed":
				speed = maxi(int(m.get_string(2)), 1)
		at = m.get_end()
	# the last line break of the page closes it: not shown
	while _plain.ends_with("\n"):
		_plain = _plain.left(-1)
		_delays.resize(_plain.length())
	_text.text = _plain
	_shown = 0
	_wait = 0.0
	_text.visible_characters = 0
	_apply_faces()


## The portrait of the last {face:n} the typing has reached (pictures[n]).
func _apply_faces() -> void:
	var n := -1
	for f in _faces:
		if f[0] <= _shown:
			n = f[1]
	if n > 0 and n < _pictures.size():
		_set_portrait(int(_pictures[n]))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _fade < 1.0:
		_fade = minf(_fade + delta / FADE, 1.0)
	_bg.modulate.a = _fade
	_bg_old.visible = _fade < 1.0
	_blink += delta
	_prompt.visible = typed() and _plain != "" and fmod(_blink, 0.8) < 0.5 and not auto
	if typed():
		return
	# FUN_80032e24: a glyph every `speed` frames
	_wait += delta * FPS
	while _shown < _plain.length() and _wait >= _delays[_shown]:
		_wait -= _delays[_shown]
		_shown += 1
	_text.visible_characters = _shown
	_apply_faces()
