## Grand Prix (main menu > GRAND PRIX): the start of the season and its races, in this recreation's style (black,
## grey boxes, light-streak outlines: GlowLayer) with the game's rules (GpSeason), texts and pictures (GpData):
## - the rules presentation (GpRulesScene: the narration, the rules typed page after page on its clock, the 8
##   races as boxes, the heats, the qualifying places, the trophy); A / Start passes it, B goes back;
## - the team: the four team cards (0722) in the game's order, the chosen one outlined red and going through its
##   pictures (GpCard), its description under them (0723 message 34 + team);
##   left / right, A chooses, B goes back to the main menu;
## - the team's welcome (its table for race 1, message 0: the manager's portraits over the team's background);
## - the maker: the four maker cards over the manager's scene, the prompt (message 1) then the chosen maker's
##   description (messages 34 + maker); left / right, A chooses, B goes back to the team; then the manager's word on
##   it (message 24 + maker: FUN_800319ac state 2);
## - each race: its card first (GpHeatCard, menu screen 15: the heat, the race and circuit, the place needed), then
##   its page (the car over the screen, the course's map, the heat, the place needed, the chances left); A starts it
##   (`race_requested`, Main runs it and gives back `race_done`), B twice gives up the Grand Prix (Game Over);
## - the result (silent, GpResultBoard: the game's split-flap board): the place, each lap's time and the total,
##   passed or not; passed, the manager's message
##   (GpSeason.reaction), at the end of
##   a heat the new car (his message, then the car), then the next race; not passed, A tries again while chances
##   are left (B twice gives up), else the Grand Prix is over: the Game Over (GpGameOver, with the committee's
##   letter), then the main menu;
## - each race passed but the last, the season saved at once (GpProgress.save_season, resumed from the next race;
##   the game asks first, message 38: not here); after the last race of a heat the new car's delivery by the team's
##   transporter (TruckScene; A / Start skips it after 2 s), then the car: A goes on, B leaves the Grand Prix (the
##   season saved goes on from there);
## - the last race passed: the manager's last message (race 8's table), then the Grand Prix won: its trophy turning (GpSeason.trophy: 922 + n), the wins of that trophy, the cars added
##   to the garage, the team's Extra Trial when it opens (GpProgress.record_win); the saved season is cleared (also
##   when out of chances);
## - with a saved season, the Grand Prix opens on it: A resumes it, X starts a new one, B goes back.
## The music of each page as the game's (MusicPlayer moods, `music_changed`): the menus' SEQ (also for the talks after
## the races), the race screen's XA on the race pages, none on the result, the transporter's, the manager's last
## talk's SEQ, the Game Over's XA. The game's choice screens (FUN_80041cb4 team, FUN_80037264
## maker) step with left / right the same way, with the menus' sounds (UiSound: FUN_8004f554 0 the cursor, 1 a
## choice, 2 back, 3 the text box).
## From a page to another, the menus' Wait (MenuWait: the round R logo turning in 3D) as the game's pages have it
## while the next one loads (from black after a race).
## The pad's keys of the page at the bottom of the screen, between bars, as the game's menus have them (the page's
## buttons have their words alone).
class_name GrandPrixMenu
extends Control

## The layout is scenes/grand_prix_menu.tscn (edited in the scene): the cards %Card0-3, the texts %Big and %Line1-3
## and the buttons %ButtonLeft / %ButtonRight in %Info (their places: the pages other than the race's; the race page's
## texts at `race_text_y`), the race page's car in %RaceCar's place and
## its map in %MapBox, the result board %Board, the trophy's view %TrophyView (%TrophyViewport),
## the manager's %Dialogue.
signal back
signal race_requested(course_id: int, entry: String)
signal music_changed(mood: String, fade: float)

var manual := false                  # the gearbox of the races (Main's), shown with the car
const TALK_PAGES := [Page.INTRO, Page.MAKER, Page.TALK]   # the manager speaks
const TALK_FADE := 1.5               # s: the music faded out at the end of a talk
var _talk_cut := false               # the talk's end has faded the music out (the next page keeps silent)

enum Page { RESUME, RULES, TEAM, INTRO, MAKER, TALK, TRUCK, HEAT, RACE, RESULT, NEW_CAR, OVER, WON }
const MOODS := {Page.RESUME: "menu", Page.RULES: "", Page.TEAM: "menu", Page.INTRO: "menu", Page.MAKER: "menu",
		Page.TRUCK: "delivery", Page.RACE: "lobby", Page.RESULT: "", Page.NEW_CAR: "menu",
		Page.OVER: "over", Page.WON: ""}

