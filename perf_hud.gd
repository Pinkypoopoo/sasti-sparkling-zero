extends Control

# F1: performance overlay + one-tap benchmark. A child of DevStudio, so it draws
# in the existing HUD (no CanvasLayer). Frame times come from the wall clock, never
# from delta, so hitstop and slow-mo cannot flatter the numbers. The text is
# rebuilt at 4 Hz; between rebuilds the overlay costs one array write a frame.
# The benchmark bot only calls the same entry points a player's input does, and
# puts the saved profile back exactly as it found it.

const ArenaCel := preload("res://arena_cel.gd")
const Calibration := preload("res://calibration.gd")
const DisplayRefresh := preload("res://display_refresh.gd")
const RosterInfo := preload("res://roster_info.gd")
const StallLog := preload("res://stall_log.gd")
# Frame stamps: the time between these two nodes is what the scripts cost.
class Stamp extends Node:
	var hud: Control = null
	var closing: bool = false

	func _process(_delta: float) -> void:
		if closing:
			hud.script_usec += Time.get_ticks_usec() - hud.process_start
			hud.lap("script")
		else:
			hud.lap("physics engine" if hud.frame_ticks > 0 else "wait")
			hud.process_start = Time.get_ticks_usec()

	func _physics_process(_delta: float) -> void:
		if closing:
			hud.script_usec += Time.get_ticks_usec() - hud.physics_start
			hud.lap("physics script")
			hud.frame_ticks += 1
		else:
			hud.lap("physics engine" if hud.frame_ticks > 0 else "wait")
			hud.physics_start = Time.get_ticks_usec()

const REFRESH_SEC: float = 0.25
# The overlay's draw breakdown walks the whole scene, so it refreshes slowly.
const PASSES_REFRESH_SEC: float = 2.0
const AB_SECONDS: float = 5.0
const AB_REPEATS: int = 3
const AB_COOLDOWN: float = 20.0
# A/B numbers are not to be trusted past these.
const AB_SPREAD: float = 0.15     # repeats differ by this share of their median
const AB_DRIFT: float = 0.10      # first and last "everything on" windows differ
const SUSTAINED_MINUTES: int = 15
const TOAST_SEC: float = 6.0
# Time the game must sit loaded before first-launch tuning starts.
const CALIB_SETTLE_SEC: float = 1.5
# A/B switches: [key, what it says on the card].
const AB_FEATURES: Array = [
	["paint", "painted floor + shadows"], ["clouds", "sky clouds"], ["hatch", "hatching"],
	["near_cut", "fighter near-cut (forced ON)"], ["smear", "smear shader"], ["punch_fx", "punch FX"],
	["guard", "screen-cap guard"], ["director", "look director updates"], ["water", "region water"],
	["outlines", "outlines"], ["grade", "beat grades"], ["speed", "speed tunnel"], ["blood", "blood + wall slams"], ["drama", "camera shots"], ["lut", "colour LUT"], ["scale", "render scale 0.65 (0.55 on LOW)"], ["arena", "arena drawing"],
	["occlude", "occluder fade (LOW)"], ["low_cel", "full fighter shading (LOW)"], ["layers", "motes + shafts + sky paint (LOW)"], ["low_arena", "cheap arena shader (LOW)"],
]
const HISTORY: int = 600
const BENCH_CAPACITY: int = 40000
const BENCH_REGIONS: int = 3
const BOT_STEP_SEC: float = 0.35
const SPIKE_GAP_SEC: float = 0.5
const SPIKE_KEEP: int = 3
# Three fingers must land together and leave quickly: move + attack + jump can
# hold three fingers down in a normal fight, but never like this.
const TAP_LAND_MS: int = 120
const TAP_LIFT_MS: int = 250
const TAP_SLOP_PX: float = 32.0

const BOT_ACTIONS: Array[String] = [
	"tap attack", "tap attack", "tap attack", "swipe", "dash", "spell",
	"tap attack", "feint break", "clash", "spell", "heavy parry", "ultimate",
	"dash", "swipe", "spell", "flame awakening",
]
const SWIPES: Array[Vector2] = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]

var player: Node3D = null
var combat: Node = null
var studio: Control = null

var lines: PackedStringArray = PackedStringArray()
var _history := PackedFloat32Array()
var _history_count: int = 0
var _history_head: int = 0
var _last_usec: int = 0
var _refresh_left: float = 0.0

var bench_running: bool = false
var bench_seconds: float = 60.0
var bench_warmup: float = 2.0
var bench_results: Dictionary = {}
var bench_path: String = ""
var card_visible: bool = false
var _card_at_ms: int = 0
var _bench_region: int = 0
var _last_compiles: int = 0
var _bench_time: float = 0.0
var _bench_ms := PackedFloat32Array()
var _bench_count: int = 0
var _bench_rows: Array = []
var _spikes: Array = []
var _bot_left: float = 0.0
var _bot_step: int = 0
var _bot_label: String = ""
var _flame_on: bool = false
var _tuning_backup: Dictionary = {}
var _profile_backup := PackedByteArray()
var _had_profile: bool = false
var ab_mode: bool = false
# "bench", "ab", "sustained" or "calib".
var mode: String = "bench"
var calib_pending: bool = false
var calib_result: Dictionary = {}
var toast_text: String = ""
var _toast_left: float = 0.0
var _settled_for: float = 0.0
var _cooldown_sec: float = AB_COOLDOWN
var _fps_backup: int = 0
var bench_cap: int = 0 # a remote run may ask for a frame limit (40 against uncapped); 0 = the screen's rate
# [region, feature key] per measured window; "" is a normal window.
var _segments: Array = []
var _segment: int = 0
var _loading: bool = false
var _load_frames: int = 0
var _load_usec: int = 0
var _load_ms: float = 0.0
var _load_parts: Dictionary = {}
var _off: String = ""
var _off_backup: Variant = null
var script_usec: int = 0

# --- The slowest frames of every arena, taken apart (stall_log.gd) ---------------------------------------------------------
# A frame is cut where the engine changes from one job to the next, and the pieces add up to its length:
#   wait = the screen or the frame limiter, events; physics script / physics engine, `ticks` steps of them; script = our code and the
#   animation players; ui = drawing the 2D parts; render = handing the picture over, waiting for the graphics chip included.
# (Performance.TIME_PROCESS and TIME_PHYSICS_PROCESS are no good for this: they hold the highest value of the last second.)
const PIECES: Array[String] = ["wait", "physics script", "physics engine", "script", "ui", "render"]
const WORST_KEEP: int = 20
const GPU_LATE: int = 2 # the graphics chip's time of a frame is known this many frames later
var frame_ticks: int = 0
var _lap_at: int = 0
var _pieces: Dictionary = {}
var _worst: Array[Dictionary] = []
var _piece_sums: Dictionary = {}
var _part_sums: Dictionary = {}
var _recent_gpu: Array[Dictionary] = [] # frames still waiting for their GPU time
var _hidden: Array[GeometryInstance3D] = []
var _hidden_at: int = 0

func lap(piece: String) -> void:
	if not StallLog.on:
		return
	var now: int = Time.get_ticks_usec()
	_pieces[piece] = int(_pieces.get(piece, 0)) + now - _lap_at
	_lap_at = now

func _lap_ui() -> void:
	lap("ui")

func _lap_render() -> void:
	lap("render")

func _listen(on: bool) -> void:
	if on == StallLog.on:
		return
	if on:
		StallLog.start()
		_lap_at = Time.get_ticks_usec()
		RenderingServer.frame_pre_draw.connect(_lap_ui)
		RenderingServer.frame_post_draw.connect(_lap_render)
		get_tree().node_added.connect(StallLog.node_added)
	else:
		StallLog.stop()
		RenderingServer.frame_pre_draw.disconnect(_lap_ui)
		RenderingServer.frame_post_draw.disconnect(_lap_render)
		get_tree().node_added.disconnect(StallLog.node_added)
		_hidden.clear()

