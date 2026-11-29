## The garage (main menu > GARAGE): the player's progress as a dashboard of four panels in the menus' style (black,
## GlowLayer outlines, KeysBar), read from GpProgress (the game's memory card data) and Race.records:
## - PROGRESSION: the Grand Prix won, the cars in the garage (of TOTAL_CARS: 16 x 20, the seasons' 19 and the Extra
##   Trial's STAGE 4 EXTRA of each team and maker, and the PAC-MAN; not the custom cars), the trophies won, the
##   teams whose Extra Trial is open, the Extra Trials won (of 16) and the PAC-MAN (class BONUS) they open;
## - TROPHÉES: the nine trophies (922 + n, as the Grand Prix's win page shows them) as slots, the chosen one turning
##   in 3D (dark while not won), how many times it was won and what wins it (GpSeason.TROPHIES: the team and makers
##   whose season ends in car 18; trophy 1 any other win); left / right choose it;
## - RECORDS: each course's lap and race records, time attack and Grand Prix;
## - VOITURES: the garage per team and maker (cars n / 20, a bar each).
## B goes back to the main menu.
## The layout is scenes/garage_menu.tscn (edited in the scene): the panels %ProgressBox, %TrophyBox, %RecordsBox and
## %CarsBox with their labels, bars (a ColorRect, its fill %...Fill in it) and cells in them (moved with them); the
## values filled here by their unique names; the trophy's lit 3D view (%TrophyViewport shown by %TrophyView), the
## keys and the band.
class_name GarageMenu
extends Control

signal back

const SCENE := "res://scenes/garage_menu.tscn"
const CARS_PER := 20                             # a team and maker's cars: its seasons' (0..18), its Extra Trial's (19)
const TOTAL_CARS := 16 * CARS_PER + 1            # and the PAC-MAN
static var _names := {}                          # entry -> the car's name (_car_name)

var trophy := 1
var _counts: Array[int] = []
var _garage := {}                                # "t_m" -> cars
var _wins := 0
var _open: Array[bool] = []
var _et_won := 0

@onready var _glow: GlowLayer = %Glow
@onready var _keys: KeysBar = %Keys
@onready var _band: KeysBar = %Band
@onready var _vp: SubViewport = %TrophyViewport
@onready var _view: TextureRect = %TrophyView
@onready var _mi: MeshInstance3D = %Trophy
@onready var _progress_box: Control = %ProgressBox
@onready var _trophy_box: Control = %TrophyBox
@onready var _records_box: Control = %RecordsBox
@onready var _cars_box: Control = %CarsBox


static func make() -> GarageMenu:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_view.texture = _vp.get_texture()
	# turned in _process, at the display's rate: the engine's physics interpolation (between the 30 Hz ticks) off
	_vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_keys.set_keys("◀ ▶ trophy   ·   Ⓑ back")
	_glow.draw_fn = _draw_glow


static func _rect(n: Control) -> Rect2:
	return Rect2(n.position, n.size)


## From the main menu: the progress read again.
func open() -> void:
	_counts.clear()
	for n in 9:
		_counts.append(GpProgress.trophy_count(n))
	_garage.clear()
	for e in GpProgress.garage_entries():
		var k := (int(e) - 18) / 20
		var key := "%d_%d" % [k / 4, k % 4]
		_garage[key] = int(_garage.get(key, 0)) + 1
	_wins = GpProgress.wins()
	_open.clear()
	for t in 4:
		_open.append(GpProgress.extra_trial_open(t))
	_et_won = GpProgress.extra_trials_won()
	var cars := GpProgress.garage_entries().size() + (1 if GpProgress.pacman_open() else 0)
	_band.set_keys("GARAGE   ·   " + PlayerInputs.player_name(0) + "   ·   %d Grand Prix won   ·   %d / %d cars   ·   %d / 9 trophies" % [_wins, cars,
			TOTAL_CARS, _counts.filter(func(c): return c > 0).size()])
	_set_trophy(trophy)
	_show_progress()


func _set_trophy(n: int) -> void:
	trophy = posmod(n, 9)
	var mesh: Mesh = AssetPath.res("res://data/gp/trophy_%d/trophy_%d.obj" % [trophy, trophy])
	_mi.mesh = mesh
	TrophyLook.frame(_mi)
	# not won yet: its shape alone, dark
	TrophyLook.apply(_mi, _counts[trophy] > 0)
	_show_trophies()


func _process(delta: float) -> void:
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if is_visible_in_tree():
		_mi.rotate_y(delta * 0.8)
		TrophyLook.fit(_vp, _view.size, self)


func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var sound := -1
	if ev.is_action_pressed("ui_left", true) or ev.is_action_pressed("ui_right", true):
		_set_trophy(trophy + (-1 if ev.is_action_pressed("ui_left", true) else 1))
		sound = UiSound.CURSOR
	elif ev.is_action_pressed("ui_cancel"):
		sound = UiSound.CANCEL
		back.emit()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var slot := _slot_at(ev.position)
		if slot < 0:
			return
		_set_trophy(slot)
		sound = UiSound.CURSOR
	else:
		return
	get_viewport().set_input_as_handled()
	UiSound.cue(self, sound)


## The trophy slot under `p` (%Slot0-8), -1 none.
func _slot_at(p: Vector2) -> int:
	for n in 9:
		if (get_node("%%Slot%d" % n) as Control).get_global_rect().has_point(p):
			return n
	return -1


