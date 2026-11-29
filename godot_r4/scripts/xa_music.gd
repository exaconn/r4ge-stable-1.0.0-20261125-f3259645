## The game's XA music read from the disc image itself (GameDisc, R4Disc.xa_music: R4.STR's 7 interleaved channels,
## 37.8 kHz stereo ADPCM, decoded as ffmpeg's adpcm_xa): the songs of data/sound/music (chC_trackNN.ogg, tools/
## godot_sound.py) as 16-bit PCM, the same samples as the files they were encoded from (assets/music/channelC/
## trackNN.flac, cut at the silences by tools/split_xa_music.sh). TRACKS: each song's channel, first frame and frame
## count in its channel (found by matching those files; the same every time: the disc is the same). A song is
## decoded on its reader's thread (SongLoader) from the channel's start (the ADPCM filters' state runs on): 0.9 s
## at most; 37.8 kHz stereo 16-bit: 9 MB a minute.
class_name XaMusic
extends RefCounted

const RATE := 37800
const TRACKS := {
	"ch0_track00.ogg": [0, 0, 13977787],
	"ch0_track01.ogg": [0, 14067057, 13962187],
	"ch0_track02.ogg": [0, 28102598, 13964944],
	"ch1_track00.ogg": [1, 0, 13975109],
	"ch1_track01.ogg": [1, 14055323, 13970878],
	"ch1_track02.ogg": [1, 28100446, 10175718],
	"ch2_track00.ogg": [2, 0, 13979760],
	"ch2_track01.ogg": [2, 14056755, 13971548],
	"ch2_track02.ogg": [2, 28099031, 4527330],
	"ch2_track03.ogg": [2, 32712345, 3761706],
	"ch2_track04.ogg": [2, 36554647, 3425599],
	"ch3_track00.ogg": [3, 0, 13980124],
	"ch3_track01.ogg": [3, 14052037, 13977205],
	"ch3_track02.ogg": [3, 28099063, 4529705],
	"ch3_track03.ogg": [3, 32714263, 3760441],
	"ch3_track04.ogg": [3, 36563519, 2397505],
	"ch4_track00.ogg": [4, 0, 13979966],
	"ch4_track01.ogg": [4, 14049973, 13978385],
	"ch4_track02.ogg": [4, 28099061, 4527307],
	"ch4_track03.ogg": [4, 32711702, 3761923],
	"ch4_track04.ogg": [4, 36554393, 678847],
	"ch4_track05.ogg": [4, 37346410, 217742],
	"ch4_track06.ogg": [4, 37626638, 197328],
	"ch5_track00.ogg": [5, 0, 13979667],
	"ch5_track01.ogg": [5, 14055574, 13973303],
	"ch5_track02.ogg": [5, 28099032, 4529911],
	"ch5_track03.ogg": [5, 32712639, 3761281],
	"ch5_track04.ogg": [5, 36555125, 301400],
	"ch5_track05.ogg": [5, 36925068, 222324],
	"ch5_track06.ogg": [5, 37211338, 221632],
	"ch5_track07.ogg": [5, 37495600, 213031],
	"ch5_track08.ogg": [5, 37771788, 190922],
	"ch6_track00.ogg": [6, 0, 13981131],
	"ch6_track01.ogg": [6, 14059458, 13969028],
	"ch6_track02.ogg": [6, 28099983, 4528205],
	"ch6_track03.ogg": [6, 32697697, 4529610],
	"ch6_track04.ogg": [6, 37296046, 220017],
	"ch6_track05.ogg": [6, 37580264, 203505],
}


## Whether `file` (a path or name in data/sound/music) is one of the game's XA songs.
static func has(file: String) -> bool:
	return TRACKS.has(file.get_file())


## The song `file`: from its .xa file (the rebuilt data's R4.pck: the game's ADPCM, R4Disc.xa_decode) or else
## decoded from the disc; null without either (or not one of TRACKS). Thread-safe: its own R4Disc.
static func stream(file: String) -> AudioStreamWAV:
	var t: Array = TRACKS.get(file.get_file(), [])
	if t.is_empty():
		return null
	var pcm := PackedByteArray()
	var xa := AssetPath.of("res://data/sound/music/%s.xa" % file.get_file().get_basename())
	if FileAccess.file_exists(xa):
		pcm = R4Disc.xa_decode(FileAccess.get_file_as_bytes(xa))
	else:
		var disc := GameDisc.open()
		if disc == null:
			return null
		pcm = disc.xa_music(t[0], t[1], t[2])
	if pcm.is_empty():
		return null
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = true
	s.data = pcm
	return s
