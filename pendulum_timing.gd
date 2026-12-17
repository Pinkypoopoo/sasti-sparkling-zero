extends RefCounted
# A3 part 2 item 14: pendulum timing for attack clips. Slow anticipation hold, a 2-3 frame burst through the strike,
# a held follow-through. Only the SPEED the clip plays at changes (never its length), so hit windows and
# animation_finished keep their timing, and the limited-animation sampling (12-20 fps holds) still applies on top.

const POSE_START: float = 0.2 # pose progress at the end of the anticipation
const POSE_END: float = 0.8   # pose progress at the end of the burst
const WORDS: Array[String] = ["punch", "kick", "slash", "cleave", "cast", "swing", "strike"]

static func is_attack_clip(clip: String) -> bool:
	var l: String = clip.to_lower()
	for w in WORDS:
		if l.contains(w):
			return true
	return false

# Shares of the clip's time: anticipation, burst, follow-through.
static func phases(length: float, hold: float, burst_s: float) -> Vector3:
	var b: float = clampf(burst_s / maxf(length, 0.05), 0.08, 0.5)
	var a: float = clampf(hold, 0.1, 0.9 - b)
	return Vector3(a, b, 1.0 - a - b)

# Playback speed multiplier at clip progress u (0..1). Its average over the clip is exactly 1.
static func speed_at(u: float, length: float, hold: float, burst_s: float, strength: float) -> float:
	var p: Vector3 = phases(length, hold, burst_s)
	var s: float
	if u < p.x:
		s = POSE_START / p.x
	elif u < p.x + p.y:
		s = (POSE_END - POSE_START) / p.y
	else:
		s = (1.0 - POSE_END) / p.z
	return lerpf(1.0, s, clampf(strength, 0.0, 1.0))

# Pose progress reached at time progress u (the integral of the speed). Pure, used by the test and the stills.
static func pose_at(u: float, length: float, hold: float, burst_s: float, strength: float) -> float:
	var p: Vector3 = phases(length, hold, burst_s)
	var warped: float
	if u < p.x:
		warped = POSE_START * u / p.x
	elif u < p.x + p.y:
		warped = POSE_START + (POSE_END - POSE_START) * (u - p.x) / p.y
	else:
		warped = POSE_END + (1.0 - POSE_END) * (u - p.x - p.y) / p.z
	return lerpf(u, warped, clampf(strength, 0.0, 1.0))
