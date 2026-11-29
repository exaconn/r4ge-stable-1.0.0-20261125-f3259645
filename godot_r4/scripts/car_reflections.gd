## Surroundings of the player's car for the bodywork reflections (ps1_car_env.gdshader): a cube map of 6 square
## views (90 degrees each) from the body's centre, the player's car left out (its render layer), re-rendered at the
## game's 30 Hz (or 15 / 60, `rate`) while a reflecting pass is shown. Godot's ReflectionProbe is not used: its radiance goes through the
## material's own specular, which the pass could not filter (only the bright or coloured parts are reflected) nor
## blur. The faces reach the shaders as the global samplers r4_cube0..5 (project.godot), in the order of FACES, and
## their centre as r4_cube_centre. Each face keeps the distance of what it shows in its alpha (shaders/
## cube_depth.gdshader, a quad only these cameras draw): the reflections put back where they are seen from the
## panel, not from the centre (ps1_car_env.gdshaderinc: the parallax).
class_name CarReflections
extends Node3D

## OPTIONS > Video "Reflection quality" (`video/reflection_size`): each face's pixels, Low to High; a cube already
## built takes a new one at its next step (its faces all rendered again).
const SIZES := [128, 256, 512]
static var size := 128
const RATES := [15, 30, 60]    # OPTIONS > Video "Reflection rate"
const DOWN := 3                # face index of the view under the car (road): every third cube only
## Per face: the direction looked at and the camera's up (the shader picks the face and its uv the same way).
const FACES := [
	[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP],
	[Vector3.UP, Vector3.FORWARD], [Vector3.DOWN, Vector3.BACK],
	[Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP],
]

var _views: Array[SubViewport] = []
var _queue: Array[int] = []    # faces still to render of the cube in progress
var _cubes := 0                # cubes started (the down face joins every third)
var _on := false
var _last := Vector3.INF       # centre of the last render
var _fresh := false            # every face drawn from _last since the pass came on
## Whole cubes per second (Options menu: reflections refresh): 30 = every face every physics tick (the game's
## frame rate), 15 = half the faces per tick (step), 60 = on the rendered frames, at most `rate` per
## second (step_frame: as many as the frames drawn below that).
var rate := 30.0
## The faces given to the global samplers (build); false: read through textures() (the VS BATTLE's second
## player's car, CarView.use_cube).
var global := true
var _since := 0.0              # seconds since the last cube of step_frame
var cube_centre := Vector3.ZERO   # where the faces were last rendered from
## A tick's faces (step) are rendered over the frames up to the next tick, not all on the frame after it (_process:
## above 30 images a second one frame in N carried them all).
var _pending: Array[int] = []  # faces to render
var _released: Array[int] = [] # faces rendered this frame
## Never all its faces at once (RivalCubes: when the pass comes on, or its car waits).
var in_turn := false
var size_div := 1              # `size` divided by this
var own_size := 0              # > 0: this size instead of `size` (RivalCubes.size: the rivals' cubes)
var _budget := 0.0             # faces owed to the next ticks (under 5 cubes a second: less than one a tick)


## A cube face for none (black, 1 texel): the global samplers once their cube is gone.
static var _none: ImageTexture
## The cube whose faces the global samplers hold (build), to know at its end whether they still do (the globals
## cannot be read back outside the editor).
static var _owner: CarReflections


## Freed (its race over): the global samplers still on its faces are set to _none. They held its viewports' textures,
## freed with it, and the cars drawn next with a reflection pass (the delivery's, after a race with "Reflections in
## race") read them.
func _exit_tree() -> void:
	if _owner != self:
		return
	_owner = null
	if _none == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 1))
		_none = ImageTexture.create_from_image(img)
	for k in _views.size():
		RenderingServer.global_shader_parameter_set("r4_cube%d" % k, _none)


## OPTIONS > Video: the reflections' bilinear filter, or each face's nearest texel (ps1_car_env.gdshaderinc).
static func set_bilinear(on: bool) -> void:
	RenderingServer.global_shader_parameter_set(&"r4_cube_nearest", not on)


func build(cull_mask: int) -> void:
	name = "CarReflections"
	for k in FACES.size():
		var vp := SubViewport.new()
		vp.size = Vector2i.ONE * face_size()
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.transparent_bg = true       # (the faces' distances in the alpha; an opaque face is read as "far")
		add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 90.0
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cam.near = 0.1
		cam.far = 3000.0   # the sky dome is 1200 m out
		cam.cull_mask = cull_mask
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var f: Vector3 = FACES[k][0]
		var u: Vector3 = FACES[k][1]
		cam.basis = Basis(f.cross(u), u, -f)
		vp.add_child(cam)
		_views.append(vp)
		if global:
			RenderingServer.global_shader_parameter_set("r4_cube%d" % k, vp.get_texture())
			_owner = self
	# the faces' distances (alpha): one full-screen quad, drawn by any camera of a cube (cube_depth.gdshader)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	q.mesh = qm
	q.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/cube_depth.gdshader")
	sm.render_priority = Material.RENDER_PRIORITY_MAX
	q.material_override = sm
	add_child(q)


## The faces in the order of FACES (the samplers r4_cube0..5).
func textures() -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for vp in _views:
		out.append(vp.get_texture())
	return out


func face_size() -> int:
	return own_size if own_size > 0 else size / size_div


## Every face rendered again, in turn (RivalCubes: the cube given to another car).
func restart() -> void:
	_queue.clear()
	_fresh = false


