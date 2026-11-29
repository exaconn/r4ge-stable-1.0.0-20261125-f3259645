## Car choice of the menu, like the game's garage car view (overlay 0662, FUN_801155f8): the car turns on the spot
## (+8 / 4096 of a turn per 30 Hz frame) under a fixed camera, in front of the garage picture (data/menu/garage.png,
## its lit floor under the car). Meshes, livery and lights through CarView; the car is first settled on a start grid
## (a few physics frames, so the wheels sit at their rest place), then lit by a fixed studio rig (the GTE model of
## ps1_car.gdshader) and given the bodywork reflections of OPTIONS: the modern pass in SHOOTING HOOPS' sky, or the game's with the garage's own
## picture (data/menu/garage_env.png: the spots of its ceiling). The maker's logo and the handling in the corner of the picture; below it, maker and model, stage and
## top speed (the list and its filters are in the menu, Main; L1 / R1 change the Team filter: team_step). Everything
## at a fixed size, so the picture does not move with the texts. The mouse moves
## the view: left drag orbits, right / middle drag pans, the wheel zooms, a double click returns to the game's view
## (the car stops turning while the view is moved); a button shows the picture full screen (Retour / Esc).
class_name CarPicker
extends VBoxContainer

signal team_step(d: int)
signal maker_step(d: int)

const TURN := 8.0 / 4096.0 * TAU * 30.0   # rad/s
const COURSE := 1             # start grid the car is settled on
const SETTLE := 30            # physics frames
const CAR_LAYER := 2
## Studio rig, world directions towards the lights (Godot axes) and colours: key from above in front, fill from the
## left, rim from behind; ambient (BK).
const LIGHTS := [[Vector3(0.35, 0.8, 0.55), Vector3(1.05, 1.0, 0.95)], [Vector3(-0.8, 0.35, 0.3), Vector3(0.45, 0.5, 0.6)],
		[Vector3(0.2, 0.5, -0.9), Vector3(0.5, 0.5, 0.5)]]
const AMBIENT := Vector3(0.42, 0.42, 0.46)
## Width / height of a PS1 pixel of the menu pictures as shown here: the garage picture (286 x 284) fills the 16:9
## window; the team logos (80 x 112) are widened the same way.
const PIXEL_ASPECT := (16.0 / 9.0) / (286.0 / 284.0)
## Bare mode's view: the zoom (> 1: farther) and the view's target lowered by this x the body's diagonal
const BARE_ZOOM := 1.35
const BARE_LOWER := 0.09

var selected := -1
var bare_zoom := BARE_ZOOM           # bare mode's view (the Grand Prix's race page: nearer, in its frame)
var bare_lower := BARE_LOWER
## Bare (set_bare, the Time Attack menu): the car alone over the whole picker, on black, no buttons, texts or
## L1 / R1 / L2 / R2 (its menu draws and reads them)
var bare := false
## The pad whose right stick (and its click) moves the view: ANY_PAD by default (every pad connected, the one pushed
## furthest: device 0 alone left a pad that was not the first, an Xbox pad with another device before it, without
## the orbit); the VS BATTLE's panels each their own player's (VsCarPanel), -1 none (a player on the keyboard)
const ANY_PAD := -2
var stick_device := ANY_PAD
var _chrome: Array[Control] = []   # what bare mode hides: the garage picture, buttons, hint, maker card, names
var _items: Array = []        # {entry, title, info}
var _path: CoursePath
var _course_json: Dictionary
var _vp: SubViewport
var _camera: Camera3D
var _holder: Node3D
var _pivot := Vector3.ZERO
var _view: CarView
var _car: CarPhysics
var _title: Label
var _info: Label
var _card: PanelContainer      # the car maker's logo, in the corner of the picture (not in full screen: the gizmo)
var _card_wanted := false      # the logo has a picture for this car (shown out of full screen)
var _gizmo: Gizmo              # full screen: the car's axes as seen, a click on one views the car along it
var _maker_logo: TextureRect
var _handling: Label           # GRIP / DRIFT, under the logo
var _angle := 0.0
var _size := 4.5              # m, the body's diagonal
var _shown := ""              # entry on show
var _frame: Control
var _layers_off := {}   # car preview layers hidden by the Calques panel (CarView.LAYERS)
var _layers_panel: PanelContainer
## Full screen only: the car's level of detail shown (CarView.set_lod: 0 full, 1 and 2 the simplified bodies, 3 its
## lights alone), its triangles beside; the simplified bodies built (CarView.build_lods) once a level is asked for.
var lod_level := 0
var lod_tools := false   # the LOD button offered (DebugMenu's preview)
var _lod_btn: Button
const LOD_NAMES := ["LOD 0 (full)", "LOD 1", "LOD 2", "LOD 3 (lights only)"]
## Paint of the car: -1 the team livery, 0..15 the game's colours 1..16 (CarView.set_paint), kept from car to car.
## A painted team car is its decal-set version (item "paint_entry": 0x80012208, entry + 320 when a colour is chosen);
## the Couleur panel ("Équipe" and the 16 swatches of that version's car.json paint.swatches) is hidden for the cars
## without one (the extras, the PAC-MAN).
var paint := -1
var _paint_cache := {}         # paint_entry -> its swatches
var _livery_btn: Button
var _paint_btn: Button
var _paint_panel: PanelContainer
var _swatches: Array[Button] = []
var _full_btn: Button
var _full_layer: CanvasLayer   # the picture's place while full screen
var _uv_panel: PanelContainer  # full screen: the bodies' "Car textures shift" sliders
var _uv_title: Label
var _bg_tex: Texture2D
var _bg: TextureRect           # the garage picture behind the car (the Background button hides it)
var headlights_on := false     # the Headlights button: the car's lights on (lighting flag bit 0: headlights, tail lights)
var _uv_model := ""             # the model of the car shown (CarView.model_of)
const UV_KEYS := ["body_x", "body_y", "lights_x", "lights_y"]   # the panel's sliders (CarView.tex_shift's order)
var _uv_sliders := {}          # Settings key -> [slider, its value label]
var _orbit_yaw := 0.0          # rad, about the car
var _orbit_pitch := 0.0        # rad, added to the game's view
var _zoom := 1.0
var _pan := Vector3.ZERO       # m, the target moved in the view plane
const STICK_DEADZONE := 0.2
const STICK_ORBIT := 2.0        # rad / s, the stick fully over
const STICK_ZOOM := 1.0         # e-folds / s
const STICK_PITCH := 1.2        # rad / s, up and down
## Its night: the sky's light low on the horizon, the scenery's lights: raised, and shown from less than the race's key.
const ENV_PARAMS := {"key_lo": 0.02, "key_hi": 0.3, "adapt": 0.0, "day_dim": 0.0, "strength": 3.0}
const SKY_EXPOSURE := 2.5
const SKY_SEGMENT := 378        # the grid: the stands, the towers and the screens around it
const SKY_COURSE := 15          # SHOOTING HOOPS: the reflections' sky
static var reflections_off := false   # OPTIONS > Video "Car reflections" at 0 (Settings video/car_reflections)
static var _cube_shared: CarReflections
static var _cube_done := false
static var _cube_ready := false
var _cube: CarReflections
var _psx := false
var _stick_click := false
var _stick_zoomed := false      # L3 held: the stick zoomed (no return to the game's view on its release)
var _user_view := false        # the view moved by the mouse: the car stops turning


