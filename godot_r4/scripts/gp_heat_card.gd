## The race's card before its course page (menu screen 15: FUN_8003057c, FUN_800306d0 > FUN_80030bc4; its words
## are 0677's sprite page, 0x8009f250 / 0x8009f2e4): REAL RACING ROOTS '99 by its chevrons, then three rows coming
## up one after the other (FUN_800311ac: from frame 60, 2 levels a frame, 50 apart): the heat, "Race n / Circuit
## "..." in <city>", the place needed ("Qualifying Position" in the heats, "Winning Position" in the final); under
## them the Grand Prix's eight races by heat, the race on hand lit. The game takes a button from frame 180 (3 s at
## 60 Hz) and goes on by itself at 450; it fades in (32 frames) and out (32 frames) to the course page. Port
## choice: A passes it at once.
## In this recreation's style: black, white words with the menu font (MenuFont) where the game has its yellow page
## and sprites (the title's chevrons are the game's icon, made from its best picture of them: chevron_icon(),
## data/gp/chevrons_icon.png), the lines drawn by the
## menu's GlowLayer (draw_glow). Port choice: the final's waving chevron flag
## (FUN_800420b8 with 0677's chevron picture, races 5-8) is left out.
## The layout is scenes/gp_heat_card.tscn (edited in the scene; 1280 x 720, the game's 320 x 240 at 4 x 3): in %Page
## (faded in and out) the title %Title (the chevrons %Icon and the words, centred together), the rows %Heat, %Race
## and %Place, "Grand Prix", the heats' names %Heat0-2 and the races' marks %Mark0-7 (each the chevron in a dark
## frame); the arrows between the marks are drawn here, the glowing lines (`lines`, `under`) by draw_glow.
class_name GpHeatCard
extends Control

signal finished

const SCENE := "res://scenes/gp_heat_card.tscn"
const FPS := 60.0
@export var FADE := 32                           # frames, in and out
@export var ROWS_FROM := 60                      # FUN_800311ac: (t - 60) x 2 - 50 x row, 0..128
@export var PRESS_FROM := 180                    # FUN_800306d0: a button from here
@export var AUTO_AT := 450                       # and on by itself
const HEATS := ["1st Heat", "2nd Heat", "Final GP"]
const RACE_IN_HEAT := [1, 2, 1, 2, 1, 2, 3, 4]   # 0x8009f3c0
## The courses (Race.COURSE_NAMES order) as the sheet writes them, and their cities.
const NAMES := ["Helter Skelter", "Out of Blue", "Edge of the earth", "Brightest Nite", "Wonderhill",
		"Heaven and hell", "Phantomile", "Shooting Hoops"]
const CITIES := ["Yokohama", "Yokohama", "New York", "New York", "Fukuoka", "Fukuoka", "Yokohama", "Los Angeles"]
const COUNTRIES := ["Japan", "Japan", "USA", "USA", "Japan", "Japan", "Japan", "USA"]   # (those cities' countries)
const PLACES := ["1st", "2nd", "3rd"]
## The glowing lines: [x0, x1, y] (under the title, round Grand Prix), and under each heat's name at UNDER_Y.
@export var lines: Array = [[142.0, 1138.0, 129.0], [142.0, 1138.0, 513.0], [142.0, 1138.0, 561.0]]
@export var under: Array = [[160.0, 335.0], [448.0, 624.0], [737.0, 1122.0]]
@export var UNDER_Y := 607.0
const ICON := "res://data/gp/chevrons_icon.png"
const CHEVRON := "res://data/gp/chevron.png"

var race := 0
var course := 0                                   # Race.COURSE_NAMES index
var t := 0                                        # frames since it opened
var _acc := 0.0
var _out := -1                                    # frames of the fade out, -1 before it
static var _icon: Texture2D
static var _chevron: Texture2D
var _marks: Array[Control] = []

@onready var _page: Control = %Page


static func make() -> GpHeatCard:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	(%Icon as TextureRect).texture = chevron_icon()
	for i in 8:
		var m: Control = get_node("%%Mark%d" % i)
		(m.get_child(0) as TextureRect).texture = chevron()
		_marks.append(m)
	_page.draw.connect(_draw_arrows)
	_fill()


## The red and white chevrons' icon (240 x 140, with its mipmaps: drawn smaller and smooth whatever the drawing
## item's filter, a CanvasTexture), null without the export.
static func chevron_icon() -> Texture2D:
	if _icon == null:
		_icon = _smooth(ICON)
	return _icon


