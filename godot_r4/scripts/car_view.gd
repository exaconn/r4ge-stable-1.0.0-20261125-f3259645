## Display of one car (FUN_8002d630 / FUN_8002d104): the draw-list parts placed from the car state, lit by the
## course presets (CarLighting, per car since it depends on the car's own segment and lane), and its lights.
class_name CarView
extends RefCounted

var parts := {}         # name -> MeshInstance3D (car draw list of FUN_8002d104)
var lighting: CarLighting
var lights := CarLights.new()
## The VS BATTLE's other views: the same lights again for each one's camera (split_lights), each set on its view's
## layer; `lights2` the second view's.
var light_sets: Array[CarLights] = []
var lights2: CarLights:
	get:
		return light_sets[0] if not light_sets.is_empty() else null
var _json := {}
var _root: Node
var chassis_m := PackedInt32Array()
var _car_mats: Array[ShaderMaterial] = []
var _lit: Array[GeometryInstance3D] = []   # the parts with the car shaders (set_lighting)
# reflection pass surfaces: [mesh, surface, modern material, PSX material] (set_env_style)
var _env_slots: Array = []
var _env_psx := false
var _env_off := false      # no modern reflection pass (set_env_off)
var _env_page: Texture2D

# preview layers (car picker): name -> [[MeshInstance3D, surface], ...], in display order
const LAYERS := ["Body", "Reflections", "Shadow", "Tread", "Tire bevel", "Sidewalls (rims)",
		"Wheels (other faces)", "Discs and calipers", "Lights"]
const WHEEL_ROLES := {"tread": "Tread", "bevel": "Tire bevel", "rim": "Sidewalls (rims)", "rim_solid": "Sidewalls (rims)"}
var _layers := {}
# street car paint (menu): car.json "paint" (tools/godot_export.py export_car_paint) and its surfaces [material, row]
var _paint := {}
var _dir := ""
var _paint_mats: Array = []
var _paint_c := -1          # the colour set_paint gave (build_lods: the simplified bodies painted the same)
static var _paint_atlas: Texture2D
static var _hidden_mat: ShaderMaterial

## Options menu: every face of the cars drawn from both sides (the game: NCLIP, the faces turned away skipped; the
## wheels are both sides anyway). Read when the materials are made, apply_sides for a car already built.
static var double_sided := false
## OPTIONS > Video > Wheels detail: High (0) the wheels as exported, rounded in 32 pieces a turn; Medium (1) in 16
## (car_X_<part>_med.bin, tools/godot_export.py TYRE_SEGMENTS_MEDIUM); Low (2) in 12 (_low.bin, TYRE_SEGMENTS_LOW). Read
## when a car is built.
static var wheels_detail := 0
## OPTIONS > Video > Car shadows (not in the game, Settings video/car_shadows; read when a car is built): Game (0) the
## game's flat polygon, darkening alike to its edge (ps1_car_shadow.gdshader); Soft (1) the same polygon soft edged;
## Projected (2) the car itself (its body and wheels as drawn) cast on the road along the course's light. Both drawn
## from a mask (_build_shadow_map: the polygon seen from above, or the car seen along the light, in a little viewport
## of the car's own) on a quad of the shadow's plane (ps1_car_shadow_map.gdshader: bilinear, a soft edge), darker
## under the tyres, fainter as the car rises; their opacity OPTIONS > Fixes "Shadow opacity" (the shader global
## r4_shadow_opacity, Settings fixes/shadow_opacity). The soft mask (fixed) rendered once for every car of the same
## shadow polygon (_shared_soft); with Projected (pick_shadows): the projected shadow on the players' cars and on the
## rivals drawn whole (level of detail 0), the nearest a camera first, `projected_count` cars at most in all
## (OPTIONS > Video "Projected shadows (max)", Settings video/projected_max), the soft one on the others;
## the projected mask always at its full size (it goes soft with the level of detail). Their texels across: OPTIONS > Video "Shadow
## resolution" (Settings video/shadow_resolution: 128 low, 256 medium, 512 high; read when a car is built), the soft
## mask's and the projected one's; the rivals': "Shadow resolution (rivals)" (video/shadow_resolution_rivals).
const SHADOW_GAME := 0
const SHADOW_SOFT := 1
const SHADOW_PROJECTED := 2
static var shadow_style := SHADOW_GAME
static var projected_count := 8      # cars with the projected shadow at most, the players' included (1 .. 8)
const PROJECTED_MAX := 8
const SHADOW_KEEP := 2.0          # metres a car keeps its rank by (no flicker between two cars)
const SHADOW_PICK_EVERY := 10     # ticks between two picks
static var shadow_res := 128
static var shadow_res_rivals := 128   # OPTIONS > Video "Shadow resolution (rivals)": the rivals' masks (rival)
var rival := false               # a rival's car (Race / VsRace, before build): its masks at shadow_res_rivals
var _shadow_res := 128           # shadow_res (or shadow_res_rivals) when this car was built
const SHADOW_MARGIN := 40.0      # model units round what casts, in the mask (its soft edge)
const SHADOW_FADE_M := 2.5       # metres off the road at which the soft / projected shadow is gone (to SHADOW_MIN)
const SHADOW_MIN := 0.2
const SHADOW_SLANT := 1.0        # the projected shadow's light at most this far sideways for 1 down (45 degrees)
var _sun := Vector3.ZERO         # the projected shadow's light (Godot, towards it), smoothed
var _rest_lift := INF            # the body's height over the shadow's plane with the wheels down
var _tyre_pts: Array = []        # [part, its local point] the right front and right rear tyres' centres
var _shadow_vp: SubViewport      # the mask read now: _proj_vp, or the shared soft one
var _proj_vp: SubViewport        # the projected mask's viewport (own world), camera and copies [MeshInstance3D, part]
var _shadow_cam: Camera3D
var _shadow_copies: Array = []
var _mask_dirty := true         # the projected mask to draw again (_update_shadow: what it shows moved)
var _mask_key: Array = []       # the camera's and the copies' transforms when it was last drawn
var _shadow_poly: Mesh           # the game's shadow polygon (the soft shadow's mask; its plane)
var _shadow_key := ""            # its file's MD5 (the shared soft masks' key)
var _shadow_view := 1.0          # the projected mask camera's view size (model units)
var _shadow_reach := 1.0         # the projected mask camera's distance from the car's centre
var _projected := false          # the projected shadow drawn (else the soft one)
var _soft: Dictionary = {}       # the shared soft mask: vp, c (map_c), u, v (_shared_soft)
var _soft_set := false           # the soft mask's texture and mapping on the quad
var _shadow_picked := false      # pick_shadows has ranked this car
var _body_names: Array = []      # the body's surfaces (the projected shadow's mask)
## OPTIONS > Fixes (not in the game; read when a car is built, back_depth at once: apply_sides): the front faces
## winning over the back ones where both sides are drawn (double_sided: ps1_car_two.gdshader; the course's too,
## Race._sided)
static var back_depth := true
## The decals on the street cars' decal squares (car_X_decal.bin, palette 0x1018: in the game the player's decal of
## the Garage, a blank one all transparent): entry -> a sample decal (data/cars/decals/decal_NN.png, R4.BIN 0676) per
## slot of the car (sticker_slots), -1 none, or a player's own ("file:<name>", StickerList); Settings keeps them
## (cars/stickers). Not in the game: one decal per slot,
## the game's one for all of them.
static var stickers := {}
const DECAL_DIR := "res://data/cars/decals/"
const DECALS := 24
var _entry := ""
var _car_json := {}
var _disc_xs := {}                       # _discs
## The cars' geometry made ready (its parts read, the wheels' order and biases set: _order_wheels, _wheel_mesh), per
## car entry and wheel detail: {parts: {part: [[surface arrays, format]...], names]}, wheel_bias, disc_xs}. The next
## car of that entry (the rivals of one model, the next race, the menus' previews) builds its meshes from them, about
## 20 ms less a car. Not the shadow (cheap, its mesh replaced by some styles). GEOMETRY_KEEP entries at most.
static var _geometry := {}
const GEOMETRY_KEEP := 32
var _decal: Node3D                        # the decal slots' meshes (_build_stickers)
var _sticker_slots: Array = []           # [{"name", "mi", "mat"}], the car's decal slots
## The treads' texture (not in the game: their quads a flat dark grey or a strip of the page): a worn road tyre's,
## TREAD_TILE (a row per texel across the tread, from one edge to the other; a character per texel round it, the
## tile over and over: TREAD_INK its colours) with a little wear (TREAD_WEAR: each texel lighter or darker by up to
## that much, the same on every car); a turn of the wheel is TREAD_TURN columns (_tread_uvs, a multiple of the
## tile's width), 16 texels across, as low as the game's textures.
const TREAD_TILE := [
	"::::::::",
	"::::::;#",
	"......;#",
	"......;#",
	"########",
	"........",
	"..-.....",
	"...-....",
	"....-...",
	".....-..",
	"........",
	"########",
	"..;#....",
	"..;#....",
	"..;#::::",
	"::::::::",
]
## ':' the worn shoulders, '.' the rubber, ';' a block's worn edge, '-' a sipe, '#' a groove (shallow: worn)
const TREAD_INK := {":": 0x3c3b3a, ".": 0x313133, ";": 0x38383a, "-": 0x29292b, "#": 0x222224}
const TREAD_WEAR := 0.06
const TREAD_TURN := 128
static var _tread_page: ImageTexture
const HOOD_SLICES := 20                  # the hood view's spot (_hood_spot): the body's profile in that many slices
const HOOD_RISE := 0.05                  # ... the windscreen's foot: a slice that much of the height higher
const HOOD_CLEAR := 0.34                 # ... the camera that much above the body where it is
const HOOD_BACK := 3.0                   # ... that many slices behind the windscreen's foot
const HOOD_PITCH := -3.0                 # ... looking that many degrees down (the hood in sight)
var _surface_roles := {}                 # a wheel part's MeshInstance3D -> its surfaces' names
var _wheel_bias := {}                     # a wheel part -> its bias (_order_wheels)
var _hood_at := Vector3.INF              # the hood view's spot on the body (mesh units), found once
var _side_mats: Array[ShaderMaterial] = []   # the body's materials (one_sided unless double_sided)
## The game's levels of detail of a car (FUN_8002dc00, build_lods / set_lod; races only): 0 every part; 1 the
## simplified body (section 1, its wheels in it, not turning: car_X_lod1.bin) and the shadow; 2 a few boxes (section
## 2, _lod2.bin), no shadow; 3 nothing but the lights. `lods`: level 1 and 2's meshes (absent: the full car kept).
var lods := {}
var lod := 0
var _shown := true        # place's: the car drawn at all (not its `hidden`)
## OPTIONS > Video, "Car detail distance" (Settings video/car_lod): the race
## view's three levels at LOD_PRESETS[v] metres (the replay's and VS BATTLE's thresholds by the same multiples of the
## game's: 13 m / 64 m / 174 m in a race, made for 320 x 240). `lod_scale` multiplies them all when `lod_levels` is
## empty (tests/render_cost.gd --carlod).
static var lod_scale := 1.0
static var lod_levels := PackedFloat32Array()
## (150: "High", kept as its key in the settings since its distances were 150 / 300 / 600)
const LOD_PRESETS := {75: [75.0, 150.0, 300.0], 100: [100.0, 200.0, 400.0], 150: [125.0, 250.0, 500.0]}
const LOD_NAMES := {75: "low", 100: "normal", 150: "high"}
const LOD_DEFAULT := 100
## OPTIONS > Video "Projected shadows (max)" (Settings video/projected_max): the cars with the projected shadow at most.
const PROJECTED_DEFAULT := 6


## The car detail setting: LOD_PRESETS' keys; any other value (the old 0 "always full detail", x1..x8) the default.
static func set_lod_setting(v: int) -> void:
	lod_levels = PackedFloat32Array()
	lod_scale = 1.0
	var m: Array = LOD_PRESETS.get(v, LOD_PRESETS[LOD_DEFAULT])
	for k in 3:
		lod_levels.append(float(m[k]) / (float(LOD_RACE[k]) * R4.UNIT))


## The setting as the benchmark's report writes it.
static func lod_text() -> String:
	if lod_scale <= 0.0:
		return "full"
	for k: int in LOD_PRESETS:
		if lod_levels.size() == 3 and is_equal_approx(lod_levels[0], float(LOD_PRESETS[k][0]) / (float(LOD_RACE[0]) * R4.UNIT)):
			return LOD_NAMES[k]
	return "x%d" % int(lod_scale)


static func _lod_mult(k: int) -> float:
	return lod_levels[k] if lod_levels.size() == 3 else lod_scale
