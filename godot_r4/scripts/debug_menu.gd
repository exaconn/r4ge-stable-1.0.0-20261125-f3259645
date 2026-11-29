## The DEBUG menu (Shift+F5 from the main menu; scenes/debug_menu.tscn: its layout and texts edited in the scene):
## the race set-up of this recreation, chosen in the order of the game: mode (time attack / Grand Prix / Extra
## Trial / Custom Race), course, gearbox (Custom Race: its laps, AI level and cars), the car list's filters (team or time attack tuning, maker, stage), the list, the car's
## preview (CarPicker: the model itself), the menus' animations (TestsTab, Main runs them), "Reset the save…" and
## Start (Main launches the race from race_params). Not in the game.
class_name DebugMenu
extends Control

const SCENE := "res://scenes/debug_menu.tscn"
const KEYS := "▲ ▼ ◀ ▶ choose   ·   Ⓐ confirm   ·   L1 R1 team   ·   L2 R2 maker   ·   Ⓑ back"
const COURSES := [1, 3, 5, 7, 9, 11, 13, 15]
## Grand Prix car stage of each course (COURSES order): the class of cars that races there. The GP runs the courses
## 0x8009f828[race] (HELTER SKELTER, WONDERHILL, EDGE OF THE EARTH, OUT OF BLUE, PHANTOMILE, BRIGHTEST NITE, HEAVEN AND
## HELL, SHOOTING HOOPS) and gives a new car after each heat of two (FUN_8003a4b8: car 0, then 1-4, 5-11, 12-18).
const COURSE_STAGE := [1, 2, 2, 3, 1, 4, 3, 4]
## Grand Prix teams, by difficulty (the game's Easy / Normal / Hard / Expert, 0673 TIM 26): same cars, each team with
## its own engine / gearbox tuning and livery.
const TEAMS := [["MMM", "Racing Club Micro Mouse Mappy"], ["PRC", "Pac Racing Club"],
		["RTS", "Racing Team Solvalou"], ["DRT", "Dig Racing Team"]]
## Time attack: the 320 team cars (each in its team livery or painted: CarPicker.paint) by team, in the order of their
## performance (average top speed); the extras (slot 19) are their team's stage STAGE_EXTRA, the bonus PAC-MAN (car
## 0x27 of team PRC) stage STAGE_BONUS. L1 / R1 as the team in Grand Prix.
const TA_TUNINGS := [["MMM", "Racing Club Micro Mouse Mappy"], ["PRC", "Pac Racing Club"],
		["DRT", "Dig Racing Team"], ["RTS", "Racing Team Solvalou"]]
## Stage filter item of the extras ("Stage 4 EXTRA"), after Tous and Stage 1-4: time attack only
const STAGE_EXTRA := 5
## ... and of the PAC-MAN, whatever the team and maker: time attack only
const STAGE_BONUS := 6
## Marque filter (after Toutes), in the game's maker order
const MAKERS := ["Assoluto", "Lizard", "Terrazi", "Age Solo"]
## Extra Trial race 17 (an addition: the game has no PAC-MAN duel, its garage just gives the car once the 320 are
## there, overlay 0662 FUN_80114ccc): the PAC-MAN against itself, on PHANTOMILE (the PRC courses' own)
const PACMAN_TRIAL_COURSE := 13
const RESET_TEXT := "Reset the save…"
const UNLOCK_TEXT := "Unlock all cars"
## Custom Race (mode 3, an addition): a Grand Prix race on any course in any car (the time attack's list), its laps
## (1..CUSTOM_MAX_LAPS), its rivals' level (the Grand Prix teams' AI templates, Race.custom_level) and its cars in all
## (the player and 0..7 rivals); no records kept.
const CUSTOM := 3
const CUSTOM_MAX_LAPS := 20
const AI_LEVELS := ["Easy (MMM)", "Normal (PRC)", "Hard (RTS)", "Expert (DRT)"]
const RESET_ARM := 4.0

var all_cars: Array = []       # Main's 632 cars (team cars, street cars, bonus), by maker, model, tuning, team
var ta_tuning := 0             # TA_TUNINGS index (time attack): L1 / R1 on the car preview
var team_sel := 0              # TEAMS index (Grand Prix, Extra Trial)
var course_sel := 0            # Course choice of time attack / Grand Prix, and of the Extra Trial (extra_trials)
var et_sel := 0
var car_list: Array[int] = []  # indexes in all_cars of the list's items
var blocked_by: Control        # while it shows, L1 / R1 / L2 / R2 leave the list alone (OPTIONS over it)
var _et_list: Array = []
var _maker_icons := {}         # maker -> its small logo in the car list (ItemList icon)
var _reset_save: Button
var _unlock_cars: Button      # "Unlock all cars"
var _reset_armed := 0.0        # s left to press "Reset the save" again

