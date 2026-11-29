## PlayStation button icons for the menus' hints and buttons, drawn from small SVGs (no font has them): the pad's
## south / east / west / north buttons (Godot's A / B / X / Y) as cross, circle, square and triangle, the symbol
## alone as the game's menus print it (no disc round it). The menus write their texts with Ⓐ Ⓑ Ⓧ Ⓨ; fill turns
## them into these icons. The SVG is drawn at 128 x 128 with mipmaps, shown smooth (LINEAR_WITH_MIPMAPS)
## at the text's size.
class_name PadIcons
extends RefCounted

const GLYPHS := {"Ⓐ": "cross", "Ⓑ": "circle", "Ⓧ": "square", "Ⓨ": "triangle"}
const SHAPES := {
	"cross": "<path d='M12 12 L52 52 M52 12 L12 52' stroke='#f2f2f2' stroke-width='10' stroke-linecap='round'/>",
	"circle": "<circle cx='32' cy='32' r='21' fill='none' stroke='#f2f2f2' stroke-width='9'/>",
	"square": "<rect x='12' y='12' width='40' height='40' fill='none' stroke='#f2f2f2' stroke-width='9'/>",
	"triangle": "<path d='M32 8 L56 50 L8 50 Z' fill='none' stroke='#f2f2f2' stroke-width='9' stroke-linejoin='round'/>",
}

static var _cache := {}


## The icon of a button (cross / circle / square / triangle), 128 x 128 with its mipmaps.
static func icon(name: String) -> Texture2D:
	if not _cache.has(name):
		var svg: String = "<svg xmlns='http://www.w3.org/2000/svg' width='64' height='64'>" + SHAPES[name] + "</svg>"
		var img := Image.new()
		img.load_svg_from_string(svg, 2.0)
		img.generate_mipmaps()
		_cache[name] = ImageTexture.create_from_image(img)
	return _cache[name]


## The text without its glyphs (a button whose key is told elsewhere, as the keys' bar).
static func bare(text: String) -> String:
	for g in GLYPHS:
		text = text.replace(g, "")
	return text.strip_edges()


## A hint line with its glyphs as inline icons, in a RichTextLabel (aligned as `align`).
static func fill(rtl: RichTextLabel, text: String, align := HORIZONTAL_ALIGNMENT_LEFT, size := 20) -> void:
	rtl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rtl.clear()
	rtl.push_paragraph(align)
	var run := ""
	for ch in text:
		if GLYPHS.has(ch):
			if run != "":
				rtl.add_text(run)
				run = ""
			rtl.add_image(icon(GLYPHS[ch]), size, size, Color.WHITE, INLINE_ALIGNMENT_CENTER)
		else:
			run += ch
	if run != "":
		rtl.add_text(run)
	rtl.pop()