func _init() -> void:
	add_theme_constant_override("separation", 6)
	# the picture: a fixed 16:9 window
	var frame := Control.new()
	frame.clip_contents = true
	frame.custom_minimum_size = Vector2(576, 324)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	frame.gui_input.connect(_frame_input)
	add_child(frame)
	_frame = frame
	var bg := TextureRect.new()
	_bg_tex = AssetPath.res("res://data/menu/garage.png")
	bg.texture = _bg_tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE   # the whole picture, widened to 16:9
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(bg)
	_chrome.append(bg)
	_bg = bg
	# the 3D at the window's own pixel size (the interface is scaled from 1280 x 720, see _fit_viewport)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	frame.add_child(_vp)
	var shown := TextureRect.new()
	shown.texture = _vp.get_texture()
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_SCALE
	shown.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# premultiplied: what is added (the lights, the UTOPIA's flame: alpha left at 0) adds to the picture behind
	var premult := CanvasItemMaterial.new()
	premult.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	shown.material = premult
	shown.set_anchors_preset(Control.PRESET_FULL_RECT)
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(shown)
	_camera = Camera3D.new()
	_camera.fov = 34.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# the camera itself clears to transparent: the picture behind shows
	var ce := Environment.new()
	ce.background_mode = Environment.BG_CLEAR_COLOR
	ce.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_camera.environment = ce
	_vp.add_child(_camera)
	# the car maker's logo (the block of its card in the game's car select, 0722) in the corner of the picture
	_card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	sb.border_color = RaceHud.AMBER
	sb.set_border_width_all(1)
	sb.set_content_margin_all(4)
	_card.add_theme_stylebox_override("panel", sb)
	_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_card.offset_left = -12
	_card.offset_right = -12
	_card.offset_top = 12
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	frame.add_child(_card)
	_gizmo = Gizmo.new()
	_gizmo.picker = self
	_gizmo.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_gizmo.offset_left = -12 - Gizmo.SIZE
	_gizmo.offset_right = -12
	_gizmo.offset_top = 12
	_gizmo.offset_bottom = 12 + Gizmo.SIZE
	_gizmo.visible = false
	frame.add_child(_gizmo)
	_maker_logo = TextureRect.new()
	_maker_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_maker_logo.stretch_mode = TextureRect.STRETCH_SCALE
	_maker_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_maker_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(col)
	col.add_child(_maker_logo)
	_handling = Label.new()
	_handling.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_handling.add_theme_color_override("font_color", RaceHud.AMBER)
	_handling.add_theme_font_size_override("font_size", 22)
	_handling.add_theme_font_override("font", MenuFont.bold())
	col.add_child(_handling)
	# full screen / back, and how the mouse moves the view
	_full_btn = Button.new()
	_full_btn.text = "Full screen"
	_full_btn.focus_mode = Control.FOCUS_NONE
	_full_btn.position = Vector2(10, 10)
	_full_btn.pressed.connect(func(): set_full_screen(_full_layer == null))
	frame.add_child(_full_btn)
	_chrome.append(_full_btn)
	# full screen only: the textures shifts of the car's model (CarView.tex_shift: body x, y, lights x, y, -50 % .. 150 %
	# of a texel), set here only, while looking at the car close: the reference values (CarView.TEX_SHIFTS) or the
	# player's own (Settings tex_models/<model>); a slider moved makes the four as shown the player's own, "Reference
	# values" forgets them
	_uv_panel = PanelContainer.new()
	var usb := StyleBoxFlat.new()
	usb.bg_color = Color(0, 0, 0, 0.7)
	usb.border_color = RaceHud.AMBER
	usb.set_border_width_all(1)
	usb.set_content_margin_all(8)
	_uv_panel.add_theme_stylebox_override("panel", usb)
	_uv_panel.visible = false
	frame.add_child(_uv_panel)
	# bottom left, over the mouse hint
	_uv_panel.anchor_top = 1.0
	_uv_panel.anchor_bottom = 1.0
	_uv_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_uv_panel.offset_left = 10
	_uv_panel.offset_top = -36
	_uv_panel.offset_bottom = -36
	var ucol := VBoxContainer.new()
	_uv_panel.add_child(ucol)
	_uv_title = Label.new()
	_uv_title.add_theme_font_size_override("font_size", 14)
	_uv_title.add_theme_color_override("font_color", RaceHud.AMBER)
	ucol.add_child(_uv_title)
	for axis: Array in [["Body across", UV_KEYS[0]], ["Body up / down", UV_KEYS[1]], ["Lights across", UV_KEYS[2]],
			["Lights up / down", UV_KEYS[3]]]:
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = axis[0]
		l.custom_minimum_size.x = 130
		l.add_theme_font_size_override("font_size", 14)
		var sl := HSlider.new()
		sl.min_value = -50
		sl.max_value = 150
		sl.step = 1
		sl.custom_minimum_size.x = 220
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.focus_mode = Control.FOCUS_NONE
		var v := Label.new()
		v.custom_minimum_size.x = 56
		v.add_theme_font_size_override("font_size", 14)
		sl.value_changed.connect(func(x: float):
			v.text = "%d %%" % int(x)
			_uv_store())
		row.add_child(l)
		row.add_child(sl)
		row.add_child(v)
		ucol.add_child(row)
		_uv_sliders[axis[1]] = [sl, v]
	var common := Button.new()
	common.text = "Reference values (forget the ones set here)"
	common.focus_mode = Control.FOCUS_NONE
	common.add_theme_font_size_override("font_size", 14)
	common.pressed.connect(func():
		var st := get_node_or_null("/root/Settings")
		if st and _uv_model != "":
			st.erase_value("tex_models/" + _uv_model)
			st.save()
			if _view:
				_view.apply_tex_model()
		_uv_refresh())
	ucol.add_child(common)
	# bottom right: the car's lights on (as on a night course: headlights, their flares, the tail lights), the garage
	# picture off (the car on black)
	var tools := HBoxContainer.new()
	tools.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	tools.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tools.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tools.offset_left = -10
	tools.offset_right = -10
	tools.offset_top = -36
	tools.offset_bottom = -36
	frame.add_child(tools)
	_chrome.append(tools)
	var lights_btn := Button.new()
	lights_btn.text = "Headlights"
	lights_btn.toggle_mode = true
	lights_btn.focus_mode = Control.FOCUS_NONE
	lights_btn.toggled.connect(func(on: bool): headlights_on = on)
	tools.add_child(lights_btn)
	var bg_btn := Button.new()
	bg_btn.text = "Background"
	bg_btn.toggle_mode = true
	bg_btn.button_pressed = true
	bg_btn.focus_mode = Control.FOCUS_NONE
	bg_btn.toggled.connect(func(on: bool):
		_bg.texture = _bg_tex if on else null)
	tools.add_child(bg_btn)
	# layers of the model (body, reflections, tread, bevel, rim faces, brakes, lights), shown or hidden to look
	# at each one alone
	var layers_btn := Button.new()
	layers_btn.text = "Layers"
	layers_btn.focus_mode = Control.FOCUS_NONE
	layers_btn.position = Vector2(118, 10)
	layers_btn.pressed.connect(func(): _layers_panel.visible = not _layers_panel.visible)
	frame.add_child(layers_btn)
	_chrome.append(layers_btn)
	_layers_panel = PanelContainer.new()
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color(0, 0, 0, 0.7)
	lsb.border_color = RaceHud.AMBER
	lsb.set_border_width_all(1)
	lsb.set_content_margin_all(6)
	_layers_panel.add_theme_stylebox_override("panel", lsb)
	_layers_panel.position = Vector2(10, 48)
	_layers_panel.visible = false
	frame.add_child(_layers_panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	_layers_panel.add_child(list)
	for layer: String in CarView.LAYERS:
		var cb := CheckBox.new()
		cb.text = layer
		cb.button_pressed = true
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 14)
		cb.toggled.connect(func(on: bool): _set_layer_shown(layer, on))
		list.add_child(cb)
	# full screen only: the levels of detail (the button goes round them)
	_lod_btn = Button.new()
	_lod_btn.focus_mode = Control.FOCUS_NONE
	_lod_btn.position = Vector2(290, 10)   # (after Color)
	_lod_btn.visible = false
	_lod_btn.pressed.connect(func(): set_lod_level((lod_level + 1) % LOD_NAMES.size()))
	frame.add_child(_lod_btn)
	# paint of the team cars (not the extras or the PAC-MAN)
	_paint_btn = Button.new()
	_paint_btn.text = "Color"
	_paint_btn.focus_mode = Control.FOCUS_NONE
	_paint_btn.position = Vector2(200, 10)
	_paint_btn.visible = false
	_paint_btn.pressed.connect(func():
		_paint_panel.visible = not _paint_panel.visible
		_layers_panel.visible = false)
	layers_btn.pressed.connect(func(): _paint_panel.visible = false)
	frame.add_child(_paint_btn)
	_paint_panel = PanelContainer.new()
	_paint_panel.add_theme_stylebox_override("panel", lsb)
	_paint_panel.position = Vector2(10, 48)
	_paint_panel.visible = false
	frame.add_child(_paint_panel)
	var pcol := VBoxContainer.new()
	pcol.add_theme_constant_override("separation", 4)
	_paint_panel.add_child(pcol)
	_livery_btn = Button.new()
	_livery_btn.text = "Team livery"
	_livery_btn.focus_mode = Control.FOCUS_NONE
	_livery_btn.add_theme_font_size_override("font_size", 14)
	_livery_btn.pressed.connect(func(): set_paint(-1))
	pcol.add_child(_livery_btn)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	pcol.add_child(grid)
	for c in 16:
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(30, 30)
		sw.focus_mode = Control.FOCUS_NONE
		sw.tooltip_text = "Color %d" % (c + 1)
		sw.pressed.connect(func(): set_paint(c))
		grid.add_child(sw)
		_swatches.append(sw)
	var hint := Label.new()
	hint.text = "mouse: left orbit · right pan · wheel zoom · double-click game view · right stick: orbit · L3 + stick: zoom"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 3)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 8
	hint.offset_top = -22
	hint.offset_bottom = -4
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(hint)
	_chrome.append(hint)
	# under the picture: maker and model, stage and top speed (the list is in the menu, Main)
	var names := VBoxContainer.new()
	names.custom_minimum_size = Vector2(420, 72)
	names.add_theme_constant_override("separation", 0)
	add_child(names)
	_chrome.append(names)
	_title = Label.new()
	_title.clip_text = true
	_title.custom_minimum_size = Vector2(420, 36)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_font_override("font", MenuFont.bold())
	_title.add_theme_color_override("font_color", RaceHud.AMBER)
	names.add_child(_title)
	_info = Label.new()
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.add_theme_font_size_override("font_size", 20)
	names.add_child(_info)


