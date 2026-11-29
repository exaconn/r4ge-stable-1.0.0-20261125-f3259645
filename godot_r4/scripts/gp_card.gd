## A team or maker card of the Grand Prix's choice screens, animated as the game's picture panels (FUN_8003e508 with
## the panel table 0x8009fbac: 3 pictures, each held 60 frames; FUN_8003e604 at 60 Hz): the chosen card goes through
## its pictures (0722: card, catalogue, brochure; or card, advert, presentation), each loading 21 frames, then
## crossfading in 16 (state 1: 8 levels a frame), then held. A card newly chosen comes back to its first picture
## (the game: state 0xfa, black 20 frames, state -7, then fading in from black in 10 frames, state -1, while it
## loads; here at once, set_chosen). The others stay on their first picture. The name the cards print small at
## their foot (rows NAME_ROW on) is cut off and written under the picture with the menu font (`caption`), in a band
## NAME_HEIGHT high.
## Its timing and the name's rows are exported (each card of a menu scene set in the inspector).
class_name GpCard
extends Control

const FPS := 60.0
@export var LOAD := 21       # state 0: frames before the next picture starts showing
@export var CROSS := 16      # state 1
@export var HOLD := 61       # state 2 (+5 = 60)
@export var NAME_ROW := 158  # the cards' rows from there (of 176): their name, printed small
@export var NAME_HEIGHT := 24.0

var pictures: Array[Texture2D] = []
var caption := ""                        # the team's or maker's name, written under the picture
var chosen := false
var _pic := 0                            # +0: the picture shown
var _t := 0                              # frames in the current step
var _step := 0                           # 0 hold (with its load), 1 crossfade
var _acc := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## The card's pictures (the first one shown), not chosen.
func set_pictures(p: Array[Texture2D]) -> void:
	pictures = p
	_pic = 0
	_step = 0
	_t = 0
	chosen = false
	queue_redraw()


## Chosen (from not chosen): its pictures go on at once from the first one (no black, no fade in: the game's
## states 0xfa / -7 / -1 left out, they wait for the picture's load); not chosen: the first picture.
func set_chosen(on: bool) -> void:
	if on == chosen:
		return
	chosen = on
	_pic = 0
	_t = 0
	_step = 0
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_acc += delta * FPS
	while _acc >= 1.0:
		_acc -= 1.0
		_frame()
	queue_redraw()


func _frame() -> void:
	if not chosen or pictures.size() < 2:
		return
	_t += 1
	match _step:
		0:
			if _t >= LOAD + HOLD:
				_step = 1
				_t = 0
		1:
			if _t >= CROSS:
				_pic = (_pic + 1) % pictures.size()
				_step = 0
				_t = 0


func _draw() -> void:
	if pictures.is_empty():
		return
	# the picture without its name band (rows NAME_ROW on), the name under it in the menu font
	var r := Rect2(Vector2.ZERO, Vector2(size.x, size.y - NAME_HEIGHT))
	_picture(pictures[_pic], r, Color.WHITE)
	if _step == 1:
		_picture(pictures[(_pic + 1) % pictures.size()], r, Color(1, 1, 1, float(_t) / CROSS))
	draw_rect(Rect2(0, r.end.y, size.x, size.y - r.end.y), Color.BLACK)
	if caption != "":
		var font := MenuFont.regular()
		var fs := 19
		var w := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var k := minf(1.0, (size.x - 8.0) / maxf(w, 1.0))
		draw_set_transform(Vector2(round(size.x / 2.0 - w * k / 2.0), size.y - 6.0), 0.0, Vector2(k, 1.0))
		draw_string(font, Vector2.ZERO, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _picture(tex: Texture2D, r: Rect2, col: Color) -> void:
	draw_texture_rect_region(tex, r, Rect2(0, 0, tex.get_width(), tex.get_height() * NAME_ROW / 176.0), col)
