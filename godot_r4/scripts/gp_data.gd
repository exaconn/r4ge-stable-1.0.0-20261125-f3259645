## Grand Prix story data (tools/godot_gp.py, data/gp): the message tables and the teams' pictures.
## Teams in the game's order: 0 DRT, 1 MMM, 2 PRC, 3 RTS; makers 0 Assoluto, 1 Lizard, 2 Terrazi, 3 Age Solo.
class_name GpData
extends RefCounted

const TEAMS := ["DRT", "MMM", "PRC", "RTS"]
const MAKERS := ["Assoluto", "Lizard", "Terrazi", "Age Solo"]
const TEAM_SELECT := 723              # message 1: the prompt, 34 + team: the team's description
const RULES := 728                    # message 0: the Grand Prix rules

static var _tables := {}


## Message table NNNN (null entries: unused messages).
static func table(entry: int) -> Array:
	if not _tables.has(entry):
		_tables[entry] = JSON.parse_string(FileAccess.get_file_as_string("res://data/gp/text/%04d.json" % entry))
	return _tables[entry]


## Message i of a table: {pages: [{text, duration}], pictures} or {} when unused.
static func message(entry: int, i: int) -> Dictionary:
	var t := table(entry)
	return t[i] if i >= 0 and i < t.size() and t[i] != null else {}


## The team's table for GP race r (0..7): R4.BIN 678 + 9 * team + race (FUN_8003baa8).
static func team_table(team: int, race: int) -> int:
	return 678 + 9 * team + race


static func background(team: int, k: int) -> Texture2D:
	return AssetPath.res("res://data/gp/team_%d/bg_%d.png" % [team, k])


static func portrait(team: int, n: int) -> Texture2D:
	return AssetPath.res("res://data/gp/team_%d/face_%02d.png" % [team, n])


## The managers (DRT, MMM, PRC, RTS) and the other captions of the portraits (pictures 47-49 of MMM and PRC), as
## the game prints them in the portraits' last 18 rows.
const MANAGERS := ["Robert Chrisman", "Sophie Chevalier", "Shinji Yazaki", "Enki Gilbert"]
const CAPTIONS := {1: {47: "Champagne", 48: "Wine", 49: "an engagement ring"},
		2: {47: "magazine", 48: "Reiko Nagase", 49: "Fax mail"}}
const CAPTION_ROW := 180                     # the portraits' rows from there: the caption's band (178-179: the
                                             # picture's black edge, kept)

static var _captions := {}


## The caption of portrait n of a team ("" when its band is blank: all white or all black).
static func caption(team: int, n: int) -> String:
	var key := team * 100 + n
	if not _captions.has(key):
		var img := portrait(team, n).get_image()
		var sum := 0.0
		for y in range(CAPTION_ROW + 1, img.get_height() - 1):
			for x in range(0, img.get_width(), 2):
				sum += img.get_pixel(x, y).v
		var mean := sum / ((img.get_height() - 2 - CAPTION_ROW) * img.get_width() / 2.0)
		var text := ""
		if mean > 0.03 and mean < 0.97:
			text = CAPTIONS.get(team, {}).get(n, MANAGERS[team])
		_captions[key] = text
	return _captions[key]


## Team / maker cards (0722): team T card 3T, catalogue 3T + 1, brochure 3T + 2; maker M card 12 + 3M, advert
## 13 + 3M, presentation 14 + 3M. The cards' first pictures at their better resolution (hd_NN.png, tools/gp_cards_hd.gd).
static func card(n: int) -> Texture2D:
	var hd := "res://data/gp/cards/hd_%02d.png" % n
	if AssetPath.exists(hd):
		return AssetPath.res(hd)
	return AssetPath.res("res://data/gp/cards/card_%02d.png" % n)
