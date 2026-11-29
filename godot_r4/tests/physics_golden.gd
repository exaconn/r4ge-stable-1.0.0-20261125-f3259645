## The cars' physics and AI against a recorded reference (the native module's port, tools/build_native.sh, must give
## the GDScript's results exactly): every state variable of CarPhysics / RivalCar (read from their sources) of every
## car, every tick, on three runs: two Grand Prix demonstrations (WONDERHILL, HELTER SKELTER: the AI and the rivals'
## physics) and a VS BATTLE on the autopilot (the driven cars' physics). Per tick a hash per car; every 50 ticks every
## value kept too, for finding where a difference starts.
##   godot --path godot_r4 -s res://tests/physics_golden.gd -- --record   (writes tests/data/physics_golden.json)
##   godot --path godot_r4 -s res://tests/physics_golden.gd               (compares; exit 1 on a difference)
extends SceneTree

const FILE := "res://tests/data/physics_golden.json"
const FIELDS := "res://tests/data/physics_golden_fields.json"
const TICKS := 1200
const RUNS := [["gp", 9], ["gp", 1], ["vs", 3]]

var record := false
var run := -1
var race: Race
var n := 0
var fields: Array[String] = []
var car_fields := 0      # fields[0, car_fields): CarPhysics's, the rest RivalCar's
var out := {}            # run -> {"hash": [[per car per tick]], "full": {tick: [per car {field: value}]}}
var golden := {}
var bad := 0


func _initialize() -> void:
	record = OS.get_cmdline_user_args().has("--record")
	# the fields of CarPhysics then RivalCar, as their GDScript declared them before the native port
	var fl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIELDS))
	for k: String in fl["car"]:
		fields.append(k)
	car_fields = fields.size()
	for k: String in fl["rival"]:
		if not k in fields:
			fields.append(k)
	if not record:
		golden = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	_next()


func _next() -> void:
	if race:
		race.queue_free()
		race = null
	run += 1
	if run >= RUNS.size():
		_finish()
		return
	var r: Array = RUNS[run]
	if r[0] == "gp":
		race = Race.new()
		race.grand_prix = true
	else:
		var v := VsRace.new()
		v.car_entry = "0018"
		v.car2_entry = "0058"
		v.vs_cars = 4
		v.vs_level = 2
		race = v
	race.course_id = r[1]
	race.demo = true
	root.add_child(race)
	n = 0
	out[str(run)] = {"hash": [], "full": {}}


static func _val(v: Variant) -> Variant:
	if v is PackedInt32Array or v is PackedFloat32Array or v is Array:
		return Array(v).map(func(x): return _val(x))
	if v is Vector3i or v is Vector2i or v is Vector3 or v is Vector2:
		return str(v)
	if v is Object:
		return "obj"
	return v


func _state(c: Object) -> Dictionary:
	var d := {}
	var nf := fields.size() if c is RivalCar else car_fields
	for i in nf:
		var k := fields[i]
		d[k] = _val(c.get(k))
	return d


func _physics_process(_d: float) -> bool:
	if race == null or race.ai == null or race.state < 1:
		return false
	n += 1
	var cars: Array = race.ai.cars
	var hs := []
	var full := []
	for c: Object in cars:
		var st := _state(c)
		hs.append(hash(JSON.stringify(st)))
		if n % 50 == 0:
			full.append(st)
	var o: Dictionary = out[str(run)]
	o["hash"].append(hs)
	if n % 50 == 0:
		o["full"][str(n)] = full
	if not record:
		var g: Dictionary = golden[str(run)]
		var gh: Array = g["hash"][n - 1] if n - 1 < g["hash"].size() else []
		if bad == 0 and str(gh.map(func(x): return int(x))) != str(hs):
			bad = n
			print("GOLDEN run %d (%s %d): first difference at tick %d" % [run, RUNS[run][0], RUNS[run][1], n])
			for i in hs.size():
				if i >= gh.size() or int(gh[i]) != int(hs[i]):
					print("  car %d differs" % i)
			# the nearest full dump at or after the difference, its differing fields
			var t := ((n + 49) / 50) * 50
			print("  (fields at tick %d: run the comparison to see them)" % t)
		if bad > 0 and n % 50 == 0 and n >= bad and n < bad + 50:
			var gf: Array = g["full"].get(str(n), [])
			for i in mini(full.size(), gf.size()):
				for k in full[i]:
					# (both through JSON: its numbers come back as floats)
					if JSON.stringify(JSON.parse_string(JSON.stringify(full[i][k]))) != JSON.stringify(gf[i].get(k)):
						print("  tick %d car %d %s: %s, reference %s" % [n, i, k, str(full[i][k]).left(120), str(gf[i].get(k)).left(120)])
	if n >= TICKS:
		_next()
	return false


func _finish() -> void:
	if record:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/data"))
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(JSON.stringify(out))
		f.close()
		print("GOLDEN recorded: %d runs, %d fields" % [RUNS.size(), fields.size()])
		quit(0)
		return
	print("GOLDEN %s (%d fields)" % ["identical" if bad == 0 else "DIFFERENT", fields.size()])
	quit(0 if bad == 0 else 1)
