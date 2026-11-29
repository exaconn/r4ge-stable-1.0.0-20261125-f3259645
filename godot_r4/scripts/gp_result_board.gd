## The Grand Prix's race result as the game's result page ("*Mode : Result"): over a header (the mode on the left,
## the chevrons and REAL RACING ROOTS '99 on the right, the heat, race and course under it) a split-flap board of
## COLS cells a row: a row of chequered flags (white to red), RESULT, the place, CONGRATULATIONS!!! / YOU QUALIFIED!
## (or the reason it is not), each lap's time (the best one red), a dashed row, the TOTAL. Each row starts with
## its mark. The rows come up one after the other (ROW_STEP frames apart), each cell flipping through letters for a
## while before it stops on its own (FLIP + COL_STEP x its column), at 60 Hz.
## As the game's board (captures/result.png), a dot-matrix display: each cell a dark navy box in a grey frame, its
## letter 7 x 9 dots in lines of light (LedFont), the unlit lines faint; the top row's chevron flags lit white to
## red, the red running along them to the right (WAVE_S a pass).
## The board's place, the cells' spacing, the timing and the colours are exported (set on the menu scenes' board).
class_name GpResultBoard
extends Control

const FPS := 60.0
const COLS := 21
@export var BOARD := Rect2(250, 168, 780, 410)
@export var GAP := 4.0
@export var ROW_STEP := 8
@export var FLIP := 12
@export var COL_STEP := 1
const FLAPS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!'\"-"
@export var INK := Color(0.78, 0.86, 0.95)
@export var RED := Color(1.0, 0.16, 0.12)
@export var PALE := Color(1.0, 0.86, 0.86)  # the flags away from the red
@export var CELL_BG := Color(0.02, 0.025, 0.07)
@export var UNLIT := Color(0.08, 0.09, 0.15)
@export var FRAME := Color(0.27, 0.28, 0.3)
@export var WAVE_S := 1.6

var rows: Array = []                             # [text (from column 1), colour, kind]: kind 0 text, 1 flags, 2 dashes
var heading := ""
var t := 0
var _acc := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func fmt(ms: int) -> String:
	ms = maxi(ms, 0)
	return "%02d'%02d\"%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]


## The board of a race: its heading, the place (0: left before the finish), passed or not and why, the record (1st
## under the car's target time), the laps' and total times (ms); `target`: the car's target time for this race (ms,
## -1 none), added under the total with the gap to it (not in the game, which keeps it hidden).
func setup(head: String, place: int, passed: bool, record: bool, why: String, laps: Array, total: int,
		target := -1) -> void:
	var lines: Array[String] = [place_text(place) + ("   RECORD!" if record and place > 0 else "")]
	if passed:
		lines.append_array(["CONGRATULATIONS!!!", "YOU QUALIFIED!"])
	else:
		lines.append("SORRY...")
		lines.append_array(Array(why.split("\n")))
	setup_lines(head, lines, laps, total)
	if target > 0:
		rows.append(["TARGET " + fmt(target), INK, 0])
		if total >= 0 and place > 0:
			var under := total < target
			rows.append([("-" if under else "+") + fmt(absi(total - target)) + (" UNDER!" if under else " OVER"),
					RED if under else INK, 0])


## "1st", "2nd"... ("RETIRED" for 0: left before the finish).
static func place_text(place: int) -> String:
	if place <= 0:
		return "RETIRED"
	return "%d%s" % [place, "st" if place == 1 else ("nd" if place == 2 else ("rd" if place == 3 else "th"))]


## The board of any race (the time attack's, the Extra Trial's): RESULT, then `lines`, the laps and the total.
func setup_lines(head: String, lines: Array, laps: Array, total: int) -> void:
	heading = head
	rows = [["", INK, 1], ["RESULT", INK, 0]]
	for l in lines:
		rows.append([String(l), INK, 0])
	if laps.size() <= 4:
		rows.append(["", INK, 0])
	var best: int = laps.min() if not laps.is_empty() else -1
	for i in laps.size():
		var lap: String = ("LAP%d" % (i + 1)).rpad(6)
		rows.append([lap + fmt(laps[i]), RED if laps[i] == best and laps.size() > 1 else INK, 0])
	rows.append(["", INK, 2])
	rows.append(["TOTAL " + (fmt(total) if total >= 0 else "--'--\"---"), INK, 0])
	t = 0
	_rng.seed = 7


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_acc += delta * FPS
	while _acc >= 1.0:
		_acc -= 1.0
		t += 1
	queue_redraw()


## The frame the cell (row r, column c) stops flipping at; before its row starts it is blank.
func _stops(r: int, c: int) -> int:
	return r * ROW_STEP + FLIP + c * COL_STEP


func _draw() -> void:
	var font := MenuFont.bold()
	# the header
	draw_string(font, Vector2(100, 46), "*Mode : Result", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color.WHITE)
	var title := "REAL RACING ROOTS '99"
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	draw_string(font, Vector2(1180 - tw, 46), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	var icon := GpHeatCard.chevron_icon()
	if icon:
		draw_texture_rect(icon, Rect2(Vector2(1180 - tw - 58, 22), Vector2(48, 28)), false)
	var lc := GlowLayer.colour(false) * 0.8
	lc.a = 1.0
	draw_line(Vector2(80, 60), Vector2(1200, 60), lc, 2.0)
	var hw := font.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	draw_string(font, Vector2(640 - hw / 2.0, 112), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
	# the board
	var n := rows.size()
	var cw := (BOARD.size.x - GAP * (COLS - 1)) / COLS
	var ch := minf((BOARD.size.y - GAP * (n - 1)) / n, cw * 0.95)
	var fs := int(ch * 0.78)
	for r in n:
		var row: Array = rows[r]
		var y := BOARD.position.y + r * (ch + GAP)
		for c in COLS:
			var cell := Rect2(BOARD.position.x + c * (cw + GAP), y, cw, ch)
			_cell(cell, r, c, row, font, fs)


func _cell(cell: Rect2, r: int, c: int, row: Array, _font: Font, _fs: int) -> void:
	draw_rect(cell, CELL_BG)
	draw_rect(cell.grow(-1.0), FRAME, false, 2.0)
	var dots := Rect2(cell.position + cell.size * Vector2(0.1, 0.09), cell.size * Vector2(0.8, 0.82))
	var start := r * ROW_STEP
	var col: Color = row[1]
	var ch := ""
	var ink := col
	if t >= start:
		var settled := t >= _stops(r, c)
		match int(row[2]):
			1:
				# the chevron flags: pale to red across, the red running along them to the right
				if settled:
					ch = LedFont.FLAG
					var run := fposmod(float(t) / FPS / WAVE_S - float(c) / COLS, 1.0)
					ink = PALE.lerp(RED, clampf(0.35 * float(c) / (COLS - 1) + pow(run, 3.0), 0.0, 1.0))
			2:
				if settled:
					ch = "-"
			_:
				if c == 0:
					if settled:
						ch = LedFont.MARK
				else:
					var text: String = row[0]
					var final := text[c - 1] if c - 1 < text.length() else " "
					if settled:
						ch = final
					elif final != " " or (t / 3) % 2 == 0:
						ch = FLAPS[(_rng.randi() + r * 7 + c * 13) % FLAPS.length()]
						ink = col * Color(1, 1, 1, 0.55)
	LedFont.draw_char(self, dots, ch, ink, UNLIT)
