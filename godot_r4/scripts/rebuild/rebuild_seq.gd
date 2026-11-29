## The SEQ songs (R4.BIN 0730, FUN_80053ebc; tools/seq_render.py, ported: R4Seq, the same samples): 0 the menus'
## (SEQ 002, VAB 004 / 006), 1 the Grand Prix's last talk (SEQ 003, VAB 005 / 007), rendered with their VABs, their
## loops folded (the loop start, seconds, in game_music.json). Written as WAV (sound/music/seq_*.wav: the game cannot
## encode Ogg Vorbis; the Python tools' are .ogg), game_music.json naming them.
class_name RebuildSeq
extends RefCounted

const SONGS := [["seq_menu", 2, 4, 6], ["seq_end", 3, 5, 7]]


## The songs rendered and written; their game_music.json entries ({file, loop}).
static func songs(rb: R4Rebuild) -> Array:
	var out := []
	for s: Array in SONGS:
		var r := R4Seq.render(rb.arc.leaf("0730/%03d" % s[1]), rb.arc.leaf("0730/%03d" % s[2]),
				rb.arc.leaf("0730/%03d" % s[3]))
		rb.write_bytes("sound/music/%s.wav" % s[0], RebuildSound.wav(r["pcm"], 44100, 2))
		out.append({"file": s[0] + ".wav", "loop": r["loop"]})
	return out
