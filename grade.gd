extends RefCounted

# Beat grades are data: data/grades/<name>.json, edited in Tab 5 and saved to
# user://grades/ (res:// is read-only on a phone). moments.json says which fight
# moment uses which grade, for how long, and which camera shot goes with it.

const RES_DIR: String = "res://data/grades"
const COLOR_KEYS: Array[String] = ["lo", "mid", "hi", "rim", "tint"]
# Editor rows: [key, min, max, step, label].
const SPEC: Array = [
	["strength", 0.0, 1.0, 0.05, "Grade strength"], ["pivot", 0.05, 0.7, 0.01, "Brightness the mid colour sits at"],
	["white", 0.3, 1.0, 0.01, "Brightness the highlight sits at"], ["contrast", -0.3, 1.0, 0.05, "Contrast"],
	["crush", 0.0, 0.3, 0.01, "Shadow crush (bigger, harder shadows)"], ["mono", 0.0, 1.0, 0.05, "Drain to grey"],
	["accent_keep", 0.0, 1.0, 0.05, "Strong colours keep their hue"], ["rim_boost", 0.0, 1.0, 0.05, "Rim: brighter and thinner"],
	["vignette", 0.0, 1.0, 0.05, "Dark screen edges"], ["grain", 0.0, 1.0, 0.05, "Film grain (12 fps, off on LOW)"],
]
const DEFAULTS: Dictionary = {
	"strength": 1.0, "pivot": 0.35, "white": 0.85, "contrast": 0.0, "crush": 0.05, "mono": 0.0,
	"accent_keep": 0.2, "rim_boost": 0.4, "vignette": 0.4, "grain": 0.0,
	"lo": "#000000", "mid": "#777777", "hi": "#ffffff", "rim": "#ffffff", "tint": "#ffffff",
}

static var user_dir: String = "user://grades"
static var _cache: Dictionary = {}
static var _moments: Dictionary = {}
static var _shots: Dictionary = {}

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

static func use_scratch_dir() -> void:
	user_dir = "user://grades_headless"
	var dir := DirAccess.open(user_dir)
	if dir != null:
		for file in dir.get_files():
			dir.remove(file)
	_cache.clear()
	_moments.clear()
	_shots.clear()

static func names() -> Array[String]:
	var found: Array[String] = []
	for dir_path in [RES_DIR, user_dir]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for file in dir.get_files():
			var grade_name: String = file.get_basename()
			if file.ends_with(".json") and grade_name != "moments" and grade_name != "shots" and not found.has(grade_name):
				found.append(grade_name)
	found.sort()
	return found

# The live dictionary of a grade: shared, so edits show at once. Empty = no such grade.
static func load_grade(grade_name: String) -> Dictionary:
	if not _cache.has(grade_name):
		var grade: Dictionary = _read("%s/%s.json" % [RES_DIR, grade_name])
		grade.merge(_read("%s/%s.json" % [user_dir, grade_name]), true)
		if not grade.is_empty():
			grade.merge(DEFAULTS)
		_cache[grade_name] = grade
	return _cache[grade_name]

static func save(grade_name: String) -> bool:
	DirAccess.make_dir_recursive_absolute(user_dir)
	var file := FileAccess.open("%s/%s.json" % [user_dir, grade_name], FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(load_grade(grade_name), "\t"))
	file.close()
	return true

static func moments() -> Dictionary:
	if _moments.is_empty():
		_moments = _read(RES_DIR + "/moments.json")
		_moments.merge(_read(user_dir + "/moments.json"), true)
	return _moments

# Camera shots (data/grades/shots.json), the live dictionary like a grade.
static func shots() -> Dictionary:
	if _shots.is_empty():
		_shots = _read(RES_DIR + "/shots.json")
		_shots.merge(_read(user_dir + "/shots.json"), true)
	return _shots

static func save_shots() -> bool:
	DirAccess.make_dir_recursive_absolute(user_dir)
	var file := FileAccess.open(user_dir + "/shots.json", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(shots(), "\t"))
	file.close()
	return true

static func color(grade: Dictionary, key: String) -> Color:
	return Color.from_string(str(grade.get(key, DEFAULTS.get(key, "#ffffff"))), Color.WHITE)

static func num(grade: Dictionary, key: String) -> float:
	return float(grade.get(key, DEFAULTS.get(key, 0.0)))

# Every global the shaders read, for one grade ({} = no grade).
static func globals_of(grade: Dictionary, grain_ok: bool = true) -> Dictionary:
	if grade.is_empty():
		return {"grade_strength": 0.0, "grade_shadow_crush": 0.0, "grade_rim_boost": 0.0, "grade_vignette": 0.0, "grade_grain": 0.0}
	var mid: Color = color(grade, "mid")
	var hi: Color = color(grade, "hi")
	var tint: Color = color(grade, "tint")
	var rim: Color = color(grade, "rim")
	var lo: Color = color(grade, "lo")
	var pivot: float = num(grade, "pivot")
	return {
		"grade_strength": num(grade, "strength"), "grade_mono": num(grade, "mono"),
		"grade_contrast": num(grade, "contrast"), "grade_shadow_crush": num(grade, "crush"),
		"grade_rim_boost": num(grade, "rim_boost"),
		"grade_vignette": num(grade, "vignette"), "grade_grain": num(grade, "grain") if grain_ok else 0.0,
		"grade_tint": Vector4(tint.r, tint.g, tint.b, num(grade, "accent_keep")),
		"grade_lo": Vector4(lo.r, lo.g, lo.b, 0.0),
		"grade_mid": Vector4(mid.r, mid.g, mid.b, pivot),
		"grade_hi": Vector4(hi.r, hi.g, hi.b, maxf(pivot + 0.05, num(grade, "white"))),
		"grade_rim": Vector4(rim.r, rim.g, rim.b, 1.0),
	}

# grade_apply() from grade.gdshaderinc, on an sRGB colour, for engine materials.
static func apply_to(source: Color, grade: Dictionary) -> Color:
	var strength: float = num(grade, "strength")
	if grade.is_empty() or strength <= 0.0:
		return source
	var crush: float = num(grade, "crush")
	var pivot: float = num(grade, "pivot")
	var white: float = maxf(pivot + 0.05, num(grade, "white"))
	var light: float = source.r * 0.299 + source.g * 0.587 + source.b * 0.114
	var t: float = clampf((light - crush) / maxf(1.0 - crush, 0.01), 0.0, 1.0)
	t = clampf((t - pivot) * (1.0 + num(grade, "contrast")) + pivot, 0.0, 1.0)
	var ramp: Color
	if t < pivot:
		ramp = color(grade, "lo").lerp(color(grade, "mid"), t / maxf(pivot, 0.01))
	else:
		ramp = color(grade, "mid").lerp(color(grade, "hi"), clampf((t - pivot) / maxf(white - pivot, 0.01), 0.0, 1.0))
	ramp = ramp.lerp(Color(t, t, t), num(grade, "mono")) * color(grade, "tint")
	var sat: float = maxf(source.r, maxf(source.g, source.b)) - minf(source.r, minf(source.g, source.b))
	ramp = ramp.lerp(source, num(grade, "accent_keep") * smoothstep(0.35, 0.6, sat))
	var out: Color = source.lerp(ramp, strength)
	out.a = source.a
	return out
