## The LINK BATTLE's connection (game mode 4, the link cable: FUN_80035334... exchange both consoles' pads each
## frame through the buffers 0x800ad6c8, the frame counter _DAT_800ac760, and each console runs the whole race).
## Here the cable is UDP through ENet: one host, one guest, on the local network or the Internet (the host's port
## opened by UPnP when its router allows it, or by hand).
## - Messages (`message`, channel 0, reliable): the lobby (hello, the cars, the settings, start), the race's pause,
##   leave and checksums.
## - The pads (channel 1, unreliable): each frame's 5 bytes (steer, throttle, brake, flags, the view button) for the
##   frame `delay` frames ahead; each packet carries every frame the other side has not acknowledged, a lost packet
##   costs nothing. Sent at once (flush): the next poll would be a tick later, a frame of the delay lost. Each packet
##   also says this side's reserve, so that the two can share theirs (NetRace._physics_process).
## - The LAN games: the host sends a beacon every second by broadcast (BEACON_PORT), `games` lists those heard.
## Not in the game: the network itself, the beacon, UPnP.
class_name NetLink
extends RefCounted

signal connected
signal disconnected(reason: String)
signal message(msg: Array)

const PORT := 24540
const BEACON_PORT := 24541
const VERSION := 3            # the protocol's (3: the hello carries the build, build_id)
const MAGIC := "R4LINK"
const CH_MSG := 0
const CH_PAD := 1
const MAX_SEND := 64          # the pads' frames in one packet at most
const NEUTRAL := [0, 0, 0, 0x20, 0]

var host: ENetConnection
var peer: ENetPacketPeer
var is_host := false
var state := "idle"           # idle, listening, connecting, connected
var port := PORT
var player_name := ""
var remote_name := ""
var upnp_status := ""         # the host's port on the Internet: "", "searching", "open", "failed"
var public_ip := ""
var games := {}               # the LAN games heard: ip -> {name, port, busy, seen (ms)}
var _resolve := -1            # join_game: the host name being resolved (IP's queue item), -1 none
var _resolve_port := 0

# the race's pads (begin_race): frame -> PackedByteArray(5)
var local_pads := {}
var remote_pads := {}
var remote_last := 0          # the other side's pads held, frames 1..remote_last
var remote_ack := 0           # the other side holds ours up to this frame
var local_last := 0           # ours made up to this frame
var played := 0               # the frames this side has run (NetRace)
var remote_reserve := 0       # the other side's pads it holds beyond its next frame, as it last said

var _beacon: PacketPeerUDP
var _beacon_next := 0
var _listen: PacketPeerUDP
var _upnp: UPNP
var _upnp_thread: Thread
var _upnp_port := 0
var _upnp_gen := 0            # the hosting the UPnP thread asks for (close: a new one; an older thread's answer undone)
var _old_threads: Array[Thread] = []   # UPnP threads still asking the router after close (joined by poll)


## Player 1's name (Main._names_changed) when there is one: not the computer's login name, which the host's beacon
## would have sent to the whole LAN.
func _init() -> void:
	player_name = "PLAYER"


## The build: the commit the release was made from (res://build_id.txt, written by the CI before the export), "dev"
## without it (the editor, a build of one's own). Both machines must run the same: each runs the whole race, and any
## change between two versions (the physics, the AI, the data) sends the races apart. Shown on the main menu too.
static func build_id() -> String:
	if not _build_read:
		_build_read = true
		if FileAccess.file_exists("res://build_id.txt"):
			_build = FileAccess.get_file_as_string("res://build_id.txt").strip_edges().left(40)
		if _build == "":
			_build = "dev"
	return _build


static var _build := ""
static var _build_read := false


