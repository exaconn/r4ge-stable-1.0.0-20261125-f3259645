## The Grand Prix's team and maker cards at 4 x (data/gp/cards/hd_NN.png, 640 x 704): the game's first picture of each
## card with the better logo of captures/ over its whole picture, the white bands of its top and bottom gone (Age Solo:
## over its tall panel only, its white sides kept). The logo keeps its aspect: its sides or plain margins cropped.
## GpData.card takes them when they are there.
## godot --headless --path godot_r4 -s res://tools/gp_cards_hd.gd
extends SceneTree

const X := 4
const SRC := "res://../captures/"
const PANEL := Rect2i(2, 2, 156, 156)               # the card's picture inside its black edge, in the card's pixels
## card -> [file, the panel, the picture's border to leave out (of 400 across), the part of its width shown (0: all that
## the panel's aspect lets through)]
const CARDS := {
	0: ["DRT.svg", PANEL, 0, 0.0], 3: ["MMM.svg", PANEL, 0, 0.86], 6: ["PRC.svg", PANEL, 4, 0.0], 9: ["RTS.svg", PANEL, 0, 0.0],
	12: ["Assoluto.webp", PANEL, 0, 0.0], 15: ["Lizard.webp", PANEL, 0, 0.0], 18: ["Terrazi.webp", PANEL, 0, 0.0],
	21: ["Age.webp", Rect2i(42, 0, 76, 158), 0, 0.0],
}


func _source(file: String, height: int) -> Image:
	var path := ProjectSettings.globalize_path(SRC + file)
	var img := Image.new()
	if file.ends_with(".svg"):
		# rasterised for the panel's height at 2 x, then reduced
		var probe := Image.new()
		probe.load_svg_from_buffer(FileAccess.get_file_as_bytes(path), 1.0)
		img.load_svg_from_buffer(FileAccess.get_file_as_bytes(path), 2.0 * height / probe.get_height())
	else:
		img = Image.load_from_file(path)
	img.convert(Image.FORMAT_RGBA8)
	return img


func _initialize() -> void:
	for n: int in CARDS:
		var c: Array = CARDS[n]
		var base := Image.load_from_file(AssetPath.of("res://data/gp/cards/card_%02d.png" % n))
		base.convert(Image.FORMAT_RGBA8)
		base.resize(base.get_width() * X, base.get_height() * X, Image.INTERPOLATE_NEAREST)
		var panel := Rect2i(c[1].position * X, c[1].size * X)
		var src := _source(c[0], panel.size.y * 2)
		var cut: int = c[2] * src.get_width() / 400
		if cut > 0:
			src = src.get_region(Rect2i(cut, cut, src.get_width() - 2 * cut, src.get_height() - 2 * cut))
		var want := float(panel.size.x) / panel.size.y
		var w: float = src.get_width() * c[3] if c[3] > 0.0 else minf(src.get_width(), src.get_height() * want)
		var view := Vector2i(int(round(w)), int(round(w / want)))
		# the view centred on the picture, what it has past the picture in the picture's background
		var corner := src.get_pixel(1, 1)
		var shown := Image.create_empty(view.x, view.y, false, Image.FORMAT_RGBA8)
		shown.fill(corner if corner.a > 0.99 else Color.WHITE)
		var from := (src.get_size() - view) / 2
		var region := Rect2i(from.max(Vector2i.ZERO), view.min(src.get_size()))
		shown.blend_rect(src, region, (-from).max(Vector2i.ZERO))
		shown.resize(panel.size.x, panel.size.y, Image.INTERPOLATE_LANCZOS)
		base.blit_rect(shown, Rect2i(Vector2i.ZERO, shown.get_size()), panel.position)
		base.save_png("res://data/gp/cards/hd_%02d.png" % n)
		print("card %d: %s  from %s" % [n, base.get_size(), c[0]])
	quit()
