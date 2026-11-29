## The "classic" race HUD (OPTIONS > Game > HUD): the game's own (captures/hud-classic.png), rebuilt sharp with a
## font of the same kind (Orbitron, wide and square like the game's HUD digits, white with a grey outline) and
## shapes instead of its pictures (R4.BIN 0658: the HUD sheet, TIM 4, and the tachometer, TIM 26):
## - top left, in a race RANK and the place over the cars (captures/hud-classic-race.png); in the time attack
##   SECTOR: this lap's time at each third (the record lap's beaten: blue), the one being driven running (the middle
##   of the screen keeps nothing: RaceHud's split times are left out);
## - top right, RECORD: F (the course's race record) and each lap of this race (1:, 2:...; the best yellow), the
##   times in a column, their digits each as wide (HudGauges.tab_text: a running time keeps its place);
## - bottom left, over the car's lines, the course's map (its path), the player a red dot, the rivals white;
## - bottom right, the tachometer: 40 bars round from 0 to 10 x 1000 rpm (the game's picture: grey, red from 8), every
##   fourth longer inwards, a red needle on the revs, its numbers, x1000rpm by the 10; under it the speed on three
##   digits and km/h, the gear small above them, in its box (yellow) under the "rpm". Headlights on: the dial lit, its
##   light (the bars with a lit edge, the needle, the numbers, the gear's digit) blurred (HudBloom).
class_name HudClassic
extends HudGauges

const FONT := "res://data/fonts/Orbitron.ttf"
const INK := Color(1.0, 1.0, 1.0)
const EDGE := Color(0.32, 0.33, 0.36)            # the digits' grey outline
const RED := Color(0.92, 0.18, 0.14)
const GEAR_INK := Color(1.0, 0.78, 0.12)
## The tachometer: BARS bars from A0 round the top to A1 (radians, screen: clockwise), between the radii.
const BARS := 40
const A0 := deg_to_rad(158.0)
const A1 := deg_to_rad(358.0)
const R_OUT := 104.0
const R_IN := 78.0
const TICK := 8.0                                # every fourth bar (the thousands) this much longer, inwards
const BAR_W := 0.2                               # a bar's half width, of the step between two
const NEEDLE := R_IN + 15.0                      # the needle's length, its tip in the bars
const NUM_FS := 15                               # the dial's numbers
const RPM_FS := 12                               # x1000rpm
const SPEED_RIGHT := 122.0                       # the speed's right end from the dial's centre
const HALO := 3                                  # the bars' light: soft layers round each
const HALO_STEP := 0.8                           # ... each this much larger than the one in it
const MAP := Vector2(170, 136)                    # the map's box, bottom left
const BLUE := Color(0.45, 0.72, 1.0)

var _font: FontVariation


func _init() -> void:
	super._init()
	_font = FontVariation.new()
	_font.base_font = load(FONT)
	_font.variation_opentype = {"wght": 900}


## `s` with the game's look: white, a grey outline; `align` within `width` from `p` (the baseline).
func say(s: String, p: Vector2, fs: int, col := INK, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0,
		ci: CanvasItem = null) -> void:
	if ci == null:
		ci = self
	ci.draw_string_outline(_font, p, s, align, width, fs, maxi(4, fs / 6), EDGE)
	ci.draw_string(_font, p, s, align, width, fs, col)


func say_w(s: String, fs: int) -> float:
	return str_w(_font, s, fs)


## A time with the game's look, its digits each as wide (tab_text).
func say_t(s: String, p: Vector2, fs: int, col := INK) -> void:
	tab_text(_font, s, p, fs, col, maxi(4, fs / 6), EDGE)


## m'ss"mmm (the game's), from frames.
static func t(frames: int) -> String:
	if frames < 0:
		return "-'--\"---"
	var ms := frames * 1000 / R4.TICK_HZ
	return "%d'%02d\"%03d" % [ms / 60000, ms / 1000 % 60, ms % 1000]


static func t_ms(ms: int) -> String:
	return "-'--\"---" if ms < 0 else "%d'%02d\"%03d" % [ms / 60000, ms / 1000 % 60, ms % 1000]


