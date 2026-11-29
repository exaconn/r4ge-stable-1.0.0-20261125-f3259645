## Main menu, after the title: GRAND PRIX (GrandPrixMenu), TIME ATTACK (TimeAttackMenu), EXTRA TRIAL
## (ExtraTrialMenu), VS BATTLE (VsMenu), LINK BATTLE (NetMenu: two machines on the network), GARAGE (GarageMenu),
## OPTIONS and EXIT (quits the game); the DEBUG menu (the race set-up menu of this recreation) is not listed:
## Shift+F5 opens it (Main).
## Left: the logo (the game's: R4, title_logo, 0729/002 TIM 0, 232 x 200 game pixels drawn twice as wide; here the
## "R4GE" letters alone, title_logo_r4ge_white, white outlined in black, one of the project's own files) and under it the
## buttons, grey 0x4a boxes as in the game's main menu (FUN_8002ef74) outlined like the light streaks of the title
## (GlowLayer): cream like head lights, the chosen one red like tail lights, a streak running round each outline.
## Behind, the lounge (not in the game; Main runs it): a demonstration in its own viewport, darkened by a vignette; R1
## / L1 the next / previous song. At the bottom the keys bar (KeysBar, as the other menus'), the song playing on its
## left after a small equaliser moved by the music (KeysBar.song_source, MusicEq); above it on the right, the version, faint.
class_name HomeMenu
extends Control

signal grand_prix_pressed
signal time_attack_pressed
signal vs_pressed
signal link_pressed
signal extra_trial_pressed
signal garage_pressed
signal options_pressed
signal exit_pressed
signal music_next                    # R1 in the lounge (Main: the next song)
signal music_random                  # R1 held in the lounge (Main: a song at random)
signal music_prev                    # L1 in the lounge (Main: the previous song)

const ITEMS := ["Grand Prix", "Time Attack", "Extra Trial", "VS Battle", "Link Battle", "Garage", "Options", "Exit"]
enum { GRAND_PRIX, TIME_ATTACK, EXTRA_TRIAL, VS_BATTLE, LINK_BATTLE, GARAGE, OPTIONS, EXIT }   # the buttons
const SCENE := "res://scenes/home_menu.tscn"
var _music_key := MusicKey.new()
var buttons: Array[Button] = []      # ITEMS order: the scene's GrandPrix, TimeAttack, ... Exit
## The lounge (set_lounge): a demonstration behind the menu, darkened by a vignette (black until its first picture);
## the song's title on the keys bar.
var lounge := false
var covered := false                 # set_covered
const FADE_IN := 0.8                 # s: the menu out of black when it opens (Main fades its music in as long)

@onready var _glow: GlowLayer = %Glow
@onready var _lounge_view: TextureRect = %LoungeView
@onready var _vignette: ColorRect = %Vignette
var _keys := KeysBar.new()      # (its song: KeysBar.song_source)
@onready var _fade: ColorRect = %Fade


static func make() -> HomeMenu:
	return (load(SCENE) as PackedScene).instantiate()


## The scene's nodes bound (scenes/home_menu.tscn: its layout edited there); up / down wrap round the buttons,
## left / right stay.
func _ready() -> void:
	for it in ITEMS:
		var b: Button = get_node("%" + String(it).replace(" ", ""))
		b.mouse_entered.connect(b.grab_focus)
		buttons.append(b)
	_glow.draw_fn = _draw_outlines
	_glow.cream_width = GlowLayer.THIN_CREAM
	buttons[GRAND_PRIX].pressed.connect(grand_prix_pressed.emit)
	buttons[TIME_ATTACK].pressed.connect(time_attack_pressed.emit)
	buttons[VS_BATTLE].pressed.connect(vs_pressed.emit)
	buttons[LINK_BATTLE].pressed.connect(link_pressed.emit)
	buttons[EXTRA_TRIAL].pressed.connect(extra_trial_pressed.emit)
	buttons[GARAGE].pressed.connect(garage_pressed.emit)
	buttons[OPTIONS].pressed.connect(options_pressed.emit)
	buttons[EXIT].pressed.connect(exit_pressed.emit)
	add_child(_keys)
	move_child(_keys, %Fade.get_index())
	_show_keys()
	# the version, bottom right, faint (project.godot application/config/version)
	# and the release's commit (NetLink.build_id: the CI's build_id.txt; the LINK BATTLE needs the same on both sides)
	var build := NetLink.build_id()
	(%Version as Label).text = "v" + str(ProjectSettings.get_setting("application/config/version", "?")) \
			+ ("" if build == "dev" else " (%s)" % build)
	_add_link()
	# over everything: the black the menu fades in from when it opens (FADE_IN s)
	visibility_changed.connect(func():
		if visible:
			_shown())
	if visible:
		_shown.call_deferred()   # shown before it was ready (made visible): opens all the same
	for i in buttons.size():
		var b := buttons[i]
		b.focus_neighbor_top = buttons[(i - 1 + buttons.size()) % buttons.size()].get_path()
		b.focus_neighbor_bottom = buttons[(i + 1) % buttons.size()].get_path()
		b.focus_neighbor_left = b.get_path()
		b.focus_neighbor_right = b.get_path()


## Opened: the focus on the first button, the menu out of black (FADE_IN s).
func _shown() -> void:
	if not covered:
		MenuFont.focus.call_deferred(buttons[0])
	_fade.modulate.a = 1.0
	var tw := _fade.create_tween()
	tw.tween_property(_fade, "modulate:a", 0.0, FADE_IN)


