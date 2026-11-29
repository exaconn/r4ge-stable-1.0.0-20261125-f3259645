## The race's loading screen, between the menu and the race's intro (FUN_8005a148, shown while the course loads),
## in this recreation's style (black, the menu font) with the game's texts (0658 TIM 1 / 2's sprites, lists of
## 0x800a1aa8 ... 0x800a1b5c):
## - Grand Prix: the race's date and time (the season's calendar, 0x800a1aa8 / 0x800a1ac8), a line, "Heat n : Race m"
##   or "Final GP : Race m" (0x800a1ae8), the attempt ("1st Attempt"... 0x800a1b28), the red and white chevrons;
## - the other modes: their line ("* Time Attack", "* Assoluto Trial"... 0x800a1b5c);
## - then "IN 'COURSE'", and the music: left / right go through the game's song list (0x800a0e54, "T.nn / TITLE",
##   T.00 RANDOM PLAY: _DAT_800f780c, 0..0xf), starting on the song the race would play.
## The game goes on once the course is loaded and 90 frames after the last change (0x5a); here once the race is built
## (`shown` once the page is in: Main then builds the race behind it and sets `loaded`), after AUTO frames, or 90
## frames after the last change, or at once with A / Start; fading in and out in FADE frames (60 Hz).
## `finished(track)`: the race's music_track ("auto" left as it was, else the chosen song's file).
## The layout is scenes/race_loading.tscn (edited in the scene): over the black, %Page (faded in and out) holds the
## Grand Prix's %GrandPrix (%Date, %Time, the line, %Heat, %Attempt) or the other modes' %Mode, the chevrons
## %Chevron (at chevron_trial_y out of the Grand Prix), %In, %Course and the music %Music (its arrows drawn here);
## the letters' spacing is their font's (a FontVariation each); the keys %Keys.
class_name RaceLoading
extends Control

signal finished(track: String)
signal shown                                     # the page in: the race can be built behind it

const SCENE := "res://scenes/race_loading.tscn"
const FPS := 60.0
@export var FADE := 30                           # 0x1e
@export var AUTO := 300
@export var AFTER_CHANGE := 90                   # 0x5a
@export var chevron_trial_y := 282.0             # the chevrons' top out of the Grand Prix (the scene's: the Grand Prix's)
const DATES := ["Saturday, 01 May 1999", "Saturday, 15 May 1999", "Thursday, 01 July 1999", "Thursday, 15 July 1999",
		"Friday, 24 September 1999", "Friday, 22 October 1999", "Friday, 26 November 1999",
		"Friday, 31 December 1999"]
const TIMES := ["11:30 AM", "05:30 PM", "08:45 PM", "06:30 AM", "12:00 PM", "09:45 PM", "03:00 PM", "11:45 PM"]
const HEATS := ["Heat 1 : Race 1", "Heat 1 : Race 2", "Heat 2 : Race 1", "Heat 2 : Race 2", "Final GP : Race 1",
		"Final GP : Race 2", "Final GP : Race 3", "Final GP : Race 4"]
const ATTEMPTS := ["1st Attempt", "2nd Attempt", "3rd Attempt", "4th Attempt"]
const TRIALS := ["* Assoluto Trial", "* Lizard Trial", "* Terrazi Trial", "* Age Solo Trial"]

var _own := ""                  # the title of a race's song not in the game's list
var gp_race := -1                                # the season's race (0..7), -1 out of the Grand Prix
var attempt := 0
var mode_line := "* Time Attack"
var course := ""
var song := 0                                    # 0 RANDOM PLAY, n: T.n (Race.SONGS[n - 1])
var t := 0
var _first_song := 0
var _track := "auto"
var _acc := 0.0
var _out := -1
var _changed_at := -1000
var loaded := false                              # the race built (Main): the screen can go

@onready var _page: Control = %Page
@onready var _music: Label = %Music
@onready var _keys: KeysBar = %Keys


static func make() -> RaceLoading:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_keys.set_keys("◀ ▶ music   ·   Ⓐ start")
	(%Chevron as TextureRect).texture = GpHeatCard.chevron_icon()
	_page.draw.connect(_draw_arrows)
	_fill()


