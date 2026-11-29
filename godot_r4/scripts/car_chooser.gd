## The car choice of the menus (not in the game; the Time Attack, Extra Trial and LINK BATTLE car page,
## TimeAttackMenu, and each player's half or quarter of the VS BATTLE's, VsCarPanel), at the size `layout` gives:
## - on the left the list of the cars of a stage and a team (TimeAttackMenu.car_list; the player's own: `owned`;
##   `maker` -1 every maker): the maker's logo, the model and its top speed in Orbitron, the maker and GRIP / DRIFT in
##   Barlow Condensed Regular (layout "one_line": the logo, model and speed alone), by stage, maker and speed; scrolled, the chosen row lit (its red outline: the owner's
##   GlowLayer, chosen_row_rect); a click chooses, the mouse wheel scrolls it;
## - on the right the car alone (a bare CarPicker), its name and figures (top speed, handling, gearbox, place in the
##   list) under it, then its palette: TEAM (the team livery), then the painted version's colours, the one worn
##   ringed in white (none for the extras and the PAC-MAN); or, the decals open (`decals`, X), the decal row in its
##   place: a box like TEAM with the slot dressed (CarView.sticker_slots), then the decals offered (none, the Garage's
##   24 sample decals, R4.BIN 0676, the player's own: StickerList), `decals_shown` at once round the one worn.
## The owner passes its keys as actions (action): up / down the car (the slot in the decals), left / right the colour
## (the decal), team_prev / team_next the team, paint (X) the decals, A keeps them, B or X put them back as they were
## (the team livery: X does nothing). `changed` after each change (the owner's texts and keys).
class_name CarChooser
extends Control

signal changed

const TEXT := Color(1, 1, 1)
const SOFT := Color(1.0, 0.94, 0.74)
const ORBITRON := preload("res://data/fonts/Orbitron.ttf")
const BARLOW_REGULAR := preload("res://data/fonts/BarlowCondensed-Regular.ttf")
## The Time Attack menu's (the full screen): the list, its rows, the car's picture and view, its texts, the palette
## and the decal row. The VS BATTLE's halves and quarters give theirs (VsCarPanel.LAYOUTS).
const FULL := {"list": Rect2(40, 150, 340, 500), "row_h": 50, "logo": Vector2(44, 34), "name_fs": 15, "sub_fs": 14,
		"kmh_fs": 14, "tag_fs": 15, "caption_fs": 15, "picker": Rect2(390, 110, 846, 400), "zoom": 0.82, "lower": 0.09,
		"name_y": 512, "name_fs_car": 44, "info_y": 574, "info_fs": 20, "palette_y": 612, "swatch": Vector2(22, 26),
		"team_w": 56, "decal_box": 36, "decals_shown": 19, "box_fs": 11}

var layout := FULL
var cars: Array = []
var owned: Variant = null            # the player's cars ({entry: true}), null every car
var team := 0
var stage := 0                       # TimeAttackMenu.STAGES index, -1 every stage but BONUS
var maker := -1                      # a maker only (the Extra Trial's), -1 every maker
var bonus_open := false
var team_count := 5
var manual := false                  # the gearbox shown (the owner's Y)
var decals := false                  # the decal row in place of the palette
var list: Array = []                 # the cars listed
var picker: CarPicker
var _pick := {}                      # "team/stage/maker" -> the car chosen there
var _caption: Label
var _clip: Control
var _box: VBoxContainer
var _rows: Array[Panel] = []
var _top := 0                        # the first row shown
var _shown_sel := -1                 # the chosen row the list last scrolled to (a new one: scrolled to it again)
const WHEEL_ROWS := 3                # the mouse wheel's step: rows
var _name: Label
var _info: Label
var _palette: HBoxContainer
var _slot := 0                       # the decal slot being dressed
var _decal_ids: Array = []           # the decals offered: -1 none, the game's 0..23, "file:<name>"
var _decals_before: Variant = null   # the car's decals on opening the row (B puts them back)