## The game's chevron alone (0677 TIM 2, 76 x 128), smooth as chevron_icon: the race marks.
static func chevron() -> Texture2D:
	if _chevron == null:
		_chevron = _smooth(CHEVRON)
	return _chevron


static func _smooth(path: String) -> Texture2D:
	if not AssetPath.exists(path):
		return null
	var img := (AssetPath.res(path) as Texture2D).get_image()
	img.generate_mipmaps()
	var ct := CanvasTexture.new()
	ct.diffuse_texture = ImageTexture.create_from_image(img)
	ct.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return ct


## The card of season race r (0..7) on menu course k.
func setup(r: int, k: int) -> void:
	race = r
	course = k
	if is_node_ready():
		_fill()


## The rows of the race.
func _fill() -> void:
	var heat := mini(race / 2, 2)
	(%Heat as Label).text = HEATS[heat]
	(%Race as Label).text = "Race %d  /  Circuit \"%s\" in %s" % [RACE_IN_HEAT[race], NAMES[course], CITIES[course]]
	var place: int = GpSeason.QUALIFY[race / 2]
	(%Place as Label).text = "%s Position – %s Place" % ["Winning" if heat == 2 else "Qualifying", PLACES[place - 1]]


## B / Start: from PRESS_FROM on, the card goes (fading out); `now` (A, port choice): at once.
func skip(now := false) -> void:
	if (now or t >= PRESS_FROM) and _out < 0:
		_out = 0


func _process(delta: float) -> void:
	_acc += delta * FPS
	while _acc >= 1.0:
		_acc -= 1.0
		t += 1
		if t >= AUTO_AT and _out < 0:
			_out = 0
		if _out >= 0:
			_out += 1
			if _out == FADE:
				finished.emit()
	queue_redraw()


## The card's brightness: fading in, then out.
func level() -> float:
	var a := clampf(float(t) / FADE, 0.0, 1.0)
	if _out >= 0:
		a = minf(a, 1.0 - float(_out) / FADE)
	return clampf(a, 0.0, 1.0)


func _row_level(i: int) -> float:
	return clampf(((t - ROWS_FROM) * 2 - 50 * i) / 128.0, 0.0, 1.0)


func _draw() -> void:
	_page.modulate.a = level()
	(%Heat as Control).modulate.a = _row_level(0)
	(%Race as Control).modulate.a = _row_level(1)
	(%Place as Control).modulate.a = _row_level(2)
	# the races' marks: as they are for the races run, pulsing brighter for this one (FUN_80031374: 0xbf + the sine of
	# the frame), dark for the races to come
	for i in 8:
		var k := 1.0
		if i == race:
			k = 1.0 + 0.25 * sin(t / 64.0 * TAU)
		elif i > race:
			k = 0.28
		(_marks[i].get_child(0) as CanvasItem).self_modulate = Color(k, k, k)


## A race's chevron (in its mark's frame).
func _mark_rect(i: int) -> Rect2:
	var c := _marks[i].get_child(0) as Control
	return Rect2(_marks[i].position + c.position, c.size)


## The arrows between the races of a heat (one) and between the heats (three).
func _draw_arrows() -> void:
	for i in 7:
		var r := _mark_rect(i)
		var x0 := r.end.x
		var gap := _mark_rect(i + 1).position.x - x0
		var n := 3 if i == 1 or i == 3 else 1
		for k in n:
			var c := Vector2(x0 + gap * (k + 1) / (n + 1), r.get_center().y)
			_page.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -8), c + Vector2(7, 0), c + Vector2(-6, 8)]),
					Color(0.85, 0.85, 0.85))


## The card's lines in the menu's GlowLayer (under the title, round Grand Prix, under each heat's name).
func draw_glow(g: GlowLayer) -> void:
	var a := level()
	if a <= 0.0:
		return
	var col := GlowLayer.colour(false) * a
	col.a = 1.0
	for l in lines:
		g.line(PackedVector2Array([Vector2(l[0], l[2]), Vector2(l[1], l[2])]), col, 0.6)
	for u in under:
		g.line(PackedVector2Array([Vector2(u[0], UNDER_Y), Vector2(u[1], UNDER_Y)]), col, 0.5)
	# the race on hand
	var m := _mark_rect(race).grow(4)
	var red := GlowLayer.colour(true) * a
	red.a = 1.0
	g.line(PackedVector2Array([m.position, Vector2(m.end.x, m.position.y), m.end, Vector2(m.position.x, m.end.y),
			m.position]), red, 0.6)