## Covered by a menu shown over it (`on`: the GARAGE, DEBUG), the lounge still running behind it, its music too: the logo,
## the buttons and their outlines, the version hidden and the focus given up; uncovered, the focus back on `back_to`.
func set_covered(on: bool, back_to := -1) -> void:
	covered = on
	for n in [%Logo, _glow, %Version, _link, _keys] + buttons:   # (its keys bar too: the page over it has its own)
		(n as CanvasItem).visible = not on
	if on:
		var f := get_viewport().gui_get_focus_owner()
		if f:
			f.release_focus()
	elif back_to >= 0:
		MenuFont.focus.call_deferred(buttons[back_to])


## The project's page, after the version (bottom right, as faint, brighter under the mouse): a monochrome GitLab
## icon (its address in the tooltip), opened in the browser on a click. The mouse's only (out of the pad's way: no focus).
const PAGE := "https://gitlab.com/snake_p/r4ge"
const GITLAB_ICON := "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path fill='#fff' d='m23.6004 9.5927-.0337-.0862L20.3.9814a.851.851 0 0 0-.3362-.405.8748.8748 0 0 0-.9997.0539.8748.8748 0 0 0-.29.4399l-2.2055 6.748H7.5375l-2.2057-6.748a.8573.8573 0 0 0-.29-.4412.8748.8748 0 0 0-.9997-.0537.8585.8585 0 0 0-.3362.4049L.4332 9.5015l-.0325.0862a6.0657 6.0657 0 0 0 2.0119 7.0105l.0113.0087.03.0213 4.976 3.7264 2.462 1.8633 1.4995 1.1321a1.0085 1.0085 0 0 0 1.2197 0l1.4995-1.1321 2.4619-1.8633 5.006-3.7489.0125-.01a6.0682 6.0682 0 0 0 2.0094-7.003z'/></svg>"
var _link: Button

func _add_link() -> void:
	var v := %Version as Label
	_link = Button.new()
	_link.flat = true
	_link.focus_mode = Control.FOCUS_NONE
	_link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_link.tooltip_text = PAGE
	var img := Image.new()
	img.load_svg_from_string(GITLAB_ICON, 4.0)   # (96 px, drawn at the text's height: sharp at any window size)
	img.generate_mipmaps()
	_link.icon = ImageTexture.create_from_image(img)
	_link.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_link.add_theme_constant_override("icon_max_width", 14)
	_link.add_theme_constant_override("h_separation", 5)
	_link.add_theme_font_override("font", v.get_theme_font("font"))
	_link.add_theme_font_size_override("font_size", v.get_theme_font_size("font_size"))
	var faint := v.get_theme_color("font_color")
	var lit := Color(1, 1, 1, 0.75)
	for k in ["font_color", "font_focus_color", "icon_normal_color", "icon_focus_color"]:
		_link.add_theme_color_override(k, faint)
	for k in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "icon_hover_color",
			"icon_pressed_color", "icon_hover_pressed_color"]:
		_link.add_theme_color_override(k, lit)
	for k in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		_link.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	_link.pressed.connect(func(): OS.shell_open(PAGE))
	add_child(_link)
	move_child(_link, v.get_index() + 1)
	# bottom right where the version was, the version moved left of it
	_link.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_link.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_link.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var w := _link.get_combined_minimum_size().x
	_link.offset_right = v.offset_right
	_link.offset_left = v.offset_right - w
	_link.offset_bottom = v.offset_bottom + 2.0
	_link.offset_top = v.offset_top - 2.0
	v.offset_right -= w + 6.0
	v.offset_left -= w + 6.0


## Each button's outline (GlowLayer): red for the chosen one, cream for the others, their streaks out of step.
func _draw_outlines(layer: GlowLayer) -> void:
	for i in buttons.size():
		layer.outline(Rect2(buttons[i].position, buttons[i].size), buttons[i].has_focus(), i * 0.37)


## The controls are live while a button of this menu has the focus (not under the options).
func _active() -> bool:
	# a Button first: `in` on the typed array raises an error for any other control (a slider of the options)
	var f := get_viewport().gui_get_focus_owner()
	return visible and f is Button and f in buttons


func _process(_delta: float) -> void:
	if lounge and _active():
		match _music_key.step():
			MusicKey.NEXT:
				music_next.emit()
			MusicKey.RANDOM:
				music_random.emit()


func _unhandled_input(ev: InputEvent) -> void:
	if not _active():
		return
	if lounge and ev.is_action_pressed("r4_next_music"):
		get_viewport().set_input_as_handled()    # (_process: R1 or M the next song, held one at random)
	elif lounge and ev.is_action_pressed("r4_team_prev"):
		# the lounge: L1 (or Q) the previous song
		music_prev.emit()
		get_viewport().set_input_as_handled()


## The lounge on (the demonstration's picture `tex`: behind the menu, under the vignette) or off (null: black).
func set_lounge(tex: Texture2D) -> void:
	lounge = tex != null
	_lounge_view.texture = tex
	_lounge_view.visible = lounge
	_vignette.visible = lounge
	_show_keys()


func _show_keys() -> void:
	var k := "▲ ▼ select   ·   Ⓐ choose"
	if lounge:
		k += "   ·   L1 R1 music"
	_keys.set_keys(k)