## FUN_8002dc00's thresholds (0x8009f228, geometry units of |x| + |z| in the camera's frame, from the car's reference
## point), by the draw call's mode: the race view's rivals (0), the replay's every car (2), the VS BATTLE's (3)
const LOD_RACE := [672, 3200, 8704]
const LOD_REPLAY := [4096, 8192, 8704]
const LOD_VS := [320, 3200, 8704]
static var force_lod := -1   # debug (tests/lod_view.gd): every car at this level, -1 by distance
const LOD_HOLD := 0.04    # a level kept until the distance is that much past its threshold (not in the game: no flicker)
static var _car_shader: Shader
static var _car_shader_two: Shader   # the same, both sides kept: the back faces a hair behind (double_sided)
static var _wheel_shader: Shader   # the same, stencil 2: the reflection pass leaves the wheels out
const FAN_LIFT := 3      # render units the VULCANO's roof fan is raised (see place)
const SCALE := (Vector3.ONE * R4.UNIT * 0.25).x   # the parts' scale (render units / 4 to metres), as a float32


func build(car_json: Dictionary, entry: String, root: Node, course_json: Dictionary) -> void:
	lighting = CarLighting.from_course(course_json)
	var dir := "res://data/cars/car_%s/" % entry
	_paint = car_json.get("paint", {})
	_dir = dir
	_entry = entry
	_car_json = car_json
	var geo_key := "%s:%d" % [entry, wheels_detail]
	var geo: Dictionary = _geometry.get(geo_key, {})
	var keep := {} if not geo.is_empty() else {"parts": {}}
	if not geo.is_empty():
		_wheel_bias = (geo["wheel_bias"] as Dictionary).duplicate()
		_disc_xs = (geo["disc_xs"] as Dictionary).duplicate()
	for part in ["body", "shadow", "rear_wheels", "rear_hubs", "front_left", "front_left_hub", "front_right",
			"front_right_hub"]:
		var wheel: bool = part != "body" and part != "shadow"
		var res: Array = []
		if not geo.is_empty() and part != "shadow":
			if (geo["parts"] as Dictionary).has(part):
				res = _from_geometry(geo["parts"][part])
		else:
			res = _wheel_mesh(part) if wheel else []
			if not wheel:
				var f := _part_file(dir, entry, part)
				if f != "":
					res = R4Mesh.load_mesh(f, true)
			if not res.is_empty() and part == "body":
				_order_wheels(res[0], res[1])
			if not res.is_empty() and part != "shadow":
				keep["parts"][part] = _geometry_of(res[0], res[1])
		if res.is_empty():
			continue
		if part == "body":
			_body_names = res[1]
		var mi := MeshInstance3D.new()
		mi.mesh = res[0]
		if part == "shadow":
			var sm := ShaderMaterial.new()
			sm.shader = preload("res://shaders/ps1_car_shadow.gdshader")
			if shadow_style != SHADOW_GAME:
				_shadow_poly = mi.mesh
				_shadow_res = shadow_res_rivals if rival else shadow_res
				_shadow_key = FileAccess.get_md5(_part_file(dir, entry, part))
				mi.mesh = _shadow_quad(mi.mesh)
				sm.shader = preload("res://shaders/ps1_car_shadow_map.gdshader")
			for i in mi.mesh.get_surface_count():
				mi.mesh.surface_set_material(i, sm)
				_layer_add("Shadow", mi, i)
		else:
			_car_materials(mi, res[1], dir + "car_%s_tex/" % entry, true, wheel)
			_lit.append(mi)
			if wheel:
				_surface_roles[mi] = res[1]
			for i in res[1].size():
				var nm: String = res[1][i]
				# the role first: on the three-wheelers a tread is in a hub part (tools/godot_export.py)
				var layer: String = WHEEL_ROLES.get(nm.get_slice("@", 1), "Body")
				if layer != "Body":
					pass
				elif part.ends_with("hub") or part.ends_with("hubs"):
					layer = "Discs and calipers"
				elif part != "body":
					layer = "Wheels (other faces)"
				elif nm.begins_with("env"):
					layer = "Reflections"
				_layer_add(layer, mi, i)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		parts[part] = mi
		if part in WHEEL_PARTS:
			_wheel_mis[mi] = true
		if part == "body" and AssetPath.exists(dir + "car_%s_decal.bin" % entry):
			# a street car's decal squares, on the body: its stickers
			_build_stickers(R4Mesh.load_mesh(dir + "car_%s_decal.bin" % entry, true), dir + "car_%s_tex/" % entry, mi)
	if geo.is_empty():
		keep["wheel_bias"] = _wheel_bias.duplicate()
		keep["disc_xs"] = _disc_xs.duplicate()
		if _geometry.size() >= GEOMETRY_KEEP:
			_geometry.clear()
		_geometry[geo_key] = keep
	_json = car_json
	_root = root
	if shadow_style == SHADOW_PROJECTED and parts.has("shadow") and parts.has("body"):
		_build_shadow_map(dir + "car_%s_tex/" % entry, root)   # (the soft one: _shared_soft, at its first need)
	if parts.has("body"):
		lights.build(car_json, dir, parts["body"], root)
	apply_tex_model()


## A part's geometry as kept in _geometry: its surfaces' arrays and formats, its surfaces' names.
static func _geometry_of(m: ArrayMesh, names: Array) -> Array:
	var surfaces := []
	for i in m.get_surface_count():
		surfaces.append([m.surface_get_arrays(i), Race._custom_format(m.surface_get_format(i))])
	return [surfaces, names.duplicate()]


## A part's mesh made again from _geometry (no material yet): [ArrayMesh, names], as R4Mesh.load_mesh.
static func _from_geometry(g: Array) -> Array:
	var m := ArrayMesh.new()
	for sf: Array in g[0]:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sf[0], [], {}, sf[1])
	return [m, (g[1] as Array).duplicate()]


## The car model of a car entry (its mesh, shared by its teams, colours and street version): the entry whose body
## file is kept (AssetPath, data/dedup.json), e.g. "0074" for every DECISION. The key of the settings made per model
## (tex_models/<model>, hood_models/<model>).
static func model_of(entry: String) -> String:
	var f := AssetPath.of("res://data/cars/car_%s/car_%s_body.bin" % [entry, entry]).get_file()
	return f.get_slice("_", 1) if f.begins_with("car_") else entry


## Each car model's textures shifts, % of a texel: [body across, up / down, lights across, up / down] (not in the
## game: the picture moved to sit on its polygons, game_texel.gdshaderinc), found by eye in the DEBUG preview for
## every model (CarPicker: a player's own values, Settings tex_models/<model>, take their place); 0348 is the CAVALIERE's
## painted / street version (0028's paint_entry: one face's UVs a texel apart, so a model of its own). A model not
## listed: TEX_SHIFT_DEFAULT, the shaders' (TEX_UV_BODY).
const TEX_SHIFTS := {
	"0018": [100, 100, 100, 25], "0020": [100, 0, 100, 0], "0021": [100, 0, 100, 0], "0022": [100, 50, 100, 50], "0027": [100, 0, 100, 0],
	"0028": [100, 100, 0, 50], "0029": [100, 50, 100, 50], "0034": [100, 100, 25, 25], "0035": [100, 0, 100, 0], "0036": [100, 0, 50, 0],
	"0037": [100, 0, 100, 0], "0038": [50, 0, 50, 0], "0040": [75, 50, 75, 75], "0041": [100, 0, 100, 0], "0042": [75, 50, 50, 25],
	"0047": [100, 0, 100, 0], "0048": [100, 0, 75, 0], "0049": [100, 0, 50, 50], "0054": [50, 0, 75, 25], "0055": [100, 0, 100, 0],
	"0056": [50, 50, 50, 50], "0057": [100, 0, 100, 0], "0058": [100, 100, 100, 100], "0060": [100, 0, 100, 0], "0061": [100, 0, 50, 50],
	"0062": [100, 0, 100, 0], "0067": [100, 100, 75, 75], "0068": [100, 100, 100, 0], "0069": [95, 50, 50, 95], "0074": [75, 25, 75, 0],
	"0075": [100, 100, 100, 100], "0076": [100, 0, 100, 0], "0077": [50, 50, 50, 0], "0078": [100, 0, 100, 0], "0080": [100, 50, 50, 0],
	"0081": [100, 100, 100, 100], "0082": [100, 100, 100, 100], "0087": [100, 50, 100, 50], "0088": [50, 0, 0, 0], "0089": [100, 50, 100, 50],
	"0094": [100, 100, 100, 100], "0095": [100, 0, 50, 50], "0096": [100, 100, 100, 100], "0097": [100, 50, 100, 50], "0348": [100, 100, 0, 50], "0517": [100, 0, 100, 0],
}
const TEX_SHIFT_DEFAULT := [100, 50, 100, 50]


## The textures shifts of a car model (model_of): the player's own (Settings tex_models/<model>, set in the DEBUG
## preview), else TEX_SHIFTS's.
static func tex_shift(model: String) -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	var st: Node = tree.root.get_node_or_null(^"Settings") if tree else null   # (relative: before the tree runs)
	var v: Variant = st.get_value("tex_models/" + model) if st else null
	if v is Array and (v as Array).size() == 4:
		return v
	return TEX_SHIFTS.get(model, TEX_SHIFT_DEFAULT)


## The car's model's textures shifts (tex_shift) on every part with the car shaders (tex_shift) and on its lights.
func apply_tex_model() -> void:
	if _entry == "":
		return
	var v := tex_shift(model_of(_entry))
	var body := Vector2(float(v[0]), float(v[1])) / 100.0
	var lit := Vector2(float(v[2]), float(v[3])) / 100.0
	for gi in _lit:
		if is_instance_valid(gi):
			gi.set_instance_shader_parameter(&"tex_shift", body)
	for l: CarLights in [lights] + light_sets:
		l.set_tex_shift(lit)


## A car with nothing to draw (the demonstration's player car, never shown: Race._build_car): its lighting only, no
## parts, no lights.
func build_bare(course_json: Dictionary) -> void:
	lighting = CarLighting.from_course(course_json)


## The simplified bodies (tools/godot_export.py LOD_PARTS) for set_lod, after build; with the body's materials, lit
## like it, on its render layer, hidden until their level.
func build_lods() -> void:
	if _root == null or not parts.has("body"):
		return
	for k in [1, 2]:
		var f := _dir + "car_%s_lod%d.bin" % [_entry, k]
		if not AssetPath.exists(f):
			continue
		var res := R4Mesh.load_mesh(f, true)
		var mi := MeshInstance3D.new()
		mi.mesh = res[0]
		mi.name = "Lod%d" % k
		_car_materials(mi, res[1], _dir + "car_%s_tex/" % _entry, true, false)
		_lit.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = (parts["body"] as VisualInstance3D).layers
		mi.visible = false
		_root.add_child(mi)
		lods[k] = mi
	if _env_psx or _env_off:
		set_env_style(_env_psx, _env_page)
	if _paint_c >= 0:
		set_paint(_paint_c)
	apply_tex_model()


## The level of detail for `d`, the car's |x| + |z| in the camera's frame (geometry units), on `thresholds` (LOD_RACE,
## ...) times lod_scale; 0 when lod_scale is 0 or the car has no simplified bodies. The current level is kept until
## LOD_HOLD past its threshold.
func lod_for(d: float, thresholds: Array) -> int:
	if force_lod >= 0 and not lods.is_empty():
		return force_lod
	if lod_scale <= 0.0 or lods.is_empty():
		return 0
	var now := lod
	var k := 0
	while k < 3 and d >= float(thresholds[k]) * _lod_mult(k):
		k += 1
	if k != now:
		# the threshold just crossed: within LOD_HOLD of it, the level stays
		var j := now if k > now else now - 1
		var edge := float(thresholds[j]) * _lod_mult(j)
		if edge > 0.0 and absf(d - edge) < edge * LOD_HOLD:
			return now
	return k


## Shows level `level` (set_lod / place; the lights are the caller's, every level has them).
func set_lod(level: int) -> void:
	if lods.is_empty():
		level = 0
	lod = clampi(level, 0, 3)
	if lod == 0 and _partial and _last_c:
		# back to the whole car: its wheels placed and lit now, where they are (no gliding from their old place)
		_partial = false
		_place_wheels(_last_c)
		set_lighting(lighting.light_rows(chassis_m), lighting.colour_matrix(), lighting.back_colour())
		for w: String in WHEEL_PARTS:
			if parts.has(w):
				(parts[w] as Node3D).reset_physics_interpolation()
	_show_parts(_shown)


## The parts and the simplified bodies shown for the level (`shown`: the car drawn at all, place's `hidden`).
func _show_parts(shown: bool) -> void:
	for nm: String in parts:
		(parts[nm] as Node3D).visible = shown and (lod == 0 or lod == 1 and nm.begins_with("shadow"))
	for k: int in lods:
		(lods[k] as Node3D).visible = shown and lod == k
	if _proj_vp:
		# (the projected shadow's mask: drawn while its shadow is, once each time what it shows moved: _update_shadow,
		# at most once a tick, not every frame)
		if not (shown and lod <= 1 and _projected):
			if _proj_vp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
				_proj_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_mask_dirty = true
		elif _mask_dirty:
			_proj_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			_mask_dirty = false
	if _decal:
		_decal.visible = lod == 0


