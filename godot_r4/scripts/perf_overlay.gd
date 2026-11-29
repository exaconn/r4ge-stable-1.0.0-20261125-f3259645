## The performance overlay (F11 at any time, not in the game), over everything: the frame (fps, its average and worst
## times, GPU time, the frame-time graph), the engine's work (process and physics: Godot gives only their worst of the
## last second, and process holds the draw and its wait for the GPU, so neither is a share of the frame; draw calls,
## objects, memory), the LINK BATTLE's lockstep (NetRace.perf_line), each
## viewport's render time on the CPU and the GPU (the window's, the lounge's, the reflections', the mirror's, the
## glows'...), and the Godot processes of the machine (this game, the editor) with their CPU, GPU and memory, read
## in a thread every SAMPLE_S:
## - Linux: /proc/PID/stat (CPU), status (memory) and fdinfo (drm-engine-*: the GPU time of the drivers that give it);
## - Windows: PowerShell, the Process and GPUEngine performance counters;
## - macOS: ps (no GPU).
## An autoload (PerfOverlay).
extends CanvasLayer

const SAMPLE_S := 2.0
const GRAPH := 120                   # frames in the graph
const TICK_MS := 1000.0 / 30.0       # a frame longer than this: a physics tick late
const W := 560.0
const INK := Color(0.92, 0.94, 0.96)
const DIM := Color(0.62, 0.66, 0.7)
const WARN := Color(1.0, 0.74, 0.0)

var _panel: Control
var _text: RichTextLabel
var _graph := PackedFloat32Array()
var _worst := 0.0                    # the worst frame of the last whole second (ms)
var _worst_now := 0.0
var _worst_t := 0.0
var _measured := {}                  # viewport RID -> true (render times measured)
var _wait := 0.0
var _sample_wait := 0.0
var _procs: Array = []               # [pid, name, cpu %, gpu % (-1: unknown), memory MB]
var _thread: Thread
var _last := {}                      # Linux: pid -> [cpu ticks, gpu ns, time us]


func _init() -> void:
	layer = 128
	visible = false
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(12, 12)
	_panel.size = Vector2(W, 600)
	_panel.draw.connect(_draw_panel)
	add_child(_panel)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.position = Vector2(12, 74)
	_text.size = Vector2(W - 24, 10)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Menlo", "monospace"])
	_text.add_theme_font_override("normal_font", mono)
	_text.add_theme_font_size_override("normal_font_size", 12)
	_text.add_theme_color_override("default_color", INK)
	_panel.add_child(_text)


## Debug mode only (Settings.debug), as the other F keys.
func _debug() -> bool:
	var st := get_node_or_null("/root/Settings")
	return st != null and st.debug


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F11 and _debug():
		visible = not visible
		_wait = 0.0
		_sample_wait = 0.0
		if not visible:
			_measure(false)
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()


func _process(delta: float) -> void:
	if not visible:
		return
	_graph.append(delta * 1000.0)
	if _graph.size() > GRAPH:
		_graph = _graph.slice(_graph.size() - GRAPH)
	_worst_now = maxf(_worst_now, delta * 1000.0)
	_worst_t += delta
	if _worst_t >= 1.0:
		_worst_t = 0.0
		_worst = _worst_now
		_worst_now = 0.0
	_panel.queue_redraw()
	if _thread and _thread.is_started() and not _thread.is_alive():
		_procs = _thread.wait_to_finish()
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.25
	_measure(true)
	_sample_wait -= 0.25
	if _sample_wait <= 0.0 and not (_thread and _thread.is_started()):
		_sample_wait = SAMPLE_S
		_thread = Thread.new()
		_thread.start(_sample)
	_text.text = _report()
	_panel.size.y = _text.position.y + _text.get_content_height() + 12


## Every viewport's render times measured (on while shown).
func _measure(on: bool) -> void:
	var vps: Array = [get_tree().root]
	vps.append_array(get_tree().root.find_children("*", "SubViewport", true, false))
	for vp: Viewport in vps:
		var rid := vp.get_viewport_rid()
		if on and not _measured.has(rid):
			RenderingServer.viewport_set_measure_render_time(rid, true)
			_measured[rid] = true
		elif not on and _measured.has(rid):
			RenderingServer.viewport_set_measure_render_time(rid, false)
	if not on:
		_measured.clear()


