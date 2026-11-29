## One player's half of the VS BATTLE's car page (VsMenu; three or four players: a quarter): the player's name and
## input, the team (its logo and name), then the Time Attack
## menu's car choice (CarChooser, at this size: LAYOUTS) of the settings page's stage: two players, top to bottom
## (the team box under the input, the list, then the car, its name and figures and its palette or decal row); three
## or four, side by side (the list on the left, the team box top right above the car); READY under the car. The player's own keys (VsMenu passes each
## player's menu actions, PlayerInputs.menu_action): up / down the car, left / right the colour, L2 / R2 the team, R1
## the next song (L1 the one before: `music`), X the decals (up / down the slot, left / right the decal, A keeps, B
## or X put back), Y the gearbox, A ready (the car locked; B takes it back), B on a car not ready: `cancel`.
## The layout is scenes/vs_car_panel.tscn (its labels; VsMenu's has one per player, `player` 0 to 3); with three or
## four players each panel a quarter of the screen (`compact`: COMPACT's places and sizes, LAYOUTS["quarter"]).
class_name VsCarPanel
extends Control

signal ready_changed
signal cancel
signal changed
signal music(d: int)

const TEXT := Color(1, 1, 1)
const SOFT := Color(1.0, 0.94, 0.74)
const W := 640.0

@export var player := 0              # 0 to 3
## The quarter-screen layout (three or four players): per label its top, its height, its font size.
## (everything above 306: the bottom ones clear of the keys' bar)
const COMPACT := {"Title": [6, 30, 24], "Input": [36, 16, 13], "State": [278, 26, 20]}
const HALF := {"Title": [24, 50, 36], "Input": [72, 23, 16], "State": [624, 36, 26]}
const SEMIBOLD := preload("res://data/fonts/BarlowCondensed-SemiBold.ttf")
## The team's place (its logo and name) in each layout and its words' size.
const TEAM_BOX := {"half": [Rect2(40, 104, 560, 34), 17], "quarter": [Rect2(330, 14, 296, 30), 13]}
## CarChooser's layouts: a half (two players) and a quarter (three or four) of the screen; the list's rows on one
## line (the maker's logo, the model, its top speed: no maker's name nor GRIP / DRIFT).
const LAYOUTS := {
	"half": {"list": Rect2(40, 172, 560, 210), "row_h": 30, "one_line": true, "logo": Vector2(28, 22), "name_fs": 13, "sub_fs": 11,
			"kmh_fs": 12, "tag_fs": 12, "caption_fs": 13, "picker": Rect2(40, 386, 560, 154), "zoom": 0.62,
			"lower": 0.2, "name_y": 536, "name_fs_car": 24, "info_y": 570, "info_fs": 12, "palette_y": 594,
			"swatch": Vector2(16, 22), "team_w": 44, "decal_box": 24, "decals_shown": 16, "box_fs": 9},
	"quarter": {"list": Rect2(14, 96, 280, 210), "row_h": 30, "one_line": true, "logo": Vector2(26, 20), "name_fs": 11, "sub_fs": 10,
			"kmh_fs": 10, "tag_fs": 11, "caption_fs": 11, "picker": Rect2(300, 68, 330, 140), "zoom": 0.75,
			"lower": 0.16, "name_y": 200, "name_fs_car": 18, "info_y": 228, "info_fs": 10, "palette_y": 250,
			"swatch": Vector2(13, 18), "team_w": 36, "decal_box": 20, "decals_shown": 10, "box_fs": 8},
}
var team := 0
var stage := 0                       # the settings page's (VsMenu)
var manual := false
var is_ready := false
var chooser: CarChooser
var _cars: Array = []
var _compact := false
var _team_box: Control               # the team: its logo and name
var _team_logo: TextureRect
var _team_name: Label

@onready var _title: Label = %Title
@onready var _input: Label = %Input
@onready var _team: Label = %Team
@onready var _state: Label = %State


func _ready() -> void:
	team = (player * 2 + player / 2) % 4   # each player another team at first (0, 2, 1, 3): different cars
	_team.visible = false   # (the team in its box)
	for n: String in ["Title", "State"]:
		(get_node("%" + n) as Label).add_theme_font_override("font", SEMIBOLD)
	_team_box = Control.new()
	_team_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_team_box)
	_team_logo = TextureRect.new()
	_team_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_team_logo.stretch_mode = TextureRect.STRETCH_SCALE
	_team_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_team_box.add_child(_team_logo)
	_team_name = Label.new()
	_team_name.add_theme_font_override("font", SEMIBOLD)
	_team_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_team_box.add_child(_team_name)
	_make_chooser()
	_place_team_box()


## The chooser at this panel's size (made again when the layout changes: its places are set when it is made).
func _make_chooser() -> void:
	if chooser:
		if not chooser.cars.is_empty():
			team = chooser.team   # (set up already: its team kept)
		chooser.queue_free()
	chooser = CarChooser.new()
	chooser.layout = LAYOUTS["quarter" if _compact else "half"]
	chooser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(chooser)
	move_child(chooser, 0)
	chooser.changed.connect(_show)