@onready var page: VBoxContainer = %Page
@onready var mode: OptionButton = %Mode
@onready var course: OptionButton = %Course
@onready var gearbox: OptionButton = %Gearbox
@onready var team: OptionButton = %Team
@onready var maker: OptionButton = %Maker
@onready var stage: OptionButton = %Stage
@onready var cars: ItemList = %Cars
@onready var picker: CarPicker = %Picker
@onready var tests: TestsTab = %Tests
@onready var start: Button = %Start
@onready var laps: OptionButton = %Laps
@onready var ai_level: OptionButton = %AiLevel
@onready var car_count: OptionButton = %CarCount


static func make() -> DebugMenu:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	(%Keys as KeysBar).set_keys(KEYS)
	for k in COURSES.size():
		course.add_item("%d. %s  (stage %d)" % [k + 1, Race.COURSE_NAMES[k], COURSE_STAGE[k]])
	for n in range(1, CUSTOM_MAX_LAPS + 1):
		laps.add_item("%d lap%s" % [n, "" if n == 1 else "s"])
	laps.select(2)
	for l in AI_LEVELS:
		ai_level.add_item(l)
	ai_level.select(1)
	for n in range(1, 9):
		car_count.add_item("%d (%s)" % [n, "alone" if n == 1 else "%d rival%s" % [n - 1, "" if n == 2 else "s"]])
	car_count.select(7)
	mode.item_selected.connect(func(_i): on_mode())
	course.item_selected.connect(func(i: int):
		if mode.selected == 2:
			et_sel = i
		else:
			course_sel = i
		_on_course())
	# the filters of the car list: the team (time attack: the tuning; also L1 / R1) and the stage
	team.item_selected.connect(func(i: int):
		if list_mode() == 0:
			ta_tuning = i
		else:
			team_sel = i
		refresh_cars())
	maker.item_selected.connect(func(_i): refresh_cars())
	stage.item_selected.connect(func(_i): refresh_cars())
	# the cars these leave (the maker's logo, the model): the one chosen shows in the preview
	picker.lod_tools = true   # (full screen: the car's levels of detail, CarPicker.set_lod_level)
	cars.item_selected.connect(func(i: int): picker.select(i))
	picker.team_step.connect(func(d: int):
		if _blocked():
			return
		if list_mode() == 0:
			ta_tuning = (ta_tuning + d + TA_TUNINGS.size()) % TA_TUNINGS.size()
		elif mode.selected == 2:
			# the same maker's race of the next team (the PAC-MAN race stays)
			if et_sel < 16:
				et_sel = (et_sel + d * 4 + 16) % 16
				course.select(et_sel)
		else:
			team_sel = (team_sel + d + TEAMS.size()) % TEAMS.size()
		refresh_cars())
	# L2 / R2: the Marque filter (Toutes and the four makers, round; fixed by the race in Extra Trial)
	picker.maker_step.connect(func(d: int):
		if _blocked() or maker.disabled:
			return
		maker.select(posmod(maker.selected + d, maker.item_count))
		refresh_cars())
	# under the tests, a row of their own (the truck's row was full: the button went off the screen): "Unlock all cars"
	# (GpProgress.unlock_all_cars) and "Reset the save" (GpProgress.reset_all, on a second press within RESET_ARM s)
	var save_row := HBoxContainer.new()
	save_row.alignment = BoxContainer.ALIGNMENT_END
	tests.add_child(save_row)
	_reset_save = Button.new()
	_reset_save.text = RESET_TEXT
	_reset_save.pressed.connect(_on_reset_save)
	_unlock_cars = Button.new()
	_unlock_cars.text = UNLOCK_TEXT
	_unlock_cars.pressed.connect(func():
		GpProgress.unlock_all_cars()
		_unlock_cars.text = "All cars unlocked"
		get_tree().create_timer(3.0).timeout.connect(func(): _unlock_cars.text = UNLOCK_TEXT))
	save_row.add_child(_unlock_cars)
	save_row.add_child(_reset_save)
	# the pad and the arrow keys move the focus: it goes to Start whenever the menu shows again (a hidden control
	# loses it: the title screen, the race)
	visibility_changed.connect(func():
		if visible:
			MenuFont.focus.call_deferred(start))
	MenuFont.focus(start)