## Host a game on `p`: listen, the beacon, the port opened by UPnP (in a thread: the router's answer takes seconds).
func host_game(p := PORT, upnp := true) -> Error:
	close()
	port = p
	host = ENetConnection.new()
	var err := host.create_host_bound("*", port, 1, 2)
	if err != OK:
		host = null
		return err
	is_host = true
	state = "listening"
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address("255.255.255.255", BEACON_PORT)
	_beacon_next = 0
	if upnp:
		upnp_status = "searching"
		_upnp_thread = Thread.new()
		_upnp_thread.start(_upnp_open.bind(port, _upnp_gen))
	return OK


## Join the game at `address` ("host", "host:port", "[ipv6]:port").
func join_game(address: String) -> Error:
	close()
	var a := address.strip_edges()
	var p := PORT
	if a.begins_with("["):
		var e := a.find("]")
		if e < 0:
			return ERR_INVALID_PARAMETER
		if a.substr(e + 1).begins_with(":"):
			p = int(a.substr(e + 2))
		a = a.substr(1, e - 1)
	elif a.count(":") == 1:
		p = int(a.get_slice(":", 1))
		a = a.get_slice(":", 0)
	if a == "" or p <= 0 or p > 65535:
		return ERR_INVALID_PARAMETER
	if not a.is_valid_ip_address():
		# a host name: resolved by IP's own thread (resolve_hostname on this one froze the lobby for seconds with a slow
		# or absent DNS), the connection made by poll once it is
		_resolve = IP.resolve_hostname_queue_item(a)
		_resolve_port = p
		is_host = false
		port = p
		state = "connecting"
		return OK
	return _connect(a, p)


func _connect(a: String, p: int) -> Error:
	host = ENetConnection.new()
	var err := host.create_host(1, 2)
	if err != OK:
		host = null
		return err
	peer = host.connect_to_host(a, p, 2)
	if peer == null:
		host.destroy()
		host = null
		return ERR_CANT_CONNECT
	peer.set_timeout(32, 4000, 10000)
	is_host = false
	port = p
	state = "connecting"
	return OK


## Leave: the other side told, the port mapping removed. A UPnP request still running is not waited for (the router's
## answer takes seconds: the menu froze that long when left right after hosting), its mapping undone when it comes;
## `wait` (quitting the game): waited for.
func close(wait := false) -> void:
	if peer and state == "connected":
		send(["leave"])
		peer.peer_disconnect_later()
		host.flush()
	if host:
		host.destroy()
	host = null
	peer = null
	state = "idle"
	remote_name = ""
	if _resolve >= 0:
		IP.erase_resolve_item(_resolve)
		_resolve = -1
	_beacon = null
	_upnp_gen += 1
	if _upnp_thread:
		_old_threads.append(_upnp_thread)
		_upnp_thread = null
	_join_threads(wait)
	if _upnp and _upnp_port > 0:
		_upnp.delete_port_mapping(_upnp_port, "UDP")
	_upnp = null
	_upnp_port = 0
	upnp_status = ""
	public_ip = ""


## The LAN's games: listen for the hosts' beacons (the join page).
func listen_lan(on: bool) -> void:
	if not on:
		if _listen:
			_listen.close()
		_listen = null
		return
	if _listen:
		return
	games.clear()
	_listen = PacketPeerUDP.new()
	if _listen.bind(BEACON_PORT) != OK:
		_listen = null


## The UPnP threads over (all of them: `wait`) joined.
func _join_threads(wait := false) -> void:
	for t in _old_threads.duplicate():
		if wait or not t.is_alive():
			t.wait_to_finish()
			_old_threads.erase(t)


