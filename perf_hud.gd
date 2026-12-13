extends Control

# F1: performance overlay + one-tap benchmark. A child of DevStudio, so it draws
# in the existing HUD (no CanvasLayer). Frame times come from the wall clock, never
# from delta, so hitstop and slow-mo cannot flatter the numbers. The text is
# rebuilt at 4 Hz; between rebuilds the overlay costs one array write a frame.
# The benchmark bot only calls the same entry points a player's input does, and
# puts the saved profile back exactly as it found it.

const REFRESH_SEC: float = 0.25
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
		return {"frames": 0, "avg_fps": 0.0, "low1_fps": 0.0, "min_fps": 0.0, "worst_ms": 0.0}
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
	return {
		"frames": n,
		"avg_fps": 1000.0 * float(n) / maxf(0.001, total),
		"low1_fps": 1000.0 * float(slow_n) / maxf(0.001, slow),
		"min_fps": 1000.0 / maxf(0.001, worst),
		"worst_ms": worst,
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

func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var ms: float = float(now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	if ms <= 0.0:
		return
	_history[_history_head] = ms
	_history_head = (_history_head + 1) % HISTORY
	_history_count = mini(_history_count + 1, HISTORY)
	if bench_running:
		_tick_benchmark(ms)
	if not (overlay_on() or bench_running):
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
	var last_ms: float = _history[(_history_head - 1 + HISTORY) % HISTORY]
	var recent: Dictionary = summarize(_history, _history_count)
	out.append("FPS %.0f  1s %.0f  1%% low %.0f" % [1000.0 / maxf(0.001, last_ms), _recent_fps(1000.0), float(recent["low1_fps"])])
	var gpu: float = RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	out.append("frame %.1f ms  cpu %.1f  phys %.1f  gpu %s" % [
		last_ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, _or_na(gpu, "%.1f")])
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
	out.append("display %s" % _or_na(DisplayServer.screen_get_refresh_rate(), "%.0f Hz"))
	if bench_running:
		out.append("BENCH region %d/%d  %.0f/%.0f s  (3-finger tap cancels)" % [
			_bench_region + 1, BENCH_REGIONS, maxf(0.0, _bench_time - bench_warmup), bench_seconds])
	return out

# --- Benchmark ------------------------------------------------------------------

func start_benchmark(seconds: float = 60.0, warmup: float = 2.0) -> bool:
	if bench_running or player == null or combat == null or studio == null:
		return false
	var pvp: Node = studio.fp_mod
	if pvp != null and bool(pvp.get("is_p2p_connected")):
		return false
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
	_region_backup = studio.region_idx
	_ai_mode_backup = combat.ai_mode
	_bench_ms.resize(BENCH_CAPACITY)
	_bench_rows = []
	_spikes = []
	card_visible = false
	bench_running = true
	_enter_region(0)
	return true

func _enter_region(idx: int) -> void:
	_bench_region = idx
	_bench_time = 0.0
	_bench_count = 0
	_bot_left = 0.0
	_bot_step = 0
	_bot_label = "region start"
	studio.travel_to_region(idx)
	combat.clear_story_override()
	combat.reset_duel()
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL

func _tick_benchmark(ms: float) -> void:
	# The pause menu and the dev panel stop the clock.
	if get_tree().paused or (studio.dev_panel != null and studio.dev_panel.visible):
		return
	_bench_time += ms / 1000.0
	if _bench_time < bench_warmup:
		return
	var t: float = _bench_time - bench_warmup
	if _bench_count < BENCH_CAPACITY:
		_bench_ms[_bench_count] = ms
		_bench_count += 1
	if _spikes.size() < SPIKE_KEEP or ms > float(_spikes[-1]["ms"]):
		keep_spike(_spikes, {
			"ms": ms, "t": t, "region": studio.REGION_NAMES[_bench_region],
			"doing": "%s / %s / %d vfx" % [_bot_label, str(combat.last_combat_action), active_vfx_count()]})
	if t >= bench_seconds:
		var row: Dictionary = summarize(_bench_ms, _bench_count)
		row["region"] = studio.REGION_NAMES[_bench_region]
		_bench_rows.append(row)
		if _bench_region + 1 < BENCH_REGIONS:
			_enter_region(_bench_region + 1)
		else:
			_finish_benchmark()

func _physics_process(delta: float) -> void:
	if not bench_running or get_tree().paused:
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
	_restore_after_benchmark()
	queue_redraw()

func _restore_after_benchmark() -> void:
	bench_running = false
	if _flame_on:
		_toggle_flame()
	var ds: Node = player.data_store
	ds.tuning = _tuning_backup
	combat.ai_mode = _ai_mode_backup
	studio.travel_to_region(_region_backup)
	combat.reset_duel()
	if _had_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_profile_backup)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)

