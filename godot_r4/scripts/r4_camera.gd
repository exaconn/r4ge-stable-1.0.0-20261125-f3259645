## Port of the race camera. The PS1 keeps it in the scratchpad: position 0x1f800008/0c/10 (render space)
## and angles pitch 0x1f800018, yaw 0x1f80001c, roll 0x1f800020. Updated once per 30 Hz frame.
class_name R4Camera
extends RefCounted

## Vertical field of view for the in-race projection: SetGeomScreen(290) on a 320x240 screen.
const FOV_DEG := 44.96

var pos := Vector3i()
var pitch := 0
var yaw := 0
var roll := 0
## Right-stick orbit (not in the game): applied after the port, as a rigid rotation of the whole camera rig around
## the centre of the car body (apply_to), so the game's own camera and its lag (yaw /6, pitch /8) are untouched and
## the car keeps its place on screen whatever the angle.
var orbit_yaw := 0
var orbit_pitch := 0
## The rear view of the chase camera (follow): apply_to turns the camera half round about the car's up axis.
var rear := false
## TV cameras turned to a point (RaceReplay._look; not in the game): the same place and angles unrounded, for the
## display only (apply_to): the integer angles, through the game's arctangent table, moved in steps of up to 0.1
## degree, visible as a shake on a slow travelling shot or under the zoom. `pos`, `pitch`, `yaw` keep the game's.
var fine := false
var fine_pos := Vector3()     # render units
var fine_pitch := 0.0         # 4096 a turn
var fine_yaw := 0.0


## OPTIONS > Game "Smooth chase camera roll" (not in the game): the chase view's roll takes the suspension's part
## (the car's vis_1aa, which goes from 0 to about 1 degree and back in a single 30 Hz frame: a jolt at a high frame
## rate, the camera's interpolation spreading it over 33 ms only) eased in over a few frames (ROLL_EASE of the way a
## frame): `roll_shown`, the display's (apply_to); `roll`, the game's, unchanged (the camera's place).
static var smooth_roll := true
const ROLL_EASE := 0.2
var _vis_f := 0.0                 # the suspension's part, eased
var roll_shown := 0.0             # the roll drawn (apply_to) in the physics frame _eased_at, else the game's
var _eased_at := -10


## Distance behind the car of the chase view (0x2d0, the game's) and of "Chase 2" / "Chase 3" (not in the
## game): further back along the same line, same height and angles; the second halfway to the third.
const CHASE_BACK := [0x2d0, 0x348, 0x3c0]
## The hood view (not in the game; Race.chase_back == HOOD, after "Chase 3"): the camera fixed on the car's body
## (CarView.hood_transform) just before its windscreen (an open-wheel car's cockpit: Terrazi STARLIGHT), a little
## above the hood there, found on each car's body; the numeric keypad moves it from there by `hood_up` of the body's
## height and `hood_fwd` of its length (Race._hood_keys, saved: race/hood_up, race/hood_fwd). follow() runs the chase
## view's for it (its lag, the rear view, the camera's place for the sky and the course's objects).
const HOOD := 3
const HOOD_UP := 0.0
const HOOD_FWD := 0.0
static var hood_up := HOOD_UP
static var hood_fwd := HOOD_FWD


## FUN_800340ec: chase view (flag 0x100 clear) or in-car view (flag 0x100 set); `back`: which chase view, 0..2.
## `rear` (L1 held, not in the game): the chase view itself, its lag still running, turned half round about the
## car's own vertical axis through the centre of its body (apply_to, `rear_up`): the same distance, height and angles,
## looking back, on the road's slope; back to the view ahead the lag has gone on, so nothing moves on the switch. In
## the in-car view: the eye turned round (the car's yaw + 0x800, its pitch and roll the other way).
func follow(c: CarPhysics, back := 0, look_back := false) -> void:
	_follow(c, back, look_back)
	# the chase view (and its rear view): the suspension's part of the roll eased for the display (smooth_roll)
	if smooth_roll and c.flags & 0x100 == 0:
		var now := Engine.get_physics_frames()
		_vis_f = _vis_f + (c.vis_1aa - _vis_f) * ROLL_EASE if _eased_at == now - 1 else float(c.vis_1aa)
		roll_shown = c.roll - _vis_f
		_eased_at = now


