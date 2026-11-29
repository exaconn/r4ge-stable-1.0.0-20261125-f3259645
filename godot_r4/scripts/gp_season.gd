## A Grand Prix season, the game's rules (FUN_8002fa98, FUN_80036854, FUN_80036a5c, FUN_800319ac, FUN_8003a4b8):
## 8 races on the courses 0x8009f828[race] (HELTER SKELTER, WONDERHILL, EDGE OF THE EARTH, OUT OF BLUE, PHANTOMILE,
## BRIGHTEST NITE, HEAVEN AND HELL, SHOOTING HOOPS) in three heats (races 0-1, 2-3, the final 4-7); a race is passed
## within place 0x8009f908[race / 2] (3, 2, 1, 1), with four chances (3 retries, 0x800ad698); the player's car is
## car `car` of the team and maker (entry 18 + (team * 4 + maker) * 20 + car: 0, then 1-4, 5-11, 12-18, given at the
## end of each heat by its points); the manager's message after a race passed and after a new car.
class_name GpSeason
extends RefCounted

const FLOW := [0, 4, 2, 1, 6, 3, 5, 7]          # 0x8009f828: menu course of each race
const QUALIFY := [3, 2, 1, 1]                   # 0x8009f908: place needed, by heat (race / 2)
const POINTS := [5, 5, 4, 3, 10, 10, 3, 2, 12, 4, 2, 1, 15, 10, 1, 1]          # 0x8009f9f8[race * 4 + place]
const BRACKETS := [15, 14, 7, 6, 27, 17, 13, 4, 27, 17, 13, 4, 27, 17, 13, 4, 27, 17, 13, 4]   # 0x8009fa08
const AWARD_AFTER := [1, 3, 6]                  # the races after which a new car comes (end of a heat)
## 0x8009f9ec[team * 2 + maker / 2]: the trophy of a season ended in car 18 (FUN_80039dbc; else trophy 1)
const TROPHIES := [7, 5, 0, 2, 3, 8, 4, 6]

var team := 0
var maker := 0
var race := 0                                   # 0..7, _DAT_800ad6a7
var car := 0                                    # the car number, _DAT_800ad6ae
var bracket := 0                                # _DAT_800ad6a4: the points bracket of the last heat
var places := [-1, -1, -1, -1, -1, -1, -1, -1]  # 0x800ad690: 0 first under the car's target time, 1.. the place
var tries := [3, 3, 3, 3, 3, 3, 3, 3]           # 0x800ad698: retries left
var driven := [0]                               # the car numbers of the season (0x800ad6b0..: one per heat)


func _init(t := 0, m := 0) -> void:
	team = t
	maker = m


## The course of this race: menu course 0..7 and its R4.BIN entry.
func course() -> int:
	return FLOW[race]


func course_id() -> int:
	return 1 + 2 * FLOW[race]


## The car raced: its R4.BIN entry.
func entry() -> String:
	return "%04d" % (18 + (team * 4 + maker) * 20 + car)


## The place needed to pass this race.
func qualify_place() -> int:
	return QUALIFY[race / 2]


## 0, 1 the two first heats, 2 the final.
func heat() -> int:
	return mini(race / 2, 2)


## FUN_80036854 / FUN_80036a5c: the race's result. `place` 1..8 (0: not finished); first under the car's target
## time for this race of the heat (drivetrain +0x1e8, the two first heats) is place 0. Passed: true; else a
## retry is used (retired() when none was left).
func record(place: int, time_ms: int, target_frames: Array) -> bool:
	var p := place if place > 0 else 9
	if p == 1 and race < 4 and target_frames.size() == 2:
		var target := int(target_frames[race % 2])
		if target > 0 and time_ms < Race.game_ms(target):
			p = 0
	places[race] = p
	if p <= qualify_place():
		return true
	tries[race] -= 1
	return false


## No retry left: out of the Grand Prix.
func retired() -> bool:
	return tries[race] < 0


## Retries left (0..3) of this race, and the chances left including the next start (1..4).
func chances() -> int:
	return tries[race] + 1


