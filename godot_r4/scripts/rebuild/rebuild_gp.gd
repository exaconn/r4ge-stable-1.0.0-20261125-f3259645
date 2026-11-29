## data/gp (tools/godot_gp.py): the message tables (gp/text, tools/r4_text.py: pages' text and duration, pictures),
## the teams' backgrounds and portraits (R4.BIN 686 + 9 T: 18 strips of 48 x 96 a background, TIM 90 + N a portrait),
## the cards (0722), the trophies (0922 + N, textures 0913 + N: tools/r4_tables.py export_list), the chevrons (0677
## TIM 2), the Game Over's coins (0933 TIM 0), the R logo (0730/000 model bank, tools/r4_misc_models.py). The
## pictures written twice as wide (the game's 320 x 480 menu screen). (Not the ending movie: the game does not play it.)
class_name RebuildGp
extends RefCounted

const PUNCT := {1: ",", 2: ".", 3: ":", 4: ";", 5: "?", 6: "!", 7: "±", 8: "°", 9: "\"", 10: "\"", 11: "'", 12: "\"",
		13: "(", 14: ")", 15: "/", 16: "%", 17: "#", 18: "-", 19: "+", 20: "*", 21: "=", 22: "<", 23: ">", 24: "_",
		25: "@", 26: "$", 27: "~", 28: "`"}


static func run(rb: R4Rebuild) -> bool:
	var tables := []
	for t in 4:
		for r in 8:
			tables.append(678 + 9 * t + r)
	tables.append_array([723, 726, 728])
	for e: int in tables:
		var msgs: Variant = parse_text(rb.arc.leaf("%04d" % e))
		var slim := []
		for m: Variant in msgs:
			if m == null:
				slim.append(null)
			else:
				slim.append({"pictures": m["pictures"], "pages": (m["pages"] as Array).map(func(p): return {"text": p["text"], "duration": p["duration"]})})
		rb.write_json("gp/text/%04d.json" % e, slim)
	for t in 4:
		var bank := "%04d" % (686 + 9 * t)
		for k in 5:
			var big := Image.create(288, 288, false, Image.FORMAT_RGBA8)
			for s in 18:
				big.blit_rect(rb.tim_image(bank, 18 * k + s), Rect2i(0, 0, 48, 96), Vector2i((s % 6) * 48, (s / 6) * 96))
			rb.write_png("gp/team_%d/bg_%d.png" % [t, k], _wide(big))
		for n in 50:
			rb.write_png("gp/team_%d/face_%02d.png" % [t, n], _wide(rb.tim_image(bank, 90 + n)))
	for n in 24:
		rb.write_png("gp/cards/card_%02d.png" % n, _wide(rb.tim_image("0722", n)))
	for n in 9:
		var name := "objects_%04d" % (922 + n)
		var obj := RebuildObj.list_obj(rb.arc.leaf("%04d" % (922 + n)), name)
		RebuildObj.write(rb, obj, name, "gp/trophy_%d/" % n, "trophy_%d" % n, RebuildObj.vram(rb, ["%04d" % (913 + n)]))
	var ch := rb.tim_image("0677", 2)
	var w := ch.get_width()
	var h := ch.get_height()
	var icon := Image.create(3 * w + 12, h + 12, false, Image.FORMAT_RGBA8)
	icon.fill(Color(0, 0, 0, 1))
	for i in 3:
		icon.blit_rect(ch, Rect2i(0, 0, w, h), Vector2i(6 + i * w, 6))
	rb.write_png("gp/chevrons_icon.png", icon)
	rb.write_png("gp/chevron.png", ch)
	rb.write_png("gp/over_coins.png", rb.tim_image("0933", 0))
	var logo := RebuildObj.bank_obj(rb.arc.leaf("0730/000"), "model_0730_000")
	RebuildObj.write(rb, logo, "model_0730_000", "gp/r_logo/", "r_logo", RebuildObj.vram(rb, ["0730", "0731"], true))
	return true


## Each pixel doubled across.
static func _wide(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var out := img.duplicate() as Image
	out.resize(2 * w, h, Image.INTERPOLATE_NEAREST)
	return out


## tools/r4_text.py parse: the 40 messages of a table ({pages: [{duration, text...}], pictures}, null unused).
static func parse_text(d: PackedByteArray) -> Variant:
	if d.size() < 0x1b8:
		return null
	var msgs := []
	for i in 40:
		var np := d[0x50 + i]
		if np >= 0x80 or np == 0:
			msgs.append(null)
			continue
		var o := 0x1b8 + d.decode_u16(2 * i) * 2
		var pg := []
		for _p in np:
			var h0 := d.decode_u16(o)
			var n := d.decode_u16(o + 2) & 0xff
			o += 6
			var text := ""
			var k := 0
			while k < n:
				var c := d.decode_u16(o + 2 * k)
				if c & 0xfe00 == 0x6000 and k + 1 < n:
					var a := d.decode_u16(o + 2 * k + 2) & 0xff
					if c == 0x6003:
						text += "{face:%d}" % a
					elif c == 0x6004:
						text += "{t4:%d}" % a
					elif c == 0x6005:
						text += "{speed:%d}" % a
					k += 2
					continue
				text += _dec(c)
				k += 1
			o += 2 * n
			pg.append({"duration": h0 & 0xfff, "text": text})
		var pics := []
		for j in 8:
			var b := d[0x78 + i * 8 + j]
			pics.append(b - 256 if b > 127 else b)
		if pics.has(-1):
			pics = pics.slice(0, pics.find(-1))
		msgs.append({"pages": pg, "pictures": pics})
	return msgs


static func _dec(c: int) -> String:
	if c == 0:
		return " "
	if c & 0x1000:
		return (_dec(c & 0xfff) if c & 0xfff else "") + "\n"
	if c >= 0x41 and c <= 0x5a:
		return char(c + 0x20)
	if c >= 0x27 and c <= 0x40:
		return char(c + 0x1a)
	if c >= 29 and c <= 38:
		return str(c - 29)
	return PUNCT.get(c, "{%d}" % c)
