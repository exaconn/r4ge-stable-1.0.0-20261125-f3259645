extends CanvasLayer
## F9 in a race (DEBUG mode): the course textures shift of one material. A click on the course picks the material
## under the mouse (Race.matid_at, read from a frame drawn in the F2 material view); two sliders set its own shift
## (across, top to bottom, -50 .. 150 % of a texel), shown at once; "Save" writes them. The race is paused while the
## panel is open.
##
## The values: REF_FILE (config/tex_shifts.json, by course then by material name without its _occ / _hid / _bar
## variants), written when the game runs from the editor; an exported game writes USER_FILE, read over REF_FILE.
## A material without its own shift takes the course's (OPTIONS > Fixes sliders, r4_tex_uv_course).
## Drawn by ps1_course.gdshaderinc: the global r4_mat_shift, a texel per F2 view id (x = id & 63, y = id >> 6): r, g
## the shift in texels, b = 0.5 when the material has one (a texture never set, white or black, has none).

const REF_FILE := "res://config/tex_shifts.json"
const USER_FILE := "user://tex_shifts.json"
const SIZE := 64                 # the table's width and height: 4096 ids (the F2 view's 12 bits)
const OWN_FLAG := 0.5
const RANGE := Vector2(-50, 150)  # % of a texel

static var _table := {}          # course id (String) -> {material: [x %, y %]}
static var _loaded := false
static var _img: Image
static var _tex: ImageTexture

var race: Race
var open := false
var _was_paused := false
var _mat := ""                   # the material picked (its key, base_of)
var _saved := {}                 # the course's values as saved (to tell what changed)
var _box: PanelContainer
var _name: Label
var _state: Label
var _sliders: Array[HSlider] = []
var _values: Array[Label] = []
var _quiet := false              # sliders set by the code: no change


## The key of a material name of the F2 view: its texture (tpXXXX_clXXXX[_wXXXXX]), the variants left out.
static func base_of(nm: String) -> String:
	return nm.get_slice("@", 0).trim_suffix("_occ").trim_suffix("_hid").trim_suffix("_bar")


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_table = {}
	for path in [REF_FILE] + ([] if OS.has_feature("editor") else [USER_FILE]):
		if not FileAccess.file_exists(path):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not d is Dictionary:
			continue
		for c: String in d:
			if c == "_" or not d[c] is Dictionary:
				continue
			if not _table.has(c):
				_table[c] = {}
			for m: String in d[c]:
				var v: Variant = d[c][m]
				if v is Array and v.size() == 2:
					_table[c][m] = [int(v[0]), int(v[1])]


## Course `course`'s materials of the current F2 ids (Race.matid_names) into the shaders' table.
static func apply(course: int) -> void:
	_load()
	if _img == null:
		_img = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBAF)
	_img.fill(Color(0, 0, 0, 0))
	var own: Dictionary = _table.get(str(course), {})
	if not own.is_empty():
		var names := Race.matid_names()
		for i in mini(names.size(), SIZE * SIZE - 1):
			var v: Variant = own.get(base_of(names[i]))
			if v != null:
				var id := i + 1
				_img.set_pixel(id & (SIZE - 1), id / SIZE, Color(float(v[0]) / 100.0, float(v[1]) / 100.0, OWN_FLAG, 1.0))
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)
	RenderingServer.global_shader_parameter_set("r4_mat_shift", _tex)


