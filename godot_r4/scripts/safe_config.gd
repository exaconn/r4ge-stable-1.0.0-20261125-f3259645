## The player's files (settings.cfg, records.cfg, gp_progress.cfg, gp_season.cfg) read and written safely
## (preload("res://scripts/safe_config.gd")):
## - read: a file Godot cannot read whole (damaged: it keeps what comes before the faulty line, and the next save
##   wrote the file without the rest) is first copied aside, once a session, to <file>.bad-<time>, a warning giving
##   its path;
## - written: to <file>.tmp, then renamed over the file, so a save cut short (the game killed, a power cut, a full
##   disk) leaves the old file whole rather than a cut one.
extends RefCounted

static var _kept := {}   # path -> true: its copy made this session


## `path` read into `cfg`; Godot's error (ERR_FILE_NOT_FOUND: no file yet).
static func load_into(cfg: ConfigFile, path: String) -> Error:
	var err := cfg.load(path)
	if err != OK and err != ERR_FILE_NOT_FOUND and FileAccess.file_exists(path) and not _kept.has(path):
		_kept[path] = true
		var bad := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bad))
		push_warning("%s could not be read whole (%s), a copy kept in %s" % [path, error_string(err),
				ProjectSettings.globalize_path(bad)])
	return err


## A ConfigFile of `path` (empty when there is none).
static func read(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	load_into(cfg, path)
	return cfg


## `cfg` written to `path` through a temporary file renamed over it.
static func save(cfg: ConfigFile, path: String) -> Error:
	var tmp := path + ".tmp"
	var err := cfg.save(tmp)
	if err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		push_warning("%s could not be written (%s)" % [path, error_string(err)])
		return err
	var to := ProjectSettings.globalize_path(path)
	err = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), to)
	if err != OK and FileAccess.file_exists(path):
		# (a rename that does not replace a file: it goes first)
		DirAccess.remove_absolute(to)
		err = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), to)
	if err != OK:
		push_warning("%s could not be written (%s)" % [path, error_string(err)])
	return err
