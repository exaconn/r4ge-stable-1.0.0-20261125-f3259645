## The delivery of a new car at the end of a Grand Prix heat: the team transporter (in the team and maker's livery)
## opens its rear doors, unfolds its ramp, slides its deck out and lowers it, and the new car rolls back off it,
## under the game's cameras and captions (tools/godot_truck.py, data/gp/truck). Ported from:
## - FUN_80055a08: the scene (the light rig, the deck: the long one for the cars of 0x800a1168[maker], its length);
## - FUN_80056560 (FUN_800562e0 / FUN_80056334 / FUN_800563d4): the parts at truck frame t from their curves
##   ({value, time / 12 frames}, linear, the doors eased in and out): the doors turn about Y (± curve), the ramp
##   about X, the deck slides (z) and lowers (y), the car rides the deck then backs off it (car z curve);
## - FUN_80056734: the camera at cinematic frame f between the keys of sequence 0x8009f9f4[race / 2] (target or the
##   car, angles, distance, projection; a key's cue restarts the truck frame at cue x 12); past the last key the
##   cinematic ends (the game eases to a fixed view by the car and goes on);
## - FUN_80057a58 (FUN_80057440 / FUN_800575b0 / FUN_80057794, FUN_8005720c): the captions of the timeline
##   0x800a1154 (the chevrons and REAL RACING ROOTS '99; the heat's date, place and course and the team; "Here's
##   your new car!"; "Max speed + n mph up", n = 0x8009f24c[bracket]; "It's all up to you to master it! Good
##   luck!"), sprites of 0863/001 TIM 0 on the 320 x 480 menu screen, fading in over 32 frames and out at their end,
##   the last three shaken for 48 frames;
## - FUN_80057be0: A / Start ends it after 60 frames (0x3c).
## The car is lit by the transporter's rig like the truck (the game draws both under the same GTE lights).
## The stage is scenes/truck_scene.tscn (edited in the scene): the 3D world %Viewport (its background, the camera
## %Camera; the transporter, its parts and the car added by `build` from the team's livery) shown by %View, and the
## captions drawn on %Captions from their sprite sheet (`sheet`).
class_name TruckScene
extends Control

signal finished

const SCENE := "res://scenes/truck_scene.tscn"
const DIR := "res://data/gp/truck/"
const SCALE := 0.25 * R4.UNIT                  # render units -> metres
@export var SKIP_AFTER := 0x3c
@export var sheet: Texture2D                   # the caption sprites (0863/001 TIM 0)
const DECK_FLOOR := 6                          # the deck's floor under its origin (render units)
const PXS := Vector2(3.0, 1.5)                 # a pixel of the menu screen (320 x 480 on the 960 x 720 4:3)
const LEFT := 160.0                            # its left edge on the 1280 x 720 layout
## The words of the caption sprites (by their u, v), written with the menu font (SpriteText).
const TEXTS := {
	Vector2i(68, 0): ["REAL RACING ROOTS '99"], Vector2i(0, 112): ["1999."], Vector2i(68, 112): ["06.30"],
	Vector2i(116, 112): ["09.23"], Vector2i(188, 112): ["12.30"], Vector2i(232, 112): ["(Wed)"],
	Vector2i(0, 128): ["(Thu)"], Vector2i(24, 128): ["05:15 AM"], Vector2i(180, 128): ["07:20 AM"],
	Vector2i(220, 128): ["03:10 PM"], Vector2i(72, 144): ["[JPN]"], Vector2i(96, 144): ["[USA]"],
	Vector2i(120, 144): ["Max speed + mph up"], Vector2i(0, 160): ["in"], Vector2i(8, 160): ["Yokohama"],
	Vector2i(80, 160): ["New York"], Vector2i(116, 160): ["Los Angeles"],
	Vector2i(112, 176): ["\"Edge of the earth\""], Vector2i(0, 192): ["\"Phantomile\""],
	Vector2i(180, 192): ["\"Shooting Hoops\""], Vector2i(0, 224): ["Dig Racing Team"],
	Vector2i(0, 208): ["Racing Club MMM"], Vector2i(72, 208): ["Pac Racing Club"],
	Vector2i(136, 208): ["Racing Team Solvalou"], Vector2i(62, 224): ["Here's your new car!"],
	Vector2i(0, 240): ["It's all up to you to master it! Good luck!"],
}
const FPS := 60.0                              # the menu screens' rate (961 frames: 16 s, XA 1 is 19 s)
const CUT := 3.0                               # metres a frame: past it a jump (_between)

