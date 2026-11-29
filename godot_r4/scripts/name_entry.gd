## A player's name, typed in arcade style (not in the game): a small panel, the name on one line (SLOTS letters at
## most, a fixed pitch), a faint line under each place, the cursor's letter lit and underlined, blinking. Up / down
## change its letter (CHARS), left / right move the cursor, A (or Start) the next box / done on the last, B rubs out
## the letter before; the keyboard types (letters, digits, space, - . !), Backspace rubs out, Enter is done. `done(name)`: the name trimmed ("PLAYER" if empty). Over the screen in its own layer, its keys
## taken (nothing reaches the menus under it).
class_name NameEntry
extends CanvasLayer

signal done(name: String)

const SLOTS := 10
const CHARS := " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.!"
const BOX := Rect2(410, 290, 460, 130)
const PITCH := 30.0                              # the letters' advance
const FS := 34

var text := ""                                   # the letters typed (SLOTS at most)
var cursor := 0
var _title: String
var _root: Control
var _glow: GlowLayer
var _keys: KeysBar


static func make(title: String, start := "") -> NameEntry:
	var e := NameEntry.new()
	e._title = title
	e.text = start.to_upper().left(SLOTS)
	e.cursor = mini(e.text.length(), SLOTS - 1)
	return e


func _ready() -> void:
	layer = 30
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = MenuFont.theme()
	_root.draw.connect(_draw_root)
	add_child(_root)
	_glow = GlowLayer.new()
	_glow.draw_fn = func(g: GlowLayer): g.outline(BOX, false, 0.2)
	_root.add_child(_glow)
	_keys = KeysBar.new()
	_keys.set_keys("▲ ▼ letter   ·   ◀ ▶ move   ·   Ⓐ next   ·   START OK   ·   Ⓑ rub out")
	_root.add_child(_keys)


func _letter(i: int) -> String:
	return text[i] if i < text.length() else " "


func _set_letter(i: int, ch: String) -> void:
	while text.length() < i:
		text += " "
	text = text.left(i) + ch + text.substr(i + 1)


func _input(ev: InputEvent) -> void:
	var handled := true
	if ev is InputEventKey and ev.pressed:
		var k := ev as InputEventKey
		var u := char(k.unicode).to_upper() if k.unicode > 0 else ""
		if k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_finish()
		elif k.keycode == KEY_BACKSPACE:
			_rub_out()
		elif k.keycode == KEY_LEFT:
			cursor = maxi(cursor - 1, 0)
		elif k.keycode == KEY_RIGHT:
			cursor = mini(cursor + 1, SLOTS - 1)
		elif k.keycode == KEY_UP or k.keycode == KEY_DOWN:
			_step(1 if k.keycode == KEY_UP else -1)
		elif u != "" and CHARS.contains(u):
			_set_letter(cursor, u)
			cursor = mini(cursor + 1, SLOTS - 1)
			UiSound.cue(_root, UiSound.CURSOR)
		elif k.keycode == KEY_ESCAPE:
			_rub_out()
	elif ev.is_action_pressed("ui_left", true):
		cursor = maxi(cursor - 1, 0)
	elif ev.is_action_pressed("ui_right", true):
		cursor = mini(cursor + 1, SLOTS - 1)
	elif ev.is_action_pressed("ui_up", true):
		_step(1)
	elif ev.is_action_pressed("ui_down", true):
		_step(-1)
	elif ev.is_action_pressed("ui_accept") or ev.is_action_pressed("r4_menu"):
		if cursor == SLOTS - 1 or ev.is_action_pressed("r4_menu"):
			_finish()
		else:
			cursor += 1
			UiSound.cue(_root, UiSound.CURSOR)
	elif ev.is_action_pressed("ui_cancel"):
		_rub_out()
	elif not (ev is InputEventMouse):
		handled = ev is InputEventJoypadButton or ev is InputEventJoypadMotion
	else:
		handled = false
	if handled:
		_root.queue_redraw()
		get_viewport().set_input_as_handled()


func _step(d: int) -> void:
	var i := CHARS.find(_letter(cursor))
	_set_letter(cursor, CHARS[posmod(i + d, CHARS.length())])
	UiSound.cue(_root, UiSound.CURSOR)


## B / Backspace: the letter before the cursor (or under it on the last box) rubbed out, the cursor back on it.
func _rub_out() -> void:
	if _letter(cursor) == " " and cursor > 0:
		cursor -= 1
	_set_letter(cursor, " ")
	UiSound.cue(_root, UiSound.CANCEL)


func _finish() -> void:
	var n := text.strip_edges()
	UiSound.cue(_root, UiSound.DECIDE)
	done.emit(n if n != "" else "PLAYER")
	queue_free()


func _process(_delta: float) -> void:
	_root.queue_redraw()   # the cursor blinks


func _draw_root() -> void:
	var font := MenuFont.bold()
	_root.draw_rect(Rect2(Vector2.ZERO, Vector2(1280, 720)), Color(0, 0, 0, 0.7))
	_root.draw_rect(BOX, Color8(0x4a, 0x4a, 0x4a, 235))
	_centre(font, _title, BOX.position.y + 40, 22, GlowLayer.CREAM)
	var x0 := BOX.get_center().x - PITCH * SLOTS / 2.0
	var base := BOX.position.y + 98
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.5
	for i in SLOTS:
		var cx := x0 + (i + 0.5) * PITCH
		var on := i == cursor
		var ch := _letter(i)
		if ch != " ":
			var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
			_root.draw_string(font, Vector2(cx - w / 2.0, base), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FS,
					GlowLayer.colour(true) if on else Color.WHITE)
		var line := GlowLayer.colour(true) if on and blink else Color(1, 1, 1, 0.25)
		_root.draw_line(Vector2(cx - PITCH * 0.36, base + 8), Vector2(cx + PITCH * 0.36, base + 8), line, 3.0 if on else 1.5)


func _centre(font: Font, s: String, y: float, fs: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_root.draw_string(font, Vector2(640 - w / 2.0, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
