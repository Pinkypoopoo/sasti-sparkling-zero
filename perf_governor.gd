extends Node

# O2 + O3: keeps the frame rate on a slow or hot phone. It watches the real frame
# interval as well as the GPU time, because a throttled phone can miss frames with
# the GPU "under budget". It moves, in this order: 3D render scale (every second),
# then cheap sky and floor shading, then the frame cap (both judged over a minute).
# It climbs back slowly, and slower again each time climbing back fails. It never
# changes the quality tier and never writes to the saved profile.

const DisplayRefresh := preload("res://display_refresh.gd")

const SCALE_STEP: float = 0.05
const TICK_SEC: float = 1.0
const WINDOW_SEC: float = 60.0
const OVER_GPU: float = 0.92          # of the frame budget
const TARGET_GPU: float = 0.85        # a step up must still fit inside this
const OVER_FRAME: float = 1.07
const LATE_FRAME: float = 1.5
const HOT_LATE_SHARE: float = 0.05
const CALM_LATE_SHARE: float = 0.01
const CALM_TICKS_UP: int = 5
const CALM_WINDOWS_BACK: int = 3
const WOBBLE_SEC: float = 10.0
const MODE_WAIT_SEC: float = 2.0
const CAPS: Array[float] = [120.0, 90.0, 60.0]

var player: Node3D = null
var studio: Control = null
# True while the governor owns the scale, cap and cheap-shading switch.
var active: bool = false
# The sustained test turns it on wherever it runs, PC included.
var forced: bool = false

var scale_min: float = 0.6
var scale_max: float = 1.0
var scale_now: float = 1.0
var cheap_lod: bool = false
# What the player or the calibration asked for, and the heat limit under it (0 = none).
var ceiling_hz: float = 60.0
var cap_limit: float = 0.0
var refuses_90: bool = false

var _clock: float = 0.0
var _tick_time: float = 0.0
var _tick_frames: int = 0
var _tick_ms: float = 0.0
var _tick_gpu: float = 0.0
var _win_time: float = 0.0
var _win_frames: int = 0
var _win_ms: float = 0.0
var _win_late: int = 0
var _calm_ticks: int = 0
var _ticks_to_step_up: int = CALM_TICKS_UP
var _last_up_at: float = -1000.0
var _calm_windows: int = 0
var _windows_to_climb: int = CALM_WINDOWS_BACK
var _last_climb_at: float = -100000.0
var _mode_wait: float = 0.0
var _last_usec: int = 0
var _seen_render_scale: float = -1.0

func reset(start_scale: float, ceiling: float) -> void:
	scale_now = clampf(start_scale, scale_min, scale_max)
	ceiling_hz = maxf(30.0, ceiling)
	cap_limit = 0.0
	cheap_lod = false
	_ticks_to_step_up = CALM_TICKS_UP
	_windows_to_climb = CALM_WINDOWS_BACK
	_last_up_at = -1000.0
	_last_climb_at = -100000.0
	_mode_wait = 0.0
	clear_samples()

func clear_samples() -> void:
	_tick_time = 0.0
	_tick_frames = 0
	_tick_ms = 0.0
	_tick_gpu = 0.0
	_clear_window()
	_calm_ticks = 0
	_calm_windows = 0

# A new cap is judged on frames drawn under it, not on the ones before.
func _clear_window() -> void:
	_win_time = 0.0
	_win_frames = 0
	_win_ms = 0.0
	_win_late = 0

func target_cap() -> float:
	return minf(ceiling_hz, cap_limit) if cap_limit > 0.0 else ceiling_hz

# The next cap under `from`, or 0 when there is none.
func cap_below(from: float) -> float:
	for cap in CAPS:
		if cap < from - 1.0 and not (refuses_90 and is_equal_approx(cap, 90.0)):
			return cap
	return 0.0

# The next cap over `from`, or 0 meaning "back to the ceiling".
func cap_above(from: float) -> float:
	for i in range(CAPS.size() - 1, -1, -1):
		var cap: float = CAPS[i]
		if cap > from + 1.0 and cap < ceiling_hz - 1.0 and not (refuses_90 and is_equal_approx(cap, 90.0)):
			return cap
	return 0.0

# One frame's numbers. gpu_ms is 0 where the phone cannot time its GPU.
func feed(frame_ms: float, gpu_ms: float) -> void:
	var dt: float = frame_ms / 1000.0
	var budget: float = 1000.0 / target_cap()
	_clock += dt
	_tick_time += dt
	_tick_frames += 1
	_tick_ms += frame_ms
	_tick_gpu += gpu_ms
	_win_time += dt
	_win_frames += 1
	_win_ms += frame_ms
	_win_late += 1 if frame_ms > budget * LATE_FRAME else 0
	if _tick_time >= TICK_SEC:
		_second(budget, _tick_ms / float(_tick_frames), _tick_gpu / float(_tick_frames))
		_tick_time = 0.0
		_tick_frames = 0
		_tick_ms = 0.0
		_tick_gpu = 0.0
	if _win_time >= WINDOW_SEC:
		_minute(budget, _win_ms / float(_win_frames), float(_win_late) / float(_win_frames))
		_clear_window()

