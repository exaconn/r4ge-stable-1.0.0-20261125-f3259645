## The first start of a game exported without the original game's data (R4Assets.rebuild_needed): its data rebuilt
## from the player's disc image (GameDisc: next to the game, in the user folder, or --disc=PATH), R4Rebuild's steps
## on a worker thread (about a minute and a half), written as R4.pck next to the game (R4Assets.rebuilt_pack: the user
## folder when the game's cannot be written; PCKPacker, the files written first into user://rebuild_data, removed
## after), then loaded and `done`. The disc is not needed afterwards (the songs are in the pack). Without the disc: where to put it, Enter
## to look again, Escape to quit.
class_name RebuildScreen
extends Control

signal done

const WORK := "user://rebuild_data"

var _label: Label
var _bar: ProgressBar
var _task := -1
var _mutex := Mutex.new()
var _status := ""
var _progress := 0.0
var _finished := false
var _failed := ""
var _waiting_disc := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# the texts and the bar in the middle of the window, whatever its size
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(760, 0)
	box.add_theme_constant_override("separation", 16)
	centre.add_child(box)
	var title := Label.new()
	title.text = "R4GE"
	title.add_theme_font_size_override("font_size", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_label)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.custom_minimum_size = Vector2(0, 18)
	box.add_child(_bar)
	_start()


func _start() -> void:
	if GameDisc.path() == "":
		_waiting_disc = true
		_bar.visible = false
		_label.text = ("The game's data is rebuilt from your disc image.\nPut \"%s\" (or \"%s\") next to the game (%s)\n"
				+ "or in %s, or start the game with --disc=PATH.\n\nEnter: look again   ·   Escape: quit") % [GameDisc.NAME,
				GameDisc.SHORT_NAME, OS.get_executable_path().get_base_dir(), OS.get_user_data_dir()]
		return
	_waiting_disc = false
	_bar.visible = true
	_label.text = "Rebuilding the game's data from the disc image (first start only)..."
	_task = WorkerThreadPool.add_task(_work)


func _unhandled_input(ev: InputEvent) -> void:
	if not _waiting_disc:
		return
	if ev.is_action_pressed("ui_accept"):
		GameDisc._looked = false
		_start()
	elif ev.is_action_pressed("ui_cancel"):
		get_tree().quit()


func _process(_delta: float) -> void:
	if _task < 0:
		return
	_mutex.lock()
	var st := _status
	var p := _progress
	var fin := _finished
	var fail := _failed
	_mutex.unlock()
	_bar.value = p
	if st != "":
		_label.text = "Rebuilding the game's data from the disc image (first start only)...\n" + st
	if not fin:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if fail != "" or not _assets().call("use_rebuilt", _pack_path):
		_label.text = "The game's data could not be rebuilt: %s" % (fail if fail != "" else "the pack does not load")
		return
	done.emit()


var _pack_path := ""
var _removed := {}               # the copies left out of the pack (R4Rebuild.dedup)


static func _assets() -> GDScript:
	return load("res://scripts/r4_assets.gd") as GDScript


func _report(st: String, p: float) -> void:
	_mutex.lock()
	_status = st
	_progress = p
	_mutex.unlock()


## (worker) every step into WORK, then the pack.
func _work() -> void:
	var out := ProjectSettings.globalize_path(WORK)
	_remove(out)
	var rb := R4Rebuild.new(out)
	var fail := ""
	if not rb.open():
		fail = rb.error
	else:
		var steps: Array = R4Rebuild.STEPS.keys()
		for i in steps.size():
			_report("%s (%d / %d)" % [steps[i], i + 1, steps.size()], float(i) / (steps.size() + 1))
			if not rb.run([steps[i]]).is_empty():
				fail = "step %s failed" % steps[i]
				# (a file it could not write: said, with why)
				for l in rb.log_lines:
					if l.begins_with("cannot write"):
						fail += "\n" + l
						break
				break
		if fail == "":
			_report("packing", float(steps.size()) / (steps.size() + 1))
			rb.write_json("rebuild.json", {"version": R4Rebuild.VERSION})
			_removed = rb.dedup()
			var pk := PCKPacker.new()
			_pack_path = _assets().call("rebuilt_pack")
			var tmp := _pack_path + ".tmp"
			pk.pck_start(tmp)
			_pack(pk, out, "")
			if pk.flush() != OK:
				fail = "the pack could not be written"
			else:
				DirAccess.remove_absolute(_pack_path)
				DirAccess.rename_absolute(tmp, _pack_path)
	_remove(out)
	_mutex.lock()
	_failed = fail
	_progress = 1.0
	_finished = true
	_mutex.unlock()


func _pack(pk: PCKPacker, root: String, rel: String) -> void:
	var d := root.path_join(rel)
	for f in DirAccess.get_files_at(d):
		var r := rel.path_join(f) if rel != "" else f
		if not _removed.has(r):
			pk.add_file("res://data/" + r, root.path_join(r))
	for s in DirAccess.get_directories_at(d):
		_pack(pk, root, rel.path_join(s) if rel != "" else s)


static func _remove(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for s in DirAccess.get_directories_at(path):
		_remove(path.path_join(s))
	DirAccess.remove_absolute(path)