## Bare mode: the picture fills the picker (which the caller sizes), black behind the car; the paint is set by the
## caller (set_paint, paint_count).
func set_bare() -> void:
	bare = true
	for c in _chrome:
		c.visible = false
	_paint_btn.visible = false
	_paint_panel.visible = false
	_layers_panel.visible = false
	_card.visible = false
	_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.custom_minimum_size = Vector2.ZERO
	reset_view()


## The number of paint colours of the item shown (0: no painted version: the extras, the PAC-MAN).
func paint_count() -> int:
	var pe: String = _items[selected].get("paint_entry", "") if selected >= 0 and selected < _items.size() else ""
	if pe == "":
		return 0
	_paint_ui()
	return (_paint_cache[pe] as Array).size()


## The colour of paint c of the item shown (its swatch), or black.
func paint_colour(c: int) -> Color:
	var pe: String = _items[selected].get("paint_entry", "") if selected >= 0 and selected < _items.size() else ""
	var sws: Array = _paint_cache.get(pe, [])
	return Color.html(sws[c]) if c >= 0 and c < sws.size() else Color.BLACK


## The mouse on the picture: orbit, pan, zoom, back to the game's view.
func _frame_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom * (0.9 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.9), 0.3, 3.0)
			_user_view = true
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			reset_view()
		_frame.accept_event()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_orbit_yaw -= mm.relative.x * 0.01
			_orbit_pitch = clampf(_orbit_pitch + mm.relative.y * 0.01, _pitch_min(), _pitch_max())
			_user_view = true
		elif mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			var k := _view_distance() * 0.0016
			_pan += (-_camera.global_basis.x * mm.relative.x + _camera.global_basis.y * mm.relative.y) * k
			_user_view = true
		_frame.accept_event()