## The hub sections and their turning wheel's (CarView.build).
const HUB_OF := {"rear_hubs": "rear_wheels", "front_left_hub": "front_left", "front_right_hub": "front_right"}
const BRAKE_DISC := "clut_371b"         # the brake disc and calliper sprite of every car that has one (0x371b)
const GAP_OVER := 1.7                   # a tread's gap to close: this many of its usual pieces (_close_tyre_gaps)
const TWO_WHEELS := 30.0                # a part's tread farther than this from the middle: a wheel each side
## The cars closed on the inner side by a STARLIGHT's rims (_starlight_inner_rims): name -> [that team's STARLIGHT's entry,
## from this car's; the parts]
const INNER_RIMS := {
	"DESTROYER": [-7, ["front_left", "front_right", "rear_wheels"]],
	"CATARACT": [14, ["rear_wheels"]],
}
const PLATE_MATERIALS := ["flat_020202", "flat_0c0c0c", BRAKE_DISC]   # (_order_wheels)
const BODY_OVER := 2                    # biases the wheel is behind the body's panels round it (6 cm at 3 m)
const DISC_BEHIND := 1                  # the brake disc behind its wheel
const PLATE_BEHIND := 12                # the plate behind its wheel: all the wheel's width (36 cm at 3 m)
const PANEL_SIDE := 20.0                # most a panel round the wheel is from its outer side
const PLATE_FLAT := 24.0                # most a plate spans in x (mesh units; FATALITA's front ones: 16)
const PANEL_FLAT := 14.0                # most a panel round the wheel does
const PLATE_SIDE := 80.0                # most it is from the wheel's outer side
const PLATE_REACH := 1.25               # it reaches within this many wheel radii


## A part's file (its Medium or Low version for a wheel or a hub, when chosen), "" none.
func _part_file(dir: String, entry: String, part: String) -> String:
	var f := dir + "car_%s_%s.bin" % [entry, part]
	if wheels_detail > 0 and part != "body" and part != "shadow":
		var fewer := dir + "car_%s_%s_%s.bin" % [entry, part, "med" if wheels_detail == 1 else "low"]
		if AssetPath.exists(fewer):
			return fewer
	return f if AssetPath.exists(f) else ""


## A wheel or hub part's mesh and surface names ([] none): _wheel_part, the hubs their brake disc alone (the copies
## of a rim, the black plates, the pieces of tyre out).
func _wheel_mesh(part: String) -> Array:
	var f := _part_file(_dir, _entry, part)
	if f == "":
		return []
	var res := R4Mesh.load_mesh(f, true)
	if HUB_OF.has(part):
		res[1] = _keep(res[0], res[1], func(nm: String): return nm == BRAKE_DISC)
		if _wheel_bias.has(HUB_OF[part]) and res[0].get_surface_count() > 0:
			_set_bias(res[0], _wheel_bias[HUB_OF[part]] + DISC_BEHIND)
	else:
		_wheel_part(res[0], res[1], part, _car_json, _part_file(_dir, _entry, HUB_OF.find_key(part)),
				_discs().get(part, PackedFloat32Array()))
		_set_bias(res[0], _wheel_bias.get(part, _tyre_of(res[0], res[1])))
	return res


## The brake discs' x of each turning wheel part (the hubs' only sprites: the sides they are on), read once.
func _discs() -> Dictionary:
	if _disc_xs.is_empty():
		for hub: String in HUB_OF:
			var xs := PackedFloat32Array()
			var hf := _part_file(_dir, _entry, hub)
			if hf != "":
				var hres := R4Mesh.load_mesh(hf, true)
				for i in hres[1].size():
					if (hres[1][i] as String) == BRAKE_DISC:
						for p: Vector3 in (hres[0] as ArrayMesh).surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
							xs.append(p.x)
			_disc_xs[HUB_OF[hub]] = xs
	return _disc_xs


## The order inside a car at its wheels (not in the game, every car): the body (its arch's transparent texels show what
## is behind), the whole wheel, the brake disc, the arch's dark plate. The game gets this from its ordering table, but
## its biases only make sense there: as depths, a plate (flat black or the sprite BRAKE_DISC, on the body's side, a little
## slanted on some: FATALITA) stood in front of the wheel behind it, and a wheel in front of the arch's edge. So `m`, the
## body, has its plates pushed behind their wheel (PLATE_BEHIND), and _wheel_bias says the bias of each wheel part: just
## behind the body's panels round it (BODY_OVER), its tyre's if that is further; a wheel with no panel round it (the open
## wheels) its tyre's.
func _order_wheels(m: ArrayMesh, names: Array) -> void:
	var wheels := _plate_wheels()
	if wheels.is_empty():
		return
	var panel := {}                       # a wheel's panels: their highest bias
	for i in names.size():
		var nm: String = names[i]
		if nm.begins_with("env") or nm in PLATE_MATERIALS:
			continue
		var a := m.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for t in range(0, v.size() - 2, 3):
			for w: Array in _wheels_at(v[t], v[t + 1], v[t + 2], wheels, PANEL_SIDE, 1.0, PANEL_FLAT):
				panel[w[0]] = maxi(panel.get(w[0], -128), bias_of(col[t]))
	for w: Array in wheels:
		var tyre := _tyre_bias(w[0])
		_wheel_bias[w[0]] = maxi(panel[w[0]] + BODY_OVER, tyre) if panel.has(w[0]) else tyre
	var surfaces := []
	var changed := false
	for i in names.size():
		var a := m.surface_get_arrays(i)
		var mat := (names[i] as String).trim_prefix("envc_").trim_prefix("env_")
		if mat in PLATE_MATERIALS:
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
			for t in range(0, v.size() - 2, 3):
				var at := _wheels_at(v[t], v[t + 1], v[t + 2], wheels, PLATE_SIDE, PLATE_REACH, PLATE_FLAT)
				if not at.is_empty():
					var b: int = _wheel_bias[at[0][0]] + PLATE_BEHIND
					for k in 3:
						col[t + k].a = float(b & 255) / 255.0
					changed = true
			a[Mesh.ARRAY_COLOR] = col
		surfaces.append(a)
	if changed:
		m.clear_surfaces()
		for a in surfaces:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
					R4Mesh.UV_RECT_FORMAT if a[Mesh.ARRAY_CUSTOM1] != null else 0)


## The wheels as _order_wheels looks round them: [part, y, z, radius, x of the outer side], from the chassis and the rims
## (the front ones as the front left's; not the VULCANO's roof fan).
func _plate_wheels() -> Array:
	var ch: Array = _car_json.get("chassis", [])
	var out := []
	if ch.size() < 3:
		return out
	var fan: bool = ch.size() > 5 and int(ch[5]) == 1
	for w in [["front_left", int(ch[0]) * 4.0, int(ch[2]) * 4.0], ["rear_wheels", 0.0, 0.0]]:
		if fan and w[0] == "rear_wheels":
			continue
		var f := _part_file(_dir, _entry, w[0])
		if f == "":
			continue
		var res := R4Mesh.load_mesh(f, false)
		var radius := 0.0
		var side := 0.0
		for i in (res[1] as Array).size():
			if (res[1][i] as String).get_slice("@", 1) == "rim":
				for p: Vector3 in (res[0] as ArrayMesh).surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					radius = maxf(radius, Vector2(p.y, p.z).length())
					side = maxf(side, absf(p.x))
		if radius > 0.0:
			out.append([w[0], int(ch[1]) * 4.0, w[2], radius, side + w[1]])
	if out.size() > 0 and out[0][0] == "front_left":
		var r: Array = out[0].duplicate()
		r[0] = "front_right"
		out.append(r)
	return out


## The furthest bias of a wheel part's tyre.
func _tyre_bias(part: String) -> int:
	var res := R4Mesh.load_mesh(_part_file(_dir, _entry, part), false)
	return _tyre_of(res[0], res[1])


## The wheels a face of the body is by: within `flat` in x, within `side` of the wheel's outer side, reaching within `reach` radii.
static func _wheels_at(a: Vector3, b: Vector3, c: Vector3, wheels: Array, side: float, reach: float, flat: float) -> Array:
	var out := []
	if maxf(maxf(a.x, b.x), c.x) - minf(minf(a.x, b.x), c.x) > flat:
		return out
	var ta := Vector2(a.y, a.z)
	var tb := Vector2(b.y, b.z)
	var tc := Vector2(c.y, c.z)
	var x := absf(a.x + b.x + c.x) / 3.0
	for w: Array in wheels:
		if absf(x - w[4]) >= side:
			continue
		var o := Vector2(w[1], w[2])
		if Geometry2D.point_is_inside_triangle(o, ta, tb, tc):
			out.append(w)
			continue
		for e: Array in [[ta, tb], [tb, tc], [tc, ta]]:
			if o.distance_to(Geometry2D.get_closest_point_to_segment(o, e[0], e[1])) < w[3] * reach:
				out.append(w)
				break
	return out


## All of a wheel part's surfaces at the bias `b` (_order_wheels).
static func _set_bias(m: ArrayMesh, b: int) -> void:
	var surfaces := []
	for i in m.get_surface_count():
		var a := m.surface_get_arrays(i)
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for j in col.size():
			col[j].a = float(b & 255) / 255.0
		a[Mesh.ARRAY_COLOR] = col
		surfaces.append(a)
	m.clear_surfaces()
	for a in surfaces:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
				R4Mesh.UV_RECT_FORMAT if a[Mesh.ARRAY_CUSTOM1] != null else 0)


## The decal slots (tools/godot_export.py conform_decal: one surface a slot, '<material>@slotN', its squares laid on
## the body), each its own mesh and material (the decal its page: the squares' UVs are 0..63 of the page, the decal's
## top left 64 x 64), named after where it faces (the car's forward is -z, its right +x).
func _build_stickers(res: Array, tex_dir: String, body: MeshInstance3D) -> void:
	var src: ArrayMesh = res[0]
	_decal = Node3D.new()
	_decal.name = "Stickers"
	body.add_child(_decal)
	var names: Array = res[1]
	for s in src.get_surface_count():
		if not (names[s] as String).begins_with("clut_"):
			continue
		var a := src.surface_get_arrays(s)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
				R4Mesh.UV_RECT_FORMAT if a[Mesh.ARRAY_CUSTOM1] != null else 0)
		var smi := MeshInstance3D.new()
		smi.mesh = m
		_car_materials(smi, [(names[s] as String).get_slice("@", 0)], tex_dir, true)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visible = false
		_lit.append(smi)
		_decal.add_child(smi)
		var refl: Array = []
		_sticker_slots.append({"mi": smi, "mat": smi.mesh.surface_get_material(0), "refl": refl})
		var at := Vector3.ZERO
		var n := Vector3.ZERO
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for p in v:
			at += p
		at /= maxf(v.size(), 1)
		if a[Mesh.ARRAY_NORMAL] != null:
			for q in a[Mesh.ARRAY_NORMAL]:
				n += q
		_sticker_slots[-1]["name"] = _slot_name(n, at)
		if not (names[s] as String).ends_with(":env"):
			continue
		# on paintwork, the body's reflections over the sticker's opaque texels (not in the game: its decal, drawn
		# after the body quad's reflection pass, covers it): the same pieces (the body's normals, conform_decal) as an
		# 'env_' surface cut to the sticker's texels (`cut`, set_sticker), shown with it; through its transparent
		# texels the body's own pass shows
		var em := ArrayMesh.new()
		em.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
				R4Mesh.UV_RECT_FORMAT if a[Mesh.ARRAY_CUSTOM1] != null else 0)
		var emi := MeshInstance3D.new()
		emi.name = "Reflection"
		emi.mesh = em
		_car_materials(emi, ["env_" + (names[s] as String).get_slice("@", 0)], tex_dir, true)
		emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lit.append(emi)
		smi.add_child(emi)
		var es: Array = _env_slots[-1]
		refl.append_array([es[2], es[3]])
		for rm: ShaderMaterial in refl:
			rm.set_shader_parameter("cut", true)
	# the same names apart (LEFT 1, LEFT 2)
	var seen := {}
	for sl: Dictionary in _sticker_slots:
		seen[sl["name"]] = int(seen.get(sl["name"], 0)) + 1
	var k := {}
	for sl: Dictionary in _sticker_slots:
		if int(seen[sl["name"]]) > 1:
			k[sl["name"]] = int(k.get(sl["name"], 0)) + 1
			sl["name"] = "%s %d" % [sl["name"], k[sl["name"]]]
	var chosen: Array = stickers.get(_entry, [])
	for i in _sticker_slots.size():
		set_sticker(i, chosen[i] if i < chosen.size() else -1)


static func _slot_name(n: Vector3, at: Vector3) -> String:
	if n.length() < 1e-4:
		n = at
	var m := n.abs()
	if m.y >= m.x and m.y >= m.z:
		return ("HOOD" if at.z < 0.0 else "ROOF") if n.y > 0.0 else "UNDER"
	if m.x >= m.z:
		return "RIGHT" if n.x > 0.0 else "LEFT"
	return "FRONT" if n.z < 0.0 else "REAR"


## The car's decal slots' names (none: no decal square, a team livery).
func sticker_slots() -> PackedStringArray:
	var out := PackedStringArray()
	for sl: Dictionary in _sticker_slots:
		out.append(sl["name"])
	return out


