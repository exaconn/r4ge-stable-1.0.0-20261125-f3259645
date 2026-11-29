## The LINK BATTLE menu (main menu > LINK BATTLE; the game's overlay 0667, its lobby FUN_80035334...): two machines,
## one player each, on the local network or the Internet (NetLink).
## - HOST A GAME: this machine waits for the other (its addresses shown: the local network's, the Internet's when
##   the router opened the port by UPnP); JOIN: a game heard on the local network, or an address typed in.
## - The lobby, in this order: COURSE, LAPS, STAGE (the cars' class, the Time Attack's: TimeAttackMenu.STAGES),
##   CAR, CARS (0-2 AI rivals), RIVALS' LEVEL, then START (the host) or READY (the guest). The host sets them all
##   (left / right) but the guest's car, the guest sees them as they come; each player chooses their car among the
##   stage's (the Time Attack menu's car page, CarChooser; a new stage takes both cars back); the guest says READY
##   once their car is chosen (choosing again takes it back); the host starts the race (NetRace) once both are.
## Up / down the line, left / right its value, A chooses, B goes back (leaves the game).
## The layout is scenes/net_menu.tscn (edited in the scene): %Box (the lines' frame; in the lobby it takes %LobbyBox's
## place), %Info, %LobbyMap, the players' cards %Card0-1 with their labels, %Row0-5, %InfoText, %Address, the Time
## Attack menu's car pages (%CarChoice, time_attack_menu.tscn).
class_name NetMenu
extends Control

signal back
## The race: course, laps, cars, level, each player's car (car, entry, paint, manual), this machine's player, the
## pads' delay.
signal start(cfg: Dictionary)
## R1 / L1 on the car page: the menus' next / previous song (Main._music_step)
signal music_next
signal music_prev

const SCENE := "res://scenes/net_menu.tscn"
const TEXT := Color(1, 1, 1)
const SOFT := Color(1.0, 0.94, 0.74)
const DIM := Color(0.6, 0.6, 0.6)
const CFG := "user://link.cfg"
const ROWS_MAX := 7
const REFRESH_MS := 250         # the ping, the games heard, the waiting dots
var link: NetLink
var page := "menu"              # menu, address, connecting, lobby
var row := 0
var laps := 3
var cars := 2
var level := 0
var stage := 0                  # the cars' class (TimeAttackMenu.STAGES index), the host's
var course_id := 1
var wins := [0, 0]
var my_car := {}                # {car, entry, paint, manual}
var their_car := {}
var my_ready := false           # the guest: READY said (their car chosen)
var their_ready := false        # the host: the guest's READY
var error := ""
var address := ""
var upnp := true                # the host asks the router to open its port (tests: off)
var _cars: Array = []
var _items: Array = []          # this page's lines: [text, action, enabled]
var _extra: Array[String] = []  # lines shown under them, not chosen (the guest: the host's settings)
var _rows: Array[Label] = []
var _box_home := Rect2()        # %Box's place on the pages other than the lobby (the scene's)
var _refresh_at := 0
var _keys_text := ""
var _layout_lobby := -1         # the layout the rows' fonts were set for (-1: none yet)

@onready var _ta: TimeAttackMenu = %CarChoice
@onready var _main: Control = %Main
@onready var _sub: Label = %Subtitle
@onready var _box: Control = %Box
@onready var _info_box: Control = %Info
@onready var _lobby_box: Control = %LobbyBox
@onready var _lobby_map: Control = %LobbyMap
@onready var _info: Label = %InfoText
@onready var _edit: LineEdit = %Address
@onready var _keys: KeysBar = %Keys
@onready var _glow: GlowLayer = %Glow


static func make() -> NetMenu:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_box_home = Rect2(_box.position, _box.size)
	for i in ROWS_MAX:
		var r := get_node_or_null("%%Row%d" % i) as Label
		if r == null:
			# (the scene's six; the seventh a copy of the last)
			r = (get_node("%Row5") as Label).duplicate()
			r.name = "Row%d" % i
			r.unique_name_in_owner = false
			get_node("%Row5").add_sibling(r)
		_rows.append(r)
	_edit.text_submitted.connect(func(_t: String): _connect_to(_edit.text))
	_ta.vs_title = "LINK BATTLE"
	_ta.back.connect(_close_ta)
	_ta.car_back.connect(_close_ta)
	_ta.start.connect(_on_car)
	_ta.music_next.connect(music_next.emit)
	_ta.music_prev.connect(music_prev.emit)
	_glow.draw_fn = _draw_glow
	# (the settings' and the map's frames: their outline alone, no grey behind)
	for b: Control in [_box, _lobby_map]:
		b.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var cf := ConfigFile.new()
	if cf.load(CFG) == OK:
		address = str(cf.get_value("link", "address", ""))