## The view's pitch range (added to the game's): full screen, from straight under to straight over the car (the
## gizmo's views); else above the floor of the garage picture, at most steeply down.
func _pitch_min() -> float:
	return -PI / 2.0 + 0.002 - atan(0.19) if _full_layer else -0.35


func _pitch_max() -> float:
	return PI / 2.0 - 0.002 - atan(0.19) if _full_layer else 1.3


## Full screen, the gizmo: the view along the car's axis `axis` (the body's space, Godot axes: -Z its front),
## from that side, the car no longer turning.
func view_along(axis: Vector3) -> void:
	var d := (_car_basis() * axis).normalized()
	_orbit_yaw = atan2(d.x, d.z)
	_orbit_pitch = clampf(asin(clampf(d.y, -1.0, 1.0)) - atan(0.19), _pitch_min(), _pitch_max())
	_user_view = true


## The car's basis and the camera's (the gizmo).
func view_bases() -> Array[Basis]:
	return [_car_basis(), _camera.global_basis]


## The car body's axes (its parts turned within the holder: the body's own, Godot axes, the front along -Z).
func _car_basis() -> Basis:
	var body := _view.parts.get("body") as Node3D if _view else null
	if body:
		return body.global_basis.orthonormalized()
	return _holder.global_basis if _holder else Basis()


## Back to the game's view, the car turning again (bare: farther, the car higher on the screen, clear of the texts
## under it).
func reset_view() -> void:
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0
	_zoom = bare_zoom if bare else 1.0
	_pan = Vector3(0, -bare_lower * _size, 0) if bare else Vector3.ZERO
	_user_view = false


## The picture over the whole window (in its own layer), or back in its place in the menu.
func set_full_screen(on: bool) -> void:
	if on == (_full_layer != null):
		return
	if on:
		_full_layer = CanvasLayer.new()
		_full_layer.layer = 20
		add_child(_full_layer)
		remove_child(_frame)
		var back := ColorRect.new()
		back.color = Color.BLACK
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		_full_layer.add_child(back)
		back.add_child(_frame)
		_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_full_btn.text = "Back"
		_uv_refresh()
		_card.visible = false
	else:
		_frame.get_parent().remove_child(_frame)
		_full_layer.queue_free()
		_full_layer = null
		add_child(_frame)
		move_child(_frame, 1)   # under the team line
		_frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_frame.custom_minimum_size = Vector2(576, 324)
		_full_btn.text = "Full screen"
		set_lod_level(0)
	_uv_panel.visible = on and not bare
	_gizmo.visible = on and not bare
	if not on:
		_card.visible = _card_wanted and not bare
		# (the gizmo's views go further up and down than the mouse's: back within its range)
		_orbit_pitch = clampf(_orbit_pitch, -0.35, 1.3)
	_lod_btn.visible = on and lod_tools
	_lod_text()


