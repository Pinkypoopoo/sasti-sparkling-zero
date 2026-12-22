extends RefCounted

# Anime Look Kit: a "look" is a flat dictionary in data/looks/<name>.json. The
# phone cannot write res://, so edits are saved to user://looks/ and laid over
# the shipped file. assignments.json says which look each region and fighter uses.

const RES_DIR: String = "res://data/looks"
const SLOTS: Array[String] = ["region_0", "region_1", "region_2", "hero", "rival"]

# Keys that are also lighting tunables: the look owns the value, Tab 8 edits the
# active look through data_store.tuning.
const SHARED_KEYS: Array[String] = ["light_cam_follow", "light_key_yaw_offset", "light_key_pitch",
	"npr_shadow_floor", "npr_terminator_width", "npr_rim_width", "npr_rim_strength", "npr_outline_px"]

# Editor rows: [key, min, max, step, label]. min == max means a colour.
const REGION_SPEC: Array = [
	["key_color", 0, 0, 0, "Key light colour"], ["sun_energy", 0.65, 1.55, 0.01, "Key light energy"],
	["sun_azimuth", -180.0, 180.0, 5.0, "Sun direction (re-bakes shadows)"], ["sun_elevation", 20.0, 80.0, 1.0, "Sun height (re-bakes shadows)"],
	["light_cam_follow", 0.0, 1.0, 0.05, "Key follows camera"], ["light_key_yaw_offset", -90.0, 90.0, 5.0, "Key side angle"], ["light_key_pitch", 5.0, 80.0, 1.0, "Key height angle"],
	["shadow_tint", 0, 0, 0, "Shadow tint"], ["npr_shadow_floor", 0.0, 0.15, 0.005, "Shadow floor"],
	["terminator_color", 0, 0, 0, "Terminator colour"], ["npr_terminator_width", 0.0, 0.15, 0.005, "Terminator width"],
	["rim_color", 0, 0, 0, "Rim colour"], ["npr_rim_width", 0.0, 0.5, 0.01, "Rim width"], ["npr_rim_strength", 0.0, 2.5, 0.05, "Rim strength"],
	["outline_color", 0, 0, 0, "Outline colour"], ["npr_outline_px", 0.0, 6.0, 0.25, "Outline px"],
	["hatch_density", 0.3, 2.5, 0.05, "Hatching density"], ["hatch_angle", 0.0, 180.0, 5.0, "Hatching angle"],
	["sky_top", 0, 0, 0, "Sky top"], ["sky_horizon", 0, 0, 0, "Sky horizon"], ["sky_ground", 0, 0, 0, "Sky ground"],
	["cloud_color", 0, 0, 0, "Cloud colour"], ["cloud_amount", 0.0, 1.0, 0.05, "Cloud amount"],
	["fog_color", 0, 0, 0, "Fog colour"], ["fog_density", 0.002, 0.02, 0.0005, "Fog depth density"],
	["fog_height", -5.0, 20.0, 0.5, "Fog height (m)"], ["fog_height_density", 0.0, 0.3, 0.005, "Fog height density"],
	["ambient_color", 0, 0, 0, "Ambient colour"], ["ambient_energy", 0.25, 0.65, 0.01, "Ambient energy"],
	["accent", 0, 0, 0, "Palette accent"], ["fx_core", 0, 0, 0, "FX core colour"], ["fx_edge", 0, 0, 0, "FX edge colour"],
	["wall_gradient", 0.0, 0.8, 0.02, "Wall gradient"], ["edge_ink", 0.0, 0.3, 0.01, "Edge ink width (m)"],
	["edge_rim", 0.0, 0.5, 0.01, "Edge rim width (m)"], ["edge_rim_gain", 0.0, 1.0, 0.05, "Edge rim strength"],
	["floor_pattern", 0.0, 2.0, 1.0, "Floor: 0 tiles, 1 cracks, 2 mosaic"],
	["p2_sky_top", 0, 0, 0, "Boss phase 2: sky top"], ["p2_sky_horizon", 0, 0, 0, "Boss phase 2: horizon"],
	["p2_fog_color", 0, 0, 0, "Boss phase 2: fog"], ["p2_key_color", 0, 0, 0, "Boss phase 2: key light"],
	["p2_shadow_tint", 0, 0, 0, "Boss phase 2: shadow tint"],
	# Block S "Ink Comic" preset palette (used only while Tab 8 `ink_comic` is on): one scene palette per region,
	# arena and fighters, because every fighter shares one cel material.
	["ic_wall_lit", 0, 0, 0, "Ink Comic: wall lit"], ["ic_wall_shade", 0, 0, 0, "Ink Comic: wall shadow"],
	["ic_floor_lit", 0, 0, 0, "Ink Comic: floor lit"], ["ic_floor_shade", 0, 0, 0, "Ink Comic: floor shadow"],
	["ic_pillar", 0, 0, 0, "Ink Comic: pillars"], ["ic_ink", 0, 0, 0, "Ink Comic: ink lines"],
	["ic_skin_lit", 0, 0, 0, "Ink Comic: skin lit"], ["ic_skin_shade", 0, 0, 0, "Ink Comic: skin shadow"],
	["ic_cloth_lit", 0, 0, 0, "Ink Comic: dark cloth lit"], ["ic_cloth_shade", 0, 0, 0, "Ink Comic: dark cloth shadow"],
	["ic_accent", 0, 0, 0, "Ink Comic: accent"], ["ic_rim", 0, 0, 0, "Ink Comic: inner rim on dark cloth"],
]
# Ink Comic palette as specified (Block S); a region look may override any of them.
const INK_COMIC_DEFAULTS: Dictionary = {
	"ic_wall_lit": "#624535", "ic_wall_shade": "#442d26", "ic_floor_lit": "#877152", "ic_floor_shade": "#453c2b",
	"ic_pillar": "#534732", "ic_ink": "#0b0a0c", "ic_skin_lit": "#d9bdb0", "ic_skin_shade": "#8a7076",
	"ic_cloth_lit": "#0f0e14", "ic_cloth_shade": "#050508", "ic_accent": "#673a35", "ic_rim": "#d9bdb0",
}
const CHARACTER_SPEC: Array = [
	["char_rim_color", 0, 0, 0, "Rim colour"], ["char_rim_mix", 0.0, 1.0, 0.05, "Rim colour strength"],
	["char_outline_color", 0, 0, 0, "Outline colour"], ["char_outline_mult", 0.3, 2.5, 0.05, "Outline width x"],
]

