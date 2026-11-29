## The title's chevrons of the menu sprite sheets (sprites at 0, 0 and 32, 0 of the truck's captions and of the Grand
## Prix rules' sheet, 32 x 108 each), drawn as shapes at the screen's resolution instead of the sheet's pixels blown
## up: the zigzag of ressources/RRR99.svg (its first chevron, the curves flattened), in the cell's 0..1. Sprite 0 is
## the white left of it (the cell's left and bottom edges with it); sprite 1 the line along it (white, edged in
## black, a little to its right) and the cell's top and right edges. o: the cell's top left, pxs: a sprite pixel.

const ZIGZAG := [Vector2(0.0, 0.0), Vector2(0.9301, 0.3054), Vector2(0.9430, 0.3117), Vector2(0.9511, 0.3197),
	Vector2(0.9542, 0.3286), Vector2(0.9522, 0.3375), Vector2(0.9449, 0.3456), Vector2(0.9324, 0.3519),
	Vector2(0.0676, 0.6481), Vector2(0.0549, 0.6543), Vector2(0.0473, 0.6622), Vector2(0.0447, 0.6708),
	Vector2(0.0472, 0.6793), Vector2(0.0548, 0.6871), Vector2(0.0676, 0.6932), Vector2(1.0, 1.0)]
const CELL := Vector2(32, 108)                 # a chevron sprite (sheet pixels)


## Sprite 0: the white left of the zigzag, colour c.
static func fill(ci: CanvasItem, o: Vector2, pxs: Vector2, c: Color) -> void:
	var cell := CELL * pxs
	var pts := PackedVector2Array([o + Vector2(0, cell.y)])
	for p: Vector2 in ZIGZAG:
		pts.append(o + p * cell)
	shape(ci, pts, c)


## Sprite 1: the line along the zigzag (colour c, edged in `edge`) and the cell's top and right edges.
static func line(ci: CanvasItem, o: Vector2, pxs: Vector2, c: Color, edge: Color) -> void:
	var cell := CELL * pxs
	# the line 2 sprite pixels wide, 0.6 right of the edge, a pixel of black each side (across, in sprite pixels)
	for band: Array in [[2.0, edge], [1.0, c]]:
		var half: float = band[0]
		var right := PackedVector2Array()
		var left := PackedVector2Array()
		for p: Vector2 in ZIGZAG:
			var at := p * CELL
			right.append(o + Vector2(clampf(at.x + 0.6 + half, 0.0, CELL.x), at.y) * pxs)
			left.append(o + Vector2(clampf(at.x + 0.6 - half, 0.0, CELL.x), at.y) * pxs)
		left.reverse()
		shape(ci, right + left, band[1])
	ci.draw_rect(Rect2(o, Vector2(cell.x, 2.0 * pxs.y)), c)
	ci.draw_rect(Rect2(o + Vector2(cell.x - pxs.x, 0), Vector2(pxs.x, cell.y)), c)


## A filled shape, its edges smoothed.
static func shape(ci: CanvasItem, pts: PackedVector2Array, c: Color) -> void:
	ci.draw_colored_polygon(pts, c)
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, c, 1.0, true)