## Made once its layout is set (before it enters the tree).
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := layout
	picker = CarPicker.new()
	picker.bare_zoom = l["zoom"]
	picker.bare_lower = l["lower"]
	add_child(picker)
	picker.set_bare()
	var pr: Rect2 = l["picker"]
	picker.set_anchors_preset(Control.PRESET_TOP_LEFT)
	picker.position = pr.position
	picker.size = pr.size
	var lr: Rect2 = l["list"]
	_caption = _label("", l["caption_fs"], SOFT)
	_caption.position = lr.position - Vector2(0, l["caption_fs"] * 2)
	_caption.size = Vector2(lr.size.x, l["caption_fs"] * 1.6)
	add_child(_caption)
	_clip = Control.new()
	_clip.position = lr.position
	_clip.size = lr.size
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_clip)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 0)
	_box.size = Vector2(lr.size.x, 0)
	_clip.add_child(_box)
	_name = _label("", l["name_fs_car"], TEXT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.position = Vector2(pr.position.x, l["name_y"])
	_name.size = Vector2(pr.size.x, l["name_fs_car"] * 1.5)
	add_child(_name)
	_info = _label("", l["info_fs"], SOFT)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.position = Vector2(pr.position.x, l["info_y"])
	_info.size = Vector2(pr.size.x, l["info_fs"] * 1.5)
	add_child(_info)
	_palette = HBoxContainer.new()
	_palette.add_theme_constant_override("separation", 3 if l["swatch"].x < 20 else 4)
	_palette.alignment = BoxContainer.ALIGNMENT_CENTER
	_palette.position = Vector2(pr.position.x, l["palette_y"])
	_palette.size = Vector2(pr.size.x, l["decal_box"])
	add_child(_palette)
	for c in [_name, _info, _caption]:
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


func _key() -> String:
	return "%d/%d/%d" % [team, stage, maker]


## The list again from the filters (team, stage, maker, owned), the car chosen there before kept.
func refresh() -> void:
	if team >= team_count:
		team = 0
	list = TimeAttackMenu.car_list(cars, team, maker, stage, bonus_open,
			null if team == TimeAttackMenu.CUSTOM else owned)
	var i := clampi(int(_pick.get(_key(), 0)), 0, maxi(list.size() - 1, 0))
	decals = false
	picker.set_items(TimeAttackMenu.picker_items(list), i)
	_fill_list()
	show_car()


## A team with a car of the stage if the current one has none (TEAMS order; `fixed`: that team only).
func to_owned(fixed := -1) -> void:
	if stage == TimeAttackMenu.BONUS or not _query(team).is_empty():
		return
	for t in team_count:
		if (fixed < 0 or t == fixed) and not _query(t).is_empty():
			team = t
			return


func _query(t: int) -> Array:
	return TimeAttackMenu.car_list(cars, t, maker, stage, false, null if t == TimeAttackMenu.CUSTOM else owned)


func selected_car() -> Dictionary:
	var i := picker.selected
	return list[i] if i >= 0 and i < list.size() else {}


## The car chosen: {"car", "entry", "paint", "manual"} (the VS BATTLE's, the LINK BATTLE's), {} none.
func choice() -> Dictionary:
	var c := selected_car()
	if c.is_empty():
		return {}
	var n := picker.paint_count()
	return {"car": c, "entry": picker.shown_entry(), "paint": picker.paint if n > 0 else -1, "manual": manual}


## An action of the owner's keys; true when taken.
func action(a: String) -> bool:
	if decals:
		match a:
			"ui_left", "ui_right":
				_decal_step(-1 if a == "ui_left" else 1)
			"ui_up", "ui_down":
				_slot_step(-1 if a == "ui_up" else 1)
			"accept":
				decals_toggle()
			"cancel", "paint":
				decals_toggle(false)
			_:
				return false
		return true
	match a:
		"ui_up", "ui_down":
			car_step(-1 if a == "ui_up" else 1)
		"ui_left", "ui_right":
			paint_step(-1 if a == "ui_left" else 1)
		"team_prev", "team_next":
			team_step(-1 if a == "team_prev" else 1)
		"paint":
			decals_toggle()
		_:
			return false
	return true


func team_step(d: int) -> void:
	if stage == TimeAttackMenu.BONUS:
		return
	team = posmod(team + d, team_count)
	refresh()


func car_step(d: int) -> void:
	if list.is_empty():
		return
	var i := posmod(picker.selected + d, list.size())
	_pick[_key()] = i
	picker.select(i)
	show_car()


# --- the list -----------------------------------------------------------------------------------------------------

func _fill_list() -> void:
	for r in _rows:
		r.queue_free()
	_rows.clear()
	_top = 0
	_shown_sel = -1
	var l := layout
	var lr: Rect2 = l["list"]
	var rh: int = l["row_h"]
	var lg: Vector2 = l["logo"]
	var every := stage < 0
	var right_w := lr.size.x * 0.32
	for k in list.size():
		var c: Dictionary = list[k]
		var row := Panel.new()
		row.custom_minimum_size = Vector2(lr.size.x, rh)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var idx := k
		row.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				car_step(idx - picker.selected)
			_wheel(ev))
		var logo := TextureRect.new()
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_SCALE
		var f := "res://data/menu/maker_logo_%s.png" % String(c["maker"]).replace(" ", "")
		if AssetPath.exists(f):
			var t: Texture2D = AssetPath.res(f)
			logo.texture = t
			# (PS1 pixels widened as CarPicker's: PIXEL_ASPECT), centred in the logo's width
			logo.size = Vector2(minf(lg.y * t.get_width() / t.get_height() * CarPicker.PIXEL_ASPECT, lg.x), lg.y)
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		logo.position = Vector2(lg.y * 0.3 + (lg.x - logo.size.x) / 2.0, (rh - lg.y) / 2.0)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(logo)
		var tx := lg.y * 0.3 + lg.x + lg.y * 0.3
		# (one line, layout "one_line": the logo, the model and its top speed alone, centred)
		var one: bool = l.get("one_line", false)
		var top_y: float = (rh - l["name_fs"] * 1.4) / 2.0 if one else rh * 0.12
		var low_y := rh * 0.5
		var name_l := _label(String(c["name"]), l["name_fs"], TEXT)
		name_l.position = Vector2(tx, top_y)
		name_l.size = Vector2(lr.size.x - tx - right_w, l["name_fs"] * 1.4)
		name_l.clip_text = true
		row.add_child(name_l)
		var sub := _label(String(c["maker"]).to_upper() + ("   ·   " + TimeAttackMenu.STAGES[TimeAttackMenu.stage_of(c)]
				if every else ""), l["sub_fs"], SOFT)
		sub.add_theme_font_override("font", BARLOW_REGULAR)
		sub.position = Vector2(tx, low_y)
		sub.visible = not one
		row.add_child(sub)
		var kmh := _label("%d km/h" % int(c["max_speed_kmh"]), l["kmh_fs"], TEXT)
		kmh.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		kmh.position = Vector2(lr.size.x - right_w - 12, top_y)
		kmh.size = Vector2(right_w, l["kmh_fs"] * 1.4)
		row.add_child(kmh)
		var grip: bool = c["grip"] > 0
		var tag := _label("GRIP" if grip else "DRIFT", l["tag_fs"], RaceHud.AMBER if grip else Color(1.0, 0.55, 0.3))
		tag.add_theme_font_override("font", BARLOW_REGULAR)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.position = Vector2(lr.size.x - right_w - 12, low_y)
		tag.size = Vector2(right_w, l["tag_fs"] * 1.3)
		tag.visible = not one
		row.add_child(tag)
		for x in [name_l, sub, kmh, tag]:
			(x as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_child(row)
		_rows.append(row)
	_paint_list()


## The mouse wheel over the list: the list scrolled (WHEEL_ROWS), the car chosen kept.
func _wheel(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed):
		return
	var b := (ev as InputEventMouseButton).button_index
	if b != MOUSE_BUTTON_WHEEL_UP and b != MOUSE_BUTTON_WHEEL_DOWN:
		return
	_top += -WHEEL_ROWS if b == MOUSE_BUTTON_WHEEL_UP else WHEEL_ROWS
	_paint_list()   # (the owner's GlowLayer outlines the chosen row where it is now: chosen_row_rect)


func _shown_rows() -> int:
	return int((layout["list"] as Rect2).size.y) / int(layout["row_h"])


## The rows' looks (the chosen one lit) and the list scrolled to it (a car newly chosen: the wheel's scroll kept
## otherwise); the caption.
func _paint_list() -> void:
	var sel := picker.selected
	var shown := _shown_rows()
	if sel >= 0 and sel != _shown_sel:
		_shown_sel = sel
		if sel < _top:
			_top = sel
		elif sel >= _top + shown:
			_top = sel - shown + 1
	_top = clampi(_top, 0, maxi(_rows.size() - shown, 0))
	_box.position.y = -_top * int(layout["row_h"])
	for k in _rows.size():
		var on := k == sel
		_rows[k].add_theme_stylebox_override("panel", _style(Color(0.36, 0.36, 0.36, 0.9) if on else
				Color(0.16, 0.16, 0.16, 0.85) if k % 2 == 0 else Color(0.2, 0.2, 0.2, 0.85), Color(0, 0, 0, 0), 0))
	var what: String = TimeAttackMenu.STAGES[stage] if stage >= 0 else "EVERY STAGE"
	if maker >= 0:
		what = String(TimeAttackMenu.MAKERS[maker]).to_upper() + "   ·   " + what
	var more := ""
	if _rows.size() > shown:
		more = "   ·   %s%s" % ["▲ " if _top > 0 else "", "▼" if _top + shown < _rows.size() else ""]
	_caption.text = "%s   ·   %d %s%s" % [what, list.size(), "CAR" if list.size() == 1 else "CARS", more]


## The chosen row on the screen (the owner's GlowLayer: global, unscaled), null none in view.
func chosen_row_rect() -> Variant:
	var sel := picker.selected
	var shown := _shown_rows()
	if not is_visible_in_tree() or sel < _top or sel >= _top + shown or sel >= _rows.size():
		return null
	var lr: Rect2 = layout["list"]
	return Rect2(global_position + lr.position + Vector2(0, (sel - _top) * int(layout["row_h"])),
			Vector2(lr.size.x, layout["row_h"]))


## The car's texts and the palette (or the decal row), then `changed`.
func show_car() -> void:
	var c := selected_car()
	if c.is_empty():
		_name.text = "—"
		_info.text = empty_text
	else:
		_name.text = String(c["name"])
		_info.text = "%d km/h   ·   %s   ·   %s   ·   %d / %d" % [c["max_speed_kmh"],
				"GRIP" if c["grip"] > 0 else "DRIFT", TimeAttackMenu.gearbox_name(manual), picker.selected + 1, list.size()]
	_paint_list()
	_fill_palette()
	changed.emit()


## The figures' line when no car is listed (the owner's words: why).
var empty_text := ""


# --- the palette --------------------------------------------------------------------------------------------------

func _fill_palette() -> void:
	for c in _palette.get_children():
		c.queue_free()
	if decals:
		_fill_decals()
		return
	var n := picker.paint_count()
	if n == 0:
		return
	var sw_size: Vector2 = layout["swatch"]
	for k in n + 1:
		var sw := Panel.new()
		sw.custom_minimum_size = Vector2(layout["team_w"] if k == 0 else sw_size.x, sw_size.y)
		var on := k == picker.paint + 1 or (k == 0 and (picker.paint < 0 or picker.paint >= n))
		sw.add_theme_stylebox_override("panel", _style(Color(0.14, 0.14, 0.14, 0.95) if k == 0 else
				picker.paint_colour(k - 1), Color.WHITE if on else Color(0.35, 0.35, 0.35), 3 if on else 1))
		if k == 0:
			sw.add_child(_box_label("TEAM", sw.custom_minimum_size))
		var pk := k - 1
		sw.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				set_paint(pk))
		_palette.add_child(sw)


