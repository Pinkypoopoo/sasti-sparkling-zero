extends RefCounted

# Block U: what the menus know about the fighters: the roster of ten (slots 1-10) and the game's four originals (11-14). One entry per data/roster/<id>.json, by slot (the number the
# vrm_model / vrm_rival_model sliders use). "built" = a converted scene with that slot ships; the rest are locked.

const VrmFighter := preload("res://vrm_fighter.gd")
const DATA_DIR: String = "res://data/roster"
const CARD_DIR: String = "res://ui/roster"
const SLOTS: int = 14
const FIRST_ORIGINAL: int = 11 # from here on: the original Blender models (json "model"), always built

static var _all: Array[Dictionary] = []

static func all() -> Array[Dictionary]:
	if not _all.is_empty():
		return _all
	var built: Dictionary = {}
	for path in VrmFighter.available():
		var slot: int = VrmFighter.slider_value(path)
		if slot > 0:
			built[slot] = path
	var by_slot: Dictionary = {}
	for f in DirAccess.get_files_at(DATA_DIR):
		if not f.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [DATA_DIR, f]))
		if not (parsed is Dictionary):
			continue
		var d: Dictionary = parsed
		var slot: int = int(d.get("slot", 0))
		if slot < 1 or slot > SLOTS:
			continue
		var card: String = "%s/%s.png" % [CARD_DIR, str(d.get("id", ""))]
		by_slot[slot] = {
			"slot": slot, "id": str(d.get("id", "")), "name": str(d.get("name", "?")), "title": str(d.get("title", "")),
			"element": str(d.get("element", "")), "style": str(d.get("style", "")), "accent": Color.html(str(d.get("accent", "#E0171F"))),
			"boss_only": bool(d.get("boss_only", false)),
			"built": built.has(slot) or VrmFighter.original_path(slot) != "", "path": str(built.get(slot, VrmFighter.original_path(slot))), "card": card if ResourceLoader.exists(card) else "",
		}
	for slot in range(1, SLOTS + 1):
		_all.append(by_slot.get(slot, {"slot": slot, "id": "", "name": "?", "title": "", "element": "", "style": "", "accent": Color("#E0171F"), "built": false, "boss_only": false, "path": "", "card": ""}))
	return _all

# {} for a slot outside 1..SLOTS (0 = the base model, which is not in the roster).
static func of(slot: int) -> Dictionary:
	return all()[slot - 1] if slot >= 1 and slot <= SLOTS else {}

static func is_built(slot: int) -> bool:
	return bool(of(slot).get("built", false))

# What the select screen shows: rough boss models (json "boss_only") only while Tab 8 `menu_show_bosses` is on.
static func shown(with_bosses: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in all():
		if with_bosses or not bool(e["boss_only"]):
			out.append(e)
	return out

static func can_pick(slot: int, with_bosses: bool) -> bool:
	return is_built(slot) and (with_bosses or not bool(of(slot)["boss_only"]))

static func pick_slots(with_bosses: bool) -> Array[int]:
	var out: Array[int] = []
	for slot in built_slots():
		if can_pick(slot, with_bosses):
			out.append(slot)
	return out

static func built_slots() -> Array[int]:
	var out: Array[int] = []
	for e in all():
		if bool(e["built"]):
			out.append(int(e["slot"]))
	return out

# "KHARZUL, THE FAULT WALKER"; "" for a slot that is not in the roster.
static func full_name(slot: int) -> String:
	var e: Dictionary = of(slot)
	return "" if e.is_empty() else ("%s, %s" % [e["name"], e["title"]]).to_upper()

# A random fighter of the select screen, not `other` while there is a choice.
static func random_slot(other: int, with_bosses: bool = false) -> int:
	var pool: Array[int] = pick_slots(with_bosses)
	if pool.size() > 1:
		pool.erase(other)
	return pool[randi() % pool.size()] if not pool.is_empty() else 0
