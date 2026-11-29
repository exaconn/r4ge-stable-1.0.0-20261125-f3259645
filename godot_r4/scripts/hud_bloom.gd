## The race HUD's light (headlights on, every style): a soft blur of light round what lights up on the dials (the
## tachometer's bars or ring, its numbers, the needle, the speed), added over the HUD, as GlowLayer does for the
## menus' outlines. Baked: each lit piece (a sprite: add_sprite, drawn in colours above 1 by its function, round its
## own origin) is rendered once, all together, in an HDR 2D viewport with a bloom (glow) at the window's pixel size,
## and kept as a picture; each frame `draw_fn(self, canvas)` only lays these pictures where they go (put: moved,
## turned; put_arc: a ring's picture shown from its start to an angle), added to the HUD: no blur on the GPU while
## racing. Baked again when the window's scale changes. Or live (OPTIONS > Video "HUD bloom", `baked` off: the first
## version): each frame `live_fn(canvas)` draws the lit parts in the HUD's units in an HDR viewport over `region` (the
## dial and a margin), blurred there and added with the region's edges faded out (about 0.5 ms of a frame's GPU time
## at 1080p, the baked sprites about 0.1). Not in the game.
class_name HudBloom
extends Control

const GAIN := 2.0                    # the colours' HDR brightness (> 1 blooms)
const MARGIN := 70.0                 # HUD units baked round each sprite: the blur's reach
const GAP := 48                      # pixels between the sprites while baked (their blurs apart)
const SOFT := 18.0                   # put_arc: the lit end fades over this (HUD units), as the blur round a ring's end
static var strength := 1.0           # OPTIONS > Game "HUD bloom": 0 (none) to 1, the light added times this
static var baked := true             # OPTIONS > Video "HUD bloom": baked sprites, or blurred every frame (live)

var draw_fn: Callable                # baked: draw_fn(self, canvas) lays the sprites
var live_fn: Callable                # live: live_fn(canvas) draws the lit parts (HUD units, hot colours)
var region := Rect2()                # live: what is rendered (HUD units); empty: the whole HUD
var on := false:
	set(v):
		on = v and strength > 0.0
		visible = on
		if _live_vp and not on:
			_live_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
var _jobs: Array = []                # [key, Rect2 (local, HUD units: what fn draws), fn(canvas), halo only]
var _sprites := {}                   # key: [Texture2D, Rect2 (local, HUD units, its margin included)]
var _scale := 0.0                    # the HUD-unit-to-pixel scale baked at
var _baking := false
var _warm_left := 4                  # frames of _warm still to do
var _canvas: Control
var _mat: ShaderMaterial
var _live_vp: SubViewport
var _live_canvas: Control
var _live_shown: TextureRect
var _live_mat: ShaderMaterial


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(func():
		if draw_fn.is_valid() and not _sprites.is_empty():
			draw_fn.call(self, _canvas))
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	# the sprite's colour added, its edges faded out (what the blur still had there); put_arc's sprites (vertex
	# colour g = 1) cut at an angle: b the ring's start, a how far it is lit (turns), a quarter turn before the start
	# kept (the ring's own glow there)
	_mat.shader.code = """shader_type canvas_item;
render_mode blend_add;
uniform float strength = 1.0;
uniform float soft_px = 30.0;
varying vec4 p;
void vertex() { p = COLOR; }
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	vec2 e = smoothstep(vec2(0.0), vec2(0.1), UV) * smoothstep(vec2(1.0), vec2(0.9), UV);
	float m = 1.0;
	if (p.g < 0.5) {
		m = p.a;   // put's level (a ring's segment lit in part)
	} else {
		vec2 d = (UV - 0.5) / TEXTURE_PIXEL_SIZE;
		float a = mod(atan(d.y, d.x) - p.b * TAU + 0.25 * PI, TAU) - 0.25 * PI;
		m = clamp((p.a * TAU - a) * length(d) / soft_px + 0.5, 0.0, 1.0);
	}
	COLOR = vec4(c * strength * e.x * e.y * m, 1.0);
}
"""
	_canvas.material = _mat
	add_child(_canvas)
	visible = false


