## The LINK BATTLE (game mode 4): two machines, one player each, linked by NetLink. As the game's link, each machine
## runs the whole race, every car, with both players' pads: each frame's pads are exchanged and a frame runs only
## when both are there (lockstep), the pads read `delay` frames ahead of the frame they drive (the time they take to
## reach the other side). The race is a VS BATTLE's (VsRace: the host player 1, the guest player 2, the AI rivals,
## the end), each screen showing its own player full screen (not split).
## - The pause: on one machine; the other waits (its frames stop for want of the pads) and says so. EXIT leaves the
##   race on both, back to the lobby.
## - Out of sync (the two races not the same: they should be, the race being deterministic): a checksum of the
##   cars every second, compared; a difference is shown (OUT OF SYNC).
## Not in the game: the network, the delay, the checksum, the full screen.
class_name NetRace
extends VsRace

const STALL_SHOW := 10          # ticks waiting for the other's pads before saying so
const CHECK_EVERY := 30
const BALANCE_TICKS := 15
const NET_PAUSE := ["CONTINUE", "OPTIONS", "EXIT"]

static var current: NetRace     # the race being run (PerfOverlay)

var link: NetLink
var local := 0                  # this machine's player: 0 the host, 1 the guest
var delay := 2
var stalls := 0                 # ticks spent waiting (tests)
var desync_frame := -1          # the first frame found out of sync
var checks := 0                 # checksums found the same (tests)
var auto_drive := false         # this machine's pad on the autopilot (tests)
var _stall := 0
var _latch := 0                 # the presses since the last pad made: 4 / 8 the gears, 0x100 the view
var _sums := {}                 # frame -> our checksum
var _remote_sums := {}
var _remote_paused := false
var _leaving := -1              # ticks to the menu once the race is over for the other player
var _waits: Array[int] = []     # PerfOverlay: per second, the ticks spent waiting (the latest last)
var _wait_tick := 0
var _richer := 0                # ticks in a row holding at least two frames more than the other


func _ready() -> void:
	current = self
	link.begin_race(delay)
	link.message.connect(_on_message)
	link.disconnected.connect(_on_lost)
	super._ready()


func _exit_tree() -> void:
	if current == self:
		current = null
	if link.message.is_connected(_on_message):
		link.message.disconnect(_on_message)
	if link.disconnected.is_connected(_on_lost):
		link.disconnected.disconnect(_on_lost)
	super._exit_tree()
	PadRumble.devices = [-1, -2]
	WheelInput.port = 0


## The player's pad here: the race's actions (every pad, the keyboard, the wheel); the other's comes by the link.
## The vibration and the wheel's force for this machine's car.
func _assign_pads() -> void:
	pad.device = -2 if local == 0 else -3
	pad2.device = -2 if local == 1 else -3
	pad.keys = 0
	pad2.keys = 0
	PadRumble.devices = [-1, -2] if local == 0 else [-2, -1]
	WheelInput.port = local


## One view, full screen (the race's camera and HUD); the other player's camera (camera2) placed but not shown.
func _build_split() -> void:
	camera2 = Camera3D.new()
	camera2.current = false
	add_child(camera2)
	camera.current = true
	hud1 = hud
	hud2 = RaceHud.new()
	add_child(hud2)
	hud2.visible = false
	hud.show_mirror(false, Rect2())
	sky2 = Node3D.new()
	add_child(sky2)
	_views_built = true


## This machine's car on the player's layer (hidden from its in-car view, out of the reflections).
func _build_car() -> void:
	super._build_car()
	if local == 1:
		view.set_layer(P2_LAYER)
		view2.set_layer(PLAYER_LAYER)


func _cull(_k: int, incar: bool) -> int:
	return 0xfffff & ~PLAYER_LAYER if incar else 0xfffff


## The sounds as this machine's player hears them: its own engine first.
func _vs_sound() -> void:
	if local == 1:
		_swap_all()
	super._vs_sound()
	if local == 1:
		_swap_all()