func _second(budget: float, frame_ms: float, gpu_ms: float) -> void:
	if frame_ms > budget * OVER_FRAME or gpu_ms > budget * OVER_GPU:
		_calm_ticks = 0
		if scale_now > scale_min + 0.001:
			scale_now = maxf(scale_min, scale_now - SCALE_STEP)
			# A step up that had to be undone at once: wait longer next time.
			if _clock - _last_up_at < WOBBLE_SEC:
				_ticks_to_step_up = mini(_ticks_to_step_up * 2, 60)
		return
	var next: float = minf(scale_max, scale_now + SCALE_STEP)
	var predicted: float = gpu_ms * pow(next / maxf(0.01, scale_now), 2.0)
	if next <= scale_now + 0.001 or predicted > budget * TARGET_GPU:
		_calm_ticks = 0
		return
	_calm_ticks += 1
	if _calm_ticks >= _ticks_to_step_up:
		_calm_ticks = 0
		scale_now = next
		_last_up_at = _clock

func _minute(budget: float, frame_ms: float, late_share: float) -> void:
	if frame_ms > budget * OVER_FRAME or late_share > HOT_LATE_SHARE:
		_calm_windows = 0
		if _clock - _last_climb_at < WINDOW_SEC * 2.0:
			_windows_to_climb = mini(_windows_to_climb * 2, 24)
		_step_down()
	elif frame_ms <= budget * 1.03 and late_share < CALM_LATE_SHARE:
		_calm_windows += 1
		if _calm_windows >= _windows_to_climb:
			_calm_windows = 0
			_step_up()
	else:
		_calm_windows = 0

func _step_down() -> void:
	if scale_now > scale_min + 0.001:
		scale_now = maxf(scale_min, scale_now - SCALE_STEP)
	elif not cheap_lod:
		cheap_lod = true
	else:
		var cap: float = cap_below(target_cap())
		if cap > 0.0:
			_set_cap(cap)

func _step_up() -> void:
	if cap_limit > 0.0:
		_last_climb_at = _clock
		_set_cap(cap_above(cap_limit))
	elif cheap_lod:
		_last_climb_at = _clock
		cheap_lod = false

func _set_cap(cap: float) -> void:
	cap_limit = cap
	_clear_window()
	# 90 only counts if Android really switches the screen; 60 and 120 need no check.
	_mode_wait = MODE_WAIT_SEC if is_equal_approx(cap, 90.0) else 0.0
	_ask_screen(target_cap())

func _ask_screen(hz: float) -> void:
	if is_inside_tree():
		var ask_max: bool = player != null and player.data_store != null and player.data_store.tuning_bool("display_request_max", true)
		DisplayRefresh.request(DisplayRefresh.HIGHEST if ((ask_max and not is_equal_approx(hz, 90.0)) or hz >= ceiling_hz - 1.0) else hz)

# Call after asking for 90 Hz: false means the screen stayed put and 60 is used.
func confirm_mode(screen_hz: float) -> bool:
	_mode_wait = 0.0
	if not is_equal_approx(cap_limit, 90.0) or absf(screen_hz - 90.0) <= 5.0:
		return true
	refuses_90 = true
	cap_limit = 60.0
	_clear_window()
	_ask_screen(60.0)
	return false

func overlay_text() -> String:
	if not active:
		return "adapt off"
	return "adapt scale %.2f  cap %.0f  cheap %s" % [scale_now, target_cap(), "on" if cheap_lod else "off"]

# --- Live ---------------------------------------------------------------------

func _should_run() -> bool:
	if player == null or player.data_store == null:
		return false
	if forced:
		return true
	return DisplayServer.get_name() != "headless" and OS.has_feature("mobile") \
		and player.data_store.tuning_bool("perf_governor_enabled", true)

func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var ms: float = float(now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	if studio == null or player == null or player.data_store == null:
		return
	# A benchmark measures pinned settings; a pause or a loading hitch is not heat.
	var held: bool = get_tree().paused or (studio.perf_hud != null and studio.perf_hud.holds_settings())
	if not _should_run() or (held and not forced):
		if active:
			release()
		return
	var ds: Node = player.data_store
	# The tier's scale, or the smaller one an arena asks for (Gothic Eclipse on LOW): then the floor follows it down.
	var chosen: float = player.base_render_scale()
	scale_min = minf(ds.tuning_get("perf_scale_min", 0.6), chosen)
	scale_max = maxf(scale_min, ds.tuning_get("perf_scale_max", 1.0))
	var ceiling: float = studio.user_cap_hz()
	if not active:
		active = true
		_seen_render_scale = chosen
		reset(chosen, ceiling)
	elif not is_equal_approx(chosen, _seen_render_scale) or not is_equal_approx(ceiling, ceiling_hz):
		# The player moved the scale or the cap: start again from their number.
		_seen_render_scale = chosen
		reset(chosen, ceiling)
	if get_tree().paused or ms <= 0.0 or ms > 500.0 or studio.arena_loading():
		clear_samples()
		return
	if _mode_wait > 0.0:
		_mode_wait -= ms / 1000.0
		if _mode_wait <= 0.0:
			confirm_mode(DisplayRefresh.current_hz())
	feed(ms, RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	_apply()

func _apply() -> void:
	var vp: Viewport = get_viewport()
	if not is_equal_approx(vp.scaling_3d_scale, scale_now):
		vp.scaling_3d_scale = scale_now
	player.scale_override = scale_now
	var cap: int = studio.paced(int(round(target_cap())))
	if Engine.max_fps != cap:
		Engine.max_fps = cap
	if player.lod_override != cheap_lod:
		player.lod_override = cheap_lod
		player.push_perf_lod()

func release() -> void:
	if not active:
		return
	active = false
	player.scale_override = 0.0
	player.lod_override = false
	player.apply_quality_tier()
	studio.apply_frame_cap()
