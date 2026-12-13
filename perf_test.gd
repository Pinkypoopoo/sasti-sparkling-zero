extends SceneTree

# F1 gate: stats math, the 3-finger tap, the overlay text, and a shortened
# benchmark (5 s per region) that must finish without errors or leaks and leave
# the saved profile untouched. Headless draws nothing, so frame rates here prove
# the plumbing only, never the performance.
#   godot --headless --path . -s res://perf_test.gd

const PerfHud := preload("res://perf_hud.gd")
const SECONDS: float = 5.0

class ErrorTrap extends Logger:
	var hits: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		hits.append("%s:%d %s() %s %s" % [file, line, function, code, rationale])

var scene_node: Node = null
var player: Node3D = null
var studio: Control = null
var combat: Node = null
var hud: Control = null
var failures: Array[String] = []
var trap := ErrorTrap.new()
var _suite_profile := PackedByteArray()
var _had_suite_profile: bool = false

func _initialize() -> void:
	OS.add_logger(trap)
	_had_suite_profile = FileAccess.file_exists(CombatData.SAVE_PATH)
	if _had_suite_profile:
		_suite_profile = FileAccess.get_file_as_bytes(CombatData.SAVE_PATH)
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

func _main() -> void:
	await wait(1.0)
	player = scene_node.get_node("Player")
	studio = scene_node.get_node("DevStudio")
	combat = scene_node.get_node("CombatManager")
	hud = studio.perf_hud
	check(hud != null and hud.get_parent() == studio, "the perf HUD lives under DevStudio (no new CanvasLayer)")
	if hud == null:
		_finish()
		return
	_check_math()
	_check_tap()
	await _check_overlay()
	await _check_benchmark()
	_finish()

func _check_math() -> void:
	var ms := PackedFloat32Array()
	ms.resize(100)
	ms.fill(10.0)
	ms[50] = 100.0
	var r: Dictionary = PerfHud.summarize(ms, 100)
	check(is_equal_approx(r["worst_ms"], 100.0) and is_equal_approx(r["min_fps"], 10.0), "worst frame and min FPS come from the slowest frame")
	check(is_equal_approx(r["low1_fps"], 10.0), "1%% low of 100 frames is the slowest one (%.1f)" % r["low1_fps"])
	check(absf(float(r["avg_fps"]) - 1000.0 / 10.9) < 0.01, "average FPS is frames over time")
	check(int(PerfHud.summarize(ms, 0)["frames"]) == 0, "an empty run summarizes to zero")
	var spikes: Array = []
	for i in range(8):
		PerfHud.keep_spike(spikes, {"ms": 20.0 + i, "t": float(i), "region": "A", "doing": ""})
	PerfHud.keep_spike(spikes, {"ms": 99.0, "t": 7.1, "region": "A", "doing": ""})
	check(spikes.size() == 3 and is_equal_approx(spikes[0]["ms"], 99.0), "the three slowest spikes are kept, worst first")
	check(is_equal_approx(spikes[1]["ms"], 26.0), "one hitch cannot take two places")

func _check_tap() -> void:
	var fire := func(times: Array, lift: int, drag_px: float) -> bool:
		var done: bool = false
		for i in range(times.size()):
			hud.feed_touch(i, true, Vector2(100.0 * i, 0.0), times[i])
		for i in range(times.size()):
			done = hud.feed_touch(i, false, Vector2(100.0 * i + drag_px, 0.0), lift) or done
		return done
	check(fire.call([1000, 1040, 1090], 1200, 0.0), "three fingers landing and lifting quickly toggle")
	check(not fire.call([2000, 2200, 2210], 2240, 0.0), "move + attack + jump pressed apart do not")
	check(not fire.call([3000, 3010, 3020], 3600, 0.0), "three held fingers do not")
	check(not fire.call([4000, 4010, 4020], 4100, 80.0), "three dragging fingers do not")
	check(not fire.call([5000, 5010], 5100, 0.0), "a two-finger tap does not")
	check(not fire.call([6000, 6010, 6020, 6030], 6100, 0.0), "a four-finger tap does not")

