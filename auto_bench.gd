extends Node

# Phone build check: when this build has not been measured yet, the game runs a
# short benchmark by itself once the phone has been left alone for a few seconds,
# and saves the result where the phone's sync tools find it:
#   Documents/ssz_bench/<device>_<hash>.json
# The build id comes from build_id.json (written by tools/termux/ssz-watch.sh or
# tools/export_android.sh). Without it, on a PC, or with the Tab 8 toggle off,
# nothing happens. It never starts while anything else is measuring or loading.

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

# Pure decision, so the test can lock it.
static func should_run(enabled: bool, build_hash: String, last_hash: String, idle: float, busy: bool) -> bool:
	return enabled and build_hash != "" and build_hash != last_hash and idle >= IDLE_S and not busy

static func file_name(device: String, build_hash: String) -> String:
	var safe := RegEx.new()
	safe.compile("[^A-Za-z0-9._-]+")
	return "%s_%s.json" % [safe.sub(device, "-", true), safe.sub(build_hash, "-", true)]

func setup(p_studio: Control, p_hud: Control) -> void:
	studio = p_studio
	hud = p_hud
	name = "AutoBench"
	process_mode = Node.PROCESS_MODE_ALWAYS
	build = _read_json(BUILD_ID_PATH)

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
	return hud == null or hud.bench_running or hud.calib_pending or hud.card_visible or studio.arena_loading() or get_tree().paused

func _process(delta: float) -> void:
	if hud == null:
		return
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
	var folder: String = (ANDROID_DOCUMENTS if OS.has_feature("android") else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)) + "/ssz_bench"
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
