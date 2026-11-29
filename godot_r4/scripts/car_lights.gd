## Car lights, like FUN_80015f60 (called from the car renderer FUN_8002d630 with the lighting flags of FUN_800138fc):
## the 7 lists of car child 003 are 0 headlight flares, 1 headlight trail sections, 2 headlight lenses, 3 brake light,
## 4 tail-light trail sections, 5 tail lights. All of it is additive (tpage 0x26 / E1 0x220, blend mode B+F).
##  - flags bit 0 (headlights, tunnels and night courses): flares + lenses + headlight trails, only while the car's
##    front is not turned away from the camera (view z of the car's back axis >= -0xec8); the flare colour is the chassis
##    RGBC dimmed by the angle with a random flicker.
##  - tail lights (intensity 0x18) and brake light (0x19) ramp up while braking (flags bit 2, 0x2a2 > 0): 0x80 -> 0xf0
##    with the headlights on, 0 -> 0x80 without, so the brake lights work in daylight too; drawn while view z < 2000.
##  - trails: the game keeps the last 4 frames of the trail sections' screen coordinates and joins them with gouraud
##    ribbons fading from the section centre (colour) to its edges (black): screen-space light streaks. They are drawn
##    the same way here, re-projected in front of the car's lights so walls and cars in front hide them, the car itself
##    not (TrailMesh, _near_depth).
##  - afterimage (state 0x17): when braking with the headlights on, the tail-light trail sections are recorded for 8
##    frames relative to the point where the braking started (world space, not screen space), then left behind and
##    faded out: red ghost streaks of the tail lights. It only runs while the light block's word 0x1c is set, which
##    only FUN_800443b0 does (to 1 for screen-filter codes 5-7), and nothing in the EXE or the overlays calls that
##    function: the effect is in the code but the shipped game never shows it; `afterimage` stays off here too.
##  - special chassis (byte 10 of the chassis; the game draws them in time attack only, FUN_80015f60 tests mode 0,
##    here in every mode, rivals included):
##    3 (PAC-MAN): FUN_800155d0 replaces the lights with a yellow halo, 16 gouraud triangles (EXE 0x8009e2bc, view
##    units) facing the camera around the car-local point (0, -92, 152), colour (v, v, 0) with v = the tail-light
##    level (+ a 0-15 flicker with the headlights on); 2 (UTOPIA): FUN_800153f4 adds the jet: 6 colours (EXE
##    0x8009e28c) moving toward 6 others (0x8009e2a4) with IR0 = (speed - 0x3e0) * 2 (+ 0-15), the flame (lists
##    8-11, one per frame & 3, gouraud quads, FUN_80015108), the textured nozzle glow (list 7, colour 4,
##    FUN_80014f2c) and 16 sparks (FUN_80014c34: LINE_F2 fading with their life, colour 5).
class_name CarLights
extends RefCounted

var lists: Array = []
var rgbc := Vector3i(128, 128, 128)

var lens: MeshInstance3D
var brake_mi: MeshInstance3D
var tail_mi: MeshInstance3D
var flares: Array[MeshInstance3D] = []
## The headlights seen from the player's car when the race camera, looking the other way, leaves them off: a rival behind
## in the mirror and the reflections (not in the game: its mirror keeps the race camera's choice). On Race.REAR_LAYER.
var rear_flares: Array[MeshInstance3D] = []
var rear_viewer := Vector3()
var beam := -1.0             # Race._update_lamps: its light on the course, 0 to 1 (-1: not set yet)
var overlay: TrailMesh
var head_depth := PackedFloat32Array([0, 0, 0, 0])   # camera depth of the car when each entry was taken
var tail_depth := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var _cam: Camera3D

var tail_level := 0       # 0x18 (piVar19[0x18])
var _trails_off := false  # (update offscreen: the trails already cleared)
var brake_level := 0      # 0x19
var flare_ir0 := 0x1000   # 0x13c: DPCS factor toward black (0x1000 = off)
var head_count := 0       # piVar19[3]: headlight trail history (ring of 4)
var head_idx := 0         # piVar19[4]
var head_ir0 := PackedInt32Array([0, 0, 0, 0])
var head_pts: Array = [[], [], [], []]
## The tail-light trail history: the game keeps 4 entries; `tail_len` here (OPTIONS > Video, 4 by default as the game; 5 or 6: a streak a
## little longer), in a ring of TAIL_HIST; `tail_gain` scales its red (OPTIONS > Video, 0 to 1, 1 the game's). Not in the game.
const TAIL_HIST := 10
const TRAIL_PULL := 0.5   # metres (_near_depth)
static var tail_len := 4
static var tail_gain := 1.0
var tail_count := 0       # piVar19[0xd]
var tail_idx := 0         # piVar19[0xe]
var tail_pts: Array = [[], [], [], [], [], [], [], [], [], []]
var afterimage := false   # piVar19[0x1c]
var ghost_state := 0      # piVar19[0x17]: 0 off, 1 recording, 2 fading
var ghost_count := 0      # piVar19[0x1a]
var ghost_idx := 0        # piVar19[0x1b]: ring of 8 {level, offsets from the anchor}
var ghost_anchor := Vector3.ZERO   # piVar19[0x1d..0x1f]
var ghost_level := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0])
var ghost_pts: Array = [[], [], [], [], [], [], [], []]