## A piece of light to bake: `fn(canvas)` draws it (HudBloom.hot colours) round its origin, within `rect` (local).
## For put_arc, `rect` centred on the ring's centre. `halo_only` (text): the drawing itself taken out of its
## picture, its blur alone kept: the HUD draws the glyphs at the window's size and on whole pixels, the bake at its
## own (fs scaled, other pixels), and their copy added over them came out a pixel aside (a grey edge on some digits).
func add_sprite(key: String, rect: Rect2, fn: Callable, halo_only := false) -> void:
	_jobs.append([key, rect, fn, halo_only])
	_scale = 0.0


## The sprite `key`, its origin at `at` (HUD units), turned by `angle`, its light times `level` (0 .. 1).
func put(cv: CanvasItem, key: String, at: Vector2, angle := 0.0, level := 1.0) -> void:
	var s: Array = _sprites.get(key, [])
	if s.is_empty() or level <= 0.0:
		return
	cv.draw_set_transform(at, angle)
	cv.draw_texture_rect(s[0], s[1], false, Color(1, 0, 0, clampf(level, 0.0, 1.0)))
	cv.draw_set_transform(Vector2.ZERO)


## The ring sprite `key` centred on `at`, shown from the angle `a0` clockwise to `a1` (screen radians).
func put_arc(cv: CanvasItem, key: String, at: Vector2, a0: float, a1: float) -> void:
	var s: Array = _sprites.get(key, [])
	if s.is_empty():
		return
	cv.draw_texture_rect(s[0], Rect2(at + (s[1] as Rect2).position, (s[1] as Rect2).size), false,
			Color(1, 1, fposmod(a0, TAU) / TAU, clampf((a1 - a0) / TAU, 0.0, 1.0)))


func _process(_delta: float) -> void:
	var k := get_viewport_transform().get_scale().x
	if _warm_left > 0 and baked and get_parent().is_visible_in_tree():
		_warm(k)
	if not on or not is_visible_in_tree():
		return
	_canvas.visible = baked
	if _live_vp:
		_live_shown.visible = not baked
		_live_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if baked else SubViewport.UPDATE_ALWAYS
	if not baked:
		_live(k)
		return
	if k > 0.0 and not is_equal_approx(k, _scale) and not _baking and not _jobs.is_empty():
		_bake(k)
	_mat.set_shader_parameter("strength", strength)
	_mat.set_shader_parameter("soft_px", SOFT * k)
	_canvas.queue_redraw()


## While the race loads (hidden by its black), not at the first headlights in the race, where they stopped the game
## on a frame or more: the sprites baked (a read-back of the GPU's picture), then drawn a few frames at no strength
## (the blend's pipeline made on the GPU).
func _warm(k: float) -> void:
	if _baking or k <= 0.0 or _jobs.is_empty():
		return
	if not is_equal_approx(k, _scale):
		_bake(k)
		return
	_warm_left -= 1
	visible = _warm_left > 0 or on
	_mat.set_shader_parameter("strength", 0.0 if not on else strength)
	_canvas.queue_redraw()


## The live light: `region` rendered at the window's pixel size each frame, blurred, added over the HUD.
func _live(k: float) -> void:
	if _live_vp == null:
		_live_vp = _glow_viewport(Vector2i(1280, 720))
		_live_vp.transparent_bg = true
		_live_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_live_canvas = Control.new()
		_live_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_live_canvas.draw.connect(func():
			if live_fn.is_valid():
				live_fn.call(_live_canvas))
		var add_lines := CanvasItemMaterial.new()
		add_lines.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_live_canvas.material = add_lines
		_live_vp.add_child(_live_canvas)
		add_child(_live_vp)
		_live_shown = TextureRect.new()
		_live_shown.texture = _live_vp.get_texture()
		_live_shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_live_shown.stretch_mode = TextureRect.STRETCH_SCALE
		_live_shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_live_mat = ShaderMaterial.new()
		_live_mat.shader = Shader.new()
		# the region's edges faded out: the blur reaches past them
		_live_mat.shader.code = """shader_type canvas_item;
render_mode blend_add;
uniform float strength = 1.0;
void fragment() {
	vec2 e = smoothstep(vec2(0.0), vec2(0.22), UV) * smoothstep(vec2(1.0), vec2(0.78), UV);
	COLOR = vec4(texture(TEXTURE, UV).rgb * strength * e.x * e.y, 1.0);
}
"""
		_live_shown.material = _live_mat
		add_child(_live_shown)
	_live_mat.set_shader_parameter("strength", strength)
	var r := region if region.has_area() else Rect2(Vector2.ZERO, size)
	var px := Vector2i((r.size * k).round())
	if px.x > 0 and px != _live_vp.size:
		_live_vp.size = px
	_live_shown.position = r.position
	_live_shown.size = r.size
	var ks := Vector2(_live_vp.size) / r.size
	_live_canvas.size = size
	_live_canvas.scale = ks
	_live_canvas.position = -r.position * ks
	_live_canvas.queue_redraw()


