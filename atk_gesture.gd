extends RefCounted

# What one finger drew on the ATK pad, read once, when it lifts: a tap, a still hold (guard), a swipe or a sharply bent swipe (feint).
# One press gives one answer, so one swipe is one strike, however long it is. Until 2026-12-25 two handlers read the same touch: a
# long swipe struck twice, the jitter of a finger passed for a bend and struck not at all, and the left thumb's moves were mixed in.

enum Kind { TAP, HOLD, SWIPE, BENT }

# line: where the finger was, first to last. Returns {kind, dir, speed, from, to}: dir = way of a swipe, speed in px/s,
# from / to = the two legs of a bent one (all directions are unit vectors, screen down is +y).
static func read(line: PackedVector2Array, ms: float, tap_ms: float, swipe_px: float, bend_deg: float) -> Dictionary:
	var out: Dictionary = {"kind": Kind.TAP if ms < tap_ms else Kind.HOLD, "dir": Vector2.ZERO, "speed": 0.0, "from": Vector2.ZERO, "to": Vector2.ZERO}
	if line.size() < 2:
		return out
	var first: Vector2 = line[0]
	var last: Vector2 = line[line.size() - 1]
	# The corner is where the way out and the way back together are longest. Both legs must be swipes of their own, so a finger that
	# trembles or rolls off at the end bends nothing.
	var corner: Vector2 = first
	var longest: float = 0.0
	for p in line:
		var both: float = p.distance_to(first) + p.distance_to(last)
		if both > longest:
			longest = both
			corner = p
	var out_leg: Vector2 = corner - first
	var back_leg: Vector2 = last - corner
	var bent: bool = out_leg.length() >= swipe_px and back_leg.length() >= swipe_px and absf(rad_to_deg(out_leg.angle_to(back_leg))) >= bend_deg
	var way: Vector2 = last - first
	if not bent and way.length() < swipe_px:
		return out
	out["kind"] = Kind.BENT if bent else Kind.SWIPE
	out["dir"] = back_leg.normalized() if bent else way.normalized()
	out["speed"] = (longest if bent else way.length()) / maxf(0.001, ms / 1000.0)
	out["from"] = out_leg.normalized()
	out["to"] = back_leg.normalized()
	return out
