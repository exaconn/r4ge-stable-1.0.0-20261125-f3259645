## The Grand Prix's Game Over (table 0 screen 6, FUN_8001e388: 0933's text page and coins, XA 36): out of chances,
## or the Grand Prix given up. Its three parts come up as the game's (FUN_8001b74c, 0x80 full): the coins at once
## (8 a frame), the text from frame 8 (4 a frame), "Let's try again." from frame 32 (4 a frame); from frame 64 a
## button ends it, fading out in 64 frames (the music with it, FUN_80052e94(0, 0x40)), then `finished`. The coins:
## 5 x 3 of 0933's 16 x 24 coin turning (FUN_8001e1e8: frame (t + 5 n) / 4 of 15, 26 across and 48 down on the
## 320 x 480 screen). In this recreation's style: black, the game's words (0933 TIM 1) written with the menu font
## (MenuFont); the committee's letter (failed to qualify) only when out of chances.
## The layout is scenes/gp_game_over.tscn (edited in the scene), as with the letter: the coins %Coins (drawn here
## from their node's place, COIN_SIZE apart by COIN_STEP), the text %Text: %GameOver, %Sorry, the letter %Letter
## and %Again, each line narrowed to TEXT_W if longer; given up (no letter), %Text goes down by plain_drop and
## %Again up by the letter's height (letter_h).
class_name GpGameOver
extends Control

signal finished

const SCENE := "res://scenes/gp_game_over.tscn"
const FPS := 60.0
const PRESS_FROM := 64
@export var OUT := 64
@export var coins: Texture2D                     # the coins' strip: 15 frames of 16 x 24
@export var COIN_SIZE := Vector2(64, 36)         # 16 x 24 on the 320 x 480 screen (4 x, 1.5 x)
@export var COIN_STEP := Vector2(72, 72)
@export var TEXT_W := 700.0
@export var plain_drop := 76.0
@export var letter_h := 176.0

var t := 0
var letter := false                              # out of chances (else given up)
var _acc := 0.0
var _out := -1

@onready var _coins: Control = %Coins
@onready var _text: Control = %Text
@onready var _again: Control = %Again


static func make() -> GpGameOver:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	if coins == null:
		coins = AssetPath.res("res://data/gp/over_coins.png")   # (the game's: not in the scene, AssetPath.raw)
	_coins.draw.connect(_draw_coins)
	for l in _text.find_children("*", "Label", true, false):
		# narrowed to the column if it is too long for it
		var w: float = (l as Label).get_minimum_size().x
		(l as Label).scale.x = minf(1.0, TEXT_W / maxf(w, 1.0))
	(%Letter as Control).visible = letter
	if not letter:
		_text.position.y += plain_drop
		_again.position.y -= letter_h


## A button: from PRESS_FROM on, the screen goes.
func skip() -> void:
	if t >= PRESS_FROM and _out < 0:
		_out = 0


func leaving() -> bool:
	return _out >= 0


func _process(delta: float) -> void:
	_acc += delta * FPS
	while _acc >= 1.0:
		_acc -= 1.0
		t += 1
		if _out >= 0:
			_out += 1
			if _out == OUT:
				finished.emit()
	queue_redraw()


## A part's level (0..1): from frame `from`, `speed` of 0x80 a frame; all fading out at the end.
func _level(from: int, speed: int) -> float:
	var a := clampf(float((t - from) * speed) / 128.0, 0.0, 1.0)
	if _out >= 0:
		a *= 1.0 - float(_out) / OUT
	return a


func _draw() -> void:
	_coins.queue_redraw()
	var a := _level(8, 4)
	for n in [%GameOver, %Sorry, %Letter]:
		(n as CanvasItem).modulate.a = a
	_again.modulate.a = _level(32, 4)


## 5 x 3 coins turning, each 5 frames after the one before.
func _draw_coins() -> void:
	var c := _level(0, 8)
	if coins == null or c <= 0.0:
		return
	var n := 0
	for j in 3:
		for i in 5:
			var f := ((t + 5 * n) / 4) & 15
			if f == 15:
				f = 0
			_coins.draw_texture_rect_region(coins, Rect2(COIN_STEP * Vector2(i, j), COIN_SIZE),
					Rect2(f * 16, 0, 16, 24), Color(1, 1, 1, c))
			n += 1