func _label(nm: String) -> Label:
	return get_node("%" + nm)


## A bar (its fill %<name>Fill in it) filled to `k`.
func _bar(nm: String, k: float) -> void:
	var fill: ColorRect = get_node("%" + nm + "Fill")
	var w := (fill.get_parent() as Control).size.x
	fill.visible = k > 0.0
	fill.size.x = w * clampf(k, 0.0, 1.0)


func _show_progress() -> void:
	var red := GlowLayer.colour(true)
	_label("PlayerName").text = PlayerInputs.player_name(0)
	_label("Wins").text = str(_wins)
	var cars := 1 if GpProgress.pacman_open() else 0
	for v in _garage.values():
		cars += int(v)
	_label("CarsCount").text = "%d / %d" % [cars, TOTAL_CARS]
	_bar("CarsBar", float(cars) / TOTAL_CARS)
	var won := 0
	for c in _counts:
		won += 1 if c > 0 else 0
	_label("TrophiesCount").text = "%d / 9" % won
	_bar("TrophiesBar", won / 9.0)
	_label("EtCount").text = "%d / 16" % _et_won
	_bar("EtBar", _et_won / 16.0)
	var pac := _label("Pacman")
	var pac_open := GpProgress.pacman_open()
	pac.text = "PAC-MAN (BONUS): %s" % ("open in Time Attack" if pac_open else "win every trial")
	pac.add_theme_color_override("font_color", Color.WHITE if pac_open else Color(0.55, 0.55, 0.55))
	for t in 4:
		(get_node("%%EtTeam%d" % t) as ColorRect).color = red * Color(1, 1, 1, 0.85) if _open[t] else Color(0.16, 0.16, 0.18)
		_label("EtTeamLabel%d" % t).add_theme_color_override("font_color",
				Color.WHITE if _open[t] else Color(0.5, 0.5, 0.5))
	# RECORDS: each course's lap and race, time attack and Grand Prix
	for k in 8:
		var ta := Race.records("ta", k)
		var gp := Race.records("gp", k)
		var vals := [ta[0], ta[1], gp[0], gp[1]]
		for i in 4:
			_label("Rec%d_%d" % [k, i]).text = RaceHud.fmt_ms(vals[i])
	# CARS: the garage per team and maker
	for t in 4:
		for m in 4:
			var n := int(_garage.get("%d_%d" % [t, m], 0))
			var l := _label("Cars%d%d" % [t, m])
			l.text = "%d / %d" % [n, CARS_PER]
			l.add_theme_color_override("font_color", Color.WHITE if n > 0 else Color(0.45, 0.45, 0.45))
			_bar("CarsBar%d%d" % [t, m], float(n) / CARS_PER)


## TROPHIES: the slots (the chosen one red), the chosen trophy's wins and what wins it.
func _show_trophies() -> void:
	var cream := GlowLayer.CREAM
	var red := GlowLayer.colour(true)
	for n in 9:
		var on := _counts[n] > 0
		(get_node("%%Slot%d" % n) as ColorRect).color = Color(0.13, 0.13, 0.15) if n != trophy else Color(0.3, 0.08, 0.08)
		_label("SlotNum%d" % n).add_theme_color_override("font_color", Color.WHITE if on else Color(0.45, 0.45, 0.45))
		var c := _label("SlotCount%d" % n)
		c.text = "×%d" % _counts[n] if on else "—"
		c.add_theme_color_override("font_color", cream if on else Color(0.4, 0.4, 0.4))
	var how: Array[String] = []
	for k in GpSeason.TROPHIES.size():
		if GpSeason.TROPHIES[k] == trophy:
			# the team's car 18 of either maker of the pair (GpSeason.entry)
			var names: Array[String] = []
			for m in [(k % 2) * 2, (k % 2) * 2 + 1]:
				names.append(_car_name("%04d" % (18 + ((k / 2) * 4 + m) * 20 + 18)))
			how.append("%s or %s  (%s)" % [names[0], names[1], GpData.TEAMS[k / 2]])
	_label("TrophyName").text = "Trophy %d" % (trophy + 1)
	var w := _label("TrophyWon")
	w.text = "won %d times" % _counts[trophy] if _counts[trophy] > 0 else "not won yet"
	w.add_theme_color_override("font_color", red.lightened(0.3) if _counts[trophy] > 0 else Color(0.55, 0.55, 0.55))
	_label("HowA").text = "any other win" if how.is_empty() else "GP finished in the"
	_label("HowB").visible = how.is_empty()
	_label("HowLine").visible = not how.is_empty()
	_label("HowLine").text = how[0] if not how.is_empty() else ""


## A car's name by its entry (DebugMenu.car_name), from index.json.
static func _car_name(entry: String) -> String:
	if _names.is_empty():
		for c in JSON.parse_string(FileAccess.get_file_as_string("res://data/cars/index.json")):
			_names[c["entry"]] = DebugMenu.car_name(c)
	return _names.get(entry, entry)


func _draw_glow(g: GlowLayer) -> void:
	g.outline(_rect(_progress_box), false, 0.1)
	g.outline(_rect(_trophy_box), true, 0.35)
	g.outline(_rect(_records_box), false, 0.6)
	g.outline(_rect(_cars_box), false, 0.85)
