extends RefCounted

# O1: what a short scripted fight says this phone should run at, and the record of
# it, one entry per device model. The fight itself is the benchmark runner's.

const PATH: String = "user://device_tune.json"
const SECONDS: float = 11.0       # plus 1 s of warm-up: 12 s of fight
const REGION: int = 2             # GOTHIC_ECLIPSE, the heaviest arena
const HEADROOM: float = 0.85
const HIGH_MIN_SCALE: float = 0.75
# A LOW-class phone only goes over 60 fps with this much room to spare.
const LOW_FAST_SCALE: float = 0.8
const SCALE_FLOOR: float = 0.65

# The tier and scale the test fight runs at, from the GPU's name.
static func probe_tier(detected: int) -> int:
	return 0 if detected <= 0 else 2

# gpu_ms is measured at probe_tier(detected) and scale 1.0 (0 where the phone
# cannot time its GPU). GPU time is taken to grow with the pixel count.
static func decide(gpu_ms: float, avg_fps: float, hz: float, detected: int) -> Dictionary:
	var caps: Array[float] = [hz]
	for cap in [90.0, 60.0]:
		if cap < hz - 1.0:
			caps.append(cap)
	if gpu_ms <= 0.05:
		# No GPU timer: go by the frame rate alone.
		if avg_fps >= hz * 0.95:
			return _pick(mini(probe_tier(detected), 2), 0.92 if detected > 0 else 0.75, hz)
		if avg_fps >= 57.0:
			return _pick(mini(detected, 1), 0.85 if detected > 0 else 0.65, 60.0)
		return _pick(0, SCALE_FLOOR, 60.0)
	# Slow frames with an idle GPU mean the processor sets the pace: cap to it.
	var frame_ms: float = 1000.0 / maxf(1.0, avg_fps)
	var cpu_bound: bool = gpu_ms < frame_ms * 0.7 and avg_fps < hz * 0.9
	for cap in caps:
		if cpu_bound and cap > maxf(60.0, avg_fps * 1.05):
			continue
		var fit: float = sqrt(HEADROOM * (1000.0 / cap) / gpu_ms)
		if detected <= 0:
			# A LOW-class GPU stays on LOW: only its scale and cap are chosen.
			if fit >= LOW_FAST_SCALE or cap <= 60.0:
				return _pick(0, clampf(_floor_step(fit), SCALE_FLOOR, 0.85), cap)
		elif fit >= HIGH_MIN_SCALE:
			return _pick(3 if fit >= 1.1 else 2, clampf(_floor_step(fit), HIGH_MIN_SCALE, 1.0), cap)
	# Nothing fits at HIGH even at the lowest cap.
	var slow: float = sqrt(HEADROOM * (1000.0 / 60.0) / gpu_ms)
	if slow >= SCALE_FLOOR:
		return _pick(1, _floor_step(slow), 60.0)
	return _pick(0, SCALE_FLOOR, 60.0)

static func _floor_step(scale_value: float) -> float:
	return floorf(minf(scale_value, 1.0) * 20.0 + 0.001) / 20.0

static func _pick(tier: int, scale_value: float, cap: float) -> Dictionary:
	return {"tier": tier, "scale": snappedf(scale_value, 0.01), "cap": cap}

static func records(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not (json.data is Dictionary):
		return {}
	return json.data

static func record_for(model: String, path: String = PATH) -> Dictionary:
	var entry: Variant = records(path).get(model, null)
	return entry if entry is Dictionary else {}

static func save_record(model: String, entry: Dictionary, path: String = PATH) -> void:
	var all: Dictionary = records(path)
	all[model] = entry
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(all, "\t"))
		file.close()