## Full screen: level of detail `k` of the car shown (its simplified bodies built at the first level asked for: the
## car made again).
func set_lod_level(k: int) -> void:
	lod_level = k
	if _view and k > 0 and _view.lods.is_empty() and AssetPath.exists(
			"res://data/cars/car_%s/car_%s_lod1.bin" % [_shown, _shown]):
		var e := _shown
		_shown = ""
		_show(e)
	elif _view:
		_view.set_lod(k)
	_lod_text()


## The LOD button's text: the level shown, its triangles (the body or its simplified one, the wheels at level 0).
func _lod_text() -> void:
	if _lod_btn == null:
		return
	var t: String = LOD_NAMES[lod_level]
	if _view:
		if lod_level > 0 and _view.lods.is_empty():
			t += ": none for this car"
		else:
			var tris := 0
			var meshes: Array = _view.parts.values() if _view.lod == 0 else [_view.lods.get(_view.lod)]
			for mi in meshes:
				if mi is MeshInstance3D and (mi as MeshInstance3D).visible and (mi as MeshInstance3D).mesh:
					var m: Mesh = (mi as MeshInstance3D).mesh
					if mi == _view.parts.get("shadow"):
						continue
					for i in m.get_surface_count():
						var a := m.surface_get_arrays(i)
						var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
						tris += (idx.size() if not idx.is_empty() else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
			t += "   %d triangles" % tris
	_lod_btn.text = t + "   ▶"


func _unhandled_input(ev: InputEvent) -> void:
	if _full_layer != null and (ev.is_action_pressed("ui_cancel") or ev.is_action_pressed("r4_menu")):
		set_full_screen(false)
		get_viewport().set_input_as_handled()


## L1 / R1 (r4_team_prev / r4_team_next: shoulders, Q / E) and L2 / R2 (r4_maker_prev / r4_maker_next: triggers,
## Page Up / Down) while the menu shows: the menu's Team and Marque filters; taken before the focused control (an
## open list keeps them). Not in bare mode (the Time Attack menu reads them itself).
func _input(ev: InputEvent) -> void:
	if bare or not is_visible_in_tree():
		return
	if ev.is_action_pressed("r4_team_prev") or ev.is_action_pressed("r4_team_next"):
		team_step.emit(-1 if ev.is_action_pressed("r4_team_prev") else 1)
		get_viewport().set_input_as_handled()
	elif ev.is_action_pressed("r4_maker_prev") or ev.is_action_pressed("r4_maker_next"):
		maker_step.emit(-1 if ev.is_action_pressed("r4_maker_prev") else 1)
		get_viewport().set_input_as_handled()


## Faces of both sides or not (Options: CarView.double_sided) on the car shown.
func apply_sides() -> void:
	if _view:
		_view.apply_sides()


## Anti-aliasing of the preview (menu option, the race view's).
func set_msaa(aa: Viewport.MSAA, ssaa := Viewport.SCREEN_SPACE_AA_DISABLED) -> void:
	_vp.msaa_3d = aa
	_vp.screen_space_aa = ssaa


## The maker's logo in the corner (maker_logo_<name without spaces>.png, 72 px high, PS1 pixels widened like the
## team logos), the handling (GRIP / DRIFT) under it.
func _show_maker(maker: String, handling := "") -> void:
	_handling.text = handling
	_handling.visible = handling != ""
	var f := "res://data/menu/maker_logo_%s.png" % maker.replace(" ", "")
	_card_wanted = maker != "" and AssetPath.exists(f)
	_card.visible = _card_wanted and _full_layer == null and not bare
	if _card_wanted:
		var t: Texture2D = AssetPath.res(f)
		_maker_logo.texture = t
		_maker_logo.custom_minimum_size = Vector2(72.0 * t.get_width() / t.get_height() * PIXEL_ASPECT, 72)
		_card.offset_left = _card.offset_right   # back to its minimum size, growing leftward and down
		_card.offset_bottom = _card.offset_top


## The list: {entry, title, info, maker} per car; `sel` shown.
func set_items(items: Array, sel: int) -> void:
	_items = items
	selected = -1
	select(sel)


func item_count() -> int:
	return _items.size()


func select(i: int) -> void:
	if _items.is_empty():
		selected = -1
		_title.text = "—"
		_info.text = ""
		_show_maker("")
		_show("")
		return
	selected = clampi(i, 0, _items.size() - 1)
	var it: Dictionary = _items[selected]
	_title.text = it["title"]
	_info.text = it["info"]
	_show_maker(it.get("maker", ""), it.get("handling", ""))
	_show(shown_entry())
	_paint_ui()
	if bare:
		_card.visible = false
		_paint_btn.visible = false
		_paint_panel.visible = false


## The entry on show (and raced: Main): the item's, or its painted version.
## The decal slots of the car shown (CarView.sticker_slots: none for a team livery).
func sticker_slots() -> PackedStringArray:
	return _view.sticker_slots() if _view else PackedStringArray()


## Decal `id` (-1 none) on slot `slot` of the car shown, kept for its entry (CarView.stickers).
func set_sticker(slot: int, id: Variant) -> void:
	if _view == null or slot < 0 or slot >= _view.sticker_slots().size():
		return
	var e := shown_entry()
	var a: Array = CarView.stickers.get(e, [])
	while a.size() < _view.sticker_slots().size():
		a.append(-1)
	a[slot] = id
	CarView.stickers[e] = a
	_view.set_sticker(slot, id)


## The sticker of slot `slot` (CarView.set_sticker's ids: a sample decal, "file:<name>", -1 none).
func sticker(slot: int) -> Variant:
	var a: Array = CarView.stickers.get(shown_entry(), [])
	var id: Variant = a[slot] if slot >= 0 and slot < a.size() else -1
	return int(id) if id is float else id


## The textures shift panel from the shown car's model: the values set here, else the reference ones.
func _uv_refresh() -> void:
	if _uv_title == null:
		return
	var e := shown_entry()
	_uv_model = CarView.model_of(e) if e != "" else ""
	var st := get_node_or_null("/root/Settings")   # (an autoload: not there in some tests)
	var set_here: Variant = st.get_value("tex_models/" + _uv_model) if st and _uv_model != "" else null
	var has_own: bool = set_here is Array and (set_here as Array).size() == 4
	var own: Array = CarView.tex_shift(_uv_model)
	var nm := e
	if _view and _view.get("_json") is Dictionary:
		nm = String((_view.get("_json") as Dictionary).get("name", e))
	_uv_title.text = "TEXTURES SHIFT: %s (model %s, %s)" % [nm, _uv_model, "set here" if has_own else "reference values"]
	for k in UV_KEYS.size():
		var x := float(own[k])
		var sv: Array = _uv_sliders[UV_KEYS[k]]
		(sv[0] as HSlider).set_value_no_signal(x)
		(sv[1] as Label).text = "%d %%" % int(x)


## A slider moved: the model's own values, the four as shown (tex_models/<model>), on the car shown.
func _uv_store() -> void:
	var st := get_node_or_null("/root/Settings")
	if st == null or _uv_model == "":
		return
	var v: Array = []
	for k: String in UV_KEYS:
		v.append(int((_uv_sliders[k][0] as HSlider).value))
	# (the reference values again: nothing set here)
	if v == CarView.TEX_SHIFTS.get(_uv_model, CarView.TEX_SHIFT_DEFAULT):
		st.erase_value("tex_models/" + _uv_model)
	else:
		st.set_value("tex_models/" + _uv_model, v)
	st.save()
	if _view:
		_view.apply_tex_model()
	_uv_title.text = _uv_title.text.replace("reference values", "set here")


func shown_entry() -> String:
	if selected < 0 or selected >= _items.size():
		return ""
	var it: Dictionary = _items[selected]
	var pe: String = it.get("paint_entry", "")
	return pe if paint >= 0 and pe != "" else it["entry"]


## The Couleur button and panel for the item: shown when it has a painted version, with that version's swatches.
func _paint_ui() -> void:
	var pe: String = _items[selected].get("paint_entry", "") if selected >= 0 and selected < _items.size() else ""
	_paint_btn.visible = pe != "" and not bare
	_paint_panel.visible = _paint_panel.visible and pe != "" and not bare
	if pe == "":
		return
	if not _paint_cache.has(pe):
		var cj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % pe))
		_paint_cache[pe] = cj.get("paint", {}).get("swatches", [])
	var sws: Array = _paint_cache[pe]
	for c in _swatches.size():
		_swatches[c].visible = c < sws.size()
		if c < sws.size():
			_swatch_style(c, Color.html(sws[c]))
	_livery_style()


