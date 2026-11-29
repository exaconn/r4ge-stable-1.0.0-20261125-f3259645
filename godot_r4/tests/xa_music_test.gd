## The game's XA songs read from the disc image (XaMusic, GameDisc, R4Disc): every song of XaMusic.TRACKS decoded,
## 37.8 kHz stereo 16-bit, as long as its Ogg file (data/sound/music, encoded from the same samples), the slowest
## decoding timed; MusicPlayer.looped on one (its loop points); RawAssets giving it for the Ogg's path (AssetPath.raw).
## godot --headless --path godot_r4 -s res://tests/xa_music_test.gd
extends SceneTree


func _initialize() -> void:
	var fails := 0
	print("disc: ", GameDisc.path())
	var worst := 0
	for f: String in XaMusic.TRACKS:
		var t := Time.get_ticks_msec()
		var s := XaMusic.stream(f)
		var ms := Time.get_ticks_msec() - t
		worst = maxi(worst, ms)
		var ogg := load("res://data/sound/music/" + f) as AudioStream
		var ok := s != null and s.mix_rate == 37800 and s.stereo and absf(s.get_length() - ogg.get_length()) < 0.05
		if not ok:
			fails += 1
			print("FAIL ", f, " ", s.get_length() if s else -1.0, " / ", ogg.get_length())
	print("songs %d, slowest decoding %d ms" % [XaMusic.TRACKS.size(), worst])
	# the songs kept as the game's ADPCM (R4Disc.xa_extract, the rebuilt R4.pck): decoded, the same samples
	var disc := GameDisc.open()
	var same := 0
	for ch in 7:
		var want := []
		var names := []
		for f: String in XaMusic.TRACKS:
			var t: Array = XaMusic.TRACKS[f]
			if int(t[0]) == ch:
				want.append([t[1], t[2]])
				names.append(f)
		var blobs: Array = disc.xa_extract(ch, want)
		for i in names.size():
			var t: Array = XaMusic.TRACKS[names[i]]
			if R4Disc.xa_decode(blobs[i]) == disc.xa_music(t[0], t[1], t[2]):
				same += 1
			else:
				fails += 1
				print("FAIL blob ", names[i])
	print("blobs decoded the same: %d / %d" % [same, XaMusic.TRACKS.size()])
	var w := MusicPlayer.looped(XaMusic.stream("ch2_track04.ogg"), true, 1.5) as AudioStreamWAV
	var lp := w.loop_mode == AudioStreamWAV.LOOP_FORWARD and w.loop_begin == 56700 and w.loop_end == w.data.size() / 4
	print("looped: ", lp)
	AssetPath.raw = true
	var r := RawAssets.load_file("res://data/sound/music/ch0_track00.ogg")
	print("raw path gives ", r.get_class())
	if not lp or not r is AudioStreamWAV:
		fails += 1
	print("FAILS %d" % fails)
	quit(1 if fails else 0)