# Headless gates point this at a throwaway folder so they never touch real looks.
static var user_dir: String = "user://looks"
static var _cache: Dictionary = {}
static var _migrated: bool = false

# Look version 2 (A1/D): shipped looks changed (world-fixed key, brown thin ink). A saved user look keeps only what the user
# changed: keys that still hold the OLD shipped value are dropped once, so the new shipped value shows through.
const LOOK_VERSION: int = 2
const OLD_SHIPPED: Dictionary = {
	"*": {"light_cam_follow": [0.7], "npr_outline_px": [2.0], "outline_color": ["#1f1b26"]},
	"hero": {"char_outline_color": ["#0a0814"], "char_outline_mult": [1.15]},
	"rival": {"char_outline_color": ["#1a0308"], "char_outline_mult": [1.0]},
}

static func migrate_user_looks() -> void:
	if _migrated:
		return
	_migrated = true
	var marker: String = "%s/_look_version.json" % user_dir
	var done: int = int(_read(marker).get("version", 1))
	if done >= LOOK_VERSION:
		return
	var dir := DirAccess.open(user_dir)
	if dir != null:
		for file in dir.get_files():
			var look_name: String = file.get_basename()
			if not file.ends_with(".json") or look_name.begins_with("_") or look_name == "assignments":
				continue
			var path: String = "%s/%s" % [user_dir, file]
			var stored: Dictionary = _read(path)
			var changed: bool = false
			for table_key in ["*", look_name]:
				var table: Dictionary = OLD_SHIPPED.get(table_key, {})
				for key in table.keys():
					if not stored.has(key):
						continue
					for old in table[key]:
						var same: bool = str(stored[key]).to_lower() == str(old).to_lower() if typeof(old) == TYPE_STRING else (typeof(stored[key]) in [TYPE_INT, TYPE_FLOAT] and is_equal_approx(float(stored[key]), float(old)))
						if same:
							stored.erase(key)
							changed = true
							break
			if changed:
				_write(path, stored)
	_write(marker, {"version": LOOK_VERSION})
static var _assign: Dictionary = {}

