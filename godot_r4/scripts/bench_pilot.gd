## The benchmark's driver (BenchmarkRace; not in the game; the demo pilot, PadInput.autopilot, kept as it is for the
## tests that replay it): no wall hit, first of all (the rivals touched now and then: the AI's own driving takes
## them into the car too). In the path's own terms: the lateral offset `lat` (path units, - left, + right, along the
## segment's +0/+2 edge vector; the walls at -wl / +wr: CarPhysics.p6_walls), the lap position, the speed.
## - Speed: the most the bends allow, from the one under the car to LOOK_BENDS segments ahead: a lateral acceleration
##   `grip` (v^2 x the heading's turn per length) and, in tight bends, the steering's lock (`steer_k`: v x turn),
##   each reached by braking BRAKE before it; full throttle under it, part over, the brake well over.
## - Line: a little inside the bend ahead (`inside`); a rival ahead in the way: past it on the side with room
##   (PASS_GAP beside it), else at its speed; not faster than a rival in line until beside it; out of the way of a
##   faster one coming from behind; WALL_MARGIN from the walls.
## - Steering: towards the point of that offset `look_base + speed / look_div` segments ahead.
## Tuned with tests/benchmark_test.gd (--grip, --inside, --steer, --correct, --look; --events) on the three scenes:
## the demo pilot hit 25 walls in BRIGHTEST NITE's 2 laps; this one none on any of them (WONDERHILL's hairpin, its
## segments 452-459, and long bend 260-275 the hardest).
class_name BenchPilot
extends RefCounted

## (a path unit is about 2 cm, a tick 1/30 s, the speed 16 x path units a tick: 1 g is about 140 below, 1 g of
## braking about 140 for BRAKE)
static var grip := 280.0       # speed^2 x turn (radians per path unit) allowed (300 hit no wall either)
const BRAKE := 110.0           # speed^2 / 2 lost per path unit of braking
const TURN_SPAN := 4           # segments a turn is measured over
const LOOK_BENDS := 40         # segments of bends looked at
static var correct := 0.0      # the lateral error added to the aim (more made it weave: walls)
static var steer_k := 0.33     # speed x turn (radians per path unit) the steering takes
static var inside := 0.15      # the share of the bend ahead's offset taken inside
const INSIDE := 170            # path units off the middle at most
const BEND_LOOK := 8
static var look_base := 1
static var look_div := 350
const WALL_MARGIN := 95        # path units kept from a wall (the car's half width, ~50, and a margin)
const PASS_GAP := 150          # lateral distance to a rival passed (contacts below 100: CarPhysics.collide)
const AHEAD := 350             # lap units ahead a rival is in the way (more with the speed difference)
const SIDE := 260              # lap units either side a rival is alongside
const CAR_WIDTH := 115         # lateral distance under which two cars are in line (a contact below 100)
const FOLLOW_GAP := 260        # lap units behind a rival in line the car keeps to its speed (the cars ~200 long)
const BEHIND := 700            # lap units behind a faster rival is moved away from
const INF_LAT := 1 << 20

var target_lat := 0
var target_speed := 0