static var _shader: Shader

const HALO := [Vector2i(0, -180), Vector2i(68, -166), Vector2i(127, -127), Vector2i(166, -68), Vector2i(180, 0),
		Vector2i(166, 68), Vector2i(127, 127), Vector2i(68, 166), Vector2i(0, 180), Vector2i(-68, 166),
		Vector2i(-127, 127), Vector2i(-166, 68), Vector2i(-180, 0), Vector2i(-166, -68), Vector2i(-127, -127),
		Vector2i(-68, -166)]   # EXE 0x8009e2bc
const JET_BASE := [Vector3i(64, 64, 24), Vector3i(64, 43, 24), Vector3i(64, 16, 16), Vector3i(0, 0, 0),
		Vector3i(64, 16, 16), Vector3i(255, 128, 0)]   # EXE 0x8009e28c
const JET_FAR := [Vector3i(111, 115, 128), Vector3i(79, 91, 128), Vector3i(32, 32, 64), Vector3i(0, 0, 0),
		Vector3i(32, 32, 64), Vector3i(192, 128, 255)]   # EXE 0x8009e2a4

## The camera-facing halos (headlight flares, PAC-MAN halo) are linked into the car's ordering table in front of the
## whole car (FUN_80015cf8, FUN_800155d0): pulled 2 m towards the camera so no part of their own car cuts them.
const HALO_PULL := 2.0
## The lamps' quads at their body's depth, this much in front (ps1_light car_ot).
const LAMP_PULL := 0.01

const HALO_GAIN := 0.45   # PAC-MAN halo brightness
var special := 0          # chassis byte 10 (2 UTOPIA jet, 3 PAC-MAN halo)
var speed := 0            # 0x1d8 of the car (jet colours)
var halo: MeshInstance3D
var nozzle: MeshInstance3D
var flame: MeshInstance3D
var _flame_mesh := ArrayMesh.new()
var spark_mi: MeshInstance3D
var _spark_mesh := ArrayMesh.new()
var _frame := 0           # _DAT_800ac068
var _sparks: Array = []   # 16 x [life, pos (local x16), vel (x16 per frame)]

func build(car_json: Dictionary, dir: String, body: Node3D, root: Node) -> void:
	lists = car_json.get("lights", [])
	if lists.size() < 6:
		return
	var ch: Array = car_json.get("chassis", [])
	special = int(ch[5]) if ch.size() > 5 and int(ch[5]) >= 2 else 0
	var c: Array = car_json["light_rgbc"]
	rgbc = Vector3i(c[0], c[1], c[2])
	if _shader == null:
		_shader = load("res://shaders/ps1_light.gdshader")
	lens = _quads(lists[2], dir, body)
	brake_mi = _quads(lists[3], dir, body)
	tail_mi = _quads(lists[5], dir, body)
	var fan := _flare_mesh()
	for p in lists[0]["points"]:
		var mi := MeshInstance3D.new()
		mi.mesh = fan
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("textured", false)
		m.set_shader_parameter("flare", true)
		m.set_shader_parameter("pull", HALO_PULL)
		m.set_shader_parameter("bias", float(p[4]) if p.size() > 4 else -24.0)
		mi.material_override = m
		mi.visible = false
		root.add_child(mi)
		flares.append(mi)
	if special == 3:
		halo = MeshInstance3D.new()
		halo.mesh = _halo_mesh()
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var hm := ShaderMaterial.new()
		hm.shader = _shader
		hm.set_shader_parameter("textured", false)
		hm.set_shader_parameter("pull", HALO_PULL)
		halo.material_override = hm
		halo.visible = false
		root.add_child(halo)
	elif special == 2 and lists.size() >= 12:
		nozzle = _quads(lists[7], dir, body)
		if nozzle:
			for i in nozzle.mesh.get_surface_count():   # (the jet's glow, behind the car: pulled as before)
				var nm := nozzle.mesh.surface_get_material(i) as ShaderMaterial
				nm.set_shader_parameter("car_ot", false)
				nm.set_shader_parameter("pull", 0.15)
		flame = MeshInstance3D.new()
		flame.mesh = _flame_mesh
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fm := ShaderMaterial.new()
		fm.shader = _shader
		fm.set_shader_parameter("textured", false)
		fm.set_shader_parameter("bias", -19.0)
		flame.material_override = fm
		body.add_child(flame)
		spark_mi = MeshInstance3D.new()
		spark_mi.mesh = _spark_mesh
		spark_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark_mi.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
		var lm := ShaderMaterial.new()
		lm.shader = preload("res://shaders/ps1_line_add.gdshader")
		spark_mi.material_override = lm
		body.add_child(spark_mi)
		for k in 16:
			_sparks.append([0, Vector3i(), Vector3i()])
	overlay = TrailMesh.new()
	var tm := ShaderMaterial.new()
	tm.shader = _shader
	tm.set_shader_parameter("textured", false)
	tm.set_shader_parameter("gamma", 1.4)
	var sec: Array = lists[4]["sections"]
	tm.set_shader_parameter("bias", float(sec[0][4]) if not sec.is_empty() and sec[0].size() > 4 else -24.0)
	overlay.mat = tm
	overlay.top_level = true
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	overlay.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(overlay)


