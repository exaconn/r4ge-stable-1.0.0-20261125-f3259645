## The pad's vibration (DualShock), as the game drives it: two patterns per pad, A (held: the rumble strips) and B
## (one shot: hits, landings, the start's wheelspin), set by FUN_8004baf8 and played by FUN_8004bbc0 once a frame
## into the two motor bytes (the small motor on / off, the large one 0-255). A pattern is a list of steps (small,
## large, frame), from the tables 0x800a0158 (A) and 0x800a0138 (B) at [id - 1] (the DualShock's; the Jog Con's,
## at [id + 2], drive its wheel's motor, which a pad here does not have): a step lasts until the pattern's frame
## count reaches its frame, -1 ends it; A starts over, B stops (B, played second, wins over A).
## Two ports as the game's (a car's 0x218 & 1: the VS BATTLE's second player is port 1; four here, for its players 3
## and 4), each sent to its pad (`devices`: the Godot device of a port, -1 the one-player pads: player 1's chosen in
## OPTIONS > Input, else every pad, PadInput.solo_pads; -2 none). Never a wheel's (owns: its force is its own).
## Not in the game: Options > Game "Vibration" (`enabled`); `active` is set by the race while the players drive
## (not in the replay, the demonstration or the pause).
class_name PadRumble
extends RefCounted

const A_PATTERNS := [
	[[0, 170, 4], [1, 0, 8], [0, 50, 12], [1, 0, 13], [0, 0, 15]],
	[[0, 200, 6], [1, 0, 8], [0, 50, 12], [1, 0, 14]],
	[[1, 255, 6], [1, 0, 8], [0, 100, 10], [1, 0, 12]],
]
const B_PATTERNS := [
	[[0, 150, 6], [1, 64, 8], [1, 0, 10]],
	[[0, 200, 6], [1, 50, 7], [1, 180, 12], [1, 0, 15]],
	[[1, 255, 8], [1, 50, 9], [1, 255, 12], [1, 0, 15]],
]

static var enabled := true
static var active := false
const PORTS := 4
static var devices := [-1, -2]
# per port, per pattern (A, B): the pattern + 1 (0 none), its frame count, its step
static var _id := [[0, 0], [0, 0], [0, 0], [0, 0]]
static var _count := [[0, 0], [0, 0], [0, 0], [0, 0]]
static var _step := [[0, 0], [0, 0], [0, 0], [0, 0]]
static var sent := 0             # vibration commands sent to the pads (StutterLog)
static var _out := [Vector2i(-1, -1), Vector2i(-1, -1), Vector2i(-1, -1), Vector2i(-1, -1)]   # the motors last sent


## FUN_8004baf8: kind 0 stops A, 1 starts A pattern `p`, 2 starts B pattern `p` (from their first step).
static func set_pattern(kind: int, p := 0, port := 0) -> void:
	if not active:
		return
	port &= PORTS - 1
	match kind:
		0:
			_id[port][0] = 0
		1, 2:
			var k := kind - 1
			_id[port][k] = p + 1
			_count[port][k] = 0
			_step[port][k] = 0


## FUN_8004bbc0: one frame (30 Hz) of the ports' patterns, sent to the pads.
static func step() -> void:
	for port in PORTS:
		var small := 0
		var large := 0
		for k in 2:
			if _id[port][k] == 0:
				continue
			var pat: Array = (A_PATTERNS if k == 0 else B_PATTERNS)[clampi(_id[port][k] - 1, 0, 2)]
			var e: Array = pat[_step[port][k]]
			small = e[0]
			large = e[1]
			_count[port][k] += 1
			if _count[port][k] >= e[2]:
				_step[port][k] += 1
				if _step[port][k] >= pat.size():
					_step[port][k] = 0
					if k == 0:
						_count[port][k] = 0
					else:
						_id[port][k] = 0
						small = 0
						large = 0
		_send(port, small, large)


## Everything off (the race's start, pause, end; the option turned off).
static func stop() -> void:
	_id = [[0, 0], [0, 0], [0, 0], [0, 0]]
	for port in PORTS:
		_send(port, 0, 0)


## The first port's motors last sent (tests).
static func output(port := 0) -> Vector2i:
	return _out[port]


static func _send(port: int, small: int, large: int) -> void:
	if not (enabled and active):
		small = 0
		large = 0
	var v := Vector2i(small, large)
	if v == _out[port]:
		return
	_out[port] = v
	var d: int = devices[port] if port < devices.size() else -2
	if d == -2:
		return
	for dev in (PadInput.solo_pads() if d == -1 else [d]):
		if WheelInput.owns(dev):
			continue
		sent += 1
		if v == Vector2i.ZERO:
			Input.stop_joy_vibration(dev)
		else:
			# the small motor (on / off) is the weak, high one; the large (0-255) the strong, low one
			Input.start_joy_vibration(dev, 1.0 if small else 0.0, large / 255.0, 0.0)