## FUN_800319ac, state 4: the manager's message (in this race's table) after the race passed: 4 + 5 x row +
## variant; the row is the place in the two first heats (0 first under the target time, 1-3), the retries used in
## the final (0 for the last race); the variant follows the run so far.
func reaction() -> int:
	var row: int = places[race] if race < 4 else 3 - tries[race]
	if race == 7:
		row = 0
	var v := 0
	match race:
		0:
			v = 1 if tries[0] < 3 else 0
		1, 3:
			v = 4 if tries[race] < 3 else places[race - 1]
		2:
			v = 4 if tries[race] < 3 else bracket
		4:
			v = bracket
		5:
			v = 3 - tries[race - 1]
		6, 7:
			var s := 0
			for k in range(4, 8):
				s += tries[k]
			if s == 12:
				v = 0
			elif race != 7:
				v = 4 - tries[race - 1]
			else:
				v = 1
	return row * 5 + v + 4


## FUN_8003a4b8, after the last race of a heat (AWARD_AFTER): the heat's points (by place of its two races) give its
## bracket, and the car moves on: + 4 - bracket after the first heat (1-4), + 3 + 4 - bracket after the second
## (5-11), + 7 after the final's third race (12-18, bracket 1 below car 16). False when no car comes after this race.
func award() -> bool:
	if not race in AWARD_AFTER:
		return false
	if race < 4:
		var pts := 0
		for j in range(race - 1, race + 1):
			pts += POINTS[j * 4 + clampi(places[j], 0, 3)]
		var row := race / 2
		if row == 1:
			row = bracket + 1
		var u := 0
		while u < 4:
			var hi: int = BRACKETS[u + row * 4]
			var lo: int = BRACKETS[u + 1 + row * 4] if u < 3 else -1
			if pts <= hi and lo < pts:
				break
			u += 1
		u = mini(u, 3)
		car += (4 - u) if race < 2 else 3 + (4 - u)
		bracket = u
	else:
		car += 7
		bracket = 1 if car < 16 else 0
	driven.append(car)
	return true


## FUN_800319ac, state 6: the manager's message for the new car, in the next race's table: 37 - bracket.
func award_message() -> int:
	return 37 - bracket


## On to the next race; false after the last (the season is won).
func next() -> bool:
	race += 1
	return race < 8


## FUN_80039dbc: the trophy of the season won (0..8): the team and maker's in car 18 (the best one), else 1.
func trophy() -> int:
	return clampi(TROPHIES[team * 2 + maker / 2], 0, 8) if car == 18 else 1


## FUN_8002fd68: won in car 18 without a retry in the final (0x800ad69c..9f all 3): the team's bonus (0x800f3b28[team],
## the Extra Trial of the team's cars).
func extra_trial_unlocked() -> bool:
	var s := 0
	for k in range(4, 8):
		s += tries[k]
	return car == 18 and s == 12


## The season as saved (GpProgress) and back.
func to_dict() -> Dictionary:
	return {"team": team, "maker": maker, "race": race, "car": car, "bracket": bracket, "places": places.duplicate(),
			"tries": tries.duplicate(), "driven": driven.duplicate()}


## A season saved (to_dict) read back, each value brought into its range: a damaged file (SafeConfig keeps what comes
## before its faulty line) or one edited by hand stopped the Grand Prix with an index out of its tables' bounds.
static func from_dict(d: Dictionary) -> GpSeason:
	var s := GpSeason.new(clampi(int(d.get("team", 0)), 0, 3), clampi(int(d.get("maker", 0)), 0, 3))
	s.race = clampi(int(d.get("race", 0)), 0, FLOW.size() - 1)
	s.car = clampi(int(d.get("car", 0)), 0, 18)
	s.bracket = clampi(int(d.get("bracket", 0)), 0, 3)
	s.places = _ints(d.get("places"), s.places, -1, 8)
	s.tries = _ints(d.get("tries"), s.tries, -1, 3)
	s.driven = _ints(d.get("driven"), s.driven, 0, 18)
	return s


## `v` as an array of ints within lo .. hi, the length of `fallback` when it has one of 8 (places, tries); `fallback`
## when `v` is not an array.
static func _ints(v: Variant, fallback: Array, lo: int, hi: int) -> Array:
	if not v is Array:
		return fallback
	var out: Array = (v as Array).map(func(x): return clampi(int(x), lo, hi))
	if fallback.size() == 8:
		while out.size() < 8:
			out.append(fallback[out.size()])
		out.resize(8)
	return out