## The race (Race._trails_view_space, not the VS BATTLE's views nor the menus' previews): the trails on `layer`, which
## the race camera alone sees, built in its view space once a tick (TrailMesh.view_space, ps1_light.gdshader
## view_space) instead of put back in 3D from the interpolated camera on every rendered frame (0.3 ms a frame at 240).
## `layer` -1: the set's own (the VS BATTLE's views: each its set, VsRace.LIGHT_LAYERS; the shader leaves the trails
## out of the square reflection cubes' cameras that see that layer too).
func trails_in_view_space(layer: int) -> void:
	overlay.view_space = true
	if layer >= 0:
		overlay.layers = layer
	overlay.mat.set_shader_parameter("view_space", true)
	overlay.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))   # (view-space vertices: never culled)


## FT4 quads of one list as a mesh in the car's model space (one surface per texture page), child of the body.
## The middle of the tail lights (list 5's vertices, body space, Godot axes), INF without any (Race._update_lamps:
## their glow on the course).
func tail_centre() -> Vector3:
	if _tail_centre == Vector3(-1, -1, -1):   # (computed once: the lists never change)
		_tail_centre = Vector3.INF
		if lists.size() >= 6 and not (lists[5]["verts"] as Array).is_empty():
			var c := Vector3.ZERO
			var vs: Array = lists[5]["verts"]
			for p: Array in vs:
				c += Vector3(p[0], -p[1], -p[2])
			_tail_centre = c / vs.size()
	return _tail_centre


var _tail_centre := Vector3(-1, -1, -1)


## The headlights' places (the flares' points, list 0: the first 2, body space, Godot axes; Race._update_lamps), computed
## once.
func head_points() -> PackedVector3Array:
	if _head_points.is_empty() and not _head_done:
		_head_done = true
		var pts: Array = lists[0]["points"] if lists.size() > 0 else []
		for j in mini(pts.size(), 2):
			var q: Array = pts[j]
			_head_points.append(Vector3(q[0], -q[1], -q[2]))
	return _head_points


var _head_points := PackedVector3Array()
var _head_done := false


## The car model's own lights textures shift (OPTIONS > Fixes, this model only: CarView.apply_tex_model), in texels;
## x < -99: none, the sliders' (ps1_light tex_shift).
func set_tex_shift(v: Vector2) -> void:
	for mi: MeshInstance3D in [lens, brake_mi, tail_mi, nozzle]:
		if mi:
			mi.set_instance_shader_parameter(&"tex_shift", v)


func _quads(e: Dictionary, dir: String, body: Node3D) -> MeshInstance3D:
	if e["quads"].is_empty():
		return null
	var verts: Array = e["verts"]
	var by_tex := {}
	for q in e["quads"]:
		by_tex.get_or_add(q["tex"], []).append(q)
	var mesh := ArrayMesh.new()
	for tex: String in by_tex:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in by_tex[tex]:
			var v: Array = q["v"]
			var uv: Array = q["uv"]
			if v.max() >= verts.size():
				continue
			for j in [0, 1, 3, 0, 3, 2]:
				st.set_uv(Vector2(uv[j * 2], uv[j * 2 + 1]) / 256.0)   # (moved by « Textures shift »: ps1_light)
				var p: Array = verts[v[j]]
				st.add_vertex(Vector3(p[0], -p[1], -p[2]))
		st.commit(mesh)
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("page", AssetPath.res(dir + "lights_tex/%s.png" % tex))
		m.set_shader_parameter("bias", float(by_tex[tex][0].get("b", -20)))
		m.set_shader_parameter("car_ot", true)   # at the body's depth (ps1_light; not in the game)
		m.set_shader_parameter("pull", LAMP_PULL)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	body.add_child(mi)
	return mi


## FUN_80015cf8 draws a fan of 8 gouraud triangles (colour at the centre, black on the octagon rim, 128 x 102
## view units) facing the camera. Here one quad of that size whose shader rebuilds the same linear falloff to the
## octagon edge: a vertex-coloured fan left dark seams along its inner edges on the Forward+ renderer. Wound
## clockwise as seen from the camera (Godot's front face): the light shader culls back faces.
func _flare_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in [0, 2, 1, 0, 3, 2]:
		var c := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][j] as Vector2
		st.set_uv(c)
		st.add_vertex(Vector3(c.x * 128, c.y * 102, 0))
	return st.commit()


