## OPTIONS > Cheat (not in the game): locked by a password (PASSWORD, asked once a game: `unlocked` stays until the game
## is closed), then the cheats: "Unlock All Cars" (GpProgress.unlock_all_cars: every car in the garage, the Extra
## Trials' cars and the PAC-MAN with them), done once confirmed (Yes / No).
## The layout is scenes/cheat_tab.tscn (edited in the scene): %Locked (%Password, %Enter, %Wrong), %Body (%UnlockCars,
## %Confirm with %Yes and %No, %Done).
class_name CheatTab
extends VBoxContainer

signal changed

const SCENE := "res://scenes/cheat_tab.tscn"
const PASSWORD := "lalilulelo"

static var unlocked := false

@onready var _locked: Control = %Locked
@onready var _password: LineEdit = %Password
@onready var _wrong: Label = %Wrong
@onready var _body: Control = %Body
@onready var _unlock: Button = %UnlockCars
@onready var _confirm: Control = %Confirm
@onready var _yes: Button = %Yes
@onready var _no: Button = %No
@onready var _done: Label = %Done


static func make() -> CheatTab:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_password.text_submitted.connect(func(_t: String): _try())
	(%Enter as Button).pressed.connect(_try)
	_unlock.pressed.connect(func():
		_done.text = ""
		_confirm.visible = true
		_no.grab_focus.call_deferred())
	_no.pressed.connect(func():
		_confirm.visible = false
		_unlock.grab_focus.call_deferred())
	_yes.pressed.connect(func():
		GpProgress.unlock_all_cars()
		_confirm.visible = false
		_done.text = "Every car unlocked: the garage, the Extra Trials' cars and the PAC-MAN."
		_unlock.grab_focus.call_deferred()
		changed.emit())
	refresh()


## Locked or not: the password's box, or the cheats.
func refresh() -> void:
	_locked.visible = not unlocked
	_body.visible = unlocked
	_confirm.visible = false
	_wrong.text = ""


func _try() -> void:
	if _password.text.strip_edges().to_lower() == PASSWORD:
		unlocked = true
		_password.text = ""
		refresh()
		_unlock.grab_focus.call_deferred()
	else:
		_wrong.text = "Wrong password."
		_password.select_all()