func _physics_process(_delta: float) -> void:
	_take_presses()
	link.poll()
	_wait_tick += 1
	if _wait_tick >= Engine.physics_ticks_per_second:
		_wait_tick = 0
		_waits.append(0)
		if _waits.size() > 5:
			_waits.pop_front()
	if _leaving >= 0:
		_leaving -= 1
		if _leaving == 0:
			exit_requested.emit()
		return
	if paused:
		_pause_step()
		return
	var lp := pad if local == 0 else pad2
	lp.poll()
	if lp.just("up"):
		_latch |= 4
	if lp.just("down"):
		_latch |= 8
	if lp.just("view"):
		_latch |= 0x100
	if pressed("r4_menu"):
		_set_paused(true)
		return
	_music_keys()
	# two frames when behind the other machine: far behind (its pads go further than ours), or holding at least two
	# frames more than it does for BALANCE_TICKS (an even share: the one with no reserve would wait at the least
	# jitter; held that long, or the jitter alone would have both machines run ahead of time); one else
	for n in 2:
		if n == 1 and not _extra_frame():
			return
		link.played = frame
		if link.local_last < frame + 1 + delay:
			link.add_local(_make_pad(lp))
		else:
			link.send_pads()
		if not link.has_frame(frame + 1):
			if n == 0:
				_wait()
			return
		_stall = 0
		_net_frame()


func _extra_frame() -> bool:
	var reserve := link.remote_last - frame
	if reserve > delay:
		return true
	_richer = _richer + 1 if reserve - link.remote_reserve >= 2 else 0
	if _richer < BALANCE_TICKS:
		return false
	_richer = 0
	return true


## Waiting for the other's pads: after a few ticks, said on the screen.
func _wait() -> void:
	_stall += 1
	stalls += 1
	if not _waits.is_empty():
		_waits[-1] += 1
	if _stall >= STALL_SHOW:
		hud.set_center("%s PAUSED" % _other_name() if _remote_paused else "WAITING FOR %s" % _other_name())


func _other_name() -> String:
	return link.remote_name if link.remote_name != "" else "PLAYER %d" % (2 - local)


## PerfOverlay's line: the frames this machine holds ahead of the other's pads (0: no reserve), the share of the last
## seconds' ticks spent waiting for them (the race stands still on the screen while the frame rate stays high).
func perf_line() -> String:
	var waited := 0
	for w in _waits:
		waited += w
	return "LINK delay %d  reserve %d  waiting %d%% of the ticks (%d s)" % [delay,
			link.remote_last - frame, roundi(100.0 * waited / maxi(_waits.size() * Engine.physics_ticks_per_second, 1)),
			_waits.size()]


## One frame with both pads.
func _net_frame() -> void:
	var f := frame + 1
	var mine: PackedByteArray = link.local_pads[f]
	var theirs: PackedByteArray = link.remote_pads[f]
	var p1 := mine if local == 0 else theirs
	var p2 := theirs if local == 0 else mine
	_begin_frame()
	_apply(car, p1, state < 4)
	_apply(car2, p2, state < 4)
	_end_frame(p1[4] & 1 != 0, p2[4] & 1 != 0)
	link.remote_pads.erase(f - 1)
	if frame % CHECK_EVERY == 0:
		var s := checksum()
		_sums[frame] = s
		link.send(["sum", frame, s])
		_compare(frame)


## This machine's pad of a frame: the race's pad bytes (PadInput.bytes), the gear presses since the last one, the
## view button.
func _make_pad(lp: PadInput) -> PackedByteArray:
	var b := lp.bytes()
	if auto_drive and state >= 2:
		var c := car if local == 0 else car2   # its pad bytes, overwritten by _apply before the frame runs
		lp.autopilot(c)
		b = PackedInt32Array([c.in_steer, c.in_thr, c.in_brk, c.in_flags])
	var fl := (b[3] | (_latch & 0xc)) & 0xff
	var out := PackedByteArray([b[0] & 0xff, b[1] & 0xff, b[2] & 0xff, fl, 1 if _latch & 0x100 else 0])
	_latch = 0
	return out


