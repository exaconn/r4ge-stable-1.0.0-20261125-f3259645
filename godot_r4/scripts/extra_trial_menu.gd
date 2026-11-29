## Extra Trial (main menu > EXTRA TRIAL), in the Grand Prix's style (black, GlowLayer outlines, KeysBar):
## - the team: the four team cards (GpCard, 0722) as the Grand Prix's team choice, without its message box; a team
##   whose Extra Trial is not open (GpProgress.extra_trial_open: its Grand Prix won in car 18 without a retry in the
##   final) stays grey and cannot be chosen; under each card its trial cars, under them all the chosen team's four
##   trials (one per maker: its course, Race.EXTRA_TRIAL_COURSES, and the trial's car, car 0x13 of that team and
##   maker: its STAGE 4 EXTRA, VULCANO / NIGHTMARE / UTOPIA / ECUREUIL), the ones won marked (GpProgress
##   .extra_trial_won: the duel finished first, recorded by Main; all 16 open the PAC-MAN, class BONUS, in the time
##   attack); left / right, A chooses (through the menus' Wait, the R logo: MenuWait), B goes back to the main menu;
## - the maker: the same four cards with the makers' pictures, as the Grand Prix's maker choice; under each its trial
##   (course, rival, won); a maker of which the player has no car of that team (the garage's, GpProgress
##   .garage_entries) stays grey and cannot be chosen; left / right, A chooses (team_chosen: Main shows the time
##   attack's car page for that team and maker, TimeAttackMenu.open_extra_trial), B goes back to the team.
## The layout is scenes/extra_trial_menu.tscn (edited in the scene; its nodes found by their unique names: the
## cards %Card0-3 and their %Count0-3, the trials' frame %TrialsBox with %Trial0-3 and %Locked in it).
class_name ExtraTrialMenu
extends Control

signal back
## The team (GpData.TEAMS index) and maker chosen, after the wait: Main shows the time attack's car page for them
## (TimeAttackMenu.open_extra_trial), the player's own cars, as the game's Extra Trial.
signal team_chosen(t: int, m: int)

enum Page { TEAM, MAKER }
const SCENE := "res://scenes/extra_trial_menu.tscn"
const GREY := Color(0.28, 0.28, 0.28)

var page := Page.TEAM
var team := 0
var maker := 0
var manual := false                              # the gearbox (kept for the car page)
var _cars := {}                                  # entry -> index.json item
var _cards: Array[GpCard] = []
var _open: Array[bool] = [false, false, false, false]   # the cards that can be chosen (read on showing the page)
var _counts: Array[Label] = []
var _trials: Array[Label] = []

@onready var _locked: Label = %Locked
@onready var _trials_box: Control = %TrialsBox
@onready var _glow: GlowLayer = %Glow
@onready var _keys: KeysBar = %Keys
@onready var _band: KeysBar = %Band
@onready var _wait: MenuWait = %Wait
@onready var _team_page: Control = %TeamPage


static func make() -> ExtraTrialMenu:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	for i in 4:
		var c: GpCard = get_node("%%Card%d" % i)
		c.gui_input.connect(_card_input.bind(i))
		_cards.append(c)
		_counts.append(get_node("%%Count%d" % i))
		_trials.append(get_node("%%Trial%d" % i))
	_glow.draw_fn = _draw_glow


## From the main menu: the team page, on the first open team. `cars`: Main's index.json list.
func open(cars: Array) -> void:
	for c: Dictionary in cars:
		_cars[c["entry"]] = c
	team = 0
	for t in 4:
		if GpProgress.extra_trial_open(t):
			team = t
			break
	_show(Page.TEAM, false)


## Back from the car page: the maker page as it was.
func back_to_makers() -> void:
	_show(Page.MAKER, false)


## True while the R logo's wait is on.
func waiting() -> bool:
	return _wait.busy()


func _show(p: Page, wait := true) -> void:
	if wait and p != page:
		_wait.play(func(): _show(p, false))
		return
	page = p
	_team_page.visible = true
	for i in 4:
		var base := 3 * i if p == Page.TEAM else 12 + 3 * i
		var pics: Array[Texture2D] = [GpData.card(base), GpData.card(base + 1), GpData.card(base + 2)]
		_cards[i].set_pictures(pics)
		_cards[i].caption = GrandPrixMenu.CARD_TEAMS[i] if p == Page.TEAM else String(GpData.MAKERS[i])
	if p == Page.TEAM:
		_show_team()
		_keys.set_keys("◀ ▶ team   ·   Ⓐ select   ·   Ⓑ back")
	else:
		_show_makers()
		_keys.set_keys("◀ ▶ maker   ·   Ⓐ select   ·   Ⓑ back")


## The team page: the cards (grey when closed), their trial cars, the chosen team's trials.
func _show_team() -> void:
	var open_n := 0
	for i in 4:
		var on := GpProgress.extra_trial_open(i)
		_open[i] = on
		open_n += 1 if on else 0
		_cards[i].modulate = Color.WHITE if on else GREY
		_cards[i].set_chosen(on and i == team)
		var n := _extras(i).size()
		_counts[i].text = ("%d STAGE 4 EXTRA cars" % n) if on else "locked"
		_counts[i].modulate = Color.WHITE if on else Color(0.6, 0.6, 0.6)
	var code: String = GpData.TEAMS[team]
	var is_open := GpProgress.extra_trial_open(team)
	_band.set_keys("EXTRA TRIAL  ·  TEAM SELECT   ·   %s   ·   %s   ·   %d / 16 trials won" % [
			Race.TEAM_NAMES[code], "trials open" if is_open else "trials locked", GpProgress.extra_trials_won()])
	_show_trials(is_open)
	_locked.visible = not is_open
	if open_n == 0:
		_locked.text = "No trial unlocked yet. Win a team's Grand Prix in its last car (car 18), " \
				+ "without a retry in the final, to open its Extra Trial."
	else:
		_locked.text = "This team's Extra Trial is locked: win its Grand Prix in car 18, without a " \
				+ "retry in the final."


