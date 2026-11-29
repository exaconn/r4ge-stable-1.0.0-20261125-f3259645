## Race announcer: the phrase queue of FUN_8004f5e0 / FUN_8004f720 and the race events that fill it
## (FUN_80034b50 countdown, FUN_8003c740 laps / best lap / finish, FUN_80039c04 final-lap cue, FUN_80049870 rivals
## with the gaps approximated by path progress; the time-attack split calls of rec_8003c4b0 are not ported). A phrase is a list of words, each a program of the announcer bank
## (0749 in a Grand Prix, 0750 otherwise: FUN_8004e72c), played one after the other on voices 4 / 5 by RaceAudio.
class_name Announcer
extends RefCounted

const QUEUE := 7                    # words waiting, at most (the 8-short buffer at 0x800f6950 + terminator)
const RIVAL_COOLDOWN := 0x5a        # _DAT_800f6990: frames between two rival calls (Grand Prix)

var bank := 749
var phrases: Array = []
var final_lap_cue := -1
var words: Array[int] = []          # 0x800f6950
var pos := 0                        # _DAT_800f6940: next word
var interrupt := false              # _DAT_800f6948
var cooldown := 0                   # _DAT_800f6990
var flags := 0                      # _DAT_800ac078 (countdown words said)
var behind := {}                    # 0x800f6974: rivals already called out as close behind
var near_leader := false            # _DAT_800f6970
var _primed := false                # the flags set from the grid, silently
var _gp := false

static var _data: Dictionary
## The calls by kind, each can be turned off (OPTIONS > Audio; not in the game): kind -> its phrases, its label.
const KINDS := {
	"start": [[0, 1, 2, 3, 4, 0x17, 0x18], "Countdown and start (3, 2, 1, GO and the calls after)"],
	"laps": [[6, 7, 8, 0xf, 0x12], "Laps to go and final lap"],
	"best_lap": [[9], "Best lap"],
	"splits": [[0x15, 0x16], "Time attack splits (faster / slower)"],
	"rivals": [[0xb, 0xc, 0xd, 0xe], "Rivals (Grand Prix: closing in, the leader within reach)"],
	"finish": [[0x13, 0x14], "Finish"],
}
static var off := {}                # kind -> true: its calls not said


## The kind of a phrase (KINDS), or "".
static func kind_of(phrase: int) -> String:
	for k: String in KINDS:
		if phrase in KINDS[k][0]:
			return k
	return ""


func _init(grand_prix: bool, course_index: int) -> void:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/sound/announcer.json"))
	_gp = grand_prix
	bank = 749 if grand_prix else 750
	phrases = _data["phrases"][str(bank)]
	final_lap_cue = int(_data["final_lap_cue"][course_index])


## FUN_8004f5e0: queue the words of a phrase; `cut` drops what is queued and the word playing. A kind turned off
## (off) is not queued.
func say(phrase: int, cut := false) -> void:
	if phrase < 0 or phrase >= phrases.size() or phrases[phrase] == null or off.get(kind_of(phrase), false):
		return
	var w: Array = phrases[phrase]
	if words.is_empty() or cut:
		words.clear()
		pos = 0
		interrupt = cut
	elif words.size() + w.size() > QUEUE:
		return
	for x in w:
		words.append(int(x))


## FUN_8004f720, once per frame: the next word to key on (busy: the previous word still sounds), or -1. A cut
## phrase keys its first word at once.
func next_word(busy: bool) -> int:
	if _gp and cooldown > 0:
		cooldown -= 1
	if words.is_empty():
		return -1
	if pos >= words.size():
		words.clear()
		pos = 0
		return -1
	if busy and (not interrupt or pos > 0):
		return -1
	pos += 1
	return words[pos - 1]


## FUN_80034b50: "3", "2", "1", "GO" and the two calls after the start, by race frame.
func countdown(frame: int) -> void:
	for e in [[0x79, 0, 1], [0x97, 1, 2], [0xb5, 2, 0], [0xd3, 3, 4], [0x10f, 0x17, 8], [0x14b, 0x18, 0x10]]:
		if frame == e[0] and (e[2] == 0 or flags & e[2] == 0):
			say(e[1])
			flags |= e[2]


## FUN_8003c740 when the player crosses the line into lap `lap` (1-based) of `laps`: a best lap (not on the first
## crossing), then the laps to go (phrases 6-8 for 3 / 2 / 1 laps left after this one, 0xf for the final lap).
func new_lap(lap: int, laps: int, best: bool) -> void:
	if best and lap != 1:
		say(9)
	var n := 9 - (laps - lap)
	if n > 5 and lap <= laps:
		say(0xf if n == 9 else n)


## FUN_8003c740 at the finish: 0x13; in a Grand Prix 0x13 within the qualifying places (the first stage's: 3rd,
## 0x8009faec), else 0x14 (a retry left).
func finish(pos_: int) -> void:
	say(0x14 if _gp and pos_ > 3 else 0x13, true)


## FUN_80039c04: once, on the final lap, at the course's cue segment.
func final_lap(progress: int, lap_len: int, laps: int, seg: int) -> void:
	if flags & 0x100 == 0 and progress >= (laps - 1) * lap_len and seg == final_lap_cue:
		say(0x12)
		flags = 0x100


## FUN_80049870 (Grand Prix): a rival closing in behind (gap player - rival < 2000, ahead included, once until it is
## 6000 behind again: overtaking a car does not call it out) and the
## leader within reach (gap > -1500 while the player is second); one of two phrases each, at most every 3 s.
func rivals(gaps_behind: Dictionary, gap_leader: int) -> void:
	if not _gp:
		return
	if not _primed:
		# the first race frame: the grid order is not a rival closing in (the player starts last, every rival
		# within 2000 ahead); those within reach are marked as called out, without a word
		_primed = true
		for k: int in gaps_behind:
			behind[k] = gaps_behind[k] < 2000
		near_leader = gap_leader != 0x7fffffff and gap_leader > -0x5dc
		return
	for k: int in gaps_behind:
		var g: int = gaps_behind[k]
		if g < 2000 and not behind.get(k, false):
			if cooldown == 0:
				say(0xd + (randi() & 1))
			behind[k] = true
			cooldown = RIVAL_COOLDOWN
		elif g > 6000:
			behind[k] = false
	if gap_leader != 0x7fffffff:
		if gap_leader > -0x5dc and not near_leader:
			if cooldown == 0:
				say(0xb + (randi() & 1))
			near_leader = true
			cooldown = RIVAL_COOLDOWN
		elif gap_leader < -5000:
			near_leader = false