# What has never been on the screen in this run. A share of the list is looked at in every frame, all of it in a slow one, so whatever
# a slow frame shows for the first time came up in it or in the few frames before.
func _watch_hidden() -> void:
	_hidden.clear()
	for node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if not (node as GeometryInstance3D).is_visible_in_tree():
			_hidden.append(node as GeometryInstance3D)

func _first_shown(all: bool) -> PackedStringArray:
	var out := PackedStringArray()
	for _i in range(_hidden.size() if all else mini(24, _hidden.size())):
		_hidden_at = _hidden_at - 1 if _hidden_at > 0 else _hidden.size() - 1
		if _hidden_at < 0:
			break
		var gi: GeometryInstance3D = _hidden[_hidden_at]
		if not is_instance_valid(gi):
			_hidden.remove_at(_hidden_at)
		elif gi.is_visible_in_tree():
			out.append(draw_label(gi))
			_hidden.remove_at(_hidden_at)
	return out

# Once a frame, from the benchmark's own tick: `ms` and the pieces are the frame that has just ended.
func _keep_worst(ms: float, t: float) -> void:
	for waiting in _recent_gpu:
		waiting["_left"] = int(waiting["_left"]) - 1
		if int(waiting["_left"]) <= 0:
			waiting["render work"] = snappedf(RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu(), 0.01)
			waiting["gpu"] = snappedf(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), 0.01)
	_recent_gpu = _recent_gpu.filter(func(w: Dictionary) -> bool: return int(w["_left"]) > 0)
	for piece in _pieces:
		_piece_sums[piece] = float(_piece_sums.get(piece, 0.0)) + float(_pieces[piece]) / 1000.0
	for part in StallLog.parts:
		_part_sums[part] = float(_part_sums.get(part, 0.0)) + float(StallLog.parts[part]) / 1000.0
	var slow: bool = _worst.size() < WORST_KEEP or ms > float(_worst[-1]["ms"])
	var shown: PackedStringArray = _first_shown(slow)
	if not slow:
		return
	var entry: Dictionary = {"t": snappedf(t, 0.01), "ms": snappedf(ms, 0.01), "ticks": frame_ticks, "doing": _bot_label, "action": str(combat.last_combat_action), "effects": active_vfx_count(), "_left": GPU_LATE, "gpu": 0.0, "render work": 0.0}
	for piece in PIECES:
		entry[piece] = snappedf(float(_pieces.get(piece, 0)) / 1000.0, 0.01)
	var took: Dictionary = {}
	for part in StallLog.parts:
		took[part] = snappedf(float(StallLog.parts[part]) / 1000.0, 0.01)
	entry["parts"] = took
	var what: Array = Array(StallLog.events)
	if _kinds_before.size() == _kinds_now.size():
		for i in range(_kinds_now.size()):
			if _kinds_now[i] > _kinds_before[i]:
				what.append("shader compile: %d %s" % [_kinds_now[i] - _kinds_before[i], COMPILE_KINDS.keys()[i]])
	for label in shown:
		what.append("first shown: " + label)
	if StallLog.spawned > 0:
		what.append(StallLog.spawn_text())
	if Time.get_ticks_msec() - _os_event_ms < int(ms) + 1000:
		what.append("Android: " + _os_event)
	entry["events"] = what
	_recent_gpu.append(entry)
	_worst.append(entry)
	_worst.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ms"] > b["ms"])
	if _worst.size() > WORST_KEEP:
		_worst.resize(WORST_KEEP)

func _next_frame() -> void:
	_pieces.clear()
	frame_ticks = 0
	StallLog.next_frame()

func _worst_row() -> Dictionary:
	var frames: float = maxf(1.0, float(_bench_count))
	var typical: Dictionary = {}
	for piece in PIECES:
		typical[piece] = snappedf(float(_piece_sums.get(piece, 0.0)) / frames, 0.01)
	var parts: Dictionary = {}
	for part in _part_sums:
		parts[part] = snappedf(float(_part_sums[part]) / frames, 0.01)
	for entry in _worst:
		entry.erase("_left")
	return {"worst": _worst.duplicate(), "typical": typical, "typical_parts": parts}
var process_start: int = 0
var physics_start: int = 0
var _cpu_sum: float = 0.0
var _gpu_sum: float = 0.0
var _fpp_frames: int = 0
var _passes_left: float = 0.0
var _passes := PackedStringArray()
var _region_backup: int = 0
var _ai_mode_backup: int = 0

var _fingers: Dictionary = {}
var _tap_first_ms: int = 0
var _tap_peak: int = 0
var _tap_spoiled: bool = false

func setup(player_ref: Node3D, combat_ref: Node, studio_ref: Control) -> void:
	player = player_ref
	combat = combat_ref
	studio = studio_ref
	name = "PerfHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_history.resize(HISTORY)
	for closing in [false, true]:
		var stamp := Stamp.new()
		stamp.hud = self
		stamp.closing = closing
		stamp.process_priority = 1000000 if closing else -1000000
		stamp.process_physics_priority = stamp.process_priority
		add_child(stamp)

func overlay_on() -> bool:
	return player != null and player.data_store != null and player.data_store.tuning_bool("perf_overlay", false)

func toggle_overlay() -> void:
	if player == null or player.data_store == null:
		return
	player.data_store.tuning["perf_overlay"] = not overlay_on()
	player.data_store.save_to_disk(player, combat)
	_refresh_left = 0.0
	queue_redraw()

# --- Math (static so the test can lock it) ------------------------------------

# 1% low = the frame rate of the slowest 1% of frames, averaged.
static func summarize(frame_ms: PackedFloat32Array, count: int) -> Dictionary:
	var n: int = mini(count, frame_ms.size())
	if n <= 0:
		return {"frames": 0, "avg_fps": 0.0, "low1_fps": 0.0, "min_fps": 0.0, "worst_ms": 0.0, "sd_ms": 0.0, "late_pct": 0.0}
	var sorted: PackedFloat32Array = frame_ms.slice(0, n)
	sorted.sort()
	var total: float = 0.0
	for v in sorted:
		total += v
	var slow_n: int = maxi(1, int(ceil(float(n) * 0.01)))
	var slow: float = 0.0
	for i in range(n - slow_n, n):
		slow += sorted[i]
	var worst: float = sorted[n - 1]
	# Pacing: how uneven the frames are, and how many ran half again over the usual.
	var mean: float = total / float(n)
	var median_ms: float = sorted[n >> 1]
	var spread: float = 0.0
	var late: int = 0
	for v in sorted:
		spread += (v - mean) * (v - mean)
		late += 1 if v > median_ms * 1.5 else 0
	return {
		"frames": n,
		"avg_fps": 1000.0 * float(n) / maxf(0.001, total),
		"low1_fps": 1000.0 * float(slow_n) / maxf(0.001, slow),
		"min_fps": 1000.0 / maxf(0.001, worst),
		"worst_ms": worst,
		"sd_ms": sqrt(spread / float(n)),
		"late_pct": 100.0 * float(late) / float(n),
	}

# Keeps the slowest frames, at most one per SPIKE_GAP_SEC so a single hitch
# cannot fill all three places.
static func keep_spike(spikes: Array, entry: Dictionary) -> void:
	for i in range(spikes.size()):
		var other: Dictionary = spikes[i]
		if other["region"] == entry["region"] and absf(float(other["t"]) - float(entry["t"])) < SPIKE_GAP_SEC:
			if float(entry["ms"]) > float(other["ms"]):
				spikes[i] = entry
				spikes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ms"] > b["ms"])
			return
	spikes.append(entry)
	spikes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ms"] > b["ms"])
	if spikes.size() > SPIKE_KEEP:
		spikes.resize(SPIKE_KEEP)