static var _data: Dictionary

var frame := 0                                 # +0x104: the cinematic (cameras, captions)
var truck_t := 0                               # +0x108: the truck's curves
var _seq: Array = []
var _seg := -1
var _long := false
var _deck_len := 0xa9
var _car_off := 0
var _bonus := 0
var _heat := 0
var _team := 0
var _acc := 0.0
var _done := false
var _r4cam := R4Camera.new()
var _parts := {}                               # name -> Node3D
var _mats: Array[ShaderMaterial] = []          # the bank models' (lit by the rig)
var _car_view: CarView
var _car_holder: Node3D
var _car_turn := Basis.IDENTITY
var _car_lift := 0.0                           # metres: the car's road level onto the deck's floor
var _car_centre := Vector3.ZERO                # the car's middle (its parts' box) from its reference, holder space
var _wheels := {}                              # wheel part -> its settled transform (holder space)
var _wheel_r := 0.0                            # the front wheels' radius (render units)
var _car_cz := 0                               # the car's run on the deck (car units: car_z, its curve)
var _words: SpriteText
var _rng := RandomNumberGenerator.new()
var _jitter := Vector2i.ZERO
var _jitter2 := Vector2i.ZERO
## The moving nodes' transforms (and the camera's view) the frame before and this frame: drawn between them at the
## display's rate (_process), not by 60 Hz steps.
var _xf_prev := {}
var _xf_cur := {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "truck.json"))
	return _data


@onready var _vp: SubViewport = %Viewport
@onready var _cam: Camera3D = %Camera
@onready var _captions: Control = %Captions


static func make() -> TruckScene:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	(%View as TextureRect).texture = _vp.get_texture()
	# drawn between its 60 Hz frames by _between, in _process: the engine's physics interpolation off for the whole
	# viewport (the camera, the transporter's parts), else the camera warns it is moved outside the physics step
	_vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_captions.draw.connect(_draw_captions)
	if sheet == null:
		sheet = AssetPath.res("res://data/gp/truck/captions.png")   # (the game's: not in the scene, AssetPath.raw)
	_words = SpriteText.new(sheet)


## The scene for team `team` (game order), maker `maker`, the new car `entry` (number `car`), after heat `heat`
## (0..2) with points bracket `bracket`; `race` the season's race (for the camera sequence).
func build(team: int, maker: int, entry: String, car: int, heat: int, bracket: int, race: int) -> void:
	var d := data()
	R4.load_tables()
	_team = team
	_heat = clampi(heat, 0, 2)
	_bonus = int(d["bonus_mph"][clampi(bracket, 0, 3)])
	_seq = d["cameras"][clampi(int(d["sequence_of_heat"][clampi(race / 2, 0, 3)]), 0, 2)]
	_long = (int(d["long_deck"][maker]) >> car) & 1 == 1
	_deck_len = int(d["deck_length"][1 if _long else 0])
	var livery := DIR + "livery_%d_%d/" % [team, maker]
	for k in 3:
		_add_bank_model(livery, k)
	for k in [0, 2, 3 if _long else 1]:
		_add_object(livery, k)
	_add_car(entry)
	frame = 0
	truck_t = 0
	_seg = -1
	_done = false
	_step()
	_xf_cur = {}
	_record()
	_record()