## Sample decal `id` (0..DECALS - 1) on slot `slot`, a player's own ("file:<name>": its picture over the square,
## ps1_car.gdshaderinc sticker), -1 none (transparent, as the game's blank decal).
func set_sticker(slot: int, id: Variant) -> void:
	if slot < 0 or slot >= _sticker_slots.size():
		return
	var sl: Dictionary = _sticker_slots[slot]
	var mi: MeshInstance3D = sl["mi"]
	var sm := sl["mat"] as ShaderMaterial
	var own: Texture2D = StickerList.texture(id) if StickerList.is_file(id) else null
	mi.visible = own != null or (id is int or id is float) and int(id) >= 0 and int(id) < DECALS
	for m: ShaderMaterial in [sm] + sl["refl"]:
		m.set_shader_parameter("sticker_on", own != null)
		if own:
			m.set_shader_parameter("sticker", own)
		elif mi.visible:
			m.set_shader_parameter("page" if m == sm else "body_page", decal_texture(int(id)))


static func decal_texture(id: int) -> Texture2D:
	return AssetPath.res(DECAL_DIR + "decal_%02d.png" % id)


## A turning wheel part as one wheel (not in the game, every car): its outer rim, its bevels, its tread, its inner
## rim, round (tools/godot_export.py round_tyres: 32 pieces a turn, 16 for Medium):
## - its tread (and bevels) in its hub section (the three-wheelers': TERRAZI WILDBOARD's rear, PAC-MAN's front)
##   brought into it (not the VULCANO's roof fan);
## - the treads textured (_tread_uvs, TREAD_TILE);
## - the rims: the outer one (front left +x, front right -x, the rear ones the farthest from the middle) keeps its
##   transparent texels, the brake disc behind seen through them, when its wheel has one on that side (`discs`: the
##   discs' x); every other rim is solid (its holes black: '<material>@rim_solid', ps1_car.gdshaderinc `solid`).
## The whole wheel then takes one bias (_wheel_mesh): the data's put an inner rim up to 4 steps behind the tread
## (STARLIGHT's rear), which here moved it 12 cm back, the inside of the tyre showing over it.
func _wheel_part(m: ArrayMesh, names: Array, part: String, car_json: Dictionary, hub_file: String,
		discs: PackedFloat32Array) -> void:
	var chassis: Array = car_json.get("chassis", [])
	var fan: bool = part == "rear_wheels" and chassis.size() > 5 and int(chassis[5]) == 1   # (VULCANO: a fan)
	if not names.any(func(nm: String): return nm.ends_with("@tread")) and not fan and hub_file != "":
		var hres := R4Mesh.load_mesh(hub_file, true)
		for i in hres[1].size():
			if (hres[1][i] as String).get_slice("@", 1) in ["tread", "bevel"]:
				var a := (hres[0] as ArrayMesh).surface_get_arrays(i)
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
						R4Mesh.UV_RECT_FORMAT if a[Mesh.ARRAY_CUSTOM1] != null else 0)
				names.append(hres[1][i])
	_close_tyre_gaps(m, names)
	var inner: Array = INNER_RIMS.get(car_json.get("name", ""), [])
	if not inner.is_empty() and part in inner[1]:
		_starlight_inner_rims(m, names, part, inner[0])
	_tread_uvs(m, names)
	# the rims' planes: the outer one of each side (+x, -x)
	var outer := {1.0: 0.0, -1.0: 0.0}
	for i in names.size():
		if (names[i] as String).ends_with("@rim"):
			for p: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				if p.x != 0.0:
					outer[signf(p.x)] = maxf(outer[signf(p.x)], absf(p.x))
	var disc_on := {1.0: false, -1.0: false}
	for x in discs:
		if x != 0.0:
			disc_on[signf(x)] = true
	var see_through := func(x: float) -> bool:
		var side := signf(x)
		if part == "front_left" and side < 0.0 or part == "front_right" and side > 0.0:
			return false            # (a front wheel's inner side)
		return side != 0.0 and disc_on[side] and absf(x) >= outer[side] - 0.5
	_split_rims(m, names, see_through)


## The furthest bias of a wheel part's tyre in its mesh, of its rims without a tyre.
static func _tyre_of(m: ArrayMesh, names: Array) -> int:
	var tyre := -128
	var rim := -128
	for i in names.size():
		var role: String = (names[i] as String).get_slice("@", 1)
		for c: Color in m.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
			if role in ["tread", "bevel"]:
				tyre = maxi(tyre, bias_of(c))
			else:
				rim = maxi(rim, bias_of(c))
	return tyre if tyre != -128 else rim


## A vertex colour's bias, the PS1 ordering table's (signed byte in alpha, R4Mesh; the lower, the nearer).
static func bias_of(c: Color) -> int:
	var b := int(c.a * 255.0 + 0.5)
	return b - 256 if b > 127 else b


## The surfaces of a wheel part that are rims.
func rim_surfaces(mi: MeshInstance3D) -> Array[int]:
	var out: Array[int] = []
	for i in _surface_roles.get(mi, []).size():
		if (_surface_roles[mi][i] as String).get_slice("@", 1) in ["rim", "rim_solid"]:
			out.append(i)
	return out


## The wheels with a part of their turn missing (CATARACT's rear: 120 degrees of tread and rim, PAC-MAN's: the side the
## body hid in the game): the piece just before the gap copied round it, its rim's UVs from the rim's own mapping
## (surfaces added). A part with a wheel each side, each by itself (`side`, 0: one wheel).
static func _close_tyre_gaps(m: ArrayMesh, names: Array) -> void:
	var nearest := INF
	var count := names.size()
	for i in count:
		if (names[i] as String).get_slice("@", 1) == "tread":
			for p: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				nearest = minf(nearest, absf(p.x))
	if nearest == INF:
		return
	for side: float in ([1.0, -1.0] if nearest > TWO_WHEELS else [0.0]):
		var angles := PackedFloat32Array()
		for i in count:
			if (names[i] as String).get_slice("@", 1) == "tread":
				for p: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					if side == 0.0 or p.x * side > 0.0:
						angles.append(snappedf(atan2(p.z, p.y), 0.001))
		if angles.size() < 8:
			continue
		angles.sort()
		var turn := PackedFloat32Array()
		for a in angles:
			if turn.is_empty() or a - turn[-1] > 0.01:
				turn.append(a)
		if turn[-1] - turn[0] > TAU - 0.01:
			turn.resize(turn.size() - 1)      # (the same point at -PI and PI)
		var gap := 0.0
		var at := 0
		var steps := PackedFloat32Array()
		for k in turn.size():
			var d := fposmod(turn[(k + 1) % turn.size()] - turn[k], TAU)
			steps.append(d)
			if d > gap:
				gap = d
				at = k
		steps.sort()
		var usual := steps[steps.size() / 2]
		if gap < usual * GAP_OVER:
			continue
		var start := turn[at]
		var width := fposmod(start - turn[posmod(at - 1, turn.size())], TAU)
		var pieces := maxi(1, roundi(gap / width))
		for i in count:
			var role: String = (names[i] as String).get_slice("@", 1)
			if not role in ["tread", "bevel", "rim"]:
				continue
			# (a rim's mapping is its plane's, the bevel's too: the rim image carried over it)
			var planar := role in ["rim", "bevel"]
			for s: float in ([1.0, -1.0] if planar and side == 0.0 else [side]):
				var a := _gap_surface(m.surface_get_arrays(i), s, start, width, gap / pieces, pieces, planar)
				if not a.is_empty():
					m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, R4Mesh.UV_RECT_FORMAT)
					names.append(names[i])


## The arrays of the triangles of `a` in the piece ending at `start`, `width` wide, copied `pieces` times after it, each
## `step` wide; a rim's UVs follow its plane's mapping. [] none.
static func _gap_surface(a: Array, side: float, start: float, width: float, step: float, pieces: int, rim: bool) -> Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var map := Transform2D.IDENTITY
	if rim:
		for t in range(0, v.size() - 2, 3):
			if v[t].x * side <= 0.0:
				continue
			var from := Transform2D(Vector2(v[t + 1].y - v[t].y, v[t + 1].z - v[t].z),
					Vector2(v[t + 2].y - v[t].y, v[t + 2].z - v[t].z), Vector2(v[t].y, v[t].z))
			if absf(from.determinant()) > 1.0:
				map = Transform2D(uv[t + 1] - uv[t], uv[t + 2] - uv[t], uv[t]) * from.affine_inverse()
				break
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_c := PackedColorArray()
	for t in range(0, v.size() - 2, 3):
		if side != 0.0 and v[t].x * side <= 0.0:
			continue
		var inside := true
		for k in 3:
			if Vector2(v[t + k].y, v[t + k].z).length() > 1.0:
				var rel := wrapf(atan2(v[t + k].z, v[t + k].y) - start, -PI, PI)
				inside = inside and rel > -width - 0.01 and rel < 0.01
		if not inside:
			continue
		for j in pieces:
			for k in 3:
				var p := v[t + k]
				var r := Vector2(p.y, p.z).length()
				var q := p
				var turn := 0.0
				if r > 1.0:
					var was := atan2(p.z, p.y)
					var rel := wrapf(was - start, -PI, PI)
					var now := start + (j + 1.0 + rel / width) * step
					turn = now - was
					q = Vector3(p.x, r * cos(now), r * sin(now))
				out_v.append(q)
				out_n.append(nor[t + k].rotated(Vector3.RIGHT, turn))
				out_uv.append(map * Vector2(q.y, q.z) if rim else uv[t + k])
				out_c.append(col[t + k])
	if out_v.is_empty():
		return []
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = out_v
	out[Mesh.ARRAY_NORMAL] = out_n
	out[Mesh.ARRAY_TEX_UV] = out_uv
	out[Mesh.ARRAY_COLOR] = out_c
	out[Mesh.ARRAY_CUSTOM1] = R4Mesh.uv_rects_of(out_uv)
	return out


## A car's wheels closed on their inner side (INNER_RIMS; not in the game: they are open there): the inner rims of the
## same team's STARLIGHT (`entries` from this one), to the tyre's size, its own sprite
## ('car_<entry>/<material>@rim_solid').
func _starlight_inner_rims(m: ArrayMesh, names: Array, part: String, entries: int) -> void:
	var entry := "%04d" % (int(_entry) + entries)
	var dir := "res://data/cars/car_%s/" % entry
	var f := _part_file(dir, entry, part)
	if f == "":
		return
	var tyre := 0.0
	var ends := {1.0: 0.0, -1.0: 0.0}     # the tread's end on each side (x), the inner one
	var rear := part == "rear_wheels"
	var seen := {1.0: false, -1.0: false}
	for i in names.size():
		if (names[i] as String).get_slice("@", 1) == "tread":
			for p: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				tyre = maxf(tyre, Vector2(p.y, p.z).length())
				var s := signf(p.x)
				if s == 0.0:
					continue
				var far := absf(p.x)
				ends[s] = far if not seen[s] else (minf(ends[s], far) if rear else maxf(ends[s], far))
				seen[s] = true
	var src := R4Mesh.load_mesh(f, true)
	var outer := {1.0: 0.0, -1.0: 0.0}
	for i in (src[1] as Array).size():
		if (src[1][i] as String).get_slice("@", 1) == "rim":
			for p: Vector3 in (src[0] as ArrayMesh).surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				if p.x != 0.0:
					outer[signf(p.x)] = maxf(outer[signf(p.x)], absf(p.x))
	for i in (src[1] as Array).size():
		if (src[1][i] as String).get_slice("@", 1) != "rim":
			continue
		var a := (src[0] as ArrayMesh).surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var tris: Array[int] = []
		var radius := 0.0
		for t in range(0, v.size() - 2, 3):
			var s := signf(v[t].x)
			var inner: bool = absf(v[t].x) < outer[s] - 0.5 if rear else (part == "front_left") == (s < 0.0)
			if inner and seen.get(s, false):
				tris.append(t)
				for k in 3:
					radius = maxf(radius, Vector2(v[t + k].y, v[t + k].z).length())
		if tris.is_empty():
			continue
		var out := _tris_of(a, tris)
		var q: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
		for j in q.size():
			q[j] = Vector3(signf(q[j].x) * ends[signf(q[j].x)], q[j].y * tyre / radius, q[j].z * tyre / radius)
		out[Mesh.ARRAY_VERTEX] = q
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, R4Mesh.UV_RECT_FORMAT)
		names.append("car_%s/%s@rim_solid" % [entry, (src[1][i] as String).get_slice("@", 0)])