func _report() -> String:
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var frame_ms := 1000.0 / maxf(fps, 1.0)
	var rows: Array = []
	var cpu_r := 0.0
	var gpu_r := 0.0
	var vps: Array = [get_tree().root]
	vps.append_array(get_tree().root.find_children("*", "SubViewport", true, false))
	for vp: Viewport in vps:
		var rid := vp.get_viewport_rid()
		var c := RenderingServer.viewport_get_measured_render_time_cpu(rid)
		var g := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu_r += c
		gpu_r += g
		if vp is SubViewport and (vp as SubViewport).render_target_update_mode == SubViewport.UPDATE_DISABLED:
			continue
		var label := "window" if vp == get_tree().root else _vp_name(vp)
		var same: Array = rows.filter(func(r): return r[2] == label and r[3] == vp.size)
		if same.is_empty():
			rows.append([g, c, label, vp.size, 1])
		else:
			same[0][0] += g
			same[0][1] += c
			same[0][4] += 1
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var s := "[color=#%s]%s   %s[/color]\n" % [DIM.to_html(false), OS.get_processor_name().strip_edges(),
			RenderingServer.get_video_adapter_name()]
	s += "FPS [b]%d[/b]  frame %.2f ms, [color=#%s]worst %.1f[/color]  (max fps %s, vsync %s)\n" % [fps, frame_ms,
			(WARN if _worst > TICK_MS else INK).to_html(false), _worst,
			str(Engine.max_fps) if Engine.max_fps > 0 else "-",
			"on" if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED else "off"]
	s += "CPU render %.2f ms  [color=#%s]worst of the second: process+draw %.2f, physics %.2f[/color]\n" % [cpu_r,
			DIM.to_html(false), proc_ms, phys_ms]
	s += "GPU %5.2f ms  %s\n" % [gpu_r, _pct(gpu_r / frame_ms)]
	s += "draw calls %d  objects %d  primitives %dk\n" % [
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000]
	s += "memory %d MB  video %d MB  nodes %d  objects %d\n" % [
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)]
	if NetRace.current:
		s += NetRace.current.perf_line() + "\n"
	s += "\n[color=#%s]VIEWPORTS              GPU ms  CPU ms  size[/color]\n" % DIM.to_html(false)
	for r in rows:
		var label := String(r[2]) if r[4] == 1 else "%s x%d" % [r[2], r[4]]
		s += "%-22s %6.2f  %6.2f  %dx%d\n" % [label.left(22), r[0], r[1], r[3].x, r[3].y]
	s += "\n[color=#%s]GODOT PROCESSES                    PID     CPU    GPU    MEM[/color]\n" % DIM.to_html(false)
	if _procs.is_empty():
		s += "(reading...)\n"
	for p in _procs:
		var me := int(p[0]) == OS.get_process_id()
		var pname := "this game" if me else String(p[1])
		s += "%s%-30s %7d %6.1f%% %6s %5d MB%s\n" % ["[color=#%s]" % WARN.to_html(false) if me else "", pname.left(30),
				p[0], p[2], "-" if p[3] < 0 else "%.1f%%" % p[3], p[4], "[/color]" if me else ""]
	return s


## A viewport's name: the class (or name) of the nearest node above it that has one, and its own name if set.
static func _vp_name(vp: Viewport) -> String:
	var n: Node = vp.get_parent()
	var who := "?"
	while n:
		var sc: Script = n.get_script()
		var cls := sc.get_global_name() if sc else &""
		if cls != &"":
			who = String(cls)
			break
		if not String(n.name).begins_with("@"):
			who = String(n.name)
			break
		n = n.get_parent()
	return who if String(vp.name).begins_with("@") else "%s.%s" % [who, vp.name]


func _pct(k: float) -> String:
	var col := WARN if k > 0.9 else DIM
	return "[color=#%s]%d%% of the frame time[/color]" % [col.to_html(false), roundi(k * 100.0)]


func _draw_panel() -> void:
	_panel.draw_rect(Rect2(Vector2.ZERO, _panel.size), Color(0.02, 0.02, 0.03, 0.9))
	_panel.draw_rect(Rect2(Vector2.ZERO, Vector2(_panel.size.x, 2)), WARN)
	# the frame times, 0 to 50 ms (the lines at 16.7 and 33.3)
	var box := Rect2(12, 10, W - 24, 56)
	_panel.draw_rect(box, Color(1, 1, 1, 0.05))
	for ms: float in [16.67, 33.33]:
		var y := box.end.y - box.size.y * ms / 50.0
		_panel.draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color(1, 1, 1, 0.15), 1.0)
	if _graph.size() < 2:
		return
	var pts := PackedVector2Array()
	for i in _graph.size():
		pts.append(Vector2(box.position.x + box.size.x * i / (GRAPH - 1),
				box.end.y - box.size.y * minf(_graph[i] / 50.0, 1.0)))
	_panel.draw_polyline(pts, WARN, 1.5, true)


## The Godot processes (in the thread): [pid, name, cpu %, gpu %, memory MB] each.
func _sample() -> Array:
	match OS.get_name():
		"Windows":
			return _sample_windows()
		"Linux", "FreeBSD":
			return _sample_linux()
		_:
			return _sample_ps()


