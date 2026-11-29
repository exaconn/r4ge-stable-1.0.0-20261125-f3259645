## The game's data (godot_r4/data) rebuilt by the game itself from the disc image (a game exported without the
## original assets): what tools/rebuild_assets.sh makes with the lab's Python tools, ported step by step (STEPS),
## each checked file by file against the Python's (tests/rebuild_test.gd). The disc read by R4Disc, R4.BIN's entries
## by R4Archive (the lab's assets/r4bin), the VRAM pages by R4Vram; the steps in scripts/rebuild/ (RebuildMenu...),
## each a static run(rb: R4Rebuild) writing under `out` as data/ is laid out.
class_name R4Rebuild
extends RefCounted

## Bumped when a step writes something else: a rebuilt pack of another version is made again (R4Assets).
const VERSION := 3
const STEPS := {"tables": "RebuildTables", "menu": "RebuildMenu", "sound": "RebuildSound", "courses": "RebuildCourses", "actors": "RebuildActors", "intro": "RebuildIntro", "gp": "RebuildGp", "truck": "RebuildTruck", "rules": "RebuildRules", "cars": "RebuildCars", "custom": "RebuildCustom"}

var out := ""                     # the folder written (data/'s layout)
var disc: R4Disc
var arc: R4Archive
var exe := PackedByteArray()      # SLUS_007.97
var r4bin := PackedByteArray()    # R4.BIN
var log_lines: PackedStringArray = []


func _init(out_dir: String) -> void:
	out = out_dir


## The known disc's files (SLUS-00797): their sizes, and R4.BIN's MD5. The native parsers the steps use (R4Course,
## R4Seq...) trust their data, and R4Disc.read_file returns a shorter buffer when a sector cannot be read: a disc image
## cut short (a download, a bad rip) or damaged that still held these files was read past its buffers on the rebuild's
## worker thread, the whole game crashing. Checked once here instead (R4.BIN read anyway: 0.1 s more).
const DISC_SIZES := {"SLUS_007.97": 641024, "R4.BIN": 51734528, "R4.STR": 460722176}
const R4BIN_MD5 := "adacadf90f5d076eb2bf3019b5bf731d"
var error := ""                   # why open() failed, for the player (RebuildScreen)


## The disc opened, checked and read (false without it, or not the expected one: `error` says why).
func open() -> bool:
	disc = GameDisc.open()
	if disc == null:
		error = "the disc image could not be read"
		return false
	for f: String in DISC_SIZES:
		if disc.file_size(f) != int(DISC_SIZES[f]):
			error = "this disc image is damaged or is not the expected one (%s)" % f
			return false
	exe = disc.read_file("SLUS_007.97")
	r4bin = disc.read_file("R4.BIN")
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(r4bin)
	if exe.size() != int(DISC_SIZES["SLUS_007.97"]) or h.finish().hex_encode() != R4BIN_MD5:
		error = "this disc image is damaged or is not the expected one (R4.BIN)"
		return false
	arc = R4Archive.new()
	if arc.load(r4bin) <= 0:
		error = "the disc image could not be read"
		return false
	return true


## The steps `names` (STEPS' keys; all by default) run in order; the names of those that failed.
func run(names: Array = []) -> Array:
	var failed := []
	for n: String in (names if not names.is_empty() else STEPS.keys()):
		var t := Time.get_ticks_msec()
		var script: Script = load("res://scripts/rebuild/%s.gd" % _file(STEPS[n]))
		var errors := write_errors
		# (a step stopped by a script error returns null: failed, not an error here that left the worker thread
		# without its end, RebuildScreen on "Rebuilding..." for good; a file it could not write: failed too)
		var ok: bool = script.call("run", self) == true and write_errors == errors
		say("%s: %s (%d ms)" % [n, "done" if ok else "FAILED", Time.get_ticks_msec() - t])
		if not ok:
			failed.append(n)
	return failed


static func _file(cls: String) -> String:
	var s := ""
	for i in cls.length():
		var c := cls[i]
		s += ("_" if i > 0 and c == c.to_upper() and c != c.to_lower() else "") + c.to_lower()
	return s


