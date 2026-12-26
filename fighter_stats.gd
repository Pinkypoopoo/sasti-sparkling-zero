extends RefCounted

# Fighter numbers (data/fighter_stats.json), by roster slot: the one source for solo and PvP. A slot without an entry (the sample
# model, the two hidden bosses) gives {} = the old shared numbers.

const PATH: String = "res://data/fighter_stats.json"
# What a blow is called on the wire and in the damage table.
enum Move { NONE, TAP1, TAP2, TAP3, HEAVY, SWIPE, FEINT, RIPOSTE, CLEAVE, SLAM, CRACK, SPELL, KI0, KI1, KI2, KI3, CAST0, CAST1, CAST2, CAST3, DRAW, SHEATH } # KI / CAST: a held blast by its strength
const CAGE: int = 32 # CAGE + move = "your blow was parried, a quarter comes back" (Aureate Cage over the network)
const STRING_REF: float = 215.0 # Varkhen's three taps: power 1.0
const CRACK_SHARE: float = 0.4
const CRACK_REACH_M: float = 8.0
const GRIP_REACH_M: float = 2.5
const CAGE_SHARE: float = 0.25

static var _doc: Dictionary = {}

static func doc() -> Dictionary:
	if _doc.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_doc = parsed if parsed is Dictionary else {"fighters": {}}
	return _doc

static func of(slot: int) -> Dictionary:
	return (doc()["fighters"] as Dictionary).get(str(slot), {})

# Same numbers = same text, whatever the file's spacing or key order.
# The same fighter with his weapon drawn: what the "weapon" block names replaces his own numbers.
static func armed(stats: Dictionary) -> Dictionary:
	var out: Dictionary = stats.duplicate()
	for key in stats.get("weapon", {}):
		if stats.has(key) or key == "blade_m":
			out[key] = stats["weapon"][key]
	return out

static func checksum() -> String:
	return JSON.stringify(doc()["fighters"], "", true).sha256_text().left(10)

# How hard the fighter hits next to Varkhen (specials scale with it).
static func power(stats: Dictionary) -> float:
	return _string(stats) / STRING_REF if not stats.is_empty() else 1.0

static func _string(stats: Dictionary) -> float:
	var sum: float = 0.0
	for d in stats["taps"]:
		sum += float(d)
	return sum

static func damage(stats: Dictionary, move: int) -> float:
	if stats.is_empty():
		return 65.0
	var heavy: float = float(stats["heavy"])
	match move:
		Move.TAP1, Move.TAP2, Move.TAP3:
			return float(stats["taps"][move - Move.TAP1])
		Move.HEAVY:
			return heavy
		Move.SWIPE:
			return float(stats["taps"][1])
		Move.FEINT:
			return float(stats["taps"][0])
		Move.RIPOSTE:
			return float(stats["taps"][2])
		Move.CLEAVE:
			return heavy * 1.3
		Move.SLAM:
			return heavy * 1.2
		Move.SPELL:
			return 65.0
		Move.CRACK:
			return heavy * CRACK_SHARE
	if move >= Move.KI0 and move <= Move.CAST3:
		var kind: Dictionary = (stats.get("blast", {}) as Dictionary).get("ki" if move <= Move.KI3 else "cast", {})
		return float((kind["dmg"] as Array)[(move - Move.KI0) % 4]) if not kind.is_empty() else 65.0
	return 0.0

# Seconds a full three-tap string takes, wind-ups and gaps.
static func string_s(stats: Dictionary) -> float:
	var f: float = float(stats["wind_light_f"]) * 2.0 + float(stats["wind_heavy_f"])
	for g in stats["gaps_f"]:
		f += float(g)
	return f / 60.0

# 0..1 for the select screen: health, speed, power among the fighters in the file.
static func bars(slot: int) -> Vector3:
	var mine: Dictionary = of(slot)
	if mine.is_empty():
		return Vector3.ZERO
	var out := Vector3.ZERO
	for i in range(3):
		var low: float = INF
		var top: float = -INF
		for k in doc()["fighters"]:
			var v: float = _bar_value(doc()["fighters"][k], i)
			low = minf(low, v)
			top = maxf(top, v)
		out[i] = lerpf(0.35, 1.0, (_bar_value(mine, i) - low) / maxf(0.001, top - low))
	return out

static func _bar_value(stats: Dictionary, i: int) -> float:
	return float(stats["health"]) if i == 0 else (float(stats["run"]) if i == 1 else _string(stats) + float(stats["heavy"]))