func picker() -> CarPicker:
	return chooser.picker


## The team box's place (its layout's), its logo on the left, its name after it.
func _place_team_box() -> void:
	var t: Array = TEAM_BOX["quarter" if _compact else "half"]
	var r: Rect2 = t[0]
	_team_box.position = r.position
	_team_box.size = r.size
	var h := r.size.y - 10
	_team_logo.position = Vector2(0, 5)
	_team_logo.size = Vector2(CarChooser.logo_width(_team_logo.texture, h) if _team_logo.texture else h, h)
	_team_name.position = Vector2(_team_logo.size.x + 14, 0)
	_team_name.size = Vector2(r.size.x - _team_logo.size.x - 14, r.size.y)
	_team_name.add_theme_font_size_override("font_size", t[1])


## The quarter-screen layout (`on`, three or four players) or the half's (two players): COMPACT or HALF.
func compact(on: bool) -> void:
	for n: String in COMPACT:
		var l := get_node("%" + n) as Label
		var v: Array = COMPACT[n] if on else HALF[n]
		l.offset_top = v[0]
		l.offset_bottom = v[0] + v[1]
		l.add_theme_font_size_override("font_size", v[2])
		if n != "State":
			# (three or four: the title and input left of the team box)
			l.offset_right = 320.0 if on else 600.0
	size = Vector2(640, 360 if on else 720)
	# READY under the car, right of the list
	var pr: Rect2 = LAYOUTS["quarter" if on else "half"]["picker"]
	_state.offset_left = pr.position.x
	_state.offset_right = pr.end.x
	if on != _compact or chooser == null:
		_compact = on
		_make_chooser()
	_place_team_box()


## The cars (Main's index.json list), the stage (the settings page's), the gearbox to start with; not ready.
func setup(cars: Array, manual_box: bool, stage_i := 0) -> void:
	_cars = cars
	manual = manual_box
	stage = stage_i
	is_ready = false
	_input.text = PlayerInputs.describe(player)
	_title.text = PlayerInputs.player_name(player)
	chooser.cars = cars
	chooser.owned = null                 # (the VS BATTLE: every car, the PAC-MAN too)
	chooser.team = team
	chooser.stage = stage
	chooser.maker = -1
	chooser.bonus_open = true
	chooser.team_count = TimeAttackMenu.CUSTOM
	chooser.manual = manual
	# the right stick: this player's pad alone (none on the keyboard)
	picker().stick_device = int(PlayerInputs.resolve()[player][0]) if player < PlayerInputs.count else -1
	chooser.refresh()


func _show() -> void:
	team = chooser.team
	var code: String = TimeAttackMenu.TEAMS[team]
	if stage == TimeAttackMenu.BONUS:
		_team_name.text = "BONUS"
		_team_logo.texture = null
	else:
		_team_name.text = "%s  %s" % [code, TimeAttackMenu.TEAM_SHOWN.get(code, Race.TEAM_NAMES[code])]
		_team_logo.texture = AssetPath.res("res://data/menu/team_logo_%s.png" % code)
	_place_team_box()   # (the logo's width from its picture)
	_state.text = "READY" if is_ready else "READY ?"
	_state.add_theme_color_override("font_color", GlowLayer.colour(true) if is_ready else SOFT)
	changed.emit()


## A menu action of this player (PlayerInputs.menu_action); the menu's sound.
func action(a: String) -> void:
	var sound: int = UiSound.CURSOR
	if is_ready:
		if a == "cancel":
			is_ready = false
			sound = UiSound.CANCEL
			ready_changed.emit()
		elif a != "accept":
			return
		else:
			sound = -1
	elif chooser.decals:
		if not chooser.action(a):
			return
		sound = UiSound.DECIDE if a == "accept" else (UiSound.CANCEL if a in ["cancel", "paint"] else UiSound.CURSOR)
	else:
		match a:
			"ui_left", "ui_right", "ui_up", "ui_down", "paint":
				chooser.action(a)
			"maker_prev", "maker_next":
				chooser.team_step(-1 if a == "maker_prev" else 1)
			"team_next":
				music.emit(1)
				return
			"team_prev":
				music.emit(-1)
				return
			"gearbox":
				manual = not manual
				chooser.manual = manual
				chooser.show_car()
			"accept":
				if chooser.choice().is_empty():
					sound = UiSound.CANCEL
				else:
					is_ready = true
					sound = UiSound.DECIDE
					ready_changed.emit()
			"cancel":
				UiSound.cue(self, UiSound.CANCEL)
				cancel.emit()
				return
			_:
				return
	if sound >= 0:
		UiSound.cue(self, sound)
	_show()


## The car chosen: {"car", "entry", "paint", "manual"} (VsMenu.start's).
func choice() -> Dictionary:
	return chooser.choice()
