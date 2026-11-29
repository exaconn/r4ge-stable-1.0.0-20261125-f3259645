## Grand Prix race intro (FUN_80045b84, first attempt branch): the team's scripted camera over the course and the
## start (FUN_800455dc / FUN_800454f4, tools/godot_intro.py) with the team's race queen standing on the grid
## (FUN_800451d4: model 0853 + 2 * team, the shared 0861 too on some courses, each with its own light rig and a
## round shadow). The race clock restarts at frame 90 (countdown) when the last key is reached; the gas button skips
## to 30 frames later (the game: Start, after frame 30).
class_name RaceIntro
extends Node3D

## ScaleMatrix(409) of FUN_80044c30: model units -> render units.
const QUEEN_SCALE := 409.0 / 4096.0
## Shadow fan of FUN_80044eb0: 16 segments of radius 800 model units, centre grey 0x50 subtracted, rim 0.
const SHADOW_RADIUS := 800.0
const SHADOW_GREY := 0x50

var keys: Array = []
var length := 0                     # _DAT_800ac8a0: frames
var t := 0                          # _DAT_800ac890
var cut := false                    # the camera jumped this frame (no physics interpolation)
var new_key := false                # a new key segment started (FUN_800172d4: the light trails restart)
var _seg := -1

static var _data: Dictionary


func build(course_index: int, team: int) -> void:
	name = "Intro"
	keys = data()["cameras"][course_index][team]
	for k in range(1, 16):
		length = maxi(length, int(keys[k]["time"]) * 6)
	var poses: Array = data()["queens"][course_index][team]
	_add_queen(853 + 2 * team, poses[0])
	if _data["second_queen"][course_index]:
		_add_queen(861, poses[1])


## intro.json (tools/godot_intro.py), read once.
static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/intro/intro.json"))
	return _data


## One frame: false once the intro is over.
func step(skip: bool) -> bool:
	if skip and t > 0x1e and length > t + 0x1e:
		length = t + 0x1e
	t += 1
	if t >= length:
		t = length
		visible = false
		return false
	return true


## FUN_800455dc: the camera between the two keys around frame t (linear; equal times = a cut), placed by
## FUN_800454f4 at `distance` from the target along its view axis. Returns the projection H.
func place_camera(cam: R4Camera, car: CarPhysics) -> int:
	var b := 1
	while b < 16 and t > int(keys[b]["time"]) * 6:
		b += 1
	b = mini(b, 15)
	new_key = b != _seg
	cut = b != _seg and (_seg < 0 or (b >= 2 and int(keys[b - 1]["time"]) == int(keys[b - 2]["time"])))
	_seg = b
	var ka: Dictionary = keys[b - 1]
	var kb: Dictionary = keys[b]
	var dur := (int(kb["time"]) - int(ka["time"])) * 6
	var u := t - int(ka["time"]) * 6
	var pa := _target(ka, car)
	var pb := _target(kb, car)
	var lerp_i := func(a: int, c: int) -> int: return c if dur < 1 else a + (c - a) * u / dur
	var target := Vector3i(lerp_i.call(pa.x, pb.x), lerp_i.call(pa.y, pb.y), lerp_i.call(pa.z, pb.z))
	cam.pitch = -int(lerp_i.call(int(ka["pitch"]), int(kb["pitch"])))
	cam.yaw = lerp_i.call(int(ka["yaw"]), int(kb["yaw"]))
	cam.roll = lerp_i.call(int(ka["roll"]), int(kb["roll"]))
	var dist: int = lerp_i.call(int(ka["distance"]), int(kb["distance"]))
	# the eye is `dist` behind the target along the view's z axis (row 2 of the world -> view rotation)
	var v := cam.view_matrix()
	cam.pos = target - Vector3i(v[6] * dist >> 12, v[7] * dist >> 12, v[8] * dist >> 12)
	return lerp_i.call(int(ka["projection"]), int(kb["projection"]))


static func _target(k: Dictionary, car: CarPhysics) -> Vector3i:
	if k["follow_car"]:
		return Vector3i(car.r_x, car.r_y, car.r_z)
	var p: Array = k["target"]
	return Vector3i(int(p[0]), int(p[1]), int(p[2]))


