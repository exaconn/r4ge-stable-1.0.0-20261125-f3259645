## Time Attack menu (main menu > TIME ATTACK), full screen on black with the main menu's grey boxes and light-streak
## outlines (GlowLayer):
## - the course: on the left a menu of three rows in one outline, COURSE, MODE (the game's laps, or BEST LAP: laps
##   without end, the lap record alone kept, the race left from the pause when the player wants; not in the game) and
##   STAGE (STAGE 1-4, STAGE 4 EXTRA: the makers' extras, VULCANO / NIGHTMARE / UTOPIA / ECUREUIL; BONUS: the PAC-MAN
##   alone, once every Extra Trial is won, GpProgress.pacman_open; a stage without a car of the player's grey), the
##   chosen row lit, its value between arrows, the course's laps and records under it (Race.records); on the right
##   the map (the path's segments seen from above, a streak running the lap from the start line); up / down the row,
##   left / right change it (a click too), A goes on, B goes back to the main menu;
## - the car: on the left the list of the cars of that stage and the team (logo of the maker, model, top speed, the
##   maker and GRIP / DRIFT in Barlow Condensed; the chosen row lit and ringed in red; up / down the car, a click
##   too), L2 / R2 the team (the time attack tunings, Main.TA_TUNINGS; then "Custom", CUSTOM: the recreation's own
##   cars, tools/godot_custom_cars.py, index.json's "custom", in the game's classes, all open, the time attack
##   alone), R1 the next song (L1 the one before; the menus' playlist); on the right the car alone (a bare
##   CarPicker), its name and figures under it, then its palette (TEAM: the team livery, then the painted version's
##   colours; left / right or a click the colour worn; none for the extras and the PAC-MAN), X the decals in place of the
##   palette, as it (a box like TEAM: the slot dressed, CarView.sticker_slots, up / down the slot; then the decals,
##   left / right or a click the one worn, at once: none, the Garage's 24 sample decals, R4.BIN 0676, the player's
##   own; A keeps them, B or X put them back as they were, the palette again; nothing for a team livery), Y the
##   gearbox (automatic / manual), A starts, B goes back to the course. The Extra Trial's car page: its team and
##   maker fixed, the cars of every stage listed; the LINK BATTLE's: no mode (its laps are the battle's), the guest's
##   every stage. The car page in Orbitron.
## The page's keys at the bottom of the screen (KeysBar, as the Grand Prix's); the buttons have their words alone.
## The layout is scenes/time_attack_menu.tscn (edited in the scene; its nodes found by their unique names); the
## course menu is made here (MENU_RECT), the car page's choice by CarChooser (its list, car, palette, decals); the
## outlines follow %MapBox, the course menu and the list's chosen row (the team: its logo and name alone).
class_name TimeAttackMenu
extends Control

signal back
## The race: course entry, the car (index.json item), the entry raced (its painted version or itself), the paint, the
## gearbox.
signal start(course_id: int, car: Dictionary, entry: String, paint: int, manual: bool)
## The VS BATTLE (VsMenu): B on the second player's car page (back to the first player's).
signal car_back
## The Extra Trial (et_team >= 0): its race, {team (GpData.TEAMS index), maker, course, rival (entry)}, the player's
## car (index.json item), the entry raced, the paint, the gearbox.
signal et_start(et: Dictionary, car: Dictionary, entry: String, paint: int, manual: bool)
## R1 / L1 on the car page: the menus' next / previous song (Main._music_step)
signal music_next
signal music_prev

const COURSES := [1, 3, 5, 7, 9, 11, 13, 15]
const TEAMS := ["MMM", "PRC", "DRT", "RTS", "Custom"]
const CUSTOM := 4                               # the recreation's own cars' team (not in the game)
const TEAM_SHOWN := {"MMM": "Micro Mouse Mappy"}   # the car page's team names, shorter than Race.TEAM_NAMES
const MAKERS := ["Assoluto", "Lizard", "Terrazi", "Age Solo"]
const STAGES := ["STAGE 1", "STAGE 2", "STAGE 3", "STAGE 4", "STAGE 4 EXTRA", "BONUS"]
const BONUS := 5                                # the PAC-MAN's class
const TEXT := Color(1, 1, 1)
const SOFT := Color(1.0, 0.94, 0.74)            # GlowLayer.CREAM, for the secondary texts
const SCENE := "res://scenes/time_attack_menu.tscn"
const MENU_RECT := Rect2(56, 130, 400, 176)     # the course page's menu: COURSE, MODE, STAGE (one outline)
const MENU_ROW_H := 50
const TOP_RECT := Rect2(56, 330, 400, 320)      # the records' top 10 under it
const SEMIBOLD := preload("res://data/fonts/BarlowCondensed-SemiBold.ttf")

