## Glowing lines over a menu, drawn as the game draws the light streaks of its menu backdrop (FUN_8005456c, under
## WELCOME / GRAND PRIX): no blur, the light made of its own pieces, added over what is under the layer (blend add):
## - a line or a trail as bands one over the other, as the game's trail (FUN_8004d434: the full colour in the middle,
##   half and a quarter of it towards the edges), BANDS (width, share of the colour);
## - a lamp at a streak's head: the game's own picture (data/menu/streak_lamp.png, tools/streak_lamp.py: its four
##   lamps, a grey glow round a bright core growing from the first to the last), tinted with the streak's colour, its
##   long side across the way it goes (the game's streaks go right, the lamps upright).
## The menu draws through `draw_fn(layer)` with the helpers below, in the 1280 x 720 layout of the interface: outline
## (a box with its lit line and a streak running round it, its lamp at the head and its trail fading to black), line
## and lamp. Cream like head lights for the others, red like tail lights for the chosen one.
class_name GlowLayer
extends Control

const CREAM := Color(1.0, 0.94, 0.74)
const RED := Color(1.0, 0.13, 0.07)
const GAIN := 2.2                    # the colours' brightness (colour(): kept as before for the menus' texts)
## A line's bands, from the outside in: [width (layout px x the line's width), share of its colour], added
const BANDS := [[9.0, 0.12], [5.0, 0.22], [2.2, 0.45], [1.0, 0.8]]
static var _lamp: Texture2D                       # data/menu/streak_lamp.png (lamp_picture())
const LAMP_CELL := Vector2(16, 48)   # one lamp of the picture
const LAMP_SIZE := 5.5               # its height, of the lamp's radius
## The streaks, the others' (cream) as the chosen one's (red), only the colour differs: [the others, the chosen one]
const TRAIL := [0.55, 0.55]          # streak length, of the outline's perimeter
const LAPS_PER_S := [0.3, 0.3]       # streak speed round an outline
const STREAK_WIDTH := [0.6, 1.0]     # streak and lamp size (the cream thinner)
const THIN_CREAM := 0.55             # (cream_width of the main menu and OPTIONS)
const STREAK_GAIN := [0.8, 0.8]      # streak and lamp brightness, of the outline's
## The chosen outline's own line, of its colour: dim, the red streak running over it as a tail light's trail (fading
## from its lamp, not lighting the whole box)
const CHOSEN_LINE := 0.3
const OTHER_LINE := 0.3              # the others' line the same
## The streaks' fade from the head: (1 - f) ^ this (the chosen one's longer and slower to fade, as a trail of light)
const FADE := [1.6, 1.6]
const RADIUS := 4.0                  # corners of the outlines

## The cream line's, streak's and lamp's width, of their usual one (the main menu and OPTIONS: thinner).
var cream_width := 1.0
var draw_fn: Callable                # (layer: GlowLayer) -> void, called on every frame shown
var t := 0.0                         # seconds, for the streaks
var _canvas: Control                 # (this layer: drawn in its own _draw)
var _k := Vector2.ONE                # layout units (the interface scales them)



## The lamps' picture (the game's: read through AssetPath, AssetPath.raw).
static func lamp_picture() -> Texture2D:
	if _lamp == null:
		_lamp = AssetPath.res("res://data/menu/streak_lamp.png")
	return _lamp

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas = self
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # the lamps smooth (bilinear), not their texels
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add


func _draw() -> void:
	if draw_fn.is_valid():
		draw_fn.call(self)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	t += delta
	queue_redraw()


## The colour of a line: red for the chosen one, cream for the others (dimmer), in HDR.
static func colour(chosen: bool) -> Color:
	var c := (RED if chosen else CREAM) * GAIN * (1.0 if chosen else 0.55)
	c.a = 1.0
	return c


## A box outline with rounded corners (RADIUS): glow and core in its colour, and a streak running round it
## (`phase`: 0..1, its start); the others' streak thinner and shorter than the chosen one's.
func outline(r: Rect2, chosen: bool, phase := 0.0) -> void:
	_ring(_rounded(Rect2(r.position * _k, r.size * _k), RADIUS * _k.y), chosen, phase)


## The same round a closed shape (layout units, the first point repeated at the end): the message box with its tab.
func outline_shape(pts: PackedVector2Array, chosen: bool, phase := 0.0) -> void:
	var ring := PackedVector2Array()
	for v in pts:
		ring.append(v * _k)
	_ring(ring, chosen, phase)


func _ring(ring: PackedVector2Array, chosen: bool, phase: float) -> void:
	var col := colour(true) if chosen else CREAM * GAIN   # (the cream as bright as the red: colour() dims it)
	col.a = 1.0
	var line_col := col * (CHOSEN_LINE if chosen else OTHER_LINE)
	line_col.a = 1.0
	_glow_line(ring, line_col, 1.0 if chosen else cream_width)
	col *= STREAK_GAIN[1 if chosen else 0]
	col.a = 1.0
	var cum := PackedFloat32Array([0.0])
	for i in range(1, ring.size()):
		cum.append(cum[i - 1] + ring[i].distance_to(ring[i - 1]))
	var per := cum[cum.size() - 1]
	var head := fmod(t * LAPS_PER_S[1 if chosen else 0] + phase, 1.0) * per
	var trail: float = TRAIL[1 if chosen else 0] * per
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var n := 48
	for i in n + 1:
		var f := float(i) / n
		pts.append(_on_path(ring, cum, head - f * trail))
		var c := col * pow(1.0 - f, FADE[1 if chosen else 0])
		c.a = 1.0
		cols.append(c)
	var w: float = STREAK_WIDTH[1] if chosen else STREAK_WIDTH[0] * cream_width
	_streak(pts, cols, w)
	_lamp_px(pts[0], col, 9.0 * w * _k.y, pts[0] - pts[1])