static func _set_level(mi: MeshInstance3D, level: float) -> void:
	if mi == null:
		return
	mi.visible = level > 0.0
	# (its materials' colour only when the level changed: most ticks it does not)
	if mi.has_meta("level") and float(mi.get_meta("level")) == level:
		return
	mi.set_meta("level", level)
	for i in mi.mesh.get_surface_count():
		(mi.mesh.surface_get_material(i) as ShaderMaterial).set_shader_parameter("colour", Vector3.ONE * level)


## One 30 Hz frame. `flags`: bit 0 headlights, bit 1 braking. `view_z`: view-space z of the car's (0,0,-4096) axis.
## `chassis`: the car's rotation (0x54/0x50/0x58, the matrix the afterimage is recorded with), in Godot axes.
## `offscreen` (OPTIONS > Fixes "Lighter rival lights", Race: a rival out of the race camera's view): its flares and
## trails, drawn for that camera alone, neither placed nor projected (their history started again when it comes back);
## the levels and the rear lights of the mirror and the reflections as ever.
func update(flags: int, view_z: int, body: Node3D, chassis: Basis, camera: Camera3D, hidden: bool,
		offscreen := false) -> void:
	if lists.size() < 6:
		return
	# afterimage: armed when braking with the headlights on, recording stops when either is released
	if not afterimage or flags & 3 != 3:
		if ghost_state == 1:
			ghost_state = 2
	elif ghost_state == 0:
		ghost_anchor = body.global_position
		ghost_state = 1
	# tail / brake light levels
	var lo := 0x80 if flags & 1 else 0
	var hi := 0xf0 if flags & 1 else 0x80
	if flags & 1 == 0:
		head_count = 0
	var d := hi - lo
	if flags & 2 == 0:
		tail_level = maxi(lo, tail_level - (R4.tsr(d, 3)))
		brake_level = maxi(0, brake_level - (hi >> 3))
	else:
		tail_level = mini(hi, tail_level + (R4.tsr(d, 2)))
		brake_level = mini(hi, brake_level + (hi >> 2))
	var front_on := flags & 1 != 0 and view_z >= -0xec8 and not hidden
	var rear_on := view_z < 2000 and not hidden
	var xf := body.global_transform
	_cam = camera
	overlay.body = body
	# headlights
	if flags & 1 != 0 and view_z < -0xec8:
		head_count = 0
	if offscreen:
		head_count = 0
	if front_on and not offscreen:
		var f := clampi(view_z, 0, 0xfff)
		var t := mini((view_z + 0xec8) / 2, 0x200) + ((randi() & 0x7fff & f) >> 2)
		flare_ir0 = 0x1000 - mini(t, 0xe00)
		var col := Vector3(rgbc) * float(0x1000 - flare_ir0) / 4096.0 / 255.0
		var pts: Array = lists[0]["points"]
		for i in flares.size():
			var p: Array = pts[i]
			flares[i].global_transform = Transform3D(camera.global_basis.orthonormalized() * Basis.from_scale(Vector3.ONE * R4.UNIT * 0.25),
					xf * Vector3(p[0], -p[1], -p[2]))
			flares[i].material_override.set_shader_parameter("colour", col)
			flares[i].visible = true
		# headlight trail history: older entries fade (IR0 += IR0 / 2), the new one is brighter facing the camera
		for k in head_count:
			var j := (head_idx + k) & 3
			head_ir0[j] = mini(head_ir0[j] + R4.tsr(head_ir0[j], 1), 0x1000)
		head_count = mini(head_count + 1, 4)
		head_idx = (head_idx + 3) & 3
		head_ir0[head_idx] = maxi(0x200, 0x1000 - f)
		head_pts[head_idx] = _project(lists[1]["verts"], xf, camera)
		head_depth[head_idx] = _near_depth(lists[1]["verts"], xf)
	else:
		for fl in flares:
			fl.visible = false
	# (the lenses face forward, culled from behind: the race camera does not see them lit for the mirror)
	var rear := _update_rear(flags, front_on, xf, hidden, body.is_visible_in_tree())
	_set_level(lens, 1.0 if front_on or rear else 0.0)
	# tail lights
	if rear_on and not offscreen:
		tail_count = mini(tail_count + 1, clampi(tail_len, 2, TAIL_HIST))
		tail_idx = (tail_idx + TAIL_HIST - 1) % TAIL_HIST
		tail_pts[tail_idx] = _project(lists[4]["verts"], xf, camera)
		tail_depth[tail_idx] = _near_depth(lists[4]["verts"], xf)
	else:
		tail_count = 0
		if ghost_state == 1:
			ghost_state = 2
	_set_level(tail_mi, tail_level / 128.0 if rear_on else 0.0)
	_set_level(brake_mi, brake_level / 128.0 if rear_on else 0.0)
	if not offscreen or not _trails_off:
		_build_trails(front_on and not offscreen, rear_on and not offscreen)
	_trails_off = offscreen
	_afterimage(body, chassis, camera, hidden)
	_frame += 1
	if special == 3:
		_halo(flags, xf, camera, hidden)
	elif special == 2 and flame:
		_jet(hidden)


