## The LINK BATTLE (NetRace, NetLink) between two Godot processes on this machine, without the menus: the host
## (--host) and the guest (--guest) connect on 127.0.0.1, the host sends the race, both drive on the autopilot
## (NetRace.auto_drive), HELTER SKELTER, 2 laps, 3 cars (1 rival, level 2). The guest stalls now and then (--lag: a
## 150 ms hiccup every few seconds). Each prints its winner, its last frame, the checksums compared and found the
## same, the frames out of sync (none: -1) and the ticks spent waiting.
## Both stuck (the race's frame still for 8 s of the clock): the link's state printed (frames sent, received, acknowledged)
## and out with 1, not after the 300 s limit.
## godot --headless --path godot_r4 -s res://tests/link_test.gd -- --host [--port=N]   (and, at once, -- --guest)
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var link := NetLink.new()
var race: NetRace
var host := false
var lag := false
var n := 0
var done := false
var port := 24590
var _last_frame := -1
var _last_move := 0
var _printed := -1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	host = args.has("--host")
	lag = args.has("--lag")
	for a in args:
		if a.begins_with("--port="):
			port = int(a.substr(7))
	link.message.connect(_on_message)
	link.connected.connect(func():
		print("connected to ", link.remote_name)
		if host:
			var delay := link.pick_delay()
			link.send(["start", delay])
			_start(delay))
	link.disconnected.connect(func(r): print("disconnected: ", r))
	var err := link.host_game(port, false) if host else link.join_game("127.0.0.1:%d" % port)
	print("host" if host else "guest", " ", error_string(err))


func _on_message(msg: Array) -> void:
	if msg[0] == "start" and not host and race == null:
		_start(int(msg[1]))


func _start(delay: int) -> void:
	race = NetRace.new()
	race.link = link
	race.local = 0 if host else 1
	race.delay = delay
	race.auto_drive = true
	race.course_id = 1
	race.car_entry = "0018"
	race.car2_entry = "0058"
	race.vs_laps = 2
	race.vs_cars = 3
	race.vs_level = 2
	race.vs_finished.connect(func(w):
		print("RESULT %s: winner player %d frame %d checks %d desync %d stalls %d delay %d" % ["host" if host else "guest",
				w + 1, race.frame, race.checks, race.desync_frame, race.stalls, delay])
		done = true)
	root.add_child(race)
	print("race started, delay ", delay)


func _physics_process(_d: float) -> bool:
	n += 1
	if race == null:
		link.poll()
		# the other process given 20 s of the clock (not ticks: they run faster than real time with --fixed-fps)
		if Time.get_ticks_msec() > 20000:
			print("FAILED %s: no race after 20 s" % ("host" if host else "guest"))
			TestExit.finish(self, 1)
		return false
	if lag and not host and n % 97 == 0:
		OS.delay_msec(150)
	# stuck: the race's frame still for 8 s of the clock (lockstep both waiting): the link's state, then out
	if race.frame != _last_frame:
		_last_frame = race.frame
		_last_move = Time.get_ticks_msec()
	elif not done and Time.get_ticks_msec() - _last_move > 8000:
		print("FAILED %s: stuck at frame %d state %d: local_last %d remote_last %d remote_ack %d played %d delay %d paused %s leaving %d remote_reserve %d link %s" % [
				"host" if host else "guest", race.frame, race.state, link.local_last, link.remote_last, link.remote_ack,
				link.played, race.delay, race.paused, race.get("_leaving"), link.remote_reserve, link.state])
		TestExit.finish(self, 1)
		return false
	if n % 900 == 0 and race.frame != _printed:
		_printed = race.frame
		print("%s t %ds: frame %d state %d P1 lap %d P2 lap %d checks %d stalls %d" % ["host" if host else "guest", n / 30,
				race.frame, race.state, race.lap, race.lap2, race.checks, race.stalls])
	if done:
		link.close()
	# (the clock again: in lockstep the ticks run on while one side waits for the other)
	if not done and Time.get_ticks_msec() > 300000:
		print("FAILED %s: the race not over after 300 s" % ("host" if host else "guest"))
		TestExit.finish(self, 1)
	return TestExit.end(self, done)
