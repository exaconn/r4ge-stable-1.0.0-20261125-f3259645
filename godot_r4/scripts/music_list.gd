## The songs of OPTIONS > Music (not in the game), for the main menu ("menu": MusicPlayer) and the races ("race":
## Race.next_music): the game's (Race.SONGS, the XA tracks by their titles, MusicPlayer.TITLES) and the player's own
## files in Music/Menu or Music/Race next to the game (the executable's folder; the project's in the editor): .mp3,
## .ogg, .wav. Each section: its order (`music/<section>_order`, the keys; a new song after them), the songs left out
## (`music/<section>_off`), `music/<section>_shuffle`.
class_name MusicList
extends RefCounted

const FORMATS := ["mp3", "ogg", "wav"]
const DIRS := {"menu": "Music/Menu", "race": "Music/Race"}


## A setting (the autoload found at run time: Race reads this class, and the tests compile Race before the autoloads).
static func _setting(key: String) -> Variant:
	return (Engine.get_main_loop() as SceneTree).root.get_node("Settings").call("get_value", key)


## The folder of a section's own songs (absolute).
static func folder(section: String) -> String:
	var root := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") or not OS.has_feature("template") \
			else OS.get_executable_path().get_base_dir()
	return root.path_join(DIRS[section])


## Every song of a section in its order: {key, title, kind ("game" / "file"), path (res:// or the file's), track (as
## Race.music_track: the game's file, the player's whole path)}.
static func scan(section: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for xa in Race.SONGS:
		var f := MusicPlayer.xa(xa)
		if f != "":
			found.append({"key": "xa:%d" % xa, "title": String(MusicPlayer.TITLES.get(xa, f.get_basename())),
					"kind": "game", "path": MusicPlayer.DIR + f, "track": f})
	var dir := folder(section)
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)   # (for the player to find; may not be writable: no matter)
	var files := Array(DirAccess.get_files_at(dir)) if DirAccess.dir_exists_absolute(dir) else []
	files.sort()
	for f: String in files:
		var ext := f.get_extension().to_lower()
		if ext in FORMATS:
			var path := dir.path_join(f)
			found.append({"key": "file:" + f, "title": f.get_basename(), "kind": "file", "path": path, "track": path})
	var out: Array[Dictionary] = []
	for key: String in _setting("music/%s_order" % section):
		for s in found:
			if s["key"] == key:
				out.append(s)
				found.erase(s)
				break
	out.append_array(found)
	return out


## The songs of `songs` that can be played: ticked.
static func playable(section: String, songs: Array[Dictionary]) -> Array[Dictionary]:
	var off: Array = _setting("music/%s_off" % section)
	var out: Array[Dictionary] = []
	for s in songs:
		if not off.has(s["key"]):
			out.append(s)
	return out


## The song a new race starts on (Race.music_track): none when none is ticked; shuffled, one of them; else "auto",
## the course's or the team's (Race._music_file), ticked or not.
static func race_start() -> String:
	var list := playable("race", scan("race"))
	if list.is_empty():
		return ""
	if _setting("music/race_shuffle"):
		return list[randi_range(0, list.size() - 1)]["track"]
	return "auto"


## A player's file read (on a worker: it takes time), null if it could not be.
static func read_file(path: String) -> AudioStream:
	match path.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(path)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
	return null