## The PAC-MAN halo fan (centre colour, black rim), in view units; wound clockwise as seen from the camera.
func _halo_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var a: Vector2i = HALO[i]
		var b: Vector2i = HALO[(i + 1) % 16]
		for e in [[Vector2i.ZERO, Color.WHITE], [a, Color.BLACK], [b, Color.BLACK]]:
			st.set_color(e[1])
			st.add_vertex(Vector3(e[0].x, -e[0].y, 0))
	return st.commit()


## FUN_800155d0 (and the level of FUN_80015f60 it reads, piVar19[2]).
func _halo(flags: int, xf: Transform3D, camera: Camera3D, hidden: bool) -> void:
	var v := tail_level + ((randi() & 15) if flags & 1 else 0)
	halo.visible = v >= 1 and not hidden
	if not halo.visible:
		return
	halo.global_transform = Transform3D(camera.global_basis.orthonormalized() * Basis.from_scale(Vector3.ONE * R4.UNIT * 0.25),
			xf * Vector3(0, 92, -152))
	# toned down from the game's level (HALO_GAIN): additive over a modern picture, it glared
	halo.material_override.set_shader_parameter("colour", Vector3(v, v, 0) / 255.0 * HALO_GAIN)


## FUN_800153f4: jet colours from the speed, the flame of this frame, the nozzle glow and the sparks.
func _jet(hidden: bool) -> void:
	flame.visible = not hidden
	spark_mi.visible = not hidden
	if hidden:
		if nozzle:
			nozzle.visible = false
		return
	var ir0 := clampi((speed - 0x3e0) * 2, 0, 0x1000) + (randi() & 15)
	var cols: Array[Color] = []
	for k in 6:
		var b: Vector3i = JET_BASE[k]
		var f: Vector3i = JET_FAR[k]
		cols.append(Color8(clampi(b.x + ((f.x - b.x) * ir0 >> 12), 0, 255), clampi(b.y + ((f.y - b.y) * ir0 >> 12), 0, 255),
				clampi(b.z + ((f.z - b.z) * ir0 >> 12), 0, 255)))
	if nozzle:
		nozzle.visible = true
		for i in nozzle.mesh.get_surface_count():
			(nozzle.mesh.surface_get_material(i) as ShaderMaterial).set_shader_parameter("colour",
					Vector3(cols[4].r, cols[4].g, cols[4].b) * 255.0 / 128.0)
	_flame_mesh.clear_surfaces()
	var e: Dictionary = lists[8 + (_frame & 3)]
	var verts: Array = e["verts"]
	var pos := PackedVector3Array()
	var col := PackedColorArray()
	for q: Dictionary in e["gquads"]:
		var v: Array = q["v"]
		var c: Array = q["c"]
		if v.max() >= verts.size() or c.max() >= 6:
			continue
		# both windings: the game draws the flame from any side (the NCLIP result only has to be non-zero)
		for j in [0, 1, 3, 0, 3, 2, 0, 3, 1, 0, 2, 3]:
			var p: Array = verts[v[j]]
			pos.append(Vector3(p[0], -p[1], -p[2]))
			col.append(cols[int(c[j])])
	_add_surface(Mesh.PRIMITIVE_TRIANGLES, pos, col)
	# FUN_80014c34: one dead spark relit now and then, each line from its place to where it goes next
	var ends := PackedVector3Array()
	var others := PackedVector3Array()
	var sides := PackedVector2Array()
	var lcol := PackedColorArray()
	var relight := (randi() & 3) == 0
	for s in _sparks:
		var life: int = s[0] - 0xaa
		if life < 1:
			if not relight:
				s[0] = life
				continue
			relight = false
			life = 0x1000
			var vx := (randi() & 0x1ff) - 0x100
			var vy := (randi() & 0x1ff) - 0x100
			s[1] = Vector3i(vx, (randi() & 0x1ff) + 0x40, (randi() & 0x7f) - 0xc30)
			s[2] = Vector3i(vx / 2, vy / 2, -(speed / 4 + 0xa0))
		s[0] = life
		var p0: Vector3i = s[1]
		var p1: Vector3i = p0 + s[2]
		var c5 := Color(cols[5] * (life / 4096.0), 1.0)
		var a := Vector3(p0.x, -p0.y, -p0.z) / 16.0
		var z := Vector3(p1.x, -p1.y, -p1.z) / 16.0
		# a line a PS1 pixel wide whatever the resolution (ps1_line_add.gdshader; the other end's side the other way)
		for e2: Array in [[a, z, 1.0], [a, z, -1.0], [z, a, -1.0], [a, z, -1.0], [z, a, 1.0], [z, a, -1.0]]:
			ends.append(e2[0])
			others.append(e2[1])
			sides.append(Vector2(e2[2], 0.0))
			lcol.append(c5)
		s[1] = p1
	_spark_mesh.clear_surfaces()
	if not ends.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = ends
		arr[Mesh.ARRAY_COLOR] = lcol
		arr[Mesh.ARRAY_TEX_UV] = sides
		arr[Mesh.ARRAY_CUSTOM0] = others.to_byte_array().to_float32_array()
		_spark_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
				Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)


