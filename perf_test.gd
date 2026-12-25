extends SceneTree

# F1 gate: stats math, the 3-finger tap, the overlay text, and a shortened
# benchmark (5 s per region) that must finish without errors or leaks and leave
# the saved profile untouched. Headless draws nothing, so frame rates here prove
# the plumbing only, never the performance.
#   godot --headless --path . -s res://perf_test.gd

const PerfHud := preload("res://perf_hud.gd")
const Governor := preload("res://perf_governor.gd")
const Calibration := preload("res://calibration.gd")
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
	_check_auto_bench()
	_check_governor()
	_check_calibration_math()
	_check_ab_math()
	_check_tap()
	await _check_overlay()
	await _check_benchmark()
	_check_pacing_and_savers()
	await _check_ab()
	await _check_sustained()
	await _check_calibration()
	await _check_near_cut()
	await _check_baked()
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

# Feeds `seconds` of identical frames.
func _run(gov: Node, seconds: float, frame_ms: float, gpu_ms: float) -> void:
	for i in range(int(seconds * 1000.0 / frame_ms)):
		gov.feed(frame_ms, gpu_ms)

func _check_governor() -> void:
	var gov: Node = Governor.new()
	gov.reset(1.0, 120.0)
	_run(gov, 1.05, 8.3, 7.0)
	check(gov.scale_now >= 0.999, "frames on time and the GPU near its budget: nothing moves")
	_run(gov, 3.1, 11.0, 10.0)
	check(gov.scale_now < 0.96 and gov.scale_now >= 0.849, "late frames lower the scale, one 0.05 step a second (%.2f)" % gov.scale_now)
	_run(gov, 30.0, 11.0, 10.0)
	check(is_equal_approx(gov.scale_now, gov.scale_min), "and it stops at the floor (%.2f)" % gov.scale_now)
	_run(gov, 40.0, 17.0, 5.0)
	check(gov.cheap_lod and is_equal_approx(gov.target_cap(), 120.0), "a hot minute at the floor switches to cheap shading first")
	_run(gov, 60.5, 17.0, 5.0)
	check(is_equal_approx(gov.target_cap(), 90.0), "the next hot minute lowers the cap to 90")
	check(not gov.confirm_mode(120.0) and is_equal_approx(gov.target_cap(), 60.0), "a screen that stays at 120 Hz gets 60 instead")
	check(is_equal_approx(gov.cap_below(120.0), 60.0), "... and 90 is not offered again")
	var scale_low: float = gov.scale_now
	_run(gov, 4.0, 16.6, 4.0)
	check(gov.scale_now <= scale_low + 0.001, "a step up waits for %d calm seconds" % Governor.CALM_TICKS_UP)
	_run(gov, 4.0, 16.6, 4.0)
	check(gov.scale_now > scale_low + 0.04, "then the scale climbs (%.2f)" % gov.scale_now)
	_run(gov, 185.0, 16.6, 4.0)
	check(is_equal_approx(gov.target_cap(), 120.0), "three calm minutes give the cap back")
	_run(gov, 61.0, 17.0, 5.0)
	check(int(gov.get("_windows_to_climb")) > Governor.CALM_WINDOWS_BACK, "heating up again right after makes the next climb wait longer")
	gov.reset(1.0, 120.0)
	_run(gov, 90.0, 8.3, 7.0)
	check(is_equal_approx(gov.scale_now, 1.0) and not gov.cheap_lod and is_equal_approx(gov.target_cap(), 120.0), "a phone that keeps up is left alone")
	gov.free()