func _follow(c: CarPhysics, back: int, look_back: bool) -> void:
	rear = look_back and c.flags & 0x100 == 0
	if look_back and c.flags & 0x100:
		var ry := (c.yaw + 0x800) & 0xfff
		var rp := -c.pitch
		var rr := -(c.roll - c.vis_1aa)
		var m := R4.mul(R4.mul(R4.rot_y(0x800 - ry), R4.rot_x(rp)), R4.rot_z(rr))
		var off := R4.apply(m, 0, -100, 0)
		pos = Vector3i(c.r_x - c.off40.x + off.x, c.r_y + off.y, c.r_z - c.off40.z + off.z)
		yaw = ry
		pitch = rp
		roll = rr
		return
	if back == HOOD:
		back = 0
	if c.flags & 0x100 == 0:
		pitch += R4.tsr(R4.s16(R4.angdiff(pitch, c.pitch)), 3)
		var d := R4.s16(R4.angdiff(yaw, c.yaw))
		yaw += R4.s16(d / 6)
		var m := R4.mul(R4.mul(R4.rot_y(0x800 - yaw), R4.rot_x(pitch)), R4.rot_z(roll))
		var oy := -0xfa
		if c.o108 < 0x28:
			oy = c.o108 - 0x122
		var off := R4.apply(m, 0, oy, CHASE_BACK[clampi(back, 0, CHASE_BACK.size() - 1)])
		roll = c.roll - c.vis_1aa
		pos = Vector3i(c.r_x + off.x, c.r_y + off.y, c.r_z + off.z)
	else:
		in_car(c)


## The in-car view's eye (also the hood view's rear-view mirror: Race._mirror_step).
func in_car(c: CarPhysics) -> void:
	var m := R4.mul(R4.mul(R4.rot_y(0x800 - c.yaw), R4.rot_x(c.pitch)), R4.rot_z(c.roll))
	var oy := -100
	if c.o108 < 0x28:
		oy = c.o108 - 0x8c
	var off := R4.apply(m, 0, oy, 0)
	yaw = c.yaw
	pitch = c.pitch + c.vis_1ac * 2
	pos = Vector3i(c.r_x - c.off40.x + off.x, c.r_y + off.y, c.r_z - c.off40.z + off.z)
	roll = c.roll + R4.tsr(c.vis_1b6, 1) + R4.tsr(c.vis_1ae, 1)


## FUN_80033974: the 90-frame swing from the front of the car to behind it before the countdown.
func intro(c: CarPhysics, frame: int) -> void:
	if frame >= 0x5a:
		return
	var ox := 0
	var oy := -0x100
	var oz := -0x100
	if frame >= 2:
		var a := (frame * 0x800) / 0x5a
		ox = R4.tsr(R4.sin_(a), 3)
		oz = R4.tsr(R4.cos_(a) * -0x200, 12)
		oy = (frame * 0x100) / 0x5a - 0x200
	var m := R4.mul(R4.mul(R4.rot_y(0x800 - c.yaw), R4.rot_x(c.pitch)), R4.rot_z(c.roll))
	var off := R4.apply(m, ox, oy, oz)
	pos = Vector3i(c.r_x + off.x, c.r_y + off.y, c.r_z + off.z)
	var lx := c.r_x + R4.tsr(R4.sin_(c.yaw) * 0x60, 12) - pos.x
	var ly := c.r_y - pos.y
	var lz := c.r_z + R4.tsr(R4.cos_(c.yaw) * 0x60, 12) - pos.z
	yaw = 0x400 - R4.atan2_(lx, lz)
	pitch = 0x400 - R4.atan2_(ly, R4.isqrt(lx * lx + lz * lz))
	roll = 0
	if frame > 0x57:
		c.flags |= 0x100