## Once a tick: the connection's events, the messages, the pads, the beacon.
func poll() -> void:
	_join_threads()
	_poll_lan()
	if _resolve >= 0:
		var st := IP.get_resolve_item_status(_resolve)
		if st == IP.RESOLVER_STATUS_WAITING:
			return
		var a := IP.get_resolve_item_address(_resolve) if st == IP.RESOLVER_STATUS_DONE else ""
		IP.erase_resolve_item(_resolve)
		_resolve = -1
		if a == "" or _connect(a, _resolve_port) != OK:
			_lost("the host's address could not be found" if a == "" else "cannot connect")
			return
	if host == null:
		return
	if is_host and state == "listening" and _beacon and Time.get_ticks_msec() >= _beacon_next:
		_beacon_next = Time.get_ticks_msec() + 1000
		_beacon.put_packet(var_to_bytes([MAGIC, VERSION, player_name, port]))
	while host:
		var ev := host.service()
		var t: int = ev[0]
		if t == ENetConnection.EVENT_NONE:
			break
		if t == ENetConnection.EVENT_ERROR:
			_lost("network error")
			break
		var from: ENetPacketPeer = ev[1]
		match t:
			ENetConnection.EVENT_CONNECT:
				if is_host and peer != null and from != peer:
					from.peer_disconnect()      # one guest
					continue
				peer = from
				peer.set_timeout(32, 4000, 10000)
				if not is_host:
					send(["hello", VERSION, player_name, build_id()])
				# the host waits for the hello
			ENetConnection.EVENT_DISCONNECT:
				if from == peer:
					_lost("the other player left" if state == "connected" else "no answer")
			ENetConnection.EVENT_RECEIVE:
				if from != peer:
					continue
				var data := from.get_packet()
				var msg: Variant = bytes_to_var(data)
				if msg is Array and not (msg as Array).is_empty() and msg[0] is String:
					_receive(msg, ev[3])


func _lost(reason: String) -> void:
	var was := state
	peer = null
	remote_name = ""
	if is_host and host:
		state = "listening"
	else:
		if host:
			host.destroy()
		host = null
		state = "idle"
	if was == "connected" or was == "connecting":
		disconnected.emit(reason)


func _receive(msg: Array, channel: int) -> void:
	var kind: String = msg[0]
	if channel == CH_PAD:
		if kind == "pad" and msg.size() == 5:
			_receive_pads(int(msg[1]), int(msg[2]), msg[3])
			remote_reserve = int(msg[4])
		return
	match kind:
		"hello":
			if not is_host or msg.size() < 3:
				return
			if int(msg[1]) != VERSION:
				send(["refuse", "a different version of the game"])
				peer.peer_disconnect_later()
				return
			var theirs := str(msg[3]) if msg.size() > 3 else "?"
			if theirs != build_id():
				send(["refuse", "a different version of the game (%s here, %s there)" % [build_id(), theirs]])
				peer.peer_disconnect_later()
				return
			remote_name = str(msg[2]).left(12)
			state = "connected"
			send(["welcome", VERSION, player_name])
			connected.emit()
		"welcome":
			if is_host or msg.size() < 3:
				return
			remote_name = str(msg[2]).left(12)
			state = "connected"
			connected.emit()
		"refuse":
			_lost(str(msg[1]) if msg.size() > 1 else "refused")
		"leave":
			_lost("the other player left")
		_:
			message.emit(msg)


## A message on the reliable channel.
func send(msg: Array) -> void:
	if peer:
		peer.send(CH_MSG, var_to_bytes(msg), ENetPacketPeer.FLAG_RELIABLE)


