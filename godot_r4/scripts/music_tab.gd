## OPTIONS > Music (not in the game): two sections, Menu (the main menu's playlist: MusicPlayer) and Race (Race.next_music,
## MusicList.race_start), each the game's songs and the player's own files of its folder (MusicList): a check box a
## song (`music/<section>_off`: the keys left out), ▲ ▼ to move it (`music/<section>_order`), Select all / none, and
## Shuffle (`music/<section>_shuffle`: Menu, the playlist at random; Race, each race on a song at random, else the
## course's or the team's first). `setting_changed(key)` for OptionsMenu.
## The layout is scenes/music_tab.tscn (edited in the scene); the sections' rows are made here.
class_name MusicTab
extends VBoxContainer

signal setting_changed(key: String)

const SCENE := "res://scenes/music_tab.tscn"
const SECTIONS := ["menu", "race"]

@onready var _boxes := {"menu": %Menu as VBoxContainer, "race": %Race as VBoxContainer}
@onready var _folder: Label = %Folder
@onready var _rescan: Button = %Rescan

var _shuffles := {}              # section -> its Shuffle check box
var _lists := {}                 # section -> the VBoxContainer of its songs' rows


static func make() -> MusicTab:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	for section: String in SECTIONS:
		var top := HBoxContainer.new()
		var all := Button.new()
		all.text = "Select all / none"
		all.pressed.connect(_select_all.bind(section))
		top.add_child(all)
		var sh := CheckBox.new()
		sh.text = "Shuffle"
		sh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh.toggled.connect(func(on: bool): _store("music/%s_shuffle" % section, on))
		top.add_child(sh)
		_boxes[section].add_child(top)
		_shuffles[section] = sh
		var list := VBoxContainer.new()
		_boxes[section].add_child(list)
		_lists[section] = list
	_rescan.pressed.connect(func():
		var hm := _player()
		if hm:
			hm.scan()
		_songs())
	refresh()


## The settings shown again (Main._load_settings, the panel opened).
func refresh() -> void:
	for section: String in SECTIONS:
		_shuffles[section].set_pressed_no_signal(Settings.get_value("music/%s_shuffle" % section))
	_songs()


func _player() -> MusicPlayer:
	return get_tree().get_first_node_in_group("music_player") as MusicPlayer


## A row a song in each section.
func _songs() -> void:
	_folder.text = "Your songs (.mp3, .ogg, .wav) in:  %s  and  %s" % [MusicList.folder("menu"), MusicList.folder("race")]
	for section: String in SECTIONS:
		var list: VBoxContainer = _lists[section]
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		var off: Array = Settings.get_value("music/%s_off" % section)
		for s: Dictionary in MusicList.scan(section):
			list.add_child(_row(section, s, not off.has(s["key"])))


func _row(section: String, s: Dictionary, on: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	var key: String = s["key"]
	row.set_meta("key", key)
	var c := CheckBox.new()
	c.text = s["title"]
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.clip_text = true
	c.set_pressed_no_signal(on)
	c.toggled.connect(func(now: bool): _tick(section, key, now))
	row.add_child(c)
	for d in [-1, 1]:
		var b := Button.new()
		b.text = "▲" if d < 0 else "▼"
		b.pressed.connect(_move.bind(section, row, d))
		row.add_child(b)
	return row


func _tick(section: String, key: String, on: bool) -> void:
	var now: Array = (Settings.get_value("music/%s_off" % section) as Array).duplicate()
	now.erase(key)
	if not on:
		now.append(key)
	_store("music/%s_off" % section, now)


## Every song of the section ticked, or none when they all are.
func _select_all(section: String) -> void:
	var rows: Array[Node] = _lists[section].get_children()
	var all_on: bool = (Settings.get_value("music/%s_off" % section) as Array).is_empty()
	var off: Array = []
	for row in rows:
		if all_on:
			off.append(row.get_meta("key"))
		(row.get_child(0) as CheckBox).set_pressed_no_signal(not all_on)
	_store("music/%s_off" % section, off)


## A row one place up (-1) or down (+1), the focus staying on its button.
func _move(section: String, row: Control, d: int) -> void:
	var list: VBoxContainer = _lists[section]
	var at := row.get_index() + d
	if at < 0 or at >= list.get_child_count():
		return
	list.move_child(row, at)
	var order: Array = []
	for r in list.get_children():
		order.append(r.get_meta("key"))
	_store("music/%s_order" % section, order)


func _store(key: String, value: Variant) -> void:
	Settings.set_value(key, value)
	Settings.save()
	setting_changed.emit(key)