## Left / right: the colour worn (-1 the team livery, then the painted version's 0 .. n - 1), round.
func paint_step(d: int) -> void:
	var n := picker.paint_count()
	if n == 0:
		return
	var p := picker.paint if picker.paint >= 0 and picker.paint < n else -1
	set_paint(posmod(p + 1 + d, n + 1) - 1)


func set_paint(p: int) -> void:
	picker.set_paint(p)
	show_car()


# --- the decals ---------------------------------------------------------------------------------------------------

## X: the decal row in place of the palette (not for the extras and the PAC-MAN, nor a team livery: no decal slot;
## nothing happens then), or the palette again, the decals kept (`keep`, A: Settings cars/stickers) or put back as
## they were on opening (B or X).
func decals_toggle(keep := true) -> void:
	if decals:
		decals = false
		var e := picker.shown_entry()
		if keep:
			var st := get_node_or_null("/root/Settings")
			if st:
				st.set_value("cars/stickers", CarView.stickers.duplicate(true))
				st.save()
		elif _decals_before != null:
			var before: Array = _decals_before
			for i in picker.sticker_slots().size():
				picker.set_sticker(i, before[i] if i < before.size() else -1)
			if before.is_empty():
				CarView.stickers.erase(e)
		_decals_before = null
	elif picker.paint_count() > 0 and not picker.sticker_slots().is_empty():
		decals = true
		_slot = 0
		_decals_before = (CarView.stickers.get(picker.shown_entry(), []) as Array).duplicate()
		if _decal_ids.is_empty():
			_decal_ids = [-1]
			for k in CarView.DECALS:
				_decal_ids.append(k)
			_decal_ids.append_array(StickerList.scan())
	_fill_palette()
	changed.emit()