static func _rect(n: Control) -> Rect2:
	return Rect2(n.position, n.size)


## The cars list (Main's index.json), the first page; the link's events.
func setup(car_list: Array, manual_box := false) -> void:
	_ta.setup(car_list, manual_box)
	_cars = car_list
	if not link.connected.is_connected(_on_connected):
		link.connected.connect(_on_connected)
		link.disconnected.connect(_on_disconnected)
		link.message.connect(_on_message)
	_ta.visible = false
	_main.visible = true
	error = ""
	_show("menu")


## The car preview (OPTIONS: reflections, faces, anti-aliasing).
func picker() -> CarPicker:
	return _ta.picker()


## Back from a race: the lobby (or the first page, the link lost).
func show_lobby() -> void:
	_ta.visible = false
	_main.visible = true
	_show("lobby" if link.state == "connected" or (link.is_host and link.state == "listening") else "menu")


func _show(p: String) -> void:
	page = p
	row = 3 if p == "lobby" and not link.is_host else 0   # (the guest: their CAR)
	link.listen_lan(p == "menu")
	_edit.visible = p == "address"
	if p == "address":
		_edit.text = address
		MenuFont.focus.call_deferred(_edit)
		_edit.caret_column = address.length()
	else:
		_edit.release_focus()
	_refresh()


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or link == null:
		return
	link.poll()
	if Time.get_ticks_msec() >= _refresh_at and not _ta.visible:
		_refresh()


# --- the pages ----------------------------------------------------------------------------------------------------

func _refresh() -> void:
	_refresh_at = Time.get_ticks_msec() + REFRESH_MS
	_items = []
	_extra = []
	var info := PackedStringArray()
	match page:
		"menu":
			_sub.text = "2 PLAYERS  ·  LOCAL NETWORK / INTERNET"
			_items.append(["HOST A GAME", _host, true])
			for ip: String in link.games:
				var g: Dictionary = link.games[ip]
				_items.append(["JOIN  %s   (%s)" % [g["name"], ip], _connect_to.bind("%s:%d" % [ip, g["port"]]), true])
			_items.append(["JOIN BY ADDRESS…", _show.bind("address"), true])
			if error != "":
				info.append(error)
			info.append("The games hosted on the local network show above. Over the Internet, the host gives their "
					+ "address (shown once hosting) and the other player joins it by address.")
		"address":
			_sub.text = "JOIN BY ADDRESS"
			info.append("The host's address, and its port if not %d: a local network address (192.168.…), the " % NetLink.PORT
					+ "address on the Internet the host's lobby shows, a name, or an IPv6 address in brackets.")
		"connecting":
			_sub.text = "JOINING"
			info.append("Connecting to %s…" % address)
		"lobby":
			_lobby(info)
	_layout(page == "lobby")
	for i in ROWS_MAX:
		var l := _rows[i]
		if i >= _items.size():
			var e := i - _items.size()
			l.text = "   " + _extra[e] if e < _extra.size() else ""
			_ink(l, SOFT)
			continue
		var it: Array = _items[i]
		l.text = ("▶ " if i == row else "   ") + String(it[0])
		_ink(l, GlowLayer.colour(true) if i == row and it[2] else (TEXT if it[2] else DIM))
	_info.text = "\n".join(info)
	var keys := "Ⓐ connect   ·   Ⓑ back" if page == "address" else \
			"▲ ▼ choose   ·   ◀ ▶ change   ·   Ⓐ select   ·   Ⓑ %s" % ("leave" if page == "lobby" else "back")
	if keys != _keys_text:
		_keys_text = keys
		_keys.set_keys(keys)
	_glow.queue_redraw()


## A label's colour, only when it changes (an override lays the label out again, even with the same value).
static func _ink(l: Label, c: Color) -> void:
	if not l.has_theme_color_override("font_color") or l.get_theme_color("font_color") != c:
		l.add_theme_color_override("font_color", c)


## The lobby's layout (settings box, map, cards) or the other pages' (the lines, the text box under them).
func _layout(lobby: bool) -> void:
	var box := _rect(_lobby_box) if lobby else _box_home
	_box.position = box.position
	_box.size = box.size
	_info_box.visible = not lobby
	_info.visible = not lobby
	for n: Control in [_lobby_map, %Card0, %Card1]:
		n.visible = lobby
	if _layout_lobby != int(lobby):
		_layout_lobby = int(lobby)
		for i in ROWS_MAX:
			_rows[i].position = box.position + Vector2(32, (20 + i * 38) if lobby else (26 + i * 44))
			_rows[i].size.x = box.size.x - 64
			_rows[i].add_theme_font_size_override("font_size", 23 if lobby else 28)
	if lobby:
		_show_cards()


