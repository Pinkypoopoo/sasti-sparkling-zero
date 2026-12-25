extends Node

# Phone build check: when this build has not been measured yet, the game runs a
# short benchmark by itself once the phone has been left alone for a few seconds,
# and saves the result where the phone's sync tools find it:
#   Documents/ssz_bench/<device>_<hash>.json
# The build id comes from build_id.json (written by tools/termux/ssz-watch.sh or
# tools/export_android.sh). Without it, on a PC, or with the Tab 8 toggle off,
# nothing happens. It never starts while anything else is measuring or loading.

const Device := preload("res://device.gd")
const IDLE_S: float = 5.0
const SECONDS_PER_REGION: float = 20.0
const BUILD_ID_PATH: String = "res://build_id.json"
const STATE_PATH: String = "user://auto_bench.json"
const ANDROID_DOCUMENTS: String = "/storage/emulated/0/Documents"

var studio: Control = null
var hud: Control = null
var build: Dictionary = {}
var idle_s: float = 0.0
var running: bool = false
var last_saved_path: String = ""

# Remote run (tools/remote_bench.sh over Wi-Fi ADB). The launch line carries user
# args after "--" (ssz_bench tier=LOW mode=ab seconds=5 seed=7000); a file
# user://remote_bench.args with the same words is read too. Missing values come from
# the Tab 8 sliders perf_remote_*. The result goes to user://remote_bench.json.
const REMOTE_ARGS_PATH: String = "user://remote_bench.args"
const REMOTE_RESULT_PATH: String = "user://remote_bench.json"
const TIER_NAMES: Dictionary = {"LOW": 0, "MID": 1, "HIGH": 2, "ULTRA": 3}
var remote: Dictionary = {}
var remote_wait_s: float = 0.0
var remote_tier_before: int = -1
var _set_before: Dictionary = {}
var _remote_checked: bool = false
var _remote_ran: bool = false

# Pure decision, so the test can lock it.
static func should_run(enabled: bool, build_hash: String, last_hash: String, idle: float, busy: bool) -> bool:
	return enabled and build_hash != "" and build_hash != last_hash and idle >= IDLE_S and not busy

static func file_name(device: String, build_hash: String) -> String:
	var safe := RegEx.new()
	safe.compile("[^A-Za-z0-9._-]+")
	return "%s_%s.json" % [safe.sub(device, "-", true), safe.sub(build_hash, "-", true)]

# An iPad app sees only its own folder; the Files app shows it.
static func save_dir() -> String:
	if Device.ios():
		return "user://ssz_bench"
	return (ANDROID_DOCUMENTS if OS.has_feature("android") else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)) + "/ssz_bench"

func setup(p_studio: Control, p_hud: Control) -> void:
	studio = p_studio
	hud = p_hud
	name = "AutoBench"
	process_mode = Node.PROCESS_MODE_ALWAYS
	build = _read_json(BUILD_ID_PATH)

# "ssz_bench tier=LOW mode=ab seconds=5 seed=7000" -> {tier, mode, seconds, seed}; {} without "ssz_bench".
# Values left out stay -1 / "" so the caller fills them from the sliders.
static func parse_remote(raw_args: PackedStringArray) -> Dictionary:
	# Words may carry a trailing newline / CR (a file written with echo): strip every word, drop empties.
	var args := PackedStringArray()
	for raw in raw_args:
		var clean: String = raw.strip_edges()
		if clean != "":
			args.append(clean)
	if not args.has("ssz_bench"):
		return {}
	var out: Dictionary = {"tier": -1, "mode": "ab", "seconds": -1.0, "seed": -1, "only": PackedStringArray(), "set": {}, "cap": 0, "passes": 1}
	for word in args:
		var kv: PackedStringArray = word.split("=", true, 1)
		if kv.size() != 2:
			continue
		var value: String = kv[1]
		match kv[0]:
			"tier":
				out["tier"] = int(TIER_NAMES.get(value.to_upper(), int(value) if value.is_valid_int() else -1))
			"mode":
				out["mode"] = "bench" if value == "bench" else "ab"
			"only":
				out["only"] = value.split("+", false) # A/B: price these features only
			"set": # Tab 8 values for this run only: set=ink_v2:1+ic2_rim_px:0
				for pair in value.split("+", false):
					var key: String = pair.get_slice(":", 0)
					if CombatData.TUNING_BOOLS.has(key):
						out["set"][key] = pair.get_slice(":", 1) == "1"
					elif CombatData.TUNING_SPEC.has(key):
						out["set"][key] = pair.get_slice(":", 1).to_float()
			"cap": # frame rate limit for this run; 0 = the screen's rate
				out["cap"] = maxi(0, int(value)) if value.is_valid_int() else 0
			"passes": # every arena this many times in one go: what is slow only the first time, and what stays
				out["passes"] = clampi(int(value), 1, 5) if value.is_valid_int() else 1
			"seconds":
				out["seconds"] = value.to_float()
			"seed":
				out["seed"] = int(value) if value.is_valid_int() else -1
	return out

func _read_remote_request() -> Dictionary:
	var words: PackedStringArray = OS.get_cmdline_user_args()
	if FileAccess.file_exists(REMOTE_ARGS_PATH):
		words = FileAccess.get_file_as_string(REMOTE_ARGS_PATH).strip_edges().split(" ", false)
		DirAccess.remove_absolute(REMOTE_ARGS_PATH)
	return parse_remote(words)

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