## The still parts: the captions (RANK or SECTOR and its 1: 2: 3:, RECORD, F: and the laps' numbers), the dial's bars
## (lighter with the headlights), its numbers and x1000rpm; drawn before what _draw draws, nothing of theirs touches.
func draw_static(cv: CanvasItem) -> void:
	if pos > 0:
		say("RANK", Vector2(28, 52), 40, INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, cv)
	elif not grand_prix:
		say("SECTOR", Vector2(28, 52), 40, INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, cv)
		for k in 3:
			say("%d:" % (k + 1), Vector2(40, 90 + k * 30), 22, INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, cv)
	var right := size.x - 28
	var tx := right - tab_w(_font, "0'00\"000", 26)
	var lx := tx - say_w("F: ", 26)
	say("RECORD", Vector2(right - 280, 52), 40, INK, HORIZONTAL_ALIGNMENT_RIGHT, 280, cv)
	say("F:", Vector2(lx, 90), 26, INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, cv)
	# (BEST LAP: the last ENDLESS_ROWS laps, numbered from the first of them)
	for i in _rows():
		say("%d:" % (i + 1 + _first_row()), Vector2(lx + 2, 124 + i * 28), 22, INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, cv)
	var c := _centre()
	for i in BARS:
		var quad := _bar(c, i)
		var col := RED if i >= 32 else Color(0.86, 0.86, 0.86)
		if glow:
			col = col.lerp(Color.WHITE, 0.15)
		cv.draw_colored_polygon(quad, col)
		var outline := quad.duplicate()
		outline.append(quad[0])
		cv.draw_polyline(outline, Color(EDGE, 0.9), 1.0, true)
	for k in 11:
		say(str(k), _number_at(c, k), NUM_FS, RED if k >= 8 else INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, cv)
	# x1000rpm by the 10, close to the bars (as the game's)
	say("x1000rpm", _rpm_at(c), RPM_FS, INK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, cv)


func _draw() -> void:
	refresh_static([size, glow, pos > 0, grand_prix, laps, _first_row()])
	if pos > 0:
		# top left: RANK, the place | the cars
		var ps := str(pos)
		say(ps, Vector2(32, 124), 66)
		var x := 40 + say_w(ps, 66)
		draw_line(Vector2(x, 76), Vector2(x, 124), INK, 4.0)
		draw_line(Vector2(x, 76), Vector2(x, 124), EDGE, 1.0)
		say(str(cars), Vector2(x + 12, 124), 40)
	elif not grand_prix:
		# top left: SECTOR, this lap's time at each third
		for k in 3:
			var txt := "-'--\"---"
			var col := INK
			if racing and splits_now.size() == 3 and k <= split:
				var ms := int(splits_now[k]) if k < splits_now.size() else -1
				txt = t_ms(ms)
				if k < split and splits_best.size() == 3 and ms < int(splits_best[k]):
					col = BLUE
			say_t(txt, Vector2(40 + say_w("0: ", 22), 90 + k * 30), 22, col)
	# top right: RECORD, the race record and this race's laps (the captions: draw_static)
	# (a column: the labels, then the times from one x, left-aligned)
	var tx := size.x - 28 - tab_w(_font, "0'00\"000", 26)
	# (BEST LAP: the lap record in place of the race record)
	say_t(t_ms(record_lap if endless else record_total), Vector2(tx, 90), 26)
	var shown := lap_times.duplicate()
	if racing:
		shown.append(lap_f)
	shown = shown.slice(_first_row())
	for i in _rows():
		var li := i + _first_row()
		var txt := t(shown[i]) if i < shown.size() else "-'--\"---"
		var col := GEAR_INK if li < lap_times.size() and lap_times[li] == best_f and lap_times.size() > 1 else INK
		say_t(txt, Vector2(tx, 124 + i * 28), 22, col)
	# the map over the car's two lines (RaceHud's, bottom left)
	_map(Rect2(Vector2(24, size.y - MAP.y - 92), MAP))
	_tach(_centre())


const ENDLESS_ROWS := 3


## The laps listed on the right: the race's, or (BEST LAP) the last ENDLESS_ROWS ones.
func _rows() -> int:
	return mini(laps, ENDLESS_ROWS) if endless else laps


## The first lap listed (0-based): BEST LAP, the one ENDLESS_ROWS - 1 before the lap being driven.
func _first_row() -> int:
	return maxi(lap - ENDLESS_ROWS, 0) if endless else 0


