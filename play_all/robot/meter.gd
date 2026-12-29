extends Node

# Measures every picture and takes the slow ones apart. The pieces of a picture: wait (the screen, the frame limiter, Android), physics (with the number of
# steps), script, ui (from the last script to the drawing) and render (handing the picture over, waiting for the graphics chip included).
# A second thread looks at the main one a hundred times a second. When a picture hangs it writes down what the main thread is doing for Linux (R = working,
# S = waiting for somebody, D = waiting for the disk), which of our threads are busy, and whether it was itself held up: then the whole phone was busy.
const FREEZE_MS: float = 60.0
const SLOW: float = 2.5  # on a phone that needs 100 ms for every picture, a freeze is a picture that takes this many times as long
const KEEP: int = 6
const TRYING: String = "user://robot/asking_linux" # stands only during the first look at the threads: if the app died of it, it never looks again
const PerfHud := preload("res://perf_hud.gd")

class Cut extends Node:
	var meter: Node = null
	var last: bool = false
	func _process(_d: float) -> void:
		meter.cut("script" if last else ("physics" if meter.steps > 0 else "wait"))
		if not last:
			meter.picture()
	func _physics_process(_d: float) -> void:
		if last:
			meter.steps += 1
		else:
			meter.cut("physics" if meter.steps > 0 else "wait")

var on: bool = false
var steps: int = 0
var doing: String = ""
var studio: Node = null
var ms := PackedFloat32Array()
var freezes: Array[Dictionary] = []
var _n: int = 0
var _gpu: float = 0.0
var _at: int = 0
var _began: int = 0
var _frame_at: int = 0
var _pieces: Dictionary = {}
var _sums: Dictionary = {}
var _thread: Thread = null
var _stop: bool = false
var _beat: int = 0       # written here, read by the other thread
var _late_ms: float = 0.0
var _usual_ms: float = 16.0
var _limit: float = FREEZE_MS
var _look: String = ""   # how this machine shows its threads: "files", "java" or "no"
var _file: JavaClass = null
var _reader: JavaClass = null
var _saw: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ms.resize(60000)
	for last in [false, true]:
		var c := Cut.new()
		c.meter = self
		c.last = last
		c.process_priority = 2000000 if last else -2000000
		c.process_physics_priority = c.process_priority
		add_child(c)
	RenderingServer.frame_pre_draw.connect(cut.bind("ui"))
	RenderingServer.frame_post_draw.connect(cut.bind("render"))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_beat = Time.get_ticks_usec()
	_find_threads()
	_thread = Thread.new()
	_thread.start(_watch)

func _exit_tree() -> void:
	_stop = true
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()

func begin() -> void:
	_n = 0
	_gpu = 0.0
	_sums.clear()
	freezes = []
	_began = Time.get_ticks_usec()
	on = true

func cut(piece: String) -> void:
	var now: int = Time.get_ticks_usec()
	_pieces[piece] = float(_pieces.get(piece, 0.0)) + float(now - _at) / 1000.0
	_at = now

# Called where a picture begins: everything collected since the last call was one picture (the wait at its front belongs to the one before, as on a clock).
func picture() -> void:
	var now: int = Time.get_ticks_usec()
	var took: float = float(now - _frame_at) / 1000.0
	_frame_at = now
	_beat = now
	if on and _n < ms.size():
		ms[_n] = took
		_n += 1
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		for p in _pieces:
			_sums[p] = float(_sums.get(p, 0.0)) + float(_pieces[p])
		if took > _limit and (freezes.size() < KEEP or took > float(freezes[-1]["ms"])):
			_keep(took, now)
	_usual_ms = lerpf(_usual_ms, minf(took, _usual_ms * 3.0 + 10.0), 0.05)
	_limit = maxf(FREEZE_MS, _usual_ms * SLOW)
	_pieces = {}
	_saw = {}
	_late_ms = 0.0
	steps = 0

func _keep(took: float, now: int) -> void:
	var f: Dictionary = {"ms": roundi(took), "at_s": snappedf(float(now - _began) / 1000000.0, 0.1), "doing": doing, "steps": steps, "other_thread_late_ms": roundi(_late_ms), "compiles": PerfHud.compile_count()}
	for p in _pieces:
		f[p] = snappedf(_pieces[p], 0.1)
	if studio != null and is_instance_valid(studio):
		f["action"] = str(studio.combat.last_combat_action)
	f.merge(_saw.duplicate())
	freezes.append(f)
	freezes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ms"] > b["ms"])
	if freezes.size() > KEEP:
		freezes.resize(KEEP)