var page := 0                        # 0 the course, 1 the car
var course := 0                      # menu course 0..7
var team := 0
var maker := 0                       # the Extra Trial's maker (the time attack lists every maker)
var stage := 0                       # STAGES index; -1 every stage but BONUS (the Extra Trial, the LINK BATTLE's guest)
var best_lap := false                # MODE: BEST LAP (laps without end, the lap record alone), else the game's laps
var manual := false                  # the gearbox: automatic / manual (Y)
var _crow := 0                       # the course page's row: 0 the course, 1 MODE, 2 STAGE
## The VS BATTLE's pages (VsMenu): 0 the time attack; 1 / 2 the player choosing the car, the race's laps.
var vs_player := 0
var vs_laps := 3
var vs_title := "VS BATTLE"          # the LINK BATTLE's (NetMenu)
var car_back_always := false          # B on the car page: car_back (the LINK BATTLE's lobby)
## The Extra Trial's car page (main menu > EXTRA TRIAL, its team chosen: GpData.TEAMS index), -1 the time attack: the
## player's cars of that team (the garage's), the trial the one of the car's maker (its course, against the team's
## STAGE 4 EXTRA of that maker, as the game: FUN_80038060 case 6), no team change, no BONUS, B back to the teams.
var et_team := -1
var _titles: Array[Label] = []
var _cars: Array = []                # index.json items
var _list: Array = []                # the cars listed (the chooser's)
var _bonus_open := false                   # the PAC-MAN open (read on showing the car page)
var _menu_rows: Array[Label] = []    # the course page's menu rows: COURSE, MODE, STAGE
var _top_title: Label                # the top 10's title and rows (rank, time, car, player)
var _top_rows: Array = []
var chooser: CarChooser             # the car page's list, car, palette and decals

@onready var _course_page: Control = %CoursePage
@onready var _car_page: Control = %CarPage
@onready var _glow: GlowLayer = %Glow
@onready var _keys: KeysBar = %Keys
@onready var _wait: MenuWait = %Wait                  # the R logo from the course to the car page
@onready var _map_box: Control = %MapBox
@onready var _team_box: Control = %TeamBox
# course page
@onready var _course_name: Label = %CourseName
@onready var _course_info: Label = %CourseInfo
# car page
@onready var _ta_course: Label = %CarCourse
@onready var _team_label: Label = %TeamName
@onready var _team_logo: TextureRect = %TeamLogo


static func make() -> TimeAttackMenu:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_titles = [%CourseTitle, %CarTitle]
	chooser = CarChooser.new()
	chooser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_car_page.add_child(chooser)
	chooser.changed.connect(_on_chooser_changed)
	%TeamHit.pressed.connect(_team_step.bind(1))
	# the team's logo and name alone: no box, no grey, no outline
	_team_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_team_logo.stretch_mode = TextureRect.STRETCH_SCALE
	_build_course_menu()
	_glow.draw_fn = _draw_glow


## The car preview (OPTIONS: reflections, faces, anti-aliasing).
func picker() -> CarPicker:
	return chooser.picker


## The cars (Main's index.json list), the gearbox to start with (the Debug menu's) and the first page.
func setup(cars: Array, manual_box := false) -> void:
	_cars = cars
	manual = manual_box
	show_page(0)


func show_page(p: int) -> void:
	page = p
	_course_page.visible = p == 0
	_car_page.visible = p == 1
	if p == 0:
		if vs_player != 0 and _crow == 1:
			_crow = 0
		_show_course()
	else:
		if et_team < 0:
			_ta_course.text = "%s  ·  %s" % [Race.COURSE_NAMES[course], _mode_text() if vs_player == 0 else
					"%d LAPS" % vs_laps]
		if vs_player > 0:
			_ta_course.text = "PLAYER %d  ·  " % vs_player + _ta_course.text
	if p == 1:
		if et_team >= 0:
			stage = -1   # (the Extra Trial: every stage of the team)
		# the Extra Trial: its team chosen on its own page, its box not shown
		for n: String in ["TeamBox", "TeamLogo", "TeamName", "TeamHit"]:
			var c := _car_page.get_node_or_null(n) as CanvasItem
			if c:
				c.visible = et_team < 0
	for t in _titles:
		t.text = ("EXTRA TRIAL" if et_team >= 0 else "TIME ATTACK") if vs_player == 0 else vs_title
	if p == 1:
		_refresh_cars(team if et_team >= 0 else -1)
	else:
		_car_keys()