func _centre() -> Vector2:
	return Vector2(size.x - 160.0, size.y - 142.0)


## The course's path (CourseMap), white with a grey edge; the rivals white dots, the player red.
func _map(box: Rect2) -> void:
	var pts := map_path(box, INK, EDGE, 3.5, 7.0)
	if pts.size() < 2:
		return
	for sg in rival_segs:
		draw_circle(pts[clampi(int(sg), 0, pts.size() - 1)], 4.0, INK)
	var me := pts[clampi(car_seg, 0, pts.size() - 1)]
	draw_circle(me, 7.0, EDGE)
	draw_circle(me, 5.0, RED)


## The tachometer (0658 TIM 26 rebuilt, with the needle of the game's HUD): the bars, red from 8; the needle on
## the revs; the numbers inside; x1000rpm; under it the speed and the gear.
func _tach(c: Vector2) -> void:
	# (the bars, numbers and x1000rpm: draw_static; the needle: draw_top, over the bars' light)
	# the speed under the dial, km/h, its baseline on the car's second line (RaceHud's, bottom left); the gear small
	# above them on the right, in its box
	var sp := "%03d" % mini(kmh, 999)
	var y := size.y - 30.0
	var unit_w := say_w("km/h", 20)
	say(sp, Vector2(c.x + SPEED_RIGHT - unit_w - 6 - say_w(sp, 46), y), 46)
	say("km/h", Vector2(c.x + SPEED_RIGHT - unit_w, y), 20)
	# the gear under the "rpm" of x1000rpm, its middle on the word's
	var box := _gear_box(c)
	draw_rect(box, Color(0.06, 0.06, 0.07, 0.85))
	draw_rect(box, EDGE, false, 2.0)
	var g := str(gear)
	draw_string(_font, _gear_at(c, g), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GEAR_INK)
	if manual:
		say("M", Vector2(box.position.x - 18, box.end.y - 6), 12, GEAR_INK)


## The gear's box, under the "rpm" of x1000rpm (its middle on the word's), and its digit's baseline.
func _gear_box(c: Vector2) -> Rect2:
	var rpm_x := _rpm_at(c).x + say_w("x1000", RPM_FS) + say_w("rpm", RPM_FS) / 2.0
	return Rect2(rpm_x - 13, c.y + 32, 26, 32)


func _gear_at(c: Vector2, g: String) -> Vector2:
	var box := _gear_box(c)
	return Vector2(box.get_center().x - say_w(g, 22) / 2.0, box.end.y - 8)


## Bar i's quad round `c`: R_IN to R_OUT, every fourth from TICK further in; `grow` units larger all round.
func _bar(c: Vector2, i: int, grow := 0.0) -> PackedVector2Array:
	var step := (A1 - A0) / BARS
	var a := A0 + step * (i + 0.5)
	var ri := R_IN - (TICK if i % 4 == 0 else 0.0) - grow
	var ro := R_OUT + grow
	var half := step * BAR_W + grow / ((ri + ro) / 2.0)
	return PackedVector2Array([c + Vector2.from_angle(a - half) * ri, c + Vector2.from_angle(a - half) * ro,
			c + Vector2.from_angle(a + half) * ro, c + Vector2.from_angle(a + half) * ri])


## Bar i's light: the bar itself and round it a thin lit edge (HALO layers, each HALO_STEP larger, added), blurred
## again by the bloom.
func _bar_light(cv: CanvasItem, c: Vector2, i: int) -> void:
	var col := RED if i >= 32 else Color(0.9, 0.9, 0.85)
	for g in HALO:
		cv.draw_colored_polygon(_bar(c, i, HALO_STEP * (g + 1)), HudBloom.hot(col, 0.15))
	cv.draw_colored_polygon(_bar(c, i), HudBloom.hot(col, 0.8))


## Where the dial's number k (0 to 10) is written (its baseline's left end).
func _number_at(c: Vector2, k: int) -> Vector2:
	var a := A0 + (A1 - A0) * k / 10.0
	return c + Vector2.from_angle(a) * (R_IN - TICK - 14.0) + Vector2(-say_w(str(k), NUM_FS) / 2.0, 6)


func _rpm_at(c: Vector2) -> Vector2:
	return Vector2(c.x + 19, c.y + 26)