# --- 3-finger tap ---------------------------------------------------------------

# Returns true on the release that completes a 3-finger tap.
func feed_touch(index: int, pressed: bool, pos: Vector2, now_ms: int) -> bool:
	if pressed:
		if _fingers.is_empty():
			_tap_first_ms = now_ms
			_tap_peak = 0
			_tap_spoiled = false
		elif now_ms - _tap_first_ms > TAP_LAND_MS:
			_tap_spoiled = true
		_fingers[index] = pos
		_tap_peak = maxi(_tap_peak, _fingers.size())
		return false
	if not _fingers.has(index):
		return false
	if pos.distance_to(_fingers[index]) > TAP_SLOP_PX or now_ms - _tap_first_ms > TAP_LIFT_MS:
		_tap_spoiled = true
	_fingers.erase(index)
	return _fingers.is_empty() and _tap_peak == 3 and not _tap_spoiled

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if bench_running and mode == "calib" and touch.pressed and Time.get_ticks_msec() - _card_at_ms > 600:
			skip_calibration()
			get_viewport().set_input_as_handled()
			return
		if card_visible and touch.pressed and Time.get_ticks_msec() - _card_at_ms > 600:
			close_card()
			get_viewport().set_input_as_handled()
			return
		if feed_touch(touch.index, touch.pressed, touch.position, Time.get_ticks_msec()):
			if bench_running:
				cancel_benchmark()
			else:
				toggle_overlay()
	elif card_visible and event is InputEventMouseButton and (event as InputEventMouseButton).pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		if Time.get_ticks_msec() - _card_at_ms > 600:
			close_card()
			get_viewport().set_input_as_handled()

# --- Per frame ------------------------------------------------------------------

# Black box for stalls: Android can pause or unfocus the app (a pop-up, the notification
# shade, a gesture) and the frame that follows reports the whole gap. Remember when
# that happened so a spike can say "the OS did it" instead of blaming the last bot action.
var _os_event: String = ""
var _os_event_ms: int = -1000000

func _notification(what: int) -> void:
	var tag: String = ""
	match what:
		NOTIFICATION_APPLICATION_PAUSED: tag = "app paused"
		NOTIFICATION_APPLICATION_RESUMED: tag = "app resumed"
		NOTIFICATION_APPLICATION_FOCUS_OUT: tag = "app focus out"
		NOTIFICATION_APPLICATION_FOCUS_IN: tag = "app focus in"
		NOTIFICATION_WM_WINDOW_FOCUS_OUT: tag = "window focus out"
		NOTIFICATION_WM_WINDOW_FOCUS_IN: tag = "window focus in"
	if tag != "":
		_os_event = tag
		_os_event_ms = Time.get_ticks_msec()

# Where a long frame went: our scripts, the engine's own process and physics time, the
# GPU, memory, and any OS pause that happened inside it.
# What a long frame drew for the first time: every mesh that was hidden when the first region stood ready is watched for the
# opening seconds of the bench (the known stall sits there), then dropped. Off outside the bench.
const FIRST_DRAW_WATCH_S: float = 6.0
const STALL_LOG_MS: float = 45.0 # a frame this long says what it was made of
var _unseen: Array[GeometryInstance3D] = []
var _first_drawn: PackedStringArray = PackedStringArray()
var _kinds_before: Array[int] = []
var _kinds_now: Array[int] = []

func _watch_first_draws() -> void:
	_unseen.clear()
	for node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if not (node as GeometryInstance3D).is_visible_in_tree():
			_unseen.append(node as GeometryInstance3D)

func _tick_first_draws() -> void:
	_first_drawn.clear()
	if _bench_time > FIRST_DRAW_WATCH_S:
		_unseen.clear()
	for i in range(_unseen.size() - 1, -1, -1):
		var gi: GeometryInstance3D = _unseen[i]
		if not is_instance_valid(gi):
			_unseen.remove_at(i)
		elif gi.is_visible_in_tree():
			_first_drawn.append(draw_label(gi))
			_unseen.remove_at(i)

# "Cracks (wall_crack)": the node and the shader it draws with.
static func draw_label(gi: GeometryInstance3D) -> String:
	var mat: Material = gi.material_override
	if mat == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null and (gi as MeshInstance3D).mesh.get_surface_count() > 0:
		mat = (gi as MeshInstance3D).get_active_material(0)
	var shader: String = "plain" if mat != null else "none"
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
		var path: String = (mat as ShaderMaterial).shader.resource_path
		shader = path.get_file().get_basename() if path != "" else "built in %s" % str(gi.get_parent().name)
	return "%s (%s)" % [str(gi.name).trim_prefix("@"), shader]

static func compile_kinds() -> Array[int]:
	var out: Array[int] = []
	for monitor in COMPILE_KINDS:
		out.append(int(Performance.get_monitor(COMPILE_KINDS[monitor])))
	return out

const COMPILE_KINDS: Dictionary = {"canvas": Performance.PIPELINE_COMPILATIONS_CANVAS, "mesh": Performance.PIPELINE_COMPILATIONS_MESH,
	"surface": Performance.PIPELINE_COMPILATIONS_SURFACE, "draw": Performance.PIPELINE_COMPILATIONS_DRAW, "special": Performance.PIPELINE_COMPILATIONS_SPECIALIZATION}

