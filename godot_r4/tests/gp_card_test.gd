## The Grand Prix's animated cards (GpCard, with display): PRC's three pictures (0722: 6, 7, 8) on two cards, the
## left one chosen: its first picture at once,
## held, then crossfading to the next (captured gp_card_cross.png halfway), the next ones in turn; the right one, not
## chosen, stays on its first picture. Prints the pictures shown along the way.
## godot --path godot_r4 -s res://tests/gp_card_test.gd
extends SceneTree

var cards: Array[GpCard] = []
var n := 0
var seen := []
var shot := {}


func _initialize() -> void:
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	for i in 2:
		var c := GpCard.new()
		c.position = Vector2(360 + i * 340, 200)
		c.size = Vector2(200, 220)
		var pics: Array[Texture2D] = [GpData.card(6), GpData.card(7), GpData.card(8)]
		c.set_pictures(pics)
		ui.add_child(c)
		cards.append(c)
	cards[0].set_chosen(true)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _process(_delta: float) -> bool:
	n += 1
	var c := cards[0]
	var state := "%d:%d" % [c.get("_step"), c.get("_pic")]
	if seen.is_empty() or seen.back() != state:
		seen.append(state)
	if c.get("_step") == 1 and c.get("_t") >= 6 and not shot.has("cross"):
		shot["cross"] = c.get("_t")
		_shot("gp_card_cross.png")
	if n > 520:
		print("chosen card (step:picture): ", " ".join(seen))
		print("captured at frames ", shot)
		print("other card: step %d picture %d" % [cards[1].get("_step"), cards[1].get("_pic")])
		return true
	return false