## The needle, red, from the hub into the bars: over the HUD's light (RaceHud draws it after HudBloom).
func draw_top(cv: CanvasItem) -> void:
	var c := _centre()
	var na := A0 + (A1 - A0) * clampf(rpm / 10000.0, 0.0, 1.0)
	var tip := c + Vector2.from_angle(na) * NEEDLE
	var tail := c - Vector2.from_angle(na) * 10.0
	cv.draw_line(tail, tip, Color(0, 0, 0, 0.6), 7.0, true)
	cv.draw_line(tail, tip, RED, 4.0, true)
	cv.draw_circle(c, 7.0, EDGE)
	cv.draw_circle(c, 4.0, Color(0.85, 0.85, 0.85))


## The dial's light (headlights on), baked (HudBloom): the numbers and x1000rpm (their blur alone), the bars round the centre; the
## needle pointing right from the hub, turned to the revs each frame; the gear's digit (each its own sprite, the digit
## itself lit with its blur: a thin glyph's blur alone hardly showed). Not the speed.
func bloom_sprites(hb: HudBloom) -> void:
	var r := R_OUT + 30.0
	hb.add_sprite("dial_text", Rect2(-r, -r, r * 2.0, r * 2.0), func(cv: CanvasItem):
		for k in 11:
			cv.draw_string(_font, _number_at(Vector2.ZERO, k), str(k), HORIZONTAL_ALIGNMENT_LEFT, -1, NUM_FS,
					HudBloom.hot(RED if k >= 8 else INK, 0.4))
		cv.draw_string(_font, _rpm_at(Vector2.ZERO), "x1000rpm", HORIZONTAL_ALIGNMENT_LEFT, -1, RPM_FS,
				HudBloom.hot(INK, 0.35)), true)
	hb.add_sprite("dial", Rect2(-r, -r, r * 2.0, r * 2.0), func(cv: CanvasItem):
		for i in BARS:
			_bar_light(cv, Vector2.ZERO, i))
	hb.add_sprite("needle", Rect2(-16, -8, NEEDLE + 24, 16), func(cv: CanvasItem):
		cv.draw_line(Vector2(-10, 0), Vector2(NEEDLE, 0), HudBloom.hot(RED), 4.0, true))
	for d in 10:
		hb.add_sprite("gear%d" % d, Rect2(-4, -22, say_w(str(d), 22) + 8, 28), func(cv: CanvasItem):
			cv.draw_string(_font, Vector2.ZERO, str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HudBloom.hot(GEAR_INK, 0.7)))


func draw_bloom(hb: HudBloom, cv: CanvasItem) -> void:
	var c := _centre()
	hb.put(cv, "dial_text", c)
	hb.put(cv, "dial", c)
	hb.put(cv, "needle", c, A0 + (A1 - A0) * clampf(rpm / 10000.0, 0.0, 1.0))
	var g := str(gear)
	if g.length() == 1 and g.is_valid_int():
		hb.put(cv, "gear" + g, _gear_at(c, g))


## The same light drawn whole each frame (HudBloom live).
func draw_bloom_live(cv: CanvasItem) -> void:
	var c := _centre()
	for k in 11:
		cv.draw_string(_font, _number_at(c, k), str(k), HORIZONTAL_ALIGNMENT_LEFT, -1, NUM_FS,
				HudBloom.hot(RED if k >= 8 else INK, 0.4))
	cv.draw_string(_font, _rpm_at(c), "x1000rpm", HORIZONTAL_ALIGNMENT_LEFT, -1, RPM_FS, HudBloom.hot(INK, 0.35))
	for i in BARS:
		_bar_light(cv, c, i)
	var na := A0 + (A1 - A0) * clampf(rpm / 10000.0, 0.0, 1.0)
	cv.draw_line(c - Vector2.from_angle(na) * 10.0, c + Vector2.from_angle(na) * NEEDLE, HudBloom.hot(RED), 4.0, true)
	var g := str(gear)
	cv.draw_string(_font, _gear_at(c, g), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HudBloom.hot(GEAR_INK, 0.7))


func bloom_rect() -> Rect2:
	return Rect2(_centre() - Vector2(R_OUT + 110, R_OUT + 110), Vector2(R_OUT + 110, R_OUT + 110) * 2.0)
