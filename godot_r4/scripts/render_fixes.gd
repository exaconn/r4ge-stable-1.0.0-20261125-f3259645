## OPTIONS > Fixes (not in the game): every correction of the rendering, each turned on or off by its check box or its
## shortcut key (any time, the race included: Main.fix_key). A fix: its Settings key (true: corrected), the
## OPTIONS text (and a short one: Main's notice of a shortcut), the heading it comes under (a new one when it changes) and its default key (Ctrl + the
## digit key of its `slot`, physical: the same keys on every layout); the keys chosen are kept in `fixes_keys/<id>` (a physical
## keycode with its modifiers, 0 none). apply puts a value where the game reads it; the cars already shown take
## it from Main (CarView.apply_sides / apply_fixes, Race.apply_fixes).
class_name RenderFixes
extends RefCounted

const FIXES := [
	{"id": "car_sides", "short": "Car faces both sides", "key": "video/car_double_sided", "head": "FACES (THE GAME: THE BACK FACES CULLED)",
		"text": "Car faces visible from both sides", "slot": 0},
	{"id": "course_sides", "short": "Course faces both sides", "key": "video/course_double_sided", "head": "",
		"text": "Course faces visible from both sides", "slot": 1},
	{"id": "barrier_sides", "short": "Barrier faces both sides", "key": "fixes/barrier_double_sided", "head": "",
		"text": "Barriers beside the road visible from both sides (the rest of the course as above)", "slot": 7},
	{"id": "back_depth", "short": "Front face wins", "key": "fixes/back_depth", "head": "",
		"text": "Both sides: the front face wins where two faces lie back to back (no flicker)", "slot": 2},
	{"id": "tex_course", "short": "Course textures shift", "key": "fixes/tex_course", "head": "TEXTURES (THE GAME: NO SHIFT)",
		"text": "Course textures shift (scenery, sky, sprites, trophies, truck: the sliders below)", "slot": 3},
	{"id": "tex_body", "short": "Car textures shift", "key": "fixes/tex_body", "head": "",
		"text": "Car textures shift (bodies: each model's own, set in the DEBUG preview)", "slot": 4},
	{"id": "tex_lights", "short": "Car lights textures shift", "key": "fixes/tex_lights", "head": "",
		"text": "Car lights textures shift (each model's own, set in the DEBUG preview)", "slot": 5},
	{"id": "tex_rect", "short": "Polygons on their own texels", "key": "fixes/tex_rect", "head": "",
		"text": "Each polygon on its own texels (no neighbouring texel on its edges)", "slot": 6},
]
## off by default: both sides of the car and course faces (the game draws one) and the front face winning; the others on
## (the barriers both sides among them)
const OFF_BY_DEFAULT := ["car_sides", "course_sides", "back_depth"]


## A fix's default shortcut: Ctrl + the digit key of slot i (1-9 then 0), physical.
static func default_key(i: int) -> int:
	return KEY_MASK_CTRL | (KEY_1 + i if i < 9 else KEY_0) if i < 10 else 0


static func key_setting(id: String) -> String:
	return "fixes_keys/" + id


## The defaults Settings.DEFAULTS takes (the fixes' own keys, the ones before them already there).
static func defaults() -> Dictionary:
	var d := {}
	for f: Dictionary in FIXES:
		d[f["key"]] = not OFF_BY_DEFAULT.has(f["id"])
		d[key_setting(f["id"])] = default_key(f["slot"])
	return d


static func find(id: String) -> Dictionary:
	for f: Dictionary in FIXES:
		if f["id"] == id:
			return f
	return {}


## Fix `id` on or off where the game reads it.
static func apply(id: String, on: bool) -> void:
	match id:
		"car_sides":
			CarView.double_sided = on
		"course_sides":
			Race.course_double_sided = on
		"barrier_sides":
			Race.barrier_double_sided = on
		"back_depth":
			CarView.back_depth = on
		"tex_course":
			RenderingServer.global_shader_parameter_set("r4_tex_course", on)
			R4Mesh.shift_on = on
		"tex_body":
			RenderingServer.global_shader_parameter_set("r4_tex_body", on)
		"tex_lights":
			RenderingServer.global_shader_parameter_set("r4_tex_lights", on)
		"tex_rect":
			RenderingServer.global_shader_parameter_set("r4_tex_rect", on)


## The fix whose shortcut `ev` is (a key pressed, not repeated), "" none.
static func of_key(ev: InputEvent, keys: Dictionary) -> String:
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo or k.physical_keycode == KEY_NONE:
		return ""
	var code := k.get_physical_keycode_with_modifiers()
	for id: String in keys:
		if int(keys[id]) != 0 and int(keys[id]) == code:
			return id
	return ""


## A shortcut's name on this keyboard ("Ctrl+1"; "None").
static func key_name(code: int) -> String:
	if code == 0:
		return "None"
	# (without a display, headless, no keyboard layout to ask: an error each time, the physical key as it is)
	var base := KEY_NONE if DisplayServer.get_name() == "headless" \
			else DisplayServer.keyboard_get_keycode_from_physical(code & KEY_CODE_MASK) as Key
	if base == KEY_NONE:
		base = (code & KEY_CODE_MASK) as Key
	return OS.get_keycode_string((code & KEY_MODIFIER_MASK) | base)