func _check_auto_bench() -> void:
	var auto: Node = studio.auto_bench
	check(auto != null and auto.get_parent() == studio, "the auto benchmark lives under DevStudio")
	check(auto.should_run(true, "abc1234", "old9999", 5.0, false), "a new build, idle 5 s: it runs")
	check(not auto.should_run(true, "abc1234", "abc1234", 60.0, false), "a build already measured: it does not")
	check(not auto.should_run(true, "abc1234", "", 4.0, false), "not before 5 s of idle")
	check(not auto.should_run(true, "abc1234", "", 9.0, true), "not while something else is measuring or loading")
	check(not auto.should_run(false, "abc1234", "", 9.0, false), "not with the Tab 8 toggle off")
	check(not auto.should_run(true, "", "", 9.0, false), "not without a build id")
	check(auto.file_name("Redmi Note 10/Pro", "ab c") == "Redmi-Note-10-Pro_ab-c.json", "the file name is safe: %s" % auto.file_name("Redmi Note 10/Pro", "ab c"))
	check(CombatData.TUNING_BOOLS.has("perf_auto_bench") and studio.tuning_section_of("perf_auto_bench") == 3, "the toggle sits under AUDIO & PERF")
	check(not auto._enabled(), "nothing starts on a PC without SSZ_AUTO_BENCH")
	var remote: Dictionary = auto.parse_remote(PackedStringArray(["ssz_bench", "tier=LOW", "mode=bench", "seconds=7", "seed=42"]))
	check(int(remote["tier"]) == 0 and remote["mode"] == "bench" and is_equal_approx(float(remote["seconds"]), 7.0) and int(remote["seed"]) == 42, "remote launch words parse: %s" % str(remote))
	var bare: Dictionary = auto.parse_remote(PackedStringArray(["ssz_bench"]))
	check(int(bare["tier"]) == -1 and bare["mode"] == "ab" and float(bare["seconds"]) < 0.0, "a bare ssz_bench keeps the tier and takes A/B; the sliders fill the rest")
	var dressed: Dictionary = auto.parse_remote(PackedStringArray(["ssz_bench", "mode=bench", "set=ink_v2:1+tonemap_linear:0+ic2_strokes:3.5+nonsense:1", "cap=40\n"]))
	check(dressed["set"] == {"ink_v2": true, "tonemap_linear": false, "ic2_strokes": 3.5} and dressed["cap"] == 40 and bare["set"].is_empty() and bare["cap"] == 0, "a run can ask for a look and a frame limit; unknown names are dropped (%s)" % str(dressed["set"]))
	check(auto.parse_remote(PackedStringArray(["tier=LOW"])).is_empty(), "without ssz_bench nothing is requested")
	check(int(auto.parse_remote(PackedStringArray(["ssz_bench", "tier=2"]))["tier"]) == 2, "a numeric tier works")
	# Trailing newline bug (remote_bench.sh writes the args file with echo): the last word must still parse.
	var nl: Dictionary = auto.parse_remote(PackedStringArray(["ssz_bench", "tier=LOW", "mode=bench\n"]))
	check(nl["mode"] == "bench" and int(nl["tier"]) == 0, "a trailing newline on the last word still parses: %s" % str(nl))
	var crlf: Dictionary = auto.parse_remote(PackedStringArray(["ssz_bench", "mode=bench\r\n"]))
	check(crlf["mode"] == "bench", "a CRLF ending parses too")
	var args_file := FileAccess.open(auto.REMOTE_ARGS_PATH, FileAccess.WRITE)
	args_file.store_string("ssz_bench tier=LOW mode=bench\n")
	args_file.close()
	var from_file: Dictionary = auto._read_remote_request()
	check(from_file.get("mode", "") == "bench" and int(from_file.get("tier", -1)) == 0 and not FileAccess.file_exists(auto.REMOTE_ARGS_PATH), "the args file written with echo (trailing newline) gives mode=bench and is deleted: %s" % str(from_file))
	check(CombatData.TUNING_SPEC.has("perf_remote_seconds") and CombatData.TUNING_DEFAULTS.has("perf_remote_seed") and studio.tuning_section_of("perf_remote_start_s") == 3, "remote bench sliders sit under AUDIO & PERF")

