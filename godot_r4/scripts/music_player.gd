## All the music, on the Music bus (OPTIONS > Audio "Music"), its players in main.tscn:
## - ScreenA / ScreenB: the game's music outside the races, as each screen of the original plays it ("moods",
##   play_mood; data/sound/music/game_music.json, tools/godot_sound.py: the XA tracks by the game's index, EXE
##   0x800a097c, and the two SEQ songs rendered with their VABs by tools/seq_render.py, looping from their loop
##   start); a new mood fades the old one out (FADE) on one player while the new one starts on the other:
##   "title" XA 37 (the title FUN_8005d634, also the main menu), "menu" SEQ 0 (team choice FUN_800418fc, the Time
##   Attack / garage / records overlays, the menus after a race rec_8007ada4), "lobby" XA 2 (the Grand Prix's race
##   screen, overlay 0659 screen 0x11), "delivery" XA 1 (18 s, once: the new car's delivery FUN_80039fdc, started on
##   the loading screen 0x10 FUN_800306d0 just before), "final" SEQ 1 (the manager's last talk, FUN_8003baa8 on race
##   8), "over" XA 36 (the Game Over screen FUN_8001e388, once), "" none (races, the movie, the trophy after it; the
##   rules presentation plays its narration, XA 0, itself);
## - Playlist: the main menu's songs (not in the game; OPTIONS > Music, section Menu): the songs of MusicList ticked,
##   in their order or shuffled (`music/menu_shuffle`), one after the other across the lounge's demonstrations; R1 /
##   L1 the next / the previous, R1 held one at random (HomeMenu); none ticked: no music. Played while the main menu
##   shows (`playlist_active`), paused under the other menus (where it was), faded in and out;
## - Race: the race's music, lent to the race running (race_player: RaceAudio plays it, its songs, fades and loops,
##   and gives it back at its end, stopped). Not the main menu's background race (its music silent: its own player).
## Main owns it (main.tscn); found from anywhere through the group "music_player" (of()).
class_name MusicPlayer
extends Node

signal changed(title: String)           # a song of the playlist started (its title)

const DIR := "res://data/sound/music/"
const FADE := 0.6
const VOLUME_DB := -8.0                   # the menus' songs (moods and playlist)
const MOODS := {"title": ["xa", 37], "menu": ["seq", 0], "lobby": ["xa", 2], "delivery": ["xa", 1, false],
		"final": ["seq", 1], "over": ["xa", 36, false]}

## The songs' titles as the game shows them (EXE 0x800a0b14 + 32 x XA index).
const TITLES := {11: "YOUR VIBE", 12: "SILHOUETTE DANCE", 13: "MOVE ME", 14: "NAKED GLOW", 15: "THE RIDE",
		16: "REVLIMIT FUNK", 17: "THE OBJECTIVE", 18: "THRU", 19: "MOTOR SPECIES", 20: "LUCID RHYTHMS",
		21: "QUIET CURVES", 22: "BURNIN' RUBBER", 23: "PEARL BLUE SOUL", 24: "MOVIN' IN CIRCLES", 25: "EAT 'EM UP!"}

static var _table := {}

# --- moods --------------------------------------------------------------------------------------------------------
var mood := ""
var _screen: AudioStreamPlayer          # the mood playing's player (ScreenA or ScreenB), null none
var _screen_tw := {}                    # player -> its fade-out

# --- playlist -----------------------------------------------------------------------------------------------------
## Every song of the section Menu (MusicList.scan), and of the section Race (OPTIONS shows them).
var race_songs: Array[Dictionary] = []
var songs: Array[Dictionary] = []
var playlist_active := false:
	set(v):
		if v != playlist_active:
			playlist_active = v
			_fade_to(v)
var _order: Array[int] = []             # the playlist: indices into songs
var _at := -1                           # the song playing: its place in _order
var _key_playing := ""                  # its key
var _tween: Tween
var _asked := 0                         # the last song asked for (_play: one read too late is dropped)
var _unread := 0                        # songs in a row that could not be read
var _tasks: Array[int] = []             # the workers reading the player's files

@onready var _screens: Array[AudioStreamPlayer] = [$ScreenA, $ScreenB]
@onready var _list: AudioStreamPlayer = $Playlist
@onready var _race: AudioStreamPlayer = $Race


func _ready() -> void:
	add_to_group("music_player")
	for p: AudioStreamPlayer in [$ScreenA, $ScreenB, $Playlist, $Race]:
		p.bus = AudioBuses.bus(AudioBuses.MUSIC)
	for p: AudioStreamPlayer in _screens:
		p.finished.connect(_wav_ended.bind(p))
	_list.finished.connect(func(): step(1))
	scan()


