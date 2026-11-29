## The songs (data/sound/music, 7 MB each) read on a worker thread: a `load` on the main thread stopped the game for
## 25 to 50 ms each time a song began (the GO, a replay, R1, the menus), more on a slow disk. prepare asks for one
## ahead (a race, while it loads: its song is there at the GO); fetch gives one to `done`, in the same call when it
## is there already, else on a later frame. The last KEEP read stay in memory. Not in the game.
class_name SongLoader
extends RefCounted

const KEEP := 4

static var _held := {}                   # path -> AudioStream, the oldest first
static var _asked := {}                  # path -> true: being read
## AssetPath.raw: the songs read from their files by RawAssets on a worker (path -> its task; the result in _raw)
static var _tasks := {}
static var _raw := {}
static var _mutex := Mutex.new()


static func prepare(path: String) -> void:
	if not _held.has(path) and not _asked.has(path):
		if AssetPath.raw:
			_tasks[path] = WorkerThreadPool.add_task(_read_raw.bind(path))
			_asked[path] = true
		elif ResourceLoader.load_threaded_request(path) == OK:
			_asked[path] = true
		_settle()


static var _settling := false


## Every song asked for taken in once read (into _held, the last KEEP), whether it is fetched or not: a request left
## pending kept Godot's load token (a RefCounted, reported as leaked at exit) and the song (7 MB) for the whole
## session; a race prepares its song while it loads and fetches it at the GO, so a race left before the GO left one.
static func _settle() -> void:
	if _settling:
		return
	_settling = true
	var tree := Engine.get_main_loop() as SceneTree
	while not _asked.is_empty():
		await tree.process_frame
		for p: String in _asked.keys():
			var read := WorkerThreadPool.is_task_completed(_tasks.get(p, -1)) if AssetPath.raw \
					else ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_IN_PROGRESS
			if read:
				_ready_song(p)
	_settling = false


## (worker) a song's raw file read.
static func _read_raw(path: String) -> void:
	var s := RawAssets.load_file(AssetPath.of(path))
	_mutex.lock()
	_raw[path] = s
	_mutex.unlock()


## `done(stream)` once the song is read, unless `done`'s object is gone by then.
static func fetch(path: String, done: Callable) -> void:
	var s := _ready_song(path)
	while s == null:
		await (Engine.get_main_loop() as SceneTree).process_frame
		s = _ready_song(path)
	if done.is_valid():
		done.call(s)


## The song if it is read, else null (asked for, if it was not yet). A failed read falls back on a plain load.
static func _ready_song(path: String) -> AudioStream:
	if _held.has(path):
		var h: AudioStream = _held[path]
		_held.erase(path)
		_held[path] = h                  # (the newest again)
		return h
	prepare(path)
	if AssetPath.raw:
		if not WorkerThreadPool.is_task_completed(_tasks.get(path, -1)):
			return null
		WorkerThreadPool.wait_for_task_completion(_tasks[path])
		_tasks.erase(path)
		_asked.erase(path)
		_mutex.lock()
		var r: AudioStream = _raw.get(path)
		_raw.erase(path)
		_mutex.unlock()
		_held[path] = r
		while _held.size() > KEEP:
			_held.erase(_held.keys()[0])
		return r
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return null
	_asked.erase(path)
	var s: AudioStream
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		s = ResourceLoader.load_threaded_get(path) as AudioStream
	else:
		s = load(path) as AudioStream
	_held[path] = s
	while _held.size() > KEEP:
		_held.erase(_held.keys()[0])
	return s