func _fill_decals() -> void:
	var slots := picker.sticker_slots()
	if slots.is_empty():
		return
	_slot = clampi(_slot, 0, slots.size() - 1)
	var db: int = layout["decal_box"]
	var box := Panel.new()
	box.custom_minimum_size = Vector2(maxf(layout["team_w"], db * 1.2 + layout["box_fs"] * 0.8 * String(slots[_slot]).length()), db)
	box.add_theme_stylebox_override("panel", _style(Color(0.14, 0.14, 0.14, 0.95), Color.WHITE, 1))
	box.add_child(_box_label(("▲  %s  ▼" if slots.size() > 1 else "%s") % slots[_slot], box.custom_minimum_size))
	box.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_slot_step(1))
	_palette.add_child(box)
	var worn := maxi(0, _decal_index(picker.sticker(_slot)))
	var shown: int = layout["decals_shown"]
	var first := clampi(worn - shown / 2, 0, maxi(_decal_ids.size() - shown, 0))
	for k in range(first, mini(first + shown, _decal_ids.size())):
		var on := k == worn
		var it := Panel.new()
		it.custom_minimum_size = Vector2(db, db)
		it.add_theme_stylebox_override("panel", _style(Color(0.14, 0.14, 0.14, 0.95), Color.WHITE if on else
				Color(0.35, 0.35, 0.35), 3 if on else 1))
		if k == 0:
			it.add_child(_box_label("—", it.custom_minimum_size))
		else:
			var pic := TextureRect.new()
			pic.texture = decal_thumb(_decal_ids[k])
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.position = Vector2(3, 3)
			pic.size = Vector2(db - 6, db - 6)
			pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			it.add_child(pic)
		var dk := k
		it.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_wear_decal(dk))
		_palette.add_child(it)