func _exit_tree() -> void:
	for t in _tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()


## The game's MusicPlayer (the one in the tree), null without Main (tests).
static func of(from: Node) -> MusicPlayer:
	return from.get_tree().get_first_node_in_group("music_player") as MusicPlayer if from.is_inside_tree() else null


## The file of XA track `i` (the game's index), "" without the export.
static func xa(i: int) -> String:
	_load()
	var l: Array = _table.get("xa", [])
	return l[i] if i >= 0 and i < l.size() else ""


static func _load() -> void:
	if _table.is_empty() and FileAccess.file_exists(DIR + "game_music.json"):
		_table = JSON.parse_string(FileAccess.get_file_as_string(DIR + "game_music.json"))


# --- moods --------------------------------------------------------------------------------------------------------

## A copy of song `s` looping (or not) from `from` seconds, whatever its kind: Ogg Vorbis, MP3, or 16-bit WAV (the
## game's XA songs read from the disc, XaMusic: the song itself when it already loops so, a copy costing 50 ms of
## its data otherwise; the moods loop theirs by playing them again, _wav_ended).
static func looped(s: AudioStream, loop: bool, from := 0.0) -> AudioStream:
	if s is AudioStreamWAV and (s as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED and not loop:
		return s
	var c := s.duplicate() as AudioStream
	if c is AudioStreamOggVorbis:
		(c as AudioStreamOggVorbis).loop = loop
		(c as AudioStreamOggVorbis).loop_offset = from
	elif c is AudioStreamMP3:
		(c as AudioStreamMP3).loop = loop
		(c as AudioStreamMP3).loop_offset = from
	elif c is AudioStreamWAV:
		var w := c as AudioStreamWAV
		var frames := w.data.size() / (4 if w.stereo else 2) if w.format == AudioStreamWAV.FORMAT_16_BITS else int(w.get_length() * w.mix_rate)
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
		w.loop_begin = clampi(int(from * w.mix_rate), 0, maxi(frames - 1, 0))
		w.loop_end = frames
	return c


## Plays `m` (MOODS), unless it already plays; the old one faded out over `fade` seconds on its player.
func play_mood(m: String, fade := FADE) -> void:
	if m == mood:
		return
	mood = m
	if _screen:
		var old := _screen
		_screen = null
		_kill_fade(old)
		var tw := old.create_tween()
		tw.tween_property(old, "volume_db", -40.0, fade)
		tw.tween_callback(func():
			old.stop()
			old.stream = null)
		_screen_tw[old] = tw
	if not MOODS.has(m):
		return
	_load()
	var d: Array = MOODS[m]
	var file := xa(d[1])
	var from := 0.0
	if d[0] == "seq":
		var seq: Array = _table.get("seq", [])
		if d[1] < seq.size():
			file = seq[d[1]]["file"]
			from = float(seq[d[1]]["loop"])
	if file == "" or not AssetPath.exists(DIR + file):
		return
	SongLoader.fetch(DIR + file, _read_mood.bind(m, d.size() < 3 or d[2], from))


func _kill_fade(p: AudioStreamPlayer) -> void:
	var tw: Tween = _screen_tw.get(p)
	if tw and tw.is_valid():
		tw.kill()
	_screen_tw.erase(p)


## The song of mood `m` read (SongLoader), unless the mood has changed since: on the player not fading out (the
## other one, or the one fading the longest ago, stopped).
func _read_mood(stream: AudioStream, m: String, loop: bool, from: float) -> void:
	if m != mood or _screen:
		return
	var wav := stream is AudioStreamWAV
	var s := looped(stream, loop and not wav, from)
	var p: AudioStreamPlayer = _screens[0] if not _screens[0].playing else _screens[1]
	_kill_fade(p)
	p.stop()
	p.stream = s
	p.volume_db = VOLUME_DB
	p.set_meta(&"wav_loop", from if wav and loop else -1.0)
	p.play()
	_screen = p


## A mood's WAV song (XaMusic) at its end: again from its loop point, while it is the mood playing.
func _wav_ended(p: AudioStreamPlayer) -> void:
	var from: float = p.get_meta(&"wav_loop", -1.0)
	if from >= 0.0 and p == _screen:
		p.play(from)


## The moods stopped at once (quitting).
func stop() -> void:
	for p in _screens:
		_kill_fade(p)
		p.stop()
		p.stream = null
	_screen = null
	mood = ""


# --- playlist -----------------------------------------------------------------------------------------------------

## The songs looked for again (both sections), the playlist made again from the settings.
func scan() -> void:
	songs = MusicList.scan("menu")
	race_songs = MusicList.scan("race")
	refresh()


## The sections' order again (OPTIONS moved a song), the playlist with it.
func reorder() -> void:
	scan()


## The playlist made again (OPTIONS changed): the songs ticked, in order or shuffled; the one playing kept. None:
## silence; a first one ticked while the main menu shows: it starts.
func refresh() -> void:
	# (the autoload by its path: Race, which reads this class, is compiled before the autoloads in the tests)
	var st := get_node("/root/Settings")
	var off: Array = st.get_value("music/menu_off")
	var playing: String = _key_playing
	_order.clear()
	for i in songs.size():
		if not off.has(songs[i]["key"]):
			_order.append(i)
	if st.get_value("music/menu_shuffle"):
		_order.shuffle()
	_at = -1
	for k in _order.size():
		if songs[_order[k]]["key"] == playing:
			_at = k
	if _order.is_empty():
		_asked += 1
		_list.stop()
		_list.stream = null
		_key_playing = ""
	elif playlist_active and _list.stream == null:
		step(1)


## The next (+1) or previous (-1) song of the playlist, played; its title ("" none).
func step(d: int) -> String:
	if _order.is_empty():
		_list.stop()
		return ""
	for n in _order.size():
		_at = posmod(_at + d, _order.size())
		var s: Dictionary = songs[_order[_at]]
		if _play(s):
			return s["title"]
	return ""


## A song at random of the playlist (not the one playing), played; its title ("" none).
func random_song() -> String:
	var others: Array[int] = []
	for k in _order.size():
		if k != _at:
			others.append(k)
	if others.is_empty():
		return ""
	_at = others.pick_random()
	var s: Dictionary = songs[_order[_at]]
	_play(s)
	return s["title"]


## The playlist's song playing: its title ("" none).
func playlist_title() -> String:
	return songs[_order[_at]]["title"] if _at >= 0 and _at < _order.size() and _list.stream != null else ""


## Song `s` asked for, read off the main thread (the game's: SongLoader; the player's: a worker), the one playing
## going on until then.
func _play(s: Dictionary) -> bool:
	_asked += 1
	if s["kind"] == "game":
		SongLoader.fetch(s["path"], _read_game.bind(s, _asked))
	else:
		_tasks.append(WorkerThreadPool.add_task(_read_file.bind(s, _asked)))
	return true


func _read_game(stream: AudioStream, s: Dictionary, ask: int) -> void:
	var st := looped(stream, false)
	_start(st, s, ask)


## (Worker) the player's file.
func _read_file(s: Dictionary, ask: int) -> void:
	_start.call_deferred(MusicList.read_file(s["path"]), s, ask)


## The song read: played, unless another was asked for since; one that could not be read: the next.
func _start(st: AudioStream, s: Dictionary, ask: int) -> void:
	if ask != _asked:
		return
	if st == null:
		_unread += 1
		if _unread < _order.size():
			step(1)
		return
	_unread = 0
	_key_playing = s["key"]
	_list.stream = st
	_list.play()
	_list.stream_paused = not playlist_active
	changed.emit(s["title"])


## Played (faded in) or paused (faded out); the first time, a song started.
func _fade_to(on: bool) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	if on:
		if _list.stream == null:
			_list.volume_db = -40.0
			step(1)
		_list.stream_paused = false
		_tween.tween_property(_list, "volume_db", VOLUME_DB, FADE)
	else:
		_tween.tween_property(_list, "volume_db", -40.0, FADE)
		_tween.tween_callback(func(): _list.stream_paused = true)


# --- the race's music ---------------------------------------------------------------------------------------------

## The race's player, lent to `to` (a RaceAudio: stopped, empty); a race made again (restart: its RaceAudio new
## before the old one is gone) takes it over.
var _race_owner: Object


func lend_race_player(to: Object) -> AudioStreamPlayer:
	_race_owner = to
	_race.stop()
	_race.stream = null
	_race.stream_paused = false
	return _race


## Given back by `from` at its end: stopped, emptied (unless lent to another since).
func return_race_player(from: Object) -> void:
	if _race_owner != from:
		return
	_race_owner = null
	_race.stop()
	_race.stream = null
	_race.stream_paused = false
