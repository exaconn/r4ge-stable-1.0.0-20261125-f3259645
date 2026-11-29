## The main menu's song mark (not in the game): a small graphic equaliser, three bars (bass, middle, treble) moved by
## the Music bus (an AudioEffectSpectrumAnalyzer added on it the first time), at the left of the keys bar before
## the song's title (HomeMenu). Still bars while nothing plays.
class_name MusicEq
extends Control

const BANDS := [[30.0, 250.0], [250.0, 2000.0], [2000.0, 12000.0]]   # Hz
const FLOOR_DB := -62.0         # a band at or under this: its bar at its least
const TOP_DB := -12.0           # ... at or over this: its bar full
const BAR := 4.0                # px wide
const GAP := 2.0
const WIDTH := 3 * BAR + 2 * GAP
const LEAST := 0.12             # a bar's least height (of the whole)
const RISE := 30.0              # per second, towards a louder level
const FALL := 6.0               # ... towards a quieter one

static var _fx := -1             # the analyser's place on the Music bus (its instance asked for each frame: one held
                                 # in a static outlived the audio server at exit)


## The analyser of the Music bus (added once).
static func analyzer() -> AudioEffectSpectrumAnalyzerInstance:
	var bus := AudioServer.get_bus_index(AudioBuses.bus(AudioBuses.MUSIC))
	if _fx < 0 or _fx >= AudioServer.get_bus_effect_count(bus) \
			or not AudioServer.get_bus_effect(bus, _fx) is AudioEffectSpectrumAnalyzer:
		_fx = -1
		for i in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus, i) is AudioEffectSpectrumAnalyzer:
				_fx = i
		if _fx < 0:
			var fx := AudioEffectSpectrumAnalyzer.new()
			fx.buffer_length = 0.1
			fx.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_1024
			AudioServer.add_bus_effect(bus, fx)
			_fx = AudioServer.get_bus_effect_count(bus) - 1
	return AudioServer.get_bus_effect_instance(bus, _fx) as AudioEffectSpectrumAnalyzerInstance


static var _count := 0          # the equalisers in the tree: the last one gone takes the analyser off the bus (left
                                 # on, the audio server's exit freed it twice)
var _level := [0.0, 0.0, 0.0]


func _enter_tree() -> void:
	_count += 1


func _exit_tree() -> void:
	_count -= 1
	if _count <= 0 and _fx >= 0:
		var bus := AudioServer.get_bus_index(AudioBuses.bus(AudioBuses.MUSIC))
		if _fx < AudioServer.get_bus_effect_count(bus) and AudioServer.get_bus_effect(bus, _fx) is AudioEffectSpectrumAnalyzer:
			AudioServer.remove_bus_effect(bus, _fx)
		_fx = -1


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, 16)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var an := analyzer()
	for b in 3:
		var want := 0.0
		if an:
			var m: Vector2 = an.get_magnitude_for_frequency_range(BANDS[b][0], BANDS[b][1],
					AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_MAX)
			var db := linear_to_db(maxf(m.x, m.y))
			want = clampf((db - FLOOR_DB) / (TOP_DB - FLOOR_DB), 0.0, 1.0)
		var k: float = RISE if want > _level[b] else FALL
		_level[b] = lerpf(_level[b], want, minf(1.0, k * delta))
	queue_redraw()


func _draw() -> void:
	var c := GlowLayer.CREAM
	for b in 3:
		var h := size.y * (LEAST + (1.0 - LEAST) * float(_level[b]))
		draw_rect(Rect2(b * (BAR + GAP), size.y - h, BAR, h), c)