func _add_bank_model(livery: String, k: int) -> void:
	var res := R4Mesh.load_mesh(livery + "model_%d.bin" % k, true)
	var mesh: ArrayMesh = _arches_behind(res[0], res[1])
	var names: Array = res[1]
	for i in names.size():
		var nm: String = names[i]
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/ps1_car.gdshader")
		sm.set_shader_parameter("specular", false)   # FUN_8005f3f4(.., 0, ..): NCDT / NCDS
		sm.set_shader_parameter("one_sided", true)   # the game culls the back faces (inside, they hid the decor)
		# biases within the model only (2 mm a unit, as the race queens' 1 mm): at the default 12 mm the wheel housings'
		# inner panels (bias -28) and their black arches (-16), 6.5 cm behind the trailer's inner wall (object 0, no
		# bias), came through it, flickering, seen from inside
		sm.set_shader_parameter("ot_step", 0.002)
		if nm.begins_with("flat_"):
			var rgb := nm.substr(5, 6).hex_to_int()
			sm.set_shader_parameter("textured", false)
			sm.set_shader_parameter("base_colour", Vector3(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255) / 255.0)
		else:
			sm.set_shader_parameter("page", AssetPath.res(livery + "model_tex/" + nm + ".png"))
			sm.set_shader_parameter("textured", true)
		mesh.surface_set_material(i, sm)
		_mats.append(sm)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(mi)
	_parts["model_%d" % k] = mi


## The black plates of the wheel arches (flat_020202, bias -16) pushed behind the wheels (the picture of a wheel on a
## quad, bias -28): a plate lies 1 cm outside its wheels (the trailer's one plate over both axles), which the game's
## sort by bias draws first; at 2 mm a bias unit (ot_step) it came in front of them seen at a slant, the wheels black.
const ARCH_PLATE := "flat_020202"
const ARCH_BIAS := 96                          # 124 units behind the wheels: 25 cm along the view ray

static func _arches_behind(mesh: ArrayMesh, names: Array) -> ArrayMesh:
	var i := names.find(ARCH_PLATE)
	if i < 0:
		return mesh
	var surfaces := []
	for j in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(j)
		if j == i:
			var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
			for v in col.size():
				if roundi(col[v].a * 255.0) == 256 - 16:
					col[v].a = ARCH_BIAS / 255.0
			a[Mesh.ARRAY_COLOR] = col
		surfaces.append(a)
	var out := ArrayMesh.new()
	for a in surfaces:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
				R4Mesh.UV_RECT_FORMAT if a[Mesh.ARRAY_CUSTOM1] != null else 0)
	return out


## An object of the animated-object list (OBJ): unshaded, its texels on or off.
func _add_object(livery: String, k: int) -> void:
	var mesh := (AssetPath.res(livery + "object_%d.obj" % k) as Mesh).duplicate() as Mesh
	for i in mesh.get_surface_count():
		var src := mesh.surface_get_material(i) as StandardMaterial3D
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.cull_mode = BaseMaterial3D.CULL_FRONT     # one-sided as the game's (the OBJ winds the other way)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		if src:
			m.albedo_texture = src.albedo_texture
			m.albedo_color = src.albedo_color
		R4Mesh.shift_uv(m)
		mesh.surface_set_material(i, m)
	if k == 0:
		mesh = _without_plate(mesh as ArrayMesh)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(mi)
	_parts["object_%d" % k] = mi


## The trailer's inside (object 0) without its plate at mid-height (y 317, both sides: grey on top, striped under),
## where the deck lies: under it, it fought it over the depth buffer (flickering as the deck slid out) and stayed in
## the empty trailer, a grey plate, once the deck was out. The imported OBJ has a surface a face.
static func _without_plate(mesh: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		var flat := true
		for v: Vector3 in a[Mesh.ARRAY_VERTEX]:
			flat = flat and absf(v.y - 317.0) < 1.0
		if flat:
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(i))
	return out


