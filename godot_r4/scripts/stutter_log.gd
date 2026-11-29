## Stutter log (not in the game, a diagnosis): during a race, every frame whose interval is over SPIKE_MS and
## SPIKE_X times the running median is noted with what went on in it: the race's moment (frame, state, lap, segment,
## speed), the physics ticks run in it, the time in the scripts (process_frame to the drawing) and in the drawing
## (frame_pre_draw to frame_post_draw), the pad's vibration sent (PadRumble.sent: Input.start / stop_joy_vibration,
## the driver's force feedback upload), the wheel's lines (WheelInput.lines), a song begun, the objects and texture
## memory added. Written at the race's end to user://stutters.txt (the last races kept, MAX_RACES), with the race's
## summary (frames, average, 99th / 99.9th percentiles, worst). Race makes one (not the main menu's background race).
class_name StutterLog
extends Node

const FILE := "user://stutters.txt"
const SPIKE_MS := 8.0
const SPIKE_X := 2.5
const MAX_LINES := 400             # spikes noted per race at most
const MAX_RACES := 10

var _race: Race
var _t_pf := 0
var _t_pf_prev := 0
var _t_pre := 0
var _t_post := 0
var _phys := 0
var _hist: PackedFloat32Array = []
var _all: PackedFloat32Array = []
var _lines: PackedStringArray = []
var _pending := ""                   # the last frame's spike, noted on the next frame (the race's last frame, its way
                                     # out to the menus, not counted)
var _t0 := 0
var _rumble0 := 0
var _wheel0 := 0
var _song: Variant = null
var _song_new := false
var _tex0 := 0.0
var _obj0 := 0.0


func _init(race: Race) -> void:
	_race = race
	name = "StutterLog"
	process_priority = 1000              # (after the race's own _process)


func _ready() -> void:
	get_tree().process_frame.connect(_on_process_frame)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_t0 = Time.get_ticks_usec()


func _exit_tree() -> void:
	get_tree().process_frame.disconnect(_on_process_frame)
	RenderingServer.frame_pre_draw.disconnect(_on_pre_draw)
	RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	_write()


func _on_process_frame() -> void:
	_t_pf_prev = _t_pf
	_t_pf = Time.get_ticks_usec()


func _on_pre_draw() -> void:
	_t_pre = Time.get_ticks_usec()


func _on_post_draw() -> void:
	_t_post = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	var r := _race
	if r == null or _t_pf_prev == 0:
		return
	if _pending != "":
		_lines.append(_pending)
		_pending = ""
	var dt := (_t_pf - _t_pf_prev) / 1000.0
	var pf := Engine.get_physics_frames()
	var ticks := pf - _phys
	_phys = pf
	var rumble := PadRumble.sent - _rumble0
	_rumble0 = PadRumble.sent
	var wheel := WheelInput.lines - _wheel0
	_wheel0 = WheelInput.lines
	if r.audio and r.audio.music and r.audio.music.stream != _song:
		_song = r.audio.music.stream
		_song_new = true
	var tex := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var obj := Performance.get_monitor(Performance.OBJECT_COUNT)
	if r.state < 1 or r.paused:
		_tex0 = tex
		_obj0 = obj
		return
	_all.append(dt)
	_hist.append(dt)
	if _hist.size() > 120:
		_hist.remove_at(0)
	var s := _hist.duplicate()
	s.sort()
	var med: float = s[s.size() / 2]
	if dt > SPIKE_MS and dt > SPIKE_X * med and _lines.size() < MAX_LINES:
		_pending = (("%7.2f s  %6.1f ms (median %.2f)  frame %d state %d lap %d seg %d %d km/h  ticks %d  scripts %.2f "
				+ "drawing %.2f ms  vibration sent %d  wheel lines %d%s  objects %+d  textures %+.1f MB") % [
				(Time.get_ticks_usec() - _t0) / 1e6, dt, med, r.frame, r.state, r.lap, r.car.seg, r.car.kmh(), ticks,
				(_t_pre - _t_pf_prev) / 1000.0, (_t_post - _t_pre) / 1000.0, rumble, wheel,
				"  SONG BEGUN" if _song_new else "", int(obj - _obj0), (tex - _tex0) / 1048576.0])
	_song_new = false
	_tex0 = tex
	_obj0 = obj


## The race's summary and its spikes, put first in the file (the older races after, MAX_RACES kept).
func _write() -> void:
	if _all.size() > 1:
		_all.remove_at(_all.size() - 1)        # (the race's last frame, as _pending)
	if _all.is_empty():
		return
	var a := _all.duplicate()
	a.sort()
	var avg := 0.0
	for x in a:
		avg += x
	avg /= a.size()
	var head := "=== %s  course %d  %s  frames %d  average %.2f ms (%.0f fps)  99%% %.2f  99.9%% %.2f  worst %.2f ms  spikes %d" % [
			Time.get_datetime_string_from_system(), _race.course_id, Race.COURSE_NAMES[clampi(_race.course_index(), 0, 7)],
			a.size(), avg, 1000.0 / avg, a[int(a.size() * 0.99)], a[int(a.size() * 0.999)], a[-1], _lines.size()]
	var old := FileAccess.get_file_as_string(FILE) if FileAccess.file_exists(FILE) else ""
	var races := old.split("\n=== ", false)
	var keep := "\n=== ".join(races.slice(0, MAX_RACES - 1))
	if keep != "" and not keep.begins_with("=== "):
		keep = "=== " + keep
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(head + "\n" + "\n".join(_lines) + ("\n" if not _lines.is_empty() else "") + "\n" + keep)
	f.close()
	print("StutterLog: %d spikes (worst %.1f ms), %s" % [_lines.size(), a[-1], ProjectSettings.globalize_path(FILE)])
