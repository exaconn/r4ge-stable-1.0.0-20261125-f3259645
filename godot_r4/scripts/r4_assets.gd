## The original game's data when the game is exported without it. The first autoload, depending on nothing heavy,
## read before anything else. In turn:
## - the project's own data/ (the editor, a full export): nothing to do;
## - R4.pck next to the executable: either the data exported apart (presets "... (no game assets)": imported
##   resources) or the data the game rebuilt from the disc image (presets "... (data from the disc)": data/rebuild.json
##   in it, its textures, sounds and models read from their raw files, AssetPath.raw; its songs too, XaMusic: the disc
##   is no longer needed); else user://R4.pck, the rebuilt data where the game's folder could not be written;
## - none, or a rebuilt pack of another R4Rebuild.VERSION: `rebuild_needed`, Main shows the RebuildScreen.
## --data-from-disc (command line, the tests): the project's data/ passed over, the rebuilt pack used (made if missing).
extends Node

const PACK := "R4.pck"
const USER_PACK := "user://R4.pck"

var rebuild_needed := false


func _init() -> void:
	var force := OS.get_cmdline_args().has("--data-from-disc") or OS.get_cmdline_user_args().has("--data-from-disc")
	if not force and FileAccess.file_exists("res://data/cars/index.json"):
		return
	for p in [game_pack(), USER_PACK]:
		if FileAccess.file_exists(p) and ProjectSettings.load_resource_pack(p, force or p == USER_PACK):
			if not FileAccess.file_exists("res://data/rebuild.json"):
				if not force:
					return                      # (the imported data exported apart)
				continue
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/rebuild.json"))
			if v is Dictionary and int((v as Dictionary).get("version", -1)) == R4Rebuild.VERSION:
				# its files over the game's own (loaded again, replacing): a data/dedup.json in the game's pack, another
				# copy map, sent some textures to copies this pack does not have (surfaces drawn untextured)
				if not (force or p == USER_PACK):
					ProjectSettings.load_resource_pack(p, true)
				AssetPath.raw = true
				return
	rebuild_needed = true


## R4.pck next to the executable.
static func game_pack() -> String:
	return OS.get_executable_path().get_base_dir().path_join(PACK)


## Where the rebuilt pack is written: next to the executable when that folder can be written, else the user folder.
static func rebuilt_pack() -> String:
	var dir := OS.get_executable_path().get_base_dir()
	var probe := dir.path_join(".r4_write_test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return ProjectSettings.globalize_path(USER_PACK)
	f.close()
	DirAccess.remove_absolute(probe)
	return game_pack()


## The rebuilt pack just written, loaded (true) if it is of this version.
static func use_rebuilt(path: String) -> bool:
	if not FileAccess.file_exists(path) or not ProjectSettings.load_resource_pack(path, true):
		return false
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/rebuild.json"))
	if not v is Dictionary or int((v as Dictionary).get("version", -1)) != R4Rebuild.VERSION:
		return false
	AssetPath.raw = true
	return true