## FUN_8006e4d0: world -> view rotation = RotZ(roll) * RotX(pitch) * RotY(yaw).
func view_matrix() -> PackedInt32Array:
	return R4.mul(R4.rot_z(roll), R4.mul(R4.rot_x(pitch), R4.rot_y(yaw)))


## `pivot`: Godot position the orbit turns around (the car body centre; the eye itself in the in-car view);
## `rear_up`: the car's up axis (Godot), the rear view's turn about it through `pivot`.
func apply_to(cam: Camera3D, pivot := Vector3.INF, rear_up := Vector3.ZERO) -> void:
	var xf := Transform3D(R4.basis_from_transposed(view_matrix()), R4.render_to_godot(pos.x, pos.y, pos.z))
	if fine:
		xf = Transform3D(_fine_basis(), R4.render_to_godot(fine_pos.x, fine_pos.y, fine_pos.z))
	elif _eased_at == Engine.get_physics_frames():
		xf = Transform3D(_basis_f(roll_shown, pitch, yaw), xf.origin)
	if rear and pivot.is_finite() and rear_up != Vector3.ZERO:
		var q := Basis(rear_up.normalized(), PI)
		xf = Transform3D(q * xf.basis, pivot + q * (xf.origin - pivot))
	cam.global_transform = orbited(xf, pivot)


## `xf` turned by the orbit about `pivot` (INF: the eye itself; the hood view's too, Race._hood).
func orbited(xf: Transform3D, pivot := Vector3.INF) -> Transform3D:
	if orbit_yaw == 0 and orbit_pitch == 0:
		return xf
	if not pivot.is_finite():
		pivot = xf.origin
	# yaw about the vertical (positive = view pans right), then pitch about the camera's horizontal axis
	# (positive = camera rises and looks down)
	var qy := Basis(Vector3.UP, -orbit_yaw * TAU / 4096.0)
	var right := (qy * xf.basis.x).normalized()
	var q := Basis(right, -orbit_pitch * TAU / 4096.0) * qy
	return Transform3D(q * xf.basis, pivot + q * (xf.origin - pivot))


## view_matrix() in floats from the fine angles (RotZ(roll) RotX(pitch) RotY(yaw)), as a Godot basis like
## R4.basis_from_transposed.
func _fine_basis() -> Basis:
	return _basis_f(roll, fine_pitch, fine_yaw)


## RotZ(r) RotX(p) RotY(y) in floats (4096 a turn), as a Godot basis like R4.basis_from_transposed(view_matrix()).
func _basis_f(r: float, pch: float, yw: float) -> Basis:
	var k := TAU / 4096.0
	var sz := sin(r * k)
	var cz := cos(r * k)
	var sx := sin(pch * k)
	var cx := cos(pch * k)
	var sy := sin(yw * k)
	var cy := cos(yw * k)
	# rows of RotX * RotY: [cy, 0, -sy], [-sx sy, cx, -sx cy], [cx sy, sx, cx cy]
	var r0 := Vector3(cy, 0.0, -sy)
	var r1 := Vector3(-sx * sy, cx, -sx * cy)
	var r2 := Vector3(cx * sy, sx, cx * cy)
	# RotZ on the left: rows 0 and 1 mixed
	var m0 := r0 * cz - r1 * sz
	var m1 := r0 * sz + r1 * cz
	var m := [m0, m1, r2]
	# transposed (column j of the view matrix becomes row j), then P M P with P = diag(1, -1, -1)
	var p := [1.0, -1.0, -1.0]
	var cols: Array[Vector3] = []
	for j in 3:
		# basis_from of the transpose t: t[i][j] = m[j][i]; column j = (p0 t[0][j] pj, p1 t[1][j] pj, p2 t[2][j] pj)
		cols.append(Vector3(p[0] * (m[j] as Vector3)[0] * p[j], p[1] * (m[j] as Vector3)[1] * p[j],
				p[2] * (m[j] as Vector3)[2] * p[j]))
	return Basis(cols[0], cols[1], cols[2])