## The cards (160 x 176 as exported: the game's 80 x 176 at its pixel aspect), at that size
const SCENE := "res://scenes/grand_prix_menu.tscn"
const MAP_LINE := 50.0                              # the map's frame: the course's line under the map
const MAP_WIDTH := 1.8                              # the race page's map, its lines thicker
const HEATS := ["HEAT 1", "HEAT 2", "FINAL"]
## The teams' names as their cards print them (0722, game order).
const CARD_TEAMS := ["Dig Racing Team", "R.C. Micro Mouse Mappy", "Pac Racing Club", "Racing Team Solvalou"]
## The race page's texts (%Big, %Line1-3) at these heights, the car under them; elsewhere the scene's.
@export var race_text_y := PackedFloat32Array([92.0, 178.0, 218.0, 250.0])
## The teams' tuning (game order DRT, MMM, PRC, RTS), shown on the right of the top band of the team choice.
const TUNINGS := ["Expert", "Easy", "Normal", "Hard"]
## The makers' handling (all their cars of index.json), shown in the top band of the maker choice.
const HANDLING := ["Drift", "Drift", "Grip", "Grip"]
const COMMENT := "*Mode : Comment"                  # the manager's talks: the game's information bar

var page := Page.RULES
var team := 0
var maker := 0
var season: GpSeason
var _cars := {}                      # entry -> index.json item
var _after_talk: Callable            # the page after a manager's message
var _quit_armed := false             # B pressed once on a race page
var _result := {}                    # the last race's: place, time_ms
var _passed := false
var _sel := 1                        # the button chosen with left / right (resume page): 0 left, 1 right
var _cards: Array[GpCard] = []
var _heat: GpHeatCard                # the race's card, while it shows
var _buttons: Array[Button] = []     # left (B, or X), right (A)
var _text_y := PackedFloat32Array()  # %Big, %Line1-3's heights in the scene (the pages other than the race's)
var _button_pos := Vector2()         # %ButtonLeft's place in the scene
var _right_edge := 0.0               # %ButtonRight's right edge in the scene (the button kept on it)
var _won := {}                       # GpProgress.record_win's, once per season won
var _truck: TruckScene               # the delivery, while it plays
var _rules: GpRulesScene             # the rules presentation, while it plays
var _over: GpGameOver                # the Game Over, while it shows
var _next := Page.RULES              # the page the wait goes to
var _talk_msg := {}                  # the manager's message of the TALK page
var music := ""                      # the page's MusicPlayer mood


@onready var _dialogue: DialogueBox = %Dialogue
@onready var _picker: CarPicker = %Picker
@onready var _glow: GlowLayer = %Glow
@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _keys: KeysBar = %Keys                   # the page's keys, at the bottom
@onready var _band: KeysBar = %Band                   # the information bar at the top (the choices, the manager's talks)
@onready var _info: Control = %Info                   # the race, result and new car texts
@onready var _big: Label = %Big
@onready var _line1: Label = %Line1
@onready var _line2: Label = %Line2
@onready var _line3: Label = %Line3
@onready var _board: GpResultBoard = %Board            # the result page's board
@onready var _map_title: Label = %MapTitle            # the race page's course, over its map
@onready var _stats_box: Control = %StatsBox           # the race page's table, under the car
@onready var _stats: GridContainer = %Stats
@onready var _course_stats: GridContainer = %CourseStats   # the course's, in its map's frame
@onready var _trophy_vp: SubViewport = %TrophyViewport
@onready var _trophy_view: TextureRect = %TrophyView
@onready var _trophy: MeshInstance3D = %Trophy
@onready var _wait: MenuWait = %Wait                  # the R logo between two pages
@onready var _race_car: Control = %RaceCar
@onready var _map_box: Control = %MapBox


static func make() -> GrandPrixMenu:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_picker.set_bare()
	# turned in _process, at the display's rate: the engine's physics interpolation (between the 30 Hz ticks) off
	_trophy_vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_keys.music = false   # (the Grand Prix's own music: no song on its keys bar)
	_dialogue.finished.connect(_dialogue_done)
	for i in 4:
		var c: GpCard = get_node("%%Card%d" % i)
		c.gui_input.connect(_card_input.bind(i))
		_cards.append(c)
	_buttons = [%ButtonLeft, %ButtonRight]
	_buttons[0].pressed.connect(_press_left)
	_buttons[1].pressed.connect(_press_a)
	_button_pos = _buttons[0].position
	_right_edge = _buttons[1].position.x + _buttons[1].size.x
	_text_y = PackedFloat32Array([_big.position.y, _line1.position.y, _line2.position.y, _line3.position.y])
	_trophy_view.texture = _trophy_vp.get_texture()
	_glow.draw_fn = _draw_glow
	visibility_changed.connect(func(): _picker.visible = visible and (page == Page.RACE or page == Page.NEW_CAR))