## The new car, settled on a start grid like the menu's preview (CarPicker), its parts then moved as one.
func _add_car(entry: String) -> void:
	var car_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % entry))
	var f := "res://data/courses/course_0001/course.json"
	var course_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f))
	var path := CoursePath.load_course(f)
	_car_holder = Node3D.new()
	_car_holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_vp.add_child(_car_holder)
	_car_view = CarView.new()
	_car_view.build(car_json, entry, _car_holder, course_json)
	var car := CarPhysics.new()
	car.setup(car_json, path, 0)
	for k in 30:
		car.step()
	_car_view.place(car, false)
	# the car's place on the deck: its middle on the deck's (the game, FUN_80057be0: (deck length - 4) - (chassis +8
	# + car +0x10e / 3), from its reference, left the body ahead of the deck's middle)
	_car_off = _deck_len / 2
	# the settled car's reference (its render point) and heading: its parts relative to them
	var ref := R4.render_to_godot(car.r_x, car.r_y, car.r_z)
	var a := car.yaw * TAU / 4096.0
	var fwd := Vector3(sin(a), 0, -cos(a))
	var settle := Transform3D(Basis.looking_at(fwd, Vector3.UP), ref)
	for p in _car_view.parts.values():
		var n := p as Node3D
		var g := n.global_transform
		n.top_level = false
		n.transform = settle.affine_inverse() * g
	# the wheels turn as the car backs off the deck (_spin): their settled transforms, the front ones' radius
	for w in ["rear_wheels", "front_left", "front_right"]:
		var n := _car_view.parts.get(w) as Node3D
		# (the VULCANO's "rear wheels": its roof fan, turning about the vertical, CarView.place)
		if n and not (w == "rear_wheels" and car.chassis.size() > 5 and car.chassis[5] == 1):
			_wheels[n] = n.transform
	var fl := _car_view.parts.get("front_left") as MeshInstance3D
	if fl and fl.mesh:
		_wheel_r = fl.mesh.get_aabb().size.y / 2.0
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in _car_holder.find_children("*", "MeshInstance3D", true, false):
		# (not the copies in the projected / soft shadow's mask viewport, a world of their own under the car: placed
		# for the mask's camera, they moved the box, and the car, 200 m away)
		if mi == shadow_of(_car_view) or mi.mesh == null or mi.get_viewport() != _vp:
			continue
		var b := _car_holder.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	_car_centre = Vector3(box.get_center().x, 0.0, box.get_center().z)
	# in the truck the car faces its cab (game +z: Godot -z)
	_car_turn = Basis.looking_at(Vector3(0, 0, -1), Vector3.UP)
	# its road level (the shadow's plane, 44 units under its reference for most cars) on the deck's floor, 6 units
	# under the deck's origin (FUN_80055f8c puts the car at the deck's height; drawn from its reference the wheels
	# sank into the deck)
	var ground := 0.0
	var shadow := _car_view.parts.get("shadow") as MeshInstance3D
	if shadow:
		ground = INF
		for i in shadow.mesh.get_surface_count():
			for v: Vector3 in shadow.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				ground = minf(ground, (shadow.transform * v).y)
	_car_lift = -ground - DECK_FLOOR * SCALE


static func shadow_of(v: CarView) -> MeshInstance3D:
	return v.parts.get("shadow") as MeshInstance3D


## FUN_800562e0 / FUN_80056334: curve c at frame f, linear between its keys.
static func _curve(c: Array, f: int) -> int:
	var i := 0
	while int(c[i][1]) >= 0 and f / 12 >= int(c[i][1]):
		i += 1
	if i == 0:
		return int(c[0][0])
	if int(c[i][1]) < 0:
		return int(c[i][0])
	var v0 := int(c[i - 1][0])
	return v0 + (int(c[i][0]) - v0) * (f - int(c[i - 1][1]) * 12) / ((int(c[i][1]) - int(c[i - 1][1])) * 12)


## FUN_800563d4: the doors' curve, eased in over the first half of a key, out over the second.
static func _eased(c: Array, f: int) -> int:
	var i := 0
	while int(c[i][1]) >= 0 and f / 12 >= int(c[i][1]):
		i += 1
	if i == 0:
		return int(c[0][0])
	if int(c[i][1]) < 0:
		return int(c[i][0])
	var dur := (int(c[i][1]) - int(c[i - 1][1])) * 12
	var p := f - int(c[i - 1][1]) * 12
	var d := int(c[i][0]) - int(c[i - 1][0])
	var half := dur >> 1
	if p < half:
		return p * p * d / 2 / maxi(half * half, 1)
	var q := dur - p
	return int(c[i][0]) - q * q * d / 2 / maxi(half * half, 1)