## The cars to choose from (Main's list).
func setup(car_index: Array) -> void:
	all_cars = car_index


## The gearbox chosen (also the other menus' first choice).
func manual() -> bool:
	return gearbox.selected == 1


func _blocked() -> bool:
	return blocked_by != null and blocked_by.visible


## The mode as the car list sees it: Custom Race lists the time attack's cars.
func list_mode() -> int:
	return 0 if mode.selected == CUSTOM else mode.selected


## The race chosen, for Main to launch (the preview back from full screen): {course_id, car, entry (the shown one:
## painted, the decal set's version), paint, mode, et (the Extra Trial race), manual, and in Custom Race laps,
## level (AI_LEVELS index), cars (in all)}.
func race_params() -> Dictionary:
	picker.set_full_screen(false)
	var m := mode.selected
	var et: Dictionary = extra_trials()[et_sel] if m == 2 else {}
	return {"course_id": et["course"] if m == 2 else COURSES[maxi(course.selected, 0)],
			"car": all_cars[car_list[maxi(picker.selected, 0)]], "entry": picker.shown_entry(),
			"paint": -1 if m == 2 else picker.paint, "mode": m, "et": et, "manual": manual(),
			"laps": laps.selected + 1, "level": ai_level.selected, "cars": car_count.selected + 1}


## --course=N (the R4 course id), --gp, --extra / --extra=N: the command line's choices, before on_mode.
func choose_course_id(course_id: int) -> void:
	course_sel = maxi(COURSES.find(course_id), 0)
	course.select(course_sel)


func choose_extra_trial(n: int) -> void:
	mode.select(2)
	et_sel = clampi(n, 0, 16)


## Mode chosen: the Team filter lists the tunings (time attack) or the teams, the Stage filter starts on the course's
## stage in Grand Prix (the class of cars that races there), on all the stages otherwise.
func on_mode() -> void:
	for o: Control in [laps, ai_level, car_count]:
		(o.get_parent() as Control).visible = mode.selected == CUSTOM   # (its row: the label and it)
	var m := list_mode()
	# Course: the courses, or the 16 Extra Trial races
	course.clear()
	if m == 2:
		for et in extra_trials():
			course.add_item(et["label"])
		course.select(et_sel)
	else:
		for k in COURSES.size():
			course.add_item("%d. %s  (stage %d)" % [k + 1, Race.COURSE_NAMES[k], COURSE_STAGE[k]])
		course.select(course_sel)
	team.clear()
	if m == 0:
		for t in TA_TUNINGS:
			team.add_item("%s  -  %s" % t)
	else:
		for t in TEAMS:
			team.add_item("%s  -  %s" % t)
	# Extra Trial: the car is the rival's (an extra, or the PAC-MAN)
	stage.select(COURSE_STAGE[maxi(course.selected, 0)] if m == 1 else (STAGE_EXTRA if m == 2 else 0))
	stage.disabled = m == 2
	stage.set_item_disabled(STAGE_EXTRA, m == 1)
	stage.set_item_disabled(STAGE_BONUS, m == 1)
	if m != 2:
		maker.select(0)
	refresh_cars()


## The Extra Trial races of the game (overlay 0666): one per team and maker, against that team's extra of that maker
## (car 0x13), on Race.EXTRA_TRIAL_COURSES; the player drives the same car (the game: a garage car of that maker,
## FUN_80114c44, picks the race, then the player's car becomes car 0x13 of its team and maker, 0x80116xxx
## `_DAT_800f4f4c = CONCAT12(0x13, ...)`). In TEAMS order, makers Assoluto, Lizard, Terrazi, Age Solo, then the
## PAC-MAN race (PACMAN_TRIAL_COURSE, an addition): {label, team (TEAMS index), maker (-1: any), course, rival (entry)}.
func extra_trials() -> Array:
	if not _et_list.is_empty():
		return _et_list
	var game_teams := ["DRT", "MMM", "PRC", "RTS"]
	for t in TEAMS.size():
		var code: String = TEAMS[t][0]
		for m in 4:
			var rival := "%04d" % (18 + (game_teams.find(code) * 4 + m) * 20 + 19)
			var rival_name := rival
			for c in all_cars:
				if c["entry"] == rival:
					rival_name = car_name(c)
			var course_id: int = Race.EXTRA_TRIAL_COURSES[code][m]
			_et_list.append({"label": "%2d. %s  %s  -  %s" % [_et_list.size() + 1, code, rival_name,
					Race.COURSE_NAMES[(course_id - 1) / 2]], "team": t, "maker": m, "course": course_id, "rival": rival})
	for c in all_cars:
		if c.get("bonus", false):
			_et_list.append({"label": "%2d. PRC  %s  -  %s  (addition)" % [_et_list.size() + 1, c["name"],
					Race.COURSE_NAMES[(PACMAN_TRIAL_COURSE - 1) / 2]], "team": 1, "maker": -1,
					"course": PACMAN_TRIAL_COURSE, "rival": c["entry"]})
	return _et_list