# --- course page --------------------------------------------------------------------------------------------------

## The course page's menu on the left, as the VS BATTLE's: COURSE, MODE and STAGE, a line each (its name, its value
## between arrows; the chosen one red), in one outline (_draw_glow); under it the top 10 of the course in the mode
## (Race.top_records: rank, time, car, player); the map on the right. Barlow Condensed SemiBold, no grey behind.
func _build_course_menu() -> void:
	%CourseName.visible = false
	%CoursePrev.visible = false
	%CourseNext.visible = false
	_course_info.visible = false
	_map_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	for k in 3:
		var row := _semibold("", 26, TEXT)
		row.position = MENU_RECT.position + Vector2(24, 14 + k * MENU_ROW_H)
		row.size = Vector2(MENU_RECT.size.x - 32, 40)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var rk := k
		row.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				if _crow == rk:
					_row_step(1)
				else:
					_crow = rk
					_show_course())
		_course_page.add_child(row)
		_menu_rows.append(row)
	_top_title = _semibold("", 20, SOFT)
	_top_title.position = TOP_RECT.position
	_course_page.add_child(_top_title)
	for i in Race.TOP:
		var cells := []
		var x := TOP_RECT.position.x
		for w in [34, 100, 150, 116]:
			var c := _semibold("", 18, TEXT)
			c.position = Vector2(x, TOP_RECT.position.y + 34 + i * 28)
			c.size = Vector2(w, 26)
			c.clip_text = true
			_course_page.add_child(c)
			cells.append(c)
			x += w
		(cells[0] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		(cells[1] as Label).position.x += 12
		_top_rows.append(cells)


func _semibold(text: String, size_: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", SEMIBOLD)
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The laps of MODE as the pages show them: "3 LAPS" (the game's for the course) or "BEST LAP".
func _mode_text() -> String:
	return "BEST LAP" if best_lap else "%d LAPS" % Race.LAPS_TA[course]


func _course_step(d: int) -> void:
	course = posmod(course + d, COURSES.size())
	_show_course()


## Left / right on the course page: the row's course, mode or stage.
func _row_step(d: int) -> void:
	match _crow:
		0:
			_course_step(d)
		1:
			best_lap = not best_lap
			_show_course()
		2:
			stage = posmod(maxi(stage, 0) + d, STAGES.size())
			_show_course()


func _show_course() -> void:
	_course_name.text = Race.COURSE_NAMES[course]
	stage = maxi(stage, 0)
	var open := _stage_open(stage)
	var vals := [Race.COURSE_NAMES[course], _mode_text() if vs_player == 0 else "%d LAPS" % vs_laps,
			STAGES[stage] + ("" if open else "   (no car)")]
	for k in 3:
		var on := k == _crow
		_menu_rows[k].text = "%s%s   ◀  %s  ▶" % ["▶ " if on else "", ["COURSE", "MODE", "STAGE"][k], vals[k]]
		var dim := (k == 1 and vs_player != 0) or (k == 2 and not open)
		_menu_rows[k].add_theme_color_override("font_color", GlowLayer.colour(true) if on else
				(Color(0.55, 0.55, 0.55) if dim else TEXT))
		_menu_rows[k].position.x = MENU_RECT.position.x + (8.0 if on else 24.0)
	# the top 10 of the mode: the race times (the game's laps) or BEST LAP's best laps
	var kind := "lap" if best_lap and vs_player == 0 else "race"
	var top := Race.top_records(kind, course)
	_top_title.text = "TOP 10   ·   %s" % ("BEST LAP" if kind == "lap" else "%d LAPS" % Race.LAPS_TA[course])
	for i in Race.TOP:
		var cells: Array = _top_rows[i]
		var e: Array = top[i] if i < top.size() else []
		(cells[0] as Label).text = "%d." % (i + 1)
		(cells[1] as Label).text = RaceHud.fmt_ms(int(e[0])) if not e.is_empty() else "-'--\"---"
		(cells[2] as Label).text = String(e[1]) if e.size() > 1 else ""
		(cells[3] as Label).text = String(e[2]) if e.size() > 2 else ""
		for c: Label in cells:
			c.add_theme_color_override("font_color", (RaceHud.AMBER if i == 0 else TEXT) if not e.is_empty() else
					Color(0.5, 0.5, 0.5))
	_car_keys()


## A stage with a car of the player's (any team; BONUS: the PAC-MAN open).
func _stage_open(s: int) -> bool:
	if s == BONUS:
		return GpProgress.pacman_open() or vs_player != 0
	var owned: Variant = _owned_now()
	for t in TEAMS.size():
		if not car_list(_cars, t, -1, s, false, null if t == CUSTOM else owned).is_empty():
			return true
	return false


# --- car page -----------------------------------------------------------------------------------------------------

## The time attack team of a car (Main._ta_team): its team, PRC for the PAC-MAN; the decal set is left out.
static func _ta_team(c: Dictionary) -> String:
	if c.get("bonus", false):
		return "PRC"
	if c.get("custom", false):
		return "Custom"
	return "" if c.get("street", false) else c["team"]


## STAGE 4 EXTRA: a team's car 0x13 of a maker (VULCANO, NIGHTMARE, UTOPIA, ECUREUIL); the PAC-MAN is BONUS.
static func _is_extra(c: Dictionary) -> bool:
	var e := int(c["entry"])
	return not c.get("bonus", false) and e < 338 and (e - 18) % 20 == 19


## The class of a car (STAGES index).
static func stage_of(c: Dictionary) -> int:
	if c.get("bonus", false):
		return BONUS
	return 4 if _is_extra(c) else clampi(int(c["stage"]) - 1, 0, 3)


## The cars of a team, maker and stage (TEAMS, MAKERS, STAGES indexes; maker -1: every maker; stage -1: every stage
## but BONUS), the PAC-MAN first, then by stage, maker and top speed; BONUS: the PAC-MAN alone, whatever the team and
## maker, once open (`bonus_open`). `owned`: the player's cars alone (not the Custom team's).
static func car_list(cars: Array, team_i: int, maker_i: int, stage_i: int, bonus_open: bool,
		owned: Variant = null) -> Array:
	var out := []
	for c: Dictionary in cars:
		if stage_i == BONUS:
			if c.get("bonus", false) and bonus_open:
				out.append(c)
			continue
		if c.get("bonus", false) or _ta_team(c) != TEAMS[team_i] or (maker_i >= 0 and c["maker"] != MAKERS[maker_i]):
			continue
		if owned is Dictionary and team_i != CUSTOM and not (owned as Dictionary).has(String(c["entry"])):
			continue
		if stage_i >= 0 and stage_of(c) != stage_i:
			continue
		out.append(c)
	out.sort_custom(func(a, b): return [not a.get("bonus", false), stage_of(a), MAKERS.find(a["maker"]),
			-int(a["max_speed_kmh"]), a["name"]] < [not b.get("bonus", false), stage_of(b), MAKERS.find(b["maker"]),
			-int(b["max_speed_kmh"]), b["name"]])
	return out


## The cars the player has (GpProgress.garage_entries, as the game: the Grand Prix won, the Extra Trials won), the
## time attack's and the Extra Trial's choice; null (every car) for the LINK BATTLE and `all_cars` (the tests).
static var all_cars := false
var _owned: Variant = null


func _owned_now() -> Variant:
	if vs_player != 0 or all_cars:
		return null
	if _owned == null:
		var d := {}
		for e in GpProgress.garage_entries():
			d[e] = true
		_owned = d
	return _owned


## The Extra Trial's car page for team `t` (GpData.TEAMS index): the player's cars of the team.
func open_extra_trial(cars: Array, t: int, m: int, manual_box: bool) -> void:
	_cars = cars
	manual = manual_box
	et_team = t
	team = maxi(TEAMS.find(GpData.TEAMS[t]), 0)
	maker = maxi(MAKERS.find(GpData.MAKERS[m]), 0)
	show_page(1)


## The trial of the car page's maker: its course (Race.EXTRA_TRIAL_COURSES), the team's STAGE 4 EXTRA of that maker.
func et_trial() -> Dictionary:
	var m := maxi(GpData.MAKERS.find(MAKERS[maker]), 0)
	return {"team": et_team, "maker": m, "course": int(Race.EXTRA_TRIAL_COURSES[GpData.TEAMS[et_team]][m]),
			"rival": ExtraTrialMenu.rival_entry(et_team, m)}


## The maker the list keeps to: the Extra Trial's, else every maker (-1).
func _list_maker() -> int:
	return maker if et_team >= 0 else -1


## The cars as CarPicker items.
static func picker_items(list: Array) -> Array:
	var items := []
	for c: Dictionary in list:
		items.append({"entry": c["entry"], "title": c["name"], "info": "", "maker": c["maker"],
				"handling": "GRIP" if c["grip"] > 0 else "DRIFT", "paint_entry": c.get("paint_entry", "")})
	return items


## The car page's choice (CarChooser) set from the menu: its cars, the player's, the team, the stage and maker, the
## teams offered, the gearbox; a team with a car of the stage first (`fixed_team`: that team only).
func _refresh_cars(fixed_team := -1) -> void:
	_bonus_open = GpProgress.pacman_open() or vs_player != 0   # (the LINK BATTLE: every car, the PAC-MAN too)
	_owned = null
	chooser.cars = _cars
	chooser.owned = _owned_now()
	chooser.team = team
	chooser.stage = stage
	chooser.maker = _list_maker()
	chooser.bonus_open = _bonus_open
	chooser.team_count = _team_count()
	chooser.manual = manual
	chooser.to_owned(fixed_team)
	chooser.refresh()


## The chooser changed (a car, a colour, the team, the decals): the team box, the trial's line, the keys.
func _on_chooser_changed() -> void:
	team = chooser.team
	_list = chooser.list
	if et_team >= 0:
		# the trial of this maker: its course and laps (the time attack's), the rival, won or not
		var et := et_trial()
		var ci := (int(et["course"]) - 1) / 2
		var rival := String(et["rival"])
		var rname := rival
		for c: Dictionary in _cars:
			if c["entry"] == rival:
				rname = c["name"]
		_ta_course.text = "%s %s  ·  %s  ·  %d LAPS  ·  VS %s%s" % [TEAMS[team], String(MAKERS[maker]).to_upper(),
				Race.COURSE_NAMES[ci], Race.LAPS_TA[ci], rname,
				"  ·  WON" if GpProgress.extra_trial_won(et_team, int(et["maker"])) else ""]
	var code: String = TEAMS[team]
	if stage == BONUS:
		_team_label.text = "BONUS"
		_team_logo.texture = null
	elif team == CUSTOM:
		_team_label.text = "CUSTOM"
		_team_logo.texture = null
	else:
		_team_label.text = "%s  %s" % [code, TEAM_SHOWN.get(code, Race.TEAM_NAMES[code])]
		_team_logo.texture = AssetPath.res("res://data/menu/team_logo_%s.png" % code)
		# (its PS1 pixels widened: CarChooser.logo_width)
		var h := _team_logo.size.y
		_team_logo.size.x = CarChooser.logo_width(_team_logo.texture, h)
	chooser.empty_text = ("BONUS: unlocked by winning the 16 Extra Trials (%d / 16)" % GpProgress.extra_trials_won()) \
			if stage == BONUS else ("No car yet: won in an Extra Trial" if stage == 4 else
			"No car of this team yet: the cars of a Grand Prix won") if _owned_now() != null else "No car"
	_car_keys()
	_glow.queue_redraw()


## The gearbox as the cars' pages show it.
static func gearbox_name(is_manual: bool) -> String:
	return "MANUAL" if is_manual else "AUTOMATIC"


## L2 / R2: the team (not in the Extra Trial, nor for BONUS: the PAC-MAN alone).
func _team_step(d: int) -> void:
	if et_team >= 0:
		return
	chooser.team_step(d)


## The teams offered: Custom in the time attack alone.
func _team_count() -> int:
	return TEAMS.size() if vs_player == 0 and et_team < 0 else CUSTOM


func _car_keys() -> void:
	if page == 0:
		_keys.set_keys("▲ ▼ course, mode, stage   ·   ◀ ▶ change   ·   Ⓐ select   ·   Ⓑ back" if vs_player == 0 else
				"▲ ▼ course, stage   ·   ◀ ▶ change   ·   Ⓐ select   ·   Ⓑ back")
	elif chooser.decals:
		_keys.set_keys("▲ ▼ slot   ·   ◀ ▶ decal   ·   Ⓐ keep   ·   Ⓑ Ⓧ cancel")
	else:
		# (the LINK BATTLE: A chooses the car, back to its lobby)
		var go := "Ⓐ select" if vs_player != 0 else "Ⓐ start"
		var team_keys := "" if et_team >= 0 or stage == BONUS else "L2 R2 team   ·   "
		_keys.set_keys("▲ ▼ car   ·   ◀ ▶ color   ·   %sⓍ decals   ·   Ⓨ gearbox   ·   %s   ·   Ⓑ back" % [
				team_keys, go])


## The course menu's boxes.
func _style(colour: Color, border: Color, width: int) -> StyleBoxFlat:
	return CarChooser._style(colour, border, width)


## The decals' thumbnails let go (Main on leaving).
static func clear_thumbs() -> void:
	CarChooser.clear_thumbs()


## Y: automatic / manual gearbox.
func _gearbox_step() -> void:
	manual = not manual
	chooser.manual = manual
	chooser.show_car()


## B on the car page: the course page (the LINK BATTLE: its lobby, car_back).
func _car_cancel() -> void:
	if vs_player == 2 or car_back_always or et_team >= 0:
		car_back.emit()
	else:
		show_page(0)


func _start() -> void:
	var ch := chooser.choice()
	if ch.is_empty():
		return
	if et_team >= 0:
		et_start.emit(et_trial(), ch["car"], ch["entry"], ch["paint"], manual)
		return
	start.emit(COURSES[course], ch["car"], ch["entry"], ch["paint"], manual)


# --- input and drawing --------------------------------------------------------------------------------------------

func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _wait.busy():
		# the keys wait for the next page
		if ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	var handled := true
	if page == 0:
		var rows: Array = [0, 1, 2] if vs_player == 0 else [0, 2]
		if ev.is_action_pressed("ui_left", true):
			_row_step(-1)
		elif ev.is_action_pressed("ui_right", true):
			_row_step(1)
		elif ev.is_action_pressed("ui_up", true) or ev.is_action_pressed("ui_down", true):
			var k := rows.find(_crow)
			_crow = rows[posmod(k + (-1 if ev.is_action_pressed("ui_up", true) else 1), rows.size())]
			_show_course()
		elif ev.is_action_pressed("ui_accept"):
			_wait.play(show_page.bind(1))
		elif ev.is_action_pressed("ui_cancel"):
			back.emit()
		else:
			handled = false
	elif chooser.decals:
		# the decal row (CarChooser): up / down the slot, left / right the decal, A keeps, B or X put back
		var a := _chooser_action(ev)
		if a != "":
			chooser.action(a)
		else:
			handled = ev is InputEventKey or ev is InputEventJoypadButton
	else:
		var a := _chooser_action(ev)
		if a in ["ui_up", "ui_down", "ui_left", "ui_right", "paint"]:
			chooser.action(a)
		elif ev.is_action_pressed("r4_next_music"):
			# R1 (M): the next song (R1 is also r4_team_next: no team step here)
			music_next.emit()
		elif ev.is_action_pressed("r4_team_prev"):
			music_prev.emit()
		elif ev.is_action_pressed("r4_team_next"):
			pass   # (E alone: nothing; L2 / R2 the team)
		elif ev.is_action_pressed("r4_maker_prev") or ev.is_action_pressed("r4_maker_next"):
			_team_step(-1 if ev.is_action_pressed("r4_maker_prev") else 1)
		elif ev.is_action_pressed("r4_gearbox"):
			_gearbox_step()
		elif ev.is_action_pressed("ui_accept"):
			_start()
		elif ev.is_action_pressed("ui_cancel"):
			_car_cancel()
		else:
			handled = false
	if handled:
		UiSound.cue_event(self, ev)   # (Main never hears the keys taken here)
		get_viewport().set_input_as_handled()


## An event as CarChooser's action ("" none): the directions, X (paint), A, B.
static func _chooser_action(ev: InputEvent) -> String:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		if ev.is_action_pressed(a, true):
			return a
	if ev.is_action_pressed("r4_paint"):
		return "paint"
	if ev.is_action_pressed("ui_accept"):
		return "accept"
	if ev.is_action_pressed("ui_cancel"):
		return "cancel"
	return ""


func _draw_glow(g: GlowLayer) -> void:
	if page == 0:
		var mb := Rect2(_map_box.position, _map_box.size)
		g.outline(mb, false, 0.1)
		CourseMap.draw(g, course, mb)
		g.outline(MENU_RECT, false, 0.4)
	else:
		var r: Variant = chooser.chosen_row_rect()
		if r != null:
			g.outline((r as Rect2).grow(-3), true, 0.8)
