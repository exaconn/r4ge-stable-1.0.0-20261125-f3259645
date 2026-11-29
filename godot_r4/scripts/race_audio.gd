## Race sound: the engine notes (FUN_800504c4), the tyre squeal (FUN_80051410), the one-shot effects of
## FUN_8004f520 (wall / car hits, landings), the course actors' sounds (CourseActors: rotor and airplane loops,
## fly-bys, ambience zones) and the race music. Banks come from tools/godot_sound.py.
## The SPU's reverb as the race sets it: the tones with the reverb bit (bank.json `reverb`: the engines, most effects)
## play on AudioBuses.RACE_REVERB (voice_bus), its depth that of the player's segment (course.json `reverb_depth`,
## 0x800551fc table 2, FUN_800399d8 -> FUN_8004f168, every frame in the time attack, Grand Prix and Extra Trial).
## The side echo (FUN_80039a04 -> FUN_800515cc, played by FUN_80051680): along the walls the course's table marks
## (`side_echo`: bit 0 the left, bit 1 the right, 0 both), a looped voice of bank 0748 program 7 at note 60 on two
## voices panned left / right, louder the further out the car is past +-0x100 of its lateral position and the faster
## it goes (x speed / 0x1df1, 0x3f at most), shared between the sides by the car's angle to the road (its cosine).
## The SPU plays a VAB tone at 44.1 kHz x 2^((note + fine/128 - centre - shift/128) / 12); volumes are on the
## libsnd 0..127 scale and become linear gains here.
class_name RaceAudio
extends Node

const DIR := "res://data/sound/"

static var _banks := {}

var player_engine: EngineVoices
var rival_engines: Array[EngineVoices] = []
var skid: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
signal music_ended                  # a song not looped is over
var music: AudioStreamPlayer
var _music_tasks: Array[int] = []    # the workers reading the player's files
var _music_again := false
var _music_fading := false
## The music silent (the lounge with OPTIONS > Audio "Music on the main menu" off): played at no volume.
var music_muted := false:
	set(v):
		if v == music_muted:
			return   # (a fade in going on kept)
		music_muted = v
		if music:
			if _fade_in:
				_fade_in.kill()
			music.volume_db = _music_db()
## The next play_music fades in over this many seconds (the lounge's music, the main menu opened), then 0.
var music_fade_in := 0.0
var _music_ask := 0                  # the last play_music (a song read too late is dropped)
var _music_lender: MusicPlayer       # the music player lent by MusicPlayer (given back at the end), null: its own
var _fade_in: Tween
var _fade_out: Tween                 # fade_music's (killed by the next play_music: it would stop the new song)
var actor_loop: AudioStreamPlayer     # SPU voice 6 (FUN_80051be8)
var ambience: AudioStreamPlayer       # voices 8 / 9 (FUN_8005185c)
var _sfx_bank: Dictionary
var _ann_bank: Dictionary
## The player's car in the replay: heard further than the rivals (the TV cameras stand tens of metres away).
const REPLAY_UNIT := 15.0

var _replay_engine: EngineVoices    # the player's engine on its body, heard from the camera in the replay
var _replay_skid: AudioStreamPlayer3D
var _replay_sfx: Array = []
var announcer: Array[AudioStreamPlayer] = []   # voices 4 / 5
var _amb_bank: Dictionary
var _skid_on := 0
var _echo: Array[AudioStreamPlayer] = []      # the side echo's voices, left and right
var _reverb_depth := -2
var _course: Dictionary                       # course.json (its sound tables)
var _loop_key := -1
const MUSIC_DB := -8.0
## The side echo below the game's level (0x3f of 127 at most, no further factor in FUN_80051680): too loud and too
## much hiss on today's speakers (a port choice).
const ECHO_GAIN := 0.4
const PLAYER_ENGINE_VOL := 0x3a       # the player's engine (the game's 0x4b, a little too loud here)


