## The "modern" race HUD (OPTIONS > Game > HUD; not in the game), in the game's colours: its yellow ("Positive
## Yellow", Cyan 0 Magenta 35 Yellow 100), red and white, the menus' cream, on dark glass, its texts in Orbitron:
## - bottom right, a round dial: the revs on a 270-degree ring (yellow, red from 8000), its ticks and numbers, the
##   speed in the middle, km/h under it, the gear in a yellow tab, its bottom rounded on the dial's edge, the dial's
##   outline over it (M when manual);
##   headlights on, the light of the ring, the numbers, the speed and the gear's tab blurred round them (HudBloom);
## - top left, the laps and times: LAP n / m, the race time big, this lap's and the best under it, in the time
##   attack the sectors (this lap's time at each third and its gap to the record lap's: faster blue), then the laps
##   (the best yellow); the times' digits each as wide (HudGauges.tab_text: a running time keeps its place);
## - top right (with rivals), the place, of how many;
## - bottom left, over the car's lines, the course's map: the path yellow, the rivals white, the player red.
class_name HudModern
extends HudGauges

const YELLOW := Color(1.0, 0.74, 0.0)
const RED := Color(0.95, 0.16, 0.12)
const BLUE := Color(0.45, 0.75, 1.0)
const CREAM := Color(1.0, 0.94, 0.74)
const GLASS := Color(0.02, 0.02, 0.03, 0.55)
const TRACK := Color(1, 1, 1, 0.12)
const R := 88.0
## The gear's tab: a rectangle TAB_W wide from TAB_TOP below the centre, its bottom rounded on the glass's edge
## (GLASS_R: its corners stuck out of the round dial), TAB_LIFT inside it (clear of the outline's antialiased edge),
## the dial's outline drawn over it
const TAB_W := 40.0
const TAB_LIFT := 1.0
const TAB_TOP := R - 18.0 - TAB_LIFT
const GLASS_R := R + 18.0
const A0 := 0.75 * PI               # the ring from bottom left (0) round the top to bottom right (10 000)
const SWEEP := 1.5 * PI
const RED_AT := 0.8
## The ring's light baked in SEGMENTS pieces (HudBloom: a blur adds up, the pieces' lights are the lit part's), the
## lit ones shown, the one being lit its blur alone in proportion; RED_AT x SEGMENTS of them yellow, the rest red
const SEGMENTS := 30
const MAP := Vector2(176, 132)

## The dial's ring, the times and the map's path (YELLOW); the revs from 8000 and the player on the map (RED); HudDigital
## sets its own.
var accent := YELLOW
var alert := RED
var _font: FontVariation
var _font_lt: FontVariation


func _init() -> void:
	super._init()
	_font = RaceHud.orbitron(800)
	_font_lt = RaceHud.orbitron(500)


