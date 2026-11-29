## OPTIONS > Benchmark's split screen scene (not in the game; BenchmarkRace.SCENES, a scene with "players"): a VS
## BATTLE of four players, the screen in four (VsRace), each player's car driven by a BenchPilot of its own (as
## BenchmarkRace's: no wall, round the others; the pads not read) and the AI rivals of the scene's "rivals" (the
## course's first Grand Prix setup's records, 1 to 4: the VS setups' records past the second do not drive; no start
## boost), the chase views; each car painted as BenchmarkRace's (PAINT_TARGETS). Measured as
## BenchmarkRace from GO to the first car over the finish line (BenchmarkRace.Frames, figures); `finished` gives the
## stats and the race ends there.
class_name BenchmarkVsRace
extends VsRace

signal finished(stats: Dictionary)

var scene := 0
var frames := BenchmarkRace.Frames.new()
var pilots: Array[BenchPilot] = []
var _done := false


## Before the race is added: the scene's course, players' cars and rivals.
func setup(k: int) -> void:
	scene = k
	var s: Dictionary = BenchmarkRace.SCENES[k]
	var players_: Array = s["players"]
	course_id = int(s["course"])
	car_entry = players_[0]
	car2_entry = players_[1]
	for e: String in players_.slice(2):
		var st := VsRace.Seat.new()
		st.entry = e
		more.append(st)
	vs_cars = players_.size() + (s["rivals"] as Array).size()
	vs_laps = int(s["laps"])
	demo = false
	start_in_car = false
	chase_back = 0
	music_track = "auto"
	replay_track = ""


func scene_name() -> String:
	return BenchmarkRace.SCENES[scene]["name"]


## The rivals driven by the course's first Grand Prix setup (WONDERHILL: top speeds 1022, 986, 949, 920, about the
## pilots' pace; the VS level 3 setup's two rivals, 1606, lapped the players and its others stood still).
func _ai_setup() -> Dictionary:
	return course_json["ai"]["gp_setups"][0]


func _records_mode() -> String:
	return ""   # (no records)


func _pick_rival_models() -> Array:
	var out := []
	for e: String in BenchmarkRace.SCENES[scene]["rivals"]:
		out.append([JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/car_%s/car.json" % e)), e])
	return out


## Every car a colour of its own (the players' first, then the rivals').
func _build_car() -> void:
	var used := {}
	car_paint = BenchmarkRace._paint_for(car_json, 0, used)
	car2_paint = BenchmarkRace._paint_for(car2_json, 1, used)
	for i in more.size():
		more[i].paint = BenchmarkRace._paint_for(more[i].json, 2 + i, used)
	super._build_car()
	for k in rival_views.size():
		rival_views[k].set_paint(BenchmarkRace._paint_for(rival_models[k][0], players() + k, used))


func restart() -> void:
	super.restart()
	if ai:
		for r: RivalCar in ai.rivals:
			r.ramp_t = 0
	pilots.clear()
	for i in players():
		pilots.append(BenchPilot.new())
	frames.clear()
	_done = false


## The players' cars (player 1, 2, 3, 4).
func player_cars() -> Array[CarPhysics]:
	var out: Array[CarPhysics] = [car, car2]
	for st in more:
		out.append(st.car)
	return out


## Each player's BenchPilot in place of its pad (read before: its buttons ignored), from GO to the finish; the
## others it drives round: the other players and the rivals.
func _end_frame(_view1: bool, _view2: bool) -> void:
	if state >= 2 and state < 4:
		var cars := player_cars()
		var all: Array = cars + ai.rivals
		for i in cars.size():
			pilots[i].drive(cars[i], all.filter(func(x): return x != cars[i]))
	elif state < 2:
		for c in player_cars():
			c.in_steer = 0
			c.in_thr = 0
			c.in_brk = 0
	super._end_frame(false, false)


func _process(delta: float) -> void:
	super._process(delta)
	if _done or paused:
		frames.step(false)
		return
	if state >= 2 and state < 4:
		frames.step(true)
	elif state >= 4:
		_done = true
		finished.emit(BenchmarkRace.figures(self, frames, scene_name()))
