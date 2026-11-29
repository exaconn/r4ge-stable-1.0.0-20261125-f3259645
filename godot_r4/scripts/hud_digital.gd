## The "digital" race HUD (OPTIONS > Game > HUD; not in the game): for now the modern one (HudModern) in the DRT
## team's colours (Dig Racing Team): its cyan (the team's logo, 74 214 231) in place of the yellow, a yellow in
## place of the red (the ring from 8000, the 8 to 10, the player on the map), the same places and light.
class_name HudDigital
extends HudModern

const CYAN := Color(0.29, 0.84, 0.906)          # DRT cyan (its logo: 74 214 231)
const DRT_YELLOW := Color(1.0, 0.86, 0.1)       # DRT yellow (the red's place)


func _init() -> void:
	super._init()
	accent = CYAN
	alert = DRT_YELLOW