func _sample_linux() -> Array:
	var out: Array = []
	var cores := float(OS.get_processor_count())
	var now := Time.get_ticks_usec()
	var seen := {}
	for d in DirAccess.get_directories_at("/proc"):
		if not d.is_valid_int():
			continue
		var comm := _read("/proc/%s/comm" % d).strip_edges()
		if comm.to_lower().find("godot") < 0:
			continue
		var pid := int(d)
		var stat := _read("/proc/%s/stat" % d)
		var f := stat.substr(stat.rfind(")") + 2).split(" ")
		if f.size() < 13:
			continue
		var ticks := int(f[11]) + int(f[12])                # utime + stime (clock ticks, 100 / s)
		var gpu_ns := _drm_ns(d)
		var mem := 0
		for line in _read("/proc/%s/status" % d).split("\n"):
			if line.begins_with("VmRSS:"):
				mem = int(line.split(":")[1].strip_edges().split(" ")[0]) / 1024
		var cpu := 0.0
		var gpu := -1.0
		if _last.has(pid):
			var dt := float(now - int(_last[pid][2])) / 1e6
			cpu = float(ticks - int(_last[pid][0])) / 100.0 / dt / cores * 100.0
			if gpu_ns >= 0 and int(_last[pid][1]) >= 0:
				gpu = float(gpu_ns - int(_last[pid][1])) / 1e9 / dt * 100.0
		_last[pid] = [ticks, gpu_ns, now]
		seen[pid] = true
		out.append([pid, _linux_name(d, comm), cpu, gpu, mem])
	for pid in _last.keys():
		if not seen.has(pid):
			_last.erase(pid)
	return out


## A Linux process's name: its program (comm is cut at 15 letters) and what it is (the editor, a game it runs...).
func _linux_name(pid: String, comm: String) -> String:
	var f := FileAccess.open("/proc/%s/cmdline" % pid, FileAccess.READ)
	if f == null:
		return comm
	var args: Array = []
	var raw := f.get_buffer(8192)
	var cur := PackedByteArray()
	for b in raw:
		if b == 0:
			args.append(cur.get_string_from_utf8())
			cur = PackedByteArray()
		else:
			cur.append(b)
	return _tag(args[0].get_file() if not args.is_empty() else comm, args)


## What a Godot process is, from its arguments.
static func _tag(prog: String, args: Array) -> String:
	if args.has("--editor") or args.has("-e"):
		return prog + " (editor)"
	if args.has("--project-manager") or args.has("-p"):
		return prog + " (project manager)"
	if args.has("--remote-debug"):
		return prog + " (run from the editor)"
	return prog


## A file of /proc (whose size reads 0: FileAccess.get_file_as_string gives nothing), line by line.
static func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var lines := PackedStringArray()
	for i in 512:
		var line := f.get_line()
		if f.eof_reached() and line == "":
			break
		lines.append(line)
	return "\n".join(lines)


## The GPU time of a process (ns, the drm-engine-* lines of its DRM clients), -1 when its driver gives none.
func _drm_ns(pid: String) -> int:
	var total := -1
	var clients := {}
	var dir := "/proc/%s/fdinfo" % pid
	for fd in DirAccess.get_files_at(dir):
		var info := _read(dir + "/" + fd)
		if info.find("drm-client-id") < 0:
			continue
		var id := ""
		var ns := 0
		for line in info.split("\n"):
			if line.begins_with("drm-client-id:"):
				id = line.split(":")[1].strip_edges()
			elif line.begins_with("drm-engine-") and not line.begins_with("drm-engine-capacity"):
				ns += int(line.split(":")[1].strip_edges().split(" ")[0])
		if id != "" and not clients.has(id):
			clients[id] = true
			total = maxi(total, 0) + ns
	return total


func _sample_windows() -> Array:
	var ps := "$ErrorActionPreference='SilentlyContinue';" \
			+ "$g=@{};Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine|?{$_.Name -like '*engtype_3D'}|" \
			+ "%{$p=($_.Name -split '_')[1];$g[$p]+=[double]$_.UtilizationPercentage};" \
			+ "Get-CimInstance Win32_PerfFormattedData_PerfProc_Process|?{$_.Name -like '*godot*'}|" \
			+ "%{'{0}|{1}|{2}|{3}|{4}' -f $_.IDProcess,$_.Name,$_.PercentProcessorTime,$(if($g.ContainsKey(\"$($_.IDProcess)\"))" \
			+ "{$g[\"$($_.IDProcess)\"]}else{-1}),[int]($_.WorkingSetPrivate/1MB)}"
	var res: Array = []
	OS.execute("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", ps], res)
	var out: Array = []
	var cores := float(OS.get_processor_count())
	for line in "\n".join(PackedStringArray(res)).split("\n"):
		var f := line.strip_edges().split("|")
		if f.size() == 5:
			out.append([int(f[0]), f[1].split("#")[0], float(f[2]) / cores, float(f[3]), int(f[4])])
	return out


func _sample_ps() -> Array:
	var res: Array = []
	OS.execute("ps", ["-axo", "pid=,pcpu=,rss=,comm="], res)
	var out: Array = []
	var cores := float(OS.get_processor_count())
	for line in "\n".join(PackedStringArray(res)).split("\n"):
		var f := line.strip_edges().split(" ", false, 3)
		if f.size() == 4 and f[3].to_lower().find("godot") >= 0:
			out.append([int(f[0]), f[3].get_file(), float(f[1]) / cores, -1.0, int(f[2]) / 1024])
	return out
