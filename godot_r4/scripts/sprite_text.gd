## The words of a menu screen's sprite page written again with the menu font (MenuFont), over the ink of the
## game's letters: each line of a sprite (its rows with ink, split at the blank rows) gets its text stretched over
## the line's ink box, its height the font's cap height and its baseline at the box's foot.
class_name SpriteText
extends RefCounted

const CAP := 0.7                     # the menu font's cap height (of its size)
const INK := 0.35                    # brightness of a texel with ink

var _img: Image
var _boxes := {}                     # u, v -> the ink boxes of its lines (sheet pixels)


func _init(sheet: Texture2D) -> void:
	_img = sheet.get_image()


## Draws `lines` (an Array of String) for the sprite `src` of the sheet drawn at `at`, a texel `px` big.
func draw(ci: CanvasItem, lines: Array, src: Rect2, at: Vector2, px: Vector2, col: Color) -> void:
	var key := Vector2i(src.position)
	if not _boxes.has(key):
		_boxes[key] = _lines(Rect2i(src))
	var boxes: Array = _boxes[key]
	for i in mini(lines.size(), boxes.size()):
		var r: Rect2i = boxes[i]
		fit(ci, lines[i], Rect2(at + Vector2(r.position - key) * px, Vector2(r.size) * px), col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A string stretched over rectangle r (screen: its cap height, its width); the caller resets the transform.
static func fit(ci: CanvasItem, text: String, r: Rect2, col: Color) -> void:
	var font := MenuFont.bold()
	var fs := maxi(int(round(r.size.y / CAP)), 6)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if w <= 0.0:
		return
	ci.draw_set_transform(Vector2(r.position.x, r.end.y), 0.0, Vector2(r.size.x / w, 1.0))
	ci.draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _ink(x: int, y: int) -> bool:
	return _img.get_pixel(x, y).v > INK


## The lines of letters in a region: rows with ink, split at the blank rows, each with its columns' extent.
func _lines(src: Rect2i) -> Array:
	var out: Array = []
	var top := -1
	for y in range(src.position.y, src.end.y + 1):
		var any := false
		if y < src.end.y:
			for x in range(src.position.x, src.end.x):
				if _ink(x, y):
					any = true
					break
		if any and top < 0:
			top = y
		elif not any and top >= 0:
			var x0 := src.end.x
			var x1 := src.position.x
			for yy in range(top, y):
				for x in range(src.position.x, src.end.x):
					if _ink(x, yy):
						x0 = mini(x0, x)
						x1 = maxi(x1, x + 1)
			if y - top >= 3:
				out.append(Rect2i(x0, top, x1 - x0, y - top))
			top = -1
	return out
