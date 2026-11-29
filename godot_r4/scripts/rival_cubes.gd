## The rivals' own reflections (not in the game): up to `count` cube maps (OPTIONS > Video "Car reflections" less the
## player's; 0, Off:
## the rivals show no modern reflection), given to the rival cars drawn whole (level of detail 0) nearest the camera
## (chosen again every PICK_EVERY ticks), so that a bodywork reflects what is round it, not what is round the player's car (Race._reflections,
## the cube every other car still reads, with its parallax). Each such car is drawn on its cube's own render layer
## (LAYERS), which that cube leaves out: no car reflects itself. Every cube has the same size (OPTIONS > Video
## "Reflection quality (rivals)" 64 to 512, `size`) and rate ("Reflection rate (rivals)" 15, 30 or 60 fps, `rate`),
## halved beyond HALF_AT metres from the camera; only the cars drawn whole (LOD 0) within OFF_AT metres get one
## (DIST_KEEP: a car near a limit keeps its side). Their faces in turn, also
## when a cube is given to another car (CarReflections.restart, in_turn; all at once, the three cubes' 18 faces took
## 11 ms of CPU). At 60: on the rendered frames (step_frame), as the player's. `full`: the main menu's demonstration,
## the three cubes at the player's size and rate whatever these options.
class_name RivalCubes
extends Node

## render layers 14-16, 18-20, 13 (the race uses 1-3, 8-9 and 17, Race.REAR_LAYER): 7 rivals, 8 cars with the player
const LAYERS := [8192, 16384, 32768, 131072, 262144, 524288, 4096]
const PICK_EVERY := 10
const FULL_CUBES := 3                     # the main menu's demonstration (`full`): its cubes, as before
const RANK_KEEP := 2.0                    # metres a car's rank is kept by, per rank (two cars side by side)
const HALF_AT := 50.0                     # metres from the camera beyond which a cube's rate is halved
const OFF_AT := 75.0                      # ... beyond which a car has no cube
const DIST_KEEP := 2.0                    # metres a car keeps its side of these limits by (no flicker)
static var count := 3
const SIZES := [64, 128, 256, 512]       # OPTIONS > Video "Reflection quality (rivals)"
static var size := 128
static var rate := 30.0                  # OPTIONS > Video "Reflection rate (rivals)" (CarReflections.RATES)

var full := false
var max_size := 0                         # > 0: the cubes' size at most (VsRace's split screen: 64)
var max_rate := 0.0                       # > 0: their rate at most (VsRace's split screen: 30)
var _race: Race
var _cubes: Array[CarReflections] = []
var _cars: Array = []                     # the CarView of each cube (null: none)
var _tick := 0
var _rate := 30.0                         # the player's


func _init(race: Race) -> void:
	_race = race
	name = "RivalCubes"


## Once per physics tick, after the player's cube: `on` while the modern pass shows; `base_mask` what the player's
## cube sees (its car added back: the rivals reflect it), `player_rate` the player's.
func step(on: bool, base_mask: int, player_rate: float) -> void:
	_rate = player_rate
	var wanted := FULL_CUBES if full else mini(count, _layer_count())
	for v: CarView in _race.rival_views:
		v.set_env_off(wanted == 0)
	var n := wanted if on else 0
	while _cubes.size() > n:
		_release(_cubes.size() - 1)
		_cubes.pop_back().queue_free()
		_cars.pop_back()
	if n == 0:
		return
	while _cubes.size() < n:
		var c := CarReflections.new()
		c.global = false
		c.in_turn = true
		c.own_size = _size()
		add_child(c)
		c.build(base_mask)
		_cubes.append(c)
		_cars.append(null)
	if _tick % PICK_EVERY == 0:
		_pick(base_mask)
	_tick += 1
	for j in _cubes.size():
		var c := _cubes[j]
		c.rate = cube_rate(j)
		c.own_size = _size()
		if c.rate >= 60.0:
			continue                          # (step_frame)
		var v: CarView = _cars[j]
		if v == null:
			c.step(Vector3.INF, false)
			continue
		c.step(v.body_centre(), true)
		v.set_cube_centre(c.cube_centre)


## The cubes' layers free in this race: the VS BATTLE with 4 players has layer 13 (4096) for the 4th one's lights
## (VsRace.LIGHT_LAYERS): 6 there.
func _layer_count() -> int:
	if _race is VsRace and (_race as VsRace).players() >= 4:
		return LAYERS.size() - 1
	return LAYERS.size()


## The cubes' size (0: the player's, the demonstration's): `size`, `max_size` at most.
func _size() -> int:
	if full:
		return 0
	return mini(size, max_size) if max_size > 0 else size


## Refreshes per second of cube j (all the same: the player's in the demonstration, else `rate`, `max_rate` at most).
func cube_rate(j: int) -> float:
	if full:
		return _rate
	var r := RivalCubes.rate if max_rate <= 0.0 else minf(RivalCubes.rate, max_rate)
	var v: CarView = _cars[j] if j < _cars.size() else null
	var cam := _race.camera
	if v == null or cam == null:
		return r
	var d := cam.global_position.distance_to(v.body_centre())
	var c := _cubes[j]
	var was_half := c.rate < r
	return r / 2.0 if d > HALF_AT + (-DIST_KEEP if was_half else DIST_KEEP) else r


## The cubes at 60, on the rendered frames.
func step_frame(on: bool, delta: float) -> void:
	if not on:
		return
	for j in _cubes.size():
		if cube_rate(j) < 60.0:
			continue
		var v: CarView = _cars[j]
		_cubes[j].rate = cube_rate(j)
		if v == null:
			_cubes[j].step(Vector3.INF, false)
			continue
		_cubes[j].step_frame(v.body_centre(true), true, delta)
		v.set_cube_centre(_cubes[j].cube_centre)


## The cars drawn whole (level of detail 0) within OFF_AT of the camera, the nearest first, get the cubes; a car close behind the one before it keeps its
## place (RANK_KEEP).
func _pick(base_mask: int) -> void:
	var cam := _race.camera
	if cam == null:
		return
	var near: Array = []
	for v: CarView in _race.rival_views:
		if v.lod != 0 or not v.parts.has("body") or not (v.parts["body"] as Node3D).is_visible_in_tree():
			continue
		var d := cam.global_position.distance_to(v.body_centre())
		var j := _cars.find(v)
		if d >= OFF_AT + (DIST_KEEP if j >= 0 else -DIST_KEEP):
			continue
		near.append([d - (RANK_KEEP * (_cubes.size() - j) if j >= 0 else 0.0), v])
	near.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
	var want: Array = near.slice(0, _cubes.size()).map(func(e: Array): return e[1])
	for j in _cubes.size():
		var v: Variant = want[j] if j < want.size() else null
		if _cars[j] != null and _cars[j] != v:
			if want.has(_cars[j]):
				_cars[j] = null                   # (its new cube takes it below)
			else:
				_release(j)
	for j in want.size():
		var v: CarView = want[j]
		if _cars[j] == v:
			continue
		_cars[j] = v
		v.set_body_layer(LAYERS[j])
		v.use_cube(_cubes[j].textures())
		_cubes[j].set_cull_mask((base_mask | Race.PLAYER_LAYER) & ~int(LAYERS[j]))
		_cubes[j].restart()


func _release(j: int) -> void:
	var v: CarView = _cars[j]
	if v:
		v.set_body_layer(1)
		v.use_global_cube()
	_cars[j] = null