func _check_calibration_math() -> void:
	var fast: Dictionary = Calibration.decide(5.3, 119.0, 120.0, 2)
	check(int(fast["tier"]) == 3 and is_equal_approx(fast["scale"], 1.0) and is_equal_approx(fast["cap"], 120.0), "5.3 ms on a 120 Hz flagship: ULTRA, 1.0, 120 (%s)" % str(fast))
	var mid: Dictionary = Calibration.decide(13.0, 70.0, 120.0, 2)
	check(int(mid["tier"]) == 2 and is_equal_approx(mid["cap"], 90.0) and float(mid["scale"]) >= 0.75, "13 ms: HIGH at 90 (%s)" % str(mid))
	var low: Dictionary = Calibration.decide(16.0, 52.0, 120.0, 0)
	check(int(low["tier"]) == 0 and is_equal_approx(low["cap"], 60.0) and float(low["scale"]) >= 0.65 and float(low["scale"]) <= 0.85, "a LOW-class GPU stays on LOW (%s)" % str(low))
	var heavy: Dictionary = Calibration.decide(60.0, 16.0, 120.0, 2)
	check(int(heavy["tier"]) == 0 and is_equal_approx(heavy["cap"], 60.0), "hopelessly slow: LOW at 60")
	var blind: Dictionary = Calibration.decide(0.0, 59.0, 120.0, 1)
	check(is_equal_approx(blind["cap"], 60.0), "with no GPU timer the frame rate decides (%s)" % str(blind))
	var cpu: Dictionary = Calibration.decide(3.0, 62.0, 120.0, 2)
	check(is_equal_approx(cpu["cap"], 60.0), "slow frames with an idle GPU cap to what is reached (%s)" % str(cpu))
	var path: String = "user://device_tune_test.json"
	Calibration.save_record("Test Phone", {"cap": 90.0}, path)
	Calibration.save_record("Other Phone", {"cap": 60.0}, path)
	check(is_equal_approx(float(Calibration.record_for("Test Phone", path).get("cap", 0.0)), 90.0) and Calibration.record_for("None", path).is_empty(), "one tuning record per device model")
	DirAccess.remove_absolute(path)

func _check_ab_math() -> void:
	var order_a: Array = PerfHud.ab_segments(3, 11)
	var order_b: Array = PerfHud.ab_segments(3, 12)
	check(order_a != order_b and order_a.size() == order_b.size(), "the A/B order is random")
	var counts: Dictionary = {}
	for seg in order_a:
		if int(seg[0]) == 0:
			counts[seg[1]] = int(counts.get(seg[1], 0)) + 1
	check(int(counts["clouds"]) == 3 and int(counts[""]) == 5 and int(counts["cooldown"]) == 1, "each feature three times, baselines mixed in and at both ends, a rest after")
	var rows: Array = []
	var row := func(feature: String, gpu: float) -> Dictionary:
		return {"region": "A", "feature": feature, "gpu_ms": gpu, "cpu_ms": 1.0, "avg_fps": 100.0}
	rows.append(row.call("", 5.0))
	for gpu in [4.0, 4.1, 4.0]:
		rows.append(row.call("hatch", gpu))
	for gpu in [3.0, 4.6, 4.0]:
		rows.append(row.call("clouds", gpu))
	rows.append(row.call("", 5.0))
	var text: String = "\n".join(PerfHud.ab_lines(rows))
	check(text.contains("hatching:  +1.0  |"), "steady repeats report the median saving")
	check(text.contains("sky clouds:  +1.0?"), "scattered repeats are marked unreliable")
	rows[-1]["gpu_ms"] = 6.0
	check("\n".join(PerfHud.ab_lines(rows)).contains("UNRELIABLE"), "a region that drifted over 10% is marked too")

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

# Everything the impact layer still has in the air.
func _callouts(vfx: Node) -> int:
	var n: int = vfx.comic_layer.active_bursts() + int(vfx.comic_layer.word_t > 0.0) + int(vfx.screen_slash.timer > 0.0)
	for left in vfx.comic_layer.ring_t:
		n += int(left > 0.0)
	return n