## The rim surfaces cut in two by `see_through(x)` (each triangle by its plane): the ones seen through keep '@rim',
## the others become '@rim_solid'.
static func _split_rims(m: ArrayMesh, names: Array, see_through: Callable) -> void:
	var surfaces := []
	var out_names: Array[String] = []
	var changed := false
	for i in names.size():
		var a := m.surface_get_arrays(i)
		var nm: String = names[i]
		if not nm.ends_with("@rim"):
			surfaces.append(a)
			out_names.append(nm)
			continue
		var keep: Array[int] = []
		var solid: Array[int] = []
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for t in range(0, v.size() - 2, 3):
			(keep if see_through.call(v[t].x) else solid).append(t)
		for pair in [[keep, nm], [solid, nm.get_slice("@", 0) + "@rim_solid"]]:
			var tris: Array[int] = pair[0]
			if tris.is_empty():
				continue
			surfaces.append(_tris_of(a, tris))
			out_names.append(pair[1])
		changed = changed or not solid.is_empty()
	if not changed:
		return
	m.clear_surfaces()
	for a in surfaces:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
				R4Mesh.UV_RECT_FORMAT if a[Mesh.ARRAY_CUSTOM1] != null else 0)
	names.clear()
	names.append_array(out_names)


## The triangles starting at `tris` of the surface arrays `a`.
static func _tris_of(a: Array, tris: Array[int]) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var verts: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for k in Mesh.ARRAY_MAX:
		if a[k] == null or k == Mesh.ARRAY_CUSTOM1 or a[k].size() == 0:
			continue
		var src = a[k]
		var per: int = src.size() / verts   # (the tangents: 4 floats a vertex)
		var dst = src.duplicate()
		dst.resize(tris.size() * 3 * per)
		var n := 0
		for t in tris:
			for j in 3 * per:
				dst[n] = src[t * per + j]
				n += 1
		out[k] = dst
	if a[Mesh.ARRAY_CUSTOM1] != null:
		out[Mesh.ARRAY_CUSTOM1] = R4Mesh.uv_rects_of(out[Mesh.ARRAY_TEX_UV])   # (its texel boxes, by triangle)
	return out


## The surfaces of `m` whose name `keep_fn` keeps; the names left.
static func _keep(m: ArrayMesh, names: Array, keep_fn: Callable) -> Array[String]:
	var keep: Array[String] = []
	var arrays := []
	for i in names.size():
		if not keep_fn.call(names[i]):
			continue
		keep.append(names[i])
		arrays.append(m.surface_get_arrays(i))
	m.clear_surfaces()
	for a in arrays:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {},
				R4Mesh.UV_RECT_FORMAT if a[Mesh.ARRAY_CUSTOM1] != null else 0)
	return keep


## The treads (surfaces '<material>@tread', tools/godot_export.py round_tyres) of a wheel part get the texture's UVs:
## across the tread its rows (the wheel's axle is x; a part with two wheels, the rear ones, has its treads apart in
## x), around it its columns (TREAD_TURN a turn).
static func _tread_uvs(m: ArrayMesh, names: Array) -> void:
	var surfaces := []
	for i in m.get_surface_count():
		surfaces.append(m.surface_get_arrays(i))
	var any := false
	for i in names.size():
		if (names[i] as String).get_slice("@", 1) != "tread":
			continue
		any = true
		var v: PackedVector3Array = surfaces[i][Mesh.ARRAY_VERTEX]
		var xs: Array = []
		for p in v:
			if not xs.has(p.x):
				xs.append(p.x)
		xs.sort()
		# two wheels: their x ranges apart (the largest gap between the ends, when more than half the span)
		var cut := INF
		var gap := 0.0
		for k in range(1, xs.size()):
			if xs[k] - xs[k - 1] > gap:
				gap = xs[k] - xs[k - 1]
				cut = (xs[k] + xs[k - 1]) / 2.0
		if xs.size() < 4 or gap < (xs[-1] - xs[0]) * 0.5:
			cut = INF   # one wheel
		# each wheel's tread from its lowest x to its highest, round its axle (the middle of its points in y, z)
		var ends := [[INF, -INF], [INF, -INF]]
		for x in xs:
			var w := 1 if x >= cut else 0
			ends[w] = [minf(ends[w][0], x), maxf(ends[w][1], x)]
		var mid := [Vector2.ZERO, Vector2.ZERO]
		var count := [0, 0]
		for p in v:
			var w := 1 if p.x >= cut else 0
			mid[w] += Vector2(p.y, p.z)
			count[w] += 1
		for w in 2:
			mid[w] /= maxf(count[w], 1)
		var uv := PackedVector2Array()
		uv.resize(v.size())
		for t0 in range(0, v.size() - 2, 3):
			# round the wheel: a turn TREAD_TURN columns, a triangle across the turn's start kept in one piece
			var turn := []
			for j in range(t0, t0 + 3):
				var c: Vector2 = mid[1 if v[j].x >= cut else 0]
				turn.append(fposmod(atan2(v[j].z - c.y, v[j].y - c.x) / TAU, 1.0))
			for k in range(1, 3):
				if turn[k] - turn[0] > 0.5:
					turn[k] -= 1.0
				elif turn[k] - turn[0] < -0.5:
					turn[k] += 1.0
			if turn.min() < 0.0:
				for k in 3:
					turn[k] += 1.0
			for k in 3:
				var j := t0 + k
				var e: Array = ends[1 if v[j].x >= cut else 0]
				var t := clampf((v[j].x - e[0]) / maxf(e[1] - e[0], 1e-6), 0.0, 1.0)
				uv[j] = Vector2(turn[k] * TREAD_TURN, t * 15.0) / 256.0   # (as a game texture: « Textures shift »)
		surfaces[i][Mesh.ARRAY_TEX_UV] = uv
		if surfaces[i][Mesh.ARRAY_CUSTOM1] != null:
			surfaces[i][Mesh.ARRAY_CUSTOM1] = R4Mesh.uv_rects_of(uv)
	if not any:
		return
	var fmts := []
	for i in m.get_surface_count():
		fmts.append(R4Mesh.UV_RECT_FORMAT if surfaces[i][Mesh.ARRAY_CUSTOM1] != null else 0)
	m.clear_surfaces()
	for i in surfaces.size():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces[i], [], {}, fmts[i])


