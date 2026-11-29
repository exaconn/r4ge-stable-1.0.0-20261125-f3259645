## The VS BATTLE menu (main menu > VS BATTLE; the game's overlay 0661), two pages:
## - the settings: the course (its map beside them, CourseMap), the laps 2-9 (_DAT_800f3be0, 3 at first), the
##   stage of the cars (not in the game: the Time Attack's classes, TimeAttackMenu.STAGES, BONUS the PAC-MAN), the
##   players 2-4 (not in the game: two), the cars, players included (_DAT_800ac754: 2-4, 0-2 AI rivals, game mode 3
##   from 3 cars; here up to 8), the rivals' level 0-3 (_DAT_800ac080: their setup R4.BIN 797 + 4 x course + level)
##   as the game's (FUN_8002b78c steps, ranges [low, high)), and the screen split for two (top / bottom as the game,
##   or left / right; three or four: in four); under them, what each player plays with (PlayerInputs). Up / down the
##   setting, left / right its value, A the cars (the R logo's wait, MenuWait), B the main menu;
## - the cars: the screen in two halves (VsCarPanel: the Time Attack's car choice, CarChooser, the list of the
##   stage's cars of a team; three or four players: in four quarters), each player choosing on their own keys at the
##   same time; R1 (L1) the next (previous) song: `music_next` / `music_prev`; once all are ready, the race (`start`);
##   B on a car not ready, the settings.
## The layout is scenes/vs_menu.tscn (edited in the scene): %Settings with %Box, %MapBox, %Row0-5 (Row6, STAGE's
## place, made here as a copy of Row5; the rows ROW_STEP apart), %Player0-3;
## %CarPage with the players' VsCarPanel (vs_car_panel.tscn) %Panel0-3.
class_name VsMenu
extends Control

signal back
## The race: course, the players' cars (car, entry, paint, gearbox: players 1 and 2, `more` players 3 and 4) and the
## settings.
signal start(course_id: int, p1: Dictionary, p2: Dictionary, laps: int, cars: int, level: int, vertical: bool,
		more: Array)
signal music_next
signal music_prev

const ROWS := ["COURSE", "LAPS", "STAGE", "PLAYERS", "CARS", "RIVALS' LEVEL", "SCREEN"]
const ROW_STEP := 52                 # the rows' spacing (seven in the box)
const SCENE := "res://scenes/vs_menu.tscn"
const TEXT := Color(1, 1, 1)
const SOFT := Color(1.0, 0.94, 0.74)
const CAR_KEYS := "▲ ▼ car   ·   ◀ ▶ color   ·   L2 R2 team   ·   Ⓧ decals   ·   Ⓨ gearbox   ·   Ⓐ ready   ·   Ⓑ back"

var course := 0                      # menu course 0..7 (TimeAttackMenu.COURSES)
var laps := 3
var stage := 0                       # TimeAttackMenu.STAGES index
var players := 2
var cars := 2
var level := 0
var vertical := false
var wins := [0, 0, 0, 0]             # counted by Main (not shown)
var row := 0
var _panels: Array[VsCarPanel] = []
var _rows: Array[Label] = []
const NO_INPUT := Color(1.0, 0.45, 0.35)   # a player without an input (PlayerInputs.missing): the VS BATTLE waits
const PLAYER_TEXT := Color(1, 0.94, 0.74)   # (the players' lines, as in the scene)
var _players: Array[Label] = []
var _cars: Array = []
var _manual := false

@onready var _settings: Control = %Settings
@onready var _car_page: Control = %CarPage
@onready var _box: Control = %Box
@onready var _map_box: Control = %MapBox
@onready var _keys: KeysBar = %Keys
@onready var _glow: GlowLayer = %Glow
@onready var _wait: MenuWait = %Wait


static func make() -> VsMenu:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	for i in ROWS.size():
		var r := get_node_or_null("%%Row%d" % i) as Label
		if r == null:
			r = (get_node("%Row5") as Label).duplicate()
			r.name = "Row%d" % i
			r.unique_name_in_owner = false
			get_node("%Row5").add_sibling(r)
		_rows.append(r)
	var top := _rows[0].offset_top
	for i in _rows.size():
		var h := _rows[i].offset_bottom - _rows[i].offset_top
		_rows[i].offset_top = top + i * ROW_STEP
		_rows[i].offset_bottom = _rows[i].offset_top + h
	for k in 4:
		_players.append(get_node("%%Player%d" % k))
		var p: VsCarPanel = get_node("%%Panel%d" % k)
		p.ready_changed.connect(_on_ready)
		p.cancel.connect(show_settings)
		p.changed.connect(_glow.queue_redraw)
		p.music.connect(func(d: int): (music_next if d > 0 else music_prev).emit())
		_panels.append(p)
	_glow.draw_fn = _draw_glow
	# (the settings' and the map's frames: their outline alone, no grey behind)
	for b: Control in [_box, _map_box]:
		b.add_theme_stylebox_override("panel", StyleBoxEmpty.new())


## The cars list (Main's index.json), the gearbox to start with, and the settings page.
func setup(car_list: Array, manual_box := false) -> void:
	_cars = car_list
	_manual = manual_box
	show_settings()


## The car previews (OPTIONS: reflections, faces, anti-aliasing).
func pickers() -> Array[CarPicker]:
	var out: Array[CarPicker] = []
	for p in _panels:
		out.append(p.picker())
	return out


