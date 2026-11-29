## The race HUD's gauges in a style other than the basic one (RaceHud.style: "modern" HudModern, "classic"
## HudClassic): the speed, the gear, the revs, the laps, the times and the place, drawn by the style from the race's
## values (feed, once a frame); the rest of the HUD (countdown, splits, messages, pause, mirror) stays RaceHud's.
## Laid out from the corners of the HUD's own size (1280 x 720, or a VS BATTLE view's).
class_name HudGauges
extends Control

var kmh := 0
var gear := 1
var manual := false
var rpm := 0
var glow := false                    # headlights on: the dials lit
var lap := 1
var laps := 1
var endless := false        # the time attack's BEST LAP: laps without end (Race.best_lap_mode)
var pos := 0                         # the place, 0: no rivals
var cars := 0
var time_f := 0                      # race time (frames)
var lap_f := 0                       # this lap's time
var best_f := -1
var lap_times: Array = []
var grand_prix := false
var record_lap := -1                 # the course's lap record (game ms), -1 none
var record_total := -2               # its race record (time attack; read once a race: -2 not yet)
var course := 0                      # menu course (CourseMap)
var car_seg := 0                     # the player's path segment
var rival_segs: Array = []           # the other cars' (rivals, the VS BATTLE's other players)
var splits_now: Array = []           # time attack: this lap's time at each third (Race.splits_now), the record's
var splits_best: Array = []
var split := 0                       # the third being driven
var racing := false                  # between GO and the finish

signal top_changed                   # fed: draw_top's layer to redraw