## The treads' texture (TREAD_ROWS), made once.
static func _tread_texture() -> ImageTexture:
	if _tread_page == null:
		var img := Image.create(256, 16, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		var w := (TREAD_TILE[0] as String).length()
		var wear := PackedFloat32Array()
		for i in TREAD_TURN * 16:
			wear.append(1.0 + rng.randf_range(-TREAD_WEAR, TREAD_WEAR))
		for y in 16:
			var row: String = TREAD_TILE[y]
			for x in 256:
				var c := Color.hex(int(TREAD_INK[row[x % w]]) << 8 | 0xff)
				var f: float = wear[(x % TREAD_TURN) * 16 + y]   # (the same past a turn: no seam)
				img.set_pixel(x, y, Color(c.r * f, c.g * f, c.b * f))
		_tread_page = ImageTexture.create_from_image(img)
	return _tread_page


## The PS1 car shader on every part, lit by the course presets (CarLighting). Surfaces are named clut_XXXX
## (texture page with that palette) or flat_rrggbb (untextured POLY_G4).
func _car_materials(mi: MeshInstance3D, names: Array, tex_dir: String, car_ot: bool, wheel := false) -> void:
	if _car_shader == null:
		_car_shader = load("res://shaders/ps1_car.gdshader")
		_car_shader_two = load("res://shaders/ps1_car_two.gdshader")
		_wheel_shader = load("res://shaders/ps1_car_wheel.gdshader")
	for i in names.size():
		# wheel surfaces carry their role after '@' (tools/godot_export.py round_tyres)
		var nm: String = (names[i] as String).get_slice("@", 0)
		var sm := ShaderMaterial.new()
		if nm.begins_with("env_") or nm.begins_with("envc_"):
			# reflection pass of the paintwork (FUN_80014464), while r4_env: env_ (mask flag 1) over the whole quad,
			# its transparent texels included (headlights), envc_ (flag 3) on its opaque texels only (wheel arches).
			# Modern (cube map) unless set_env_style picks the game's horizon image (PSX), lit like the body
			sm.shader = preload("res://shaders/ps1_car_env.gdshader")
			mi.mesh.surface_set_material(i, sm)
			var psx := ShaderMaterial.new()
			psx.shader = preload("res://shaders/ps1_car_env_psx.gdshader")
			if nm.begins_with("envc_"):
				# mask flag 3: only on the body quad's opaque texels
				var body: Texture2D = AssetPath.res(tex_dir + nm.substr(5) + ".png")
				for m: ShaderMaterial in [sm, psx]:
					m.set_shader_parameter("cut", true)
					m.set_shader_parameter("body_page", body)
			_car_mats.append(psx)
			_env_slots.append([mi.mesh, i, sm, psx])
			continue
		sm.shader = _wheel_shader if wheel else (_car_shader_two if double_sided and back_depth else _car_shader)
		sm.set_shader_parameter("car_ot", car_ot)
		# NCLIP: the game draws only the faces turned to the camera; the wheels both sides (tools/godot_export.py
		# round_tyres puts the tread on the rim image's circle: seen at an angle, the far side showed through)
		sm.set_shader_parameter("one_sided", not wheel and not double_sided)
		if not wheel:
			_side_mats.append(sm)
		if wheel and (names[i] as String).get_slice("@", 1) in ["rim_solid", "bevel"]:
			# (the bevel: the rim image's outer ring carried over it, tools/godot_export.py round_tyres; the
			# transparent texels at the image circle's edge black, the tyre's, rather than holes into the tyre)
			sm.set_shader_parameter("solid", true)
		if wheel and (names[i] as String).get_slice("@", 1) == "tread":
			sm.set_shader_parameter("page", _tread_texture())
			sm.set_shader_parameter("textured", true)
		elif nm.begins_with("flat_"):
			var rgb := nm.substr(5, 6).hex_to_int()
			sm.set_shader_parameter("textured", false)
			sm.set_shader_parameter("base_colour", Vector3(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255) / 255.0)
		elif "/" in nm:
			# another car's sprite (_starlight_inner_rims)
			var car := nm.get_slice("/", 0)
			sm.set_shader_parameter("page", AssetPath.res("res://data/cars/%s/%s_tex/%s.png" % [car, car, nm.get_slice("/", 1)]))
			sm.set_shader_parameter("textured", true)
		else:
			sm.set_shader_parameter("page", AssetPath.res(tex_dir + nm + ".png"))
			sm.set_shader_parameter("textured", true)
			var clut := nm.substr(5, 4).hex_to_int()
			if not _paint.is_empty() and (clut & 3) * 16 == int(_paint["column"]) \
					and clut >> 6 >= int(_paint["rows"][0]) and clut >> 6 < int(_paint["rows"][1]):
				_paint_mats.append([sm, (clut >> 6) - int(_paint["rows"][0])])
		mi.mesh.surface_set_material(i, sm)
		_car_mats.append(sm)


## The faces' sides after a change of double_sided.
func apply_sides() -> void:
	for sm in _side_mats:
		sm.set_shader_parameter("one_sided", not double_sided)
		sm.shader = _car_shader_two if double_sided and back_depth else _car_shader


## Number of paint colours the car can take (16 for a street car, else 0: team liveries, PAC-MAN, extras).
func paint_count() -> int:
	return _paint.get("blocks", []).size()


## Paint colour `c` (0..15, the game's colours 1..16; the export is colour 1): the palettes of rows 216-235 of the
## car's page taken from that block of the paint atlas (0x80012e8c), through the texel indices (ps1_car.gdshaderinc).
func set_paint(c: int) -> void:
	if c < 0 or c >= paint_count():
		return
	_paint_c = c
	if _paint_atlas == null:
		_paint_atlas = AssetPath.res("res://data/cars/paint_atlas.png")
	var idx: Texture2D = AssetPath.res(_dir + "page_idx.png")
	var b: Array = _paint["blocks"][c]
	for pm in _paint_mats:
		var sm: ShaderMaterial = pm[0]
		sm.set_shader_parameter("paletted", true)
		sm.set_shader_parameter("page_idx", idx)
		sm.set_shader_parameter("paint_atlas", _paint_atlas)
		sm.set_shader_parameter("pal_origin", Vector2i(int(b[0]), int(b[1]) + int(pm[1])))


func _layer_add(layer: String, mi: MeshInstance3D, i: int) -> void:
	if not _layers.has(layer):
		_layers[layer] = []
	_layers[layer].append([mi, i])


## Car preview: show or hide one of LAYERS (surfaces get a discarding override material; the lights their nodes).
func show_layer(layer: String, on: bool) -> void:
	if _hidden_mat == null:
		_hidden_mat = ShaderMaterial.new()
		_hidden_mat.shader = Shader.new()
		_hidden_mat.shader.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { discard; }\n"
	if layer == "Lights":
		for n in [lights.lens, lights.brake_mi, lights.tail_mi, lights.halo, lights.overlay] + Array(lights.flares):
			if n:
				(n as Node3D).visible = on
		return
	for slot in _layers.get(layer, []):
		(slot[0] as MeshInstance3D).set_surface_override_material(slot[1], null if on else _hidden_mat)


## Reflection pass style: the modern one (false) or the game's (true: additive horizon image `page`, the course's
## course_NNNN_env.png).
## The modern reflection pass from these cube faces (CarReflections.textures) instead of the global ones: the VS
## BATTLE's second player's car, its own surroundings.
func use_cube(faces: Array[Texture2D]) -> void:
	for slot in _env_slots:
		var sm := slot[2] as ShaderMaterial
		sm.shader = preload("res://shaders/ps1_car_env_local.gdshader")
		for k in faces.size():
			sm.set_shader_parameter("r4_cube%d" % k, faces[k])


## The modern pass's settings on this car (CarPicker: its dark sky shown, not keyed out): shader parameter -> value.
func set_env_params(params: Dictionary) -> void:
	for slot in _env_slots:
		for k: String in params:
			(slot[2] as ShaderMaterial).set_shader_parameter(k, params[k])


## The global cube again (RivalCubes: the car's own cube taken back).
func use_global_cube() -> void:
	for slot in _env_slots:
		(slot[2] as ShaderMaterial).shader = preload("res://shaders/ps1_car_env.gdshader")


## The car's meshes (not its lights) on render layer `layer` (RivalCubes: its own cube leaves it out).
func set_body_layer(layer: int) -> void:
	for p in parts.values() + lods.values():
		(p as VisualInstance3D).layers = layer
	for sl: Dictionary in _sticker_slots:
		_set_layers([sl["mi"]], layer)


## Where the cube of use_cube was rendered from (its parallax: ps1_car_env.gdshaderinc).
func set_cube_centre(c: Vector3) -> void:
	for slot in _env_slots:
		(slot[2] as ShaderMaterial).set_shader_parameter("r4_cube_centre", c)


func set_env_style(psx: bool, page: Texture2D) -> void:
	_env_psx = psx
	_env_page = page
	for slot in _env_slots:
		(slot[3] as ShaderMaterial).set_shader_parameter("page", page)
		(slot[0] as ArrayMesh).surface_set_material(slot[1], slot[3] if psx else (_env_off_material() if _env_off else slot[2]))


## The modern reflection pass left out, or back (RivalCubes: "Rival reflections" Off; the PSX style stays).
func set_env_off(off: bool) -> void:
	if off != _env_off:
		_env_off = off
		set_env_style(_env_psx, _env_page)


static var _off_mat: ShaderMaterial


static func _env_off_material() -> ShaderMaterial:
	if _off_mat == null:
		_off_mat = ShaderMaterial.new()
		_off_mat.shader = preload("res://shaders/ps1_car_env_off.gdshader")
	return _off_mat


## The soft / projected shadow's quad on the plane of the game's polygon `m` (flat, y constant): round its box, as far
## as the projected shadow may reach (0.6 of the car's length more) and SHADOW_MARGIN twice.
static func _shadow_quad(m: Mesh) -> ArrayMesh:
	var bb := m.get_aabb()
	var c := bb.get_center()
	var reach := SHADOW_MARGIN * 2.0 + (maxf(bb.size.x, bb.size.z) * 0.6 if shadow_style == SHADOW_PROJECTED else 0.0)
	var hx := bb.size.x * 0.5 + reach
	var hz := bb.size.z * 0.5 + reach
	var y := bb.position.y
	var verts := PackedVector3Array([Vector3(c.x - hx, y, c.z - hz), Vector3(c.x + hx, y, c.z - hz),
			Vector3(c.x + hx, y, c.z + hz), Vector3(c.x - hx, y, c.z - hz), Vector3(c.x + hx, y, c.z + hz),
			Vector3(c.x - hx, y, c.z + hz)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## A mask viewport: of its own world, `size` texels square, transparent background, an orthographic camera.
static func _mask_viewport(nm: String, size: int) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = nm
	vp.size = Vector2i(size, size)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.positional_shadow_atlas_size = 0   # (no light: no shadow atlas)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vp.add_child(cam)
	cam.current = true
	return vp


## A copy of `mesh` for a mask (ps1_car_shadow_mask.gdshader): its surfaces (`names`, the parts' surface names) as
## drawn, the reflection passes left out, the textured ones' transparent texels too (their pages in `tex_dir`). Its
## own mesh, few surfaces (a draw call each: the body's 36 surfaces were 36 a mask): every triangle that cuts nothing
## out (untextured, the tread, the rims drawn solid, or no transparent texel in its texel rectangle: _rect_opaque)
## in one surface, the others in one surface for each alpha channel of their pages (the cars' pages are one picture
## under several palettes: the same transparent texels; the mask reads only them).
static func _mask_copy(mesh: Mesh, names: Array, tex_dir: String) -> MeshInstance3D:
	var mask_shader: Shader = preload("res://shaders/ps1_car_shadow_mask.gdshader")
	var groups := {"": []}                 # page path ("" opaque) -> [arrays, vertex indices of its triangles]
	for i in mesh.get_surface_count():
		var full: String = names[i] if i < names.size() else ""
		var nm := full.get_slice("@", 0)
		var role := full.get_slice("@", 1)
		var page := ""
		if nm.begins_with("env_") or nm.begins_with("envc_"):
			continue                           # (the reflection pass: casts nothing)
		elif nm == "" or nm.begins_with("flat_") or role in ["tread", "rim_solid", "bevel"]:
			pass
		elif "/" in nm:
			var car := nm.get_slice("/", 0)
			page = "res://data/cars/%s/%s_tex/%s.png" % [car, car, nm.get_slice("/", 1)]
		else:
			page = tex_dir + nm + ".png"
		var a := mesh.surface_get_arrays(i)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			for k in idx.size():
				idx[k] = k
		if page == "" or a[Mesh.ARRAY_CUSTOM1] == null:
			groups[""].append([a, idx])        # (without UV rectangles to read the page by: solid, as before)
			continue
		var rects: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1]
		var solid := PackedInt32Array()
		var cut := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			var b := idx[t] * 4
			var tri := idx.slice(t, t + 3)
			if _rect_opaque(page, Vector4(rects[b], rects[b + 1], rects[b + 2], rects[b + 3] - 512.0)):
				solid.append_array(tri)
			else:
				cut.append_array(tri)
		if not solid.is_empty():
			groups[""].append([a, solid])
		if not cut.is_empty():
			var same := _alpha_page(page)       # (the first page read with the same transparent texels)
			if not groups.has(same):
				groups[same] = []
			groups[same].append([a, cut])
	var m := ArrayMesh.new()
	for page: String in groups:
		var out := _merge_triangles(groups[page], page != "")
		if out.is_empty():
			continue
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, R4Mesh.UV_RECT_FORMAT if page != "" else 0)
		var sm := ShaderMaterial.new()
		sm.shader = mask_shader
		if page != "":
			sm.set_shader_parameter(&"page", AssetPath.res(page))
			sm.set_shader_parameter(&"textured", true)
		m.surface_set_material(m.get_surface_count() - 1, sm)
	var cmi := MeshInstance3D.new()
	cmi.mesh = m
	cmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return cmi


static var _mask_pages := {}               # page path -> its Image (RGBA8), read once (MASK_PAGES at most)
## Pages kept at most (a car reads about 11): emptied past it with their rectangles' answers, else every car looked at in
## the menus kept its pages (2.9 MB a car, 1.8 GB over the 635).
const MASK_PAGES := 64
static var _opaque_rects := {}             # page path -> {Vector4i texel rectangle: no transparent texel in it}
static var _mask_meshes := {}              # "entry part wheels_detail" -> the mask copy's mesh (_build_shadow_map)
const MASK_MESHES := 64                    # meshes kept at most (16 cars' 4 parts; the menus show hundreds of cars)
static var _alpha_pages := {}              # alpha channel's hash -> the first page read with it
static var _alpha_of := {}                 # page path -> that page


## The first page read whose alpha channel is the one of the picture at `path` (its own path if none before it).
static func _alpha_page(path: String) -> String:
	if not _alpha_of.has(path):
		_page_image(path)
		var img: Image = _mask_pages[path]
		var key := path
		if img:
			var al := img.duplicate() as Image
			al.adjust_bcs(0.0, 1.0, 1.0)      # (the colours black, the alpha as it is)
			var h := hash(al.get_data())
			if not _alpha_pages.has(h):
				_alpha_pages[h] = path
			key = _alpha_pages[h]
		_alpha_of[path] = key
	return _alpha_of[path]


## The picture at `path` as an RGBA8 Image (read once; null if none).
static func _page_image(path: String) -> void:
	if _mask_pages.has(path):
		return
	if _mask_pages.size() >= MASK_PAGES:
		_mask_pages.clear()
		_opaque_rects.clear()
	var tex := AssetPath.res(path) as Texture2D
	var img := tex.get_image() if tex else null
	if img:
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
	_mask_pages[path] = img


## Whether the texel rectangle `r` (umin, vmin, umax, vmax: a triangle's, R4Mesh.uv_rects_of) of the picture at
## `path` has no texel the mask would cut out (a texel more each way: the sampling's shift, game_texel.gdshaderinc).
static func _rect_opaque(path: String, r: Vector4) -> bool:
	var lo := Vector2i(clampi(floori(r.x) - 1, 0, 255), clampi(floori(r.y) - 1, 0, 255))
	var hi := Vector2i(clampi(ceili(r.z) + 1, 0, 255), clampi(ceili(r.w) + 1, 0, 255))
	var key := Vector4i(lo.x, lo.y, hi.x, hi.y)
	var known: Dictionary = _opaque_rects.get(path, {})
	if known.has(key):
		return known[key]
	_page_image(path)
	_opaque_rects[path] = known   # (after: emptying the cache empties _opaque_rects too)
	var page: Image = _mask_pages[path]
	var ok := false
	if page:
		var rect := Rect2i(lo, hi - lo + Vector2i.ONE).intersection(Rect2i(Vector2i.ZERO, page.get_size()))
		ok = rect.has_area() and page.get_region(rect).detect_alpha() == Image.ALPHA_NONE
	known[key] = ok
	return ok


## Triangles of surfaces (`list`: [arrays, their vertices' indices, three a triangle]) as one surface: the vertices
## used, with their UVs and UV rectangles if `textured`, and indices; [] if no triangle.
static func _merge_triangles(list: Array, textured: bool) -> Array:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var rects := PackedFloat32Array()
	var idx := PackedInt32Array()
	for e: Array in list:
		var a: Array = e[0]
		var tri: PackedInt32Array = e[1]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if textured else PackedVector2Array()
		var rc: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM1] if textured else PackedFloat32Array()
		var new_at := {}
		for k in tri:
			if not new_at.has(k):
				new_at[k] = verts.size()
				verts.append(v[k])
				if textured:
					uvs.append(uv[k])
					rects.append_array(rc.slice(k * 4, k * 4 + 4))
			idx.append(new_at[k])
	if idx.is_empty():
		return []
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_INDEX] = idx
	if textured:
		out[Mesh.ARRAY_TEX_UV] = uvs
		out[Mesh.ARRAY_CUSTOM1] = rects
	return out


## The projected shadow's mask (build, Car shadows Projected): a viewport (_mask_viewport, _shadow_res at first,
## set_shadow_detail) with copies of the body and the three wheel parts as drawn, their pictures' transparent texels
## left out, seen along the light, rendered again each tick what it shows moved while its shadow is drawn
## (_mark_mask; not every frame: the copies and the camera move only with the ticks), each copy two draw calls
## (_mask_copy). The copies and the camera sit in the
## shadow part's own space (_update_shadow), so the quad reads the mask from its own vertices.
func _build_shadow_map(tex_dir: String, root: Node) -> void:
	_proj_vp = _mask_viewport("ShadowMap", _shadow_res)
	_shadow_cam = _proj_vp.get_node("Camera") as Camera3D
	var box := AABB()
	for nm: String in ["body", "front_left", "front_right", "rear_wheels"]:
		var mi := parts.get(nm) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		# (the copy's mesh made once for each car and part: read back from the GPU and merged, ~50 ms a car)
		var key := "%s %s %d" % [_entry, nm, wheels_detail]
		var cmi: MeshInstance3D
		if _mask_meshes.has(key):
			cmi = MeshInstance3D.new()
			cmi.mesh = _mask_meshes[key]
			cmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		else:
			cmi = _mask_copy(mi.mesh, _body_names if nm == "body" else _surface_roles.get(mi, []), tex_dir)
			if _mask_meshes.size() >= MASK_MESHES:
				_mask_meshes.clear()
			_mask_meshes[key] = cmi.mesh
		_proj_vp.add_child(cmi)
		_shadow_copies.append([cmi, mi])
		box = mi.get_aabb() if box.size == Vector3.ZERO else box.merge(mi.get_aabb())
	_shadow_reach = box.size.length() * 0.5 + SHADOW_MARGIN
	_shadow_view = _shadow_reach * 2.0
	root.add_child(_proj_vp)
	_projected = true
	_shadow_vp = _proj_vp
	_shadow_mat().set_shader_parameter(&"mask", _proj_vp.get_texture())


## The projected shadow's viewport freed now, its copies with it (Race._exit_tree; the soft shadow's masks stay).
func free_shadow_map() -> void:
	if _proj_vp == null:
		return
	if _shadow_vp == _proj_vp:
		_shadow_vp = null
	_proj_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for cp: Array in _shadow_copies:
		(cp[0] as MeshInstance3D).mesh = null
	_shadow_copies.clear()
	if _proj_vp.get_parent():
		_proj_vp.get_parent().remove_child(_proj_vp)
	_proj_vp.free()
	_proj_vp = null
	_shadow_cam = null
	_projected = false


