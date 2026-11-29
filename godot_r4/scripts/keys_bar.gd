## The menus' keys bar, as the game's menus have it at the bottom of the screen ("| Directional Buttons : Select |
## ... |"): the page's keys between bars over a line (set_keys: parts apart by "   ·   ", the pad's buttons as
## PadIcons glyphs). The same band at the top of the screen (top = true, the line under it) for a page's
## information (the Grand Prix's choices, its "*Mode : Comment"). Shared by the Grand Prix, Time Attack and Debug
## (Extra Trial) menus; their buttons have their words alone. The bottom bar's keys at the right of the screen (the
## menus' Wait, MenuWait, the rightmost), the top band's at the left; the other text (set_keys `other`) on the
## right of the top band. On the left of the bottom bar (`music`: every menu's but the Grand Prix's) the song the
## menus play (song_source, Main) after a small equaliser moved by it (MusicEq), nothing while none plays.
class_name KeysBar
extends Control

const Y := 676.0                                 # the line of the bottom bar
const TOP_Y := 44.0                              # the line of the top band
const SIZE := 17

## The band at the top of the screen (set in a scene: the text moved there).
@export var top := false:
	set(v):
		top = v
		if _text:
			_text.position = Vector2(40, 10.0 if top else Y + 8.0)
var _text: RichTextLabel
var _right: RichTextLabel                        # the other text: the top band's right, the bottom bar's song
## The menus' song now ("" none; Main: the main menu's playlist while it plays), read every frame by the bottom bars.
## (Main sets it and takes it back on leaving: a static lambda outliving its script crashed the exit)
static var song_source := Callable()
var music := true                                # the bottom bar's song shown (the Grand Prix's: not)
var _eq := MusicEq.new()
var _song := "~"                                 # the song shown ("~": not yet)
var _keys_text := ""
var _other := ""


func _init(at_top := false) -> void:
	top = at_top
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text = _label()
	_text.position = Vector2(40, 10.0 if top else Y + 8.0)
	_right = _label()
	_right.position = Vector2(40, 10.0 if top else Y + 8.0)
	_eq.position = Vector2(40.0, Y + 10.0)
	_eq.visible = false
	add_child(_eq)


func _label() -> RichTextLabel:
	var t := RichTextLabel.new()
	t.size = Vector2(1200, 32)
	t.fit_content = true
	t.scroll_active = false
	t.add_theme_font_override("normal_font", MenuFont.regular())
	t.add_theme_font_size_override("normal_font_size", 18)
	t.add_theme_color_override("default_color", GlowLayer.CREAM)
	t.add_theme_color_override("font_outline_color", Color.BLACK)
	t.add_theme_constant_override("outline_size", 6)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t


## "a   ·   b" -> "|   a   |   b   |" (nothing: an empty bar). `other`: the top band's text on the right, the
## bottom bar's on the left.
func set_keys(text: String, other := "") -> void:
	_keys_text = text
	_other = other
	_apply()


func _apply() -> void:
	PadIcons.fill(_text, _bars(_keys_text), HORIZONTAL_ALIGNMENT_LEFT if top else HORIZONTAL_ALIGNMENT_RIGHT, SIZE)
	if top:
		_right.position = Vector2(40, 10.0)
		PadIcons.fill(_right, _bars(_other), HORIZONTAL_ALIGNMENT_RIGHT, SIZE)
		return
	# the song from the screen's edge after its equaliser: no bar before it
	var song := _song if music and _song != "~" else ""
	_eq.visible = song != ""
	_right.position = Vector2(40.0 + MusicEq.WIDTH + 10.0, Y + 8.0)
	PadIcons.fill(_right, _bars(song).trim_prefix("|   ") if song != "" else "", HORIZONTAL_ALIGNMENT_LEFT, SIZE)


func _process(_delta: float) -> void:
	if top or not music or not is_visible_in_tree():
		return
	var s: String = song_source.call() if song_source.is_valid() else ""
	if s != _song:
		_song = s
		_apply()


func _bars(text: String) -> String:
	var parts := text.split("   ·   ", false)
	return "|   " + "   |   ".join(parts) + "   |" if not parts.is_empty() else ""


func _draw() -> void:
	var c := GlowLayer.colour(false) * 0.7
	var y := TOP_Y if top else Y
	# the line, with a soft glow round it
	for g in [[7.0, 0.12], [3.0, 0.3], [1.2, 1.0]]:
		var cc: Color = c * g[1]
		cc.a = g[1]
		draw_line(Vector2(30, y), Vector2(1250, y), cc, float(g[0]))
