## The code review's fixes (docs/review.md), each checked, headless: a damaged settings file copied aside and the
## saves through a temporary file (SafeConfig, #10 #11); a pedal resting at an end of its axis ignored by the menus,
## a stick counted at once (MenuStick, #6); a large sticker brought down (StickerList.read, #20); a saved season's
## values clamped (GpSeason.from_dict, #21); the disc image checked before the rebuild (R4Rebuild.open, #23: the lab's
## disc passes, a copy of its first 64 MB with a byte of R4.BIN changed is refused; skipped without the disc).
## A line "ok" or "FAIL" each; exit 1 on a failure.
## godot --headless --path godot_r4 -s res://tests/review_checks_test.gd
extends SceneTree

const SafeConfig := preload("res://scripts/safe_config.gd")

var fails := 0


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _initialize() -> void:
	_safe_config()
	_menu_stick()
	_sticker()
	_season()
	_disc()
	print("review checks: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func _user_files(prefix: String) -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(func(n: String): return n.begins_with(prefix))


func _safe_config() -> void:
	var path := "user://expected_error_review.cfg"   # (its parse error expected: run_suite.sh leaves it out)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("[a]\n\nx=1\ny=@@@\n\n[b]\n\nz=3\n")
	f.close()
	var cfg := SafeConfig.read(path)
	var copies := _user_files("expected_error_review.cfg.bad-")
	_check(copies.size() == 1 and FileAccess.get_file_as_string("user://" + copies[0]).contains("z=3"),
			"SafeConfig: a damaged file copied aside whole (%s)" % [copies])
	_check(cfg.get_value("a", "x", 0) == 1, "SafeConfig: what comes before the faulty line read")
	cfg.set_value("b", "z", 4)
	var err := SafeConfig.save(cfg, path)
	var back := ConfigFile.new()
	_check(err == OK and back.load(path) == OK and back.get_value("b", "z", 0) == 4
			and not FileAccess.file_exists(path + ".tmp"), "SafeConfig: saved through a temporary file, none left")
	SafeConfig.read(path)
	_check(_user_files("expected_error_review.cfg.bad-").size() == 1, "SafeConfig: a file read whole not copied")


func _menu_stick() -> void:
	var ms: Node = load("res://scripts/menu_stick.gd").new()
	var pedal: Array = ms.call("_new_state")
	pedal[4][-1] = true   # (as a connected device: a pedal resting at +1, pressed through 0 to -1, released)
	var seen := []
	for step: Array in [[1.0, 120], [0.1, 5], [-1.0, 30], [1.0, 60]]:
		seen.append(_axis_after(ms, pedal, step[0], step[1]))
	_check(seen == [0.0, 0.0, 0.0, 0.0], "MenuStick: a pedal resting at an end ignored (%s)" % [seen])
	var stick: Array = ms.call("_new_state")
	stick[4][-1] = true
	_axis_after(ms, stick, 0.0, 18)
	var pushed := _axis_after(ms, stick, 0.97, 1)
	_check(is_equal_approx(pushed, 0.97), "MenuStick: a stick resting at 0, then pushed: %.2f" % pushed)
	ms.free()


func _axis_after(ms: Node, st: Array, v: float, frames: int) -> float:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = JOY_AXIS_LEFT_Y
	e.axis_value = v
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	var out := 0.0
	for i in frames:
		out = ms.call("_axis", 0, st, JOY_AXIS_LEFT_Y, 1.0 / 60.0)
	return out


func _sticker() -> void:
	var img := Image.create(2000, 1000, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	var path := OS.get_user_data_dir().path_join("review_sticker.png")
	img.save_png(path)
	var t := StickerList.read(path)
	_check(t != null and t.get_size() == Vector2(256, 128), "StickerList: 2000 x 1000 read as %s" % [
			t.get_size() if t != null else Vector2.ZERO])


func _season() -> void:
	var s := GpSeason.from_dict({"team": 9, "maker": -2, "race": 12, "car": 40, "bracket": 7, "places": [1, 2],
			"tries": "x", "driven": [0, 99]})
	_check([s.team, s.maker, s.race, s.car, s.bracket] == [3, 0, 7, 18, 3] and s.places.size() == 8
			and s.tries == [3, 3, 3, 3, 3, 3, 3, 3] and s.driven == [0, 18],
			"GpSeason: out of range values clamped (team %d maker %d race %d car %d bracket %d)" % [s.team, s.maker,
			s.race, s.car, s.bracket])
	var a := GpSeason.new(2, 1)
	_check(GpSeason.from_dict(a.to_dict()).to_dict() == a.to_dict(), "GpSeason: a season saved and read back unchanged")


func _disc() -> void:
	var real := GameDisc.path()
	if real == "":
		print("skip the disc image's check: no disc")
		return
	var rb := R4Rebuild.new(OS.get_user_data_dir().path_join("rebuild_x"))
	_check(rb.open() and rb.error == "", "R4Rebuild: the lab's disc image accepted")
	# a copy of the disc's first 64 MB (its directory and the whole of R4.BIN, from sector 337), a byte of R4.BIN changed
	var copy := OS.get_user_data_dir().path_join("review_disc.bin")
	var src := FileAccess.open(real, FileAccess.READ)
	var dst := FileAccess.open(copy, FileAccess.WRITE)
	for i in 64:
		dst.store_buffer(src.get_buffer(1 << 20))
	src.close()
	dst.close()
	var off := (337 + 100) * 2352 + 24 + 10
	var rw := FileAccess.open(copy, FileAccess.READ_WRITE)
	rw.seek(off)
	var b := rw.get_8()
	rw.seek(off)
	rw.store_8(b ^ 0xff)
	rw.close()
	GameDisc._path = copy
	var bad := R4Rebuild.new(OS.get_user_data_dir().path_join("rebuild_x"))
	var opened := bad.open()
	_check(not opened and bad.error.contains("damaged"), "R4Rebuild: a damaged copy refused (%s)" % bad.error)
	GameDisc._path = real
	DirAccess.remove_absolute(copy)