func _show(entry: String) -> void:
	if entry == _shown:
		return
	_shown = entry
	if _holder:
		_holder.queue_free()
		_holder = null
	_view = null
	_car = null
	if entry == "":
		return
	R4.load_tables()
	if _path == null:
		var f := "res://data/courses/course_%04d/course.json" % COURSE
		_course_json = JSON.parse_string(FileAccess.get_file_as_string(f))
		_path = CoursePath.from_json(_course_json)
	var car_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % entry))
	_holder = Node3D.new()
	_holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_vp.add_child(_holder)
	_view = CarView.new()
	_view.build(car_json, entry, _holder, _course_json)
	_uv_refresh()
	if lod_level > 0:
		_view.build_lods()   # (full screen: a level of detail shown)
	_view.set_layer(CAR_LAYER)
	# the game's garage: its own reflection picture, a ceiling of spots (FUN_80014a84(0x19)), in the game's own pass
	_set_reflections()
	_view.set_paint(paint)
	for layer in _layers_off:
		_view.show_layer(layer, false)
	_car = CarPhysics.new()
	_car.setup(car_json, _path, 0)
	# settle on the grid: the suspension and the wheel hubs come to rest (placed straight after setup they are not)
	for k in SETTLE:
		_car.step()
	_view.place(_car, false)
	_pivot = _view.body_centre()
	var body := _view.parts.get("body") as MeshInstance3D
	if body:
		_size = (body.global_basis * body.get_aabb().size).length()
	# the car turns about the body's centre: its parts move with the holder from here on
	for p in _view.parts.values() + _view.lods.values():
		var n := p as Node3D
		var g := n.global_transform
		n.top_level = false
		n.transform = Transform3D(Basis.IDENTITY, -_pivot) * g
	_holder.global_transform = Transform3D(Basis.IDENTITY, _pivot)
	_set_reflections()
	_view.set_lod(lod_level)
	_lod_text()
	if bare and not _user_view:
		reset_view()   # its lowering follows the car's size
	_process(0.0)


