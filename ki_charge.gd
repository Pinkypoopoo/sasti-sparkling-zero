extends RefCounted

# The rules of a held blast for a fighter who has a "blast" table in data/fighter_stats.json (both phones compare that file, so a linked match uses the same
# numbers): holding costs time and mana as it goes, four strengths, a limit. "ki" = one thumb, "cast" = both thumbs, magic and fist together.
#   a hit, a dash or a guard ends it and what was paid is lost; when the mana runs out or the limit is reached it leaves by itself
#   time runs in game time, not on the clock: hitstop and slow motion hold it too
const TAP_S: float = 0.16 # shorter than this it is a tap: no gathering, no waiting

var kind: String = "ki"
var t: float = 0.0
var paid: float = 0.0
var on: bool = false

static func table(stats: Dictionary, of_kind: String) -> Dictionary:
	return (stats.get("blast", {}) as Dictionary).get(of_kind, {})

func reset(of_kind: String = "ki") -> void:
	kind = of_kind
	t = 0.0
	paid = 0.0
	on = false

func intensity(tab: Dictionary) -> float:
	return clampf((t - TAP_S) / maxf(0.2, float(tab["hold_s"]) - TAP_S), 0.0, 1.0)

# 0 tap, 1, 2, 3 full.
static func stage(i: float) -> int:
	return 3 if i >= 0.999 else (2 if i >= 0.62 else (1 if i >= 0.26 else 0))

static func damage(tab: Dictionary, at_stage: int) -> float:
	return float((tab["dmg"] as Array)[clampi(at_stage, 0, 3)])

static func mana(tab: Dictionary, at_stage: int) -> float:
	return float((tab["mana"] as Array)[clampi(at_stage, 0, 3)])

# What the hold has cost up to here: from the price of a tap to that of a full one, evenly.
func due(tab: Dictionary) -> float:
	return lerpf(mana(tab, 0), mana(tab, 3), intensity(tab))

# One tick of holding. "" = goes on, "release" = it has to leave now.
func tick(tab: Dictionary, delta: float, player: Node) -> String:
	t += delta
	if t < TAP_S:
		return ""
	on = true
	var more: float = maxf(0.0, due(tab) - paid)
	if player.mana < more:
		paid += player.mana
		player.mana = 0.0
		return "release"
	player.mana -= more
	paid += more
	return "release" if t >= float(tab["hold_s"]) + float(tab["strain_s"]) else ""