## The identical files written (tools/dedup_assets.py): of each content of the kinds the game reads through
## AssetPath (DEDUP_KINDS: textures, meshes, sounds, songs; not the JSON, read by their paths, nor the Wavefront
## models, each reading the .mtl beside it) the first path (sorted) kept, the others mapped to it, written as
## dedup.json (res:// paths, AssetPath's table). Returns the paths (relative to `out`) left out of the pack.
const DEDUP_KINDS := ["png", "bin", "wav", "xa"]


func dedup() -> Dictionary:
	var files := []
	_list(out, "", files)
	files.sort()
	var first := {}
	var map := {}
	var removed := {}
	for rel: String in files:
		if not rel.get_extension() in DEDUP_KINDS:
			continue
		var key := "%d:%s" % [FileAccess.get_size(out.path_join(rel)), FileAccess.get_md5(out.path_join(rel))]
		if first.has(key):
			map["res://data/" + rel] = "res://data/" + first[key]
			removed[rel] = true
		else:
			first[key] = rel
	write_json("dedup.json", map)
	return removed


static func _list(root: String, rel: String, out_files: Array) -> void:
	var d := root.path_join(rel)
	for f in DirAccess.get_files_at(d):
		out_files.append(rel.path_join(f) if rel != "" else f)
	for s in DirAccess.get_directories_at(d):
		_list(root, rel.path_join(s) if rel != "" else s, out_files)


func say(s: String) -> void:
	log_lines.append(s)
	print(s)


# --- the EXE ------------------------------------------------------------------------------------------------------

## n bytes of the EXE at address `addr` (0x80010000 + file offset - 0x800).
func exe_bytes(addr: int, n: int) -> PackedByteArray:
	var o := addr - 0x80010000 + 0x800
	return exe.slice(o, o + n)


## n signed 16-bit values of the EXE at `addr`.
func exe_s16(addr: int, n: int) -> Array:
	var b := exe_bytes(addr, n * 2)
	var a := []
	for i in n:
		a.append(b.decode_s16(i * 2))
	return a


# --- R4.BIN -------------------------------------------------------------------------------------------------------

## The TIMs of a leaf ("0673", "0729/002": R4Archive paths), each {offset, bpp, vram, words, clut_entries, data}.
func tims(leaf: String) -> Array:
	return arc.tims(leaf)


## TIM k of a leaf, its first palette's picture (the lab's <leaf>.timKKK_pal0.png), RGBA8.
func tim_image(leaf: String, k: int, pal := 0) -> Image:
	var t: Array = arc.tims(leaf)
	if k >= t.size():
		return null
	var imgs := R4Archive.tim_images((t[k] as Dictionary)["data"])
	return imgs[pal] if pal < imgs.size() else null


# --- writing ------------------------------------------------------------------------------------------------------

func path(rel: String) -> String:
	var p := out.path_join(rel)
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	return p


## Files that could not be written (a folder not writable, a full disk): the step they are in fails (run).
var write_errors := 0


func write_json(rel: String, data: Variant) -> void:
	write_text(rel, JSON.stringify(data))


func write_text(rel: String, s: String) -> void:
	var f := _open(rel)
	if f:
		f.store_string(s)
		f.close()


func write_png(rel: String, img: Image) -> void:
	var err := img.save_png(path(rel)) if img else ERR_INVALID_DATA
	if err != OK:
		_failed(rel, err)


func write_bytes(rel: String, b: PackedByteArray) -> void:
	var f := _open(rel)
	if f:
		f.store_buffer(b)
		f.close()


func _open(rel: String) -> FileAccess:
	var f := FileAccess.open(path(rel), FileAccess.WRITE)
	if f == null:
		_failed(rel, FileAccess.get_open_error())
	return f


func _failed(rel: String, err: Error) -> void:
	write_errors += 1
	say("cannot write %s: %s" % [rel, error_string(err)])


## An RGBA8 image from its bytes.
static func rgba(w: int, h: int, px: PackedByteArray) -> Image:
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, px)


## c15 of tools/r4_unpack.py: a 15-bit colour as RGBA, the 5 bits repeated into the low ones; 0 transparent.
static func c15(v: int, black_transparent := true) -> PackedByteArray:
	var r := (v & 31) << 3
	var g := (v >> 5 & 31) << 3
	var b := (v >> 10 & 31) << 3
	return PackedByteArray([r | r >> 5, g | g >> 5, b | b >> 5, 0 if v == 0 and black_transparent else 255])
