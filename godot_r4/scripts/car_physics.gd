## Port of the R4 car physics (car state block 0x800ac0b0, 800 bytes; the rivals use the same block at
## 0x80107348 + 800 * n, see RivalCar). Flag 0x10 of 0x1e4 marks the player's car, the phases branch on it.
## Every field is named after its offset in the original struct and every function after the routine it ports.
## All arithmetic is integer and follows the PS1 code (truncating divisions, arithmetic shifts, GTE >> 12).
## One call to step() = one 30 Hz game frame, in the order of FUN_800382ac + the per-car phase table 0x8009f97c.
##
## The state and the physics are native (R4CarCore, native/src/r4_car_core.cpp: the module r4native, built by
## tools/build_native.sh): its fields (native/car_fields.txt) and methods are this class's (setup, step, drive,
## phase, after_phases, the per-car phases p0_wheel_spin..p10_attitude, start_launch, progress, kmh, is_player,
## shake, push...). Here: the loading of a car, what the physics asks outside itself (the pad's vibration, the Jog
## Con's force) and the car/car collision's entry.
class_name CarPhysics
extends R4CarCore

var path: CoursePath
var car_name := ""


## `slot`: start grid slot (FUN_80037b3c: 0 in time attack, 7 for the player in a Grand Prix).
func setup(car_json: Dictionary, course: CoursePath, slot := 0) -> void:
	R4.load_tables()
	path = course
	npath = course.native()
	car_name = car_json["name"]
	max_speed_kmh = int(car_json["max_speed_kmh"])
	top_gear = int(car_json["top_gear"])
	_load_model(car_json)
	rng.seed = 0x52345
	_init_drivetrain()
	_init_chassis(slot)


## The car model's gear records, engine block and chassis.
func _load_model(car_json: Dictionary) -> void:
	var gs: Array = []
	for g in car_json["gears"]:
		gs.append(PackedInt32Array(g))
	gears = gs
	e = PackedInt32Array(car_json["engine"])
	chassis = PackedInt32Array(car_json["chassis"])


## The physics' call of FUN_8004baf8 (the player's car only): the pad's vibration pattern.
func _rumble(kind: int, p: int) -> void:
	PadRumble.set_pattern(kind, p, port)


## LAB_80023318 (the player's car only): the Jog Con's motor, for the pad of the wheel.
func _force(lock: int) -> void:
	if port == WheelInput.port:
		WheelInput.set_force(self, lock)