func _lobby(info: PackedStringArray) -> void:
	var on := link.state == "connected"
	var p1 := my_car if link.is_host else their_car
	var p2 := their_car if link.is_host else my_car
	var course: String = Race.COURSE_NAMES[clampi((course_id - 1) / 2, 0, 7)]
	var host := link.is_host
	var rivals := "no rival" if cars == 2 else "%d AI rival%s" % [cars - 2, "s" if cars > 3 else ""]
	var arrows := func(v: String): return "◀  %s  ▶" % v if host else v
	_items.append(["COURSE   %s" % arrows.call(course), null, host])
	_items.append(["LAPS   %s" % arrows.call(str(laps)), null, host])
	_items.append(["STAGE   %s" % arrows.call(TimeAttackMenu.STAGES[stage]), null, host])
	_items.append(["CAR   %s" % _car_name(my_car), _open_ta, on or host])
	_items.append(["CARS   %s" % arrows.call("%d   %s" % [cars, rivals]), null, host])
	_items.append(["RIVALS' LEVEL   %s" % arrows.call(str(level) if cars > 2 else "—"), null, host and cars > 2])
	if host:
		_sub.text = "HOSTING  ·  YOU ARE PLAYER 1"
		_items.append(["START THE RACE", _start, on and not my_car.is_empty() and not their_car.is_empty() and their_ready])
		if on:
			info.append("%s joined  ·  ping %d ms" % [link.remote_name, link.ping_ms()])
		else:
			info.append("Waiting for the other player…")
			var lan := NetLink.local_addresses()
			info.append("Local network: %s   (port %d)" % ["   ".join(lan) if not lan.is_empty() else "—", link.port])
			match link.upnp_status:
				"searching":
					info.append("Internet: asking the router to open the port (UPnP)…")
				"open":
					info.append("Internet: %s:%d   (the router opened the port)" % [link.public_ip, link.port])
				_:
					info.append("Internet: the router did not open the port (no UPnP): forward the UDP port %d " % link.port
							+ "to this machine in the router, then give your Internet address; or use a VPN "
							+ "(Tailscale, ZeroTier...) and its address.")
	else:
		_sub.text = "JOINED %s  ·  YOU ARE PLAYER 2" % link.remote_name
		_items.append(["READY" + ("   ✔" if my_ready else ""), _toggle_ready, on and not my_car.is_empty()])
		info.append("Connected  ·  ping %d ms  ·  the host starts the race" % link.ping_ms() if on else "Not connected")
	info.append("PLAYER 1  %s   ·   PLAYER 2  %s" % [_car_name(p1), _car_name(p2)])
	info.append("WON   PLAYER 1  %d   ·   PLAYER 2  %d" % wins)


## The players' cards (the lobby): player 1 (the host) on the left, player 2 on the right; their labels (%Role, then
## %Waiting, %Lan, %Internet, %Port while no one has joined, else %Name, %Car, %CarInfo, %State, %Right; k 0 / 1).
func _show_cards() -> void:
	var on := link.state == "connected"
	for k in 2:
		var mine := (k == 0) == link.is_host
		var car := my_car if mine else their_car
		var joined := on or mine
		var lb := func(nm: String) -> Label: return get_node("%%%s%d" % [nm, k])
		lb.call("Role").text = "PLAYER %d   ·   %s%s" % [k + 1, "HOST" if k == 0 else "GUEST", "   ·   YOU" if mine else ""]
		for nm in ["Waiting", "Lan", "Internet", "Port"]:
			lb.call(nm).visible = not joined
		for nm in ["Name", "Car", "CarInfo", "State", "Right"]:
			lb.call(nm).visible = joined
		if not joined:
			lb.call("Waiting").text = "WAITING FOR A PLAYER" + ".".repeat(1 + (Time.get_ticks_msec() / 400) % 3)
			var lan := NetLink.local_addresses()
			lb.call("Lan").text = "Local network:  %s" % (lan[0] if not lan.is_empty() else "—")
			lb.call("Internet").text = "Internet:  " + ("asking the router (UPnP)…" if link.upnp_status == "searching" else (
					"%s:%d" % [link.public_ip, link.port] if link.upnp_status == "open" else
					"forward UDP port %d to this machine, or use a VPN" % link.port))
			lb.call("Port").text = "Port %d" % link.port
			continue
		lb.call("Name").text = (link.player_name if mine else link.remote_name)
		var chosen := not car.is_empty()
		var cl: Label = lb.call("Car")
		cl.text = String(car["car"].get("name", car["entry"])) if chosen else "—"
		_ink(cl, TEXT if chosen else DIM)
		lb.call("CarInfo").visible = chosen
		if chosen:
			lb.call("CarInfo").text = "%s   ·   %s" % [car["car"]["maker"], TimeAttackMenu.gearbox_name(car["manual"])]
		# the host is ready with a car; the guest once they said READY
		var is_ready := chosen and (k == 0 or (my_ready if mine else their_ready))
		var st: Label = lb.call("State")
		st.text = "READY" if is_ready else ("CAR CHOSEN" if chosen else "CHOOSING A CAR…")
		_ink(st, GlowLayer.colour(true) if is_ready else SOFT)
		var right := "%d win%s" % [wins[k], "" if wins[k] == 1 else "s"]
		if not mine and on:
			right += "   ·   ping %d ms" % link.ping_ms()
		lb.call("Right").text = right