func _decal_index(id: Variant) -> int:
	for k in _decal_ids.size():
		if _same(_decal_ids[k], id):
			return k
	return -1


func _slot_step(d: int) -> void:
	var n := picker.sticker_slots().size()
	if n == 0:
		return
	_slot = posmod(_slot + d, n)
	_fill_palette()


func _decal_step(d: int) -> void:
	if picker.sticker_slots().is_empty() or _decal_ids.is_empty():
		return
	_wear_decal(posmod(maxi(0, _decal_index(picker.sticker(_slot))) + d, _decal_ids.size()))


func _wear_decal(k: int) -> void:
	picker.set_sticker(_slot, _decal_ids[k])
	_fill_palette()


# --- helpers ------------------------------------------------------------------------------------------------------

func _label(text: String, font_size: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", ORBITRON)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	return l


## A box's words, centred in it (TEAM, the slot, none).
func _box_label(text: String, box: Vector2) -> Label:
	var l := _label(text, layout["box_fs"], TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = box
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func _style(colour: Color, border: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = colour
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(3)
	return sb


## A team or maker logo's width at height `h`: its PS1 pixels widened (CarPicker.PIXEL_ASPECT; drawn at the
## texture's own ratio they look stretched upward).
static func logo_width(t: Texture2D, h: float) -> float:
	return h * t.get_width() / t.get_height() * CarPicker.PIXEL_ASPECT if t else h


static var _thumbs := {}


## The decals' thumbnails let go (Main on leaving).
static func clear_thumbs() -> void:
	_thumbs.clear()


## A sample decal alone (its 64 x 64 of the page), or a player's own picture.
static func decal_thumb(id: Variant) -> Texture2D:
	if StickerList.is_file(id):
		return StickerList.texture(id)
	if not _thumbs.has(id):
		var a := AtlasTexture.new()
		a.atlas = CarView.decal_texture(id)
		a.region = Rect2(0, 0, 64, 64)
		_thumbs[id] = a
	return _thumbs[id]


static func _same(a: Variant, b: Variant) -> bool:
	if a is String or b is String:
		return a is String and b is String and a == b
	return int(a) == int(b)
