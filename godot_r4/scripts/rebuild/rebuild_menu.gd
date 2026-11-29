## data/menu (tools/godot_export.py export_menu, godot_r4/tools/streak_lamp.py): the garage picture (0673 TIMs 0-17,
## 48 x 96 strips of a 288 x 288 picture, its white frame left out: 286 x 284), its reflection page (VRAM of 0673's
## TIMs, tpage 0x39, CLUT 0x5fe7), the team cards and logos (0722 TIMs 0 / 3 / 6 / 9, rows 24-135), the makers'
## logos (0722 TIMs 12 / 15 / 18 / 21), the title pictures (0729/002 TIMs 0 / 2 / 3 through the font's palette,
## 0658 TIM 0), the font (0658 TIM 0) and its cells and widths (EXE 0x8009ef14 / 0x8009efd4), the streaks' lamps
## (the 8-bit TIM of R4.BIN whose palette is at VRAM 896, 506 and picture at 352, 112: RGB, 31 -> 255).
class_name RebuildMenu
extends RefCounted

const TEAMS := ["DRT", "MMM", "PRC", "RTS"]


static func run(rb: R4Rebuild) -> bool:
	# the garage
	var big := Image.create(288, 288, false, Image.FORMAT_RGBA8)
	for k in 18:
		var s := rb.tim_image("0673", k)
		big.blit_rect(s, Rect2i(0, 0, 48, 96), Vector2i((k % 6) * 48, (k / 6) * 96))
	rb.write_png("menu/garage.png", big.get_region(Rect2i(1, 2, 286, 284)))
	var vram := R4Vram.new()
	for t: Dictionary in rb.tims("0673"):
		vram.load_tim(t["data"])
	rb.write_png("menu/garage_env.png", vram.page_image(0x39, 0x5fe7))
	# the team cards and logos, the makers' logos
	for n in 4:
		var card := rb.tim_image("0722", n * 3)
		rb.write_png("menu/team_%s.png" % TEAMS[n], card)
		rb.write_png("menu/team_logo_%s.png" % TEAMS[n], card.get_region(Rect2i(0, 24, card.get_width(), 112)))
	for m: Array in [["Assoluto", 12, 0, 80, 24, 136], ["Lizard", 15, 0, 80, 24, 136], ["Terrazi", 18, 0, 80, 24, 136],
			["AgeSolo", 21, 21, 59, 4, 158]]:
		var card := rb.tim_image("0722", m[1])
		rb.write_png("menu/maker_logo_%s.png" % m[0], card.get_region(Rect2i(m[2], m[4], m[3] - m[2], m[5] - m[4])))
	# the font, through its palette (the title screen's pictures, 0729/002, are not made: R4GE draws its own)
	var font: Dictionary = rb.tims("0658")[0]
	var clut := _clut16(font["data"])
	rb.write_png("menu/font.png", _tim4(font["data"], clut))
	var cells := rb.exe_bytes(0x8009ef14, 96 * 2)
	var cl := []
	for i in 96:
		cl.append([cells[2 * i], cells[2 * i + 1]])
	rb.write_json("menu/font.json", {"cells": cl, "widths": Array(rb.exe_bytes(0x8009efd4, 0x36))})
	# the streaks' lamps
	var lamp := _streak_lamp(rb)
	if lamp == null:
		return false
	rb.write_png("menu/streak_lamp.png", lamp)
	return true


## A 4-bit TIM's first 16 palette entries (_tim4_clut).
static func _clut16(tim: PackedByteArray) -> Array:
	var c := []
	for i in 16:
		c.append(tim.decode_u16(20 + 2 * i))
	return c


## A 4-bit TIM's pixels through `clut` (_tim4: c15, colour 0 transparent).
static func _tim4(tim: PackedByteArray, clut: Array) -> Image:
	var flag := tim.decode_u32(4)
	var o := 8 + (tim.decode_u32(8) if flag & 8 else 0)
	var pw := tim.decode_u16(o + 8)
	var ph := tim.decode_u16(o + 10)
	var lut := []
	for c: int in clut:
		lut.append(R4Rebuild.c15(c))
	var px := PackedByteArray()
	px.resize(pw * 4 * ph * 4)
	var i := 0
	for b in tim.slice(o + 12, o + 12 + pw * ph * 2):
		for n in [b & 15, b >> 4]:
			var c: PackedByteArray = lut[n]
			px[i] = c[0]
			px[i + 1] = c[1]
			px[i + 2] = c[2]
			px[i + 3] = c[3]
			i += 4
	return R4Rebuild.rgba(pw * 4, ph, px)


## streak_lamp.py: the first TIM of R4.BIN (8-bit, its CLUT) whose palette is at 896, 506 and picture at 352, 112
## (32 x 48 words: 64 x 48 pixels), RGB, each 5-bit component x 255 / 31. Found among the leaves' TIMs (R4Archive:
## in R4.BIN's order).
static func _streak_lamp(rb: R4Rebuild) -> Image:
	for leaf in rb.arc.leaves():
		for t: Dictionary in rb.tims(leaf):
			var d: PackedByteArray = t["data"]
			if int(t["bpp"]) != 8 or t["vram"] != [352, 112] or t["words"] != [32, 48]:
				continue
			var ln := d.decode_u32(8)
			if d.decode_u16(12) != 896 or d.decode_u16(14) != 506:
				continue
			var pal := []
			for i in d.decode_u16(16) * d.decode_u16(18):
				pal.append(d.decode_u16(20 + 2 * i))
			var o := 8 + ln
			var w := d.decode_u16(o + 8) * 2
			var h := d.decode_u16(o + 10)
			var rgb := PackedByteArray()
			rgb.resize(w * h * 3)
			for i in w * h:
				var c: int = pal[d[o + 12 + i]]
				rgb[i * 3] = (c & 31) * 255 / 31
				rgb[i * 3 + 1] = (c >> 5 & 31) * 255 / 31
				rgb[i * 3 + 2] = (c >> 10 & 31) * 255 / 31
			return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, rgb)
	return null