func _car_name(c: Dictionary) -> String:
	if c.is_empty():
		return "choosing…"
	return "%s%s" % [c["car"].get("name", c["entry"]), " (manual)" if c["manual"] else ""]


func _step(d: int) -> void:
	if page != "lobby" or not link.is_host:
		return
	match row:
		0:
			var ci := posmod(clampi((course_id - 1) / 2, 0, 7) + d, TimeAttackMenu.COURSES.size())
			course_id = TimeAttackMenu.COURSES[ci]
		1:
			laps = clampi(laps + d, 2, 9)
		2:
			stage = posmod(stage + d, TimeAttackMenu.STAGES.size())
			# (the cars chosen were the old stage's: both chosen again)
			my_car = {}
			their_car = {}
			their_ready = false
		4:
			cars = clampi(cars + d, 2, 4)
		5:
			if cars > 2:
				level = clampi(level + d, 0, 3)
		_:
			return
	_send_settings()
	_refresh()


# --- the actions --------------------------------------------------------------------------------------------------

func _host() -> void:
	var err := link.host_game(NetLink.PORT, upnp)
	if err != OK:
		error = "Could not host on the port %d (%s): is a game already hosted on this machine?" % [NetLink.PORT,
				error_string(err)]
		_refresh()
		return
	error = ""
	their_car = {}
	their_ready = false
	wins = [0, 0]
	_show("lobby")


func _connect_to(a: String) -> void:
	a = a.strip_edges()
	if a == "":
		return
	address = a
	var cf := ConfigFile.new()
	cf.load(CFG)
	cf.set_value("link", "address", a)
	cf.save(CFG)
	var err := link.join_game(a)
	if err != OK:
		error = "Cannot join %s (%s)." % [a, error_string(err)]
		_show("menu")
		return
	error = ""
	their_car = {}
	my_ready = false
	wins = [0, 0]
	_show("connecting")


func _on_connected() -> void:
	if link.is_host:
		_send_settings()
	if not my_car.is_empty():
		_send_car()
		if not link.is_host and my_ready:
			link.send(["ready", true])
	if page == "connecting" or page == "lobby":
		_show("lobby")


func _on_disconnected(reason: String) -> void:
	their_car = {}
	their_ready = false
	my_ready = false
	if link.is_host:
		error = ""
		if page == "lobby":
			_refresh()
		return
	error = "Disconnected: %s." % reason
	if _ta.visible:
		_close_ta()
	if is_visible_in_tree():
		_show("menu")


func _on_message(msg: Array) -> void:
	match msg[0]:
		"ready":
			if link.is_host and msg.size() >= 2:
				their_ready = bool(msg[1])
		"nocar":
			their_car = {}
			their_ready = false
		"car":
			if msg.size() >= 5:
				var c := _find_car(str(msg[1]))
				var entry := str(msg[2])
				# (a car entry: four digits, never more of a path)
				if not c.is_empty() and entry.length() == 4 and entry.lstrip("0123456789") == "" \
						and FileAccess.file_exists("res://data/cars/car_%s/car.json" % entry):
					their_car = {"car": c, "entry": entry, "paint": int(msg[3]), "manual": bool(msg[4])}
		"settings":
			if not link.is_host and msg.size() >= 5:
				course_id = clampi(int(msg[1]), 1, 15) | 1
				laps = clampi(int(msg[2]), 2, 9)
				cars = clampi(int(msg[3]), 2, 4)
				level = clampi(int(msg[4]), 0, 3)
				var st := clampi(int(msg[5]), 0, TimeAttackMenu.STAGES.size() - 1) if msg.size() >= 6 else 0
				if st != stage:
					# a new stage: this car chosen again among its cars
					stage = st
					if not my_car.is_empty():
						my_car = {}
						my_ready = false
						link.send(["nocar"])
						link.send(["ready", false])
		"start":
			if not link.is_host and msg.size() >= 6 and is_visible_in_tree() and not my_car.is_empty() \
					and not their_car.is_empty():
				course_id = clampi(int(msg[1]), 1, 15) | 1
				laps = clampi(int(msg[2]), 2, 9)
				cars = clampi(int(msg[3]), 2, 4)
				level = clampi(int(msg[4]), 0, 3)
				_launch(clampi(int(msg[5]), 1, 10))
	if page == "lobby" and not _ta.visible:
		_refresh()


