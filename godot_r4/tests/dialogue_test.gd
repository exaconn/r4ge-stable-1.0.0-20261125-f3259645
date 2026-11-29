## Grand Prix dialogue scene (with display): DRT's table for race 2 (0679), message 4 (pauses before its
## punctuation, faces 3, 4, 5, 1, 3), in a DialogueBox under a GlowLayer outlining its box: the first page types in
## the frames its {speed:n} add up to (captured dialogue_typing.png halfway, dialogue_page.png typed), A shows the
## next page with its new portrait, A on a page typing shows it whole; then play_messages of two messages runs
## through both on A (`finished` once), and B (skip) ends a sequence at once. The box: the game's message frame
## (its *Message tab), its outline lit by the GlowLayer.
## godot --path godot_r4 -s res://tests/dialogue_test.gd
extends SceneTree

var box: DialogueBox
var n := 0
var done := 0
var typed_at := -1
var expect := 0


func _initialize() -> void:
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.theme = MenuFont.theme()
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	box = DialogueBox.make()
	box.finished.connect(func(): done += 1)
	ui.add_child(box)
	var glow := GlowLayer.new()
	glow.draw_fn = func(g: GlowLayer): g.outline_shape(box.shape(), false, 0.2)
	ui.add_child(glow)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _physics_process(_delta: float) -> bool:
	n += 1
	if n == 5:
		var msg := GpData.message(GpData.team_table(0, 1), 4)
		box.play(0, msg)
		# the frames the first page's glyphs wait (1 by default, {speed:n} after)
		var d: PackedInt32Array = box.get("_delays")
		for v in d:
			expect += v
		print("page 1: ", box.get("_plain").length(), " characters, ", expect, " frames to type; portrait ",
				(box.get("_portrait").texture as AtlasTexture).atlas.resource_path.get_file(), " ", box.get("_caption").text)
	elif n > 5 and typed_at < 0 and box.typed():
		typed_at = n - 5
		print("typed in ", typed_at, " physics frames (expected ~", expect, ")")
	if n == 5 + expect / 2:
		_shot("dialogue_typing.png")
	elif n == 5 + expect + 20:
		_shot("dialogue_page.png")
		box.advance()
	elif n == 5 + expect + 24:
		print("A: page ", box.get("_page") + 1, " typing ", not box.typed())
		box.advance()
	elif n == 5 + expect + 26:
		print("A while typing: typed ", box.typed(), "  portrait ", (box.get("_portrait").texture as AtlasTexture).atlas.resource_path.get_file(), " ", box.get("_caption").text)
		done = 0
		box.play_messages(1, [GpData.message(GpData.team_table(1, 1), 4), GpData.message(GpData.team_table(1, 1), 5)])
	elif n > 5 + expect + 26 and n < 5 + expect + 400 and done == 0 and n % 2 == 0:
		box.advance()
	elif n == 5 + expect + 400:
		print("play_messages: finished ", done, " time(s)")
		done = 0
		box.play_messages(2, [GpData.message(GpData.team_table(2, 1), 4), GpData.message(GpData.team_table(2, 1), 5)])
		box.skip()
		print("B: finished ", done, "  text empty ", box.get("_text").text == "")
		return true
	return false
