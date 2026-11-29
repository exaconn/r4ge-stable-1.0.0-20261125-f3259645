## The player's own stickers (not in the game), as the songs of Music/: picture files in Sticker/ next to the game
## (the executable's folder; the project's in the editor): .png, .webp, .jpg, .jpeg, .bmp, .tga, any size (64 x 64,
## 128 x 128, 256 x 256...: a larger one brought down to MAX_SIDE; a square reads best: the decal square shows the whole picture), transparency from their
## alpha (an opaque texel under half alpha is not drawn). Offered after the game's 24 sample decals in the Time
## Attack's colour and decals panel; a car's slot keeps "file:<name>" (CarView.stickers).
class_name StickerList
extends RefCounted

const FORMATS := ["png", "webp", "jpg", "jpeg", "bmp", "tga"]
const DIR := "Sticker"
const PREFIX := "file:"
## A picture's largest side kept (the decal square draws at most 256 texels across): a photo read whole took 48 MB
## (4000 x 3000 in RGBA8), in memory and video memory, for the whole session.
const MAX_SIDE := 256

static var _textures := {}       # file name -> ImageTexture (null: could not be read)


## The folder (absolute), made if missing (for the player to find; may not be writable: no matter).
static func folder() -> String:
	var root := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") or not OS.has_feature("template") \
			else OS.get_executable_path().get_base_dir()
	return root.path_join(DIR)


## The keys of the stickers there ("file:<name>"), by name.
static func scan() -> PackedStringArray:
	var dir := folder()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f: String in files:
		if f.get_extension().to_lower() in FORMATS and texture(PREFIX + f) != null:
			out.append(PREFIX + f)
	return out


## The pictures read, let go (Main on leaving: no texture left at exit).
static func clear() -> void:
	_textures.clear()


static func is_file(id: Variant) -> bool:
	return id is String and (id as String).begins_with(PREFIX)


## The picture of a "file:<name>" key (its texels as they are: unfiltered), null when it cannot be read.
static func texture(id: String) -> Texture2D:
	var f := id.trim_prefix(PREFIX)
	if not _textures.has(f):
		_textures[f] = read(folder().path_join(f))
	return _textures[f]


## A picture file as a sticker's texture: RGBA8, its longer side MAX_SIDE at most; null when it cannot be read
## (tests/review_checks_test.gd reads one of its own, not the player's folder).
static func read(path: String) -> ImageTexture:
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	var side := maxi(img.get_width(), img.get_height())
	if side > MAX_SIDE:
		var k := float(MAX_SIDE) / side
		img.resize(maxi(roundi(img.get_width() * k), 1), maxi(roundi(img.get_height() * k), 1), Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(img)