static func _rect(n: Control) -> Rect2:
	return Rect2(n.position, n.size)


## Trophy n on show, scaled to 2 units high and centred, its materials as the PS1 draws it (TrophyLook).
func _set_trophy(n: int) -> void:
	var mesh: Mesh = AssetPath.res("res://data/gp/trophy_%d/trophy_%d.obj" % [n, n])
	_trophy.mesh = mesh
	TrophyLook.apply(_trophy)
	TrophyLook.frame(_trophy, 1.9, 1.9)


func _process(delta: float) -> void:
	if _trophy_view.visible:
		_trophy.rotate_y(delta * 0.8)
		TrophyLook.fit(_trophy_vp, _trophy_view.size, self)


## The car preview (OPTIONS: reflections, faces, anti-aliasing).
func picker() -> CarPicker:
	return _picker


## From the start: the rules, then the team. `cars`: Main's index.json list.
func open(cars: Array) -> void:
	for c: Dictionary in cars:
		_cars[c["entry"]] = c
	team = 0
	maker = 0
	season = null
	_won = {}
	_show_now(Page.RESUME if GpProgress.has_season() else Page.RULES)


## Left (back to the main menu): what plays stops (the rules' narration, the scenes, the wait's next
## page), nothing of it comes back later.
func close() -> void:
	_wait.cancel()
	_next = Page.RESUME
	for n in [_rules, _truck, _heat, _over]:
		if n:
			n.queue_free()
	_rules = null
	_truck = null
	_heat = null
	_over = null
	_dialogue.visible = false
	_picker.visible = false
	page = Page.RESUME


## True while the R logo's wait is on (the keys wait for the next page).
func waiting() -> bool:
	return _wait.busy()


## Page p: through the wait from another page (the latest asked if several), at once from the heat's page to the race's.
## The end of a talk with the manager (to a page that is not one) fades the music out (TALK_FADE), unless that
## page has a song of its own.
func _show(p: Page) -> void:
	if page in TALK_PAGES and not p in TALK_PAGES and MOODS.get(p, "menu") == "menu" and music != "":
		_set_music("", TALK_FADE)
		_talk_cut = true
	if _wait.busy():
		_next = p
		return
	if p == page or (page == Page.HEAT and p == Page.RACE) or p == Page.RESULT:
		_show_now(p)
		return
	_next = p
	_wait.play(func(): _show_now(_next))