## Bank n: {programs: {prog: [tone attrs]}, vags: {n: AudioStreamWAV (looped as on the SPU)}, engine: template}.
static func bank(n: int) -> Dictionary:
	if _banks.has(n):
		return _banks[n]
	var dir := DIR + "bank_%04d/" % n
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "bank.json"))
	var vags := {}
	for k: String in d["vags"]:
		var v: Dictionary = d["vags"][k]
		var s := (AssetPath.res(dir + v["file"]) as AudioStreamWAV).duplicate() as AudioStreamWAV
		if int(v["loop_end"]) > 0:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = int(v["loop_start"])
			s.loop_end = int(v["loop_end"])
		else:
			s.loop_mode = AudioStreamWAV.LOOP_DISABLED
		vags[int(k)] = s
	d["streams"] = vags
	_banks[n] = d
	return d


static func clear_cache() -> void:
	_banks.clear()


## Engine bank of a car entry (FUN_8004e6c8): the maker, + 4 for the 20th car of a maker.
static func engine_bank(entry: String) -> int:
	if entry == "0517":
		# the PAC-MAN car (car 0x27 of team 2, maker 0): bank 8 (FUN_8004e6c8)
		return 740
	if int(entry) >= 338 and int(entry) < 517 and (int(entry) - 18) % 20 == 19:
		# the time-attack presets (car 0x27 of teams 0 / 1): bank 0
		return 732
	# the street extras of teams 2 / 3 (car 0x27 too: bank 0 for FUN_8004e6c8, which never gets them, the game
	# offering no such car) are the UTOPIA, VULCANO, NIGHTMARE, ECUREUIL bodies: their models' bank, as the team
	# extras (car 0x13), below
	var k := (int(entry) - 18) % 320
	var maker := (k / 20) % 4
	var car := k % 20
	return 732 + maker + (4 if car == 19 else 0)


static func tone(b: Dictionary, prog: int, t := 0) -> Dictionary:
	var p: Array = b["programs"].get(str(prog), [])
	return p[mini(t, p.size() - 1)] if not p.is_empty() else {}


## Pitch scale of note + fine/128 keyed on a tone.
static func pitch_of(t: Dictionary, note: float) -> float:
	return pow(2.0, (note - float(t["center"]) - float(t["shift"]) / 128.0) / 12.0)


## The bus of a voice keyed on tone t: through the reverb when the tone has its bit.
static func voice_bus(t: Dictionary) -> StringName:
	return AudioBuses.bus(AudioBuses.RACE_REVERB if t.get("reverb", false) else AudioBuses.RACE)


## The value of a course table ([[from, to, value], ...], segments counted down) at segment `seg`, -1 outside it
## (0x800552ac).
static func seg_value(table: Array, seg: int) -> int:
	for e: Array in table:
		if seg <= int(e[0]) and seg >= int(e[1]):
			return int(e[2])
	return -1


static func gain_db(v127: float) -> float:
	return linear_to_db(clampf(v127 / 127.0, 0.0001, 4.0))


