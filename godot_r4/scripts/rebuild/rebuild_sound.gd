## data/sound (tools/godot_sound.py): the VAB banks (engines 0732-0740, the race's 0746 / 0748, the announcer's
## 0749 / 0750, the title's 0729) as bank_NNNN/vagNNN.wav (SPU ADPCM, R4Archive.spu_decode, 44.1 kHz) and bank.json
## (programs, tones, VAGs and their loops; the engines' template), announcer.json (its phrases, EXE 0x800a052c /
## 0x800a0530; the final lap cue of each course, race setup table 6), music/tracks.json and game_music.json (the XA
## songs, XaMusic, and the songs themselves as chC_trackNN.xa; the game's track table, EXE 0x800a097c; the SEQ songs,
## RebuildSeq).
class_name RebuildSound
extends RefCounted

const ENGINE_BANKS := [732, 733, 734, 735, 736, 737, 738, 739, 740]
const SFX_BANKS := [746, 748, 749, 750, 729]


static func run(rb: R4Rebuild) -> bool:
	for e: int in ENGINE_BANKS + SFX_BANKS:
		var f := _vab_files(rb, e)
		if f.is_empty():
			return false
		var bank := _export_vab(rb, f[0], f[1], "sound/bank_%04d/" % e)
		if e in ENGINE_BANKS:
			bank["engine"] = _engine_template(f[2])
		rb.write_json("sound/bank_%04d/bank.json" % e, bank)
	# the announcer
	var phrases := {}
	for e: Array in [[749, 0x800a052c], [750, 0x800a0530]]:
		var table := []
		for ph in 0x19:
			var p := rb.exe_bytes(e[1] + 8 * ph, 4).decode_u32(0)
			var words: Variant = null
			if p != 0xffffffff:
				words = []
				while rb.exe_bytes(p, 2).decode_s16(0) > 0:
					words.append(rb.exe_bytes(p, 2).decode_s16(0))
					p += 2
			table.append(words)
		phrases[str(e[0])] = table
	var cues := []
	for k in 8:
		cues.append(RebuildSetups.segment_tables(rb, k)["final_lap_cue"][0]["segment"])
	rb.write_json("sound/announcer.json", {"phrases": phrases, "final_lap_cue": cues})
	# the XA songs: their lengths, the game's track table
	var tracks := []
	var names: Array = XaMusic.TRACKS.keys()
	names.sort()
	for f: String in names:
		var t: Array = XaMusic.TRACKS[f]
		tracks.append({"file": f, "channel": t[0], "seconds": snappedf(float(t[2]) / XaMusic.RATE, 0.1)})
	rb.write_json("sound/music/tracks.json", tracks)
	# the songs themselves, the game's ADPCM as it is (R4Disc.xa_extract: chC_trackNN.xa; XaMusic reads them, the
	# disc no longer needed)
	for ch in 7:
		var want := []
		var files := []
		for f: String in names:
			var t: Array = XaMusic.TRACKS[f]
			if int(t[0]) == ch:
				want.append([t[1], t[2]])
				files.append(f)
		var blobs: Array = rb.disc.xa_extract(ch, want)
		for i in files.size():
			rb.write_bytes("sound/music/%s.xa" % (files[i] as String).get_basename(), blobs[i])
	var order := {}
	for i in 38:
		var a := rb.exe_bytes(0x800a097c + 8 * i, 4).decode_u32(0)
		if not order.has(a >> 28):
			order[a >> 28] = []
		order[a >> 28].append([a & 0xfffffff, i])
	var xa := []
	xa.resize(38)
	for ch: int in order:
		var l: Array = order[ch]
		l.sort()
		for k in l.size():
			xa[l[k][1]] = "ch%d_track%02d.ogg" % [ch, k]
	rb.write_json("sound/music/game_music.json", {"xa": xa, "seq": RebuildSeq.songs(rb)})
	return true