func _show_now(p: Page) -> void:
	page = p
	_quit_armed = false
	if MOODS.has(p) and not (_talk_cut and MOODS[p] == "menu"):
		_set_music(MOODS[p])
	_talk_cut = false
	if p != Page.TRUCK and _truck:
		_truck.queue_free()
		_truck = null
	if _rules:
		_rules.queue_free()   # (also on RULES again: a new presentation, not a second one)
		_rules = null
	if p != Page.HEAT and _heat:
		_heat.queue_free()
		_heat = null
	if p != Page.OVER and _over:
		_over.queue_free()
		_over = null
	var choosing := p == Page.TEAM or p == Page.MAKER
	for i in 4:
		_cards[i].visible = choosing
		if choosing:
			var base := 3 * i if p == Page.TEAM else 12 + 3 * i
			var pics: Array[Texture2D] = [GpData.card(base), GpData.card(base + 1), GpData.card(base + 2)]
			_cards[i].set_pictures(pics)
			_cards[i].caption = CARD_TEAMS[i] if p == Page.TEAM else String(GpData.MAKERS[i])
	_choose_card()
	_dialogue.visible = p in [Page.TEAM, Page.INTRO, Page.MAKER, Page.TALK]
	_map_title.visible = p == Page.RACE
	_stats_box.visible = p == Page.RACE
	_course_stats.visible = p == Page.RACE
	_trophy_view.visible = p == Page.WON
	_trophy_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if p == Page.WON else SubViewport.UPDATE_DISABLED
	_dialogue.show_portrait(not choosing)
	_picker.visible = visible and (p == Page.RACE or p == Page.NEW_CAR)
	if p == Page.RACE:
		_picker.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_picker.position = _race_car.position
		_picker.size = _race_car.size
	else:
		_picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_info.visible = p in [Page.RESUME, Page.RACE, Page.NEW_CAR, Page.WON]
	_board.visible = p == Page.RESULT
	_title.visible = not p in [Page.RULES, Page.INTRO, Page.TALK, Page.TRUCK, Page.HEAT,
			Page.OVER, Page.TEAM, Page.MAKER, Page.RESULT]
	_band.visible = p in [Page.TEAM, Page.INTRO, Page.MAKER, Page.TALK]
	_sel = 1
	_subtitle.visible = _title.visible
	_big.text = ""
	for l in [_line1, _line2, _line3]:
		l.text = ""
	match p:
		Page.RESUME:
			var sv := GpProgress.load_season()
			_subtitle.text = "SAVED SEASON"
			_big.text = "%s  ·  %s" % [GpData.TEAMS[sv.team], String(GpData.MAKERS[sv.maker]).to_upper()]
			_line1.text = "Next race: %d / 8  ·  %s" % [sv.race + 1, Race.COURSE_NAMES[GpSeason.FLOW[sv.race]]]
			var c: Dictionary = _cars.get(sv.entry(), {})
			_line2.text = "%s %s  ·  STAGE %d" % [String(c.get("maker", "")).to_upper(), c.get("name", ""), c.get("stage", 1)]
			_set_buttons("Ⓧ  New season", "Ⓐ  Resume")
		Page.TRUCK:
			_truck = TruckScene.make()
			add_child(_truck)
			move_child(_truck, _glow.get_index())
			_truck.build(team, maker, season.entry(), season.car, season.heat(), season.bracket, season.race)
			_truck.finished.connect(_truck_done)
		Page.HEAT:
			_heat = GpHeatCard.make()
			_heat.setup(season.race, season.course())
			add_child(_heat)
			move_child(_heat, _keys.get_index())
			_heat.finished.connect(func():
				if page == Page.HEAT:
					_show(Page.RACE))
		Page.RULES:
			# the game's presentation (FUN_8001c144): narration, timed text, scene; Start / A passes it
			_rules = GpRulesScene.make()
			add_child(_rules)
			move_child(_rules, _keys.get_index())
			_rules.finished.connect(func():
				if page == Page.RULES:
					_show(Page.TEAM))
			_set_keys("Ⓐ skip   ·   Ⓑ back")
		Page.TEAM:
			_subtitle.text = "TEAM SELECT"
			_show_tuning()
			_set_keys("◀ ▶ team   ·   Ⓐ select   ·   Ⓑ back")
			_dialogue.play(team, GpData.message(GpData.TEAM_SELECT, 34 + team))
		Page.INTRO:
			_band.set_keys(COMMENT)
			_set_keys("Ⓐ next   ·   Ⓑ skip")
			_dialogue.play(team, GpData.message(GpData.team_table(team, 0), 0))
		Page.MAKER:
			_show_handling()
			_set_keys("◀ ▶ maker   ·   Ⓐ select   ·   Ⓑ back")
			_dialogue.play(team, GpData.message(GpData.team_table(team, 0), 1), true)
		Page.TALK:
			_band.set_keys(COMMENT)
			_set_keys("Ⓐ next   ·   Ⓑ skip")
			_dialogue.play(team, _talk_msg)
		Page.RACE:
			_show_race()
		Page.RESULT:
			_show_result()
		Page.NEW_CAR:
			var c: Dictionary = _cars.get(season.entry(), {})
			_subtitle.text = "NEW CAR  ·  %s %s" % [GpData.TEAMS[team], String(GpData.MAKERS[maker]).to_upper()]
			_show_car()
			_big.text = String(c.get("name", ""))
			_line1.text = "STAGE %d  ·  %d km/h  ·  %s  ·  %s" % [c.get("stage", 1), c.get("max_speed_kmh", 0),
					"GRIP" if c.get("grip", 0) > 0 else "DRIFT", TimeAttackMenu.gearbox_name(manual)]
			_set_buttons("Ⓑ  Quit", "Ⓐ  Continue")
		Page.OVER:
			# out of chances the season is over; given up, a saved one stays
			if season != null and season.retired():
				GpProgress.clear_season()
			_over = GpGameOver.make()
			_over.letter = season != null and season.retired()
			add_child(_over)
			move_child(_over, _keys.get_index())
			_over.finished.connect(func():
				if page == Page.OVER:
					back.emit())
			_set_keys("Ⓐ main menu")
		Page.WON:
			if _won.is_empty():
				_won = GpProgress.record_win(season)
				GpProgress.clear_season()
			_set_trophy(int(_won["trophy"]))
			_subtitle.text = "REAL RACING ROOTS '99"
			_big.text = "GRAND PRIX WINNER"
			_line1.text = "%s  ·  %s" % [Race.TEAM_NAMES[GpData.TEAMS[team]], String(GpData.MAKERS[maker]).to_upper()]
			_line2.text = "Trophy %d  ·  won %d time%s   ·   %d Grand Prix won" % [int(_won["trophy"]) + 1,
					_won["trophy_count"], "s" if int(_won["trophy_count"]) > 1 else "", _won["wins"]]
			var unlocks := []
			if int(_won["new_cars"]) > 0:
				unlocks.append("%d car%s added to the garage" % [_won["new_cars"], "s" if _won["new_cars"] > 1 else ""])
			if _won["extra_trial"]:
				unlocks.append("Extra Trial %s unlocked" % GpData.TEAMS[team])
			_line3.text = "   ·   ".join(unlocks)
			_set_buttons("", "Ⓐ  Main menu")
	_keys.visible = p in [Page.RESUME, Page.RULES, Page.TEAM, Page.INTRO, Page.MAKER, Page.TALK, Page.RACE, Page.RESULT,
			Page.NEW_CAR, Page.OVER, Page.WON]
	if p in [Page.RESUME, Page.RACE, Page.RESULT, Page.NEW_CAR, Page.WON]:
		_set_keys(_buttons_keys())