func stall_context(ms: float) -> String:
	var parts: Array[String] = []
	parts.append("render cpu %.1f + setup %.1f" % [RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()), RenderingServer.get_frame_setup_time_cpu()])
	if _kinds_before.size() == _kinds_now.size():
		for i in range(_kinds_now.size()):
			if _kinds_now[i] > _kinds_before[i]:
				parts.append("%s compile x%d" % [COMPILE_KINDS.keys()[i], _kinds_now[i] - _kinds_before[i]])
	if not _first_drawn.is_empty():
		parts.append("first drawn: " + "; ".join(_first_drawn))
	parts.append("script %.1f" % (float(script_usec) / 1000.0))
	parts.append("physics engine %.1f render %.1f wait %.1f" % [float(_pieces.get("physics engine", 0)) / 1000.0, float(_pieces.get("render", 0)) / 1000.0, float(_pieces.get("wait", 0)) / 1000.0])
	parts.append("gpu %.1f" % RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	parts.append("mem %.0f MB" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	if Time.get_ticks_msec() - _os_event_ms < int(ms) + 1000:
		parts.append("OS: %s" % _os_event)
	return ", ".join(parts)

func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var ms: float = float(now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	if ms <= 0.0:
		return
	_history[_history_head] = ms
	_history_head = (_history_head + 1) % HISTORY
	_history_count = mini(_history_count + 1, HISTORY)
	lap("script") # this node stands in the middle of the scripts: the frame is cut here, like `ms`
	if bench_running:
		_tick_benchmark(ms)
	if StallLog.on:
		_next_frame()
	elif calib_pending:
		_tick_calibration_wait(ms)
	if _toast_left > 0.0:
		_toast_left -= ms / 1000.0
		if _toast_left <= 0.0:
			toast_text = ""
			queue_redraw()
	script_usec = 0
	_passes_left -= ms / 1000.0
	if not (overlay_on() or (bench_running and mode != "calib")):
		if not lines.is_empty():
			lines = PackedStringArray()
			queue_redraw()
		return
	_refresh_left -= ms / 1000.0
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_SEC
		lines = build_lines()
		queue_redraw()

# FPS over the most recent frames adding up to `window_ms`.
func _recent_fps(window_ms: float) -> float:
	var total: float = 0.0
	var n: int = 0
	while n < _history_count and total < window_ms:
		total += _history[(_history_head - 1 - n + HISTORY) % HISTORY]
		n += 1
	return 1000.0 * float(n) / total if total > 0.0 else 0.0

static func _or_na(value: float, fmt: String) -> String:
	return fmt % value if value > 0.0 else "n/a"

func active_vfx_count() -> int:
	var n: int = 0
	var fx: Node = player.dash_vfx
	if fx != null:
		n += int(fx.active_smoke_count()) + int(fx.active_sigil_count()) + int(fx.active_burst_count())
		for shard in fx.debris_pool:
			if float(shard["timer"]) > 0.0:
				n += 1
	if player.fx_rig != null:
		n += int(player.fx_rig.active_flash_count())
	return n

func build_lines() -> PackedStringArray:
	var out := PackedStringArray()
	# While measuring, the overlay only says where it is: its own cost would show
	# up in the numbers.
	if bench_running:
		var seg: Array = _segments[_segment]
		var doing: String = "loading" if _loading else "%.0f/%.0f s" % [maxf(0.0, _bench_time - bench_warmup), bench_seconds]
		var what: String = "" if seg[1] in ["", "minute", "cooldown"] else "  off: " + str(seg[1])
		if seg[1] == "cooldown":
			doing = "cooling %.0f s" % maxf(0.0, _cooldown_sec - _bench_time)
		var title: String = "SUSTAINED min" if mode == "sustained" else "BENCH"
		out.append("%s %d/%d  %s%s  %s  (3-finger tap cancels)" % [title, _segment + 1, _segments.size(),
			_place_name(int(seg[0])), what, doing])
		if mode == "sustained":
			out.append("fps %.0f  %s" % [_recent_fps(1000.0), studio.governor.overlay_text()])
		return out
	var last_ms: float = _history[(_history_head - 1 + HISTORY) % HISTORY]
	var recent: Dictionary = summarize(_history, _history_count)
	out.append("FPS %.0f  1s %.0f  1%% low %.0f" % [1000.0 / maxf(0.001, last_ms), _recent_fps(1000.0), float(recent["low1_fps"])])
	var gpu: float = RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	out.append("frame %.1f ms  cpu %.1f  phys %.1f  gpu %s" % [
		last_ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, _or_na(gpu, "%.1f")])
	if _passes_left <= 0.0 or _passes.is_empty():
		_passes_left = PASSES_REFRESH_SEC
		_passes = PackedStringArray()
		_append_passes(_passes)
	out.append_array(_passes)
	out.append("draws %d  objects %d  prims %d" % [
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
	# Static memory is only tracked in debug builds; a release phone build reads 0.
	out.append("vram %s  static %s" % [
		_or_na(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, "%.0f MB"),
		_or_na(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "%.0f MB")])
	out.append("nodes %d  orphans %d  vfx %d" % [
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), active_vfx_count()])
	var ds: Node = player.data_store
	var tier: int = ds.quality_tier_index()
	var thermal: String = "off"
	if ds.tuning_bool("thermal_guard_enabled", false):
		thermal = "on, %d step(s)" % int(player.thermal_steps_taken)
	out.append("tier %s  scale %.2f  thermal %s" % [ds.tier_label(tier), get_viewport().scaling_3d_scale, thermal])
	out.append("display %s  cap %d  %s" % [_or_na(DisplayServer.screen_get_refresh_rate(), "%.0f Hz"), Engine.max_fps,
		studio.governor.overlay_text()])
	if player != null:
		out.append(player.view_status_text())
	return out

# --- Draw-call breakdown ----------------------------------------------------------

const TOP_SOURCES: int = 10

# Exact per-pass numbers as the renderer counts them: [draws, objects].
func pass_info(type: RenderingServer.ViewportRenderInfoType) -> Vector2i:
	var vp: RID = get_viewport().get_viewport_rid()
	return Vector2i(
		RenderingServer.viewport_get_render_info(vp, type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, type, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME))

# The renderer does not split its 3D pass into opaque / transparent / outline, so
# this part is an ESTIMATE: one walk over what the camera can see.
func scene_breakdown() -> Dictionary:
	var out: Dictionary = {"opaque": 0, "transparent": 0, "outline": 0, "invisible_alpha": 0, "sources": {}}
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return out
	var frustum: Array[Plane] = cam.get_frustum()
	var scene: Node = player.get_parent()
	for node in scene.find_children("*", "GeometryInstance3D", true, false):
		var geo := node as GeometryInstance3D
		if geo.layers == 0 or not geo.is_visible_in_tree() or not _in_frustum(geo, frustum):
			continue
		var mats: Array[Material] = _surface_materials(geo)
		var draws: int = 0
		for mat in mats:
			var see_through: bool = _is_transparent(mat)
			out["transparent" if see_through else "opaque"] += 1
			draws += 1
			if see_through and mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_color.a <= 0.001:
				out["invisible_alpha"] += 1
			var extra: Material = mat.next_pass if mat != null else null
			while extra != null:
				out["outline"] += 1
				draws += 1
				extra = extra.next_pass
		var source: String = _source_name(geo, scene)
		out["sources"][source] = int(out["sources"].get(source, 0)) + draws
	return out

static func top_sources(sources: Dictionary, limit: int) -> Array:
	var rows: Array = []
	for key in sources:
		rows.append([key, int(sources[key])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return rows.slice(0, limit)

static func _in_frustum(geo: GeometryInstance3D, frustum: Array[Plane]) -> bool:
	var box: AABB = geo.global_transform * geo.get_aabb()
	var centre: Vector3 = box.get_center()
	var radius: float = box.size.length() * 0.5
	for plane in frustum:
		if plane.distance_to(centre) > radius:
			return false
	return true

static func _surface_materials(geo: GeometryInstance3D) -> Array[Material]:
	var mats: Array[Material] = []
	var mesh: Mesh = null
	if geo is MeshInstance3D:
		mesh = (geo as MeshInstance3D).mesh
	elif geo is MultiMeshInstance3D and (geo as MultiMeshInstance3D).multimesh != null:
		mesh = (geo as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return mats
	for s in range(mesh.get_surface_count()):
		if geo.material_override != null:
			mats.append(geo.material_override)
		elif geo is MeshInstance3D:
			mats.append((geo as MeshInstance3D).get_active_material(s))
		else:
			mats.append(mesh.surface_get_material(s))
	return mats

static func _is_transparent(mat: Material) -> bool:
	if mat is BaseMaterial3D:
		var base := mat as BaseMaterial3D
		return base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or base.blend_mode != BaseMaterial3D.BLEND_MODE_MIX
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
		var code: String = (mat as ShaderMaterial).shader.code
		return code.contains("ALPHA =") or code.contains("blend_add") or code.contains("blend_mix")
	return false

# The first two named ancestors: "Player/VisualRoot", "WorldStoryManager/RegionLandmarks".
static func _source_name(geo: Node, scene: Node) -> String:
	var parts := PackedStringArray()
	var node: Node = geo
	while node != null and node != scene:
		var label: String = str(node.name)
		if label.begins_with("@"):
			label = node.get_class()
			if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
				label = (node as MeshInstance3D).mesh.get_class()
		parts.insert(0, label)
		node = node.get_parent()
	return "/".join(parts.slice(0, 3))

func _append_passes(out: PackedStringArray) -> void:
	var seen: Dictionary = scene_breakdown()
	out.append("passes: 3D %d  shadow %d  2D/HUD %d" % [
		pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE).x,
		pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW).x,
		pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS).x])
	out.append("3D est: opaque %d  transparent/VFX %d  outline %d" % [seen["opaque"], seen["transparent"], seen["outline"]])
	var rows: Array = top_sources(seen["sources"], TOP_SOURCES)
	for i in range(rows.size()):
		out.append("  %2d. %s  %d" % [i + 1, rows[i][0], rows[i][1]])

# Sampled as each region finishes, mid-fight.
func _region_passes() -> Dictionary:
	var seen: Dictionary = scene_breakdown()
	var top: Array = []
	for row in top_sources(seen["sources"], TOP_SOURCES):
		top.append("%s %d" % [row[0], row[1]])
	return {
		"draws_3d": pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE).x,
		"objects_3d": pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE).y,
		"draws_shadow": pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW).x,
		"objects_shadow": pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW).y,
		"draws_canvas": pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS).x,
		"objects_canvas": pass_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS).y,
		"est_opaque": seen["opaque"], "est_transparent": seen["transparent"], "est_outline": seen["outline"],
		"top_sources": top,
	}

