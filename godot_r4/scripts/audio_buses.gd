## The three volumes of OPTIONS > Audio as audio buses, all into Master: Race (the engines, skids, announcer, the
## course's sounds), Music (the menus' and the race's music, the movies, the rules' narration), UI (the menus' sounds,
## the title's voice). Each player is put on its bus where it is made (bus()).
## Under Race: RaceReverb, the race voices whose VAB tone has the reverb bit (mode 4: the engines, most effects), through
## the SPU's reverb as the race sets it (FUN_8004f110: SsUtSetReverbType 2, studio A: a short small room; its depth
## FUN_8004f168, set_reverb_depth); RaceLeft / RaceRight, the side echo's two voices panned hard left / right into
## RaceReverb (its tone has the bit).
class_name AudioBuses
extends RefCounted

const RACE := &"Race"
const MUSIC := &"Music"
const UI := &"UI"
const RACE_REVERB := &"RaceReverb"
const RACE_LEFT := &"RaceLeft"
const RACE_RIGHT := &"RaceRight"
## Studio A as an AudioEffectReverb: a short small room; the wet level at depth 127 (the SPU's full reverb volume).
const REVERB_WET := 0.5

static var volumes := {RACE: 1.0, MUSIC: 1.0, UI: 1.0}   # 0..1, linear
## Each bus lower than its slider says, 100 % included (too loud on today's speakers, the race above all).
const TRIM_DB := {RACE: -12.0, MUSIC: -4.0, UI: -4.0}


## The bus `name`, made the first time, after the bus it sends to (the AudioServer mixes a bus only into one before
## it: sent to one after it, the side echo's left voice went straight to Master, at full volume whatever the Race
## volume, and without the limiter).
static func bus(name: StringName) -> StringName:
	if AudioServer.get_bus_index(name) < 0:
		match name:
			RACE_REVERB:
				bus(RACE)
			RACE_LEFT, RACE_RIGHT:
				bus(RACE_REVERB)
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, name)
		match name:
			RACE_REVERB:
				AudioServer.set_bus_send(i, bus(RACE))
				var rv := AudioEffectReverb.new()
				rv.room_size = 0.3
				rv.damping = 0.6
				rv.spread = 0.8
				rv.hipass = 0.1
				rv.predelay_msec = 20.0
				rv.predelay_feedback = 0.2
				rv.dry = 1.0
				rv.wet = 0.0
				AudioServer.add_bus_effect(i, rv)
			RACE_LEFT, RACE_RIGHT:
				AudioServer.set_bus_send(i, bus(RACE_REVERB))
				var pan := AudioEffectPanner.new()
				pan.pan = -1.0 if name == RACE_LEFT else 1.0
				AudioServer.add_bus_effect(i, pan)
			_:
				AudioServer.set_bus_send(i, &"Master")
				if name == RACE:
					# the race's voices summed (engines heard close by the replay's TV cameras, the reverb) kept
					# from clipping
					var lim := AudioEffectHardLimiter.new()
					lim.ceiling_db = -1.0
					lim.pre_gain_db = 0.0
					AudioServer.add_bus_effect(i, lim)
				_apply(name)
	return name


## The race's reverb depth (FUN_8004f168, SsUtSetReverbDepth: 0..127; below 0, none).
static func set_reverb_depth(depth: int) -> void:
	var i := AudioServer.get_bus_index(bus(RACE_REVERB))
	var rv := AudioServer.get_bus_effect(i, 0) as AudioEffectReverb
	rv.wet = REVERB_WET * clampf(depth / 127.0, 0.0, 1.0)


static func set_volume(name: StringName, v: float) -> void:
	volumes[name] = clampf(v, 0.0, 1.0)
	bus(name)
	_apply(name)


static func _apply(name: StringName) -> void:
	var i := AudioServer.get_bus_index(name)
	var v: float = volumes.get(name, 1.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)) + float(TRIM_DB.get(name, 0.0)))
	AudioServer.set_bus_mute(i, v <= 0.001)
