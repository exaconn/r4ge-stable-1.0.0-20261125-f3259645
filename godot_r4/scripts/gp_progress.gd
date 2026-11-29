## What the Grand Prix keeps between games (the game: its memory card data, FUN_8002fd68), in user:// files:
## - the season saved after a heat (message 38 of the race's table: "Do you want to save your current Grand Prix
##   results?"), resumed from the next race (SEASON);
## - the progress (PROGRESS): the cars driven in the seasons won, per team and maker (0x800f3ae0: a bit per car
##   number, what the garage shows), the trophies won and how many times (0x800f3b30, at most 99), the teams whose
##   Extra Trial is open (0x800f3b28), the Grand Prix won; the Extra Trials won (an addition: they open the PAC-MAN,
##   class BONUS, in the time attack).
class_name GpProgress
extends RefCounted

const SEASON := "user://gp_season.cfg"
const PROGRESS := "user://gp_progress.cfg"
const SafeConfig := preload("res://scripts/safe_config.gd")   # (a damaged file copied aside, the saves atomic)


static func has_season() -> bool:
	var cfg := ConfigFile.new()
	return SafeConfig.load_into(cfg, SEASON) == OK and cfg.has_section("season")


static func save_season(d: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for k in d:
		cfg.set_value("season", k, d[k])
	SafeConfig.save(cfg, SEASON)


static func load_season() -> GpSeason:
	var cfg := ConfigFile.new()
	if SafeConfig.load_into(cfg, SEASON) != OK or not cfg.has_section("season"):
		return null
	var d := {}
	for k in cfg.get_section_keys("season"):
		d[k] = cfg.get_value("season", k)
	return GpSeason.from_dict(d)


## Everything kept erased (OPTIONS > Game "Reset the save"): the season, the progress (garage, trophies, Extra
## Trials) and the records.
static func reset_all() -> void:
	for f in [SEASON, PROGRESS, Race.RECORDS]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


static func clear_season() -> void:
	if FileAccess.file_exists(SEASON):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SEASON))


## The season won: its cars into the garage, its trophy, the team's Extra Trial. Returns {trophy, trophy_count,
## new_cars, extra_trial (newly open), wins}.
static func record_win(s: GpSeason) -> Dictionary:
	var cfg := SafeConfig.read(PROGRESS)
	var key := "%d_%d" % [s.team, s.maker]
	var bits: int = cfg.get_value("garage", key, 0)
	var new_cars := 0
	for c in s.driven:
		if bits & (1 << int(c)) == 0:
			new_cars += 1
			bits |= 1 << int(c)
	cfg.set_value("garage", key, bits)
	var t := s.trophy()
	var count := mini(int(cfg.get_value("trophies", str(t), 0)) + 1, 99)
	cfg.set_value("trophies", str(t), count)
	var extra := false
	if s.extra_trial_unlocked() and not cfg.get_value("extra_trial", GpData.TEAMS[s.team], false):
		cfg.set_value("extra_trial", GpData.TEAMS[s.team], true)
		extra = true
	var won := int(cfg.get_value("grand_prix", "wins", 0)) + 1
	cfg.set_value("grand_prix", "wins", won)
	SafeConfig.save(cfg, PROGRESS)
	return {"trophy": t, "trophy_count": count, "new_cars": new_cars, "extra_trial": extra, "wins": won}


## The cars in the garage: the entries of the cars driven in the seasons won (car n of team t, maker m: GpSeason's
## entry 18 + (4 t + m) x 20 + n), and the STAGE 4 EXTRA cars (car 0x13) of the Extra Trials won, as the game; of a
## team (0..3, GpData.TEAMS order) or of all (-1). The cars the time attack and the Extra Trial offer.
static func garage_entries(team := -1) -> Array[String]:
	var cfg := SafeConfig.read(PROGRESS)
	var out: Array[String] = []
	for t in 4:
		if team >= 0 and t != team:
			continue
		for m in 4:
			var bits: int = cfg.get_value("garage", "%d_%d" % [t, m], 0)
			if cfg.get_value("extra_trial_won", "%d_%d" % [t, m], false) or cfg.get_value("debug", "all_cars", false):
				bits |= 1 << 19
			for n in 20:
				if bits & (1 << n):
					out.append("%04d" % (18 + (t * 4 + m) * 20 + n))
	return out


## Whether team t's Extra Trial is open (0x800f3b28[t]).
static func extra_trial_open(t: int) -> bool:
	var cfg := SafeConfig.read(PROGRESS)
	return bool(cfg.get_value("extra_trial", GpData.TEAMS[t], false))


## The times trophy n was won (0..99).
static func trophy_count(n: int) -> int:
	var cfg := SafeConfig.read(PROGRESS)
	return int(cfg.get_value("trophies", str(n), 0))


## The Grand Prix won.
static func wins() -> int:
	var cfg := SafeConfig.read(PROGRESS)
	return int(cfg.get_value("grand_prix", "wins", 0))


## An Extra Trial won (team t, maker m: the duel finished first); true the first time.
static func record_extra_trial(t: int, m: int) -> bool:
	var cfg := SafeConfig.read(PROGRESS)
	var key := "%d_%d" % [t, m]
	if cfg.get_value("extra_trial_won", key, false):
		return false
	cfg.set_value("extra_trial_won", key, true)
	SafeConfig.save(cfg, PROGRESS)
	return true


static func extra_trial_won(t: int, m: int) -> bool:
	var cfg := SafeConfig.read(PROGRESS)
	return bool(cfg.get_value("extra_trial_won", "%d_%d" % [t, m], false))


## The Extra Trials won (of the 16: 4 teams x 4 makers).
static func extra_trials_won() -> int:
	var cfg := SafeConfig.read(PROGRESS)
	var n := 0
	for t in 4:
		for m in 4:
			n += 1 if cfg.get_value("extra_trial_won", "%d_%d" % [t, m], false) else 0
	return n


## The PAC-MAN (class BONUS) in the time attack: once every Extra Trial is won.
static func pacman_open() -> bool:
	if extra_trials_won() >= 16:
		return true
	var cfg := SafeConfig.read(PROGRESS)
	return bool(cfg.get_value("debug", "all_cars", false))


## DEBUG's and OPTIONS > Cheat's "Unlock all cars" (not in the game): every season's car of every team and maker in the garage (0..18), the
## STAGE 4 EXTRA cars and the PAC-MAN with them (the flag debug/all_cars: the Extra Trials themselves not marked won).
static func unlock_all_cars() -> void:
	var cfg := SafeConfig.read(PROGRESS)
	for t in 4:
		for m in 4:
			cfg.set_value("garage", "%d_%d" % [t, m], (1 << 19) - 1)
	cfg.set_value("debug", "all_cars", true)
	SafeConfig.save(cfg, PROGRESS)