static func compile_count() -> int:
	var n: int = 0
	for monitor in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
			Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(Performance.get_monitor(monitor))
	return n

# --- Benchmark ------------------------------------------------------------------

# Measuring begins `warmup` seconds after a region has finished loading.
# passes = the whole round that many times without a restart: the first shows what is slow once, the next what stays.
func start_benchmark(seconds: float = 60.0, warmup: float = 1.0, passes: int = 1) -> bool:
	var segments: Array = []
	for _pass in range(maxi(1, passes)):
		for region in range(BENCH_REGIONS):
			segments.append([region, ""])
	return _begin(segments, seconds, warmup, "bench")

# Every feature off in turn: several short windows each, in a random order, with
# "everything on" mixed in and at both ends, and a rest between regions so one
# region's heat is not billed to the next.
# order_seed < 0 = a random order (the Tab 8 button); a remote run passes a fixed one.
func start_ab(seconds: float = AB_SECONDS, warmup: float = 1.0, cooldown: float = AB_COOLDOWN, repeats: int = AB_REPEATS, order_seed: int = -1, only: PackedStringArray = PackedStringArray()) -> bool:
	_cooldown_sec = cooldown
	return _begin(ab_segments(repeats, order_seed if order_seed >= 0 else randi(), only), seconds, warmup, "ab")

# only = the features to price (keys of AB_FEATURES); empty = all.
static func ab_segments(repeats: int, order_seed: int, only: PackedStringArray = PackedStringArray()) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = order_seed
	var segments: Array = []
	for region in range(BENCH_REGIONS):
		segments.append([region, ""])
		for _rep in range(repeats):
			var variants: Array[String] = [""]
			for feature in AB_FEATURES:
				if (feature[0] != "water" or region == 2) and (only.is_empty() or only.has(str(feature[0]))):
					variants.append(str(feature[0]))
			for i in range(variants.size() - 1, 0, -1):
				var j: int = rng.randi_range(0, i)
				var held: String = variants[i]
				variants[i] = variants[j]
				variants[j] = held
			for key in variants:
				segments.append([region, key])
		segments.append([region, ""])
		if region < BENCH_REGIONS - 1:
			segments.append([region, "cooldown"])
	return segments

# The heaviest region for a long while with the governor on: one row a minute.
func start_sustained(minutes: int = SUSTAINED_MINUTES, seconds: float = 60.0) -> bool:
	var segments: Array = []
	for _minute in range(maxi(1, minutes)):
		segments.append([Calibration.REGION, "minute"])
	return _begin(segments, seconds, 0.0, "sustained")

func start_calibration(seconds: float = Calibration.SECONDS) -> bool:
	calib_pending = false
	return _begin([[Calibration.REGION, ""]], seconds, 1.0, "calib")

# True while a run measures fixed settings, so the governor must keep its hands off.
func holds_settings() -> bool:
	return bench_running and mode != "sustained"

func _begin(segments: Array, seconds: float, warmup: float, run_mode: String) -> bool:
	if bench_running or player == null or combat == null or studio == null:
		return false
	var pvp: Node = studio.fp_mod
	if pvp != null and bool(pvp.get("is_p2p_connected")):
		return false
	if studio.guest_place != "": # travelling would stand the three arenas into it, and all three rows would measure the same place
		var first: int = int(segments[0][0])
		segments = segments.filter(func(s: Array) -> bool: return int(s[0]) == first and str(s[1]) != "cooldown") \
			.map(func(s: Array) -> Array: return [studio.region_idx, s[1]])
	mode = run_mode
	ab_mode = run_mode == "ab"
	_segments = segments
	bench_seconds = seconds
	bench_warmup = warmup
	_had_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_profile:
		_profile_backup = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	var ds: Node = player.data_store
	_tuning_backup = ds.tuning.duplicate(true)
	ds.tuning["immortal_mode"] = true
	ds.tuning["auto_quality"] = false
	ds.tuning["thermal_guard_enabled"] = false
	# One view for the whole run. While the bot fights the camera never changes over, so on AUTO a run kept whatever view it happened to
	# begin in (every remote run first person, one started by hand third person) and could not be compared with the next. The player's
	# own lock counts; AUTO is measured in first person, like every result up to 2026-12-25.
	if player.view_lock() == PlayerController.ViewLock.AUTO:
		ds.tuning["cam_view_lock"] = PlayerController.ViewLock.FPP
	_region_backup = studio.region_idx
	_ai_mode_backup = combat.ai_mode
	_bench_ms.resize(BENCH_CAPACITY)
	_bench_rows = []
	_spikes = []
	_last_compiles = compile_count()
	card_visible = false
	_card_at_ms = Time.get_ticks_msec()
	bench_running = true
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_fps_backup = Engine.max_fps
	if mode == "sustained":
		studio.governor.forced = true
	else:
		studio.governor.release()
		Engine.max_fps = studio.paced(bench_cap if bench_cap > 0 else studio.panel_hz_cached)
	if mode == "calib":
		ds.tuning["quality_tier"] = Calibration.probe_tier(ds.detect_quality_tier())
		ds.tuning["render_scale"] = 1.0
		player.apply_quality_tier()
	_listen(mode == "bench")
	_enter_segment(0)
	return true

func _enter_segment(idx: int) -> void:
	var load_region: bool = idx == 0 or int(_segments[idx][0]) != int(_segments[idx - 1][0])
	_restore_feature()
	_segment = idx
	_bench_region = int(_segments[idx][0])
	# The same fight every time, so two windows differ only in what was switched off.
	seed(7000 + _bench_region)
	_bench_time = 0.0
	_bench_count = 0
	_cpu_sum = 0.0
	_gpu_sum = 0.0
	_fpp_frames = 0
	_worst.clear()
	_recent_gpu.clear()
	_piece_sums.clear()
	_part_sums.clear()
	_bot_left = 0.0
	_bot_step = 0
	_bot_label = "region start"
	_loading = load_region
	if load_region:
		_load_frames = 0
		_load_usec = Time.get_ticks_usec()
		if studio.guest_place == "":
			studio.travel_to_region(_bench_region)
		_load_parts = studio.load_parts.duplicate()
	combat.clear_story_override()
	combat.reset_duel()
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	if not _loading:
		_apply_feature()

func _place_name(region: int) -> String:
	return studio.guest_place if studio.guest_place != "" else str(studio.REGION_NAMES[region])

# The arena drawn, nothing left to bake and the shader curtain gone.
func _loaded() -> bool:
	return studio.arena_batch.settled() and not studio.shader_warmup.busy()

func _tick_benchmark(ms: float) -> void:
	# The pause menu and the dev panel stop the clock.
	if get_tree().paused or (studio.dev_panel != null and studio.dev_panel.visible):
		return
	var compiles: int = compile_count()
	var new_compiles: int = compiles - _last_compiles
	_last_compiles = compiles
	_kinds_before = _kinds_now
	_kinds_now = compile_kinds()
	_tick_first_draws()
	if _loading:
		_load_frames += 1
		if _load_frames >= 2 and _loaded():
			_loading = false
			if mode == "bench" and _segment == 0:
				_watch_first_draws()
				_watch_hidden()
			_load_ms = float(Time.get_ticks_usec() - _load_usec) / 1000.0
			_apply_feature()
		return
	_bench_time += ms / 1000.0
	if str(_segments[_segment][1]) == "cooldown":
		if _bench_time >= _cooldown_sec:
			_advance()
		return
	if _bench_time < bench_warmup:
		return
	var t: float = _bench_time - bench_warmup
	if _bench_count < BENCH_CAPACITY:
		_bench_ms[_bench_count] = ms
		_bench_count += 1
		_cpu_sum += float(script_usec) / 1000.0
		_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		_fpp_frames += 1 if player.fpp_view_active else 0
	if mode == "bench" and (_spikes.size() < SPIKE_KEEP or ms > float(_spikes[-1]["ms"])):
		keep_spike(_spikes, {
			"ms": ms, "t": t, "region": _place_name(_bench_region),
			"doing": "%s / %s / %d vfx / %d compiles%s" % [_bot_label, str(combat.last_combat_action), active_vfx_count(), new_compiles, (" [" + stall_context(ms) + "]") if ms > STALL_LOG_MS else ""]})
	if mode == "bench":
		_keep_worst(ms, t)
	if t >= bench_seconds:
		_close_segment()