func setup(race: Race) -> void:
	player_engine = EngineVoices.new()
	player_engine.setup(bank(engine_bank(race.car_entry)), self, null)
	# replay: the player's car is heard from the TV camera, like the rivals (3D players on its body)
	var body: Node3D = race.view.parts.get("body")
	_replay_engine = EngineVoices.new()
	_replay_engine.setup(player_engine.b, self, body, REPLAY_UNIT)
	_replay_skid = AudioStreamPlayer3D.new()
	_replay_sfx = []
	for p3 in [_replay_skid] + range(6).map(func(_k): return AudioStreamPlayer3D.new()):
		p3.bus = AudioBuses.bus(AudioBuses.RACE)
		p3.unit_size = REPLAY_UNIT
		p3.max_distance = 240.0
		if body:
			body.add_child(p3)
		else:
			add_child(p3)
		if p3 != _replay_skid:
			_replay_sfx.append(p3)
	_sfx_bank = bank(748)
	_amb_bank = bank(746)
	skid = AudioStreamPlayer.new()
	skid.bus = AudioBuses.bus(AudioBuses.RACE)
	add_child(skid)
	actor_loop = AudioStreamPlayer.new()
	actor_loop.bus = AudioBuses.bus(AudioBuses.RACE)
	add_child(actor_loop)
	ambience = AudioStreamPlayer.new()
	ambience.bus = AudioBuses.bus(AudioBuses.RACE)
	add_child(ambience)
	_ann_bank = bank(race.announcer.bank)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = _announcer_bus(i)
		add_child(p)
		announcer.append(p)
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = AudioBuses.bus(AudioBuses.RACE)
		add_child(p)
		sfx_players.append(p)
	if race.ai:
		for k in race.ai.rivals.size():
			var ev := EngineVoices.new()
			ev.setup(bank(engine_bank(race.rival_models[k % race.rival_models.size()][1])), self,
					race.rival_views[k].parts.get("body"))
			rival_engines.append(ev)
	for side in [AudioBuses.RACE_LEFT, AudioBuses.RACE_RIGHT]:
		var p := AudioStreamPlayer.new()
		p.bus = AudioBuses.bus(side)
		add_child(p)
		_echo.append(p)
	_course = race.course_json
	# the race's music on MusicPlayer's Race player (main.tscn), lent for the race; the main menu's background race,
	# silent, and a race without Main (tests): a player of its own
	var mp := MusicPlayer.of(race) if not race.lounge else null
	if mp:
		music = mp.lend_race_player(self)
		_music_lender = mp
	else:
		music = AudioStreamPlayer.new()
		music.bus = AudioBuses.bus(AudioBuses.MUSIC)
		add_child(music)
	music.finished.connect(_music_finished)
	music.volume_db = MUSIC_DB


## The VS BATTLE's other players (FUN_80050384 for player 1): each one's engine, squeal and effects, heard as the
## first's (add_second_player: player 2, then 3, 4).
var _more_engines: Array[EngineVoices] = []
var _more_skids: Array[AudioStreamPlayer] = []
var _more_skid_on: Array[int] = []


func add_second_player(entry: String) -> void:
	var ev := EngineVoices.new()
	ev.setup(bank(engine_bank(entry)), self, null)
	_more_engines.append(ev)
	var sk := AudioStreamPlayer.new()
	sk.bus = AudioBuses.bus(AudioBuses.RACE)
	add_child(sk)
	_more_skids.append(sk)
	_more_skid_on.append(0)


## One 30 Hz frame of another player's sounds (after update): `i` 0 player 2, 1 player 3...
func update_second(c: CarPhysics, muted: bool, i := 0) -> void:
	var ev := _more_engines[i]
	var b: Dictionary = ev.b
	var x := mini((c.snd_rpm * 0x2800) / maxi(int(b["engine"]["rpm_normaliser"]), 1), 0x2800)
	ev.update(maxi(x, 0), c.snd_state, 0 if muted else 0x4b)
	# the squeal with its own state (_update_skid keeps the first player's in _skid_on)
	var keep := _skid_on
	_skid_on = _more_skid_on[i]
	_update_skid(c, _more_skids[i], _NoPlayer.new())
	_more_skid_on[i] = _skid_on
	_skid_on = keep
	for e in c.sfx:
		_play_sfx(int(e[0]), int(e[1]))
	c.sfx.clear()


## A stand-in "other player" for _update_skid (nothing to stop).
class _NoPlayer:
	var playing := false

	func stop() -> void:
		pass


## The music faded out over `seconds`, then stopped (the finish: the times board has none).
func fade_music(seconds: float) -> void:
	_music_ask += 1
	if not music.playing:
		return
	_music_fading = true
	if _fade_out:
		_fade_out.kill()
	_fade_out = music.create_tween()
	_fade_out.tween_property(music, "volume_db", -60.0, seconds)
	_fade_out.tween_callback(func():
		music.stop()
		music.volume_db = _music_db())