## The bodywork's reflections as OPTIONS has them for the races: none, or the modern pass with a cube of SHOOTING
## HOOPS around the car (_shared_cube). (The game's PSX style, the garage's picture, no longer offered.)
func _set_reflections() -> void:
	_psx = reflections_off      # (_psx: reflections off)
	_view.set_env_style(false, AssetPath.res("res://data/menu/garage_env.png"))
	if _psx:
		_view.set_env_off(true)
		return
	_cube = _shared_cube()
	_view.use_cube(_cube.textures())
	_view.set_cube_centre(_pivot)
	_view.set_env_params(ENV_PARAMS)
	_view.set_env_off(not _cube_ready)     # (until its faces are rendered: not a pass on empty faces)


## The cube of the menus' reflections, shared by the pickers: its own world, SHOOTING HOOPS' sky and lit scenery seen from
## the road at SKY_SEGMENT, rendered once. The course's far colour for that one picture (put back).
static func _shared_cube() -> CarReflections:
	if _cube_shared != null:
		return _cube_shared
	var host := SubViewport.new()
	host.own_world_3d = true
	host.size = Vector2i(2, 2)
	host.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var dir := "res://data/courses/course_%04d/" % SKY_COURSE
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "course.json"))
	var course := Node3D.new()
	course.scale = Vector3.ONE * R4.UNIT
	Race.add_chunks(course, dir, SKY_COURSE, d)
	host.add_child(course)
	var seg: Dictionary = d["segments"][SKY_SEGMENT]
	var at := Vector3((float(seg["x"]) - 0x8000) * R4.UNIT, 0.0, -(float(seg["z"]) - 0x8000) * R4.UNIT)
	at.y = _road_y(course, at) + 0.7
	var sky := Race.build_sky(dir, SKY_COURSE)
	for mi in sky.get_children():
		(mi as MeshInstance3D).set_instance_shader_parameter("view_fade", 0.0)   # (not the race's tunnels)
	sky.position = at
	host.add_child(sky)
	var cube := CarReflections.new()
	cube.global = false
	host.add_child(cube)
	cube.build(0xfffff)
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.tonemap_exposure = SKY_EXPOSURE
	for vp: SubViewport in cube.get("_views"):
		(vp.get_child(0) as Camera3D).environment = e
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(host)
	cube.set_meta("at", at)
	_cube_shared = cube
	return cube


## The road's height under `at`: the median height of the course's vertices near it.
static func _road_y(course: Node3D, at: Vector3) -> float:
	var ys: Array[float] = []
	var x := at.x / R4.UNIT
	var z := at.z / R4.UNIT
	for mi in course.get_children():
		var mesh: ArrayMesh = (mi as MeshInstance3D).mesh
		for k in mesh.get_surface_count():
			var v: PackedVector3Array = mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]
			for i in range(0, v.size(), 3):
				if absf(v[i].x - x) < 200.0 and absf(v[i].z - z) < 200.0:
					ys.append(v[i].y)
	ys.sort()
	return ys[ys.size() / 2] * R4.UNIT if not ys.is_empty() else 0.0


## The shared cube rendered with the course's own far colour, for its one picture.
static func _step_cube() -> void:
	if _cube_shared == null or not _cube_shared.is_inside_tree():
		return
	if not _cube_done:
		_cube_done = true
		RenderingServer.global_shader_parameter_set(&"r4_far", Vector3(0.27, 0.27, 0.24))
		RenderingServer.global_shader_parameter_set(&"r4_cue_scale", 1.0)
		var tree := Engine.get_main_loop() as SceneTree
		tree.create_timer(0.25).timeout.connect(func():
			RenderingServer.global_shader_parameter_set(&"r4_far", Race.far_colour)
			_cube_ready = true)
	_cube_shared.step(_cube_shared.get_meta("at"), true)


## Paint `c` of the car shown (-1 the team livery; Main takes shown_entry and `paint` into the race): the painted
## version is built when the livery changes to a colour, the colour changed on it otherwise.
func set_paint(c: int) -> void:
	paint = c
	var e := shown_entry()
	if e != _shown:
		_show(e)
	elif _view:
		_view.set_paint(c)
	for k in _swatches.size():
		var sb := _swatches[k].get_theme_stylebox("normal") as StyleBoxFlat
		if sb:
			_swatch_style(k, sb.bg_color)
	_livery_style()


func _livery_style() -> void:
	_livery_btn.add_theme_color_override("font_color", RaceHud.AMBER if paint < 0 else Color.WHITE)