func _close_segment() -> void:
	var row: Dictionary = summarize(_bench_ms, _bench_count)
	row["region"] = _place_name(_bench_region)
	row["feature"] = str(_segments[_segment][1])
	row["cpu_ms"] = _cpu_sum / maxf(1.0, float(_bench_count))
	row["gpu_ms"] = _gpu_sum / maxf(1.0, float(_bench_count))
	row["fpp_pct"] = 100.0 * float(_fpp_frames) / maxf(1.0, float(_bench_count))
	row["load_ms"] = _load_ms
	row["load_parts"] = _load_parts
	row["bake"] = studio.arena_batch.bake_origin
	row["render_scale"] = snappedf(get_viewport().scaling_3d_scale, 0.01) # Gothic Eclipse has its own on LOW
	# The draw breakdown is taken here, after the window, never inside it.
	if mode == "bench":
		row["pass"] = 1 + int(float(_segment) / float(BENCH_REGIONS if studio.guest_place == "" else 1))
		row.merge(_worst_row())
		row.merge(_region_passes())
	if mode == "sustained":
		row["cap"] = studio.governor.target_cap()
		row["scale"] = studio.governor.scale_now
		row["cheap"] = studio.governor.cheap_lod
		row["screen_hz"] = DisplayServer.screen_get_refresh_rate()
	_bench_rows.append(row)
	_advance()

func _advance() -> void:
	if _segment + 1 < _segments.size():
		_enter_segment(_segment + 1)
	else:
		_finish_benchmark()

# --- A/B switches ---------------------------------------------------------------

func _apply_feature() -> void:
	var key: String = str(_segments[_segment][1])
	if key != "":
		_off = key
		_set_feature(key, true)

func _restore_feature() -> void:
	if _off != "":
		_set_feature(_off, false)
		_off = ""

func _set_feature(key: String, off: bool) -> void:
	var ds: Node = player.data_store
	var look: Node = studio.look_director
	var mat: ShaderMaterial = ArenaCel.material(studio.region_idx)
	match key:
		"paint":
			mat.set_shader_parameter("paint_off", 1.0 if off else 0.0)
		"clouds", "hatch", "near_cut":
			look.ab_off = key if off else ""
			look.apply()
		"smear":
			ds.tuning["punch_smear_frames"] = 0.0 if off else float(_tuning_backup.get("punch_smear_frames", 1.0))
		"punch_fx":
			player.punch_fx.enabled = not off
		"guard":
			look.fx_guard.enabled = not off
		"director":
			look.set_process(not off)
		"water":
			ds.tuning["vfx_water_floor"] = false if off else bool(_tuning_backup.get("vfx_water_floor", true))
			player._push_water()
		"grade":
			ds.tuning["fx_beat_grades"] = false if off else bool(_tuning_backup.get("fx_beat_grades", true))
			if off:
				studio.director.clear_grade()
		"speed":
			ds.tuning["fx_speed_lines"] = false if off else bool(_tuning_backup.get("fx_speed_lines", true))
		"blood":
			ds.tuning["fx_blood_level"] = 0.0 if off else float(_tuning_backup.get("fx_blood_level", 1.0))
			ds.tuning["fx_slam_chunks"] = 0.0 if off else float(_tuning_backup.get("fx_slam_chunks", 8.0))
			if off:
				studio.director.impacts.clear()
		"drama":
			ds.tuning["cam_drama"] = 0.0 if off else float(_tuning_backup.get("cam_drama", 0.8))
			if off:
				studio.director.cancel_shot()
		"cooldown":
			if off:
				_off_backup = get_viewport().scaling_3d_scale
				get_viewport().scaling_3d_scale = 0.5
				Engine.max_fps = 30
			else:
				get_viewport().scaling_3d_scale = float(_off_backup)
				Engine.max_fps = studio.paced(studio.panel_hz_cached)
		"outlines":
			if off:
				_off_backup = mat.next_pass
				mat.next_pass = null
				player.set_outlines(false)
			else:
				mat.next_pass = _off_backup
				player.apply_quality_tier()
				studio.arena_batch.mark_dirty()
		"lut":
			ds.tuning["lut_grading_enabled"] = false if off else bool(_tuning_backup.get("lut_grading_enabled", true))
			studio._apply_region_lut(studio.region_idx)
		"scale":
			if off:
				_off_backup = get_viewport().scaling_3d_scale
				get_viewport().scaling_3d_scale = 0.65 if float(_off_backup) > 0.66 else 0.55
			else:
				get_viewport().scaling_3d_scale = float(_off_backup)
		"arena":
			studio.arena_batch.batch.visible = not off
		"occlude":
			ds.tuning["perf_low_occluder_fade"] = false if off else bool(_tuning_backup.get("perf_low_occluder_fade", true))
			studio._sync_perf_sliders()
		"low_cel":
			ds.tuning["perf_low_simple_cel"] = true if off else bool(_tuning_backup.get("perf_low_simple_cel", false))
			studio._sync_perf_sliders()
		"low_arena":
			ds.tuning["perf_low_arena"] = false if off else bool(_tuning_backup.get("perf_low_arena", true))
			studio._sync_perf_sliders()
		"layers":
			ds.tuning["perf_low_layers"] = 0.0 if off else float(_tuning_backup.get("perf_low_layers", 1.0))
			studio._sync_perf_sliders()

func _physics_process(delta: float) -> void:
	if not bench_running or get_tree().paused or str(_segments[_segment][1]) == "cooldown":
		return
	# A duel that ended (or a rival near death) is restarted so FX keep firing.
	if str(combat.result_state) != "":
		combat.reset_duel()
		return
	player.hp = player.max_hp
	_bot_left -= delta / maxf(0.05, Engine.time_scale)
	if _bot_left > 0.0:
		return
	_bot_left = BOT_STEP_SEC
	_bot_act(BOT_ACTIONS[_bot_step % BOT_ACTIONS.size()])
	_bot_step += 1

func _bot_act(action: String) -> void:
	var rival: Node3D = combat.primary_rival()
	if rival == null:
		return
	_bot_label = action
	var stats: Dictionary = combat.target_stats[rival]
	if float(stats["hp"]) < float(stats["max_hp"]) * 0.2:
		combat.reset_duel()
		return
	var to_rival: Vector3 = rival.global_position - player.global_position
	to_rival.y = 0.0
	if to_rival.length() > 4.0:
		player.trigger_dash(to_rival.normalized())
		_bot_label = action + " (closing)"
	player.mana = player.max_mana
	var dir: Vector2 = SWIPES[_bot_step % SWIPES.size()]
	match action:
		"tap attack":
			combat.trigger_tap_attack()
		"swipe":
			combat.trigger_fast_swipe(dir, 2400.0)
		"dash":
			player.trigger_dash(to_rival.normalized().rotated(Vector3.UP, PI * 0.5))
		"spell":
			var keys: Array = player.data_store.spell_slots.keys()
			var slot: Dictionary = player.data_store.spell_slots[keys[_bot_step % keys.size()]]
			combat._cast_matched_spell(str(slot.get("sequence", "")).to_upper().replace(" ", ""))
		"feint break":
			combat.trigger_feint_break(dir, -dir)
		"clash":
			combat.simulate_clash(true)
		"heavy parry":
			combat._perform_deflect_parry(rival, stats, true)
		"ultimate":
			combat.trigger_eclipse_awakening()
		"flame awakening":
			_toggle_flame()