func _music_db() -> float:
	return -80.0 if music_muted else MUSIC_DB


## The song `file` (read on a worker thread: SongLoader, a player's file MusicList.read_file; the one playing goes
## on until then), from `from` seconds when given.
func play_music(file: String, loop := true, from := -1.0) -> void:
	_music_ask += 1
	_music_fading = false
	if _fade_in:
		_fade_in.kill()
	if _fade_out:
		_fade_out.kill()
	music.volume_db = _music_db()
	if file == "":
		music.stop()
		return
	if file.is_absolute_path():
		var ask := _music_ask
		_music_tasks.append(WorkerThreadPool.add_task(func():
			_music_read.call_deferred(MusicList.read_file(file), ask, loop, from, true)))
		return
	SongLoader.fetch(DIR + "music/" + file, _music_read.bind(_music_ask, loop, from))


func _exit_tree() -> void:
	for t in _music_tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_music_tasks.clear()
	if _music_lender:
		for tw in [_fade_in, _fade_out]:
			if tw:
				(tw as Tween).kill()
		if music.finished.is_connected(_music_finished):
			music.finished.disconnect(_music_finished)
		_music_lender.return_race_player(self)
		_music_lender = null


func _music_finished() -> void:
	if _music_again:
		music.play()
	elif not _music_fading:
		music_ended.emit()


## `fresh`: a stream of its own (a player's file, read for this play): taken as it is. A game song is SongLoader's,
## kept for the next plays: a copy, its loop flag set (an Ogg Vorbis copy shares its packets; an MP3's copied its
## whole file, 7.8 ms on the main thread at the GO).
func _music_read(stream: AudioStream, ask: int, loop: bool, from: float, fresh := false) -> void:
	if ask != _music_ask:
		return                       # (another song asked for since, or the music stopped)
	if stream == null:
		push_warning("RaceAudio: a song could not be read")
		return
	# (a 16-bit WAV, a game song read from the disc, XaMusic: not copied, 50 ms for its data; its loop is _music_again)
	var s := stream if fresh or stream is AudioStreamWAV else stream.duplicate() as AudioStream
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = loop
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = loop
	_music_again = loop and s is AudioStreamWAV   # (a WAV of the player's: no loop points of its own)
	music.stream = s
	if music_fade_in > 0.0:
		music.volume_db = -60.0
		_fade_in = music.create_tween()
		_fade_in.tween_property(music, "volume_db", _music_db(), music_fade_in)
		music_fade_in = 0.0
	music.play(maxf(from, 0.0))


## One 30 Hz frame. `mute_after`: the player's engine silent this many frames after the finish (the VS BATTLE: as its
## other players', update_second).
func update(race: Race, mute_after := 150) -> void:
	var c := race.car
	var replaying := race.replay != null and race.replay.playing
	var muted := race.state >= 4 and race.finish_frame >= 0 and race.frame - race.finish_frame > mute_after \
			and not replaying
	# the player's engine: rpm through the bank's normaliser (FUN_80050384 / FUN_800504c4)
	var b: Dictionary = player_engine.b
	var x := mini((c.snd_rpm * 0x2800) / maxi(int(b["engine"]["rpm_normaliser"]), 1), 0x2800)
	player_engine.update(maxi(x, 0), c.snd_state, 0 if muted or replaying else PLAYER_ENGINE_VOL)
	_replay_engine.update(maxi(x, 0), c.snd_state, 0x4b if replaying else 0)
	var cams := race._cameras()
	for k in rival_engines.size():
		var r: RivalCar = race.ai.rivals[k]
		var ev := rival_engines[k]
		if ev.out_of_reach(cams):
			continue
		ev.update(clampi(r.engine_rpm, 0, 0x2800), r.throttle_on, 0x4b)
	# the replay's skid player (3D, at the car) or the race's
	var cur: Node = skid
	var other: Node = _replay_skid
	if replaying:
		cur = _replay_skid
		other = skid
	_update_skid(c, cur, other)
	for e in c.sfx:
		_play_sfx(int(e[0]), int(e[1]), _replay_sfx if replaying else sfx_players)
	c.sfx.clear()
	if race.actors:
		_update_actors(race.actors, muted)
	_update_announcer(race.announcer)
	# FUN_800399d8: the reverb depth of the player's segment (below 0 outside the table's ranges: none)
	var depth := seg_value(_course.get("reverb_depth", []), c.seg)
	if depth != _reverb_depth:
		_reverb_depth = depth
		AudioBuses.set_reverb_depth(depth)
	_update_echo(race, c, muted or replaying or race.state < 2)