func _set_music(m: String, fade := MusicPlayer.FADE) -> void:
	music = m
	music_changed.emit(m, fade)


## The keys' bar: "|  key : what  |  ...  |" as the game's (its parts given apart by "   ·   ").
func _set_keys(text: String) -> void:
	_keys.set_keys(text)


## The team choice's top band: the page, the team and its tuning.
func _show_tuning() -> void:
	_band.set_keys("GRAND PRIX  ·  TEAM SELECT   ·   %s" % Race.TEAM_NAMES[GpData.TEAMS[team]], "Tuning: %s" % TUNINGS[team])


## The maker choice's band: the maker's handling on the right.
func _show_handling() -> void:
	_band.set_keys("GRAND PRIX  ·  MAKER SELECT   ·   %s" % Race.TEAM_NAMES[GpData.TEAMS[team]], "Type: %s" % HANDLING[maker])


## The keys of the page's buttons (B or X on the left, A on the right; on the resume page left / right choose between
## them, A takes the chosen one).
func _buttons_keys() -> String:
	if _choosing():
		var back_key := "Ⓧ %s   ·   Ⓑ back" % _buttons[0].text.to_lower()
		return "◀ ▶ choose   ·   Ⓐ confirm   ·   %s" % back_key
	var parts: Array[String] = []
	for b in [_buttons[1], _buttons[0]]:
		if b.text != "":
			var k := "Ⓐ" if b == _buttons[1] else "Ⓑ"
			parts.append("%s %s" % [k, b.text.to_lower()])
	if page == Page.RACE:
		parts.append("Ⓧ transmission")
		parts.append("Ⓑ give up")
	return "   ·   ".join(parts)


## The page's two buttons are a choice (left / right, then A).
func _choosing() -> bool:
	return page == Page.RESUME


## The chosen card of the choice screens (it goes through its pictures).
func _choose_card() -> void:
	var cur := team if page == Page.TEAM else maker
	for i in 4:
		_cards[i].set_chosen((page == Page.TEAM or page == Page.MAKER) and i == cur)


func _set_buttons(b_text: String, a_text: String) -> void:
	for b in _buttons:
		b.position.y = _button_pos.y
	_buttons[0].position.x = _button_pos.x
	# the texts: on the race page at the top left (the car under them), elsewhere under the screen's middle
	var ys := race_text_y if page == Page.RACE else _text_y
	for k in 4:
		[_big, _line1, _line2, _line3][k].position.y = ys[k]
	# the keys are in the bar at the bottom: the buttons have their words alone
	# shown for the choices only (left / right then A); elsewhere the bar alone tells the keys
	_buttons[0].text = PadIcons.bare(b_text)
	_buttons[0].visible = b_text != "" and _choosing()
	_buttons[1].text = PadIcons.bare(a_text)
	_buttons[1].visible = a_text != "" and _choosing()
	# each button as wide as its word (its outline with it), the right one kept on the right edge
	for b in _buttons:
		var w := MenuFont.bold().get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		b.size.x = maxf(w + 48.0, 96.0)
	_buttons[1].position.x = _right_edge - _buttons[1].size.x