## An open or closed line through `pts` (layout units), glowing in `col` (colour()), `width` x the base widths.
func line(pts: PackedVector2Array, col: Color, width := 1.0) -> void:
	var p := PackedVector2Array()
	for v in pts:
		p.append(v * _k)
	_glow_line(p, col, width)


## A streak along `pts` (layout units, head first): from `col` at the head to black at the tail, with its lamp.
func streak(pts: PackedVector2Array, col: Color, width := 1.0) -> void:
	var p := PackedVector2Array()
	var cols := PackedColorArray()
	for i in pts.size():
		p.append(pts[i] * _k)
		var c := col * (1.0 - float(i) / maxf(pts.size() - 1, 1))
		c.a = 1.0
		cols.append(c)
	_streak(p, cols, width)
	_lamp_px(p[0], col, 9.0 * width * _k.y, p[0] - p[1] if p.size() > 1 else Vector2.ZERO)


## A glowing lamp at `p` (layout units), radius `r`.
func lamp(p: Vector2, col: Color, r := 9.0) -> void:
	_lamp_px(p * _k, col, r * _k.y)


## `col` (colour(): up to GAIN) as a colour to add, its share `k` (the canvas is not HDR: kept under 1).
static func _share(col: Color, k: float) -> Color:
	var c := col / GAIN * k
	return Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), 1.0)


func _glow_line(p: PackedVector2Array, col: Color, width: float) -> void:
	for b in BANDS:
		_canvas.draw_polyline(p, _share(col.lerp(Color.WHITE * col.v, 0.4) if b[1] > 0.5 else col, b[1] * GAIN),
				b[0] * width * _k.y)


func _streak(p: PackedVector2Array, cols: PackedColorArray, width: float) -> void:
	draw_trail(_canvas, p, cols, width * _k.y)


func _lamp_px(p: Vector2, col: Color, r: float, along := Vector2.ZERO) -> void:
	draw_lamp(_canvas, p, col, r, along)


## A trail on `ci` (its material adding: blend add) along `p` (head first), its colours `cols` (colour(): up to GAIN,
## fading to black at the tail), `width` x the bands' (BANDS). Also the title's streaks (TitleScreen).
static func draw_trail(ci: CanvasItem, p: PackedVector2Array, cols: PackedColorArray, width: float) -> void:
	for b in BANDS:
		var cs := PackedColorArray()
		for c in cols:
			cs.append(_share(c.lerp(Color.WHITE * c.v, 0.4) if b[1] > 0.5 else c, b[1] * GAIN * 1.4))
		ci.draw_polyline_colors(p, cs, b[0] * 1.3 * width)


## The game's lamp on `ci` at `p`, size `r`: the picture's biggest core for a big lamp, its long side across
## `along` (the way the streak goes; none: upright). Also the title's streaks.
static func draw_lamp(ci: CanvasItem, p: Vector2, col: Color, r: float, along := Vector2.ZERO) -> void:
	var n := clampi(int(r / 3.5), 0, 3)
	var src := Rect2(Vector2(n * LAMP_CELL.x, 0), LAMP_CELL)
	var h := r * LAMP_SIZE
	var box := Vector2(h * LAMP_CELL.x / LAMP_CELL.y, h)
	var ang := along.angle() if along != Vector2.ZERO else 0.0
	ci.draw_set_transform(p, ang)
	var tint := _share(col, 2.0)
	for k in 2:   # (the game draws it twice, the second a little behind)
		ci.draw_texture_rect_region(lamp_picture(), Rect2(-box / 2.0 - Vector2(k * box.x * 0.4, 0), box), src, tint)
	ci.draw_set_transform(Vector2.ZERO)


## The outline of r with rounded corners of radius rad, clockwise from the top edge, closed.
static func _rounded(r: Rect2, rad: float) -> PackedVector2Array:
	rad = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var corners := [[Vector2(r.end.x - rad, r.position.y + rad), -PI / 2], [Vector2(r.end.x - rad, r.end.y - rad), 0.0],
			[Vector2(r.position.x + rad, r.end.y - rad), PI / 2], [Vector2(r.position.x + rad, r.position.y + rad), PI]]
	pts.append(Vector2(r.position.x + rad, r.position.y))
	for c in corners:
		for i in 9:
			var a: float = c[1] + i * (PI / 2) / 8.0
			pts.append(c[0] + Vector2(cos(a), sin(a)) * rad)
	pts.append(pts[0])
	return pts


## The point at distance d (wrapped) along a closed polyline (cum: its cumulative lengths).
static func _on_path(pts: PackedVector2Array, cum: PackedFloat32Array, d: float) -> Vector2:
	var per := cum[cum.size() - 1]
	d = fposmod(d, per)
	var i := cum.bsearch(d)
	i = clampi(i, 1, pts.size() - 1)
	var seg := cum[i] - cum[i - 1]
	return pts[i - 1].lerp(pts[i], (d - cum[i - 1]) / seg if seg > 0.0 else 0.0)
