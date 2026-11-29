## Time attack MODE BEST LAP (Race.best_lap_mode; with display): a demo race on HELTER SKELTER, laps without end
## (laps() 999), driven past the third lap by the demo pilot; the lap record set slow first (user://records.cfg:
## 9'00"000) so that the first lap beats it: kept at once (_save_best_lap: the file's lap, the race total untouched),
## the race not finished (state 2) after lap 3; the top 10 of BEST LAP (Race.top_records "lap") this run's best lap once. The HUD at lap 4 pictured: modern (best_lap_modern.png: LAP 4, no
## "/n"), or `--classic` (best_lap_classic.png: the last three laps, the lap record).
## godot --path godot_r4 -s res://tests/best_lap_test.gd -- [--classic]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var fails := 0
var shot := 0


func _initialize() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ta", "lap_0", 540000)
	cfg.set_value("ta", "total_0", 1234567)
	cfg.save(Race.RECORDS)
	if OS.get_cmdline_user_args().has("--classic"):
		RaceHud.style = "classic"
	race = Race.new()
	race.course_id = 1
	race.demo = true
	race.best_lap_mode = true
	root.add_child(race)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _save(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _physics_process(_d: float) -> bool:
	n += 1
	if n == 5:
		_check("laps %d" % race.laps(), race.laps() == Race.BEST_LAP_LAPS)
	if race.lap >= 4 and shot == 0:
		shot = n
		var cfg := ConfigFile.new()
		cfg.load(Race.RECORDS)
		var lap_ms := int(cfg.get_value("ta", "lap_0", -1))
		_check("after lap 3: state %d (racing), lap times %s" % [race.state, race.lap_times], race.state == 2)
		_check("lap record kept %d ms (best lap %d ms), race total untouched %d" % [lap_ms,
				Race.game_ms(race.best_lap), int(cfg.get_value("ta", "total_0", -1))],
				lap_ms == Race.game_ms(race.best_lap) and int(cfg.get_value("ta", "total_0", -1)) == 1234567)
		# the top 10 of BEST LAP: this run's best lap once (its entry replaced as it improved)
		var top := Race.top_records("lap", 0)
		_check("top 10 (lap): %s" % [top], top.size() == 1 and int(top[0][0]) == Race.game_ms(race.best_lap))
	if shot > 0 and n == shot + 20:
		_save("best_lap_%s.png" % RaceHud.style)
		print("FAILS %d" % fails)
		TestExit.finish(self, 1 if fails else 0)
	return TestExit.end(self, n > 60000)