## The race to come: its mode (0 time attack, 1 Grand Prix, 2 Extra Trial), the season's race and attempt (1..4),
## the Extra Trial's maker, the course (Race.COURSE_NAMES index), the team and whether the car is the PAC-MAN, and
## the music the race has now (Race.music_track).
func setup(mode: int, race: int, try_n: int, maker: int, k: int, team: int, bonus: bool, track_name: String) -> void:
	gp_race = race if mode == 1 else -1
	attempt = clampi(try_n - 1, 0, 3)
	mode_line = TRIALS[clampi(maker, 0, 3)] if mode == 2 else "* Time Attack"
	course = Race.COURSE_NAMES[k]
	_track = track_name
	if track_name == "auto":
		# the song the race would play (Race._music_file): the team's in the Grand Prix, the PAC-MAN's, else random
		if mode == 1:
			song = Race.TEAM_SONGS[team][k] + 1
		elif bonus:
			song = 15
		else:
			song = 0
	else:
		song = 0
		# (OPTIONS > Music: a song of the player's, or none)
		_own = "NO MUSIC" if track_name == "" else track_name.get_file().get_basename()
		for i in Race.SONGS.size():
			if MusicPlayer.xa(Race.SONGS[i]) == track_name:
				song = i + 1
				_own = ""
	_first_song = song
	if is_node_ready():
		_fill()


## The texts of the race to come.
func _fill() -> void:
	var gp := gp_race >= 0
	(%GrandPrix as Control).visible = gp
	(%Mode as Control).visible = not gp
	if gp:
		(%Date as Label).text = DATES[gp_race]
		(%Time as Label).text = TIMES[gp_race]
		(%Heat as Label).text = HEATS[gp_race]
		(%Attempt as Label).text = ATTEMPTS[attempt]
	else:
		(%Mode as Label).text = mode_line
		(%Chevron as Control).position.y = chevron_trial_y
	(%Course as Label).text = "'%s'" % course


func _title() -> String:
	if song <= 0:
		return _own if _own != "" and song == _first_song else "RANDOM PLAY"
	return "T.%02d  /  %s" % [song, MusicPlayer.TITLES.get(Race.SONGS[song - 1], "")]


## The chosen music as Race.music_track: as it was when unchanged.
func track() -> String:
	if song == _first_song:
		return _track
	if song <= 0:
		return MusicPlayer.xa(11 + randi() % 14)
	return MusicPlayer.xa(Race.SONGS[song - 1])


func _process(delta: float) -> void:
	_acc += delta * FPS
	while _acc >= 1.0:
		_acc -= 1.0
		t += 1
		if t == FADE + 1:
			shown.emit()
		if _out < 0 and loaded and t >= AUTO and t - _changed_at >= AFTER_CHANGE:
			_out = 0
		if _out >= 0:
			_out += 1
			if _out == FADE:
				finished.emit(track())
	queue_redraw()


func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or _out >= 0:
		return
	# silent: the menus' sounds are not played over the loading (its music choice is heard at once)
	if ev.is_action_pressed("ui_left", true) or ev.is_action_pressed("ui_right", true):
		song = posmod(song + (-1 if ev.is_action_pressed("ui_left", true) else 1), Race.SONGS.size() + 1)
		_changed_at = t
	elif (ev.is_action_pressed("ui_accept") or ev.is_action_pressed("r4_menu")) and loaded:
		_out = 0
	else:
		return
	get_viewport().set_input_as_handled()


func level() -> float:
	var a := clampf(float(t) / FADE, 0.0, 1.0)
	if _out >= 0:
		a = minf(a, 1.0 - float(_out) / FADE)
	return a


func _draw() -> void:
	var a := level()
	_page.modulate.a = a
	_keys.modulate.a = a
	if _music.text != _title():
		_music.text = _title()
	_page.queue_redraw()


## The music's arrows, 10 above its baseline, apart by its title's width (without the spacing after its last letter).
func _draw_arrows() -> void:
	var fv := _music.get_theme_font("font") as FontVariation
	var w := _music.get_minimum_size().x - (fv.spacing_glyph if fv else 0)
	var cy := _music.position.y + _music.get_theme_font("font").get_ascent(_music.get_theme_font_size("font_size")) - 10.0
	var cx := _music.position.x + _music.size.x / 2.0
	for side in [-1, 1]:
		var x: float = cx + side * maxf(w / 2.0 + 60.0, 300.0)
		_page.draw_colored_polygon(PackedVector2Array([Vector2(x - side * 8, cy - 11), Vector2(x + side * 10, cy),
				Vector2(x - side * 8, cy + 11)]), Color.WHITE)