func row() -> Dictionary:
	on = false
	var out: Dictionary = PerfHud.summarize(ms, _n)
	for k in ["avg_fps", "low1_fps", "worst_ms", "late_pct", "sd_ms", "min_fps"]:
		out[k] = snappedf(out[k], 0.1)
	var over: int = 0
	var limit: float = maxf(FREEZE_MS, SLOW * 1000.0 / maxf(1.0, float(out["avg_fps"])))
	for i in range(_n):
		over += 1 if ms[i] > limit else 0
	var n: float = maxf(1.0, float(_n))
	out["freezes"] = over
	out["freeze_ms"] = roundi(limit)
	out["gpu_ms"] = snappedf(_gpu / n, 0.1)
	var usual: Dictionary = {}
	for p in _sums:
		usual[p] = snappedf(float(_sums[p]) / n, 0.01)
	out["usual"] = usual
	out["draws"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	out["triangles"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	out["mem_mb"] = roundi(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	out["video_mb"] = roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
	out["slowest"] = freezes.duplicate(true)
	return out

# --- The other thread ------------------------------------------------------------------------------------------------------

func _watch() -> void:
	var was: int = Time.get_ticks_usec()
	var before: Dictionary = {}
	var hung: bool = false
	while not _stop:
		OS.delay_msec(10)
		var now: int = Time.get_ticks_usec()
		_late_ms = maxf(_late_ms, float(now - was) / 1000.0 - 10.0)
		was = now
		var stale: float = float(now - _beat) / 1000.0
		if on and _look != "no" and stale > _limit and not hung:
			hung = true
			before = _threads()
			_saw["main"] = str((before.get(str(OS.get_process_id()), ["", "?", 0]) as Array)[1])
		elif hung and stale > _limit + 60.0 and not before.is_empty():
			var busy: Array = []
			var after: Dictionary = _threads()
			for id in after:
				var used: int = int(after[id][2]) - int((before.get(id, after[id]) as Array)[2])
				if used > 0:
					busy.append("%s %d0 ms" % [after[id][0], used])
			_saw["busy_threads"] = busy
			_saw["game_thread"] = _main_state(after)
			before = {}
		elif stale < _limit:
			hung = false

func _main_state(all: Dictionary) -> String:
	for id in all: # Godot draws and thinks in this thread on Android
		if str(all[id][0]).contains("VkThread") or str(all[id][0]).contains("GLThread"):
			return str(all[id][1])
	return ""

# Linux's own list of this app's threads: id -> [name, state, processor time in hundredths of a second].
func _threads() -> Dictionary:
	var out: Dictionary = {}
	for id in _ids():
		var line: String = _line("/proc/self/task/%s/stat" % id)
		var rest: PackedStringArray = line.substr(line.rfind(")") + 2).split(" ")
		if rest.size() > 13:
			out[id] = [line.get_slice("(", 1).get_slice(")", 0), rest[0], int(rest[11]) + int(rest[12])]
	return out

# On Android Godot's own files do not reach /proc (seen on the Redmi), Java's do.
func _find_threads() -> void:
	_look = "files"
	if OS.get_name() == "Android":
		_look = "no"
		if FileAccess.file_exists(TRYING):
			print("ROBOT_THREADS off: the app died here once")
			return
		DirAccess.make_dir_recursive_absolute("user://robot")
		var f := FileAccess.open(TRYING, FileAccess.WRITE)
		f.store_string("1")
		f.close()
		_file = JavaClassWrapper.wrap("java.io.File")
		_reader = JavaClassWrapper.wrap("java.io.RandomAccessFile")
		if _file != null and _reader != null:
			_look = "java"
			var first := Thread.new() # the same way as later, from another thread
			first.start(_threads)
			var got: Dictionary = first.wait_to_finish()
			if got.is_empty():
				_look = "no"
			print("ROBOT_THREADS %s, %d threads, game %s" % [_look, got.size(), _main_state(got)])
		DirAccess.remove_absolute(TRYING)

func _ids() -> PackedStringArray:
	if _look != "java":
		return DirAccess.get_directories_at("/proc/self/task")
	var folder: Variant = _file.call("File", "/proc/self/task")
	var names: Variant = folder.call("list") if folder != null else null
	return PackedStringArray(names) if names != null else PackedStringArray()

func _line(path: String) -> String:
	if _look != "java":
		var f := FileAccess.open(path, FileAccess.READ)
		return f.get_line() if f != null else ""
	var r: Variant = _reader.call("RandomAccessFile", path, "r")
	if r == null: # the thread has ended meanwhile
		return ""
	var text: Variant = r.call("readLine")
	r.call("close")
	return str(text) if text != null else ""