func _swatch_style(k: int, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = RaceHud.AMBER if k == paint else Color(1, 1, 1, 0.25)
	sb.set_border_width_all(3 if k == paint else 1)
	for st in ["normal", "hover", "pressed"]:
		_swatches[k].add_theme_stylebox_override(st, sb)


func _set_layer_shown(layer: String, on: bool) -> void:
	if on:
		_layers_off.erase(layer)
	else:
		_layers_off[layer] = true
	if _view:
		_view.show_layer(layer, on)


## The viewport in real pixels: the frame's size times the scale of the interface on screen.
func _fit_viewport() -> void:
	var k := get_viewport().get_final_transform().get_scale()
	var px := Vector2i((_frame.size * k).round()).max(Vector2i(16, 16))
	if _vp.size != px:
		_vp.size = px


func _process(delta: float) -> void:
	# hidden (the main menu, a race): the preview is not rendered
	var shown := is_visible_in_tree()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
	if not shown:
		return
	_fit_viewport()
	# the race leaves its own pass state in the global
	RenderingServer.global_shader_parameter_set("r4_env", 1.0 if _view else 0.0)
	if _view == null:
		return
	if reflections_off != _psx:
		_set_reflections()
	if _cube and not _psx:
		_step_cube()
		_view.set_env_off(not _cube_ready)
	_stick(delta)
	if not _user_view:
		_angle = fmod(_angle + delta * TURN, TAU)
	_holder.global_transform = Transform3D(Basis(Vector3.UP, _angle), _pivot)
	# the game's view: fixed, a little above, the car low in the frame (on the lit floor of the picture); the mouse
	# orbits, zooms and pans from there
	var d := maxf(_size * 1.55, 5.0)
	var target := _pivot + Vector3(0, d * 0.07, 0) + _pan
	var pitch := atan(0.19) + _orbit_pitch
	var eye := target + Vector3(sin(_orbit_yaw) * cos(pitch), sin(pitch), cos(_orbit_yaw) * cos(pitch)) * _view_distance()
	_camera.global_transform = Transform3D.IDENTITY.translated(eye).looking_at(target, Vector3.UP)
	_light()
	_view.lighting.flags = (_view.lighting.flags & ~1) | (1 if headlights_on else 0)
	_view.update_lights(_car, _camera, false)


## The right stick (of pad `stick_device`) on the picture: it orbits (across round the car, up and down over it: the stick down raises the
## view, as the race camera's and the mouse's drag); L3 held, up and down zooms instead; L3 clicked and let go
## without zooming returns to the game's view.
func _stick(delta: float) -> void:
	if stick_device < 0 and stick_device != ANY_PAD:
		return
	var v := Vector2.ZERO
	var click := false
	for d: int in (Input.get_connected_joypads() if stick_device == ANY_PAD else [stick_device]):
		if WheelInput.owns(d):
			continue   # (a wheel's axes are no stick: WheelInput.pad_axis)
		var dv := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X), Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y))
		if dv.length() > v.length():
			v = dv
		click = click or Input.is_joy_button_pressed(d, JOY_BUTTON_RIGHT_STICK)
	if click and not _stick_click:
		_stick_zoomed = false
	if v.length() > STICK_DEADZONE:
		if click:
			if absf(v.y) > STICK_DEADZONE:
				_zoom = clampf(_zoom * exp(v.y * delta * STICK_ZOOM), 0.3, 3.0)
				_stick_zoomed = true
		else:
			_orbit_yaw -= v.x * delta * STICK_ORBIT
			_orbit_pitch = clampf(_orbit_pitch + v.y * delta * STICK_PITCH, _pitch_min(), _pitch_max())
		_user_view = true
	if _stick_click and not click and not _stick_zoomed:
		reset_view()
	_stick_click = click


## Camera to target, m: the game's view (5 m or 1.55 x the body's diagonal, along a slope of 0.19) times the zoom.
func _view_distance() -> float:
	return maxf(_size * 1.55, 5.0) * sqrt(1.0 + 0.19 * 0.19) * _zoom


## The studio rig into the car's model space (LLM rows, as CarLighting.light_rows gives them), LCM and BK.
func _light() -> void:
	var body := _view.parts.get("body") as Node3D
	if body == null:
		return
	var to_model := body.global_basis.orthonormalized().transposed()
	var rows: Array[Vector3] = []
	var cols: Array[Vector3] = []
	for l in LIGHTS:
		rows.append(to_model * (l[0] as Vector3).normalized())
		cols.append(l[1])
	var lcm := Basis(cols[0], cols[1], cols[2])   # columns: the light colours
	_view.set_lighting(rows, lcm, AMBIENT)


## Full screen (in place of the maker's logo): an orientation gizmo as the editors' (Godot, Blender): the car's axes
## X (red), Y (green), Z (blue) as the camera sees them, the positive ends filled and named, the negative ones
## hollow, the nearer drawn over the farther; a click on an end views the car from that side (CarPicker.view_along).
class Gizmo extends Control:
	const SIZE := 110.0
	const BALL := 11.0
	const COLOURS := [Color(0.96, 0.3, 0.35), Color(0.55, 0.85, 0.25), Color(0.3, 0.55, 0.96)]
	var picker: Node
	var _ends: Array = []    # [screen point, depth, axis (car space), colour, name or ""], far to near

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(SIZE, SIZE)

	func _process(_d: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		if picker == null or picker.get("_holder") == null:
			return
		var bases: Array[Basis] = picker.call("view_bases")
		var to_view: Basis = bases[1].inverse() * bases[0]
		var c := Vector2(SIZE, SIZE) * 0.5
		var r := SIZE * 0.5 - BALL - 2.0
		draw_circle(c, SIZE * 0.5, Color(0, 0, 0, 0.35))
		_ends.clear()
		for k in 3:
			for sgn: float in [1.0, -1.0]:
				var a := Vector3.ZERO
				a[k] = sgn
				var v := to_view * a
				_ends.append([c + Vector2(v.x, -v.y) * r, v.z, a, COLOURS[k], "XYZ"[k] if sgn > 0.0 else ""])
		_ends.sort_custom(func(p: Array, q: Array): return float(p[1]) < float(q[1]))
		var font := get_theme_default_font()
		for e: Array in _ends:
			var col: Color = e[3]
			var pt: Vector2 = e[0]
			if e[4] != "":
				draw_line(c, pt, col, 2.0, true)
				draw_circle(pt, BALL, col)
				draw_string(font, pt + Vector2(-5, 5), e[4], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.BLACK)
			else:
				draw_circle(pt, BALL, Color(col, 0.35))
				draw_arc(pt, BALL, 0.0, TAU, 24, col, 1.5, true)

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		accept_event()
		# the nearest end under the pointer (the ones drawn last first)
		for i in range(_ends.size() - 1, -1, -1):
			if (mb.position - (_ends[i][0] as Vector2)).length() <= BALL + 2.0:
				picker.call("view_along", _ends[i][2])
				return
