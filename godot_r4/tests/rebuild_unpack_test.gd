## The game's data read from the disc image by the game itself (R4Disc, R4Archive, R4Vram) against the lab's
## (tools/r4_unpack.py, tools/r4_course2obj.py: assets/r4bin, assets/models/courses): every leaf of R4.BIN's
## entries the same bytes, every TIM picture (palette by palette) the same pixels, every texture page of a course
## (its VRAM: the TIMs of the entry before it) the same pixels. Needs the lab's assets/ beside godot_r4.
## godot --headless --path godot_r4 -s res://tests/rebuild_unpack_test.gd
extends SceneTree

const LAB := "res://../assets/"


func _initialize() -> void:
	var t := Time.get_ticks_msec()
	var disc := GameDisc.open()
	var arc := R4Archive.new()
	print("entries ", arc.load(disc.read_file("R4.BIN")), " in ", Time.get_ticks_msec() - t, " ms")
	var fails := 0
	var leaves := arc.leaves()
	var tims := 0
	var pics := 0
	for p in leaves:
		var lab := ProjectSettings.globalize_path(LAB + "r4bin/" + p + ".bin")
		if FileAccess.get_file_as_bytes(lab) != arc.leaf(p):
			fails += 1
			if fails < 10:
				print("LEAF DIFF ", p)
		var k := 0
		for tim: Dictionary in arc.tims(p):
			tims += 1
			var imgs := R4Archive.tim_images(tim["data"])
			for i in imgs.size():
				var suffix := "" if imgs.size() == 1 and int(tim["bpp"]) >= 16 else "_pal%d" % i
				var f := ProjectSettings.globalize_path(LAB + "r4bin/%s.tim%03d%s.png" % [p, k, suffix])
				var ref := Image.load_from_file(f)
				pics += 1
				if ref != null:
					ref.convert(Image.FORMAT_RGBA8)
				if ref == null or ref.get_data() != (imgs[i] as Image).get_data():
					if true:
						fails += 1
						if fails < 10:
							print("TIM DIFF ", f)
			k += 1
	print("leaves %d, TIMs %d, pictures %d" % [leaves.size(), tims, pics])
	# the course pages: course 1's VRAM from entry 0000's TIMs in the lab's order (sorted file paths)
	var vram := R4Vram.new()
	var list := []
	for p in leaves:
		if p.begins_with("0000"):
			var k := 0
			for tim: Dictionary in arc.tims(p):
				list.append(["%s.tim%03d.tim" % [p, k], tim["data"]])
				k += 1
	list.sort_custom(func(a, b): return a[0] < b[0])
	for e in list:
		vram.load_tim(e[1])
	var pages := 0
	for f in DirAccess.get_files_at(ProjectSettings.globalize_path(LAB + "models/courses/course_0001_tex")):
		if not f.ends_with(".png"):
			continue
		var tp := f.substr(2, 4).hex_to_int()
		var cl := f.substr(9, 4).hex_to_int()
		var ref := Image.load_from_file(ProjectSettings.globalize_path(LAB + "models/courses/course_0001_tex/" + f))
		ref.convert(Image.FORMAT_RGBA8)
		pages += 1
		if ref.get_data() != vram.page_image(tp, cl).get_data():
			fails += 1
			if fails < 20:
				print("PAGE DIFF ", f)
	print("course 1 pages ", pages)
	print("FAILS %d (%d ms)" % [fails, Time.get_ticks_msec() - t])
	quit(1 if fails else 0)