## A 2D HDR viewport with the HUD's bloom (glow) on a black ground (added: black adds nothing); `glow` false: none.
func _glow_viewport(sz: Vector2i, glow := true) -> SubViewport:
	var vp := SubViewport.new()
	vp.use_hdr_2d = true
	vp.own_world_3d = true
	vp.size = sz
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = glow
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.9
	env.glow_intensity = 0.7
	env.glow_bloom = 0.0
	for lv in 7:
		env.set_glow_level(lv, lv >= 1 and lv <= 4)
	we.environment = env
	vp.add_child(we)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = Vector2(4096, 4096)
	vp.add_child(black)
	return vp


## Every sprite rendered once, side by side in one HDR viewport with the bloom, then cut out as pictures.
func _bake(k: float) -> void:
	_baking = true
	var places: Array[Rect2i] = []
	var x := GAP
	var y := GAP
	var row := 0
	var w := GAP
	for j in _jobs:
		var sz := Vector2i((((j[1] as Rect2).size + Vector2.ONE * MARGIN * 2.0) * k).ceil())
		if x + sz.x + GAP > 4096 and x > GAP:
			x = GAP
			y += row + GAP
			row = 0
		places.append(Rect2i(Vector2i(x, y), sz))
		x += sz.x + GAP
		w = maxi(w, x)
		row = maxi(row, sz.y)
	# the sprites with their bloom (vp), the same without (bare: the drawings alone), and the first less the second
	# (halo: the blur alone, for the halo_only sprites), each viewport its own copy of the drawing
	var vp := _glow_viewport(Vector2i(w, y + row + GAP))
	var bare := _glow_viewport(vp.size, false)
	var jobs := _jobs.duplicate()
	for v: SubViewport in [vp, bare]:
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
		var cv := Control.new()
		cv.size = Vector2(v.size)
		var add_lines := CanvasItemMaterial.new()
		add_lines.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		cv.material = add_lines
		cv.draw.connect(func():
			for i in jobs.size():
				var r: Rect2 = jobs[i][1]
				cv.draw_set_transform(Vector2(places[i].position) + (Vector2.ONE * MARGIN - r.position) * k, 0.0,
						Vector2(k, k))
				(jobs[i][2] as Callable).call(cv)
			cv.draw_set_transform(Vector2.ZERO))
		v.add_child(cv)
		add_child(v)
	var halo := _glow_viewport(vp.size, false)
	halo.render_target_update_mode = SubViewport.UPDATE_ONCE
	for src: SubViewport in [vp, bare]:
		var pic := TextureRect.new()
		pic.texture = src.get_texture()
		pic.size = Vector2(vp.size)
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if src == vp else CanvasItemMaterial.BLEND_MODE_SUB
		pic.material = m
		halo.add_child(pic)
	add_child(halo)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	halo.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var img_halo := halo.get_texture().get_image()
	for v in [vp, bare, halo]:
		v.queue_free()
	_sprites.clear()
	for i in jobs.size():
		var r: Rect2 = jobs[i][1]
		_sprites[jobs[i][0]] = [ImageTexture.create_from_image((img_halo if jobs[i][3] else img).get_region(places[i])),
				Rect2(r.position - Vector2.ONE * MARGIN, Vector2(places[i].size) / k)]
	_scale = k
	_baking = false


## A colour in HDR for the bloom.
static func hot(c: Color, k := 1.0) -> Color:
	var h := c * GAIN * k
	h.a = 1.0
	return h
