## Main menu > LINK BATTLE between two Godot processes on this machine (with display, `-- --notitle`), the host
## (--host) and the guest (--guest), started together:
## - the host: HOST A GAME (captured link_host_wait.png), the guest joined: the lobby in order COURSE (the next),
##   LAPS, STAGE (STAGE 2), CAR, CARS (3), RIVALS' LEVEL, START; its car (the car page, link_car_host.png), the
##   guest's car and READY come: captured link_lobby_host.png, START; the race (captured link_race_host.png 6 s in),
##   the pause and its EXIT 10 s in: back in the lobby, still connected.
## - the guest: the host's game in the LAN list (captured link_join.png; by address if not heard), JOIN, the host's
##   STAGE 2 come, CAR: the next car of the stage, READY (captured link_lobby_guest.png); the race
##   (link_race_guest.png); the host's pause (link_wait_guest.png), the host leaving: back in the lobby.
## godot --path godot_r4 -s res://tests/link_menu_test.gd -- --notitle --host   (and -- --notitle --guest)
extends SceneTree

const TestInput := preload("res://tests/test_input.gd")

var main: Node
var host := false
var n := 0
var step := 0
var wait := 0
var who := ""


func _initialize() -> void:
	host = OS.get_cmdline_user_args().has("--host")
	who = "host" if host else "guest"
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _physics_process(_d: float) -> bool:
	n += 1
	if n > 30 * 150:
		print(who, " timeout at step ", step)
		return true
	if wait > 0:
		wait -= 1
		return false
	var ts: TitleScreen = main.get("_title")
	if ts and step >= 1:
		# the mode's opening: A skips it
		if n % 20 == 0:
			TestInput.act("ui_accept")
		return false
	var net: NetMenu = main.get("_net")
	var link: NetLink = main.get("_link")
	if step == 0:
		if n == 5:
			main.call("_show_home")
		if n == 12:
			net.upnp = false
			(main.get("_home") as HomeMenu).buttons[HomeMenu.LINK_BATTLE].pressed.emit()
			wait = 20
			step = 1
		return false
	if host:
		return _host_step(net, link)
	return _guest_step(net, link)


func _host_step(net: NetMenu, link: NetLink) -> bool:
	match step:
		1:
			TestInput.act("ui_accept")            # HOST A GAME
			wait = 30
			step = 2
		2:
			_shot("link_host_wait.png")
			print("host: page %s  state %s" % [net.page, link.state])
			step = 3
		3:
			if link.state == "connected":
				print("host: %s joined, ping %d ms" % [link.remote_name, link.ping_ms()])
				TestInput.act("ui_right")         # COURSE: the next
				TestInput.act("ui_down")
				TestInput.act("ui_down")
				TestInput.act("ui_right")         # STAGE 2
				TestInput.act("ui_down")
				TestInput.act("ui_down")
				TestInput.act("ui_right")         # CARS 3
				TestInput.act("ui_up")
				TestInput.act("ui_accept")        # CAR: the car page
				wait = 40
				step = 4
		4:
			_shot("link_car_host.png")
			print("host car page: %s, %d cars listed (stage %s)" % [net.get("_ta").chooser.selected_car().get("name"),
					net.get("_ta").chooser.list.size(), TimeAttackMenu.STAGES[net.get("_ta").stage]])
			TestInput.act("ui_accept")            # the car
			wait = 20
			step = 6
		6:
			if not net.their_car.is_empty() and net.their_ready:
				wait = 20
				step = 7
		7:
			_shot("link_lobby_host.png")
			print("host lobby: course %d stage %s cars %d  mine %s  theirs %s ready %s  rows %s" % [net.course_id,
					TimeAttackMenu.STAGES[net.stage], net.cars, net.my_car["entry"], net.their_car["entry"], net.their_ready,
					net.get("_items").map(func(it): return String(it[0]).get_slice(" ", 0))])
			for i in 3:
				TestInput.act("ui_down")
			TestInput.act("ui_accept")            # START THE RACE
			wait = 10
			step = 8
		8:
			var r = main.get("_race")
			if r is NetRace and r.frame > 180 + 90:
				_shot("link_race_host.png")
				print("host race: local %d delay %d frame %d cars %d" % [r.local, r.delay, r.frame, r.ai.cars.size()])
				step = 9
		9:
			var r = main.get("_race")
			if r is NetRace and r.frame > 300 + 90:
				TestInput.hold(KEY_ESCAPE, true)
				wait = 3
				step = 10
		10:
			TestInput.hold(KEY_ESCAPE, false)
			wait = 60                    # the guest waits
			step = 11
		11:
			var r = main.get("_race")
			print("host: paused %s, checks %d desync %d" % [r.paused, r.checks, r.desync_frame])
			r.pause_sel = 2
			TestInput.act("ui_accept")            # EXIT
			wait = 40
			step = 12
		12:
			print("host back: race %s  lobby %s  page %s  link %s" % [main.get("_race"), net.visible, net.page, link.state])
			wait = 90                    # the guest's turn to come back
			step = 13
		13:
			return true
	return false


func _guest_step(net: NetMenu, link: NetLink) -> bool:
	match step:
		1:
			if not link.games.is_empty() or n > 30 * 12:
				wait = 5
				step = 2
		2:
			_shot("link_join.png")
			if link.games.is_empty():
				print("guest: no LAN game heard, by address")
				net.call("_connect_to", "127.0.0.1")
			else:
				print("guest: LAN games ", link.games.keys())
				TestInput.act("ui_down")          # the first game heard
				TestInput.act("ui_accept")
			step = 3
		3:
			if link.state == "connected" and net.page == "lobby" and net.stage == 1 and net.cars == 3:
				print("guest: connected to %s, the host's stage %s" % [link.remote_name, TimeAttackMenu.STAGES[net.stage]])
				wait = 20
				step = 4
		4:
			TestInput.act("ui_accept")            # CAR: the car page
			wait = 40
			step = 5
		5:
			TestInput.act("ui_down")              # the next car
			wait = 20
			step = 6
		6:
			TestInput.act("ui_accept")
			wait = 20
			step = 65
		65:
			for i in 3:
				TestInput.act("ui_down")
			TestInput.act("ui_accept")            # READY
			wait = 20
			step = 7
		7:
			_shot("link_lobby_guest.png")
			print("guest lobby: mine %s ready %s  course %d laps %d stage %s cars %d" % [net.my_car["entry"], net.my_ready,
					net.course_id, net.laps, TimeAttackMenu.STAGES[net.stage], net.cars])
			step = 8
		8:
			var r = main.get("_race")
			if r is NetRace and r.frame > 180 + 90:
				_shot("link_race_guest.png")
				print("guest race: local %d delay %d frame %d course %d P1 %s P2 %s" % [r.local, r.delay, r.frame,
						r.course_id, r.car_entry, r.car2_entry])
				step = 9
		9:
			var r = main.get("_race")
			if r is NetRace and r._stall > 20:
				_shot("link_wait_guest.png")
				print("guest: waiting, stalled %d ticks at frame %d" % [r._stall, r.frame])
				step = 10
		10:
			if main.get("_race") == null:
				wait = 10
				step = 11
		11:
			print("guest back: lobby %s  page %s  link %s" % [net.visible, net.page, link.state])
			return true
	return false