## FUN_80039a04 / FUN_80051680: the side echo of the player's car (see the class notes).
func _update_echo(race: Race, c: CarPhysics, off: bool) -> void:
	var lr := Vector2i.ZERO
	var walls := seg_value(_course.get("side_echo", []), c.seg)
	if not off and walls >= 0:
		if walls == 0:
			walls = 3
		var e := c.lat_norm
		e = mini(e + 0x100, 0) if e < 0 else maxi(e - 0x100, 0)
		if e != 0:
			e = clampi(e * c.speed / 0x1df1, -0x3f, 0x3f)
			var a := (c.yaw - 0x800 + race.path.heading(c.seg)) & 0xfff
			var cs := int(round(cos(a / 4096.0 * TAU) * 4096.0))
			if e < 0 and walls & 1:
				lr = Vector2i(-(e + (e * cs >> 12)), -(e + (-e * cs >> 12)))
			elif e > 0 and walls & 2:
				lr = Vector2i(e + (-e * cs >> 12), e + (e * cs >> 12))
		# FUN_800515cc: under 2, nothing
		lr = Vector2i(lr.x if lr.x >= 2 else 0, lr.y if lr.y >= 2 else 0)
	var t := tone(_sfx_bank, 7)
	for i in 2:
		var p := _echo[i]
		var v := lr.x if i == 0 else lr.y
		if v <= 0 or t.is_empty():
			if p.playing:
				p.stop()
			continue
		if not p.playing:
			p.stream = _sfx_bank["streams"][int(t["vag"])]
			p.pitch_scale = pitch_of(t, 60.0)
			p.play()
		p.volume_db = gain_db(v * float(t["vol"]) / 127.0 * ECHO_GAIN)


## FUN_8004f720: the next word when the last one has ended, keyed at note 60 on voices 4 / 5: the word's program,
## tone 0 panned left and tone 1 panned right (slightly detuned), at volume 0x50.
func _update_announcer(a: Announcer) -> void:
	var w := a.next_word(announcer[0].playing)
	if w <= 0:
		return
	for i in 2:
		var t := tone(_ann_bank, w, i)
		if t.is_empty():
			continue
		var p: AudioStreamPlayer = announcer[i]
		p.stream = _ann_bank["streams"][int(t["vag"])]
		p.pitch_scale = pitch_of(t, 60.0)
		p.volume_db = gain_db(0x50 * float(t["vol"]) / 127.0)
		p.play()


## A bus panned like a tone of the announcer (left / right of its stereo pair), created once.
static func _announcer_bus(i: int) -> StringName:
	var nm := StringName("announcer_%s" % ["l", "r"][i])
	if AudioServer.get_bus_index(nm) < 0:
		var race := AudioBuses.bus(AudioBuses.RACE)   # made first: a bus mixes only into one before it
		AudioServer.add_bus()
		var k := AudioServer.bus_count - 1
		AudioServer.set_bus_name(k, nm)
		var pan := AudioEffectPanner.new()
		pan.pan = -0.6 if i == 0 else 0.6
		AudioServer.add_bus_effect(k, pan)
		AudioServer.set_bus_send(k, race)   # under the race's volume
	return nm