func _place(part: String, pos: Vector3i, rot: PackedInt32Array) -> void:
	var n: Node3D = _parts.get(part)
	if n:
		n.transform = Transform3D(R4.basis_from(rot) * Basis.from_scale(Vector3.ONE * SCALE),
				R4.render_to_godot(pos.x, pos.y, pos.z))


## FUN_80056560 and FUN_80055f8c: the parts and the car at truck frame truck_t.
func _pose() -> Vector3i:
	var d := data()
	var doors := _eased(d["doors"], truck_t)
	var ramp := _curve(d["ramp_angle"], truck_t)
	var dz := _curve(d["deck_z"], truck_t)
	# the long deck (202 x 4 long, its far end + the folded ramp 0x10 further) would stand out of the closed doors
	# at the deck's start (656): held inside by as much, less as it slides out
	var start := int(d["deck_z"][0][0])
	dz += int(maxf(0.0, _deck_len * 4 + 16 + 14 - start) * dz / maxf(start, 1.0))
	var dy := _curve(d["deck_y"], truck_t)
	var cz := _curve(d["car_z"], truck_t)
	_car_cz = cz
	var x := int(d["door_x"])
	var ident := R4.rot_y(0)
	_place("model_0", Vector3i.ZERO, ident)
	_place("object_0", Vector3i.ZERO, ident)
	_place("model_1", Vector3i(-x, 0, 0), R4.rot_y(-doors))
	_place("model_2", Vector3i(x, 0, 0), R4.rot_y(doors))
	_place("object_2", Vector3i(0, dy + 12, dz - _deck_len * 4 - 16), R4.rot_x(-ramp))
	_place("object_%d" % (3 if _long else 1), Vector3i(0, dy, dz), ident)
	# the car (car units, x 4 render units): on the deck, then backing off it
	return Vector3i(0, int(dy / 4.0) * 4, (int(dz / 4.0) - _car_off + cz) * 4)


## FUN_80056734: the camera at cinematic frame `frame`; false past the last key (the end).
func _camera(car_pos: Vector3i) -> bool:
	var n := _seq.size()
	var k := 1
	while k < n and frame > int(_seq[k]["time_x6_frames"]) * 12:
		k += 1
	if k >= n:
		return false
	var s := k - 1
	if s != _seg:
		_seg = s
		var cue := int(_seq[s]["cue_x12_frames"])
		if cue != 0:
			truck_t = cue * 12
	var ka: Dictionary = _seq[s]
	var kb: Dictionary = _seq[k]
	var dur := (int(kb["time_x6_frames"]) - int(ka["time_x6_frames"])) * 12
	var u := frame - int(ka["time_x6_frames"]) * 12
	var li := func(a: int, b: int) -> int: return b if dur < 1 else a + (b - a) * u / dur
	var pa := _key_target(ka, car_pos)
	var pb := _key_target(kb, car_pos)
	var target := Vector3i(li.call(pa.x, pb.x), li.call(pa.y, pb.y), li.call(pa.z, pb.z))
	_r4cam.pitch = -int(li.call(int(ka["pitch"]), int(kb["pitch"])))
	_r4cam.yaw = li.call(int(ka["yaw"]), int(kb["yaw"]))
	_r4cam.roll = li.call(int(ka["roll"]), int(kb["roll"]))
	var dist: int = li.call(int(ka["distance"]), int(kb["distance"]))
	var v := _r4cam.view_matrix()
	_r4cam.pos = target - Vector3i(v[6] * dist >> 12, v[7] * dist >> 12, v[8] * dist >> 12)
	_r4cam.apply_to(_cam)
	var h := float(li.call(int(ka["projection"]), int(kb["projection"])))
	_cam.fov = rad_to_deg(2.0 * atan(120.0 / maxf(h, 1.0)))
	return true


static func _key_target(k: Dictionary, car_pos: Vector3i) -> Vector3i:
	if k["follow_car"]:
		return car_pos
	var p: Array = k["target"]
	return Vector3i(int(p[0]), int(p[1]), int(p[2]))


