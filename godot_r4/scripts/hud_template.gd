## The "template" race HUD: a skeleton to start a new style from (copy this file, rename the class, add it to
## Settings.HUD_STYLES, RaceHud's choice of _gauges and the options' HUD list). Not offered in the options: tried by
## the test (tests/hud_gear_test.gd -- --style=template).
## Every function here is a HudGauges hook, all optional; the race's values are in HudGauges' vars, set each frame
## (feed): kmh, gear, manual, rpm, glow (headlights on), lap, laps, pos, cars, time_f, lap_f, best_f, lap_times,
## splits_now, record_lap, course, car_seg, rival_segs. HUD units: the HUD's own size (1280 x 720, or a VS view's),
## laid out from its corners (`size`).
## Layers, back to front: draw_static (still parts) and the map, _draw (what moves), the light (HudBloom: baked from
## bloom_sprites, laid by draw_bloom; or live: draw_bloom_live), draw_top.
class_name HudTemplate
extends HudGauges

const MAIN := Color(1, 1, 1)
const HOT := Color(0.95, 0.16, 0.12)       # the revs from RED_AT
const GLASS := Color(0.02, 0.02, 0.03, 0.55)
const TRACK := Color(1, 1, 1, 0.12)
const R := 80.0                            # the dial's ring
const A0 := 0.75 * PI                      # the ring from bottom left round the top to bottom right
const SWEEP := 1.5 * PI
const RED_AT := 0.8
const MAP := Vector2(176, 132)

var _font: FontVariation


func _init() -> void:
	super._init()
	_font = RaceHud.orbitron(800)


func _centre() -> Vector2:
	return Vector2(size.x - 130.0, size.y - 128.0)


## The revs' angle on the ring (0 to 10 000).
func _rev_angle() -> float:
	return A0 + SWEEP * clampf(rpm / 10000.0, 0.0, 1.0)


## What moves, each redraw. refresh_static's key: what the still parts depend on (the HUD's size first).
func _draw() -> void:
	refresh_static([size, pos > 0])
	var c := _centre()
	ring(c, R, A0, _rev_angle(), 8.0, HOT if rpm >= RED_AT * 10000 else MAIN)
	draw_string(_font, c + Vector2(-60, 14), str(kmh), HORIZONTAL_ALIGNMENT_CENTER, 120, 36, MAIN)
	draw_string(_font, c + Vector2(-20, R - 4), ("M" if manual else "") + str(gear), HORIZONTAL_ALIGNMENT_CENTER, 40,
			20, MAIN)
	draw_string(_font, Vector2(24, 44), "LAP %d / %d" % [lap, laps], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MAIN)
	tab_text(_font, RaceHud.fmt_time(time_f), Vector2(24, 80), 28, MAIN)
	if pos > 0:
		draw_string(_font, Vector2(size.x - 224, 44), "%d / %d" % [pos, cars], HORIZONTAL_ALIGNMENT_RIGHT, 200, 28,
				MAIN)
	minimap(Rect2(Vector2(24, size.y - MAP.y - 104), MAP).grow(-14), MAIN, Color(0, 0, 0, 0.6), Color(1, 1, 1, 0.9),
			HOT, 2.5)


## The still parts (drawn again only when refresh_static's key changes): the dial's glass and the ring's track.
func draw_static(cv: CanvasItem) -> void:
	var c := _centre()
	cv.draw_circle(c, R + 16.0, GLASS)
	ring(c, R, A0, A0 + SWEEP, 8.0, TRACK, cv)


## Over the light: nothing here (the modern HUD draws its gear's digit there).
func draw_top(_cv: CanvasItem) -> void:
	pass


## The light's pieces, baked once (each round its own origin, HudBloom.hot colours: above 1, they bloom): the whole
## ring; draw_bloom shows it up to the revs (put_arc).
func bloom_sprites(hb: HudBloom) -> void:
	hb.add_sprite("ring", Rect2(-R - 8.0, -R - 8.0, (R + 8.0) * 2.0, (R + 8.0) * 2.0), func(cv: CanvasItem):
		cv.draw_arc(Vector2.ZERO, R, A0, A0 + SWEEP, 64, HudBloom.hot(MAIN, 0.6), 8.0, true))


## The light each frame: the baked pieces laid where they go (HUD units).
func draw_bloom(hb: HudBloom, cv: CanvasItem) -> void:
	hb.put_arc(cv, "ring", _centre(), A0, _rev_angle())


## The same light drawn whole each frame (OPTIONS > Video "HUD bloom" live: to check the baked one against).
func draw_bloom_live(cv: CanvasItem) -> void:
	cv.draw_arc(_centre(), R, A0, _rev_angle(), 48, HudBloom.hot(MAIN, 0.6), 8.0, true)


## Where the live light is rendered: the dial and the blur's reach.
func bloom_rect() -> Rect2:
	return Rect2(_centre() - Vector2(R + 90, R + 90), Vector2(R + 90, R + 90) * 2.0)