## This tick's pad bytes of `c` (its rivals `others`).
func drive(c: CarPhysics, others: Array) -> void:
	var p := c.path
	var lap := p.lap_length
	# the bends: the speed allowed now
	var allow := 1e9
	var dist := float(c.seg_remain)
	# (from the bend under the car: no throttle before it is out of it)
	for k in range(-TURN_SPAN, LOOK_BENDS):
		var s := p.idx(c.seg - k)
		var turn := absi(R4.angdiff(0x800 - p.heading(s), 0x800 - p.heading(p.idx(s - TURN_SPAN))))
		var span := 0.0
		for j in TURN_SPAN:
			span += p.length(p.idx(s - j))
		var curv := float(turn) * TAU / 4096.0 / maxf(span, 1.0)
		if curv > 1e-5:
			# grip, and the steering's lock in tight bends (it turns less the faster the car: a hairpin taken at
			# 560 still ran wide)
			var v := minf(sqrt(grip / curv), steer_k / curv)
			allow = minf(allow, sqrt(v * v + 2.0 * BRAKE * maxf(dist - float(p.length(s)), 0.0)))
		if k >= 0:
			dist += p.length(s)
	# the line: the inside of a bend ahead (the side the middle line BEND_LOOK segments ahead lies, off the
	# tangent; as much as INSIDE), then the rivals in the way or alongside
	var wl := p.h[12][c.seg] + p.h[23][c.seg]
	var wr := p.h[13][c.seg] + p.h[22][c.seg]
	var lo := -wl + WALL_MARGIN
	var hi := wr - WALL_MARGIN
	var here := p.lerp_pos(c.seg, c.along_frac)
	var far := p.lerp_pos(p.idx(c.seg - BEND_LOOK), c.along_frac)
	var ep := Vector2(p.h[0][c.seg], p.h[1][c.seg])
	var want := 0
	if ep.length() > 0.0:
		var side := Vector2(far.x - here.x, far.z - here.z).dot(ep.normalized())
		want = clampi(int(side * inside), -INSIDE, INSIDE)
	var follow := -1
	for b: CarPhysics in others:
		var dl := (b.lap_pos - c.lap_pos + lap) % lap
		if dl > lap / 2:
			dl -= lap
		var closing := maxi(c.speed - b.speed, 0)
		if dl > -SIDE / 2 and dl < AHEAD + closing / 2 and absi(b.lat - want) < PASS_GAP:
			# in the way: the side with room, nearer to where the car is
			want = _side(b, c, others, lap, lo, hi, want)
			if want == INF_LAT and dl > 0:
				follow = b.speed if follow < 0 else mini(follow, b.speed)
		if want == INF_LAT:
			want = 0
	for b: CarPhysics in others:
		var dl := (b.lap_pos - c.lap_pos + lap) % lap
		if dl > lap / 2:
			dl -= lap
		var dlat := absi(b.lat - c.lat)
		# not beside it yet: no faster than it (no push from behind, the way round it taken first)
		if dl > 0 and dl < FOLLOW_GAP + maxi(c.speed - b.speed, 0) / 3 and dlat < CAR_WIDTH:
			follow = b.speed if follow < 0 else mini(follow, b.speed)
		# a faster rival coming from behind in the car's lane: out of its way
		if dl < 0 and dl > -BEHIND and b.speed > c.speed + 20 and absi(b.lat - want) < CAR_WIDTH + 20:
			var w := _side(b, c, others, lap, lo, hi, want)
			if w != INF_LAT:
				want = w
	want = clampi(want, lo, hi)
	target_lat = want
	target_speed = int(allow)
	if follow >= 0:
		target_speed = mini(target_speed, follow - 40)
	# steering: the point of `want` LOOK segments ahead
	var look := clampi(look_base + c.speed / look_div, 2, 9)
	var at := p.idx(c.seg - look)
	var ctr := p.lerp_pos(at, c.along_frac)
	# (the car off its line, run wide in a long bend or out of a hairpin: aimed as much again the other way)
	var aim := clampi(want + int((want - c.lat) * correct), lo - WALL_MARGIN / 2, hi + WALL_MARGIN / 2)
	var e := Vector2(p.h[0][at], p.h[1][at]) if aim >= 0 else Vector2(p.h[2][at], p.h[3][at])
	var off := e.normalized() * absf(aim) if e.length() > 0.0 else Vector2.ZERO
	var dir := 0x400 - R4.atan2_(ctr.x + int(off.x) - c.p_x, ctr.z + int(off.y) - c.p_z)
	c.in_steer = clampi(R4.angdiff(c.yaw, dir), -127, 127)
	c.in_flags = 0x80
	var over := c.speed - target_speed
	c.in_thr = 0xff if over < -20 else (0x60 if over < 30 else 0)
	c.in_brk = 0xff if over > 80 else 0


## The offset PASS_GAP beside rival `b` on the side with room (in [lo, hi], not taken by another rival), the one
## nearer the car's; INF_LAT none.
static func _side(b: CarPhysics, c: CarPhysics, others: Array, lap: int, lo: int, hi: int, _want: int) -> int:
	var left := b.lat - PASS_GAP
	var right := b.lat + PASS_GAP
	var ok_l := left >= lo and not _blocked(left, b, others, lap)
	var ok_r := right <= hi and not _blocked(right, b, others, lap)
	if ok_l and (not ok_r or absi(left - c.lat) <= absi(right - c.lat)):
		return left
	if ok_r:
		return right
	return INF_LAT


## Whether offset `l` beside rival `b` is taken by another rival near it.
static func _blocked(l: int, b: CarPhysics, others: Array, lap: int) -> bool:
	for o: CarPhysics in others:
		if o == b:
			continue
		var dl := (o.lap_pos - b.lap_pos + lap) % lap
		if dl > lap / 2:
			dl -= lap
		if absi(dl) < SIDE and absi(o.lat - l) < PASS_GAP - 30:
			return true
	return false