## The round trip to the other side (ms).
func ping_ms() -> int:
	if peer == null:
		return -1
	return int(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


## The pads' delay for this connection: half the round trip in frames, and one for the jitter (2 at least).
func pick_delay() -> int:
	return clampi(ceili(maxf(ping_ms(), 0.0) * 0.5 / (1000.0 / 30.0)) + 1, 2, 10)


# --- the race's pads ----------------------------------------------------------------------------------------------

## A new race: no pads, ours for the first `delay` frames neutral (the frames before the first ones read).
func begin_race(delay: int) -> void:
	local_pads.clear()
	remote_pads.clear()
	remote_last = 0
	remote_ack = 0
	local_last = 0
	played = 0
	remote_reserve = 0
	for f in delay:
		add_local(PackedByteArray(NEUTRAL))


## Our pad of the next frame (local_last + 1), sent.
func add_local(b: PackedByteArray) -> void:
	local_last += 1
	local_pads[local_last] = b
	send_pads()


## Every pad of ours the other side has not acknowledged, with what we hold of its.
func send_pads() -> void:
	if peer == null or local_last <= remote_ack:
		return
	var first := maxi(remote_ack + 1, local_last - MAX_SEND + 1)
	var data := PackedByteArray()
	for f in range(first, local_last + 1):
		data.append_array(local_pads[f])
	peer.send(CH_PAD, var_to_bytes(["pad", remote_last, first, data, remote_last - played - 1]), 0)
	host.flush()


func _receive_pads(ack: int, first: int, data: Variant) -> void:
	if not data is PackedByteArray or (data as PackedByteArray).size() % 5 != 0 or first < 1:
		return
	if ack > remote_ack:
		for f in range(remote_ack + 1, mini(ack, local_last) + 1):
			local_pads.erase(f - 600)    # kept 20 s back (the checks)
		remote_ack = mini(ack, local_last)
	var d := data as PackedByteArray
	for i in d.size() / 5:
		var f := first + i
		if f == remote_last + 1:
			remote_pads[f] = d.slice(i * 5, i * 5 + 5)
			remote_last = f
	remote_pads.erase(remote_last - 600)


func has_frame(f: int) -> bool:
	return remote_last >= f and local_last >= f


# --- the LAN and the Internet -------------------------------------------------------------------------------------

func _poll_lan() -> void:
	if _listen == null:
		return
	while _listen.get_available_packet_count() > 0:
		var data := _listen.get_packet()
		var ip := _listen.get_packet_ip()
		var b: Variant = bytes_to_var(data)
		if b is Array and (b as Array).size() >= 4 and b[0] == MAGIC and int(b[1]) == VERSION:
			games[ip] = {"name": str(b[2]).left(12), "port": int(b[3]), "seen": Time.get_ticks_msec()}
	for ip in games.keys():
		if Time.get_ticks_msec() - int(games[ip]["seen"]) > 3500:
			games.erase(ip)


## The thread: the router asked to open the port (UPnP), and our address on the Internet.
func _upnp_open(p: int, gen: int) -> void:
	var u := UPNP.new()
	var ok := false
	var ip := ""
	if u.discover(2000, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() \
			and u.get_gateway().is_valid_gateway():
		ok = u.add_port_mapping(p, p, "R4GE link", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS
		ip = u.query_external_address()
	_upnp_done.call_deferred(u, ok, ip, p, gen)


func _upnp_done(u: UPNP, ok: bool, ip: String, p: int, gen: int) -> void:
	if host == null or not is_host or gen != _upnp_gen:
		if ok:
			u.delete_port_mapping(p, "UDP")
		return
	_upnp = u
	_upnp_port = p if ok else 0
	upnp_status = "open" if ok else "failed"
	public_ip = ip


## This machine's addresses on the local network (IPv4, then the global IPv6 ones).
static func local_addresses() -> Array[String]:
	var v4: Array[String] = []
	var v6: Array[String] = []
	for a: String in IP.get_local_addresses():
		if a.begins_with("127.") or a == "::1" or a.begins_with("fe80") or a.begins_with("169.254."):
			continue
		if a.contains(":"):
			if a.begins_with("2") or a.begins_with("3"):
				v6.append(a)
		else:
			v4.append(a)
	# the home networks' first (192.168, 10), the others (172.16-31: often a virtual machine's or Docker's) after
	v4.sort_custom(func(x: String, y: String) -> bool: return _rank(x) < _rank(y))
	return v4 + v6


static func _rank(a: String) -> int:
	return 0 if a.begins_with("192.168.") else (1 if a.begins_with("10.") else 2)
