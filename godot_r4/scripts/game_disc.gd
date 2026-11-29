## The game's disc image (R4 - Ridge Racer Type 4 (USA).bin, MODE2/2352, SLUS-00797), for a game exported without
## the original assets: its data read from the disc itself (R4Disc; XaMusic). Found, the first that opens as the
## game's disc: --disc=PATH on the command line, the file next to the executable (NAME, or SHORT_NAME: R4.bin), in the
## user folder, then the lab's (godot_r4/../bin: the editor, the tests).
class_name GameDisc
extends RefCounted

const NAME := "R4 - Ridge Racer Type 4 (USA).bin"
const SHORT_NAME := "R4.bin"

static var _path := ""
static var _looked := false


## The disc image's path, "" when none is found.
static func path() -> String:
	if not _looked:
		_looked = true
		var tries: Array[String] = []
		for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
			if a.begins_with("--disc="):
				tries.append(a.substr(7))
		for n in [NAME, SHORT_NAME]:
			tries.append(OS.get_executable_path().get_base_dir().path_join(n))
		for n in [NAME, SHORT_NAME]:
			tries.append(OS.get_user_data_dir().path_join(n))
		tries.append(ProjectSettings.globalize_path("res://").path_join("../bin").path_join(NAME).simplify_path())
		for p in tries:
			if FileAccess.file_exists(p) and R4Disc.new().open(p) == OK:
				_path = p
				break
	return _path


## A new reader on the disc (one per thread), null without it.
static func open() -> R4Disc:
	var p := path()
	if p == "":
		return null
	var d := R4Disc.new()
	return d if d.open(p) == OK else null