## The transporter's rig (FUN_80055a08 / FUN_80055ca4: LLM = the light directions, LCM = their colours << 4, BK)
## on the truck's models and the car, in each model's own space.
func _light() -> void:
	var d := data()
	var dirs: Array[Vector3] = []
	var cols: Array[Vector3] = []
	for k in 3:
		var l: Array = d["light_dirs"][k]
		dirs.append(Vector3(int(l[0]), -int(l[1]), -int(l[2])).normalized())
		var c: Array = d["light_colours"][k]
		cols.append(Vector3(int(c[0]), int(c[1]), int(c[2])) / 256.0)
	var bk_a: Array = d["back_colour"]
	var bk := Vector3(int(bk_a[0]), int(bk_a[1]), int(bk_a[2])) / 256.0
	var lcm := Basis(cols[0], cols[1], cols[2])
	# the truck: one rig for every part (the game sets it once for the transporter)
	for sm in _mats:
		for k in 3:
			sm.set_shader_parameter("light%d" % k, dirs[k])
		sm.set_shader_parameter("lcm", lcm)
		sm.set_shader_parameter("bk", bk)
	var body := _car_view.parts.get("body") as Node3D
	if body == null:
		return
	var to_model := body.global_basis.orthonormalized().transposed()
	var rows: Array[Vector3] = [to_model * dirs[0], to_model * dirs[1], to_model * dirs[2]]
	_car_view.set_lighting(rows, lcm, bk)


## One 60 Hz frame (FUN_80057be0).
func _step() -> void:
	var car_pos := _pose()
	_car_holder.transform = Transform3D(_car_turn, R4.render_to_godot(car_pos.x, car_pos.y, car_pos.z)
			+ Vector3(0, _car_lift, 0) - _car_turn * _car_centre)
	_spin()
	_light()
	if not _camera(car_pos) and not _done:
		_done = true
		finished.emit()
	if frame % 2 == 0:
		_jitter = Vector2i(_rng.randi_range(-8, 7), _rng.randi_range(-4, 3))
		_jitter2 = Vector2i(_rng.randi_range(-8, 7), _rng.randi_range(-4, 3))
	_captions.queue_redraw()
	if frame == 300:
		_log_car()
	frame = mini(frame + 1, 0x3c1)
	truck_t = mini(truck_t + 1, 0x619)


## A line in the game's log once a delivery (its frame 300, the car out on the ramp): the car's parts drawn, where it
## is from the camera, its level of detail (a check when the car is not seen).
func _log_car() -> void:
	var shown := 0
	var parts := 0
	for mi: MeshInstance3D in _car_holder.find_children("*", "MeshInstance3D", true, false):
		if mi.get_viewport() != _vp:
			continue
		parts += 1
		if mi.is_visible_in_tree() and mi.mesh != null:
			shown += 1
	var body := _car_view.parts.get("body") as Node3D
	var at := body.global_position if body else _car_holder.global_position
	print("delivery %s: car parts shown %d / %d, holder %s visible %s, car at %s (%.1f m from the camera at %s, in its view %s), lod %d, shown %s, viewport %s" % [
			_car_view._entry, shown, parts, _car_holder.global_position.snapped(Vector3.ONE * 0.01),
			_car_holder.is_visible_in_tree(), at.snapped(Vector3.ONE * 0.01), _cam.global_position.distance_to(at),
			_cam.global_position.snapped(Vector3.ONE * 0.01), _cam.is_position_in_frustum(at), _car_view.lod,
			_car_view.get("_shown"), _vp.size])


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _done or _seq.is_empty():
		return
	# at the window's pixel size: the game's vertical view, wider (the captions' 4:3 screen in the middle)
	var px := Vector2i((size * get_viewport_transform().get_scale()).round())
	if px.x > 0 and px.y > 0 and px != _vp.size:
		_vp.size = px
	_acc += delta
	while _acc >= 1.0 / FPS and not _done:
		_acc -= 1.0 / FPS
		_step()
		_record()
	_between(clampf(_acc * FPS, 0.0, 1.0))


## The moving nodes as this frame left them (and the frame before's).
func _record() -> void:
	_xf_prev = _xf_cur
	_xf_cur = {}
	for n: Node3D in _parts.values() + [_car_holder, _cam] + _wheels.keys():
		if n:
			_xf_cur[n] = n.transform
	_xf_cur["fov"] = _cam.fov