func _shadow_mat() -> ShaderMaterial:
	return (parts["shadow"] as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial


## The soft shadow's mask for this car's polygon, shared by every car of the same one (by its file's MD5, under
## `root`'s meta r4_soft_masks): the polygon seen from above (`up`, the shadow part's own up) in a viewport
## (_mask_viewport) rendered once; its mapping for the quad: {vp, c, u, v}.
func _shared_soft(up: Vector3) -> Dictionary:
	var masks: Dictionary = _root.get_meta(&"r4_soft_masks", {})
	var key := "%s %s %d" % [_shadow_key, up.y > 0.0, _shadow_res]
	var e: Dictionary = masks.get(key, {})
	if not e.is_empty() and is_instance_valid(e["vp"]):
		return e
	var vp := _mask_viewport("SoftShadowMask", _shadow_res)
	# (drawn once: the polygon's own mesh, one material on it; _mask_copy's merge would read it back from the GPU)
	var cmi := MeshInstance3D.new()
	cmi.mesh = _shadow_poly
	cmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/ps1_car_shadow_mask.gdshader")
	cmi.material_override = sm
	vp.add_child(cmi)
	var bb := _shadow_poly.get_aabb()
	var view := maxf(bb.size.x, bb.size.z) + SHADOW_MARGIN * 2.0
	var cam := vp.get_node("Camera") as Camera3D
	var hint := Vector3(0, 0, 1) if absf(up.z) < 0.9 else Vector3(1, 0, 0)
	cam.transform = Transform3D(Basis.looking_at(-up, hint), bb.get_center() + up * view * 2.0)
	cam.size = view
	cam.near = 1.0
	cam.far = view * 4.0
	_root.add_child(vp)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	e = {"vp": vp, "c": Vector4(cam.position.x, cam.position.y, cam.position.z, view), "u": cam.transform.basis.x,
			"v": cam.transform.basis.y}
	masks[key] = e
	_root.set_meta(&"r4_soft_masks", masks)
	return e


## Car shadows Projected (pick_shadows): the projected shadow (its mask always _shadow_res texels square, whatever the
## distance) or the soft one.
func set_shadow_detail(projected: bool) -> void:
	if _proj_vp == null:
		return
	if _proj_vp.size.x != _shadow_res:
		_proj_vp.size = Vector2i(_shadow_res, _shadow_res)
		_mask_dirty = true
	if projected == _projected:
		return
	_projected = projected
	_soft_set = false
	_mask_dirty = true
	if projected:
		_shadow_vp = _proj_vp
		_shadow_mat().set_shader_parameter(&"mask", _proj_vp.get_texture())
	_show_parts(_shown)


## Car shadows Projected (Race / VsRace, after the cars' levels of detail; every SHADOW_PICK_EVERY ticks, or a car not
## ranked yet): the players' cars (`players`) and the rivals (`rivals`) drawn whole (level of detail 0), the nearest
## one of `cams` first (a car already among them nearer by SHADOW_KEEP), projected_count cars at most in all, the
## projected shadow (its mask at its full size); the other rivals the soft shadow.
static func pick_shadows(players: Array, rivals: Array, cams: Array) -> void:
	if shadow_style != SHADOW_PROJECTED:
		return
	var fresh := false
	for v: CarView in players + rivals:
		if v._proj_vp and not v._shadow_picked:
			fresh = true
	if not fresh and Engine.get_physics_frames() % SHADOW_PICK_EVERY != 0:
		return
	var near: Array = []
	for v: CarView in players + rivals:
		if v._proj_vp == null:
			continue
		v._shadow_picked = true
		var d := INF
		var c := v.body_centre()
		if c.is_finite():
			for cam: Camera3D in cams:
				if cam:
					d = minf(d, cam.global_position.distance_to(c))
		if v in players:
			v.set_shadow_detail(true)
		elif v.lod == 0:
			near.append([d - (SHADOW_KEEP if v._projected else 0.0), d, v])
		else:
			v.set_shadow_detail(false)
	near.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
	for k in near.size():
		var v: CarView = near[k][2]
		var on := k < projected_count - players.size()
		v.set_shadow_detail(on)


## The soft and projected shadows' parameters after place: the tyres' contact points on the shadow's plane, the
## fade with the car's height off the road; projected, the mask's camera and copies in the shadow part's space (the
## light, the body and wheels where they are over the plane) and its mapping on the quad; soft, the shared mask and
## its mapping (once).
func _update_shadow(c: CarPhysics) -> void:
	var sh := parts.get("shadow") as MeshInstance3D
	var body := parts.get("body") as MeshInstance3D
	if sh == null or body == null or _shadow_poly == null:
		return
	var sxf := sh.global_transform
	var ground_y := _shadow_poly.get_aabb().position.y
	var g := sxf * Vector3(0.0, ground_y, 0.0)
	var n := sxf.basis.y.normalized()
	if n.y < 0.0:
		n = -n
	# the height: the body's reference over the plane, less its height with the wheels down
	var h := n.dot(body.global_position - g)
	if c.air & 0xf == 0 or _rest_lift == INF:
		_rest_lift = h
	var strength := clampf(1.0 - maxf(h - _rest_lift, 0.0) / SHADOW_FADE_M, SHADOW_MIN, 1.0)
	sh.set_instance_shader_parameter(&"strength", strength)
	var to_sh := sxf.affine_inverse()
	if _tyre_pts.is_empty():
		_tyre_pts = _tyre_points()
	if _tyre_pts.size() == 2:
		var fr: Vector3 = to_sh * ((_tyre_pts[0][0] as Node3D).global_transform * (_tyre_pts[0][1] as Vector3))
		var rr: Vector3 = to_sh * ((_tyre_pts[1][0] as Node3D).global_transform * (_tyre_pts[1][1] as Vector3))
		sh.set_instance_shader_parameter(&"tyres", Vector4(fr.x, fr.z, rr.x, rr.z))
	var to_local := sxf.basis.inverse()
	if not _projected:
		if not _soft_set:
			# (straight down: the shadow part's own up)
			_soft = _shared_soft((to_local * n).normalized())
			_shadow_vp = _soft["vp"]
			_shadow_mat().set_shader_parameter(&"mask", _shadow_vp.get_texture())
			sh.set_instance_shader_parameter(&"map_c", _soft["c"])
			sh.set_instance_shader_parameter(&"map_u", _soft["u"])
			sh.set_instance_shader_parameter(&"map_v", _soft["v"])
			_soft_set = true
		return
	# the light: the brightest of the car lighting's three directions (render space, towards the light; the first of
	# equals: the courses light the cars from ahead and behind alike, their sum straight from above)
	var l := Vector3.ZERO
	var best := 0
	for k in 3:
		var d := Vector3(lighting.dirs[k].x, -lighting.dirs[k].y, -lighting.dirs[k].z)
		var w := lighting.colours[k].x + lighting.colours[k].y + lighting.colours[k].z
		if d.length_squared() > 1.0 and w > best:
			best = w
			l = d.normalized()
	if l.y <= 0.0:
		l = Vector3.UP
	var side := Vector2(l.x, l.z)
	if side.length() > l.y * SHADOW_SLANT:
		side = side.normalized() * l.y * SHADOW_SLANT
	l = Vector3(side.x, l.y, side.y).normalized()
	_sun = l if _sun == Vector3.ZERO else _sun.lerp(l, 0.08).normalized()
	var look := (to_local * _sun).normalized()
	for cp: Array in _shadow_copies:
		(cp[0] as Node3D).transform = to_sh * (cp[1] as Node3D).global_transform
	var centre := to_sh * (body.global_transform * body.get_aabb().get_center())
	# the camera along the light, the mask's mapping from it
	var hint := Vector3(0, 0, 1) if absf(look.z) < 0.9 else Vector3(1, 0, 0)
	_shadow_cam.transform = Transform3D(Basis.looking_at(-look, hint), centre + look * _shadow_reach * 2.0)
	_shadow_cam.size = _shadow_view
	_shadow_cam.near = 1.0
	_shadow_cam.far = _shadow_reach * 4.0
	var cb := _shadow_cam.transform.basis
	_mark_mask()
	sh.set_instance_shader_parameter(&"map_c", Vector4(_shadow_cam.position.x, _shadow_cam.position.y,
			_shadow_cam.position.z, _shadow_view))
	sh.set_instance_shader_parameter(&"map_u", cb.x)
	sh.set_instance_shader_parameter(&"map_v", cb.y)


## The projected mask to draw again if its camera or a copy moved since it was last drawn (a car at rest: never).
func _mark_mask() -> void:
	var key: Array = [_shadow_cam.transform]
	for cp: Array in _shadow_copies:
		key.append((cp[0] as Node3D).transform)
	if _mask_dirty:
		_mask_key = key                        # (drawn anyway: what it will show)
		return
	if key.size() == _mask_key.size():
		var same := true
		for i in key.size():
			if not (key[i] as Transform3D).is_equal_approx(_mask_key[i]):
				same = false
				break
		if same:
			return
	_mask_key = key
	_mask_dirty = true


## The right front and right rear tyres' centres in their parts (front_right's box; the rear wheels' part holds
## both, its right one a front tyre's width in from its side), or [] (a car without them).
func _tyre_points() -> Array:
	var fr := parts.get("front_right") as MeshInstance3D
	var rw := parts.get("rear_wheels") as MeshInstance3D
	if fr == null or rw == null or fr.mesh == null or rw.mesh == null:
		return []
	var fb := fr.get_aabb()
	var rb := rw.get_aabb()
	var r := rb.get_center()
	r.x = rb.end.x - fb.size.x * 0.5
	return [[fr, fb.get_center()], [rw, r]]


## Place the parts from the car state and set the car lighting (call before the camera reads the body).
func place(c: CarPhysics, hidden: bool) -> void:
	# yaw * (pitch * roll), each part's: R4.rot_yxz, the game's products written out (same values, fewer arrays)
	chassis_m = R4.rot_yxz(-c.yaw, -c.pitch, -c.roll)
	var body_m := R4.rot_yxz(-c.yaw, -c.body_pitch, -c.body_roll)
	var shadow_m := R4.rot_yxz(-c.yaw, c.vis_1a8 - c.pitch, c.vis_1aa - c.roll)
	# FUN_8002d104: the rear "wheels" turn about the car's vertical axis when chassis byte 10 is 1 (the roof fan of the
	# hovering VULCANO, its only part there), about the axle otherwise; the angle negated when its bit 12 is set
	var s := SCALE
	var b := Vector3i(c.body.x + c.off60.x, c.body.y + c.off60.y, c.body.z + c.off60.z)
	_place("body", body_m, b, s)
	_place("shadow", shadow_m, Vector3i(c.r_x, c.cc_y, c.r_z), s)
	_update_steer(c)
	_last_c = c
	_body_m = body_m
	# the wheels and hubs only drawn whole (LOD 0): placed and lit then (set_lod places them again on the way back)
	_partial = lod >= 1
	if not _partial:
		_place_wheels(c)
	# the simplified bodies (FUN_8002dc00): section 1 as the body, section 2 on the chassis at the car's reference point
	if lods.has(1):
		(lods[1] as Node3D).global_transform = Transform3D(R4.basis_scaled(body_m, s), R4.render_to_godot(b.x, b.y, b.z))
	if lods.has(2):
		(lods[2] as Node3D).global_transform = Transform3D(R4.basis_scaled(chassis_m, s), R4.render_to_godot(c.r_x, c.r_y, c.r_z))
	lighting.update(c)
	set_lighting(lighting.light_rows(chassis_m), lighting.colour_matrix(), lighting.back_colour(), _partial)
	if shadow_style != SHADOW_GAME:
		_update_shadow(c)
	_shown = not hidden
	_show_parts(_shown)

## The wheels and their hubs (place, at LOD 0; set_lod back to LOD 0 after skipping them).
const WHEEL_PARTS := ["rear_wheels", "rear_hubs", "front_left", "front_left_hub", "front_right", "front_right_hub"]
var _partial := false            # the last place skipped the wheels (LOD 1 and up)
var _last_c: CarPhysics
var _body_m := PackedInt32Array()
var _wheel_mis := {}             # the wheels' and hubs' meshes (set_lighting skips them while not drawn)


## OPTIONS > Fixes "Front wheels follow the car's path" (not in the game, whose front wheels turn by the steering
## input, the stick's angle at once: wheel_steer / 12): the front wheels turned as the path the car really follows
## asks: its curvature (the change of the direction of travel 0x1d4 since the last frame over the distance gone) times
## the wheelbase (the front axle ahead of the rear one: chassis byte 2), as a car rolling along that line (a wide bend
## at speed: a few degrees; a hairpin: more). The players' cars only (the rivals': the game's). In a drift (mode 2)
## the wheels point where the front axle goes instead (speed v, slip beta between the direction of travel and the heading 0x54, yaw rate w:
## the angle of (v sin beta + w a, v cos beta) to the car's axis): the counter-steer. Times STEER_GAIN (real angles are small:
## invisible as such). OPTIONS > Game "Front wheels follow the car's path". Under STEER_SLOW km/h (manoeuvres, the grid) the
## steering input's; eased (STEER_EASE of the way a frame), within the game's lock.
static var wheels_follow_path := true
const STEER_GAIN := 10.0
const STEER_SLOW := [5.0, 20.0]
const STEER_EASE := 0.5
const DRIFT_EASE := 0.25
var _steer_shown := 0.0             # the front wheels' angle drawn (4096 a turn)
var _prev_vdir := -1
var _prev_yaw := -1
var _drift_f := 0.0                 # how much of the drift's angle (eased 0 .. 1)


func _update_steer(c: CarPhysics) -> void:
	var input := c.wheel_steer / 12.0
	var target := input
	# (the players' cars only: the rivals' wheels as the game turns them)
	if wheels_follow_path and c.is_player():
		var k := TAU / 4096.0
		var v := absf(c.speed / 16.0)                    # path units a frame
		var base := absf(c.chassis[2]) if c.chassis.size() > 2 else 0.0
		# the path's curvature times the wheelbase (the direction of travel turns the other way from the wheels)
		var turn := R4.angdiff(_prev_vdir, c.vdir) * k if _prev_vdir >= 0 else 0.0
		var curve := -atan2(turn * base, v + 1e-3) / k
		# a drift: where the front axle goes (the angle to the car's axis; the wheels' angle the other way, as above)
		var w := R4.angdiff(_prev_yaw, c.yaw) * k if _prev_yaw >= 0 else 0.0
		var beta := R4.angdiff(c.yaw, c.vdir) * k
		var axle := -atan2(v * sin(beta) + w * base, absf(v * cos(beta)) + 1e-3) / k
		var drifting := c.mode == 2
		_drift_f += ((1.0 if drifting else 0.0) - _drift_f) * DRIFT_EASE
		var path := lerpf(curve, axle, _drift_f) * STEER_GAIN
		var f := clampf((absf(c.kmh()) - STEER_SLOW[0]) / (STEER_SLOW[1] - STEER_SLOW[0]), 0.0, 1.0)
		target = clampf(lerpf(input, path, f), -0x1000 / 12.0, 0x1000 / 12.0)
		_steer_shown += (target - _steer_shown) * STEER_EASE
	else:
		_steer_shown = target
	_prev_vdir = c.vdir
	_prev_yaw = c.yaw


func _place_wheels(c: CarPhysics) -> void:
	var body_m := _body_m
	var sa := -c.wheel_spin if c.wheel_spin & 0x1000 else c.wheel_spin
	var fan := c.chassis.size() > 5 and c.chassis[5] == 1
	var steer_m := R4.mul_ry(chassis_m, roundi(_steer_shown))
	var s := SCALE
	var pivot := Vector3i(c.r_x + c.off60.x, c.r_y + c.off60.y, c.r_z + c.off60.z)
	var b := Vector3i(c.body.x + c.off60.x, c.body.y + c.off60.y, c.body.z + c.off60.z)
	if fan:
		# the roof fan of the VULCANO: it belongs to the roof, so it moves with the body (its pitch and roll on the
		# suspension) rather than with the chassis like a wheel; and it sits 5 units under the roof plate whose black
		# texels make its opening, which the game's ordering table draws it over (bias -20 against -18): here it is
		# lifted 3 units, 2 under the plate, which its bias step (car_ot) then puts it in front of; higher, its rim
		# showed over the roof line
		_place("rear_wheels", R4.mul_ry(body_m, sa), b + R4.apply(body_m, 0, -FAN_LIFT, 0), s)
	else:
		_place("rear_wheels", R4.mul_rx(chassis_m, sa), pivot, s)
	_place("rear_hubs", chassis_m, pivot, s)   # brake discs, callipers: no spin
	for side in 2:
		var hx := c.chassis[0] << 2
		var hub := R4.apply(chassis_m, hx if side == 0 else -hx, c.chassis[1] << 2, c.chassis[2] * -4)
		var wheel := "front_left" if side == 0 else "front_right"
		_place(wheel, R4.mul_rx(steer_m, sa), pivot + hub, s)
		_place(wheel + "_hub", steer_m, pivot + hub, s)


var _lit_c0 := Vector4(-1, -1, -1, -1)   # (set_lighting: the colours last sent)
var _lit_c1 := Vector3(-1, -1, -1)
var _lit_c2 := Vector3(-1, -1, -1)
var _lit_n := -1
var _wheels_stale := false   # colours changed while the wheels were skipped (skip_wheels): sent them on the way back


## The car's lighting (GTE: the light directions in its model space, rows of LLM; the colours, columns of LCM; the
## back colour): on each part as instance parameters (ps1_car.gdshaderinc car_l0-2 / car_c0-2), six calls a part
## rather than five on each material (about 190 a car each tick: 0.8 ms of a race tick for 8 cars).
func set_lighting(rows: Array[Vector3], lcm: Basis, bk: Vector3, skip_wheels := false) -> void:
	var l0 := Vector4(rows[0].x, rows[0].y, rows[0].z, bk.x)
	var l1 := Vector4(rows[1].x, rows[1].y, rows[1].z, bk.y)
	var l2 := Vector4(rows[2].x, rows[2].y, rows[2].z, bk.z)
	var c0 := Vector4(lcm.x.x, lcm.x.y, lcm.x.z, 1.0)
	var body := parts.get("body") as Node3D
	var to_body := body.global_basis.orthonormalized().inverse() if body else Basis.IDENTITY
	# the colours (LCM columns) change seldom: sent only when they did (the parts keep their instance values)
	var colours := c0 != _lit_c0 or lcm.y != _lit_c1 or lcm.z != _lit_c2 or _lit.size() != _lit_n
	_lit_c0 = c0
	_lit_c1 = lcm.y
	_lit_c2 = lcm.z
	_lit_n = _lit.size()
	var wheel_colours := colours or _wheels_stale
	if skip_wheels:
		_wheels_stale = wheel_colours
	else:
		_wheels_stale = false
	for gi in _lit:
		var wheel := _wheel_mis.has(gi)
		if skip_wheels and wheel:
			continue
		if gi == body or body == null:
			gi.set_instance_shader_parameter(&"car_l0", l0)
			gi.set_instance_shader_parameter(&"car_l1", l1)
			gi.set_instance_shader_parameter(&"car_l2", l2)
		else:
			# a wheel (turning, steered) or a hub: the light directions in its own frame (its normals turn with it;
			# with the body's the lit patch went round with the tyre)
			var rt := (to_body * gi.global_basis.orthonormalized()).transposed()
			var r0 := rt * rows[0]
			var r1 := rt * rows[1]
			var r2 := rt * rows[2]
			gi.set_instance_shader_parameter(&"car_l0", Vector4(r0.x, r0.y, r0.z, bk.x))
			gi.set_instance_shader_parameter(&"car_l1", Vector4(r1.x, r1.y, r1.z, bk.y))
			gi.set_instance_shader_parameter(&"car_l2", Vector4(r2.x, r2.y, r2.z, bk.z))
		if colours or wheel and wheel_colours:
			gi.set_instance_shader_parameter(&"car_c0", c0)
			gi.set_instance_shader_parameter(&"car_c1", lcm.y)
			gi.set_instance_shader_parameter(&"car_c2", lcm.z)


func _place(part: String, m: PackedInt32Array, p: Vector3i, s: float) -> void:
	var n: Node3D = parts.get(part)
	if n == null:
		return
	n.global_transform = Transform3D(R4.basis_scaled(m, s), R4.render_to_godot(p.x, p.y, p.z))


## Centre of the body mesh (orbit pivot), or INF; `drawn`: where it is drawn this frame (physics interpolation).
func body_centre(drawn := false) -> Vector3:
	if not parts.has("body"):
		return Vector3.INF
	var bmi := parts["body"] as MeshInstance3D
	var xf := bmi.get_global_transform_interpolated() if drawn else bmi.global_transform
	return xf * bmi.get_aabb().get_center()


## The hood view's camera (R4Camera.HOOD): on the body (_hood_spot), moved by `up` of its height and `fwd` of its
## length, looking ahead with it (its pitch and roll, the suspension's too).
func hood_transform(up: float, fwd: float) -> Transform3D:
	var bmi := parts["body"] as MeshInstance3D
	var bb := bmi.get_aabb()
	if _hood_at == Vector3.INF:
		_hood_at = _hood_spot(bmi.mesh, bb)
	var p := _hood_at + Vector3(0, bb.size.y * up, -bb.size.z * fwd)
	var xf := bmi.global_transform
	return Transform3D(xf.basis.orthonormalized() * Basis(Vector3.RIGHT, deg_to_rad(HOOD_PITCH)), xf * p)


## Where the hood view's camera sits on this body: its height profile from the front (-z) back, along its middle
## (the highest point of each of HOOD_SLICES slices, its faces sampled), the windscreen's foot where it starts to
## climb (two slices in a row each HOOD_RISE of the height higher, from the fourth slice; a third of the length back
## without one), the camera HOOD_BACK slices behind it, HOOD_CLEAR of the height above the hood's last slice.
static func _hood_spot(m: Mesh, bb: AABB) -> Vector3:
	var top := []
	top.resize(HOOD_SLICES)
	top.fill(-INF)
	for si in m.get_surface_count():
		var v: PackedVector3Array = m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
		for t in range(0, v.size() - 2, 3):
			for a in 9:
				for b in 9 - a:
					var p: Vector3 = v[t] + (v[t + 1] - v[t]) * (a / 8.0) + (v[t + 2] - v[t]) * (b / 8.0)
					if absf(p.x - bb.get_center().x) > bb.size.x * 0.15:
						continue
					var i := clampi(int((p.z - bb.position.z) / bb.size.z * HOOD_SLICES), 0, HOOD_SLICES - 1)
					top[i] = maxf(top[i], p.y)
	var w := int(HOOD_SLICES / 3.0)
	for i in range(3, HOOD_SLICES - 3):
		if top[i + 1] - top[i] >= HOOD_RISE * bb.size.y and top[i + 2] - top[i + 1] >= HOOD_RISE * bb.size.y:
			w = i
			break
	var y: float = top[w] if top[w] > -INF else bb.get_center().y
	return Vector3(bb.get_center().x, y + HOOD_CLEAR * bb.size.y,
			bb.position.z + bb.size.z * (w + HOOD_BACK) / HOOD_SLICES)


## Render layer of the whole car, lights included (the player's car is left out of the rear-view mirror).
func set_layer(layer: int) -> void:
	_set_layers(parts.values() + lods.values() + lights.nodes(), layer)


static func _set_layers(nodes: Array, layer: int) -> void:
	var todo := nodes.duplicate()
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n is VisualInstance3D:
			(n as VisualInstance3D).layers = layer
		todo.append_array(n.get_children())


## Two views or more (VS BATTLE): the lights face their camera (flares, halo, trails projected on its screen, the
## lenses lit by the angle), so a set is made for each other camera; the first set drawn on `layers[0]` only, the
## second on `layers[1]`... After set_layer; the lights' own nodes only (the lenses are children of the body).
func split_lights(layers: Array) -> void:
	if not parts.has("body") or not light_sets.is_empty():
		return
	for k in range(1, layers.size()):
		var l := CarLights.new()
		l.build(_json, _dir, parts["body"], _root)
		light_sets.append(l)
		apply_tex_model()
	var sets: Array = [lights] + light_sets
	for k in sets.size():
		for n: Node in (sets[k] as CarLights).nodes():
			if n is VisualInstance3D:
				(n as VisualInstance3D).layers = layers[k]


## Camera cut: no light trails across it (CarLights.cut).
func cut_trails() -> void:
	lights.cut()
	for l in light_sets:
		l.cut()


## FUN_80015f60 for this car, once the camera is in place. Flags: lighting preset bit 0 (headlights) | 2 while
## braking (0x2a2 for the player, 0x23a for a rival); the view z of the car's (0, 0, -4096) axis (-4096 x cos of
## the angle between the car's heading and the view direction) decides front / rear visibility.
## `light_set`: the set of that view (split_lights: 0 the first view's), for its camera.
func update_lights(c: CarPhysics, camera: Camera3D, hidden: bool, light_set := 0, offscreen := false) -> void:
	var l := lights if light_set == 0 else (light_sets[light_set - 1] if light_set <= light_sets.size() else null)
	if not parts.has("body") or l == null:
		return
	var body := parts["body"] as Node3D
	var braking := (c.brake if c.is_player() else (c as RivalCar).braking) > 0
	var car_fwd := -body.global_basis.z.normalized()
	var view_z := int(-4096.0 * car_fwd.dot(-camera.global_basis.z.normalized()))
	l.speed = c.speed
	l.update(lighting.flags | (2 if braking else 0), view_z, body, R4.basis_from(chassis_m), camera, hidden, offscreen)


func reset_interpolation() -> void:
	for p in parts.values() + lods.values():
		p.reset_physics_interpolation()
	lights.reset_interpolation()
	for l in light_sets:
		l.reset_interpolation()