func get_cull_mask() -> int:
	return (_views[0].get_child(0) as Camera3D).cull_mask if not _views.is_empty() else 0xfffff


## What the faces' cameras see (render layers).
func set_cull_mask(mask: int) -> void:
	for vp in _views:
		(vp.get_child(0) as Camera3D).cull_mask = mask


## From `centre` (world) while `on`, once per physics tick: the faces of a cube in turn, 6 / `interval` per tick (the
## whole cube at once when the pass comes on); the down face (the road under the car, which only the sills and the
## bumpers' lower edges face) in one cube of three; nothing while the centre stays put (a car waiting on the grid). A face keeps its last picture in between. `whole`: the 5 faces at once (step_frame).
func step(centre: Vector3, on: bool, whole := false) -> void:
	if not _views.is_empty() and _views[0].size.x != face_size():
		for vp in _views:
			vp.size = Vector2i.ONE * face_size()
		_fresh = false
	var all := on and not _on and not in_turn
	_on = on
	var moved := not centre.is_finite() or not _last.is_finite() or centre.distance_to(_last) > 0.01
	if all:
		_fresh = false
	var now: Array[int] = []
	if on and (moved or not _fresh):
		if all or (not moved and not in_turn):
			now = [0, 1, 2, 3, 4, 5]
			_queue.clear()
		elif whole:
			now = [0, 1, 2, 4, 5]
			if _cubes % 3 == 0:
				now.append(DOWN)
			_cubes += 1
			_queue.clear()
		else:
			_budget += 6.0 * clampf(rate, 1.0, 30.0) / 30.0
			var faces := int(_budget)
			_budget -= faces
			for k in faces:
				if _queue.is_empty():
					_queue = [0, 1, 2, 4, 5]
					if _cubes % 3 == 0:
						_queue.append(DOWN)
					_cubes += 1
				now.append(_queue.pop_front())
		_fresh = (not moved or all) and _queue.is_empty() and not now.is_empty()
		_last = centre
		if centre.is_finite():
			cube_centre = centre
			if global:
				RenderingServer.global_shader_parameter_set("r4_cube_centre", centre)
	if on and not whole:
		for k in now:
			if centre.is_finite():
				(_views[k].get_child(0) as Camera3D).global_position = centre
			if not k in _pending:
				_pending.append(k)
		# two ticks in a frame (under 30 images a second): the last tick's only, no more than it asks
		while not now.is_empty() and _pending.size() > now.size():
			_pending.pop_front()
		return
	_pending.clear()
	_released.clear()
	for k in _views.size():
		var vp := _views[k]
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE if k in now else SubViewport.UPDATE_DISABLED
		if k in now and centre.is_finite():
			(vp.get_child(0) as Camera3D).global_position = centre


## The pending faces, shared out evenly over the frames left before the next tick (at least this one).
func _process(delta: float) -> void:
	for k in _released:
		_views[k].render_target_update_mode = SubViewport.UPDATE_DISABLED
	_released.clear()
	if _pending.is_empty():
		return
	var tick := 1.0 / Engine.physics_ticks_per_second
	var left := maxf((1.0 - Engine.get_physics_interpolation_fraction()) * tick / maxf(delta, 1e-4), 1.0)
	for i in mini(roundi(_pending.size() / left), _pending.size()):
		var k: int = _pending.pop_front()
		_views[k].render_target_update_mode = SubViewport.UPDATE_ONCE
		_released.append(k)


## Refresh on the rendered frames (rate 60 and up), from _process with the car where it is drawn this frame: a whole
## cube (the down face one cube in three) when 1 / rate s has gone by, nothing on the frames in between (above
## `rate` images per second).
func step_frame(centre: Vector3, on: bool, delta: float) -> void:
	if in_turn:
		_step_frame_in_turn(centre, on, delta)
		return
	_since += delta
	if on and _on and _since < 1.0 / maxf(rate, 1.0) - 0.0005:
		for vp in _views:
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_since = 0.0
	step(centre, on, true)


## step_frame for a cube drawn in turn (RivalCubes): its faces shared out over the frames, as many a frame as `rate`
## cubes a second ask (5 faces a cube, the down face one cube in three), each from where the car is that frame; never
## a whole cube on one frame (the rivals' cubes refreshed together made the frame after the start up to 9 ms).
func _step_frame_in_turn(centre: Vector3, on: bool, delta: float) -> void:
	for vp in _views:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not _views.is_empty() and _views[0].size.x != face_size():
		for vp in _views:
			vp.size = Vector2i.ONE * face_size()
		_fresh = false
	_on = on
	if not on:
		return
	var moved := not centre.is_finite() or not _last.is_finite() or centre.distance_to(_last) > 0.01
	if not moved and _fresh:
		return
	_budget = minf(_budget + delta * rate * (5.0 + 1.0 / 3.0), 6.0)
	var faces := int(_budget)
	_budget -= faces
	for i in faces:
		if _queue.is_empty():
			_queue = [0, 1, 2, 4, 5]
			if _cubes % 3 == 0:
				_queue.append(DOWN)
			_cubes += 1
		var k: int = _queue.pop_front()
		if centre.is_finite():
			(_views[k].get_child(0) as Camera3D).global_position = centre
		_views[k].render_target_update_mode = SubViewport.UPDATE_ONCE
	_fresh = not moved and _queue.is_empty()
	_last = centre
	if centre.is_finite():
		cube_centre = centre