func _finish_benchmark() -> void:
	var ds: Node = player.data_store
	var tier: int = ds.quality_tier_index()
	bench_results = {
		"date": Time.get_datetime_string_from_system(),
		"device": OS.get_model_name(),
		"tier": ds.tier_label(tier),
		"render_scale": get_viewport().scaling_3d_scale,
		"refresh_hz": DisplayServer.screen_get_refresh_rate(),
		"seconds_per_region": bench_seconds,
		"regions": _bench_rows,
		"spikes": _spikes,
	}
	_restore_after_benchmark()
	bench_path = "user://bench_%s.json" % Time.get_datetime_string_from_system().replace(":", "-")
	var out := FileAccess.open(bench_path, FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(bench_results, "\t"))
		out.close()
	card_visible = true
	_card_at_ms = Time.get_ticks_msec()
	queue_redraw()

func close_card() -> void:
	card_visible = false
	queue_redraw()

func card_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if bench_results.is_empty():
		return out
	out.append("BENCHMARK  %s  tier %s  scale %.2f" % [bench_results["device"], bench_results["tier"], float(bench_results["render_scale"])])
	out.append("")
	for row in bench_results["regions"]:
		out.append("%s" % row["region"])
		out.append("   avg %.0f   1%% low %.0f   min %.0f   worst %.1f ms" % [
			float(row["avg_fps"]), float(row["low1_fps"]), float(row["min_fps"]), float(row["worst_ms"])])
	out.append("")
	out.append("TOP SPIKES")
	for spike in bench_results["spikes"]:
		out.append("   %.1f ms  %s @ %.0f s" % [float(spike["ms"]), spike["region"], float(spike["t"])])
		out.append("      %s" % spike["doing"])
	out.append("")
	out.append("saved %s  -  tap to close" % bench_path)
	return out

func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var vp: Vector2 = get_viewport_rect().size
	var px: int = maxi(11, int(vp.y / 48.0))
	var step: float = float(px) * 1.35
	if card_visible:
		var card: PackedStringArray = card_lines()
		var card_size := Vector2(minf(vp.x - 40.0, float(px) * 36.0), minf(vp.y - 20.0, step * float(card.size() + 2)))
		var at: Vector2 = (vp - card_size) * 0.5
		draw_rect(Rect2(at, card_size), Color(0.03, 0.03, 0.04, 0.95))
		draw_rect(Rect2(at, card_size), Color(0.93, 0.91, 0.86, 0.9), false, 2.0)
		for i in range(card.size()):
			draw_string(font, at + Vector2(float(px), step * float(i + 1.5)), card[i], HORIZONTAL_ALIGNMENT_LEFT, card_size.x - float(px), px, Color(0.96, 0.94, 0.88))
		return
	# The Dev Studio has its own FPS line; the overlay would cover its tabs.
	if lines.is_empty() or (studio != null and studio.dev_panel != null and studio.dev_panel.visible):
		return
	var origin := Vector2(12.0, vp.y * 0.22)
	draw_rect(Rect2(origin, Vector2(float(px) * 24.0, step * float(lines.size()) + 10.0)), Color(0.02, 0.02, 0.03, 0.72))
	for i in range(lines.size()):
		draw_string(font, origin + Vector2(6.0, step * float(i + 1)), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.25, 0.98, 0.75))