## The VH, the VB and the entry's data (its first child's, for the engine template) of bank `e` (vab_files).
static func _vab_files(rb: R4Rebuild, e: int) -> Array:
	var p := "%04d" % e
	if rb.arc.is_archive(p):
		var datas := []
		for i in rb.arc.children(p):
			datas.append(rb.arc.leaf("%s/%03d" % [p, i]))
		for i in datas.size() - 1:
			var vh: PackedByteArray = datas[i]
			if vh.slice(0, 4).get_string_from_ascii() == "pBAV":
				return [vh, datas[i + 1], datas[0]]
		return []
	var d := rb.arc.leaf(p)
	var ps := d.decode_u16(0x12)
	var hl := 32 + 128 * 16 + 16 * 32 * ps + 512
	if d.size() <= hl + 0x800:
		return [d.slice(0, hl), rb.arc.leaf("%04d" % (e + 1)), d]
	return [d.slice(0, hl), d.slice(hl), d]


static func _export_vab(rb: R4Rebuild, vh: PackedByteArray, vb: PackedByteArray, dst: String) -> Dictionary:
	var ps := vh.decode_u16(0x12)
	var vs := vh.decode_u16(0x16)
	var progs := {}
	var k := 0
	for p in 128:
		var n := vh[32 + p * 16]
		if n == 0:
			continue
		var tones := []
		for t in n:
			var o := 32 + 128 * 16 + (k * 16 + t) * 32
			tones.append({"vag": vh.decode_s16(o + 22), "center": vh[o + 4], "shift": vh[o + 5], "pbmin": vh[o + 12],
					"pbmax": vh[o + 13], "vol": vh[o + 2], "pan": vh[o + 3], "min": vh[o + 6], "max": vh[o + 7],
					"reverb": vh[o + 1] & 4 != 0})
		progs[str(p)] = tones
		k += 1
	var so := 32 + 128 * 16 + 16 * 32 * ps
	var vags := {}
	var pos := 0
	for i in range(1, vs + 1):
		var size := vh.decode_u16(so + 2 * i) << 3
		var r := R4Archive.spu_decode(vb.slice(pos, pos + size))
		pos += size
		var fn := "vag%03d.wav" % i
		var pcm: PackedByteArray = r["pcm"]
		rb.write_bytes(dst + fn, wav(pcm, 44100, 1))
		vags[str(i)] = {"file": fn, "samples": pcm.size() / 2, "loop_start": r["loop_start"], "loop_end": r["loop_end"]}
	return {"programs": progs, "vags": vags}


## A RIFF WAV file of 16-bit PCM (as Python's wave module writes it).
static func wav(pcm: PackedByteArray, rate: int, channels: int) -> PackedByteArray:
	var h := PackedByteArray()
	h.resize(44)
	h.encode_u32(0, 0x46464952)
	h.encode_u32(4, 36 + pcm.size())
	h.encode_u32(8, 0x45564157)
	h.encode_u32(12, 0x20746d66)
	h.encode_u32(16, 16)
	h.encode_u16(20, 1)
	h.encode_u16(22, channels)
	h.encode_u32(24, rate)
	h.encode_u32(28, rate * 2 * channels)
	h.encode_u16(32, 2 * channels)
	h.encode_u16(34, 16)
	h.encode_u32(36, 0x61746164)
	h.encode_u32(40, pcm.size())
	return h + pcm


static func _engine_template(d: PackedByteArray) -> Dictionary:
	var states := []
	for st in 2:
		var voices := []
		for v in 5:
			var o := st * 0x2d0 + v * 0x90
			var c := func(off: int) -> Array:
				var a := []
				for i in 9:
					a.append(d.decode_s32(o + off + 4 * i))
				return a
			voices.append({"pitch_x": c.call(0), "pitch_y": c.call(36), "vol_x": c.call(72), "vol_y": c.call(108)})
		states.append(voices)
	var pr := []
	for base: int in [0x5a0, 0x5aa]:
		var a := []
		for i in 5:
			a.append(d.decode_s16(base + 2 * i))
		pr.append(a)
	return {"states": states, "programs": pr, "rpm_normaliser": d.decode_u16(0x5b4), "volume_factor": d.decode_u16(0x5b6)}