func _ready() -> void:
	layer = 101
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = PanelContainer.new()
	_box.position = Vector2(16, 48)
	_box.custom_minimum_size = Vector2(520, 0)
	_box.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.08, 0.92)
	sb.set_content_margin_all(12)
	sb.set_corner_radius_all(4)
	_box.add_theme_stylebox_override("panel", sb)
	add_child(_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_box.add_child(v)
	var title := Label.new()
	title.text = "Texture shift (F9 to close)"
	v.add_child(title)
	_name = Label.new()
	v.add_child(_name)
	for i in 2:
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = ["Across", "Top to bottom"][i]
		l.custom_minimum_size.x = 130
		h.add_child(l)
		var s := HSlider.new()
		s.min_value = RANGE.x
		s.max_value = RANGE.y
		s.step = 1
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size.x = 280
		s.value_changed.connect(_on_slider.unbind(1))
		h.add_child(s)
		var n := Label.new()
		n.custom_minimum_size.x = 70
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(n)
		v.add_child(h)
		_sliders.append(s)
		_values.append(n)
	_state = Label.new()
	v.add_child(_state)
	var b := HBoxContainer.new()
	for k in [["Save", _on_save], ["Revert", _on_revert], ["Course default", _on_default]]:
		var bt := Button.new()
		bt.text = k[0]
		bt.focus_mode = Control.FOCUS_NONE
		bt.pressed.connect(k[1])
		b.add_child(bt)
	v.add_child(b)
	_show()


func _exit_tree() -> void:
	if open:
		get_tree().paused = _was_paused


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F9 and _settings().debug \
			and race != null and not race.held:
		get_viewport().set_input_as_handled()
		_toggle()


func _unhandled_input(ev: InputEvent) -> void:
	if open and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_pick((ev as InputEventMouseButton).position)


func _toggle() -> void:
	open = not open
	_box.visible = open
	if open:
		_was_paused = get_tree().paused
		get_tree().paused = true
		_load()
		_saved = (_table.get(_course(), {}) as Dictionary).duplicate(true)
		_show()
	else:
		get_tree().paused = _was_paused


## (the autoload by its node: this script is preloaded by Race, compiled before the autoloads exist in the tests)
func _settings() -> Node:
	return get_node("/root/Settings")


func _course() -> String:
	return str(race.course_id)


## The material under screen point `at`: a frame drawn in the material view (F2), then the view as it was.
func _pick(at: Vector2) -> void:
	var was := race.matid
	race.set_matid(true)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	race.set_matid(was)
	var vp := get_viewport().get_visible_rect().size
	var nm := race.matid_at(img, Vector2i(at * Vector2(img.get_size()) / vp))
	_mat = base_of(nm) if nm != "" and not nm.ends_with("@sky") else ""
	_show()


func _own() -> Variant:
	return (_table.get(_course(), {}) as Dictionary).get(_mat)


## The course's shift of OPTIONS > Fixes, in %.
func _default() -> Array:
	var d: Vector2 = _settings().tex_uv("course") * 100.0
	return [roundi(d.x), roundi(d.y)]


func _show() -> void:
	var has := _mat != ""
	_name.text = ("Material: %s" % _mat) if has else "Click on the course to pick a material"
	var own: Variant = _own() if has else null
	var v: Array = own if own != null else _default()
	_quiet = true
	for i in 2:
		_sliders[i].editable = has
		_sliders[i].value = v[i]
		_values[i].text = "%d %%" % v[i]
	_quiet = false
	if not has:
		_state.text = ""
		return
	var saved: Variant = _saved.get(_mat)
	var changed: bool = own != saved
	_state.text = ("Own shift" if own != null else "Course default (OPTIONS > Fixes)") \
			+ ("   (not saved)" if changed else "")


func _set_own(v: Variant) -> void:
	var c := _course()
	if not _table.has(c):
		_table[c] = {}
	if v == null:
		(_table[c] as Dictionary).erase(_mat)
	else:
		_table[c][_mat] = v
	apply(race.course_id)
	_show()


func _on_slider() -> void:
	if _quiet or _mat == "":
		return
	_set_own([int(_sliders[0].value), int(_sliders[1].value)])


func _on_revert() -> void:
	if _mat != "":
		var s: Variant = _saved.get(_mat)
		if s != null:
			s = (s as Array).duplicate()
		_set_own(s)


func _on_default() -> void:
	if _mat != "":
		_set_own(null)


## Every course's values into the file (REF_FILE from the editor, else USER_FILE), materials sorted.
func _on_save() -> void:
	var path := REF_FILE if OS.has_feature("editor") else USER_FILE
	var out := {"_": "Course textures shift per material (F9 in a race, DEBUG mode): by course, material name (F2 view, without _occ / _hid / _bar) -> [across, top to bottom] in % of a texel."}
	var courses := _table.keys()
	courses.sort_custom(func(a, b): return int(a) < int(b))
	for c: String in courses:
		var mats: Dictionary = _table[c]
		if mats.is_empty():
			continue
		var keys := mats.keys()
		keys.sort()
		var d := {}
		for m: String in keys:
			d[m] = mats[m]
		out[c] = d
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_state.text = "Could not write " + ProjectSettings.globalize_path(path)
		return
	f.store_string(JSON.stringify(out, "\t", false) + "\n")
	f.close()
	_saved = (_table.get(_course(), {}) as Dictionary).duplicate(true)
	_show()
	_state.text += "   saved to " + ProjectSettings.globalize_path(path)