static func is_character_slot(slot: String) -> bool:
	return not slot.begins_with("region_")

static func spec_for(slot: String) -> Array:
	return CHARACTER_SPEC if is_character_slot(slot) else REGION_SPEC

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

static func _write(path: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(user_dir)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true

static func use_scratch_dir() -> void:
	user_dir = "user://looks_headless"
	var dir := DirAccess.open(user_dir)
	if dir != null:
		for file in dir.get_files():
			dir.remove(file)
	_cache.clear()
	_assign.clear()
	_migrated = false

static func clean_name(raw: String) -> String:
	return raw.strip_edges().to_lower().replace(" ", "_").validate_filename()

static func names() -> Array[String]:
	var found: Array[String] = []
	for dir_path in [RES_DIR, user_dir]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		for file in dir.get_files():
			var look_name: String = file.get_basename()
			if file.ends_with(".json") and look_name != "assignments" and not look_name.begins_with("_") and not found.has(look_name):
				found.append(look_name)
	found.sort()
	return found

# The live dictionary of a look: shared by everyone who asks, so edits are live.
static func load_look(look_name: String) -> Dictionary:
	if not _cache.has(look_name):
		migrate_user_looks()
		var look: Dictionary = _read("%s/%s.json" % [RES_DIR, look_name])
		look.merge(_read("%s/%s.json" % [user_dir, look_name]), true)
		_cache[look_name] = look
	return _cache[look_name]

static func save(look_name: String, look: Dictionary) -> bool:
	_cache[look_name] = look
	return _write("%s/%s.json" % [user_dir, look_name], look)

# Persists only some keys, leaving the rest of the saved file as it was.
static func save_keys(look_name: String, values: Dictionary) -> bool:
	var path := "%s/%s.json" % [user_dir, look_name]
	var stored: Dictionary = _read(path)
	stored.merge(values, true)
	return _write(path, stored)

static func duplicate_look(source: String, new_name: String) -> String:
	var target: String = clean_name(new_name)
	if target.is_empty():
		target = source + "_copy"
	while names().has(target):
		target += "_2"
	save(target, load_look(source).duplicate(true))
	return target

static func assigned(slot: String) -> String:
	if _assign.is_empty():
		_assign = _read(RES_DIR + "/assignments.json")
		_assign.merge(_read(user_dir + "/assignments.json"), true)
	return str(_assign.get(slot, _read(RES_DIR + "/assignments.json").get(slot, "")))

static func assign(slot: String, look_name: String) -> void:
	assigned(slot)
	_assign[slot] = look_name
	_write(user_dir + "/assignments.json", _assign)

static func region_look(region: int) -> Dictionary:
	return load_look(assigned("region_%d" % region))

static func color(look: Dictionary, key: String, fallback: Color = Color.WHITE) -> Color:
	return Color.from_string(str(look.get(key, "")), fallback)

static func num(look: Dictionary, key: String, fallback: float = 0.0) -> float:
	return float(look.get(key, fallback))

# The atmosphere dictionary the studio and light rig consume, clamped to the
# tuned renderer band so a hand edit cannot push it out.
static func atmosphere(look: Dictionary) -> Dictionary:
	return {
		"sky_top": color(look, "sky_top"), "sky_horizon": color(look, "sky_horizon"), "sky_ground": color(look, "sky_ground"),
		"sun_color": color(look, "key_color"), "light_shadow_tint": color(look, "shadow_tint"),
		"light_rim_color": color(look, "rim_color"), "npr_terminator_color": color(look, "terminator_color"),
		"sun_energy": clampf(num(look, "sun_energy", 1.0), 0.65, 1.55),
		"ambient_color": color(look, "ambient_color"), "ambient_energy": clampf(num(look, "ambient_energy", 0.35), 0.25, 0.65),
		"fog_color": color(look, "fog_color"), "fog_density": clampf(num(look, "fog_density", 0.008), 0.002, 0.020),
		"hud_accent": color(look, "accent"),
	}

# Direction toward the world sun, from the look's azimuth and elevation.
static func sun_vector(look: Dictionary) -> Vector3:
	var az: float = deg_to_rad(num(look, "sun_azimuth", 45.0))
	var el: float = deg_to_rad(clampf(num(look, "sun_elevation", 45.0), 20.0, 85.0))
	return Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el)).normalized()