## The maker page: the makers' cards, grey without a car of the player's of the team and maker; under each its
## trial; the trials' frame as on the team page.
func _show_makers() -> void:
	var has := _makers_with_cars()
	for i in 4:
		var on: bool = has[i]
		_open[i] = on
		_cards[i].modulate = Color.WHITE if on else GREY
		_cards[i].set_chosen(i == maker)
		var code: String = GpData.TEAMS[team]
		var won := GpProgress.extra_trial_won(team, i)
		_counts[i].text = ("WON" if won else Race.COURSE_NAMES[(int(Race.EXTRA_TRIAL_COURSES[code][i]) - 1) / 2]) \
				if on else "no car of yours"
		_counts[i].modulate = Color.WHITE if on else Color(0.6, 0.6, 0.6)
	_band.set_keys("EXTRA TRIAL  ·  MAKER SELECT   ·   %s   ·   %s" % [Race.TEAM_NAMES[GpData.TEAMS[team]],
			String(GpData.MAKERS[maker]).to_upper()])
	_show_trials(true)
	_locked.visible = false


## For each maker, whether the player has a car of the chosen team and that maker (the garage's).
func _makers_with_cars() -> Array[bool]:
	var out: Array[bool] = [false, false, false, false]
	for e in GpProgress.garage_entries(team):
		out[((int(e) - 18) / 20) % 4] = true
	return out


## The chosen team's four trials (maker, course, rival, won), the maker page's chosen one highlighted.
func _show_trials(shown: bool) -> void:
	var code: String = GpData.TEAMS[team]
	for m in 4:
		var rival := _rival(team, m)
		var won := GpProgress.extra_trial_won(team, m)
		_trials[m].text = "%s   →   %s   ·   %s%s" % [String(GpData.MAKERS[m]).to_upper(),
				Race.COURSE_NAMES[(int(Race.EXTRA_TRIAL_COURSES[code][m]) - 1) / 2],
				String(_cars.get(rival, {}).get("name", rival)), "   ·   WON" if won else ""]
		var col := GlowLayer.colour(true).lightened(0.35) if won else Color.WHITE
		if page == Page.MAKER and m != maker:
			col = col.darkened(0.45)
		_trials[m].add_theme_color_override("font_color", col)
		_trials[m].visible = shown


## The trial's car: car 0x13 of team t and maker m.
static func rival_entry(t: int, m: int) -> String:
	return _rival(t, m)


static func _rival(t: int, m: int) -> String:
	return "%04d" % (18 + (t * 4 + m) * 20 + 19)


## Team t's trial cars (index.json items): its four makers' STAGE 4 EXTRA.
func _extras(t: int) -> Array:
	var out: Array = []
	for m in 4:
		var e := _rival(t, m)
		if _cars.has(e):
			out.append(_cars[e])
	return out


func _step(d: int) -> void:
	if page == Page.TEAM:
		team = posmod(team + d, 4)
		_show_team()
	else:
		maker = posmod(maker + d, 4)
		_show_makers()


func _choose() -> bool:
	if page == Page.TEAM:
		if not GpProgress.extra_trial_open(team) or _extras(team).is_empty():
			return false
		# the maker page on the first maker with a car of the player's
		var has := _makers_with_cars()
		if not has[maker]:
			for m in 4:
				if has[m]:
					maker = m
					break
		_show(Page.MAKER)
		return true
	if not _open[maker]:
		return false
	_wait.play(func(): team_chosen.emit(team, maker))
	return true


func _card_input(ev: InputEvent, i: int) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or _wait.busy():
		return
	if i == (team if page == Page.TEAM else maker):
		UiSound.cue(self, UiSound.DECIDE if _choose() else UiSound.CANCEL)
	else:
		_step(i - (team if page == Page.TEAM else maker))
		UiSound.cue(self, UiSound.CURSOR)


func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _wait.busy():
		if ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	var sound := -1
	if ev.is_action_pressed("ui_left", true) or ev.is_action_pressed("ui_right", true):
		_step(-1 if ev.is_action_pressed("ui_left", true) else 1)
		sound = UiSound.CURSOR
	elif ev.is_action_pressed("ui_accept"):
		sound = UiSound.DECIDE if _choose() else UiSound.CANCEL
	elif ev.is_action_pressed("ui_cancel"):
		sound = UiSound.CANCEL
		if page == Page.MAKER:
			_show(Page.TEAM)
		else:
			back.emit()
	else:
		return
	get_viewport().set_input_as_handled()
	UiSound.cue(self, sound)


func _draw_glow(g: GlowLayer) -> void:
	var chosen := team if page == Page.TEAM else maker
	for i in 4:
		if _open[i] or i == chosen:
			g.outline(Rect2(_cards[i].position, _cards[i].size), i == chosen, i * 0.27)
	g.outline(Rect2(_trials_box.position, _trials_box.size), false, 0.5)