func _toggle_flame() -> void:
	if studio.fp_mod != null:
		studio.fp_mod.call("toggle_flame_awakening")
		_flame_on = not _flame_on

func cancel_benchmark() -> void:
	if not bench_running:
		return
	var was_calibrating: bool = mode == "calib"
	_restore_after_benchmark()
	if was_calibrating:
		player.apply_quality_tier()
	queue_redraw()

func _restore_after_benchmark() -> void:
	_restore_feature()
	_listen(false)
	_loading = false
	bench_running = false
	randomize()
	if _flame_on:
		_toggle_flame()
	var ds: Node = player.data_store
	ds.tuning = _tuning_backup
	combat.ai_mode = _ai_mode_backup
	if studio.guest_place == "":
		studio.travel_to_region(_region_backup)
	combat.reset_duel()
	if _had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_profile_backup)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	Engine.max_fps = _fps_backup
	if studio.governor.forced:
		studio.governor.forced = false
		studio.governor.release()

# A result is worth little without what was on the screen: the two fighters, by name.
func _who() -> String:
	if int(round(player.data_store.tuning_get("fighter_model", 1.0))) == 0:
		return "box models"
	var names := PackedStringArray()
	var rival: int = combat.rival_slot_forced if combat.rival_slot_forced >= 0 else int(round(player.data_store.tuning_get("vrm_rival_model", 0.0)))
	for slot in [int(round(player.data_store.tuning_get("vrm_model", 0.0))), rival]:
		names.append(str(RosterInfo.of(slot).get("name", "sample")))
	return " / ".join(names)

func _finish_benchmark() -> void:
	if mode == "calib":
		_finish_calibration()
		return
	var ds: Node = player.data_store
	var tier: int = ds.quality_tier_index()
	bench_results = {
		"mode": mode,
		"date": Time.get_datetime_string_from_system(),
		"device": OS.get_model_name(),
		"tier": ds.tier_label(tier),
		"render_scale": get_viewport().scaling_3d_scale,
		"refresh_hz": DisplayServer.screen_get_refresh_rate(),
		"refresh_note": DisplayRefresh.report(),
		"seconds_per_region": bench_seconds,
		"cap": bench_cap,
		"build": str(studio.auto_bench.build.get("hash", "")),
		"look": "INK V2" if ds.tuning_bool("ink_v2", false) else ("INK COMIC" if ds.tuning_bool("ink_comic", false) else "CURRENT"),
		"fighters": _who(),
		"regions": _bench_rows,
		"spikes": _spikes,
	}
	_restore_after_benchmark()
	bench_path = "user://%s_%s.json" % [mode, Time.get_datetime_string_from_system().replace(":", "-")]
	var out := FileAccess.open(bench_path, FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(bench_results, "\t"))
		out.close()
	card_visible = true
	studio.hush_callouts()
	_card_at_ms = Time.get_ticks_msec()
	_hold_duel_for_card()
	queue_redraw()

# X2 item 8: the results card closes the PvP lobby first (never two modals at once) and holds the duel
# until it is dismissed; closing the card gives back only a pause this card took.
var _card_paused_tree: bool = false

func _hold_duel_for_card() -> void:
	if studio == null:
		return
	var pvp: Node = studio.fp_mod
	if pvp != null and pvp.get("pvp_modal") != null and (pvp.get("pvp_modal") as Control).visible:
		(pvp.get("pvp_modal") as Control).visible = false
	var tree := get_tree()
	if tree != null and not tree.paused and studio.has_method("_set_paused"):
		studio.call("_set_paused", true)
		_card_paused_tree = true

# --- First-launch tuning --------------------------------------------------------

func _tick_calibration_wait(ms: float) -> void:
	if get_tree().paused or studio.arena_loading() or studio.in_menu() or studio.teaching(): # a new player's first fight is his own
		_settled_for = 0.0
		return
	_settled_for += ms / 1000.0
	if _settled_for >= CALIB_SETTLE_SEC:
		start_calibration()

func _finish_calibration() -> void:
	var row: Dictionary = _bench_rows[0]
	_restore_after_benchmark()
	var ds: Node = player.data_store
	var hz: float = float(studio.panel_hz_cached)
	calib_result = Calibration.decide(float(row["gpu_ms"]), float(row["avg_fps"]), hz, ds.detect_quality_tier())
	if ds.tuning_bool("quality_user_locked", false):
		calib_result["tier"] = ds.quality_tier_index()
	else:
		ds.tuning["quality_tier"] = int(calib_result["tier"])
	ds.tuning["render_scale"] = float(calib_result["scale"])
	ds.tuning["auto_quality"] = false
	player.apply_quality_tier()
	ds.save_to_disk(player, combat)
	var record: Dictionary = calib_result.duplicate()
	record["gpu_ms"] = snappedf(float(row["gpu_ms"]), 0.01)
	record["avg_fps"] = snappedf(float(row["avg_fps"]), 0.1)
	record["date"] = Time.get_datetime_string_from_system()
	Calibration.save_record(OS.get_model_name(), record)
	studio.apply_frame_cap()
	toast("Tuned for %s: %s, %.2f, %.0f Hz" % [OS.get_model_name(), ds.tier_label(int(calib_result["tier"])),
		float(calib_result["scale"]), float(calib_result["cap"])])

# A tap during tuning: put everything back and do not ask again on this phone.
func skip_calibration() -> void:
	if not (bench_running and mode == "calib"):
		return
	cancel_benchmark()
	Calibration.save_record(OS.get_model_name(), {"skipped": true})
	toast("Tuning skipped. Tab 8 can run it later.")

func toast(text: String, seconds: float = TOAST_SEC) -> void:
	toast_text = text
	_toast_left = seconds
	queue_redraw()

func close_card() -> void:
	card_visible = false
	if _card_paused_tree:
		_card_paused_tree = false
		if get_tree() != null and get_tree().paused and studio != null and studio.has_method("_set_paused"):
			studio.call("_set_paused", false)
	queue_redraw()

static func median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array = values.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var mid: int = n >> 1
	return float(sorted[mid]) if n % 2 == 1 else (float(sorted[mid - 1]) + float(sorted[mid])) * 0.5

# The milliseconds a window is judged on: GPU time, or the frame time on a phone
# that cannot time its GPU.
static func _cost(row: Dictionary) -> float:
	var gpu: float = float(row["gpu_ms"])
	return gpu if gpu > 0.05 else 1000.0 / maxf(1.0, float(row["avg_fps"]))

