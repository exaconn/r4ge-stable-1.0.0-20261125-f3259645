## Grand Prix season rules (headless): a perfect season (first everywhere, never under the target times) step by
## step (cars 0 -> 4 -> 10 -> 17, the reactions and new-car messages), then 2000 random seasons of every team and
## maker (random places, retries, record wins): every message the rules pick must exist in the team's table, the cars
## stay within their stage (1-4, 5-11, 12-18), and a season ends won or out of chances.
## godot --headless --path godot_r4 -s res://tests/gp_season_test.gd
extends SceneTree


func _initialize() -> void:
	var s := GpSeason.new(0, 0)
	var line := []
	while true:
		s.record(1, 999999, [0, 0])
		line.append("r%d %s msg %d" % [s.race, Race.COURSE_NAMES[s.course()], s.reaction()])
		if s.race == 7:
			break
		if s.award():
			line.append("-> car %d (bracket %d, msg %d)" % [s.car, s.bracket, s.award_message()])
		s.next()
	print("perfect season: ", ", ".join(line))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var missing := {}
	var won := 0
	var out := 0
	var bad_car := 0
	for run in 2000:
		s = GpSeason.new(run % 4, (run / 4) % 4)
		var over := false
		while not over:
			var place := rng.randi_range(1, 5) if rng.randf() < 0.8 else rng.randi_range(1, 8)
			var record := rng.randf() < 0.3
			if not s.record(place, 1000 if record else 999999, [2000, 2000]):
				if s.retired():
					out += 1
					over = true
				continue
			var t := GpData.team_table(s.team, s.race)
			if GpData.message(t, s.reaction()).is_empty():
				missing["%d/%d" % [t, s.reaction()]] = true
			if s.race == 7:
				won += 1
				over = true
				continue
			if s.award():
				var t2 := GpData.team_table(s.team, s.race + 1)
				if GpData.message(t2, s.award_message()).is_empty():
					missing["%d/%d award" % [t2, s.award_message()]] = true
				var stage_ok := (s.race == 1 and s.car >= 1 and s.car <= 4) or (s.race == 3 and s.car >= 5 and s.car <= 11) \
						or (s.race == 6 and s.car >= 12 and s.car <= 18)
				if not stage_ok:
					bad_car += 1
			s.next()
	var a := GpSeason.new(3, 2)
	a.record(2, 99999, [0, 0])
	a.race = 3
	a.award()
	var b := GpSeason.from_dict(a.to_dict())
	print("save round trip: ", b.to_dict() == a.to_dict(), "  ", b.to_dict())
	var w := GpSeason.new(1, 1)
	w.car = 18
	print("trophy: car 18 MMM Lizard ", w.trophy(), " (0x8009f9ec[2] = 0), car 17 ", GpSeason.new(1, 1).trophy(),
			"; Extra Trial open with car 18 and no final retry ", w.extra_trial_unlocked())
	print("2000 seasons: won ", won, ", out ", out, "; messages missing ", missing.keys(), "; cars out of stage ", bad_car)
	quit(0 if missing.is_empty() and bad_car == 0 and b.to_dict() == a.to_dict() else 1)