## Drawn a frame late, `f` of the way from the frame before to this one; a camera cut (a jump of more than CUT
## metres) not glided.
func _between(f: float) -> void:
	if _xf_prev.is_empty():
		return
	for n in _xf_cur:
		if n is Node3D and _xf_prev.has(n):
			var a: Transform3D = _xf_prev[n]
			var b: Transform3D = _xf_cur[n]
			(n as Node3D).transform = b if a.origin.distance_to(b.origin) > CUT else a.interpolate_with(b, f)
	if _xf_prev.has("fov"):
		_cam.fov = lerpf(_xf_prev["fov"], _xf_cur["fov"], f)


## The wheels rolled by the car's run on the deck (car_z: car units, 4 render units; the car rides the deck without it,
## then backs off): the game's spin (CarView.place, R4.mul_rx about the axle; forward lowers it) by run / radius.
func _spin() -> void:
	if _wheel_r <= 0.0:
		return
	var sa := int(-_car_cz * 4.0 / _wheel_r * 4096.0 / TAU)
	var r := Transform3D(R4.basis_from(R4.rot_x(sa)), Vector3.ZERO)
	for n: Node3D in _wheels:
		n.transform = (_wheels[n] as Transform3D) * r


## A / Start after 60 frames: the cinematic ends there.
func skip() -> bool:
	if frame <= SKIP_AFTER or _done:
		return false
	_done = true
	finished.emit()
	return true


# --- captions (FUN_80057a58) ----------------------------------------------------------------------------------------

## The menu screen (320 x 480, at its 4:3) in the middle of the 1280 x 720 layout.
static func _at(x: float, y: float) -> Vector2:
	return Vector2(LEFT + x * PXS.x, y * PXS.y)


## FUN_8005720c: sprite n at x, y (centred across when `centre`), its brightness 0..0x80; its words `text` if
## given.
func _sprite(n: int, x: int, y: int, level: int, centre := false, text := "") -> void:
	var s: Array = data()["sprites"][n]
	var w := int(s[2])
	var h := int(s[3])
	if centre:
		x = 0xa0 - (w >> 1)
	var c := Color(1, 1, 1, clampf(level / 128.0, 0.0, 1.0))
	if n >= TEAM_EMBLEM and n < TEAM_EMBLEM + 4:
		_team_emblem(n - TEAM_EMBLEM, Rect2(_at(x, y), Vector2(w, h) * PXS), c)
		return
	var src := Rect2(int(s[0]), int(s[1]), w, h)
	if text != "" or TEXTS.has(Vector2i(src.position)):
		_words.draw(_captions, [text] if text != "" else TEXTS[Vector2i(src.position)], src, _at(x, y), PXS, c)
		return
	_captions.draw_texture_rect_region(sheet, Rect2(_at(x, y), src.size * PXS), src, c)


## The title's chevrons (sprites 0 and 1 of the sheet), drawn as shapes at the screen's resolution (ChevronShapes).
const ChevronShapes := preload("res://scripts/chevron_shapes.gd")
const TEAM_EMBLEM := 28                        # sprites 28..31: the teams' emblems in GpData.TEAMS order

func _chevron_fill(x: int, y: int, level: int) -> void:
	ChevronShapes.fill(_captions, _at(x, y), PXS, Color(1, 1, 1, clampf(level / 128.0, 0.0, 1.0)))


func _chevron_line(x: int, y: int, level: int) -> void:
	var a := clampf(level / 128.0, 0.0, 1.0)
	ChevronShapes.line(_captions, _at(x, y), PXS, Color(1, 1, 1, a), Color(0, 0, 0, a))


## A team's emblem (sprites 28..31: a white frame round the team's logo, 16 x 32): the frame, and in it the logo of
## the team's card at its better resolution (GpData.card, hd_NN.png: its panel), smoothed.
var _emblems := {}

