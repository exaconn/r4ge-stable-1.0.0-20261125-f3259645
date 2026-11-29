## The race's pause (FUN_80034f14; scenes/pause_box.tscn, edited in the scene): a 96 x 48 box at 112, 86 (PS1
## pixels, x 3 here), 3 x 3 cells of 32 x 16, each two semi-transparent (half) triangles, one red (0xff, 0x20, 0x20)
## and one white, their diagonal turned the other way on the middle row (0x8009f8f8: 2 0 3 1 / 0 1 2 3): red and
## white chevrons over the race (%Box, drawn here at its size); framed by grey 0x40 lines; the title above the items
## (%Title, %Item0-3: labels outlined dark, readable over the white triangles), one every 10 lines, the 8 x 8 cursor
## (%Cursor) in front of the selected one. One item more (OPTIONS) than the game's three: the box 10 lines taller.
class_name PauseBox
extends Control

const SCENE := "res://scenes/pause_box.tscn"
const ROW := 30.0                                # an item's line: 10 PS1 lines

var items: Array = []
var sel := 0
var _labels: Array[Label] = []
var _box_h := 0.0                                # the box's height for three items (the scene's)
var _cursor_dy := 0.0                            # the cursor's place from its item's label (the scene's)

@onready var _box: Control = %Box
@onready var _cursor: Control = %Cursor


static func make() -> PauseBox:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	for i in 4:
		_labels.append(get_node("%%Item%d" % i))
	_box_h = _box.size.y
	_cursor_dy = _cursor.position.y - _labels[0].position.y
	_box.draw.connect(_draw_box)


## The items and the selection shown (RaceHud.show_pause).
func refresh() -> void:
	_box.size.y = _box_h + maxi(items.size() - 3, 0) * ROW
	for k in _labels.size():
		var l := _labels[k]
		l.visible = k < items.size()
		if l.visible:
			l.text = items[k]
			l.add_theme_color_override("font_color", Color.WHITE if k == sel else Color(0.7, 0.7, 0.7))
	_cursor.visible = sel >= 0 and sel < items.size()
	if _cursor.visible:
		_cursor.position.y = _labels[sel].position.y + _cursor_dy
	_box.queue_redraw()


func _draw_box() -> void:
	var sz := _box.size
	var cw := sz.x / 3.0
	var ch := sz.y / 3.0
	for row in 3:
		var order: Array = [0, 1, 2, 3] if row == 1 else [2, 0, 3, 1]
		for col in 3:
			var p0 := Vector2(col * cw, row * ch)
			var corner := [p0, p0 + Vector2(cw, 0), p0 + Vector2(0, ch), p0 + Vector2(cw, ch)]
			_box.draw_colored_polygon(PackedVector2Array([corner[order[0]], corner[order[1]], corner[order[2]]]),
					Color(1.0, 0.125, 0.125, 0.5))
			_box.draw_colored_polygon(PackedVector2Array([corner[order[1]], corner[order[2]], corner[order[3]]]),
					Color(1, 1, 1, 0.5))
	_box.draw_rect(Rect2(Vector2.ZERO, sz), Color8(0x40, 0x40, 0x40), false, 3.0)
