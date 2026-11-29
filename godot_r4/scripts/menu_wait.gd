## The menus' Wait between two pages: the game's round R logo (0730 child 0, the menus' model slot 7, drawn by
## FUN_8005c338 on the page shown while the next one loads, its keys' bar ending on "Wait") turning in 3D, as the
## menus' scene animates it (FUN_8005bbec / FUN_8005bd08, path 0 of 0x800a1c58: from (0, 0, 0) to (-4096, 2048, 0)
## to (-8192, 4096, 0), 4096 a turn: a turn back on x and half a turn on y each step, SEG frames a step here, the
## logo face on halfway).
## In this recreation's style: the page fades to black (FADE), the logo turns lit in cream (the game's is dark grey on
## its yellow page) with "Wait" in the keys' bar, then (`at_black`, the next page built) it fades out (FADE).
## Port choices: the game holds it while it loads; here it holds HOLD frames (60 Hz). The logo is drawn at the
## window's own pixel size (8 x MSAA) and turned at the display's rate (between the 60 Hz frames).
## The layout is scenes/menu_wait.tscn (edited in the scene): the logo's 3D world %Viewport (its light, camera and
## the model %Logo, lit in cream), shown by %View (its square, centred) and "Wait" %Keys; the black and the keys'
## line are drawn here, the timing exported.
class_name MenuWait
extends Control

const SCENE := "res://scenes/menu_wait.tscn"
const FPS := 60.0
@export var FADE := 10
@export var HOLD := 44
@export var SEG := 160                           # frames of a step of the path
@export var KEYS_Y := 676.0                      # the keys' line

var t := -1                                      # frames into the wait, -1 idle
var _acc := 0.0
var _at_black: Callable
var _k := 1.0                                    # the model's scale
var _view_px := 720                              # the view's height on 1280 x 720 (the scene's)

@onready var _vp: SubViewport = %Viewport
@onready var _logo: MeshInstance3D = %Logo
@onready var _view: TextureRect = %View
@onready var _keys: Label = %Keys


static func make() -> MenuWait:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_view.texture = _vp.get_texture()
	# turned in _process, at the display's rate: the engine's physics interpolation (between the 30 Hz ticks) off
	_vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_view_px = int(_view.size.y)
	if _logo.mesh == null:
		_logo.mesh = AssetPath.res("res://data/gp/r_logo/r_logo.obj")   # (the game's: not in the scene, AssetPath.raw)
	if _logo.mesh:
		# its disc (radius 4837) 1 unit wide
		_k = 1.0 / maxf(_logo.mesh.get_aabb().size.x * 0.5, 1.0)


## The wait over the page shown: `at_black` builds the next page under the logo, before it fades out. `from_black`:
## the screen is black already (back from a race).
func play(at_black: Callable, from_black := false) -> void:
	_at_black = at_black
	t = FADE if from_black else 0
	_acc = 0.0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_fit()
	_pose()
	queue_redraw()


## Stopped at once, the next page not built (its menu left).
func cancel() -> void:
	_at_black = Callable()
	t = -1
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func busy() -> bool:
	return t >= 0


## The keys wait for the next page.
func _input(ev: InputEvent) -> void:
	if busy() and (ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventMouseButton):
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if t < 0:
		return
	_acc += delta * FPS
	while _acc >= 1.0 and t >= 0:
		_acc -= 1.0
		t += 1
		if t == FADE + HOLD:
			var f := _at_black
			_at_black = Callable()
			if f.is_valid():
				f.call()
		elif t >= 2 * FADE + HOLD:
			t = -1
			visible = false
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if t >= 0:
		_fit()
		_pose()
	queue_redraw()


## The logo's view at the window's pixel size (the interface is scaled from 1280 x 720).
func _fit() -> void:
	if not is_inside_tree():
		return
	var px := int(round(_view_px * get_viewport_transform().get_scale().y))
	if px > 0 and _vp.size.x != px:
		_vp.size = Vector2i(px, px)


## The black's level: in, held, out.
func level() -> float:
	if t < 0:
		return 0.0
	if t < FADE:
		return float(t) / FADE
	if t < FADE + HOLD:
		return 1.0
	return clampf(1.0 - float(t - FADE - HOLD) / FADE, 0.0, 1.0)


## The path's angles (rx, ry: 0 to -4096 and 0 to 2048 a step), face on halfway through the hold.
func _pose() -> void:
	var s := (float(t - FADE - HOLD / 2) + clampf(_acc, 0.0, 1.0)) / SEG
	_logo.basis = Basis.from_euler(Vector3(-s * TAU, s * PI, 0.0)).scaled(Vector3.ONE * _k)
	var a := level()
	_view.modulate = Color(1, 1, 1, a)
	_keys.modulate = Color(1, 1, 1, a)


func _draw() -> void:
	var a := level()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, a))
	var c := GlowLayer.colour(false) * 0.7
	c.a = a
	draw_line(Vector2(30, KEYS_Y), Vector2(1250, KEYS_Y), c, 1.5)