## The car of the season on show (the bare picker).
func _show_car() -> void:
	# nearer in the race page's frame, else as the Time Attack's
	_picker.bare_zoom = 0.8 if page == Page.RACE else CarPicker.BARE_ZOOM
	_picker.bare_lower = 0.22 if page == Page.RACE else CarPicker.BARE_LOWER
	var c: Dictionary = _cars.get(season.entry(), {})
	_picker.set_items([{"entry": season.entry(), "title": String(c.get("name", "")), "info": "",
			"maker": c.get("maker", "")}], 0)
	_picker.reset_view()


func _show_race() -> void:
	_show_car()
	var k := season.course()
	_subtitle.text = "%s  ·  RACE %d / 8" % [HEATS[season.heat()], season.race + 1]
	_map_title.text = Race.COURSE_NAMES[k]
	_line1.text = "To qualify: %s" % ("1st place" if season.qualify_place() == 1 else "top %d" % season.qualify_place())
	_line2.text = "Chances: %d / 4" % season.chances()
	# added (the game keeps it hidden): the car's target time, 1st under it the race's best result (more points
	# toward the next car); the two first heats only
	var target := target_ms()
	_line3.text = "Target time: %s  (1st under it: a better car)" % time_text(target) if target > 0 else ""
	_show_stats()
	_show_course(k)
	# B twice gives up (the keys' bar tells it): no button for it
	_set_buttons("", "Ⓐ  Start")


## X / square on the race page: automatic / manual, for this race and the next ones of the season.
func _toggle_gearbox() -> void:
	manual = not manual
	_show_stats()


## The race page's table: the car of the season (index.json, its car.json's gears), its gearbox and the team's tuning.
func _show_stats() -> void:
	var c: Dictionary = _cars.get(season.entry(), {})
	var f := "res://data/cars/car_%s/car.json" % season.entry()
	var gears := 0
	if FileAccess.file_exists(f):
		gears = int(JSON.parse_string(FileAccess.get_file_as_string(f)).get("top_gear", 0))
	var rows := [["Model", c.get("name", "")], ["Stage", str(int(c.get("stage", 1)))],
			["Maker", c.get("maker", "")], ["Top speed", "%d km/h" % c.get("max_speed_kmh", 0)],
			["Type", HANDLING[maker]], ["Gears", str(gears)],
			["Transmission", TimeAttackMenu.gearbox_name(manual).capitalize()], ["Tuning", TUNINGS[team]]]
	_fill_table(_stats, rows)


## The race page's line of course k, in its map's frame: its city and country (the race sheet's, GpHeatCard), its lap
## (the path's length: path units are 2 cm, as the speed's).
func _show_course(k: int) -> void:
	var f := "res://data/courses/course_%04d/course.json" % (k * 2 + 1)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f))
	var units := 0
	for seg: Dictionary in d["segments"]:
		units += int(seg["h"][14])
	_fill_table(_course_stats, [["City", GpHeatCard.CITIES[k]], ["Country", GpHeatCard.COUNTRIES[k]],
			["Length", "%.2f km" % (units * R4.UNIT / 1000.0)]])


func _fill_table(grid: GridContainer, rows: Array) -> void:
	for n in grid.get_children():
		grid.remove_child(n)
		n.queue_free()
	for r: Array in rows:
		grid.add_child(_stat_label(r[0], Color(1, 0.94, 0.74), MenuFont.regular()))
		grid.add_child(_stat_label(r[1], Color.WHITE, MenuFont.bold()))


func _stat_label(text: String, col: Color, font: FontFile) -> Label:
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", col)
	return l


func _show_result() -> void:
	var place: int = _result.get("place", 0)
	var heat := mini(season.race / 2, 2)
	var head := "%s - Race %d  /  Course \"%s\"" % [GpHeatCard.HEATS[heat], GpHeatCard.RACE_IN_HEAT[season.race],
			GpHeatCard.NAMES[season.course()]]
	var why := ""
	if not _passed:
		why = "NO MORE CHANCES" if season.retired() else "YOU DID NOT QUALIFY\nCHANCES LEFT : %d" % season.chances()
	_board.setup(head, place, _passed, _passed and season.places[season.race] == 0, why, _result.get("laps_ms", []),
			int(_result.get("time_ms", -1)), target_ms())
	if _passed or season.retired():
		_set_buttons("", "Ⓐ  Continue")
	else:
		_set_buttons("Ⓑ  Give up", "Ⓐ  Retry")


## A manager's message (`msg` of table `entry`), then `after`.
func _talk(entry: int, msg: int, after: Callable) -> void:
	_after_talk = after
	var m := GpData.message(entry, msg)
	if m.is_empty():
		after.call()
		return
	_talk_msg = m
	_show(Page.TALK)


## A time as the menus write it: 2'34"500.
static func time_text(ms: int) -> String:
	return "%d'%02d\"%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]


