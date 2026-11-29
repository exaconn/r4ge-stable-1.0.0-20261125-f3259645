## The assets of data/ read through here: identical files are kept once (tools/dedup_assets.py: the cars' parts and
## textures are the same for every team and colour of a model), data/dedup.json mapping each removed path to the copy
## kept. of(path): the file to read for `path` (itself when it was not a copy); exists(path): whether either is there.
## Every asset whose path is made up at run time goes through of(); the paths written as such in scenes and scripts are
## never removed. The recreation's own cars (data/cars/custom_cars.json, tools/godot_custom_cars.py:
## the team "Custom" of the Time Attack) have only their car.json: their other files are their base car's (car_<entry> read as car_<base>).
## res(path): the asset itself, Godot's imported resource, or with `raw` (command line --raw-assets) read from its raw
## file by RawAssets (no import: a game exported without the original assets, its data rebuilt from the disc).
class_name AssetPath
extends RefCounted

const MAP := "res://data/dedup.json"
const CUSTOM := "res://data/cars/custom_cars.json"

static var _map: Dictionary
static var _alias: Dictionary          # custom car entry -> its base car's
static var _read := false
## The assets read from their raw files (RawAssets) rather than Godot's imported copies.
static var raw := OS.get_cmdline_args().has("--raw-assets") or OS.get_cmdline_user_args().has("--raw-assets")


static func of(path: String) -> String:
	if not _read:
		_read = true
		if FileAccess.file_exists(MAP):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP))
			if d is Dictionary:
				_map = d
		if FileAccess.file_exists(CUSTOM):
			var a: Variant = JSON.parse_string(FileAccess.get_file_as_string(CUSTOM))
			if a is Dictionary:
				_alias = a
	if not _alias.is_empty() and path.contains("/cars/car_") and not path.ends_with("/car.json"):
		for e: String in _alias:
			if path.contains("car_" + e):
				path = path.replace("car_" + e, "car_" + str(_alias[e]))
				break
	return _map.get(path, path)


## FileAccess.file_exists / ResourceLoader.exists for an asset that may be a removed copy.
## A game XA song (XaMusic) is there when its Ogg is, or its .xa (R4Rebuild's data: the songs as the game's ADPCM), or
## the disc it is read from.
static func exists(path: String) -> bool:
	var p := of(path)
	if FileAccess.file_exists(p) or (not raw and ResourceLoader.exists(p)):
		return true
	if XaMusic.has(path):
		return FileAccess.file_exists(of(path.get_basename() + ".xa")) or GameDisc.path() != ""
	return false


## The asset at `path` (a texture, a sound, a song, a Wavefront model, ...): load(of(path)), or with `raw` its raw
## file read by RawAssets.
static func res(path: String) -> Resource:
	var p := of(path)
	return RawAssets.load_file(p) if raw else load(p)