func _add_surface(prim: int, pos: PackedVector3Array, col: PackedColorArray) -> void:
	if pos.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_COLOR] = col
	_flame_mesh.add_surface_from_arrays(prim, arr)


## The flares for the mirror and the cube faces, on render layer `layer`: each turned to the camera that draws it.
func build_rear(layer: int) -> void:
	if flares.is_empty() or not rear_flares.is_empty():
		return
	for f in flares:
		var mi := MeshInstance3D.new()
		mi.mesh = f.mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = layer
		var m := f.material_override.duplicate() as ShaderMaterial
		m.set_shader_parameter("face_view", true)
		mi.material_override = m
		mi.visible = false
		f.get_parent().add_child(mi)
		rear_flares.append(mi)


## FUN_80015cf8's flare level and colour as seen from rear_viewer; lit only where the race camera's flares are off.
func _update_rear(flags: int, front_on: bool, xf: Transform3D, hidden: bool, shown: bool) -> bool:
	if rear_flares.is_empty():
		return false
	var fwd := -xf.basis.z.normalized()
	var z := int(-4096.0 * fwd.dot((xf.origin - rear_viewer).normalized()))
	var on := flags & 1 != 0 and not front_on and not hidden and shown and z >= -0xec8
	if on:
		var t := mini((z + 0xec8) / 2, 0x200) + ((randi() & 0x7fff & clampi(z, 0, 0xfff)) >> 2)
		var col := Vector3(rgbc) * float(mini(t, 0xe00)) / 4096.0 / 255.0
		var pts: Array = lists[0]["points"]
		for i in rear_flares.size():
			var p: Array = pts[i]
			rear_flares[i].global_transform = Transform3D(Basis.from_scale(Vector3.ONE * R4.UNIT * 0.25), xf * Vector3(p[0], -p[1], -p[2]))
			rear_flares[i].material_override.set_shader_parameter("colour", col)
	for f in rear_flares:
		f.visible = on
	return on


## Every drawn node of the lights (for the render layers).
func nodes() -> Array:
	var out: Array = flares.duplicate()
	for n in [halo, overlay, lens, brake_mi, tail_mi, nozzle, flame, spark_mi]:
		if n:
			out.append(n)
	return out


## Camera-facing flares and halo placed from the camera every tick: no interpolation across a cut.
func reset_interpolation() -> void:
	for f in flares + rear_flares:
		f.reset_physics_interpolation()
	if halo:
		halo.reset_physics_interpolation()


## FUN_800172d4, on every camera change (TV camera, intro key): the trail histories restart, so no streak joins
## the screen positions of two shots.
func cut() -> void:
	head_count = 0
	tail_count = 0
	ghost_state = 0
	ghost_count = 0


## Afterimage of the tail lights (end of FUN_80015f60).
func _afterimage(body: Node3D, chassis: Basis, camera: Camera3D, hidden: bool) -> void:
	if ghost_state == 0:
		return
	if ghost_state == 1:
		# MVMVA with the car rotation and TR = position - anchor: the sections relative to the anchor
		var rel := PackedVector3Array()
		var m := chassis * Basis.from_scale(Vector3.ONE * R4.UNIT * 0.25)
		var t := body.global_position - ghost_anchor
		for p in lists[4]["verts"]:
			rel.append(m * Vector3(p[0], -p[1], -p[2]) + t)
		ghost_count += 1
		if ghost_count == 8:
			ghost_state = 2
		ghost_idx = (ghost_idx + 7) & 7
		ghost_level[ghost_idx] = tail_level
		ghost_pts[ghost_idx] = rel
	if ghost_count == 0:
		return
	# fade: 4 per frame while recording, 8 afterwards; the oldest entry is dropped when it reaches 0
	var dec := 8 if ghost_state == 2 else 4
	var last := 0
	for k in ghost_count:
		var gj := (ghost_idx + k) & 7
		ghost_level[gj] = maxi(0, ghost_level[gj] - dec)
		last = ghost_level[gj]
	if last == 0:
		ghost_count -= 1
	if ghost_count == 0:
		ghost_state = 0
		return
	if ghost_count < 2 or hidden:
		return
	# newest entry black, older ones red (level, 0, 0), the oldest black again
	var j := ghost_idx
	var newer := _project_ghost(ghost_pts[j], camera)
	var newer_d := _ghost_depth(ghost_pts[j])
	var c_newer := Color.BLACK
	var left := ghost_count
	while true:
		left -= 1
		if left < 1:
			break
		j = (j + 1) & 7
		var older := _project_ghost(ghost_pts[j], camera)
		var c_older := Color.BLACK if left == 1 else Color(ghost_level[j] / 255.0, 0, 0)
		_ribbons(lists[4], newer, older, c_newer, c_older, newer_d)
		newer = older
		newer_d = _ghost_depth(ghost_pts[j])
		c_newer = c_older
		if c_older.r <= 0.0:
			break
	overlay.rebuild(camera)