## The season car's target times (frames, drivetrain +0x1e8: the two races of a heat; GpSeason.record).
func _targets() -> Array:
	var f := "res://data/cars/car_%s/car.json" % season.entry()
	if not FileAccess.file_exists(f):
		return []
	return JSON.parse_string(FileAccess.get_file_as_string(f)).get("gp_target_frames", [])


## The target time of the season's race (ms): 1st under it is the race's best result (GpSeason.record, the two first
## heats); -1 when it has none (the final). Shown on the race's card and its result (added: the game hides it).
func target_ms() -> int:
	var targets := _targets()
	if season.race >= 4 or targets.size() != 2 or int(targets[season.race % 2]) <= 0:
		return -1
	return Race.game_ms(int(targets[season.race % 2]))


## Main's race is over: finished (place 1..8, time_ms) or left (place 0).
func race_done(result: Dictionary) -> void:
	_result = result
	_passed = season.record(int(result.get("place", 0)), int(result.get("time_ms", 1 << 30)), _targets())
	_show(Page.RESULT)


## After a race passed: the manager's message, the new car at the end of a heat, then the next race or the win.
func _after_pass() -> void:
	# the menus' song after the silent result (back from the race the menus start SEQ 0 again, rec_8007ada4; the
	# talk's FUN_8003baa8 keeps it), the last talk its own (FUN_8003baa8: SEQ 1)
	_set_music("final" if season.race == 7 else "menu")
	_talk(GpData.team_table(team, season.race), season.reaction(), func():
		if season.race == 7:
			_show(Page.WON)
		elif season.award():
			# the season saved from the next race on, with its new car
			var sv := season.to_dict()
			sv["race"] = season.race + 1
			GpProgress.save_season(sv)
			_show(Page.TRUCK)
		else:
			season.next()
			GpProgress.save_season(season.to_dict())
			_show(Page.HEAT))


## The delivery over (or skipped): the manager's word on the new car (the menus' song again, FUN_80039fdc), then
## the car.
func _truck_done() -> void:
	if page != Page.TRUCK:
		return
	_set_music("menu")
	_talk(GpData.team_table(team, season.race + 1), season.award_message(), func(): _show(Page.NEW_CAR))


func _dialogue_done() -> void:
	match page:
		Page.INTRO:
			_show(Page.MAKER)
		Page.TALK:
			_after_talk.call()


func _step(d: int) -> void:
	if page == Page.TEAM:
		team = posmod(team + d, 4)
		_dialogue.play(team, GpData.message(GpData.TEAM_SELECT, 34 + team))
		_show_tuning()
	elif page == Page.MAKER:
		maker = posmod(maker + d, 4)
		_show_handling()
		_dialogue.play(team, GpData.message(GpData.team_table(team, 0), 34 + maker), true)
	_choose_card()


func _choose() -> void:
	if page == Page.TEAM:
		_show(Page.INTRO)
	elif page == Page.MAKER:
		season = GpSeason.new(team, maker)
		_talk(GpData.team_table(team, 0), 24 + maker, func(): _show(Page.HEAT))


func _press_a() -> void:
	match page:
		Page.RESUME:
			season = GpProgress.load_season()
			team = season.team
			maker = season.maker
			_show(Page.HEAT)
		Page.RACE:
			race_requested.emit(season.course_id(), season.entry())
		Page.RESULT:
			if _passed:
				_after_pass()
			elif season.retired():
				_show(Page.OVER)
			else:
				race_requested.emit(season.course_id(), season.entry())
		Page.NEW_CAR:
			season.next()
			_show(Page.HEAT)
		Page.OVER:
			_over.skip()
		Page.WON:
			back.emit()


## The left button: a new season (resume page), else B's.
func _press_left() -> void:
	match page:
		Page.RESUME:
			_show(Page.RULES)
		_:
			_press_b()


## B on the new car's page: the Grand Prix left; on a race page, or a result not passed with chances left: once to arm, twice to give up the Grand Prix.
func _press_b() -> void:
	if page == Page.NEW_CAR:
		# the new car's page: the Grand Prix left, its season saved (resumed at the next race)
		back.emit()
		return
	if page != Page.RACE and not (page == Page.RESULT and not _passed and not season.retired()):
		return
	if not _quit_armed:
		_quit_armed = true
		_set_keys("Ⓑ again to give up the Grand Prix")
		return
	_show(Page.OVER)


## A click on a card: chooses it, a click on the chosen one goes on.
func _card_input(ev: InputEvent, i: int) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	var cur := team if page == Page.TEAM else maker
	if i == cur:
		_choose()
	else:
		_step(i - cur)