## Course chosen: in Grand Prix the Stage filter follows its stage.
func _on_course() -> void:
	if mode.selected == 1:
		stage.select(COURSE_STAGE[maxi(course.selected, 0)])
	refresh_cars()


## Fills the car list for the chosen mode, course and filters, keeping the same model (maker, name) when it is there.
## Time attack: the cars of the chosen team (TA_TUNINGS) whatever the course, its extras in Stage 4 EXTRA, the PAC-MAN
## in BONUS whatever the team and maker, and with PRC's others in All (the decal set's painted versions are not
## listed: the Couleur panel switches to them).
## Grand Prix: the chosen team's cars, extras left out. Then the Marque and Stage filters (0 = all). Extra Trial: the
## race's car alone (the rival's), the filters showing its team, maker and stage.
func refresh_cars() -> void:
	var m := list_mode()
	var rival := ""
	if m == 2:
		# the race sets the team, the maker and the car
		var et: Dictionary = extra_trials()[et_sel]
		team_sel = et["team"]
		maker.select(int(et["maker"]) + 1)
		rival = et["rival"]
		stage.select(STAGE_BONUS if int(et["maker"]) < 0 else STAGE_EXTRA)
	team.select(ta_tuning if m == 0 else team_sel)
	team.disabled = m == 2
	maker.disabled = m == 2
	var mk: String = MAKERS[maker.selected - 1] if maker.selected > 0 else ""
	var cur: Dictionary = all_cars[car_list[picker.selected]] if picker.selected >= 0 and picker.selected < car_list.size() \
			else {}
	var st := stage.selected
	var team_code: String = TEAMS[team_sel][0]
	car_list.clear()
	for k in all_cars.size():
		var c: Dictionary = all_cars[k]
		var special: bool = c.get("street", false) or c.get("bonus", false)
		var ok := false
		match m:
			0: ok = ta_team(c) == TA_TUNINGS[ta_tuning][0]
			1: ok = not special and not is_extra(c) and c["team"] == team_code
			2: ok = c["entry"] == rival
		var bonus: bool = c.get("bonus", false)
		if m == 2:
			if ok:
				car_list.append(k)
			continue
		if st == STAGE_BONUS:
			ok = bonus
		elif mk != "" and c["maker"] != mk:
			ok = false
		if ok and (st == 0 or st == STAGE_BONUS or (is_extra(c) if st == STAGE_EXTRA
				else not bonus and not is_extra(c) and int(c["stage"]) == st)):
			car_list.append(k)
	if m == 0:
		# PAC-MAN, then by maker, model, stage, speed
		car_list.sort_custom(func(a, b): return [not all_cars[a].get("bonus", false), all_cars[a]["maker"],
				all_cars[a]["name"], all_cars[a]["stage"], all_cars[a]["max_speed_kmh"]] < [
				not all_cars[b].get("bonus", false), all_cars[b]["maker"], all_cars[b]["name"], all_cars[b]["stage"],
				all_cars[b]["max_speed_kmh"]])
	var sel := 0
	for i in car_list.size():
		if not cur.is_empty() and all_cars[car_list[i]]["maker"] == cur["maker"] and all_cars[car_list[i]]["name"] == cur["name"]:
			sel = i
			break
	_fill_picker(sel)


## Extra cars: the 20th car (slot 19) of a maker in the team sets 18-337 (VULCANO, NIGHTMARE, UTOPIA, ECUREUIL).
static func is_extra(c: Dictionary) -> bool:
	var e := int(c["entry"])
	return e < 338 and (e - 18) % 20 == 19


## Time attack team of a car: its team, PRC for the PAC-MAN (the game's car 0x27 of team 2), "" for the decal set.
static func ta_team(c: Dictionary) -> String:
	if c.get("bonus", false):
		return "PRC"
	return "" if c.get("street", false) else c["team"]