# One line per feature: the median milliseconds switching it off saved in each
# region, marked "?" when the repeats or the region itself cannot be trusted.
static func ab_lines(rows: Array) -> PackedStringArray:
	var base: Dictionary = {}
	var off: Dictionary = {}
	var regions: Array = []
	for row in rows:
		var region: String = row["region"]
		if not regions.has(region):
			regions.append(region)
			base[region] = []
		if row["feature"] == "":
			base[region].append(row)
		else:
			var key: String = "%s/%s" % [row["feature"], region]
			if not off.has(key):
				off[key] = []
			off[key].append(row)
	var column := func(list: Array, key: String) -> Array:
		var values: Array = []
		for row in list:
			values.append(_cost(row) if key == "cost" else float(row[key]))
		return values
	var drifted: Dictionary = {}
	var out := PackedStringArray()
	out.append("everything on (median ms, fps, first vs last window):")
	for region in regions:
		var first: float = _cost(base[region][0])
		var drift: float = absf(_cost(base[region][-1]) - first) / maxf(0.01, first)
		drifted[region] = drift > AB_DRIFT
		out.append("   %s:  %.1f ms  %.0f fps  drift %.0f%%%s" % [region, median(column.call(base[region], "cost")),
			median(column.call(base[region], "avg_fps")), drift * 100.0, "  UNRELIABLE" if drifted[region] else ""])
	out.append("switched off:  gpu ms saved  |  cpu ms saved  (? unreliable)")
	for feature in AB_FEATURES:
		var gpu := PackedStringArray()
		var cpu := PackedStringArray()
		for region in regions:
			var list: Variant = off.get("%s/%s" % [feature[0], region])
			if list == null:
				gpu.append("-")
				cpu.append("-")
				continue
			var costs: Array = column.call(list, "cost")
			var mid: float = median(costs)
			var noisy: bool = drifted[region] or (float(costs.max()) - float(costs.min())) / maxf(0.01, mid) > AB_SPREAD
			gpu.append("%+.1f%s" % [median(column.call(base[region], "cost")) - mid, "?" if noisy else ""])
			cpu.append("%+.1f" % (median(column.call(base[region], "cpu_ms")) - median(column.call(list, "cpu_ms"))))
		out.append("   %s:  %s  |  %s" % [feature[1], " ".join(gpu), " ".join(cpu)])
	return out

static func sustained_lines(rows: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var lowest: float = 100000.0
	var changes: int = 0
	var last_cap: float = -1.0
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var cap: float = float(row["cap"])
		if last_cap > 0.0 and not is_equal_approx(cap, last_cap):
			changes += 1
		last_cap = cap
		lowest = minf(lowest, cap)
		out.append("min %2d:  fps %.0f  (1%% %.0f)  cap %.0f  scale %.2f%s  gpu %.1f  screen %.0f Hz" % [i + 1,
			float(row["avg_fps"]), float(row["low1_fps"]), cap, float(row["scale"]),
			"  cheap" if bool(row["cheap"]) else "", float(row["gpu_ms"]), float(row["screen_hz"])])
	out.append("lowest cap %.0f, cap changes %d" % [0.0 if rows.is_empty() else lowest, changes])
	return out

func card_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if bench_results.is_empty():
		return out
	var kind: String = bench_results.get("mode", "")
	var titles: Dictionary = {"ab": "A/B FEATURE COST", "sustained": "SUSTAINED", "bench": "BENCHMARK"}
	out.append("%s  %s  tier %s  scale %.2f  %.0f Hz" % [titles.get(kind, "BENCHMARK"), bench_results["device"],
		bench_results["tier"], float(bench_results["render_scale"]), float(bench_results["refresh_hz"])])
	out.append("look %s   fighters %s   build %s" % [bench_results.get("look", "?"), bench_results.get("fighters", "?"), bench_results.get("build", "?")])
	out.append("refresh: " + str(bench_results.get("refresh_note", "")))
	out.append("")
	if kind == "ab":
		out.append_array(ab_lines(bench_results["regions"]))
	elif kind == "sustained":
		out.append_array(sustained_lines(bench_results["regions"]))
	else:
		for row in bench_results["regions"]:
			out.append("%s   region load %.0f ms  (arena from %s)  first person %.0f%%" % [row["region"], float(row["load_ms"]), row["bake"], float(row["fpp_pct"])])
			out.append("   avg %.0f   1%% low %.0f   min %.0f   worst %.1f ms   cpu %.1f  gpu %.1f" % [
				float(row["avg_fps"]), float(row["low1_fps"]), float(row["min_fps"]), float(row["worst_ms"]),
				float(row["cpu_ms"]), float(row["gpu_ms"])])
			out.append("   pacing: frame time varies %.1f ms, %.1f%% of frames late" % [float(row["sd_ms"]), float(row["late_pct"])])
			out.append("   draws 3D %d  shadow %d  HUD %d  (est. opaque %d / transp %d / outline %d)" % [
				int(row["draws_3d"]), int(row["draws_shadow"]), int(row["draws_canvas"]),
				int(row["est_opaque"]), int(row["est_transparent"]), int(row["est_outline"])])
			out.append("   top: %s" % ", ".join(PackedStringArray((row["top_sources"] as Array).slice(0, 3))))
		out.append("")
		out.append("TOP SPIKES")
		for spike in bench_results["spikes"]:
			out.append("   %.1f ms  %s @ %.0f s" % [float(spike["ms"]), spike["region"], float(spike["t"])])
			out.append("      %s" % spike["doing"])
	out.append("")
	out.append("saved %s  -  tap to close" % bench_path)
	return out

# Word-wraps card lines to a pixel width so nothing is clipped at the card edge. Continuation lines
# keep the original indent plus two spaces.
func wrap_lines(src: PackedStringArray, font: Font, px: int, max_w: float) -> PackedStringArray:
	var out := PackedStringArray()
	for line in src:
		if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_w:
			out.append(line)
			continue
		var indent: String = line.substr(0, line.length() - line.lstrip(" ").length())
		var cur: String = ""
		for word in line.strip_edges().split(" ", false):
			var trial: String = word if cur == "" else cur + " " + word
			if cur != "" and font.get_string_size(indent + trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > max_w:
				out.append(indent + cur)
				indent = indent + "  " if indent.length() == line.length() - line.lstrip(" ").length() else indent
				cur = word
			else:
				cur = trial
		if cur != "":
			out.append(indent + cur)
	return out

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var vp: Vector2 = get_viewport_rect().size
	var px: int = maxi(11, int(vp.y / 48.0))
	if card_visible or lines.size() > 12:
		px = maxi(10, int(vp.y / 56.0))
	var step: float = float(px) * 1.35
	if bench_running and mode == "calib":
		_draw_tag(font, px, "tuning...  tap to skip", vp.y * 0.18)
	elif toast_text != "":
		_draw_tag(font, px, toast_text, vp.y * 0.18)
	if card_visible:
		var card_w: float = minf(vp.x - 40.0, float(px) * 36.0)
		var card: PackedStringArray = wrap_lines(card_lines(), font, px, card_w - float(px) * 2.0)
		var card_size := Vector2(card_w, minf(vp.y - 20.0, step * float(card.size() + 2)))
		var at: Vector2 = (vp - card_size) * 0.5
		draw_rect(Rect2(at, card_size), Color(0.03, 0.03, 0.04, 0.95))
		draw_rect(Rect2(at, card_size), Color(0.93, 0.91, 0.86, 0.9), false, 2.0)
		for i in range(card.size()):
			draw_string(font, at + Vector2(float(px), step * float(i + 1.5)), card[i], HORIZONTAL_ALIGNMENT_LEFT, card_size.x - float(px), px, Color(0.96, 0.94, 0.88))
		return
	# The Dev Studio has its own FPS line; the overlay would cover its tabs.
	if lines.is_empty() or (studio != null and studio.dev_panel != null and studio.dev_panel.visible):
		return
	var origin := Vector2(12.0, vp.y * 0.14)
	draw_rect(Rect2(origin, Vector2(float(px) * 24.0, step * float(lines.size()) + 10.0)), Color(0.02, 0.02, 0.03, 0.72))
	for i in range(lines.size()):
		draw_string(font, origin + Vector2(6.0, step * float(i + 1)), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.25, 0.98, 0.75))

# A small centred label near the top, clear of the health bars.
func _draw_tag(font: Font, px: int, text: String, top: float) -> void:
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + float(px) * 2.0
	var at := Vector2((get_viewport_rect().size.x - width) * 0.5, top)
	draw_rect(Rect2(at, Vector2(width, float(px) * 2.0)), Color(0.03, 0.03, 0.04, 0.85))
	draw_string(font, at + Vector2(float(px), float(px) * 1.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.96, 0.94, 0.88))