## The course's path on the map (map_path): on its own layer behind the gauges, drawn again only when the box, the
## course or the colours change (its 300-700 points in two smooth lines were 0.2 ms of every HUD redraw, 30 a second)
var _map_layer: Control
var _map_key := []
var _map_pts := PackedVector2Array()
## What does not move in the style (dial bars or ring track, its numbers, the boxes and their captions): drawn by
## draw_static on a layer behind the gauges, again only when refresh_static's key changes (the classic dial's 40
## outlined bars and numbers were 0.9 ms of every HUD redraw)
var _static_layer: Control
var _static_key := []
## Font.get_string_size of the strings measured each redraw (a text shaping each time): font -> {size: {string: w}}
var _widths := {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static_layer = Control.new()
	_static_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_static_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static_layer.show_behind_parent = true
	_static_layer.draw.connect(func(): draw_static(_static_layer))
	add_child(_static_layer)
	_map_layer = Control.new()
	_map_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_layer.show_behind_parent = true
	_map_layer.draw.connect(_draw_map_path)
	add_child(_map_layer)


func feed(r: Race) -> void:
	var c := r.car
	kmh = c.kmh()
	gear = c.gear
	manual = c.manual
	# at idle the engine's revs (0x27c) fall to 0: the needle shakes on the idle instead, 500-650 rpm, with the
	# engine note's random wobble (snd_rpm, about 500-950 rpm when low: the end of FUN_80023638) brought into that
	rpm = maxi(c.rpm, 500 + clampi((c.snd_rpm - 500) / 3, 0, 150))
	glow = r.view != null and r.view.lighting != null and r.view.lighting.flags & 1 != 0
	lap = clampi(r.lap, 1, r.laps())
	laps = r.laps()
	endless = r.best_lap_mode
	pos = r.race_pos if r.ai else 0
	cars = r.ai.cars.size() if r.ai else 0
	time_f = r.race_time()
	lap_f = r.lap_time()
	best_f = r.best_lap
	lap_times = r.lap_times.duplicate()
	grand_prix = r.grand_prix
	record_lap = r.record_lap_ms
	if record_total == -2:
		record_total = r.record_total_ms()   # the records file, read once
	course = r.course_index()
	car_seg = c.seg
	# every other car on the map: the rivals and, in the VS BATTLE, the other players (RivalAI.cars: all of them)
	rival_segs = r.ai.cars.filter(func(x): return x != c).map(func(x): return x.seg) if r.ai else []
	splits_now = r.splits_now.duplicate()
	splits_best = r.splits_best.duplicate()
	split = r.split
	racing = r.state >= 2 and r.state < 4
	queue_redraw()
	top_changed.emit()


## The headlights' light of this style, its pieces baked once (HudBloom.add_sprite, HudBloom.hot colours, each round
## its own origin): nothing by default.
func bloom_sprites(_hb: HudBloom) -> void:
	pass


## The headlights' light each frame: the baked pieces laid on the dial (HudBloom.put / put_arc, HUD units).
func draw_bloom(_hb: HudBloom, _c: CanvasItem) -> void:
	pass


## The headlights' light drawn whole each frame, to be blurred live (HudBloom.baked off; HUD units, HudBloom.hot
## colours): nothing by default.
func draw_bloom_live(_c: CanvasItem) -> void:
	pass


## The part of the HUD the live light is rendered in: the dial and a margin for the blur; empty: all.
func bloom_rect() -> Rect2:
	return Rect2()


## The style's still parts (on `cv`, the static layer, behind what _draw draws): nothing by default.
func draw_static(_cv: CanvasItem) -> void:
	pass


## The static layer drawn again when `key` (what its parts depend on, the HUD's size first) differs from the last.
func refresh_static(key: Array) -> void:
	if key != _static_key:
		_static_key = key
		_static_layer.queue_redraw()


## `font`'s width of `s` at `fs` (Font.get_string_size), measured once.
func str_w(font: Font, s: String, fs: int) -> float:
	var m: Dictionary = _widths.get_or_add(font, {}).get_or_add(fs, {})
	var w = m.get(s)
	if w == null:
		w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		m[s] = w
	return w


## Drawn over the HUD's light (HudBloom), on RaceHud's top layer: nothing by default.
func draw_top(_c: CanvasItem) -> void:
	pass


## The course's map in `box` (CourseMap): the path in `line` over a darker `edge`, the rivals small dots in `rival`,
## the player a bigger one in `me`.
func minimap(box: Rect2, line: Color, edge: Color, rival: Color, me_col: Color, w := 3.5) -> void:
	var pts := map_path(box, line, edge, w, w * 2.0)
	if pts.size() < 2:
		return
	for sg in rival_segs:
		draw_circle(pts[clampi(int(sg), 0, pts.size() - 1)], w + 0.5, rival)
	var me := pts[clampi(car_seg, 0, pts.size() - 1)]
	draw_circle(me, w + 3.5, edge)
	draw_circle(me, w + 1.5, me_col)


## The course's path in `box` (CourseMap): `line` over a wider `edge`, on the map layer (drawn once, behind the
## gauges); returns its points, where the cars' dots go.
func map_path(box: Rect2, line: Color, edge: Color, w_line: float, w_edge: float) -> PackedVector2Array:
	var key := [course, box, line, edge, w_line, w_edge]
	if key != _map_key:
		_map_key = key
		_map_pts = CourseMap.points(course, box)[0]
		_map_layer.queue_redraw()
	return _map_pts


func _draw_map_path() -> void:
	if _map_pts.size() < 2:
		return
	var closed := _map_pts.duplicate()
	closed.append(_map_pts[0])
	_map_layer.draw_polyline(closed, _map_key[3], _map_key[5], true)
	_map_layer.draw_polyline(closed, _map_key[2], _map_key[4], true)


## An arc of a ring from angle a0 to a1 (radians, clockwise on screen from the right), `w` thick.
func ring(c: Vector2, r: float, a0: float, a1: float, w: float, col: Color, ci: CanvasItem = null) -> void:
	var n := maxi(int(absf(a1 - a0) / 0.04), 2)
	(ci if ci else self).draw_arc(c, r, a0, a1, n, col, w, true)


## `s` with its digits each in the same width (the widest digit's, centred in it), so a running time keeps its place
## (Orbitron's digits are not all as wide); on `ci` (this control or the bloom's canvas), outlined when `outline` > 0.
func tab_text(font: Font, s: String, p: Vector2, fs: int, col: Color, outline := 0, edge := Color.BLACK,
		ci: CanvasItem = null) -> void:
	if ci == null:
		ci = self
	var cell := _digit_w(font, fs)
	var x := p.x
	for ch in s:
		var w := str_w(font, ch, fs)
		var digit := ch >= "0" and ch <= "9"
		var at := Vector2(x + ((cell - w) / 2.0 if digit else 0.0), p.y)
		# one glyph each: drawn as a character (no text shaping, the same glyph and place as draw_string's)
		if outline > 0:
			ci.draw_char_outline(font, at, ch, fs, outline, edge)
		ci.draw_char(font, at, ch, fs, col)
		x += cell if digit else w


## The width tab_text gives `s`.
func tab_w(font: Font, s: String, fs: int) -> float:
	var cell := _digit_w(font, fs)
	var x := 0.0
	for ch in s:
		x += cell if ch.is_valid_int() else str_w(font, ch, fs)
	return x


func _digit_w(font: Font, fs: int) -> float:
	var w := 0.0
	for d in 10:
		w = maxf(w, str_w(font, str(d), fs))
	return w


func text(s: String, pos_: Vector2, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(MenuFont.bold(), pos_, s, align, width, fs, col)


func text_w(s: String, fs: int) -> float:
	return MenuFont.bold().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