func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var handled := true
	var sound := -1
	if _wait.busy():
		# the keys wait for the next page
		if ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		return
	if page == Page.RESULT and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		# the result page has no buttons: a click is A
		_press_a()
		get_viewport().set_input_as_handled()
		return
	if page == Page.OVER:
		if ev.is_action_pressed("ui_accept") or ev.is_action_pressed("ui_cancel") or ev.is_action_pressed("r4_menu"):
			if _over.t >= GpGameOver.PRESS_FROM and not _over.leaving():
				sound = UiSound.DECIDE
			_over.skip()
		else:
			handled = false
	elif page == Page.TRUCK:
		if ev.is_action_pressed("ui_accept") or ev.is_action_pressed("r4_menu"):
			_truck.skip()
		else:
			handled = false
	elif page == Page.RULES and (ev.is_action_pressed("ui_accept") or ev.is_action_pressed("r4_menu")):
		_rules.skip()
		sound = UiSound.DECIDE
	elif page == Page.HEAT:
		# FUN_800306d0: any button, once the card has been up 3 s; A (or a click) at once
		if ev.is_action_pressed("ui_accept") or ev is InputEventMouseButton and ev.pressed \
				and ev.button_index == MOUSE_BUTTON_LEFT:
			_heat.skip(true)
		elif ev.is_action_pressed("ui_cancel") or ev.is_action_pressed("r4_menu"):
			_heat.skip()
		else:
			handled = false
	elif _choosing() and (ev.is_action_pressed("ui_left", true) or ev.is_action_pressed("ui_right", true)):
		_sel = 0 if ev.is_action_pressed("ui_left", true) else 1
		sound = UiSound.CURSOR
	elif ev.is_action_pressed("ui_accept") and _choosing():
		sound = UiSound.DECIDE
		if _sel == 0:
			_press_left()
		else:
			_press_a()
	elif ev.is_action_pressed("ui_accept"):
		sound = UiSound.DECIDE
		match page:
			Page.INTRO, Page.TALK:
				sound = UiSound.TEXT
				_dialogue.advance()
			Page.TEAM, Page.MAKER:
				_choose()
			_:
				_press_a()
	elif ev.is_action_pressed("ui_cancel"):
		sound = UiSound.CANCEL
		match page:
			Page.RESUME, Page.RULES, Page.TEAM:
				back.emit()
			Page.INTRO:
				_show(Page.MAKER)   # skips the welcome
			Page.MAKER:
				_show(Page.TEAM)
			Page.TALK:
				_dialogue.skip()
			_:
				_press_b()
	elif ev.is_action_pressed("r4_paint") and page == Page.RESUME:
		_show(Page.RULES)
	elif ev.is_action_pressed("r4_paint") and page == Page.RACE:
		_toggle_gearbox()
		sound = UiSound.CURSOR
	elif ev.is_action_pressed("ui_left", true) and (page == Page.TEAM or page == Page.MAKER):
		_step(-1)
		sound = UiSound.CURSOR   # FUN_80041cb4: FUN_8004f554(0) on each step
	elif ev.is_action_pressed("ui_right", true) and (page == Page.TEAM or page == Page.MAKER):
		_step(1)
		sound = UiSound.CURSOR
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
		# the menu takes its keys before Main's _input (which sounds the other menus' keys)
		if sound >= 0:
			UiSound.cue(self, sound)


func _draw_glow(g: GlowLayer) -> void:
	if _dialogue.visible:
		g.outline_shape(_dialogue.shape(), false, 0.15)
		var edge := _dialogue.picture_shape()
		if not edge.is_empty():
			g.outline_shape(edge, false, 0.55)
	if _heat:
		_heat.draw_glow(g)
	if page == Page.WON:
		g.outline(_rect(_trophy_view), false, 0.3)
	if page == Page.TEAM or page == Page.MAKER:
		var cur := team if page == Page.TEAM else maker
		for i in 4:
			g.outline(Rect2(_cards[i].position, _cards[i].size), i == cur, i * 0.27)
	if page == Page.RACE:
		g.outline(_rect(_map_box), false, 0.4)
		g.outline(Rect2(_stats_box.global_position - global_position, _stats_box.size), false, 0.7)
		var map := _rect(_map_box)
		map.size.y -= MAP_LINE
		CourseMap.draw(g, season.course(), map, MAP_WIDTH)
	if _info.visible:
		for i in _buttons.size():
			var b := _buttons[i]
			if b.visible:
				g.outline(Rect2(b.position, b.size), i == (_sel if _choosing() else 1), i * 0.4)
