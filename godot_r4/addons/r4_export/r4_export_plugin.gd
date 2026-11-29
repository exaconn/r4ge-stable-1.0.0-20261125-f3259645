## The helpers copied next to the exported executable, where the exported game looks for them: the wheel's force
## feedback (WheelInput.helper_path: bin/r4_ffb, bin/r4_ffb.exe and its SDL3.dll on Windows); shared objects of the
## export (not in the .pck, a program has to be a file of its own to run). Missing (not built for this platform): a
## warning, the export goes on without it. A preset "... (no game assets)" also writes the original game's data beside
## the game, R4.pck (the preset ASSETS_PRESET, by a Godot of its own: R4Assets reads it), unless the project has no game
## data (the asset-free repository, tools/publish_clean.sh).
## The circuits' texture pages (PAGES) also go as their PNG files beside Godot's imported copies: Race._course_pages
## decodes them straight into its texture array (Godot exports an imported file only as its import).
@tool
extends EditorExportPlugin

const ASSETS_PRESET := "R4 assets (R4.pck)"
const NO_ASSETS := "(no game assets)"
const PAGES := "res://data/courses/course_*/course_????_tex/*.png"

var _pack_to := ""   # where the export being made wants R4.pck ("" none)


func _get_name() -> String:
	return "R4Export"


func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
	var preset := get_export_preset().get_preset_name()
	_pack_to = ""
	if preset == ASSETS_PRESET:
		return
	if preset.ends_with(NO_ASSETS) and not FileAccess.file_exists("res://data/tables.json"):
		push_warning("R4 export: no game data in this project (the asset-free repository), R4.pck not written")
	elif preset.ends_with(NO_ASSETS):
		_pack_to =ProjectSettings.globalize_path(path).get_base_dir().path_join("R4.pck")
	var groups: Array = []   # [files, what the game goes without]
	if features.has("linux"):
		groups = [[["r4_ffb"], "force feedback"]]
	elif features.has("windows"):
		groups = [[["r4_ffb.exe", "SDL3.dll"], "force feedback"]]
	for g: Array in groups:
		var missing := (g[0] as Array).filter(func(n): return not FileAccess.file_exists("res://bin/" + n))
		if not missing.is_empty():
			push_warning("R4 export: res://bin/%s missing, the exported game will have no %s" % [missing[0], g[1]])
			continue
		for name: String in g[0]:
			add_shared_object("res://bin/" + name, PackedStringArray(), "")


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if path.match(PAGES):
		add_file(path, FileAccess.get_file_as_bytes(path), false)


func _export_end() -> void:
	if _pack_to == "":
		return
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--export-pack", ASSETS_PRESET, _pack_to], out, true)
	if code != 0:
		push_error("R4 export: %s could not be written (%d)\n%s" % [_pack_to, code, "\n".join(out)])
	_pack_to = ""
