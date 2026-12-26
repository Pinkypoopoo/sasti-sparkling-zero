extends RefCounted

# Varkhen's two blasts, drawn like varkhen_moves.gd. Original key drawings.
#   ki      one thumb: he crushes the air between two hands, one above, one below, before his chest; let go, both palms throw it out of the clamp
#   cast    both thumbs, magic and fist: he holds it out before him with the lead hand, feeds it with the other, and then drives his fist through it
# Each has its start, a hold for every strength (the stance sinks, the hands are forced apart), a strain at the limit, release, recoil and recovery.
const Moves := preload("res://varkhen_moves.gd")

static func clips() -> Dictionary:
	var V: Dictionary = Moves.stance()
	var out: Dictionary = {}
	# ---- ki: the clamp ---------------------------------------------------------------------------------------------------------------
	var open_up: Dictionary = Moves.P(V, {"hips": Vector3(0.0, -0.08, -0.16), "pelvis": Vector3(2.0, 0.0, 20.0), "chest": Vector3(-6.0, 0.0, 6.0), "look": Vector3(4.0, 0.0, 0.0), "al": Vector3(0.66, 0.30, 0.50), "el": Vector3(0.6, -0.4, -0.6), "pl": Vector3(-0.6, 0.3, -0.8), "ar": Vector3(-0.60, 0.22, -0.58), "er": Vector3(-0.8, -0.6, 0.0), "pr": Vector3(0.6, 0.3, 0.8)})
	var clamp_1: Dictionary = Moves.P(V, {"hips": Vector3(0.0, -0.10, -0.24), "pelvis": Vector3(8.0, 0.0, 22.0), "chest": Vector3(16.0, 0.0, 4.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.22, 0.34, 0.0), "lr": Vector3(-0.24, -0.34, 0.0), "tr": -12.0, "yr": 46.0,
		"orb": Vector4(0.06, 0.92, -0.34, 0.12), "orb_t": 72.0, "el": Vector3(1.0, 0.1, 0.5), "er": Vector3(-1.0, 0.0, -0.4)})
	var clamp_2: Dictionary = Moves.P(clamp_1, {"hips": Vector3(0.0, -0.13, -0.33), "pelvis": Vector3(10.0, 0.0, 24.0), "chest": Vector3(20.0, 0.0, 4.0), "ll": Vector3(0.27, 0.38, 0.0), "kl": Vector3(0.6, 1.0, 0.0), "lr": Vector3(-0.29, -0.38, 0.0), "orb": Vector4(0.06, 0.90, -0.34, 0.17), "orb_t": 66.0})
	var clamp_3: Dictionary = Moves.P(clamp_1, {"hips": Vector3(0.0, -0.16, -0.42), "pelvis": Vector3(6.0, 0.0, 24.0), "chest": Vector3(12.0, 0.0, 6.0), "look": Vector3(2.0, 0.0, 0.0), "ll": Vector3(0.33, 0.42, 0.0), "kl": Vector3(0.7, 1.0, 0.0), "lr": Vector3(-0.34, -0.42, 0.0), "tr": -20.0, "orb": Vector4(0.05, 0.86, -0.30, 0.23), "orb_t": 60.0})
	var strain: Dictionary = Moves.P(clamp_3, {"hips": Vector3(0.0, -0.20, -0.46), "chest": Vector3(24.0, 0.0, 10.0), "look": Vector3(10.0, -6.0, 0.0), "orb": Vector4(0.05, 0.82, -0.36, 0.26), "orb_t": 52.0})
	out["ki_gather"] = {"keys": [[0, V, "out"], [3, open_up, "hold"], [4, open_up, "in"], [7, clamp_1, "out"], [8, clamp_1]], "hold": 1, "in": 0.05, "feet": 0.6, "hands": "claw"}
	for step in [["ki_hold_1", clamp_1, 0.010], ["ki_hold_2", clamp_2, 0.016], ["ki_hold_3", clamp_3, 0.022]]:
		out[step[0]] = _throb(step[1], step[2], 12)
	out["ki_strain"] = _throb(strain, 0.034, 8)
	# The throw. One drawing back, one long one, and the arms stand; then the force comes back through him.
	var back: Dictionary = Moves.P(clamp_2, {"hips": Vector3(0.0, -0.22, -0.34), "pelvis": Vector3(-4.0, 0.0, 40.0), "chest": Vector3(6.0, 0.0, 26.0), "orb": Vector4(-0.40, 0.42, -0.34, 0.12)})
	var out_long: Dictionary = Moves.P(V, {"hips": Vector3(0.0, 0.18, -0.30), "pelvis": Vector3(18.0, 0.0, 14.0), "chest": Vector3(18.0, 0.0, 4.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.22, 0.56, 0.0), "lr": Vector3(-0.24, -0.40, 0.0), "tr": -44.0, "al": Vector3(0.02, 0.92, 0.02), "ar": Vector3(0.18, 0.92, -0.10), "el": Vector3(1.0, 0.0, 0.3), "er": Vector3(-1.0, 0.0, -0.3), "sl": 1.3, "sr": 1.3, "fl": Vector3(0.0, 0.3, 1.0), "fr": Vector3(0.0, 0.3, -1.0), "pl": Vector3(0.0, 1.0, 0.0), "pr": Vector3(0.0, 1.0, 0.0)})
	var thrown: Dictionary = Moves.P(out_long, {"hips": Vector3(0.0, 0.30, -0.34), "pelvis": Vector3(24.0, 0.0, 10.0), "chest": Vector3(16.0, 0.0, 2.0), "ll": Vector3(0.24, 0.64, 0.0), "tr": -56.0, "sl": 1.08, "sr": 1.08})
	var kicked: Dictionary = Moves.P(V, {"hips": Vector3(0.0, -0.20, -0.30), "pelvis": Vector3(-14.0, 0.0, 24.0), "chest": Vector3(-12.0, 0.0, 8.0), "look": Vector3(4.0, 0.0, 0.0), "ll": Vector3(0.24, 0.42, 0.0), "tl": 16.0, "lr": Vector3(-0.26, -0.52, 0.0), "tr": -30.0, "al": Vector3(0.36, 0.66, 0.42), "ar": Vector3(-0.30, 0.62, 0.34), "el": Vector3(0.7, -0.2, -0.8), "er": Vector3(-0.7, -0.2, -0.8), "fl": Vector3(0.3, 0.2, 1.0), "fr": Vector3(-0.3, 0.2, 1.0)})
	var heavy_arms: Dictionary = Moves.P(V, {"hips": Vector3(0.0, -0.08, -0.26), "chest": Vector3(28.0, 0.0, 8.0), "look": Vector3(10.0, 0.0, 0.0), "al": Vector3(0.30, 0.42, -0.44), "ar": Vector3(0.10, 0.36, -0.56)})
	out["ki_fire"] = {"keys": [[0, back, "hold"], [1, out_long, "hold"], [2, thrown, "hold"], [5, thrown, "snap"], [8, kicked, "out"], [11, kicked, "io"], [16, heavy_arms, "io"], [23, V]], "contact": 2, "limb": "Hand_L", "hold": 1, "in": 0.03, "feet": 0.0, "hands_at": [[0, "claw", "claw"], [1, "open", "open"], [13, "fist", "fist"]]}
	# A tap: the back hand throws a small one from the hip, nothing else moves much.
	var flick_load: Dictionary = Moves.P(V, {"pelvis": Vector3(8.0, 0.0, 40.0), "chest": Vector3(12.0, 0.0, 24.0), "ar": Vector3(-0.26, -0.13, -0.32), "er": Vector3(-0.6, -1.0, 0.0)})
	var flick: Dictionary = Moves.P(V, {"hips": Vector3(0.02, 0.10, -0.22), "pelvis": Vector3(14.0, 0.0, -10.0), "chest": Vector3(16.0, 0.0, -16.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.18, 0.42, 0.0), "tr": -40.0, "yr": 14.0, "ar": Vector3(-0.38, 0.88, 0.0), "er": Vector3(-0.9, 0.0, -0.5), "fr": Vector3(-0.2, 0.3, 1.0), "pr": Vector3(-0.4, 1.0, 0.0), "sr": 1.10, "al": Vector3(0.14, 0.34, -0.30)})
	out["ki_tap"] = {"keys": [[0, flick_load, "hold"], [1, flick, "hold"], [4, Moves.P(flick, {"hips": Vector3(0.02, 0.06, -0.22), "ar": Vector3(-0.36, 0.80, 0.10)}), "io"], [10, V]], "contact": 1, "limb": "Hand_R", "hold": 1, "in": 0.03, "feet": 0.0, "hands_at": [[0, "fist", "claw"], [1, "fist", "open"], [7, "fist", "fist"]]}

	# ---- cast: shape it, hold it out, strike it -----------------------------------------------------------------------------------------
	var wide: Dictionary = Moves.P(V, {"hips": Vector3(0.0, -0.06, -0.20), "pelvis": Vector3(4.0, 0.0, 6.0), "chest": Vector3(-10.0, 0.0, 0.0), "look": Vector3(2.0, 0.0, 0.0), "ll": Vector3(0.28, 0.24, 0.0), "lr": Vector3(-0.28, -0.24, 0.0), "tr": -8.0, "al": Vector3(0.86, 0.36, 0.06), "el": Vector3(0.4, -1.0, 0.0), "ar": Vector3(-0.86, 0.36, 0.06), "er": Vector3(-0.4, -1.0, 0.0), "pl": Vector3(-0.4, 0.9, 0.0), "pr": Vector3(0.4, 0.9, 0.0)})
	var round_1: Dictionary = Moves.P(V, {"hips": Vector3(0.0, -0.08, -0.28), "pelvis": Vector3(6.0, 0.0, 6.0), "chest": Vector3(14.0, 0.0, 0.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.30, 0.26, 0.0), "kl": Vector3(0.7, 1.0, 0.0), "lr": Vector3(-0.30, -0.26, 0.0), "tr": -10.0, "kr": Vector3(-0.8, 1.0, 0.0),
		"orb": Vector4(0.0, 0.98, -0.10, 0.15), "orb_t": 0.0, "el": Vector3(1.0, -0.2, -0.3), "er": Vector3(-1.0, -0.2, -0.3)})
	var round_2: Dictionary = Moves.P(round_1, {"hips": Vector3(0.0, -0.12, -0.37), "chest": Vector3(18.0, 0.0, 0.0), "ll": Vector3(0.35, 0.28, 0.0), "lr": Vector3(-0.35, -0.28, 0.0), "orb": Vector4(0.0, 0.96, -0.06, 0.21), "orb_t": 14.0})
	var round_3: Dictionary = Moves.P(round_1, {"hips": Vector3(0.0, -0.16, -0.46), "pelvis": Vector3(2.0, 0.0, 6.0), "chest": Vector3(8.0, 0.0, 0.0), "look": Vector3(-2.0, 0.0, 0.0), "ll": Vector3(0.40, 0.30, 0.0), "lr": Vector3(-0.40, -0.30, 0.0), "orb": Vector4(0.0, 0.92, 0.02, 0.28), "orb_t": 24.0})
	out["cast_gather"] = {"keys": [[0, V, "out"], [4, wide, "hold"], [5, wide, "in"], [9, round_1, "out"], [10, round_1]], "hold": 1, "in": 0.05, "feet": 0.6, "hands": "claw"}
	for step in [["cast_hold_1", round_1, 0.012], ["cast_hold_2", round_2, 0.018], ["cast_hold_3", round_3, 0.026]]:
		out[step[0]] = _throb(step[1], step[2], 12)
	out["cast_strain"] = _throb(Moves.P(round_3, {"hips": Vector3(0.0, -0.18, -0.49), "chest": Vector3(20.0, 0.0, 0.0), "look": Vector3(8.0, 6.0, 0.0), "orb": Vector4(0.0, 0.88, -0.04, 0.30)}), 0.038, 8)
	# The lead hand keeps it in the air, the other goes behind his back and comes through it.
	var cock: Dictionary = Moves.P(V, {"hips": Vector3(-0.06, -0.16, -0.38), "pelvis": Vector3(4.0, -4.0, 62.0), "chest": Vector3(8.0, -6.0, 40.0), "look": Vector3(8.0, 0.0, 0.0), "ll": Vector3(0.28, 0.42, 0.0), "kl": Vector3(0.1, 1.0, 0.0), "lr": Vector3(-0.32, -0.36, 0.0), "tr": -8.0, "yr": 60.0, "al": Vector3(0.80, 0.52, 0.06), "el": Vector3(0.6, -0.4, -0.8), "pl": Vector3(-0.2, 0.2, 1.0), "fl": Vector3(0.8, 0.6, 0.2), "ar": Vector3(-0.72, -0.26, 0.04), "er": Vector3(-0.4, -1.0, 0.4)})
	var through_long: Dictionary = Moves.P(V, {"hips": Vector3(0.0, 0.24, -0.34), "pelvis": Vector3(18.0, 0.0, 4.0), "chest": Vector3(20.0, 0.0, -14.0), "look": Vector3(8.0, 0.0, 0.0), "ll": Vector3(0.22, 0.62, 0.0), "lr": Vector3(-0.22, -0.40, 0.0), "tr": -48.0, "yr": 16.0, "ar": Vector3(-0.04, 0.88, 0.02), "er": Vector3(-0.9, 0.0, -0.4), "pr": Vector3(0.2, 0.0, -1.0), "sr": 1.42, "al": Vector3(0.40, 0.10, -0.20)})
	var through: Dictionary = Moves.P(V, {"hips": Vector3(0.06, 0.44, -0.38), "pelvis": Vector3(26.0, -4.0, -36.0), "chest": Vector3(18.0, 0.0, -34.0), "look": Vector3(10.0, 6.0, 0.0), "ll": Vector3(0.20, 0.70, 0.0), "yl": 14.0, "kl": Vector3(0.5, 1.0, 0.0), "lr": Vector3(-0.14, -0.40, 0.03), "tr": -70.0, "yr": 0.0, "kr": Vector3(-0.1, 1.0, -0.2),
		"ar": Vector3(-0.76, 0.62, 0.04), "er": Vector3(-0.8, 0.0, -0.7), "pr": Vector3(0.2, 0.0, -1.0), "sr": 1.20, "al": Vector3(0.52, -0.34, -0.20), "el": Vector3(0.6, -1.0, 0.3)})
	var blown: Dictionary = Moves.P(V, {"hips": Vector3(0.0, -0.26, -0.36), "pelvis": Vector3(-20.0, 0.0, 6.0), "chest": Vector3(-8.0, 0.0, -10.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.24, 0.46, 0.0), "tl": 18.0, "lr": Vector3(-0.26, -0.56, 0.0), "tr": -34.0, "ar": Vector3(-0.46, 0.56, 0.50), "er": Vector3(-0.7, -0.3, -0.7), "al": Vector3(0.62, -0.10, -0.40), "el": Vector3(0.6, -1.0, 0.0)})
	out["cast_fire"] = {"keys": [[0, cock, "hold"], [2, cock, "hold"], [3, through_long, "hold"], [4, through, "hold"], [9, through, "snap"], [12, blown, "out"], [15, blown, "io"], [20, heavy_arms, "io"], [28, V]], "contact": 4, "limb": "Hand_R", "hold": 1, "in": 0.04, "feet": 0.0, "hands_at": [[0, "cup", "fist"], [4, "open", "fist"], [16, "fist", "fist"]]}
	# Broken off: a hit or his own guard takes it out of his hands.
	out["ki_broken"] = {"keys": [[0, Moves.P(open_up, {"hips": Vector3(0.0, -0.20, -0.20), "pelvis": Vector3(-10.0, 0.0, 16.0)}), "hold"], [3, open_up, "io"], [9, V]], "hold": 1, "in": 0.0, "feet": 0.3, "hands_at": [[0, "open", "open"], [6, "fist", "fist"]]}
	return out

# A hold that works: he breathes against it, the hands are pressed apart and forced together again.
static func _throb(pose: Dictionary, much: float, drawings: int) -> Dictionary:
	var keys: Array = []
	var orb: Vector4 = pose["orb"]
	for i in range(drawings + 1):
		var a: float = TAU * float(i) / float(drawings)
		var hips: Vector3 = pose["hips"]
		var chest: Vector3 = pose["chest"]
		keys.append([i, Moves.P(pose, {"hips": hips + Vector3(0.0, 0.0, sin(a) * much), "chest": chest + Vector3(sin(a + 0.6) * much * 120.0, 0.0, 0.0), "orb": Vector4(orb.x, orb.y, orb.z + sin(a) * much * 0.6, orb.w * (1.0 + 0.10 * sin(a * 2.0 + 1.0)))}), "lin"])
	return {"keys": keys, "loop": true, "hold": 2, "in": 0.14, "feet": 0.5, "hands": "claw"}