func _check_benchmark() -> void:
	var tuning_before: Dictionary = player.data_store.tuning.duplicate(true)
	var profile_before := FileAccess.get_file_as_bytes(CombatData.SAVE_PATH) if FileAccess.file_exists(CombatData.SAVE_PATH) else PackedByteArray()
	var region_before: int = studio.region_idx
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	player.data_store.tuning["cam_view_lock"] = 0.0
	tuning_before = player.data_store.tuning.duplicate(true)
	player.fpp_view_active = false # as after a fight at a distance: the run may not keep the view it finds
	check(hud.start_benchmark(SECONDS, 0.5), "the benchmark starts")
	check(not hud.start_benchmark(SECONDS, 0.5), "a second start is refused")
	var regions_seen: Dictionary = {}
	var actions: Dictionary = {}
	var until: int = Time.get_ticks_msec() + 90000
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
	check(rows.all(func(r: Dictionary) -> bool: return float(r["fpp_pct"]) > 95.0), "AUTO is measured in one view, first person, whatever the run began in (%s)" % str(rows.map(func(r: Dictionary) -> int: return int(r["fpp_pct"]))))
	for row in rows:
		check(int(row["frames"]) > 0 and float(row["avg_fps"]) > 0.0 and float(row["min_fps"]) <= float(row["avg_fps"]), "%s has a sane result" % row["region"])
		check(float(row["load_ms"]) > 0.0 and float(row["cpu_ms"]) > 0.0 and (row["load_parts"] as Dictionary).has("props"), "%s reports its load (%.0f ms) and script time (%.2f ms)" % [row["region"], row["load_ms"], row["cpu_ms"]])
	for row in rows:
		var worst: Array = row["worst"]
		check(worst.size() == mini(20, int(row["frames"])) and float(worst[0]["ms"]) >= float(worst[-1]["ms"]) and absf(float(worst[0]["ms"]) - float(row["worst_ms"])) < 0.02, "%s keeps its slowest frames, slowest first (%d)" % [row["region"], worst.size()])
		var off: float = 0.0
		for frame in worst:
			var sum: float = 0.0
			for piece in hud.PIECES:
				sum += float(frame[piece])
			off = maxf(off, absf(sum - float(frame["ms"])))
		check(off < 0.5, "the pieces of a slow frame add up to its length (off by %.2f ms at most)" % off)
		check(int(row["pass"]) == 1 and (row["typical"] as Dictionary).size() == hud.PIECES.size() and (worst[0]["parts"] as Dictionary).has("player physics") or int(worst[0]["ticks"]) == 0, "and say what an ordinary frame costs")
	check(not hud.StallLog.on, "the log stops with the run")
	var spikes: Array = hud.bench_results.get("spikes", [])
	check(spikes.size() == 3 and not str(spikes[0]["doing"]).is_empty(), "three spikes, each saying what was happening")
	hud._kinds_before = [0, 0, 1, 0, 0] as Array[int]
	hud._kinds_now = [0, 0, 2, 0, 0] as Array[int]
	hud._first_drawn = PackedStringArray(["Cracks (wall_crack)"])
	var why: String = hud.stall_context(150.0)
	check("surface compile x1" in why and "first drawn: Cracks (wall_crack)" in why and "render cpu" in why, "a stall names the compile kind and what was drawn first (%s)" % why)
	hud._first_drawn = PackedStringArray()
	check(FileAccess.file_exists(hud.bench_path), "the run is saved as " + hud.bench_path)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(hud.bench_path))
	check(parsed is Dictionary and (parsed as Dictionary).has("regions"), "the saved JSON parses")
	DirAccess.remove_absolute(hud.bench_path)
	check("\n".join(hud.card_lines()).contains("TOP SPIKES"), "the card lists the spikes")
	var shown: String = "\n".join(hud.card_lines())
	check(shown.contains("look " + ("INK V2" if player.data_store.tuning_bool("ink_v2", false) else "")) and shown.contains("fighters " + hud._who()) and hud._who() != "" and hud.bench_results.has("build"), "the card names the look, both fighters and the build (%s, %s)" % [hud.bench_results.get("look"), hud._who()])
	await process_frame
	await process_frame
	check(player.dash_vfx.result_suppressed, "no hit word or spark stands frozen over the card")
	var profile_after := FileAccess.get_file_as_bytes(CombatData.SAVE_PATH) if FileAccess.file_exists(CombatData.SAVE_PATH) else PackedByteArray()
	check(profile_after == profile_before, "the saved profile is untouched")
	check(player.data_store.tuning.hash() == tuning_before.hash(), "live tuning is restored")
	check(studio.region_idx == region_before, "the starting region is restored")
	var wrap_font: Font = ThemeDB.fallback_font
	var wrapped: PackedStringArray = hud.wrap_lines(hud.card_lines(), wrap_font, 12, 300.0)
	var widest: float = 0.0
	for wl in wrapped:
		widest = maxf(widest, wrap_font.get_string_size(wl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	check(wrapped.size() >= hud.card_lines().size() and widest <= 300.0 + 40.0, "card lines wrap to the card width instead of clipping")
	check(get_root().get_tree().paused, "the results card holds the duel")
	hud.close_card()
	check(not hud.card_visible and not get_root().get_tree().paused, "the card closes and the duel resumes")
	# The lobby closes before the card opens, and a pause the card did not take is left alone.
	var pvp_node: Node = studio.fp_mod
	pvp_node.pvp_modal.visible = true
	hud._hold_duel_for_card()
	check(not pvp_node.pvp_modal.visible, "opening the benchmark card closes the PvP lobby first")
	hud.close_card()
	get_root().get_tree().paused = false
	# A frame made slow on purpose has to be the slowest, blamed on the right piece, with what happened in it.
	check(hud.start_benchmark(SECONDS, 0.5), "a run with a staged stall starts")
	await wait(1.4)
	var t0: int = Time.get_ticks_usec()
	OS.delay_msec(70)
	hud.StallLog.add("staged part", t0)
	hud.StallLog.used("sound", "staged")
	hud.StallLog.text("\u00c6\u00d8", 77)
	var extra := Node3D.new()
	extra.name = "StagedNode"
	root.add_child(extra)
	await process_frame
	await process_frame
	var slowest: Dictionary = hud._worst[0]
	check(float(slowest["ms"]) > 65.0 and float((slowest["parts"] as Dictionary).get("staged part", 0.0)) > 65.0, "a staged stall of 70 ms is the slowest frame (%.0f ms) and names its part" % float(slowest["ms"]))
	var told: String = "; ".join(slowest["events"])
	check("first sound staged" in told and "new letters" in told and "StagedNode" in told, "with the first sound, the new letters and the new node (%s)" % told)
	extra.free()
	hud.cancel_benchmark()
	# A parry on the very last frame: its word, sparks and ring may not freeze over the card, and none may come while it is open.
	check(hud.start_benchmark(SECONDS, 0.5), "a run for the late parry starts")
	await wait(0.6)
	var vfx: Node = player.dash_vfx
	vfx.trigger_parry_shockwave(player.global_position, 1.4)
	vfx.flash_impact_word("CLANNG!", player.global_position)
	vfx.trigger_screen_slash(player.global_position, -35.0, 1.2)
	check(vfx.comic_layer.word_t > 0.0 and vfx.comic_layer.active_bursts() > 0, "the late parry shows its word and its sparks")
	hud._finish_benchmark()
	check(_callouts(vfx) == 0 and not vfx.slash_layer.visible, "the card opens without them, in the same frame")
	vfx.trigger_parry_shockwave(player.global_position, 1.4)
	vfx.flash_impact_word("CLANNG!", player.global_position)
	vfx.trigger_screen_slash(player.global_position, -35.0, 1.2)
	await process_frame
	await process_frame
	check(hud.card_visible and _callouts(vfx) == 0, "and no new one comes while it is open")
	hud.close_card()
	await process_frame
	await process_frame
	check(vfx.slash_layer.visible and _callouts(vfx) == 0, "after the card they are back, without the old ones")
	DirAccess.remove_absolute(hud.bench_path)
	# Cancel path, with the player's own view lock on: that view is measured.
	player.data_store.tuning["cam_view_lock"] = 1.0
	tuning_before = player.data_store.tuning.duplicate(true)
	check(hud.start_benchmark(SECONDS, 0.5), "a new run can start")
	await wait(1.0)
	check(player.view_lock() == 1 and not player.fpp_view_active, "the player's own third-person lock is measured as it is")
	hud.cancel_benchmark()
	check(not hud.bench_running and not hud.card_visible and player.data_store.tuning.hash() == tuning_before.hash(), "cancel restores tuning and shows no card")
	player.data_store.tuning["cam_view_lock"] = 0.0
	await wait(1.0)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans_after <= orphans_before, "no new orphan nodes (%d -> %d)" % [orphans_before, orphans_after])

# Every switch must come back off: the card is worthless if one leaks into the next.
# Item k: the FPS cap lives in the profile, the vsync-only rule, and the LOW savers act only on LOW and undo cleanly.
func _check_pacing_and_savers() -> void:
	var ds: Node = player.data_store
	var backup: Dictionary = ds.tuning.duplicate(true)
	var cap_before: int = Engine.max_fps
	check(studio.pace_cap(120, 120, true) == 0 and studio.pace_cap(60, 120, true) == 60 and studio.pace_cap(120, 120, false) == 120, "vsync-only drops the engine limiter at the screen rate and nowhere else")
	studio._sync_perf_sliders()
	ds.tuning["perf_fps_cap"] = 1.0
	studio._sync_perf_sliders()
	check(studio.fps_mode_idx == 1 and Engine.max_fps == 60 and is_equal_approx(studio.user_cap_hz(), 60.0), "the cap slider caps at 60 at once")
	ds.tuning["perf_fps_cap"] = 2.0
	studio._sync_perf_sliders()
	check(Engine.max_fps == 90 and is_equal_approx(studio.user_cap_hz(), 90.0), "90 is offered")
	studio.refused_90 = true
	check(is_equal_approx(studio.user_cap_hz(), 60.0), "a screen that refuses 90 falls back to 60")
	studio.refused_90 = false
	# F1: steady 40, only where the screen's rate is a multiple of it.
	check(studio.cap_fits(40, 120) and studio.cap_fits(40, 240) and not studio.cap_fits(40, 60) and not studio.cap_fits(40, 90) and studio.cap_fits(60, 90), "40 is offered on 120 Hz screens, not on 60 or 90")
	var panel_before: int = studio.panel_hz_cached
	studio.panel_hz_cached = 120
	ds.tuning["perf_fps_cap"] = 5.0
	studio._sync_perf_sliders()
	check(Engine.max_fps == 40 and is_equal_approx(studio.user_cap_hz(), 40.0) and studio._fps_text() == "40 Hz", "steady 40 caps at 40 on a 120 Hz screen")
	var steps: Array[int] = [studio.FPS_CAPS[studio.fps_mode_idx]]
	for i in range(6):
		studio._cycle_fps()
		steps.append(studio.FPS_CAPS[studio.fps_mode_idx])
	check(steps == [40, 60, 90, 120, 165, 0, 40], "the FPS row steps screen rate, 40, 60, 90, 120, 165 (%s)" % str(steps))
	studio.panel_hz_cached = 60
	check(is_equal_approx(studio.user_cap_hz(), 60.0), "a saved 40 on a 60 Hz screen runs at the screen's rate")
	ds.tuning["perf_fps_cap"] = 0.0
	studio._cycle_fps()
	check(studio.fps_mode_idx == 1, "and there the row skips it")
	studio.panel_hz_cached = panel_before
	# F1: Gothic Eclipse, the slowest arena, renders smaller on LOW; nothing else does.
	ds.tuning["perf_fps_cap"] = 0.0
	ds.tuning["auto_quality"] = false
	var scales := PackedStringArray()
	for setting in [[0, true], [0, false], [2, true]]:
		ds.tuning["quality_tier"] = setting[0]
		ds.tuning["render_scale"] = float(ds.tier_profile(setting[0])["scale"])
		ds.tuning["low_scale_055"] = setting[1]
		studio._sync_perf_sliders()
		for region in [0, 1, 2]:
			studio.travel_to_region(region)
			scales.append("%.2f" % root.scaling_3d_scale)
	check(" ".join(scales) == "0.65 0.65 0.55 0.65 0.65 0.65 0.92 0.92 0.92", "0.55 in Gothic Eclipse on LOW only, and the switch turns it off (%s)" % " ".join(scales))
	ds.tuning["quality_tier"] = 0
	ds.tuning["render_scale"] = 0.65
	ds.tuning["low_scale_055"] = true
	check(is_equal_approx(player.base_render_scale(), 0.55), "the governor starts from the same number")
	studio.travel_to_region(0)
	ds.tuning["quality_tier"] = 0
	ds.tuning["perf_low_occluder_fade"] = false
	ds.tuning["perf_low_simple_cel"] = true
	ds.tuning["perf_low_layers"] = 0.0
	studio._sync_perf_sliders()
	var arena: ShaderMaterial = preload("res://arena_cel.gd").material(studio.region_idx)
	var cel: String = player.anime_mat.shader.code
	check(not arena.shader.code.contains("discard;"), "LOW without the occluder fade has no discard in the arena shader")
	check(not cel.contains("texture(matcap_tex") and not cel.contains("texture(tone_ramp") and cel.contains("hit_flash.a > 0.001"), "simple shading compiles the ramp and gloss out and keeps the hit flash")
	check(arena.shader.code.contains("v_low_lit") and arena.shader.code.contains("low_grade_view(mix") and not arena.shader.code.contains("dFdx"), "LOW wears the cheap arena shader")
	ds.tuning["perf_low_arena"] = false
	studio._sync_perf_sliders()
	check(not arena.shader.code.contains("v_low_lit") and arena.shader.code.contains("dFdx"), "perf_low_arena off gives LOW the full arena shader")
	check(PerfHud.ab_segments(1, 1, PackedStringArray(["low_arena"])).size() == 3 * 4 + 2, "an A/B run can price one feature alone")
	check(ds.low_layer_share() == 0.0 and not studio.look_director.shafts._slab.visible, "layers 0 hides the light shafts")
	ds.tuning["quality_tier"] = 2
	studio._sync_perf_sliders()
	check(not arena.shader.code.contains("v_low_lit"), "HIGH keeps the full arena shader")
	check(arena.shader.code.contains("discard;") and player.anime_mat.shader.code.contains("texture(matcap_tex") and ds.low_layer_share() == 1.0 and studio.look_director.shafts._slab.visible, "HIGH ignores the LOW savers")
	ds.tuning = backup
	studio._sync_perf_sliders()
	studio.apply_frame_cap()
	check(Engine.max_fps == cap_before, "the cap is back")

func _check_ab() -> void:
	var tuning_before: int = player.data_store.tuning.hash()
	var scale_before: float = root.scaling_3d_scale
	check(hud.start_ab(0.3, 0.1, 0.2, 1), "the A/B run starts")
	var until: int = Time.get_ticks_msec() + 90000
	while hud.bench_running and Time.get_ticks_msec() < until:
		await process_frame
	var rows: Array = hud.bench_results.get("regions", [])
	var per_region: int = PerfHud.AB_FEATURES.size() + 2
	check(hud.bench_results.get("mode", "") == "ab" and rows.size() == per_region * 3 + 1, "one window per feature per region, baselines mixed in and at both ends (%d)" % rows.size())
	var card: String = "\n".join(hud.card_lines())
	for feature in PerfHud.AB_FEATURES:
		check(card.contains(feature[1]), "the card prices: %s" % feature[1])
	DirAccess.remove_absolute(hud.bench_path)
	hud.close_card()
	var mat: ShaderMaterial = preload("res://arena_cel.gd").material(studio.region_idx)
	check(player.data_store.tuning.hash() == tuning_before and is_equal_approx(root.scaling_3d_scale, scale_before), "tuning and render scale are restored")
	check(mat.next_pass != null and player.anime_mat.next_pass != null and studio.arena_batch.batch.visible, "outlines and the arena are back")
	check(studio.look_director.is_processing() and studio.look_director.fx_guard.enabled and player.punch_fx.enabled and studio.look_director.ab_off == "", "look director, guard and punch FX are back")

func _check_sustained() -> void:
	var tuning_before: int = player.data_store.tuning.hash()
	var cap_before: int = Engine.max_fps
	check(hud.start_sustained(2, 1.5), "the sustained test starts")
	await wait(1.0)
	check(studio.governor.active and player.scale_override > 0.0, "with the governor running")
	var until: int = Time.get_ticks_msec() + 60000
	while hud.bench_running and Time.get_ticks_msec() < until:
		await process_frame
	var card: String = "\n".join(hud.card_lines())
	check(card.contains("min  1:") and card.contains("min  2:") and card.contains("lowest cap"), "one line a minute on its card")
	DirAccess.remove_absolute(hud.bench_path)
	hud.close_card()
	await wait(0.2)
	check(not studio.governor.active and player.scale_override == 0.0 and Engine.max_fps == cap_before, "the governor lets go afterwards")
	check(player.data_store.tuning.hash() == tuning_before, "and tuning is untouched")

func _check_calibration() -> void:
	var profile := FileAccess.get_file_as_bytes(CombatData.SAVE_PATH) if FileAccess.file_exists(CombatData.SAVE_PATH) else PackedByteArray()
	var had_tune: bool = FileAccess.file_exists(Calibration.PATH)
	var tune_bytes := FileAccess.get_file_as_bytes(Calibration.PATH) if had_tune else PackedByteArray()
	var tuning: Dictionary = player.data_store.tuning.duplicate(true)
	check(hud.start_calibration(1.0), "the tuning fight starts")
	await wait(0.5)
	check(hud.mode == "calib" and hud.lines.is_empty(), "it shows only its own small tag")
	var until: int = Time.get_ticks_msec() + 30000
	while hud.bench_running and Time.get_ticks_msec() < until:
		await process_frame
	var model: String = OS.get_model_name()
	check(not Calibration.record_for(model).is_empty() and hud.toast_text.begins_with("Tuned for "), "a result is saved for this model and announced (%s)" % hud.toast_text)
	check(not hud.card_visible, "without a results card")
	check(is_equal_approx(player.data_store.tuning_get("render_scale"), float(hud.calib_result["scale"])), "the chosen scale is applied")
	check(hud.start_calibration(5.0), "it can run again")
	await wait(0.8)
	hud.skip_calibration()
	check(not hud.bench_running and bool(Calibration.record_for(model).get("skipped", false)), "a tap skips it and it does not ask again")
	# Put this PC's own settings back.
	player.data_store.tuning = tuning
	player.apply_quality_tier()
	if had_tune:
		var file := FileAccess.open(Calibration.PATH, FileAccess.WRITE)
		file.store_buffer(tune_bytes)
		file.close()
	else:
		DirAccess.remove_absolute(Calibration.PATH)
	if not profile.is_empty():
		var out := FileAccess.open(CombatData.SAVE_PATH, FileAccess.WRITE)
		out.store_buffer(profile)
		out.close()
	studio.apply_frame_cap()
	hud.toast("")

func _check_near_cut() -> void:
	# Earlier runs can end with the rival close enough for first person.
	player.data_store.tuning["cam_view_lock"] = 1
	# Asked of the game's own hero: the ink line of a converted fighter cuts its back away with a discard, on purpose. It used to be asked of
	# whichever fighter the save of this computer had chosen.
	player.data_store.tuning["fighter_model"] = 0.0
	player.swap_custom_model("res://models/hero.glb")
	await wait(1.5)
	var has_discard := func() -> bool:
		for node in player.custom_model_root.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			for s in range(mi.get_surface_override_material_count()):
				var mat := mi.get_surface_override_material(s) as ShaderMaterial
				while mat != null:
					if mat.shader.code.contains("discard"):
						return true
					mat = mat.next_pass as ShaderMaterial
		return false
	check(not has_discard.call(), "third person: no fighter material contains discard")
	player.data_store.tuning["cam_view_lock"] = 2
	await wait(1.5)
	check(player.fpp_view_active and has_discard.call(), "first person swaps in the near-cut materials")
	player.data_store.tuning["cam_view_lock"] = 1
	await wait(1.5)
	check(not player.fpp_view_active and not has_discard.call(), "and third person swaps them back out")

func _check_baked() -> void:
	var arena: Node = studio.arena_batch
	for region in range(3):
		studio.travel_to_region(region)
		await wait(0.2)
		check(arena.bake_origin in ["file", "memory"] and arena.settled(), "region %d loads its committed bake (%s)" % [region, arena.bake_origin])
	# Blocks you build are merged apart, so the committed bakes stay valid.
	var key: int = arena.current_key()
	var rebuilt: int = arena.rebuild_count
	player.dash_vfx.spawn_arena_block("GOTHIC_PILLAR", Vector3(6.0, 0.0, 6.0), 0.0, true)
	await wait(0.2)
	check(arena.current_key() == key and arena.rebuild_count == rebuilt and arena.user_batch.mesh != null, "a player-built block draws in its own small batch and re-bakes nothing")
	player.dash_vfx.remove_nearest_block(Vector3(6.0, 0.0, 6.0), 1.5)
	await wait(0.2)
	# A look edit is the one thing that may re-bake, in slices.
	var baked: int = arena.bake_count
	arena.sliced = true
	arena.use_files = false
	arena.set_paint(Vector3(0.3, 0.8, 0.2).normalized(), arena.floor_pattern)
	await process_frame
	await process_frame
	var spread: bool = arena.baking()
	var frames: int = 0
	while arena.baking() and frames < 2000:
		await process_frame
		frames += 1
	check(spread and arena.bake_count == baked + 1 and arena.bake_origin == "runtime", "a new sun re-paints over several frames (%d more)" % frames)
	arena.sliced = false
	arena.use_files = true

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
