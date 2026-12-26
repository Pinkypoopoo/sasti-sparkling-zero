extends RefCounted

# The first place beyond a wall (docs/WORLD_PLAN.md, "smallest first test"): a gate in the east wall of the Gothic Eclipse, a passage behind it and a
# round court at its end. Pure numbers: arena_bounds.gd makes the colliders from them, skyline.gd the picture, and everything that keeps a body or the
# lens inside the arena asks inside(). The gate is shut unless the TARGET tier runs and no match is linked, so two phones always have the same arena.
const REGION: int = 2
const OUT := Vector3(1.0, 0.0, 0.0)   # which way it lies from the middle (east: in the south stands a travel gate). A wall segment and an arch stand exactly there
const HALF: float = 3.9               # half the width of gate and passage
const HIGH: float = 9.0
const PASSAGE: float = 16.0           # from the inner face of the wall to the edge of the court
const COURT: float = 24.0             # radius
const SEGMENTS: int = 24
const BAYS: int = 16

static func middle(ring: float) -> Vector3:
	return OUT * (ring + PASSAGE + COURT - 1.0)

# The bay of a drawn ring (skyline.gd) that looks this way.
static func bay(way: Vector3, bays: int) -> int:
	return posmod(roundi(atan2(way.x, -way.z) / TAU * float(bays)), bays)

# Is this place beyond the wall?
static func beyond(p: Vector3, ring: float) -> bool:
	return p.dot(OUT) > ring + 1.0

# In which of the two round places is it: where a rival belongs, and what is the middle of the duel.
static func home(p: Vector3, ring: float, open: bool) -> Vector3:
	return middle(ring) if open and p.dot(OUT) > ring + PASSAGE * 0.5 else Vector3.ZERO

static func _round(p: Vector2, mid: Vector2, limit: float) -> Vector2:
	return mid + (p - mid).limit_length(maxf(1.0, limit))

# The nearest spot `margin` metres inside arena, passage and court together. Height is left alone.
static func inside(p: Vector3, ring: float, margin: float) -> Vector3:
	var flat := Vector2(p.x, p.z)
	var ahead := Vector2(OUT.x, OUT.z)
	var across := Vector2(-ahead.y, ahead.x)
	var mid3: Vector3 = middle(ring)
	var best: Vector2 = _round(flat, Vector2.ZERO, ring - margin)
	var side: float = maxf(0.3, HALF - margin)
	var way: Vector2 = ahead * clampf(flat.dot(ahead), ring - margin - 3.0, ring + PASSAGE + 3.0) + across * clampf(flat.dot(across), -side, side)
	for other: Vector2 in [way, _round(flat, Vector2(mid3.x, mid3.z), COURT - margin)]:
		if other.distance_squared_to(flat) < best.distance_squared_to(flat):
			best = other
	return Vector3(best.x, p.y, best.y)

# Boxes that make it solid beside the gate, which is a segment of the wall itself: {size, at, turn}.
static func boxes(ring: float, segment_width: float, high: float, thick: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var across := Vector3(OUT.z, 0.0, -OUT.x)
	var turn: float = atan2(OUT.x, OUT.z)
	var jamb: float = segment_width * 0.5 - HALF
	for s in [-1.0, 1.0]:
		out.append({"size": Vector3(jamb, high, thick), "at": OUT * (ring + thick * 0.5) + across * float(s) * (HALF + jamb * 0.5) + Vector3.UP * high * 0.5, "turn": turn})
		out.append({"size": Vector3(2.0, high, PASSAGE + 3.0), "at": OUT * (ring + (PASSAGE + 3.0) * 0.5) + across * float(s) * (HALF + 1.0) + Vector3.UP * high * 0.5, "turn": turn})
	out.append({"size": Vector3(HALF * 2.0, high - HIGH, thick), "at": OUT * (ring + thick * 0.5) + Vector3.UP * (HIGH + high) * 0.5, "turn": turn}) # over the gate
	var wide: float = 2.0 * (COURT + thick) * tan(PI / float(SEGMENTS))
	for i in range(SEGMENTS):
		var a: float = TAU * float(i) / float(SEGMENTS)
		var way := Vector3(sin(a), 0.0, cos(a))
		if way.dot(-OUT) > 0.995:
			continue # where the passage comes in
		out.append({"size": Vector3(wide, high, thick), "at": middle(ring) + way * (COURT + thick * 0.5) + Vector3.UP * high * 0.5, "turn": a})
	# What is left open beside the passage in the court's own wall.
	var gap: float = wide * 0.5 - HALF
	if gap > 0.05:
		for s in [-1.0, 1.0]:
			out.append({"size": Vector3(gap, high, thick), "at": middle(ring) - OUT * (COURT + thick * 0.5) + across * float(s) * (HALF + gap * 0.5) + Vector3.UP * high * 0.5, "turn": turn})
	return out