## The course actors' voices: the looped voice keyed at note pitch >> 7 + fine (program of VAB slot 1, tone 0,
## centre pan 11584 / 0x3f01), the ambience (slot 0 program 5, its two tones panned hard left / right, played here
## as one voice at the mean of the two volumes) and the one-shots.
func _update_actors(a: CourseActors, muted: bool) -> void:
	var t := tone(_sfx_bank, a.loop_prog)
	if a.loop_vol <= 0 or t.is_empty() or muted:
		if actor_loop.playing:
			actor_loop.stop()
	else:
		if not actor_loop.playing or _loop_key != a.loop_key:
			actor_loop.stream = _sfx_bank["streams"][int(t["vag"])]
			actor_loop.bus = voice_bus(t)
			actor_loop.play()
			_loop_key = a.loop_key
		actor_loop.pitch_scale = pitch_of(t, (a.loop_pitch >> 7) + (a.loop_pitch & 0x7f) / 128.0)
		actor_loop.volume_db = gain_db(a.loop_vol * 0.72 * float(t["vol"]) / 127.0)
	var ta := tone(_amb_bank, 5)
	var av := (a.ambient.x + a.ambient.y) / 2.0
	if av <= 0.0 or ta.is_empty() or muted:
		if ambience.playing:
			ambience.stop()
	else:
		if not ambience.playing:
			ambience.stream = _amb_bank["streams"][int(ta["vag"])]
			ambience.pitch_scale = pitch_of(ta, 60.0)
			ambience.play()
		ambience.volume_db = gain_db(av * float(ta["vol"]) / 127.0)
	for e in a.sfx:
		_play_sfx(int(e[0]), int(e[1]))
	a.sfx.clear()


## FUN_80051410: the squeal (bank 0748 prog 0, table 0x8001111c: volume x 110 / 128) keyed at the pitch the
## handling asked for (note = pitch >> 7, fine = pitch & 0x7f).
func _update_skid(c: CarPhysics, p: Node, other: Object) -> void:
	if other.playing:
		other.stop()
		_skid_on = 0
	var t := tone(_sfx_bank, 0)
	if c.skid_on == 0 or t.is_empty() or c.skid_vol <= 0:
		if p.playing:
			p.stop()
		_skid_on = 0
		return
	if _skid_on == 0:
		p.stream = _sfx_bank["streams"][int(t["vag"])]
		p.bus = voice_bus(t)
		p.play()
		_skid_on = 1
	p.pitch_scale = pitch_of(t, (c.skid_pitch >> 7) + (c.skid_pitch & 0x7f) / 128.0)
	p.volume_db = gain_db(c.skid_vol * 110.0 / 128.0 * 0.72)


## FUN_8004f20c for ids 0x1e-0x3b (bank 0748, prog = id - 0x1e) keyed at note 60.
func _play_sfx(id: int, vol: int, players: Array = sfx_players) -> void:
	var t := tone(_sfx_bank, id - 0x1e)
	if t.is_empty():
		return
	for p in players:
		if not p.playing:
			p.stream = _sfx_bank["streams"][int(t["vag"])]
			p.bus = voice_bus(t)
			p.pitch_scale = pitch_of(t, 60.0)
			p.volume_db = gain_db(vol * 0.72)
			p.play()
			return