func _team_emblem(team: int, r: Rect2, c: Color) -> void:
	if not _emblems.has(team):
		var made := CanvasTexture.new()
		made.diffuse_texture = GpData.card(3 * team)
		made.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_emblems[team] = made
	var ct: CanvasTexture = _emblems[team]
	var tex := ct.diffuse_texture
	# the card's picture inside its black edge (GpData: 2 card pixels of 160 x 176)
	var k := tex.get_width() / 160.0
	var src := Rect2(Vector2(2, 2) * k, Vector2(156, 156) * k)
	var bx := PXS.x          # the frame: a sprite pixel across, two down
	var by := 2.0 * PXS.y
	_captions.draw_texture_rect_region(ct, Rect2(r.position + Vector2(bx, by), r.size - 2.0 * Vector2(bx, by)), src, c)
	_captions.draw_rect(Rect2(r.position, Vector2(r.size.x, by)), c)
	_captions.draw_rect(Rect2(r.position + Vector2(0, r.size.y - by), Vector2(r.size.x, by)), c)
	_captions.draw_rect(Rect2(r.position, Vector2(bx, r.size.y)), c)
	_captions.draw_rect(Rect2(r.position + Vector2(r.size.x - bx, 0), Vector2(bx, r.size.y)), c)


## Fade in over 32 frames, out from `out` (FUN_800575b0 / FUN_80057794).
static func _level(p: int, out: int) -> int:
	if p < 0x20:
		return p << 2
	return (p - out) * -4 + 0x80 if p > out else 0x80


func _draw_captions() -> void:
	var tl: Array = data()["timeline"]
	var f := frame
	for k in 5:
		var a := int(tl[2 * k])
		var b := int(tl[2 * k + 1])
		if f < a or f >= b:
			continue
		var p := f - a
		var out := b - a - 0x20
		match k:
			0:
				_title(p, out)
			1:
				_heat_caption(p, out)
			_:
				_line(k - 2, p, out)


## FUN_80057440: three pairs of chevrons sliding together, then REAL RACING ROOTS '99.
func _title(p: int, out: int) -> void:
	var i1 := 0x10 - p if p < 0x10 else 0
	var x0 := 0x80 - i1
	var level := (p - out) * -4 + 0x80 if p > out else 0x80
	for k in 3:
		_chevron_fill(x0 - (i1 + 0x10), i1 + 0xa2, level)
		_chevron_line(x0 + i1 - 0x10, 0xd8 - (i1 + 0x36), level)
		x0 += 0x20 + i1
	if p > 0xf:
		var l2 := (p - 0x10) * 8 if p - 0x10 < 0x10 else level
		_sprite(2, 0, 0x110, l2, true)


## FUN_800575b0: two lines, the heat's date, place and course, then the team.
func _heat_caption(p: int, out: int) -> void:
	var level := _level(p, out)
	var c := Color(1, 1, 1, level / 128.0)
	for y in [0xb0, 0x118]:
		_captions.draw_line(_at(0x7c, y), _at(0xc4, y), c, 2.0)
	var d := data()
	for e: Array in d["heat_layouts"][_heat] + d["team_layouts"][_team]:
		_sprite(int(e[2]), int(e[0]), int(e[1]), level, int(e[3]) != 0)


## FUN_80057794: "Here's your new car!", "Max speed + n mph up", "It's all up to you...", shaken for 48 frames
## (a second, dimmer copy elsewhere).
func _line(which: int, p: int, out: int) -> void:
	var level := _level(p, out)
	var j := _jitter if p < 0x30 else Vector2i.ZERO
	var j2 := _jitter2 if p < 0x30 else Vector2i.ZERO
	var dim := level >> 2 if p < 0x30 else 0
	var y := 0xd8
	match which:
		0:
			_sprite(0x1a, 0, y + j.y, level, true)
			if dim > 0:
				_sprite(0x1a, 0, y + j2.y, dim, true)
		1:
			# FUN_80057348 writes the digits in the room the sprite leaves (0xa4, 0xa8): one line here
			_sprite(0xe, 0, y + j.y, level, true, "Max speed + %d mph up" % _bonus)
			if dim > 0:
				_sprite(0xe, 0, y + j2.y, dim, true, "Max speed + %d mph up" % _bonus)
		2:
			_sprite(0x1b, 0, y + j.y, level, true)
			if dim > 0:
				_sprite(0x1b, 0, y + j2.y, dim, true)