func _find_car(entry: String) -> Dictionary:
	for c: Dictionary in _cars:
		if c["entry"] == entry:
			return c
	return {}


func _send_settings() -> void:
	link.send(["settings", course_id, laps, cars, level, stage])


func _send_car() -> void:
	link.send(["car", String(my_car["car"]["entry"]), my_car["entry"], my_car["paint"], my_car["manual"]])


## The Time Attack menu's car page (each player's car among the lobby's stage), B back to the lobby.
func _open_ta() -> void:
	_ta.vs_player = 1 if link.is_host else 2
	_ta.vs_laps = laps
	_ta.car_back_always = true
	_ta.course = clampi((course_id - 1) / 2, 0, 7)
	_ta.stage = stage
	_main.visible = false
	_keys.visible = false
	_ta.visible = true
	_ta.show_page(1)


func _close_ta() -> void:
	_ta.visible = false
	_main.visible = true
	_keys.visible = true
	_refresh()


func _on_car(_cid: int, car: Dictionary, entry: String, paint: int, manual: bool) -> void:
	my_car = {"car": car, "entry": entry, "paint": paint, "manual": manual}
	if not link.is_host and my_ready:
		my_ready = false   # (a car chosen again: READY to say again)
		link.send(["ready", false])
	_send_car()
	_close_ta()


## The guest's READY (their car chosen), said to the host, or taken back.
func _toggle_ready() -> void:
	if my_car.is_empty():
		return
	my_ready = not my_ready
	link.send(["ready", my_ready])
	_refresh()


func _start() -> void:
	var delay := link.pick_delay()
	link.send(["start", course_id, laps, cars, level, delay])
	_launch(delay)


func _launch(delay: int) -> void:
	var p1 := my_car if link.is_host else their_car
	var p2 := their_car if link.is_host else my_car
	start.emit({"course_id": course_id, "laps": laps, "cars": cars, "level": level, "p1": p1, "p2": p2,
			"local": 0 if link.is_host else 1, "delay": delay})


func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or not _main.visible:
		return
	var handled := true
	if page == "address":
		if ev.is_action_pressed("ui_cancel"):
			_show("menu")
		elif ev is InputEventJoypadButton and ev.is_action_pressed("ui_accept"):
			_connect_to(_edit.text)
		else:
			handled = false
	elif ev.is_action_pressed("ui_up", true):
		row = posmod(row - 1, maxi(_items.size(), 1))
		_refresh()
	elif ev.is_action_pressed("ui_down", true):
		row = posmod(row + 1, maxi(_items.size(), 1))
		_refresh()
	elif ev.is_action_pressed("ui_left", true):
		_step(-1)
	elif ev.is_action_pressed("ui_right", true):
		_step(1)
	elif ev.is_action_pressed("ui_accept"):
		if row < _items.size() and _items[row][2] and _items[row][1] is Callable:
			(_items[row][1] as Callable).call()
	elif ev.is_action_pressed("ui_cancel"):
		if page == "menu":
			link.listen_lan(false)
			back.emit()
		else:
			link.close()
			error = ""
			_show("menu")
	else:
		handled = false
	if handled:
		UiSound.cue_event(self, ev)   # (Main never hears the keys taken here)
		get_viewport().set_input_as_handled()


func _draw_glow(g: GlowLayer) -> void:
	if _main.visible and page == "lobby":
		g.outline(_rect(_lobby_box), false, 0.1)
		g.outline(_rect(_lobby_map), false, 0.5)
		CourseMap.draw(g, clampi((course_id - 1) / 2, 0, 7), _rect(_lobby_map))
		for k in 2:
			g.outline(_rect(get_node("%%Card%d" % k)), k == 0 and link.is_host or k == 1 and not link.is_host, 0.3 + k * 0.4)
	elif _main.visible:
		g.outline(_box_home, false, 0.1)
		g.outline(_rect(_info_box), false, 0.6)
