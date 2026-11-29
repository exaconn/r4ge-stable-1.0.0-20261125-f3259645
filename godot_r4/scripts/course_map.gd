## The map of a course: its path's segment points seen from above (x, z; north up), fitted in a box of the
## 1280 x 720 layout, and the start line's index; drawn with a GlowLayer (draw: the line, a streak running the lap
## from the start line, a lamp on the start line). Shared by the Time Attack and Grand Prix menus.
class_name CourseMap
extends RefCounted

const COURSES := [1, 3, 5, 7, 9, 11, 13, 15]

static var _raw := {}                # menu course -> [PackedVector2Array of the path (path units), start index]


## [points fitted in `box` (layout units), start index] of menu course k.
static func points(k: int, box: Rect2) -> Array:
	if not _raw.has(k):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
				"res://data/courses/course_%04d/course.json" % COURSES[k]))
		var pts_raw := PackedVector2Array()
		for s: Dictionary in d["segments"]:
			pts_raw.append(Vector2(float(s["x"]), -float(s["z"])))
		_raw[k] = [pts_raw, clampi(int(d["start_grid"]["start_segment"]), 0, pts_raw.size() - 1)]
	var raw: PackedVector2Array = _raw[k][0]
	var lo := Vector2(INF, INF)
	var hi := -lo
	for v in raw:
		lo = lo.min(v)
		hi = hi.max(v)
	var sc := minf(box.size.x / maxf(hi.x - lo.x, 1.0), box.size.y / maxf(hi.y - lo.y, 1.0))
	var off := box.get_center() - (lo + hi) * 0.5 * sc
	var pts := PackedVector2Array()
	for v in raw:
		pts.append(v * sc + off)
	return [pts, _raw[k][1]]


## The map of course k in `box` (its margin inside: 36): the path, a red streak running the lap in 6 s from the
## start line, the start line's lamp; `width` scales the lines (the Grand Prix's race page: thicker).
static func draw(g: GlowLayer, k: int, box: Rect2, width := 1.0) -> void:
	var m := points(k, box.grow(-36))
	var pts: PackedVector2Array = m[0]
	var closed := pts.duplicate()
	closed.append(pts[0])
	g.line(closed, GlowLayer.colour(false) * 0.8, 0.8 * width)
	var n := pts.size()
	# the way the cars go round on the map: against the path's order as it is drawn here
	var head := posmod(int(m[1] - fmod(g.t / 6.0, 1.0) * n), n)
	var trail := PackedVector2Array()
	for i in mini(n / 6, 120):
		trail.append(pts[posmod(head + i, n)])
	g.streak(trail, GlowLayer.colour(true), width)
	g.lamp(pts[m[1]], GlowLayer.colour(false), 7.0 * width)