## The pad bytes into the car (PadInput.read).
static func _apply(c: CarPhysics, b: PackedByteArray, racing: bool) -> void:
	if not racing:
		c.in_steer = 0
		c.in_thr = 0
		c.in_brk = 0
		c.in_flags = 0x20
		return
	c.in_steer = b[0] - 256 if b[0] >= 128 else b[0]
	c.in_thr = b[1]
	c.in_brk = b[2]
	c.in_flags = b[3]


## The cars' state, both machines' the same while in sync.
func checksum() -> int:
	var a := PackedInt64Array([frame, state])
	for c: CarPhysics in [car, car2] + ai.rivals:
		a.append_array([c.p_x, c.p_y, c.p_z, c.yaw, c.speed, c.seg])
	return hash(a)


func _compare(f: int) -> void:
	if not _sums.has(f) or not _remote_sums.has(f):
		return
	if desync_frame >= 0:
		# (already said: the pair dropped, else they piled up for the rest of the race)
		_sums.erase(f)
		_remote_sums.erase(f)
		return
	if int(_sums[f]) != int(_remote_sums[f]):
		desync_frame = f
		hud.message("OUT OF SYNC (frame %d): the two races differ" % f, 6.0)
		push_warning("LINK BATTLE out of sync at frame %d" % f)
	else:
		checks += 1
	_sums.erase(f)
	_remote_sums.erase(f)


func _on_message(msg: Array) -> void:
	match msg[0]:
		"pause":
			if msg.size() > 1:
				_remote_paused = bool(msg[1])
		"quit":
			_end_race("%s LEFT THE RACE" % _other_name())
		"sum":
			if msg.size() > 2:
				_remote_sums[int(msg[1])] = int(msg[2])
				_compare(int(msg[1]))


func _on_lost(reason: String) -> void:
	_end_race("CONNECTION LOST: %s" % reason.to_upper())


## The race over for the other player: said, then the menu.
func _end_race(text: String) -> void:
	if _leaving >= 0:
		return
	if paused:
		in_options = false
		_set_paused(false)
	hud.set_center("")
	hud.message(text, 3.0)
	PadRumble.stop()
	_leaving = 75


## The pictures as this machine's player sees them: its car as "player 1" (VsRace's fields swapped).
func _render() -> void:
	if local == 1:
		_swap_all()
	super._render()
	if local == 1:
		_swap_all()


func _huds() -> void:
	hud1.update(self)
	if state >= 4 and winner >= 0:
		hud1.set_center("WIN" if winner == local else "LOSE")


## VsRace._swap and the cameras', views' and pads' fields: player 2 as player 1.
func _swap_all() -> void:
	_swap()
	var t: Variant
	t = cam; cam = cam2; cam2 = t
	t = chase_back; chase_back = chase_back2; chase_back2 = t
	t = _rear_view; _rear_view = _rear2; _rear2 = t
	t = _cam_mode; _cam_mode = _cam_mode2; _cam_mode2 = t
	t = pad; pad = pad2; pad2 = t


func _process(delta: float) -> void:
	if _rival_cubes:
		_rival_cubes.step_frame(_env_cube, delta)
	if _reflections and reflections_rate >= 60:
		_reflections.step_frame((view if local == 0 else view2).body_centre(true), _env_cube, delta)


func _set_paused(on: bool) -> void:
	super._set_paused(on)
	link.send(["pause", on])


## The pause (Race._pause_step) without RETRY: the race goes on for both or ends for both.
func _pause_items() -> Array:
	return NET_PAUSE


func _pause_chosen(item: String) -> void:
	if item == "EXIT":
		link.send(["quit"])
	super._pause_chosen(item)