func _enabled() -> bool:
	var ds: Node = studio.player.data_store if studio != null and studio.player != null else null
	if ds == null or not ds.tuning_bool("perf_auto_bench", true):
		return false
	# Phones only, unless asked for on a PC (SSZ_AUTO_BENCH=1).
	return (OS.has_feature("mobile") or OS.get_environment("SSZ_AUTO_BENCH") == "1") and DisplayServer.get_name() != "headless"

func _input(_event: InputEvent) -> void:
	idle_s = 0.0

func _busy() -> bool:
	return hud == null or hud.bench_running or hud.calib_pending or hud.card_visible or studio.arena_loading() or get_tree().paused or studio.in_menu() or studio.teaching() or (studio.auto_pvp != null and studio.auto_pvp.busy()) # a lesson waits for the player as long as he likes

func _ds() -> Node:
	return studio.player.data_store if studio != null and studio.player != null else null

func _remote_tick(delta: float) -> void:
	if running:
		if not hud.bench_running:
			running = false
			_remote_finish()
		return
	remote_wait_s += delta
	var ds: Node = _ds()
	if ds == null or remote_wait_s < float(ds.tuning.get("perf_remote_start_s", 6.0)) or _busy():
		return
	var tier: int = int(remote["tier"])
	var seconds: float = float(remote["seconds"]) if float(remote["seconds"]) > 0.0 else float(ds.tuning.get("perf_remote_seconds", 5.0))
	var order_seed: int = int(remote["seed"]) if int(remote["seed"]) >= 0 else int(ds.tuning.get("perf_remote_seed", 7000.0))
	remote_tier_before = ds.quality_tier_index()
	_set_before = {}
	for key in remote.get("set", {}):
		_set_before[key] = ds.tuning.get(key, CombatData.TUNING_DEFAULTS.get(key))
		ds.tuning[key] = remote["set"][key]
	if not _set_before.is_empty():
		studio.look_director.apply()
	hud.bench_cap = int(remote.get("cap", 0))
	if tier >= 0:
		ds.tuning["quality_tier"] = tier
		ds.tuning["render_scale"] = float(ds.tier_profile(tier)["scale"])
		studio.player.apply_quality_tier()
	var started: bool = hud.start_benchmark(seconds, 1.5, int(remote.get("passes", 1))) if remote["mode"] == "bench" else hud.start_ab(seconds, 1.0, 20.0, 3 if (remote["only"] as PackedStringArray).is_empty() else 5, order_seed, remote["only"])
	if started:
		running = true
		print("REMOTE_BENCH_START mode=%s tier=%s seconds=%.0f seed=%d" % [remote["mode"], ds.tier_label(ds.quality_tier_index()), seconds, order_seed])
	else:
		print("REMOTE_BENCH_FAILED could not start (PvP link or another run)")
		remote = {}

func _remote_finish() -> void:
	var ds: Node = _ds()
	var report: Dictionary = {"build": build, "request": remote, "result": hud.bench_results}
	var out := FileAccess.open(REMOTE_RESULT_PATH, FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(report, "\t"))
		out.close()
	print("REMOTE_BENCH_DONE ", ProjectSettings.globalize_path(REMOTE_RESULT_PATH))
	# The run switched tier (and look, and limit) for its own sake: give the phone its own back.
	hud.bench_cap = 0
	if ds != null and not _set_before.is_empty():
		for key in _set_before:
			ds.tuning[key] = _set_before[key]
		studio.look_director.apply()
	if ds != null and remote_tier_before >= 0:
		ds.tuning["quality_tier"] = remote_tier_before
		ds.tuning["render_scale"] = float(ds.tier_profile(remote_tier_before)["scale"])
		studio.player.apply_quality_tier()
	remote = {}

func _process(delta: float) -> void:
	if hud == null:
		return
	if remote.is_empty() and not _remote_checked:
		_remote_checked = true
		if DisplayServer.get_name() != "headless":
			remote = _read_remote_request()
			_remote_ran = not remote.is_empty()
	if not remote.is_empty():
		_remote_tick(delta)
		return
	if _remote_ran:
		return # a remote run asked for exactly one measurement
	if running:
		if not hud.bench_running:
			running = false
			_save()
		return
	idle_s += delta
	var last: String = str(_read_json(STATE_PATH).get("hash", ""))
	if should_run(_enabled(), str(build.get("hash", "")), last, idle_s, _busy()):
		if hud.start_benchmark(SECONDS_PER_REGION, 1.5):
			running = true
			hud.toast("auto benchmark for build %s (touch to stop)" % str(build["hash"]), 4.0)

func _save() -> void:
	var rows: Array = hud.bench_results.get("regions", [])
	# A run the player cancelled leaves nothing worth keeping, and must not count as done.
	if rows.size() < hud.BENCH_REGIONS:
		return
	var report: Dictionary = {"build": build, "result": hud.bench_results}
	var folder: String = save_dir()
	var path: String = "%s/%s" % [folder, file_name(OS.get_model_name(), str(build["hash"]))]
	DirAccess.make_dir_recursive_absolute(folder)
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		# No shared storage permission: keep it in the app folder so it is not lost.
		path = "user://" + file_name(OS.get_model_name(), str(build["hash"]))
		out = FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return
	out.store_string(JSON.stringify(report, "\t"))
	out.close()
	last_saved_path = path
	var state := FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if state != null:
		state.store_string(JSON.stringify({"hash": build["hash"]}))
		state.close()
	hud.toast("saved %s" % path.get_file(), 5.0)