## The voices of one engine (FUN_800504c4): 4 voices per sound state, each a looped tone whose pitch and volume
## follow two 9-point curves of the rpm x (0..0x2800). Pitch: note = 60 - pbmin + curve * (pbmin + pbmax) / 128
## (the tone's pitch-bend range). A rival's voices are 3D players on its body (distance, doppler).
class EngineVoices:
	const REACH_MARGIN := 10.0       # metres (out_of_reach)
	var b: Dictionary
	var players: Array = []
	var state := -1
	var tones: Array = []
	## per voice of the state, read each tick: the curves as integers and the tone's numbers (the bank's
	## dictionaries hold JSON floats): [pitch_x, pitch_y, vol_x, vol_y, PackedInt32Array([pbmin, pbmax])]
	var _cv: Array = []
	var _far := false                # out_of_reach

	func setup(bnk: Dictionary, root: Node, body: Node3D, unit := 6.0) -> void:
		b = bnk
		for v in 4:
			var p: Node
			if body:
				var p3 := AudioStreamPlayer3D.new()
				p3.bus = AudioBuses.bus(AudioBuses.RACE)
				p3.unit_size = unit
				p3.max_distance = 20.0 * unit
				p3.max_db = 0.0   # no louder than the player's own when the camera is next to it (the replay)
				p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
				body.add_child(p3)
				p = p3
			else:
				p = AudioStreamPlayer.new()
				(p as AudioStreamPlayer).bus = AudioBuses.bus(AudioBuses.RACE)
				root.add_child(p)
			players.append(p)

	## A rival's voices past every camera's reach (their max_distance, silent anyway; REACH_MARGIN more to stop them,
	## and back before they can be heard): stopped, not updated, played again by the next update. Not in the game.
	func out_of_reach(cams: Array) -> bool:
		var p3 := players[0] as AudioStreamPlayer3D
		if p3 == null:
			return false
		var reach := p3.max_distance + (REACH_MARGIN if not _far else REACH_MARGIN * 0.5)
		var far := true
		for cam: Camera3D in cams:
			if cam.global_position.distance_squared_to(p3.global_position) < reach * reach:
				far = false
				break
		if far and not _far:
			for p in players:
				p.stop()
			state = -1
		_far = far
		return far

	static func _curve(xs: PackedInt32Array, ys: PackedInt32Array, x: int) -> int:
		# FUN_80050a4c
		var i := 1
		while i < 9 and x >= xs[i]:
			i += 1
		i = mini(i, 8)
		var x0 := xs[i - 1]
		var x1 := xs[i]
		if x1 == x0:
			return ys[i]
		return ((ys[i] - ys[i - 1]) * (x - x0)) / (x1 - x0) + ys[i - 1]

	static func _ints(a: Array) -> PackedInt32Array:
		var r := PackedInt32Array()
		for v in a:
			r.append(int(v))
		return r

	func update(x: int, st: int, level: int) -> void:
		var eng: Dictionary = b["engine"]
		st = clampi(st, 0, 1)
		if st != state:
			state = st
			tones.clear()
			_cv.clear()
			for v in 4:
				var t := RaceAudio.tone(b, int(eng["programs"][st][v]))
				tones.append(t)
				var cv: Dictionary = eng["states"][st][v]
				_cv.append([] if t.is_empty() else [_ints(cv["pitch_x"]), _ints(cv["pitch_y"]), _ints(cv["vol_x"]),
						_ints(cv["vol_y"]), PackedInt32Array([int(t["pbmin"]), int(t["pbmax"])])])
				var p = players[v]
				if t.is_empty():
					p.stop()
					continue
				p.stream = b["streams"][int(t["vag"])]
				p.bus = RaceAudio.voice_bus(t)
				p.play()
		var vf := float(eng["volume_factor"]) / 128.0
		for v in 4:
			var t: Dictionary = tones[v]
			if t.is_empty():
				continue
			var cv: Array = _cv[v]
			var pc := _curve(cv[0], cv[1], x)
			var vc := _curve(cv[2], cv[3], x)
			var pbmin: int = cv[4][0]
			var pb := R4.tsr((pbmin + cv[4][1]) * 0x80 * pc, 7)
			var note := 60 - pbmin + (pb >> 7) + (pb & 0x7f) / 128.0
			var p = players[v]
			p.pitch_scale = clampf(RaceAudio.pitch_of(t, note), 0.05, 8.0)
			# volume chain of FUN_800504c4 (curve x level >> 7, centre pan 0.72, x 0x4b x 0x80 >> 14, factor)
			var vol := (vc * level >> 7) * 0.72 * (0x4b * 0x80) / 16384.0 * vf * float(t["vol"]) / 127.0
			p.volume_db = RaceAudio.gain_db(vol * 2.0)