## Stage of a car as shown: "STAGE n", "STAGE 4 EXTRA" for the extras, "BONUS" for the PAC-MAN.
static func stage_label(c: Dictionary) -> String:
	if c.get("bonus", false):
		return "BONUS"
	return "STAGE %d%s" % [c["stage"], " EXTRA" if is_extra(c) else ""]


## Name of a car: maker and model (the PAC-MAN alone).
static func car_name(c: Dictionary) -> String:
	return c["name"] if c.get("bonus", false) else "%s %s" % [String(c["maker"]).to_upper(), c["name"]]


## The list in the menu (the maker's small logo, the model, stage and top speed) and the preview's items (under the
## picture: the model, stage and top speed; the maker's logo is in its corner), `sel` chosen.
func _fill_picker(sel: int) -> void:
	var items := []
	cars.clear()
	for k in car_list:
		var c: Dictionary = all_cars[k]
		var line := "%s  -  %d km/h" % [stage_label(c), c["max_speed_kmh"]]
		items.append({"entry": c["entry"], "title": c["name"], "info": line, "maker": c["maker"],
				"handling": "GRIP" if c["grip"] > 0 else "DRIFT", "paint_entry": c.get("paint_entry", "")})
		cars.add_item("%s   ·   %s" % [c["name"], line], _maker_icon(c["maker"]) if MAKERS.has(c["maker"]) else null)
	picker.set_items(items, sel)
	if not car_list.is_empty():
		cars.select(picker.selected)
		cars.ensure_current_is_visible()


## Small logo of a maker for the car list (its card's logo block, maker_logo_*.png, PS1 pixels widened like the
## preview's, centred on a 40 x 28 picture).
func _maker_icon(mk: String) -> Texture2D:
	if not _maker_icons.has(mk):
		var src: Image = (AssetPath.res("res://data/menu/maker_logo_%s.png" % mk.replace(" ", "")) as Texture2D).get_image()
		src.convert(Image.FORMAT_RGBA8)
		var box := Vector2(40, 28)
		var w := float(src.get_width()) * CarPicker.PIXEL_ASPECT
		var k := minf(box.x / w, box.y / src.get_height())
		var sz := Vector2i(maxi(roundi(w * k), 1), maxi(roundi(src.get_height() * k), 1))
		src.resize(sz.x, sz.y, Image.INTERPOLATE_LANCZOS)
		var img := Image.create_empty(int(box.x), int(box.y), false, Image.FORMAT_RGBA8)
		img.blit_rect(src, Rect2i(Vector2i.ZERO, sz), (Vector2i(box) - sz) / 2)
		_maker_icons[mk] = ImageTexture.create_from_image(img)
	return _maker_icons[mk]


## --team=XXX: that team (Grand Prix list).
func choose_team(code: String) -> void:
	var k := TEAMS.map(func(t): return t[0]).find(code)
	if k >= 0:
		team_sel = k
		refresh_cars()


## --car=NNNN: the mode, team and car of that entry (the course is kept: a car of another stage, or a team car in
## time attack, is added to the list for the tests).
func choose_entry(entry: String) -> void:
	for k in all_cars.size():
		var c: Dictionary = all_cars[k]
		if c["entry"] != entry:
			continue
		if list_mode() >= 1 and not (c.get("street", false) or c.get("bonus", false)):
			team_sel = maxi(TEAMS.map(func(t): return t[0]).find(c["team"]), 0)
			refresh_cars()
		elif list_mode() == 0 and not c.get("street", false):
			ta_tuning = maxi(TA_TUNINGS.map(func(t): return t[0]).find(ta_team(c)), 0)
			refresh_cars()
		if not car_list.has(k):
			car_list.append(k)
		_fill_picker(car_list.find(k))
		return


## "Reset the save": a first press arms it (RESET_ARM s), the second erases the Grand Prix's season and progress
## and the records.
func _on_reset_save() -> void:
	if _reset_armed <= 0.0:
		_reset_armed = RESET_ARM
		_reset_save.text = "Press again to erase it all"
		var tw := create_tween()
		tw.tween_property(self, "_reset_armed", 0.0, RESET_ARM)
		tw.tween_callback(func():
			if _reset_save.text.begins_with("Press again"):
				_reset_save.text = RESET_TEXT)
		return
	_reset_armed = 0.0
	GpProgress.reset_all()
	_reset_save.text = "Save erased"
	get_tree().create_timer(3.0).timeout.connect(func(): _reset_save.text = RESET_TEXT)