func text(s: String, p: Vector2, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(_font, p, s, align, width, fs, col)


func text_w(s: String, fs: int) -> float:
	return str_w(_font, s, fs)


## The light weight's `s` on `ci` (this control, or the static layer).
func small(s: String, p: Vector2, fs: int, col: Color, ci: CanvasItem = null) -> void:
	(ci if ci else self).draw_string(_font_lt, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## A time, its digits each as wide (tab_text), bold or light.
func time_text(s: String, p: Vector2, fs: int, col: Color, light := false) -> void:
	tab_text(_font_lt if light else _font, s, p, fs, col)


func _centre() -> Vector2:
	return Vector2(size.x - 130.0, size.y - 128.0)


func _sectors() -> bool:
	return not grand_prix and pos == 0 and splits_now.size() == 3


func _draw() -> void:
	refresh_static([size, pos > 0, _sectors(), mini(lap_times.size(), 3)])
	_dial(_centre())
	_times(Vector2(24, 20))
	if pos > 0:
		_place(Vector2(size.x - 24, 20))
	minimap(Rect2(Vector2(24, size.y - MAP.y - 78), MAP).grow(-14), accent, Color(0, 0, 0, 0.6), Color(1, 1, 1, 0.9),
			alert, 2.5)


func _lit() -> float:
	return A0 + SWEEP * minf(clampf(rpm / 10000.0, 0.0, 1.0), RED_AT)


## The still parts: the dial's glass, rings' track, ticks and numbers, the gear's tab; the times' and the place's
## boxes and captions (their places from the same values as _times and _place).
func draw_static(cv: CanvasItem) -> void:
	var c := _centre()
	cv.draw_circle(c, GLASS_R, GLASS)
	ring(c, R, A0, A0 + SWEEP, 9.0, TRACK, cv)
	# ticks and numbers, 0 to 10 (x 1000 rpm), clear of the lit ring (drawn over the track after them)
	for i in 11:
		var a := A0 + SWEEP * i / 10.0
		var d := Vector2(cos(a), sin(a))
		cv.draw_line(c + d * (R - 10.0), c + d * (R - 18.0), alert if i >= 8 else Color(1, 1, 1, 0.7), 2.0, true)
		small(str(i), _number_at(c, i), 12, alert if i >= 8 else Color(1, 1, 1, 0.75), cv)
	_times_static(cv, Vector2(24, 20))
	if pos > 0:
		_place_static(cv, Vector2(size.x - 24, 20))


## The tab's outline round `c`: its flat top, its sides, its bottom the glass's arc between them (`inset` above it).
func _tab_poly(c: Vector2, inset := 0.0) -> PackedVector2Array:
	var h := TAB_W / 2.0
	var r := GLASS_R - TAB_LIFT - inset
	var a := asin(h / r)
	var pts := PackedVector2Array([c + Vector2(-h, TAB_TOP), c + Vector2(h, TAB_TOP)])
	var n := 10
	for i in n + 1:
		pts.append(c + Vector2.from_angle(PI / 2.0 - a + 2.0 * a * i / n) * r)
	return pts


## The gear's baseline, its digit `g` centred in the tab.
func _gear_at(c: Vector2, g: String) -> Vector2:
	return c + Vector2(-text_w(g, 24) / 2.0, TAB_TOP + 27.0)


func _dial(c: Vector2) -> void:
	var k := clampf(rpm / 10000.0, 0.0, 1.0)
	ring(c, R, A0, _lit(), 9.0, accent.lerp(Color.WHITE, 0.15) if glow else accent)
	if k > RED_AT:
		ring(c, R, A0 + SWEEP * RED_AT, A0 + SWEEP * k, 9.0, alert)
	var sp := str(kmh)
	text(sp, c + Vector2(-text_w(sp, 40) / 2.0, 16), 40, Color.WHITE)
	small("km/h", _unit_at(c), 13, CREAM)
	# the gear's tab (lit as the ring, headlights on), its rounded bottom smoothed; the dial's outline over it
	var tab_col := accent.lerp(Color.WHITE, 0.15) if glow else accent
	# its rounded bottom smoothed: an antialiased stroke `w` wide up to the edge, the filled shape stopped under the
	# stroke's middle (its own steps hidden under the stroke, the stroke's soft inner side over it: stopped at the
	# stroke's inner side, that softness showed the dark glass, a black seam; a stroke over the edge, the shape's
	# steps showed through its soft outer side), stopped half a pixel short of the sides (its ends' softness spilled)
	var w := 1.0
	draw_colored_polygon(_tab_poly(c, w / 2.0), tab_col)
	var rr := GLASS_R - TAB_LIFT - w / 2.0
	var aa := asin((TAB_W / 2.0 - 0.5) / rr)
	draw_arc(c, rr, PI / 2.0 - aa, PI / 2.0 + aa, 24, tab_col, w, true)
	ring(c, GLASS_R, 0, TAU, 2.0, Color(1, 1, 1, 0.08))
	if manual:
		text("M", c + Vector2(TAB_W / 2.0 + 6.0, TAB_TOP + 14.0), 12, accent)


## The gear's digit, over the HUD's light (RaceHud draws it after HudBloom): dark and sharp on the lit tab.
func draw_top(cv: CanvasItem) -> void:
	var c := _centre()
	var g := str(gear)
	cv.draw_string(_font, _gear_at(c, g), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.08, 0.06, 0.02))


func _number_at(c: Vector2, i: int) -> Vector2:
	var a := A0 + SWEEP * i / 10.0
	return c + Vector2(cos(a), sin(a)) * (R - 30.0) + Vector2(-text_w(str(i), 12) / 2.0, 5)


func _unit_at(c: Vector2) -> Vector2:
	return c + Vector2(-text_w("km/h", 13) / 2.0 + 2, 36)


## The dial's light (headlights on), baked (HudBloom): the ring yellow to 8000 and red after it, in SEGMENTS pieces
## shown up to the revs (their lights add up to the lit part's: no cut of a whole ring's light, which left edges and
## dark parts the live light has not); the numbers and km/h; the speed's digits one by one, each its own sprite; the gear's tab (its
## yellow lit round the dark digit).
func bloom_sprites(hb: HudBloom) -> void:
	var r := R + 12.0
	var box := Rect2(-r, -r, r * 2.0, r * 2.0)
	for i in SEGMENTS:
		var a0 := A0 + SWEEP * i / SEGMENTS
		var a1 := A0 + SWEEP * (i + 1) / SEGMENTS
		var col := accent if i < roundi(RED_AT * SEGMENTS) else alert
		var p0 := Vector2.from_angle(a0) * R
		var p1 := Vector2.from_angle(a1) * R
		var seg := Rect2(p0, Vector2.ZERO).expand(p1).grow(8.0)
		var draw_seg := func(cv: CanvasItem):
			cv.draw_arc(Vector2.ZERO, R, a0, a1, 6, HudBloom.hot(col, 0.8 if col == accent else 0.9), 9.0, true)
		hb.add_sprite("seg%d" % i, seg, draw_seg)
		# (its blur alone: the one being lit, shown in proportion without its lit piece past the ring's end)
		hb.add_sprite("segh%d" % i, seg, draw_seg, true)
	hb.add_sprite("numbers", box, func(cv: CanvasItem):
		for i in 11:
			cv.draw_string(_font_lt, _number_at(Vector2.ZERO, i), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
					HudBloom.hot(alert if i >= 8 else Color.WHITE, 0.4))
		cv.draw_string(_font_lt, _unit_at(Vector2.ZERO), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
				HudBloom.hot(CREAM, 0.35)), true)
	hb.add_sprite("tab", Rect2(-TAB_W / 2.0 - 4.0, TAB_TOP - 4.0, TAB_W + 8.0, GLASS_R - TAB_TOP + 8.0), func(cv: CanvasItem):
		cv.draw_colored_polygon(_tab_poly(Vector2.ZERO), HudBloom.hot(accent, 0.8)), true)
	for d in 10:
		hb.add_sprite("digit%d" % d, Rect2(-4, -34, text_w(str(d), 40) + 8, 42), func(cv: CanvasItem):
			cv.draw_string(_font, Vector2.ZERO, str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, 40,
					HudBloom.hot(Color.WHITE, 0.35)), true)


func draw_bloom(hb: HudBloom, cv: CanvasItem) -> void:
	var c := _centre()
	var k := clampf(rpm / 10000.0, 0.0, 1.0)
	# the ring's segments up to the revs, the last in proportion
	var lit := k * SEGMENTS
	for i in mini(ceili(lit), SEGMENTS):
		if lit - i >= 1.0:
			hb.put(cv, "seg%d" % i, c)
		else:
			hb.put(cv, "segh%d" % i, c, 0.0, lit - i)
	hb.put(cv, "numbers", c)
	hb.put(cv, "tab", c)
	var sp := str(kmh)
	var x := c.x - text_w(sp, 40) / 2.0
	for i in sp.length():
		hb.put(cv, "digit" + sp[i], Vector2(x + text_w(sp.substr(0, i), 40), c.y + 16))


## The same light drawn whole each frame (HudBloom live).
func draw_bloom_live(cv: CanvasItem) -> void:
	var c := _centre()
	var n := maxi(int((_lit() - A0) / 0.04), 2)
	cv.draw_arc(c, R, A0, _lit(), n, HudBloom.hot(accent, 0.8), 9.0, true)
	var k := clampf(rpm / 10000.0, 0.0, 1.0)
	if k > RED_AT:
		cv.draw_arc(c, R, A0 + SWEEP * RED_AT, A0 + SWEEP * k, 8, HudBloom.hot(alert, 0.9), 9.0, true)
	for i in 11:
		cv.draw_string(_font_lt, _number_at(c, i), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				HudBloom.hot(alert if i >= 8 else Color.WHITE, 0.4))
	var sp := str(kmh)
	cv.draw_string(_font, c + Vector2(-text_w(sp, 40) / 2.0, 16), sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 40,
			HudBloom.hot(Color.WHITE, 0.35))
	cv.draw_string(_font_lt, _unit_at(c), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HudBloom.hot(CREAM, 0.35))
	cv.draw_colored_polygon(_tab_poly(c), HudBloom.hot(accent, 0.8))


func bloom_rect() -> Rect2:
	return Rect2(_centre() - Vector2(R + 120, R + 120), Vector2(R + 120, R + 120) * 2.0)


## The times' box (its height from the sectors and the laps listed), its bar and captions.
func _times_static(cv: CanvasItem, p: Vector2) -> void:
	var sectors := _sectors()
	var y := 116.0 + (3 * 20 + 8 if sectors else 0)
	var box := Rect2(p, Vector2(290, y - 12 + 22 * mini(lap_times.size(), 3)))
	cv.draw_rect(box, GLASS)
	cv.draw_rect(Rect2(p, Vector2(4, box.size.y)), accent)
	small("LAP", p + Vector2(18, 28), 14, CREAM, cv)
	small("LAP", p + Vector2(18, 94), 13, Color.WHITE, cv)
	small("BEST", p + Vector2(150, 94), 13, CREAM, cv)
	if sectors:
		cv.draw_line(p + Vector2(18, 106), p + Vector2(box.size.x - 16, 106), Color(1, 1, 1, 0.12), 1.0)
		for k in 3:
			small("S%d" % (k + 1), Vector2(p.x + 18, p.y + 126 + 20 * k), 13, CREAM, cv)


func _times(p: Vector2) -> void:
	var sectors := _sectors()
	var y := 116.0 + (3 * 20 + 8 if sectors else 0)
	text(str(lap) if endless else "%d/%d" % [lap, laps], p + Vector2(58, 30), 22, Color.WHITE)
	time_text(RaceHud.fmt_time(time_f), p + Vector2(16, 70), 32, accent)
	time_text(RaceHud.fmt_time(lap_f), p + Vector2(52, 94), 13, Color.WHITE, true)
	time_text(RaceHud.fmt_time(best_f) if best_f >= 0 else "-'--\"--", p + Vector2(194, 94), 13, CREAM, true)
	if sectors:
		# this lap's sectors: the time at each third, the gap to the record lap's (faster: blue)
		for k in 3:
			var ry := p.y + 126 + 20 * k
			var ms := int(splits_now[k]) if racing and k <= split else -1
			time_text(HudClassic.t_ms(ms), Vector2(p.x + 52, ry), 13, Color.WHITE, true)
			if racing and k < split and splits_best.size() == 3 and int(splits_best[k]) >= 0:
				var d := ms - int(splits_best[k])
				time_text(("-" if d < 0 else "+") + HudClassic.t_ms(absi(d)), Vector2(p.x + 170, ry), 13,
						BLUE if d < 0 else Color.WHITE, true)
	for i in mini(lap_times.size(), 3):
		var k := lap_times.size() - 1 - i
		var col := accent if lap_times[k] == best_f else Color(1, 1, 1, 0.75)
		small("L%d" % (k + 1), p + Vector2(18, y + 22 * i), 13, col)
		time_text(RaceHud.fmt_time(lap_times[k]), p + Vector2(52, y + 22 * i), 13, col, true)


func _place_static(cv: CanvasItem, right_top: Vector2) -> void:
	var box := Rect2(right_top - Vector2(180, 0), Vector2(180, 84))
	cv.draw_rect(box, GLASS)
	cv.draw_rect(Rect2(box.position, Vector2(box.size.x, 3)), accent)
	small("POS", box.position + Vector2(14, 26), 14, CREAM, cv)


func _place(right_top: Vector2) -> void:
	var box := Rect2(right_top - Vector2(180, 0), Vector2(180, 84))
	var s := str(pos)
	text(s, box.position + Vector2(60, 68), 50, Color.WHITE)
	small("/%d" % cars, box.position + Vector2(64 + text_w(s, 50), 66), 20, CREAM)
