## DEBUG (Shift+F5) > the menus' animations played on demand, over everything (Main runs them): the Grand Prix rules
## presentation, the new car's delivery (team, maker, heat), the title sequence.
## The layout is scenes/tests_tab.tscn (edited in the scene): each button's animation is its metadata `what`; the
## choices %Team, %Maker and %Heat; %Extra the truck's row.
class_name TestsTab
extends VBoxContainer

signal run(what: String, args: Dictionary)

const SCENE := "res://scenes/tests_tab.tscn"

@onready var _team: OptionButton = %Team
@onready var _maker: OptionButton = %Maker
@onready var _heat: OptionButton = %Heat
@onready var extra: HBoxContainer = %Extra        # the truck's row: room for another button at its end (Main: Reset the save)


static func make() -> TestsTab:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_bind(self)


# (Ⓐ / Start skips an animation, as in the game; Ⓑ goes back)
func _bind(n: Node) -> void:
	for c in n.get_children():
		if c is Button and c.has_meta("what"):
			var what: String = c.get_meta("what")
			(c as Button).pressed.connect(func(): run.emit(what, args()))
		elif c is HBoxContainer:
			_bind(c)


## The choices: team and maker (game order), the heat, the course (the game's index, chosen in the menu order).
func args() -> Dictionary:
	return {"team": _team.selected, "maker": _maker.selected, "heat": _heat.selected}
