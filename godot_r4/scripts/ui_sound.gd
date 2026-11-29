## The menus' sound effects as the game's (FUN_8004f554(k) > FUN_8004f20c: program k of the system bank, VAB slot 0
## = R4.BIN 0746, both tones keyed at note 60, volume 0x7f, centre): 0 the cursor, 1 a choice made, 2 back, 3 the
## text box, 4 a page. Main plays them for the menus' pad / keyboard actions (no race running); a menu that takes its
## keys itself (GrandPrixMenu) plays its own through cue(). One player, polyphonic (AudioStreamPolyphonic, VOICES
## at once: a sound quickly after another overlaps it, as the SPU's voices).
class_name UiSound
extends AudioStreamPlayer

const BANK := 746
enum { CURSOR, DECIDE, CANCEL, TEXT, PAGE }

const VOICES := 4
const LEVEL_DB := -6.0


func _ready() -> void:
	add_to_group("ui_sound")
	bus = AudioBuses.bus(AudioBuses.UI)
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = VOICES
	stream = poly
	play()


## Program `k`: its first tone's sample at note 60 against its centre (the second tone, its stereo twin, detuned by
## a fifth of a semitone, is folded in).
func play_sound(k: int) -> void:
	var b := RaceAudio.bank(BANK)
	var tones: Array = b["programs"].get(str(k), [])
	if tones.is_empty():
		return
	var t: Dictionary = tones[0]
	if not playing:
		play()
	var pb := get_stream_playback() as AudioStreamPlaybackPolyphonic
	if pb == null:
		return
	pb.play_stream(b["streams"][int(t["vag"])], 0.0, LEVEL_DB + linear_to_db(float(t["vol"]) / 127.0),
			pow(2.0, (60.0 - float(t["center"]) - float(t["shift"]) / 128.0) / 12.0))


## Program `k` on the game's UiSound (the one in the tree), from any node.
static func cue(from: Node, k: int) -> void:
	var u := from.get_tree().get_first_node_in_group("ui_sound") as UiSound
	if u:
		u.play_sound(k)


## The menus' sound of a key a menu took itself (its _input, before Main's: Main never hears it): A the choice made,
## B back, the directions and the menus' other steps the cursor.
static func cue_event(from: Node, ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_accept"):
		cue(from, DECIDE)
	elif ev.is_action_pressed("ui_cancel"):
		cue(from, CANCEL)
	else:
		for a in ["ui_left", "ui_right", "ui_up", "ui_down", "r4_paint", "r4_gearbox", "r4_maker_prev", "r4_maker_next"]:
			if ev.is_action_pressed(a, true):
				cue(from, CURSOR)
				return
