## The menus' typeface: the game's own menu font (data/menu/font.png, child of 0722) is a tight bold condensed
## grotesque, which Barlow Condensed (SIL Open Font License, data/fonts/OFL.txt) matches closely. SemiBold for the
## text, Bold for the titles, Regular for the managers' messages. The race HUD keeps its own font.
class_name MenuFont
extends RefCounted

static var _theme: Theme
static var _bold: FontFile
static var _regular: FontFile


const THEME := "res://data/menu/menu_theme.tres"   # the menus' theme (SemiBold, 18 px), edited in the editor


## Theme to set on the root Control of a menu (the main menu, its options layer, the pause box).
static func theme() -> Theme:
	if _theme == null:
		_theme = load(THEME)
	return _theme


static func bold() -> FontFile:
	if _bold == null:
		_bold = load("res://data/fonts/BarlowCondensed-Bold.ttf")
	return _bold


## Not bold: the managers' messages, the cards' names.
static func regular() -> FontFile:
	if _regular == null:
		_regular = load("res://data/fonts/BarlowCondensed-Regular.ttf")
	return _regular


## The focus to `c` when it can take it (shown, focusable here: not under a FOCUS_BEHAVIOR_DISABLED parent), else
## nothing; grab_focus on a hidden or disabled control only warns (OPTIONS opened and closed, a menu hidden meanwhile).
static func focus(c: Control) -> void:
	if c == null or not c.is_inside_tree() or not c.is_visible_in_tree():
		return
	if c.get_focus_mode_with_override() == Control.FOCUS_NONE:
		return
	c.grab_focus()