## The depth a light's trails are put back at: its nearest point, TRAIL_PULL nearer: at the car's own depth (its
## centre) they went behind the body they sit on, a car followed hiding its streaks (the game draws them after it).
func _near_depth(verts: Array, xf: Transform3D) -> float:
	var near := INF
	var inv := _cam.global_transform.affine_inverse() * xf   # (the camera's inverse once, not for every vertex)
	for p in verts:
		near = minf(near, -(inv * Vector3(p[0], -p[1], -p[2])).z)
	return near - TRAIL_PULL


## Distance of a world point along the camera's view axis (Camera3D.project_position's z_depth).
func _depth(w: Vector3) -> float:
	return -(_cam.global_transform.affine_inverse() * w).z


func _ghost_depth(rel: PackedVector3Array) -> float:
	if rel.is_empty():
		return 1.0
	var c := Vector3.ZERO
	for r in rel:
		c += r
	return _depth(ghost_anchor + c / rel.size())


func _project_ghost(rel: PackedVector3Array, camera: Camera3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for r in rel:
		var w := ghost_anchor + r
		out.append(camera.unproject_position(w) if not camera.is_position_behind(w) else Vector2(INF, INF))
	return out


func _project(verts: Array, xf: Transform3D, camera: Camera3D) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in verts:
		var w: Vector3 = xf * Vector3(p[0], -p[1], -p[2])
		out.append(camera.unproject_position(w) if not camera.is_position_behind(w) else Vector2(INF, INF))
	return out


func _build_trails(front_on: bool, rear_on: bool) -> void:
	overlay.clear()
	if front_on and head_count > 1:
		# colours from each entry's IR0 (DPCS of the chassis RGBC toward black), 0 after the last one; segment
		# (entry j, entry j+1) uses colours j+1, j+2 (the game's first pass joins the newest entry with itself)
		var cols: Array[Color] = []
		for k in head_count - 1:
			var v := Vector3(rgbc) * float(0x1000 - head_ir0[(head_idx + k) & 3]) / 4096.0 / 255.0
			cols.append(Color(v.x, v.y, v.z))
		cols.append(Color.BLACK)
		cols.append(Color.BLACK)
		for j in head_count - 2:
			_ribbons(lists[1], head_pts[(head_idx + j) & 3], head_pts[(head_idx + j + 1) & 3], cols[j + 1], cols[j + 2],
					head_depth[(head_idx + j) & 3])
	var tails := mini(tail_count, clampi(tail_len, 2, TAIL_HIST))
	if rear_on and tails > 1 and tail_gain > 0.0:
		# red ramp: (level, 0, 0) x tail_gain, each older entry 3/4 of the previous one, black after the last
		var c := tail_level
		for j in tails - 1:
			var c2 := c - (c >> 2) if j < tails - 2 else 0
			if c <= 0:
				break
			_ribbons(lists[4], tail_pts[(tail_idx + j) % TAIL_HIST], tail_pts[(tail_idx + j + 1) % TAIL_HIST],
					Color(c * tail_gain / 255.0, 0, 0), Color(c2 * tail_gain / 255.0, 0, 0),
					tail_depth[(tail_idx + j) % TAIL_HIST])
			c = c2
	if _cam:
		overlay.rebuild(_cam)


## FUN_80015910: per section (v0, v1, v2 edges, v3 centre) three quads from the centre line to each edge, between
## the newer and the older screen positions; skipped when the section's triangle faces away (NCLIP).
func _ribbons(e: Dictionary, now: PackedVector2Array, old: PackedVector2Array, c1: Color, c2: Color, depth: float) -> void:
	if now.is_empty() or old.is_empty():
		return
	var d := maxf(depth, _cam.near * 2.0) if _cam else depth
	for s in e["sections"]:
		var v: Array = s
		if v.max() >= now.size():
			continue
		var a := now[v[0]]
		var b := now[v[1]]
		var cc := now[v[2]]
		if not (a.is_finite() and b.is_finite() and cc.is_finite() and old[v[3]].is_finite()):
			continue
		if a.x * b.y + b.x * cc.y + cc.x * a.y - a.x * cc.y - b.x * a.y - cc.x * b.y <= 0:
			continue
		for i in 3:
			if not old[v[i]].is_finite():
				continue
			var nc := now[v[3]]
			var ne := now[v[i]]
			var oc := old[v[3]]
			var oe := old[v[i]]
			overlay.sv.append(Vector3(nc.x, nc.y, d))
			overlay.sv.append(Vector3(ne.x, ne.y, d))
			overlay.sv.append(Vector3(oc.x, oc.y, d))
			overlay.sv.append(Vector3(oe.x, oe.y, d))
			overlay.vc.append(c1)
			overlay.vc.append(Color.BLACK)
			overlay.vc.append(c2)
			overlay.vc.append(Color.BLACK)


## The light trails: gouraud quads (colour on the centre line, black on the edges) built from screen positions, put
## back in 3D at the depth their lights had when the newer position was taken (_near_depth), so the depth test hides
## them behind walls and cars. Additive, through the light shader (both windings: it culls).
## The ribbons are kept in screen space and put back in 3D on every rendered frame from the camera's interpolated
## transform (physics interpolation draws the camera between two 30 Hz ticks): rebuilt from its tick pose, they would
## run up to one tick ahead of the car at high frame rates.
class TrailMesh:
	extends MeshInstance3D
	# the ribbons as the mesh's own arrays, filled by CarLights._ribbons (32 sets a tick in a 4-player VS BATTLE:
	# an Array of ribbons turned into a mesh a vertex at a time took ~0.08 ms a set): 4 vertices each (centre and edge,
	# newer then older), their screen point and depth (x, y, d); their colours (the centre's, black at the edge)
	var sv := PackedVector3Array()
	var vc := PackedColorArray()
	static var _idx := PackedInt32Array()   # the ribbons' triangles, ribbon after ribbon (grown as needed)

	func clear() -> void:
		sv.clear()
		vc.clear()

	func is_empty() -> bool:
		return sv.is_empty()
	var mat: ShaderMaterial
	var _am := ArrayMesh.new()
	var _cam: Camera3D

	func rebuild(cam: Camera3D) -> void:
		_cam = cam
		if view_space:
			_tick_cam = cam.global_transform
			_tick_inv = body.global_transform.affine_inverse() if body and is_instance_valid(body) else Transform3D.IDENTITY
			_tick_ok = body != null and is_instance_valid(body)
			_follow()
		_draw()

	var view_space := false   # (CarLights.trails_in_view_space: built once a tick, nothing to redo each frame)
	var body: Node3D           # the car's body (CarLights.update): the trails follow it between ticks
	var _tick_cam := Transform3D.IDENTITY   # the camera the trails were taken from, at the tick
	var _tick_inv := Transform3D.IDENTITY   # the body there, at the tick (inverse)
	var _tick_ok := false

	func _process(_delta: float) -> void:
		if view_space:
			_follow()
		elif _cam and is_instance_valid(_cam):
			_draw()

	## Built in the tick camera's view space, the trails set on that camera and carried with the car as drawn (its
	## move and its turn since the tick): between two ticks (physics interpolation) they keep to the car and to the
	## world, the camera moving on (left in the view's space they kept their place on the screen for the whole tick,
	## off the car and the scenery; moved only, not turned, they jumped at each tick in the bends).
	func _follow() -> void:
		var xf := _tick_cam
		if _tick_ok and is_instance_valid(body):
			xf = body.get_global_transform_interpolated() * _tick_inv * _tick_cam
		global_transform = xf

	var _empty := false   # (nothing drawn: its surfaces already cleared, no need to clear them every frame)

	const RIBBON_TRIS := [0, 1, 2, 1, 2, 3, 0, 2, 1, 1, 3, 2]   # (both windings: the shader culls)

	func _draw() -> void:
		if sv.is_empty():
			if not _empty:
				mesh = _am
				_am.clear_surfaces()
				_empty = true
			return
		_empty = false
		mesh = _am
		_am.clear_surfaces()
		var cam := _cam
		var size: Vector2 = cam.get_viewport().get_visible_rect().size
		var n_r := sv.size() / 4
		if _idx.size() < n_r * 12:
			for i in range(_idx.size() / 12, n_r + 32):
				for k in 12:
					_idx.append(i * 4 + RIBBON_TRIS[k])
		var verts := sv
		if view_space:
			# the shader puts each point back at its depth on its view ray (ps1_light view_space): the arrays as they are
			set_instance_shader_parameter("screen_size", size)
		else:
			# Camera3D.project_position from the interpolated pose: the view ray scaled to depth d
			var xf := cam.get_global_transform_interpolated()
			verts = PackedVector3Array()
			verts.resize(sv.size())
			for j in sv.size():
				var q := sv[j]
				var n := cam.project_local_ray_normal(Vector2(q.x, q.y))
				verts[j] = xf * (n * (q.z / maxf(-n.z, 1e-4)))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = vc
		arrays[Mesh.ARRAY_INDEX] = _idx.slice(0, n_r * 12)
		_am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_am.surface_set_material(0, mat)