func _add_queen(entry: int, pose: Dictionary) -> void:
	var mesh := queen_mesh(entry)
	var rot: Array = pose["rot"]
	light_queen(mesh, pose, int(rot[0]), int(rot[1]), int(rot[2]))
	var p: Array = pose["pos"]
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(queen_basis(int(rot[0]), int(rot[1]), int(rot[2])),
			R4.render_to_godot(int(p[0]), int(p[1]), int(p[2])))
	add_child(mi)
	var sh := MeshInstance3D.new()
	sh.mesh = _shadow_mesh()
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# lifted 2 cm off the road it lies on
	sh.transform = mi.transform.translated(Vector3.UP * 0.02)
	add_child(sh)


## A race-queen model (0853 + 2 * team, 0861) with one PS1 material per surface; light_queen sets its lights.
static func queen_mesh(entry: int) -> ArrayMesh:
	R4.load_tables()
	var dir := "res://data/intro/queen_%04d" % entry
	var res := R4Mesh.load_mesh(dir + ".bin", true)
	var mesh: ArrayMesh = res[0]
	var names: Array = res[1]
	for i in names.size():
		var nm: String = names[i]
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/ps1_car.gdshader")
		sm.set_shader_parameter("specular", false)   # FUN_800451d4 -> FUN_8005f3f4(.., 0, ..): NCDT / NCDS
		sm.set_shader_parameter("ot_step", 0.001)     # biases within the model only (ps1_car.gdshaderinc)
		if nm.begins_with("flat_"):
			var rgb := nm.substr(5, 6).hex_to_int()
			sm.set_shader_parameter("textured", false)
			sm.set_shader_parameter("base_colour", Vector3(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255) / 255.0)
		else:
			sm.set_shader_parameter("page", AssetPath.res(dir + "_tex/" + nm + ".png"))
			sm.set_shader_parameter("textured", true)
		mesh.surface_set_material(i, sm)
	return mesh


## FUN_80044c30: the model drawn with RotY(-yaw) RotX(-pitch) RotZ(-roll), model units -> render units (scale) ->
## Godot (render units are a quarter of a geometry unit).
static func queen_basis(pitch: int, yaw: int, roll: int) -> Basis:
	var m := R4.mul(R4.rot_y(-yaw), R4.mul(R4.rot_x(-pitch), R4.rot_z(-roll)))
	return R4.basis_from(m) * Basis.from_scale(Vector3.ONE * QUEEN_SCALE * 0.25 * R4.UNIT)


## FUN_80044c30: lit with L * RotY(yaw - 0x400) RotX(pitch) RotZ(roll), L = the pose's directions with y negated,
## and the pose's colours and back colour.
static func light_queen(mesh: ArrayMesh, pose: Dictionary, pitch: int, yaw: int, roll: int) -> void:
	var lr := R4.mul(R4.rot_y(yaw - 0x400), R4.mul(R4.rot_x(pitch), R4.rot_z(roll)))
	var lm := PackedInt32Array()
	for d: Array in pose["dirs"]:
		lm.append_array([int(d[0]), -int(d[1]), int(d[2])])
	var llm := R4.mul(lm, lr)
	var cols: Array = pose["colours"]
	var amb: Array = pose["ambient"]
	for i in mesh.get_surface_count():
		var sm: ShaderMaterial = mesh.surface_get_material(i)
		for k in 3:
			sm.set_shader_parameter("light%d" % k, Vector3(llm[k * 3], -llm[k * 3 + 1], -llm[k * 3 + 2]) / 4096.0)
		sm.set_shader_parameter("lcm", Basis(_col(cols[0]), _col(cols[1]), _col(cols[2])))
		sm.set_shader_parameter("bk", Vector3(int(amb[0]), int(amb[1]), int(amb[2])) / 256.0)


static func _col(c: Array) -> Vector3:
	return Vector3(int(c[0]), int(c[1]), int(c[2])) / 256.0


static func _shadow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g := Color8(SHADOW_GREY, SHADOW_GREY, SHADOW_GREY)
	for i in 16:
		st.set_color(g)
		st.add_vertex(Vector3.ZERO)
		for a in [(i + 1) * TAU / 16.0, i * TAU / 16.0]:
			st.set_color(Color.BLACK)
			st.add_vertex(Vector3(sin(a), 0, cos(a)) * SHADOW_RADIUS)
	var mesh := st.commit()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/ps1_shadow_sub.gdshader")
	mesh.surface_set_material(0, sm)
	return mesh