## The settings page (back from a race, B on the cars).
func show_settings() -> void:
	_wait.cancel()
	_car_page.visible = false
	_settings.visible = true
	_refresh()


## The car page is showing (Main: its keys are read here, by player).
func choosing() -> bool:
	return is_visible_in_tree() and _car_page.visible


func _show_cars() -> void:
	_settings.visible = false
	_car_page.visible = true
	var four := players > 2
	for k in _panels.size():
		var p := _panels[k]
		p.visible = k < players
		p.compact(four)
		p.position = Vector2(640 * (k % 2), 360 * (k / 2) if four else 0)
		if p.visible:
			p.setup(_cars, _manual, stage)
	_keys.set_keys(CAR_KEYS)
	_glow.queue_redraw()


func _refresh() -> void:
	PlayerInputs.count = players
	var rivals := cars - players
	var values := [Race.COURSE_NAMES[course], str(laps), TimeAttackMenu.STAGES[stage], str(players),
			"%d  (%s)" % [cars, "no rival" if rivals == 0 else "%d AI rival%s" % [rivals, "s" if rivals > 1 else ""]],
			str(level) if rivals > 0 else "—",
			("LEFT / RIGHT" if vertical else "TOP / BOTTOM") if players == 2 else "IN FOUR"]
	for i in ROWS.size():
		_rows[i].text = "%s%s   %s" % ["▶ " if i == row else "   ", ROWS[i], "◀  %s  ▶" % values[i]]
		_rows[i].add_theme_color_override("font_color", GlowLayer.colour(true) if i == row else TEXT)
	var missing := PlayerInputs.missing()
	for k in 4:
		_players[k].visible = k < players
		_players[k].text = "%s:  %s" % [PlayerInputs.player_name(k), PlayerInputs.describe(k)]
		_players[k].add_theme_color_override("font_color", NO_INPUT if k in missing else PLAYER_TEXT)
	_keys.set_keys("▲ ▼ setting   ·   ◀ ▶ change   ·   Ⓐ cars   ·   Ⓑ back")
	_glow.queue_redraw()


func _step(d: int) -> void:
	match row:
		0:
			course = posmod(course + d, TimeAttackMenu.COURSES.size())
		1:
			laps = clampi(laps + d, 2, 9)
		2:
			stage = posmod(stage + d, TimeAttackMenu.STAGES.size())
		3:
			# the cars follow (as many rivals as before)
			var rivals := cars - players
			players = clampi(players + d, 2, 4)
			cars = clampi(players + rivals, players, 8)
		4:
			cars = clampi(cars + d, players, 8)
		5:
			if cars > players:
				level = clampi(level + d, 0, 3)
		6:
			if players == 2:
				vertical = not vertical
	_refresh()


## A player ready (or not any more): all of them, the race.
func _on_ready() -> void:
	for k in players:
		if not _panels[k].is_ready:
			return
	var more := []
	for k in range(2, players):
		more.append(_panels[k].choice())
	start.emit(TimeAttackMenu.COURSES[course], _panels[0].choice(), _panels[1].choice(), laps, cars, level, vertical,
			more)


func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _wait.busy():
		if ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	if _car_page.visible:
		# each player's own keys (PlayerInputs); nothing else goes through to the other menus
		var inputs := PlayerInputs.resolve()
		for k in players:
			var a := PlayerInputs.menu_action(k, ev, inputs)
			if a != "" and _car_page.visible:
				_panels[k].action(a)
		if ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
		return
	var handled := true
	if ev.is_action_pressed("ui_up", true):
		row = posmod(row - 1, ROWS.size())
		_refresh()
	elif ev.is_action_pressed("ui_down", true):
		row = posmod(row + 1, ROWS.size())
		_refresh()
	elif ev.is_action_pressed("ui_left", true):
		_step(-1)
	elif ev.is_action_pressed("ui_right", true):
		_step(1)
	elif ev.is_action_pressed("ui_accept"):
		# every player needs an input (OPTIONS > Input: none by default)
		var missing := PlayerInputs.missing()
		if missing.is_empty():
			_wait.play(_show_cars)
		else:
			_refresh()
			_keys.set_keys("%s: no input, choose one in OPTIONS > Input   ·   Ⓑ back" % ", ".join(
					missing.map(func(k: int): return PlayerInputs.player_name(k))))
	elif ev.is_action_pressed("ui_cancel"):
		back.emit()
	else:
		handled = false
	if handled:
		UiSound.cue_event(self, ev)   # (Main never hears the keys taken here)
		get_viewport().set_input_as_handled()


func _draw_glow(g: GlowLayer) -> void:
	if _settings.visible:
		var mb := Rect2(_map_box.position, _map_box.size)
		g.outline(Rect2(_box.position, _box.size), false, 0.1)
		g.outline(mb, false, 0.5)
		CourseMap.draw(g, course, mb)
	elif _car_page.visible:
		g.line(PackedVector2Array([Vector2(640, 24), Vector2(640, 660)]), GlowLayer.colour(false) * 0.7, 0.8)
		if players > 2:
			g.line(PackedVector2Array([Vector2(24, 360), Vector2(1256, 360)]), GlowLayer.colour(false) * 0.7, 0.8)
		# each player's chosen car, ringed in red (CarChooser)
		for k in players:
			var r: Variant = _panels[k].chooser.chosen_row_rect()
			if r != null:
				g.outline((r as Rect2).grow(-2), true, 0.3 + k * 0.2)