func _check_overlay() -> void:
	check(not hud.overlay_on() and hud.lines.is_empty(), "the overlay is off by default")
	hud.toggle_overlay()
	await wait(0.6)
	var text: String = "\n".join(hud.lines)
	for token in ["FPS", "1s", "1% low", "frame", "cpu", "phys", "gpu", "draws", "objects", "prims", "vram", "static", "nodes", "orphans", "vfx", "tier", "scale", "thermal", "display"]:
		check(text.contains(token), "overlay reports %s" % token)
	hud.toggle_overlay()
	await wait(0.1)
	check(hud.lines.is_empty(), "toggling off clears it")
	check(studio.tuning_section_of("perf_overlay") == 3, "perf_ knobs sit under AUDIO & PERF")

func _check_benchmark() -> void:
	var tuning_before: Dictionary = player.data_store.tuning.duplicate(true)
	var profile_before := FileAccess.get_file_as_bytes(CombatData.SAVE_PATH) if FileAccess.file_exists(CombatData.SAVE_PATH) else PackedByteArray()
	var region_before: int = studio.region_idx
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(hud.start_benchmark(SECONDS, 0.5), "the benchmark starts")
	check(not hud.start_benchmark(SECONDS, 0.5), "a second start is refused")
	var regions_seen: Dictionary = {}
	var actions: Dictionary = {}
	var until: int = Time.get_ticks_msec() + 60000
	while hud.bench_running and Time.get_ticks_msec() < until:
		regions_seen[studio.region_idx] = true
		actions[str(hud._bot_label).get_slice(" (", 0)] = true
		await process_frame
	check(not hud.bench_running and hud.card_visible, "the benchmark finishes on its results card")
	check(regions_seen.size() == 3, "all three regions were fought (%d)" % regions_seen.size())
	for action in ["tap attack", "swipe", "dash", "spell", "clash", "ultimate"]:
		check(actions.has(action), "the bot used: %s" % action)
	var rows: Array = hud.bench_results.get("regions", [])
	check(rows.size() == 3, "one result row per region")
	for row in rows:
		check(int(row["frames"]) > 0 and float(row["avg_fps"]) > 0.0 and float(row["min_fps"]) <= float(row["avg_fps"]), "%s has a sane result" % row["region"])
	var spikes: Array = hud.bench_results.get("spikes", [])
	check(spikes.size() == 3 and not str(spikes[0]["doing"]).is_empty(), "three spikes, each saying what was happening")
	check(FileAccess.file_exists(hud.bench_path), "the run is saved as " + hud.bench_path)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(hud.bench_path))
	check(parsed is Dictionary and (parsed as Dictionary).has("regions"), "the saved JSON parses")
	DirAccess.remove_absolute(hud.bench_path)
	check("\n".join(hud.card_lines()).contains("TOP SPIKES"), "the card lists the spikes")
	var profile_after := FileAccess.get_file_as_bytes(CombatData.SAVE_PATH) if FileAccess.file_exists(CombatData.SAVE_PATH) else PackedByteArray()
	check(profile_after == profile_before, "the saved profile is untouched")
	check(player.data_store.tuning.hash() == tuning_before.hash(), "live tuning is restored")
	check(studio.region_idx == region_before, "the starting region is restored")
	hud.close_card()
	check(not hud.card_visible, "the card closes")
	# Cancel path.
	check(hud.start_benchmark(SECONDS, 0.5), "a new run can start")
	await wait(1.0)
	hud.cancel_benchmark()
	check(not hud.bench_running and not hud.card_visible and player.data_store.tuning.hash() == tuning_before.hash(), "cancel restores tuning and shows no card")
	await wait(1.0)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans_after <= orphans_before, "no new orphan nodes (%d -> %d)" % [orphans_before, orphans_after])

func _finish() -> void:
	Engine.time_scale = 1.0
	scene_node.queue_free()
	await wait(0.3)
	if _had_suite_profile:
		var file := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(_suite_profile)
		file.close()
	elif FileAccess.file_exists(CombatData.SAVE_PATH):
		DirAccess.remove_absolute(CombatData.SAVE_PATH)
	for hit in trap.hits:
		print("  ENGINE " + hit)
	if failures.is_empty() and trap.hits.is_empty():
		print("PERF_TEST_PASS")
		quit(0)
	else:
		print("PERF_TEST_FAIL: %d assertion(s), %d engine error(s)/warning(s)" % [failures.size(), trap.hits.size()])
		quit(1)
