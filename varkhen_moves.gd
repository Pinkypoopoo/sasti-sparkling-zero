extends RefCounted

# Varkhen's movement for the TARGET tier: original key drawings, made for this game (no motion capture, nothing traced or copied).
# Read by tools/bake_moves.gd, which solves every drawing on his own skeleton (pose_solver.gd explains the words of a pose).
# He fights side-on behind his lead arm (Arm_L), low, on the balls of his feet: a short coil, one stretched drawing, a blow that stands still, and a
# recovery that costs him something. 24 drawings a second; what should stand still is simply drawn again.
#   "keys"     [drawing, pose, how it goes on: snap / out / in / io / lin / hold]
#   "eyes"     the same for first person, where the third-person drawings would leave the picture
#   "contact"  the drawing on which the blow lands; "hold" 1 = 24 drawings a second, 2 = 12
#   "in"       seconds he takes to come into the clip from whatever he did before; "feet" 1 = feet stay where they stand on the floor
#   "face"     how much head and chest turn to the rival (0..1); "speed" metres per second a cycle was drawn for

const AirMoves := preload("res://air_moves.gd")

static func P(base: Dictionary, over: Dictionary = {}) -> Dictionary:
	var out: Dictionary = base.duplicate()
	out.merge(over, true)
	return out

# The same drawing for the other side.
static func flip(pose: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in pose:
		var v: Variant = pose[key]
		var to: String = key
		if key.length() == 2 and key[1] in ["l", "r"]:
			to = key[0] + ("r" if key[1] == "l" else "l")
		if key in ["pelvis", "chest", "look"]:
			out[to] = Vector3(v.x, -v.y, -v.z)
		elif v is Vector3:
			out[to] = Vector3(-v.x, v.y, v.z)
		elif v is Vector4:
			out[to] = Vector4(-v.x, v.y, v.z, v.w)
		else:
			out[to] = v
	return out

# A pose drawn as if he looked ahead, turned as a whole round a spot of the floor: + brings the Arm_L shoulder ahead and on round (a full turn = 360).
static func spun(pose: Dictionary, deg: float, pivot: Vector2) -> Dictionary:
	var out: Dictionary = pose.duplicate()
	var by: float = deg_to_rad(deg)
	var pin := Vector3(pivot.x, pivot.y, 0.0)
	for key in ["hips", "ll", "lr"]:
		out[key] = ((pose[key] as Vector3) - pin).rotated(Vector3(0.0, 0.0, 1.0), by) + pin
	for key in ["kl", "kr"]:
		out[key] = (pose[key] as Vector3).rotated(Vector3(0.0, 0.0, 1.0), by)
	out["pelvis"] = (pose["pelvis"] as Vector3) + Vector3(0.0, 0.0, deg)
	out["yl"] = float(pose["yl"]) - deg
	out["yr"] = float(pose["yr"]) + deg
	return out

static func stance() -> Dictionary:
	return {
		"hips": Vector3(-0.05, -0.09, -0.29), "pelvis": Vector3(12.0, -3.0, 32.0), "chest": Vector3(12.0, 4.0, 12.0), "look": Vector3(4.0, -3.0, 0.0),
		"ll": Vector3(0.3, 0.42, 0.0), "yl": 10.0, "kl": Vector3(0.32, 1.0, 0.0), "tl": 0.0, "lr": Vector3(-0.36, -0.38, 0.0), "yr": 50.0, "kr": Vector3(-0.95, 0.9, 0.0), "tr": -14.0,
		"al": Vector3(0.72, 0.46, -0.08), "el": Vector3(0.35, -0.5, -1.0), "pl": Vector3(-0.9, 0.2, -0.3),
		"ar": Vector3(-0.66, 0.1, -0.36), "er": Vector3(-1.0, -0.45, 0.1), "pr": Vector3(1.0, 0.2, -0.2),
	}

static func clips() -> Dictionary:
	var V: Dictionary = stance()
	var out: Dictionary = {}

	# ---- standing -------------------------------------------------------------------------------------------------------------------
	var breathe: Dictionary = P(V, {"hips": Vector3(-0.035, -0.09, -0.262), "chest": Vector3(7.0, 4.0, 12.0), "al": Vector3(0.73, 0.45, -0.02), "ar": Vector3(-0.67, 0.1, -0.3)})
	var sink: Dictionary = P(V, {"hips": Vector3(-0.062, -0.085, -0.315), "chest": Vector3(15.0, 4.0, 13.0), "al": Vector3(0.7, 0.47, -0.12), "ar": Vector3(-0.65, 0.1, -0.41)})
	out["idle"] = {"keys": [[0, V, "io"], [14, breathe, "io"], [18, breathe, "io"], [36, sink, "io"], [48, V]], "loop": true, "hold": 2, "in": 0.2, "feet": 1.0}
	# Restless: he comes up out of the stance onto one leg, one elbow goes up past his ear and rolls the shoulder round, the hand is shaken out low.
	var loose: Dictionary = P(V, {"hips": Vector3(0.09, -0.02, -0.12), "pelvis": Vector3(4.0, 9.0, 16.0), "chest": Vector3(4.0, -8.0, 4.0), "look": Vector3(4.0, -6.0, 6.0), "ll": Vector3(0.20, 0.12, 0.0), "yl": 14.0, "kl": Vector3(0.2, 1.0, 0.0), "lr": Vector3(-0.30, -0.26, 0.0), "tr": -20.0,
		"al": Vector3(0.40, 0.16, -0.80), "el": Vector3(0.8, -0.8, 0.0), "ar": Vector3(-0.42, 0.06, -0.82), "er": Vector3(-0.9, -0.6, 0.0)})
	var roll_a: Dictionary = P(loose, {"hips": Vector3(0.14, -0.02, -0.14), "pelvis": Vector3(4.0, 16.0, 18.0), "chest": Vector3(0.0, -34.0, 30.0), "look": Vector3(4.0, 24.0, 10.0), "ar": Vector3(-0.26, 0.10, 0.28), "er": Vector3(-1.0, -0.5, 0.3)})
	var roll_b: Dictionary = P(loose, {"hips": Vector3(0.12, 0.0, -0.10), "pelvis": Vector3(-4.0, 12.0, 18.0), "chest": Vector3(-20.0, -18.0, 22.0), "look": Vector3(-8.0, 28.0, 0.0), "ar": Vector3(-0.54, -0.02, 0.04), "er": Vector3(-1.0, -0.4, -0.1)})
	var roll_c: Dictionary = P(loose, {"chest": Vector3(16.0, 8.0, 4.0), "look": Vector3(16.0, -4.0, -4.0), "ar": Vector3(-0.80, -0.36, -0.40), "er": Vector3(-0.8, -1.0, 0.2)})
	var shake_a: Dictionary = P(loose, {"chest": Vector3(4.0, -8.0, 16.0), "ar": Vector3(-0.80, -0.06, -0.50), "fr": Vector3(-0.8, 0.0, -0.6)})
	var shake_b: Dictionary = P(loose, {"chest": Vector3(4.0, -8.0, 14.0), "ar": Vector3(-0.72, -0.02, -0.62), "fr": Vector3(0.3, 0.2, -1.0)})
	var other: Dictionary = P(V, {"hips": Vector3(-0.16, -0.12, -0.20), "pelvis": Vector3(6.0, -12.0, 30.0), "chest": Vector3(4.0, 16.0, 10.0), "look": Vector3(4.0, -26.0, -8.0), "tl": 8.0})
	out["idle_b"] = {"keys": [[0, V, "io"], [6, loose, "io"], [10, roll_a, "io"], [15, roll_b, "io"], [19, roll_c, "io"], [23, roll_a, "io"], [27, roll_b, "io"], [31, loose, "io"], [33, shake_a, "snap"], [35, shake_b, "snap"], [37, shake_a, "snap"], [39, shake_b, "io"], [46, other, "io"], [52, other, "io"], [60, V]],
		"hold": 2, "in": 0.25, "feet": 0.8, "hands_at": [[0, "fist", "fist"], [30, "fist", "open"], [44, "fist", "fist"]]}
	# Tired: bent over, one hand on the ribs, the other arm dead weight. The back heaves three times, then the back of the hand goes over the mouth.
	var spent: Dictionary = P(V, {"hips": Vector3(-0.05, -0.08, -0.34), "pelvis": Vector3(36.0, 8.0, 26.0), "chest": Vector3(56.0, 14.0, 8.0), "look": Vector3(56.0, 14.0, 8.0),
		"ar": Vector3(-0.06, 0.34, -0.46), "er": Vector3(-1.0, -0.5, 0.2), "pr": Vector3(1.0, -0.4, 0.0), "al": Vector3(0.26, 0.16, -0.90), "el": Vector3(1.0, -0.4, 0.0), "pl": Vector3(-1.0, 0.0, 0.0), "tr": -10.0, "ll": Vector3(0.40, 0.36, 0.0), "yl": 24.0, "lr": Vector3(-0.40, -0.34, 0.0)})
	var heave: Dictionary = P(spent, {"hips": Vector3(0.0, -0.10, -0.13), "pelvis": Vector3(24.0, 4.0, 26.0), "chest": Vector3(18.0, 8.0, 10.0), "look": Vector3(12.0, 8.0, 4.0), "al": Vector3(0.44, -0.02, -0.84), "ar": Vector3(-0.10, 0.34, -0.40), "er": Vector3(-1.0, -0.5, 0.5)})
	var wipe_a: Dictionary = P(heave, {"chest": Vector3(26.0, 6.0, 0.0), "look": Vector3(20.0, 6.0, -8.0), "al": Vector3(-0.10, 0.40, 0.18), "el": Vector3(1.0, -0.5, 0.0), "pl": Vector3(0.0, 1.0, 0.0)})
	var wipe_b: Dictionary = P(wipe_a, {"chest": Vector3(20.0, 4.0, 16.0), "look": Vector3(12.0, 2.0, -16.0), "al": Vector3(0.40, 0.40, 0.16)})
	var flick: Dictionary = P(spent, {"chest": Vector3(34.0, 10.0, 12.0), "look": Vector3(26.0, 8.0, 2.0), "al": Vector3(0.88, 0.06, -0.34), "el": Vector3(0.4, -1.0, 0.0)})
	var sway: Dictionary = P(spent, {"hips": Vector3(-0.12, -0.10, -0.36), "pelvis": Vector3(36.0, -4.0, 26.0), "chest": Vector3(58.0, 4.0, 8.0)})
	out["idle_tired"] = {"keys": [[0, spent, "io"], [6, heave, "io"], [8, heave, "io"], [16, spent, "io"], [22, sway, "io"], [28, heave, "io"], [30, heave, "io"], [38, spent, "io"], [44, spent, "io"], [50, heave, "io"], [55, wipe_a, "io"], [59, wipe_a, "in"], [62, wipe_b, "hold"], [65, wipe_b, "snap"], [67, flick, "hold"], [69, flick, "io"], [78, spent]], "loop": true, "hold": 2, "in": 0.35, "feet": 1.0, "hands": "open"}
	# Taunt: he straightens up, knocks the bracers together once, throws both arms wide, chin up, and calls him with two fingers.
	var tall: Dictionary = P(V, {"hips": Vector3(0.0, -0.04, -0.05), "pelvis": Vector3(-2.0, 0.0, 24.0), "chest": Vector3(-6.0, 0.0, 6.0), "look": Vector3(-8.0, -8.0, 0.0), "ll": Vector3(0.15, 0.20, 0.0), "tr": -4.0,
		"al": Vector3(0.10, 0.44, -0.50), "ar": Vector3(-0.16, 0.12, -0.86), "er": Vector3(-0.5, -1.0, 0.0)})
	var knock_up: Dictionary = P(tall, {"al": Vector3(0.10, 0.50, 0.02), "el": Vector3(1.0, 0.0, 0.0), "ar": Vector3(0.10, 0.52, -0.02), "er": Vector3(-1.0, 0.0, 0.0)})
	var knock: Dictionary = P(tall, {"chest": Vector3(2.0, 0.0, 4.0), "look": Vector3(-4.0, -6.0, 0.0), "al": Vector3(-0.16, 0.50, -0.10), "el": Vector3(1.0, 0.1, 0.1), "ar": Vector3(0.24, 0.52, -0.10), "er": Vector3(-1.0, 0.1, 0.1)})
	var wide_a: Dictionary = P(tall, {"hips": Vector3(0.0, 0.02, -0.06), "pelvis": Vector3(-8.0, 0.0, 28.0), "chest": Vector3(-20.0, 0.0, 10.0), "look": Vector3(-22.0, -8.0, 4.0), "ll": Vector3(0.28, 0.26, 0.0), "lr": Vector3(-0.32, -0.24, 0.0),
		"al": Vector3(0.90, 0.10, -0.26), "el": Vector3(0.1, -0.5, -1.0), "pl": Vector3(0.0, 0.4, 1.0), "ar": Vector3(-0.92, 0.0, -0.22), "er": Vector3(-0.1, -0.5, -1.0), "pr": Vector3(0.0, 0.4, 1.0)})
	var wide_b: Dictionary = P(wide_a, {"hips": Vector3(0.0, 0.03, -0.03), "chest": Vector3(-25.0, 0.0, 10.0), "al": Vector3(0.93, 0.02, -0.08), "ar": Vector3(-0.93, -0.06, -0.04)})
	var call_a: Dictionary = P(wide_a, {"look": Vector3(-14.0, -14.0, 4.0), "chest": Vector3(-9.0, 0.0, 14.0), "al": Vector3(0.62, 0.62, 0.02), "el": Vector3(0.7, -0.2, -1.0), "pl": Vector3(0.0, -0.4, 1.0), "fl": Vector3(0.5, 0.8, 0.25)})
	var call_b: Dictionary = P(call_a, {"fl": Vector3(0.1, 0.2, 1.0), "al": Vector3(0.58, 0.56, 0.06)})
	out["taunt"] = {"keys": [[0, V, "io"], [5, tall, "io"], [9, knock_up, "in"], [11, knock, "hold"], [14, knock, "snap"], [17, wide_a, "io"], [21, wide_b, "io"], [30, wide_a, "io"], [34, call_a, "snap"], [36, call_b, "io"], [39, call_a, "snap"], [41, call_b, "hold"], [46, call_b, "io"], [54, V]],
		"hold": 2, "in": 0.2, "feet": 0.6, "hands_at": [[0, "fist", "fist"], [15, "open", "open"], [32, "call", "open"], [47, "fist", "fist"]]}

	# ---- on his feet ----------------------------------------------------------------------------------------------------------------
	# Prowling: he never stands up out of his stance. The guard stays, the hips stay level, the feet do the work.
	var prowl: Dictionary = P(V, {"hips": Vector3(0.0, 0.03, -0.20), "pelvis": Vector3(14.0, 0.0, 20.0), "chest": Vector3(18.0, 0.0, 8.0)})
	out["walk"] = _cycle(prowl, Vector3(0.0, 1.0, 0.0), {"stride": 0.92, "ground": 0.42, "drawings": 12, "lift": 0.13, "bob": 0.022, "twist": 7.0, "swing": 0.05, "lean": Vector3(3.0, 0.0, 0.0), "wide": 0.13})
	out["walk_b"] = _cycle(P(prowl, {"pelvis": Vector3(2.0, 0.0, 24.0), "chest": Vector3(10.0, 0.0, 10.0), "hips": Vector3(0.0, -0.05, -0.18)}), Vector3(0.0, -1.0, 0.0), {"stride": 0.80, "ground": 0.44, "drawings": 12, "lift": 0.10, "bob": 0.018, "twist": 5.0, "swing": 0.03, "lean": Vector3.ZERO, "wide": 0.14})
	out["walk_l"] = _cycle(P(prowl, {"pelvis": Vector3(12.0, 5.0, 14.0)}), Vector3(1.0, 0.0, 0.0), {"stride": 0.66, "ground": 0.46, "drawings": 12, "lift": 0.09, "bob": 0.02, "twist": 2.0, "swing": 0.02, "lean": Vector3(0.0, 3.0, 0.0), "wide": 0.20})
	out["walk_r"] = _cycle(P(prowl, {"pelvis": Vector3(12.0, -5.0, 26.0)}), Vector3(-1.0, 0.0, 0.0), {"stride": 0.66, "ground": 0.46, "drawings": 12, "lift": 0.09, "bob": 0.02, "twist": 2.0, "swing": 0.02, "lean": Vector3(0.0, -3.0, 0.0), "wide": 0.20})
	# Running: long flat bounds behind the lead forearm, the back fist drives.
	var race: Dictionary = P(V, {"hips": Vector3(0.0, 0.20, -0.23), "pelvis": Vector3(32.0, 0.0, 4.0), "chest": Vector3(30.0, 0.0, 0.0), "look": Vector3(8.0, 0.0, 0.0),
		"al": Vector3(0.10, 0.36, -0.42), "el": Vector3(0.6, -1.0, 0.1), "ar": Vector3(-0.10, 0.36, -0.42), "er": Vector3(-0.6, -1.0, 0.1), "pl": Vector3(-1.0, 0.0, 0.0), "pr": Vector3(1.0, 0.0, 0.0)})
	out["run"] = _cycle(race, Vector3(0.0, 1.0, 0.0), {"stride": 1.72, "ground": 0.20, "drawings": 10, "lift": 0.15, "bob": 0.085, "twist": 21.0, "swing": 0.76, "lean": Vector3(6.0, 0.0, 0.0), "wide": 0.07})
	# The start: he drops onto the front foot, then the whole man is one line from the back toes to the head, and the legs catch up with it.
	var crouched: Dictionary = P(race, {"hips": Vector3(0.0, 0.10, -0.40), "pelvis": Vector3(44.0, 0.0, 26.0), "chest": Vector3(26.0, 0.0, 10.0), "look": Vector3(10.0, 0.0, 0.0), "ll": Vector3(0.16, 0.34, 0.0), "tl": -16.0, "lr": Vector3(-0.16, -0.62, 0.0), "tr": -58.0, "yr": 10.0, "kr": Vector3(-0.3, 1.0, -0.2),
		"al": Vector3(0.34, -0.62, -0.30), "el": Vector3(0.5, -0.4, 0.8), "ar": Vector3(-0.30, 0.52, -0.44), "er": Vector3(-0.8, -0.6, 0.0)})
	var thrown: Dictionary = P(race, {"hips": Vector3(0.0, 0.44, -0.30), "pelvis": Vector3(52.0, 0.0, -10.0), "chest": Vector3(14.0, 0.0, -14.0), "look": Vector3(8.0, 0.0, 0.0), "ll": Vector3(0.12, -0.50, 0.0), "tl": -72.0, "yl": 4.0, "kl": Vector3(0.1, 1.0, -0.4), "lr": Vector3(-0.12, 0.76, 0.04), "tr": -10.0, "yr": 4.0, "kr": Vector3(-0.1, 1.0, 0.6),
		"al": Vector3(0.24, 0.66, 0.06), "el": Vector3(0.7, -0.7, -0.3), "ar": Vector3(-0.44, -0.78, 0.10), "er": Vector3(-0.4, 0.2, 1.0)})
	out["run_in"] = {"keys": [[0, crouched, "hold"], [1, thrown, "hold"], [3, thrown, "snap"], [4, P(thrown, {"hips": Vector3(0.0, 0.34, -0.24), "ll": Vector3(0.10, -0.40, 0.26), "lr": Vector3(-0.10, 0.70, 0.10)})]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.6}
	# Braking out of a run or a dash: the front leg is a wall, the body comes after it.
	var skid: Dictionary = P(V, {"hips": Vector3(-0.02, -0.26, -0.36), "pelvis": Vector3(-22.0, 0.0, 50.0), "chest": Vector3(12.0, 0.0, 14.0), "look": Vector3(6.0, -6.0, 0.0), "ll": Vector3(0.14, 0.56, 0.0), "tl": 20.0, "yl": 24.0, "kl": Vector3(0.3, 1.0, 0.2), "lr": Vector3(-0.26, -0.46, 0.0), "tr": -44.0,
		"al": Vector3(0.62, 0.62, 0.16), "el": Vector3(0.8, -0.4, -0.7), "ar": Vector3(-0.86, -0.30, -0.10), "er": Vector3(-0.4, -1.0, 0.2)})
	out["brake_f"] = _brake(skid, P(skid, {"hips": Vector3(-0.02, -0.16, -0.32), "pelvis": Vector3(-6.0, 0.0, 42.0)}), V)
	var skid_low: Dictionary = P(skid, {"hips": Vector3(-0.02, -0.30, -0.46), "pelvis": Vector3(-14.0, 0.0, 52.0), "chest": Vector3(22.0, 0.0, 16.0), "al": Vector3(0.72, 0.52, 0.02), "ar": Vector3(-0.88, -0.24, 0.10)})
	var tip_on: Dictionary = P(V, {"hips": Vector3(-0.02, 0.06, -0.36), "pelvis": Vector3(24.0, 0.0, 30.0), "chest": Vector3(26.0, 0.0, 8.0), "al": Vector3(0.58, 0.56, -0.26), "ar": Vector3(-0.56, 0.16, -0.50)})
	out["stop"] = {"keys": [[0, skid, "hold"], [2, skid, "io"], [5, skid_low, "hold"], [8, skid_low, "snap"], [10, tip_on, "io"], [14, V]], "hold": 1, "in": 0.06, "feet": 0.0}

	# Dash: gone in one drawing. Each way has its own body, his face stays with the rival.
	var spear: Dictionary = P(V, {"hips": Vector3(0.0, 0.26, -0.34), "pelvis": Vector3(46.0, 0.0, 30.0), "chest": Vector3(16.0, 0.0, 14.0), "look": Vector3(10.0, 0.0, 0.0), "ll": Vector3(0.12, 0.58, 0.12), "tl": 6.0, "yl": 0.0, "kl": Vector3(0.1, 1.0, 0.3),
		"lr": Vector3(-0.15, -0.72, 0.12), "tr": -64.0, "yr": 14.0, "kr": Vector3(-0.4, 0.6, -1.0), "al": Vector3(0.28, 0.62, 0.20), "el": Vector3(0.9, -0.2, -0.6), "ar": Vector3(-0.34, -0.66, 0.10), "er": Vector3(-0.8, -0.2, 0.7), "pr": Vector3(0.6, 0.0, -1.0)})
	var spear_b: Dictionary = P(spear, {"hips": Vector3(0.0, 0.30, -0.32), "ar": Vector3(-0.40, -0.68, 0.18), "lr": Vector3(-0.15, -0.76, 0.17)})
	# Every way: the push off the floor on the first drawing, the flight held, then a brake of its own (brake_*), planted.
	var push_f: Dictionary = P(spear, {"hips": Vector3(0.0, 0.12, -0.30), "pelvis": Vector3(40.0, 0.0, 30.0), "lr": Vector3(-0.15, -0.70, 0.0), "tr": -58.0, "ll": Vector3(0.12, 0.34, 0.24), "tl": -16.0, "al": Vector3(0.24, 0.52, 0.0), "ar": Vector3(-0.36, -0.56, -0.06)})
	out["dash_f"] = _dash(push_f, spear, spear_b)
	var away: Dictionary = P(V, {"hips": Vector3(0.0, -0.22, -0.20), "pelvis": Vector3(-24.0, 0.0, 26.0), "chest": Vector3(34.0, 0.0, 10.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.13, 0.52, 0.12), "tl": 18.0, "kl": Vector3(0.2, 1.0, 0.2), "lr": Vector3(-0.20, -0.36, 0.05), "tr": -34.0,
		"al": Vector3(0.20, 0.52, 0.10), "ar": Vector3(0.12, 0.44, 0.02)})
	var push_b: Dictionary = P(away, {"hips": Vector3(0.0, -0.10, -0.28), "ll": Vector3(0.13, 0.60, 0.0), "tl": -20.0, "lr": Vector3(-0.20, -0.44, 0.10)})
	out["dash_b"] = _dash(push_b, away, P(away, {"ll": Vector3(0.13, 0.56, 0.18), "hips": Vector3(0.0, -0.24, -0.17)}))
	var dig: Dictionary = P(V, {"hips": Vector3(0.0, 0.02, -0.34), "pelvis": Vector3(34.0, 0.0, 26.0), "chest": Vector3(20.0, 0.0, 10.0), "look": Vector3(0.0, 0.0, 0.0), "ll": Vector3(0.15, 0.40, 0.0), "kl": Vector3(0.2, 1.0, 0.0), "lr": Vector3(-0.22, -0.58, 0.0), "tr": -30.0, "yr": 50.0,
		"al": Vector3(0.22, 0.50, -0.34), "ar": Vector3(-0.56, -0.24, 0.02), "er": Vector3(-0.4, -1.0, 0.3)})
	out["brake_b"] = _brake(dig, P(dig, {"hips": Vector3(0.0, -0.04, -0.36), "pelvis": Vector3(30.0, 0.0, 26.0)}), V)
	var slip_l: Dictionary = P(V, {"hips": Vector3(0.20, 0.02, -0.32), "pelvis": Vector3(14.0, 30.0, 10.0), "chest": Vector3(14.0, -10.0, 8.0), "look": Vector3(4.0, 12.0, 0.0), "ll": Vector3(0.62, 0.14, 0.10), "tl": -10.0, "yl": 26.0, "kl": Vector3(1.0, 0.9, 0.5), "lr": Vector3(-0.56, -0.10, 0.04), "tr": -46.0, "yr": 30.0, "kr": Vector3(-0.2, 1.0, 0.0),
		"al": Vector3(0.46, 0.44, -0.10), "ar": Vector3(-0.72, -0.18, 0.02), "er": Vector3(-0.2, -1.0, 0.3)})
	var push_l: Dictionary = P(slip_l, {"hips": Vector3(0.10, 0.02, -0.32), "lr": Vector3(-0.58, -0.10, 0.0), "tr": -34.0, "ll": Vector3(0.36, 0.16, 0.16)})
	out["dash_l"] = _dash(push_l, slip_l, P(slip_l, {"ar": Vector3(-0.72, -0.24, 0.10), "hips": Vector3(0.22, 0.02, -0.30)}))
	var dig_l: Dictionary = P(V, {"hips": Vector3(0.06, 0.0, -0.34), "pelvis": Vector3(16.0, -12.0, 16.0), "chest": Vector3(16.0, -6.0, 8.0), "ll": Vector3(0.56, 0.16, 0.0), "tl": 0.0, "yl": 34.0, "kl": Vector3(1.0, 0.9, 0.2), "lr": Vector3(-0.24, -0.20, 0.0), "tr": -16.0,
		"al": Vector3(0.50, 0.36, -0.20), "ar": Vector3(-0.36, 0.30, -0.10)})
	out["brake_l"] = _brake(dig_l, P(dig_l, {"hips": Vector3(0.10, 0.0, -0.36)}), V)
	var slip_r: Dictionary = P(V, {"hips": Vector3(-0.20, 0.02, -0.32), "pelvis": Vector3(14.0, -30.0, 34.0), "chest": Vector3(14.0, 10.0, 10.0), "look": Vector3(4.0, -12.0, 0.0), "lr": Vector3(-0.62, -0.02, 0.10), "tr": -10.0, "yr": 50.0, "kr": Vector3(-1.0, 0.8, 0.5), "ll": Vector3(0.54, 0.16, 0.04), "tl": -46.0, "yl": 10.0, "kl": Vector3(0.1, 1.0, 0.0),
		"al": Vector3(0.70, 0.28, 0.06), "el": Vector3(0.2, -1.0, 0.0), "ar": Vector3(0.10, 0.44, -0.06)})
	var push_r: Dictionary = P(slip_r, {"hips": Vector3(-0.10, 0.02, -0.32), "ll": Vector3(0.58, 0.12, 0.0), "tl": -34.0, "lr": Vector3(-0.36, 0.0, 0.16)})
	out["dash_r"] = _dash(push_r, slip_r, P(slip_r, {"al": Vector3(0.72, 0.22, 0.14), "hips": Vector3(-0.22, 0.02, -0.30)}))
	var dig_r: Dictionary = P(V, {"hips": Vector3(-0.06, 0.0, -0.34), "pelvis": Vector3(16.0, 12.0, 28.0), "chest": Vector3(16.0, 6.0, 8.0), "lr": Vector3(-0.56, -0.06, 0.0), "tr": 0.0, "yr": 56.0, "kr": Vector3(-1.0, 0.8, 0.2), "ll": Vector3(0.24, 0.24, 0.0), "tl": -10.0,
		"al": Vector3(0.40, 0.44, -0.10), "ar": Vector3(-0.44, 0.10, -0.24)})
	out["brake_r"] = _brake(dig_r, P(dig_r, {"hips": Vector3(-0.10, 0.0, -0.36)}), V)

	# Jump: up like a spring with one knee, over the top with everything open, down with the feet searching, and the floor takes it all.
	var up: Dictionary = P(V, {"hips": Vector3(0.02, 0.06, 0.04), "pelvis": Vector3(10.0, -4.0, 30.0), "chest": Vector3(-16.0, -8.0, 12.0), "look": Vector3(-6.0, 0.0, 0.0), "ll": Vector3(0.16, 0.34, 0.5), "tl": -30.0, "kl": Vector3(0.2, 1.0, 0.8), "lr": Vector3(-0.2, -0.36, -0.04), "tr": -62.0, "yr": 12.0, "kr": Vector3(-0.2, 1.0, 0.0),
		"al": Vector3(0.52, 0.3, 0.76), "el": Vector3(1.0, -0.4, -0.3), "ar": Vector3(-0.74, -0.24, -0.44), "er": Vector3(-0.7, -1.0, 0.1)})
	var top: Dictionary = P(up, {"pelvis": Vector3(24.0, 0.0, 20.0), "chest": Vector3(22.0, 0.0, 6.0), "ll": Vector3(0.26, 0.34, 0.56), "lr": Vector3(-0.28, -0.36, 0.46), "tr": -50.0, "al": Vector3(0.84, 0.3, 0.2), "ar": Vector3(-0.84, 0.08, 0.08), "er": Vector3(-0.5, -1.0, -0.2)})
	var down: Dictionary = P(top, {"pelvis": Vector3(-2.0, 0.0, 18.0), "chest": Vector3(14.0, 0.0, 6.0), "look": Vector3(14.0, 0.0, 0.0), "ll": Vector3(0.3, 0.38, 0.1), "tl": -24.0, "lr": Vector3(-0.36, -0.26, 0.24), "tr": -34.0, "al": Vector3(0.78, 0.16, 0.56), "el": Vector3(0.6, -0.7, -0.6), "ar": Vector3(-0.8, -0.04, 0.54), "er": Vector3(-0.5, -0.8, -0.6)})
	var crouch: Dictionary = P(V, {"hips": Vector3(0.0, -0.04, -0.54), "pelvis": Vector3(36.0, 0.0, 14.0), "chest": Vector3(38.0, 0.0, 2.0), "look": Vector3(24.0, 0.0, 0.0), "ll": Vector3(0.3, 0.24, 0.0), "lr": Vector3(-0.3, -0.18, 0.0), "tr": -16.0, "al": Vector3(0.58, -0.58, -0.3), "el": Vector3(0.3, -0.8, 0.5), "ar": Vector3(-0.58, -0.58, -0.3), "er": Vector3(-0.3, -0.8, 0.5)})
	var stretch: Dictionary = P(V, {"hips": Vector3(0.02, 0.1, 0.1), "pelvis": Vector3(4.0, -2.0, 16.0), "chest": Vector3(-20.0, -4.0, 4.0), "look": Vector3(-18.0, 0.0, 0.0), "ll": Vector3(0.14, -0.1, -0.06), "tl": -66.0, "kl": Vector3(0.2, 1.0, 0.0), "lr": Vector3(-0.16, -0.46, -0.1), "tr": -74.0, "yr": 10.0, "kr": Vector3(-0.2, 1.0, 0.0), "al": Vector3(0.84, 0.06, 0.40), "el": Vector3(1.0, -0.3, 0.0), "ar": Vector3(-0.74, -0.10, 0.50), "er": Vector3(-1.0, -0.3, 0.0)})
	var tuck: Dictionary = P(top, {"hips": Vector3(0.0, 0.02, 0.02), "pelvis": Vector3(16.0, 0.0, 16.0), "chest": Vector3(46.0, 0.0, 4.0), "look": Vector3(14.0, 0.0, 0.0), "ll": Vector3(0.24, 0.36, 0.54), "kl": Vector3(0.1, 1.0, 0.5), "lr": Vector3(-0.24, 0.06, 0.48), "tr": -40.0, "kr": Vector3(-0.1, 1.0, 0.5), "al": Vector3(0.62, 0.3, -0.4), "el": Vector3(0.9, -0.6, 0.0), "ar": Vector3(-0.62, 0.24, -0.44), "er": Vector3(-0.9, -0.6, 0.0)})
	out["jump"] = {"keys": [[0, crouch, "hold"], [1, crouch, "snap"], [2, stretch, "hold"], [5, stretch, "io"], [9, tuck]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.7}
	out["fall"] = {"keys": [[0, tuck, "io"], [5, down, "io"], [9, P(down, {"al": Vector3(0.60, 0.22, 0.47), "ar": Vector3(-0.64, -0.08, 0.46)}), "io"], [12, down]], "hold": 2, "in": 0.12, "feet": 0.0, "face": 0.7}
	var crash: Dictionary = P(V, {"hips": Vector3(-0.02, -0.02, -0.58), "pelvis": Vector3(33.0, 0.0, 24.0), "chest": Vector3(40.0, 4.0, 8.0), "look": Vector3(20.0, 0.0, 0.0), "ll": Vector3(0.4, 0.34, 0.0), "kl": Vector3(0.4, 1.0, 0.0), "lr": Vector3(-0.44, -0.28, 0.0), "tr": -34.0, "kr": Vector3(-0.9, 1.0, 0.0),
		"al": Vector3(0.4, 0.5, -0.7), "el": Vector3(1.0, -0.2, 0.0), "pl": Vector3(0.0, 0.2, -1.0), "ar": Vector3(-0.88, -0.18, 0.26), "er": Vector3(-0.4, -0.9, -0.2)})
	out["land"] = {"keys": [[0, crash, "hold"], [5, crash, "io"], [7, P(crash, {"hips": Vector3(-0.02, -0.02, -0.61)}), "io"], [12, P(crash, {"hips": Vector3(-0.02, -0.04, -0.44), "chest": Vector3(28.0, 4.0, 8.0)}), "io"], [18, V]], "hold": 1, "in": 0.05, "feet": 1.0}

	# Flicks back (swipe_steps.gd). The step: one hop behind the guard. The leap: up off both legs, over backwards in a ball, open again with the feet searching.
	var hop: Dictionary = P(V, {"hips": Vector3(0.0, -0.16, -0.20), "pelvis": Vector3(4.0, 0.0, 26.0), "chest": Vector3(26.0, 0.0, 10.0), "look": Vector3(2.0, 0.0, 0.0), "ll": Vector3(0.14, 0.34, 0.10), "tl": 12.0, "kl": Vector3(0.2, 1.0, 0.2), "lr": Vector3(-0.20, -0.40, 0.05), "tr": -34.0})
	var caught_up: Dictionary = P(V, {"hips": Vector3(0.0, -0.10, -0.32), "pelvis": Vector3(20.0, 0.0, 26.0), "chest": Vector3(22.0, 0.0, 8.0), "ll": Vector3(0.14, 0.26, 0.0), "lr": Vector3(-0.22, -0.50, 0.0), "tr": -28.0})
	out["step_b"] = {"keys": [[0, P(hop, {"ll": Vector3(0.14, 0.46, 0.0), "tl": -26.0, "lr": Vector3(-0.20, -0.30, 0.08)}), "hold"], [1, hop, "hold"], [3, hop, "snap"], [5, caught_up, "io"], [10, V]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.8}
	var spring: Dictionary = P(stretch, {"hips": Vector3(0.0, -0.10, 0.04), "pelvis": Vector3(-14.0, 0.0, 4.0), "chest": Vector3(-26.0, 0.0, 0.0), "look": Vector3(-30.0, 0.0, 0.0), "ll": Vector3(0.12, 0.34, -0.02), "tl": -60.0, "lr": Vector3(-0.14, 0.12, -0.04), "tr": -66.0, "al": Vector3(0.44, 0.24, 0.84), "ar": Vector3(-0.44, 0.16, 0.86)})
	var ball: Dictionary = P(tuck, {"pelvis": Vector3(0.0, 0.0, 0.0), "chest": Vector3(52.0, 0.0, 0.0), "look": Vector3(46.0, 0.0, 0.0), "hips": Vector3(0.0, 0.0, 0.06), "ll": Vector3(0.13, 0.34, 0.64), "tl": -30.0, "lr": Vector3(-0.13, 0.30, 0.58), "tr": -30.0, "al": Vector3(0.30, 0.50, -0.62), "el": Vector3(1.0, -0.2, 0.0), "ar": Vector3(-0.30, 0.50, -0.62), "er": Vector3(-1.0, -0.2, 0.0)})
	var opens: Dictionary = P(down, {"pelvis": Vector3(10.0, 0.0, 10.0), "chest": Vector3(24.0, 0.0, 4.0), "ll": Vector3(0.24, 0.42, 0.24), "lr": Vector3(-0.28, 0.02, 0.10)})
	out["leap_b"] = {"keys": [[0, P(spring, {"hips": Vector3(0.0, -0.10, -0.16), "chest": Vector3(-4.0, 0.0, 0.0), "al": Vector3(0.62, 0.52, 0.10), "ar": Vector3(-0.62, 0.46, 0.06), "tl": -40.0, "tr": -44.0}), "out"], [3, P(spring, {"roll": 34.0}), "io"], [6, P(ball, {"roll": 130.0}), "lin"], [11, P(ball, {"roll": 286.0}), "out"], [14, P(opens, {"roll": 348.0}), "out"], [17, P(down, {"roll": 360.0})]],
		"eyes": [[0, crouch, "hold"], [1, stretch, "io"], [6, tuck, "io"], [14, opens, "io"], [17, down]], "hold": 1, "in": 0.05, "feet": 0.0, "face": 0.2, "hands": "open"}
	# Round on the spot: head and shoulders go first, the feet are pulled after them (the body itself is turned by the game).
	var wind: Dictionary = P(V, {"hips": Vector3(0.0, 0.02, -0.34), "pelvis": Vector3(14.0, 0.0, 44.0), "chest": Vector3(16.0, 6.0, 30.0), "look": Vector3(4.0, 8.0, 62.0), "ll": Vector3(0.24, 0.12, 0.0), "tl": -26.0, "yl": -30.0, "lr": Vector3(-0.20, -0.22, 0.0), "tr": -40.0, "yr": 50.0, "al": Vector3(0.34, 0.60, -0.10), "ar": Vector3(-0.72, -0.20, -0.20)})
	var pulled: Dictionary = P(V, {"hips": Vector3(0.0, 0.0, -0.38), "pelvis": Vector3(16.0, 0.0, 6.0), "chest": Vector3(18.0, 0.0, -4.0), "look": Vector3(2.0, 0.0, 12.0), "ll": Vector3(0.30, 0.18, 0.02), "tl": -20.0, "lr": Vector3(-0.30, -0.26, 0.0), "tr": -36.0})
	out["about"] = {"keys": [[0, wind, "hold"], [3, wind, "io"], [6, pulled, "io"], [11, V]], "hold": 1, "in": 0.04, "feet": 0.0, "face": 0.0}

	# On the wall: straight up it, hands and feet; off it, a kick from both legs, a turn, open again.
	var climb: Dictionary = P(race, {"hips": Vector3(0.0, 0.06, -0.22), "pelvis": Vector3(20.0, 0.0, 0.0), "chest": Vector3(8.0, 0.0, 0.0), "look": Vector3(-20.0, 0.0, 0.0)})
	out["wall_climb"] = _cycle(climb, Vector3(0.0, 1.0, 0.0), {"stride": 0.70, "ground": 0.40, "drawings": 10, "lift": 0.20, "bob": 0.03, "twist": 12.0, "swing": 0.55, "lean": Vector3.ZERO, "wide": 0.13})
	var push: Dictionary = P(top, {"hips": Vector3(0.0, 0.20, 0.02), "pelvis": Vector3(26.0, 0.0, 6.0), "chest": Vector3(6.0, 0.0, 0.0), "look": Vector3(0.0, 0.0, 0.0), "ll": Vector3(0.10, -0.46, 0.10), "tl": -70.0, "kl": Vector3(0.2, 1.0, -0.4), "lr": Vector3(-0.10, -0.56, 0.18), "tr": -70.0, "kr": Vector3(-0.2, 1.0, -0.4), "al": Vector3(0.40, 0.62, 0.40), "ar": Vector3(-0.44, 0.54, 0.30)})
	var tucked: Dictionary = P(top, {"hips": Vector3(0.0, 0.0, 0.02), "pelvis": Vector3(14.0, 12.0, 30.0), "chest": Vector3(40.0, 10.0, 16.0), "look": Vector3(20.0, 0.0, 10.0), "ll": Vector3(0.16, 0.34, 0.46), "kl": Vector3(0.2, 1.0, 0.8), "lr": Vector3(-0.16, 0.1, 0.42), "tr": -40.0, "kr": Vector3(-0.2, 1.0, 0.8), "al": Vector3(0.20, 0.44, -0.40), "ar": Vector3(-0.10, 0.42, -0.44)})
	out["wall_jump"] = {"keys": [[0, push, "hold"], [2, push, "snap"], [5, tucked, "hold"], [7, tucked, "io"], [11, top]], "hold": 1, "in": 0.03, "feet": 0.0, "face": 0.4}

	# ---- blows ----------------------------------------------------------------------------------------------------------------------
	# Light 1: the lead fist, thrown from the hip up. Coil, one long drawing, and it stands in the rival's face.
	var jab_load: Dictionary = P(V, {"hips": Vector3(-0.05, -0.14, -0.3), "pelvis": Vector3(8.0, 0.0, 6.0), "chest": Vector3(16.0, 0.0, -12.0), "look": Vector3(8.0, 0.0, 0.0), "al": Vector3(-0.08, 0.36, -0.04), "el": Vector3(0.9, -0.4, -0.5), "ar": Vector3(-0.4, 0.2, -0.2), "tr": -10.0, "ll": Vector3(0.28, 0.4, 0.0)})
	var jab_long: Dictionary = P(V, {"hips": Vector3(0.0, 0.16, -0.24), "pelvis": Vector3(14.0, 0.0, 34.0), "chest": Vector3(16.0, 0.0, 14.0), "look": Vector3(8.0, 0.0, 0.0), "ll": Vector3(0.14, 0.54, 0.05), "tr": -34.0, "al": Vector3(0.40, 0.72, 0.02), "el": Vector3(0.8, 0.0, -0.8), "pl": Vector3(-0.4, 0.0, -1.0), "sl": 1.3, "ar": Vector3(0.08, 0.20, -0.30)})
	var jab_hit: Dictionary = P(V, {"hips": Vector3(0.04, 0.30, -0.36), "pelvis": Vector3(23.0, 2.0, 46.0), "chest": Vector3(14.0, 0.0, 22.0), "look": Vector3(8.0, -4.0, 0.0), "ll": Vector3(0.20, 0.72, 0.0), "kl": Vector3(0.24, 1.0, 0.1), "lr": Vector3(-0.3, -0.62, 0.0), "tr": -56.0, "yr": 26.0, "kr": Vector3(-0.4, 1.0, 0.0),
		"al": Vector3(0.93, 0.28, 0.08), "el": Vector3(0.2, 0.3, -1.0), "pl": Vector3(-0.2, 0.0, -1.0), "sl": 1.14, "ar": Vector3(-0.88, -0.26, -0.16), "er": Vector3(-0.3, -1.0, 0.0)})
	var jab_deep: Dictionary = P(jab_hit, {"hips": Vector3(0.05, 0.34, -0.38), "chest": Vector3(12.0, 0.0, 26.0)})
	out["light_1"] = {"keys": [[0, jab_load, "hold"], [1, jab_long, "hold"], [2, jab_hit, "hold"], [3, jab_hit, "out"], [5, jab_deep, "hold"], [6, jab_deep, "io"], [9, P(V, {"hips": Vector3(0.0, 0.08, -0.22), "al": Vector3(0.10, 0.46, -0.16), "ll": Vector3(0.17, 0.44, 0.04)}), "io"], [13, V]], "contact": 2, "reach": 1.204, "limb": "Hand_L", "hold": 1, "in": 0.05, "feet": 0.0}
	# Light 2: the back fist with the back leg behind it; the shoulders change places.
	var cross_load: Dictionary = P(V, {"hips": Vector3(-0.04, 0.06, -0.26), "pelvis": Vector3(10.0, 0.0, 50.0), "chest": Vector3(14.0, 0.0, 26.0), "look": Vector3(8.0, 0.0, 0.0), "ll": Vector3(0.17, 0.46, 0.0), "ar": Vector3(-0.10, -0.16, -0.34), "er": Vector3(-0.6, -1.0, 0.2), "al": Vector3(0.36, 0.40, 0.06), "kl": Vector3(0.0, 1.0, 0.0)})
	var cross_long: Dictionary = P(V, {"hips": Vector3(0.0, 0.22, -0.26), "pelvis": Vector3(16.0, 0.0, 4.0), "chest": Vector3(18.0, 0.0, -14.0), "look": Vector3(8.0, 0.0, 0.0), "ll": Vector3(0.17, 0.56, 0.0), "tr": -44.0, "yr": 20.0, "ar": Vector3(-0.04, 0.84, 0.02), "er": Vector3(-0.9, 0.0, -0.4), "pr": Vector3(0.2, 0.0, -1.0), "sr": 1.38, "al": Vector3(0.10, 0.30, -0.20)})
	var cross_hit: Dictionary = P(V, {"hips": Vector3(0.05, 0.36, -0.30), "pelvis": Vector3(22.0, -2.0, -30.0), "chest": Vector3(16.0, 0.0, -30.0), "look": Vector3(8.0, 4.0, 0.0), "ll": Vector3(0.18, 0.62, 0.0), "yl": 14.0, "kl": Vector3(0.5, 1.0, 0.0), "lr": Vector3(-0.14, -0.40, 0.0), "tr": -62.0, "yr": 4.0, "kr": Vector3(-0.1, 1.0, -0.2),
		"ar": Vector3(-0.72, 0.64, 0.04), "er": Vector3(-0.8, 0.0, -0.7), "pr": Vector3(0.2, 0.0, -1.0), "sr": 1.16, "al": Vector3(0.16, 0.16, -0.36), "el": Vector3(0.7, -1.0, 0.0)})
	var cross_deep: Dictionary = P(cross_hit, {"hips": Vector3(0.06, 0.40, -0.32), "chest": Vector3(15.0, 0.0, -34.0)})
	out["light_2"] = {"keys": [[0, cross_load, "hold"], [1, cross_long, "hold"], [2, cross_hit, "hold"], [3, cross_hit, "out"], [5, cross_deep, "hold"], [7, cross_deep, "io"], [10, P(V, {"hips": Vector3(0.0, 0.10, -0.24), "pelvis": Vector3(12.0, 0.0, 10.0), "chest": Vector3(18.0, 0.0, -4.0), "ar": Vector3(0.02, 0.30, -0.30), "ll": Vector3(0.17, 0.44, 0.03)}), "io"], [14, V]], "contact": 2, "limb": "Hand_R", "hold": 1, "in": 0.05, "feet": 0.0}
	# The kick (he only plays it as the rival): the back knee comes up past his hip, the standing foot turns, and the shin goes round into the ribs.
	var kick_load: Dictionary = P(V, {"hips": Vector3(0.02, 0.0, -0.22), "pelvis": Vector3(6.0, 0.0, 40.0), "chest": Vector3(12.0, 0.0, 30.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.14, 0.30, 0.0), "yl": 30.0, "kl": Vector3(0.4, 1.0, 0.0), "lr": Vector3(-0.42, -0.20, 0.12), "tr": -50.0, "yr": 30.0, "kr": Vector3(-0.8, 1.0, 0.0),
		"al": Vector3(0.50, 0.50, 0.10), "ar": Vector3(-0.60, 0.30, 0.10), "er": Vector3(-0.8, -0.6, -0.4)})
	var kick_up: Dictionary = P(kick_load, {"hips": Vector3(0.06, 0.12, -0.10), "pelvis": Vector3(-4.0, 14.0, 0.0), "chest": Vector3(10.0, -6.0, 14.0), "yl": 60.0, "lr": Vector3(-0.56, 0.16, 0.74), "tr": -50.0, "yr": 0.0, "kr": Vector3(-0.5, 1.0, 0.5), "al": Vector3(0.44, 0.40, 0.14), "ar": Vector3(-0.70, 0.10, -0.10)})
	var kick_hit: Dictionary = P(kick_load, {"hips": Vector3(0.08, 0.20, -0.06), "pelvis": Vector3(-10.0, 26.0, -60.0), "chest": Vector3(6.0, -12.0, 10.0), "look": Vector3(4.0, 0.0, 0.0), "yl": 80.0, "kl": Vector3(0.9, 0.6, 0.0), "lr": Vector3(-0.10, 1.10, 1.06), "tr": -60.0, "yr": -40.0, "kr": Vector3(0.2, 0.4, 1.0),
		"al": Vector3(0.40, 0.36, 0.20), "el": Vector3(0.8, -0.2, -0.8), "ar": Vector3(-0.72, -0.40, -0.30), "er": Vector3(-0.6, -1.0, 0.2)})
	var kick_thru: Dictionary = P(kick_hit, {"pelvis": Vector3(-6.0, 22.0, -78.0), "chest": Vector3(6.0, -10.0, -4.0), "lr": Vector3(0.20, 1.02, 0.94), "yr": -60.0})
	var kick_back: Dictionary = P(kick_hit, {"hips": Vector3(0.06, 0.16, -0.14), "pelvis": Vector3(2.0, 10.0, -30.0), "chest": Vector3(10.0, -4.0, 0.0), "yl": 50.0, "lr": Vector3(-0.14, 0.62, 0.30), "tr": -40.0, "yr": 0.0, "kr": Vector3(-0.2, 1.0, 0.2), "ar": Vector3(-0.66, 0.10, -0.30)})
	out["kick"] = {"keys": [[0, kick_load, "io"], [2, kick_up, "in"], [4, kick_hit, "hold"], [5, kick_hit, "out"], [7, kick_thru, "io"], [11, kick_back, "io"], [15, P(V, {"hips": Vector3(0.0, 0.06, -0.34), "pelvis": Vector3(14.0, 0.0, 10.0)}), "io"], [21, V]], "contact": 4, "limb": "Foot_R", "hold": 1, "in": 0.07, "feet": 0.0}
	# Light 2 of the string throws both of them into the air: he drops under everything and comes up with the lead fist until the floor lets him go.
	var rise_load: Dictionary = P(V, {"hips": Vector3(0.04, 0.02, -0.5), "pelvis": Vector3(24.0, 8.0, -4.0), "chest": Vector3(32.0, 6.0, -28.0), "look": Vector3(0.0, 6.0, 0.0), "ll": Vector3(0.32, 0.46, 0.0), "kl": Vector3(0.7, 1.0, 0.0), "tr": -36.0, "al": Vector3(0.56, 0.02, -0.62), "el": Vector3(0.7, -1.0, 0.0), "pl": Vector3(-0.3, 0.2, 1.0), "ar": Vector3(-0.4, 0.4, 0.1), "lr": Vector3(-0.38, -0.4, 0.0), "er": Vector3(-1.0, 0.0, -0.5)})
	var rise_long: Dictionary = P(V, {"hips": Vector3(0.02, 0.22, -0.18), "pelvis": Vector3(6.0, 0.0, 26.0), "chest": Vector3(0.0, 0.0, 10.0), "look": Vector3(-6.0, 0.0, 0.0), "ll": Vector3(0.16, 0.50, 0.0), "tr": -50.0, "yr": 16.0, "al": Vector3(0.44, 0.74, 0.16), "el": Vector3(0.5, 0.2, -1.0), "pl": Vector3(-0.5, -1.0, 0.4), "sl": 1.36, "ar": Vector3(-0.20, 0.10, -0.50)})
	var rise_hit: Dictionary = P(V, {"hips": Vector3(0.02, 0.36, -0.04), "pelvis": Vector3(10.0, -4.0, 44.0), "chest": Vector3(-4.0, -8.0, 24.0), "look": Vector3(-16.0, -6.0, 0.0), "ll": Vector3(0.22, 0.44, 0.44), "tl": -30.0, "kl": Vector3(0.2, 1.0, 0.6), "lr": Vector3(-0.20, 0.04, 0.02), "tr": -70.0, "yr": 10.0, "kr": Vector3(-0.2, 1.0, 0.0),
		"al": Vector3(0.74, 0.30, 0.60), "el": Vector3(0.7, 0.0, -0.8), "pl": Vector3(-0.3, -1.0, 0.0), "sl": 1.12, "ar": Vector3(-0.7, -0.2, -0.5), "er": Vector3(-0.5, -1.0, 0.1)})
	var rise_air: Dictionary = P(rise_hit, {"hips": Vector3(0.02, 0.30, 0.04), "pelvis": Vector3(-10.0, -4.0, 44.0), "el": Vector3(0.8, 0.6, -0.3), "chest": Vector3(-26.0, -10.0, 28.0), "al": Vector3(0.44, 0.24, 0.84), "ll": Vector3(0.2, 0.44, 0.4), "tl": -36.0, "kl": Vector3(0.2, 1.0, 0.7), "lr": Vector3(-0.24, -0.26, 0.0), "tr": -72.0, "ar": Vector3(-0.78, -0.24, -0.4)})
	out["launch"] = {"keys": [[0, rise_load, "hold"], [1, rise_long, "hold"], [2, rise_hit, "hold"], [4, rise_hit, "out"], [7, rise_air, "hold"], [11, rise_air, "io"], [16, top]], "contact": 2, "reach": 1.028, "limb": "Hand_L", "hold": 1, "in": 0.05, "feet": 0.0}
	# Light 3 sends them down again: one leg straight up past his own face, the arms low and wide, and the heel comes down through everything.
	var axe_load: Dictionary = P(top, {"hips": Vector3(0.0, 0.04, 0.02), "pelvis": Vector3(-20.0, 0.0, -14.0), "chest": Vector3(14.0, 0.0, -8.0), "look": Vector3(16.0, 0.0, 0.0), "ll": Vector3(0.12, 0.56, 0.72), "tl": -20.0, "yl": 0.0, "kl": Vector3(0.15, 0.4, 1.0), "lr": Vector3(-0.14, -0.30, 0.10), "tr": -70.0, "kr": Vector3(-0.2, 1.0, 0.0),
		"al": Vector3(0.86, -0.16, -0.34), "el": Vector3(0.2, -1.0, 0.2), "ar": Vector3(-0.86, -0.20, -0.20), "er": Vector3(-0.2, -1.0, 0.2)})
	var axe_deep: Dictionary = P(axe_load, {"hips": Vector3(0.0, 0.02, 0.06), "pelvis": Vector3(-46.0, 0.0, -16.0), "chest": Vector3(28.0, 0.0, -8.0), "ll": Vector3(0.10, 0.74, 1.66), "tl": 60.0, "kl": Vector3(0.1, -0.8, 0.6), "al": Vector3(0.90, -0.24, -0.10), "ar": Vector3(-0.90, -0.26, 0.02)})
	var axe_long: Dictionary = P(axe_deep, {"hips": Vector3(0.0, 0.08, 0.0), "pelvis": Vector3(-24.0, 0.0, -14.0), "ll": Vector3(0.10, 1.04, 1.36), "tl": 40.0, "kl": Vector3(0.1, -0.4, 1.0)})
	var axe_hit: Dictionary = P(axe_load, {"hips": Vector3(0.0, 0.10, -0.06), "pelvis": Vector3(12.0, 0.0, -10.0), "chest": Vector3(42.0, 0.0, -6.0), "look": Vector3(24.0, 0.0, 0.0), "ll": Vector3(0.08, 1.10, 0.62), "tl": 24.0, "kl": Vector3(0.1, 0.1, 1.0), "lr": Vector3(-0.16, -0.46, 0.22), "tr": -78.0,
		"al": Vector3(0.84, -0.50, 0.0), "ar": Vector3(-0.82, -0.54, 0.0)})
	var axe_land: Dictionary = P(crash, {"hips": Vector3(0.0, 0.16, -0.46), "pelvis": Vector3(26.0, 0.0, 10.0), "chest": Vector3(22.0, 0.0, 6.0), "look": Vector3(18.0, 0.0, 0.0), "ll": Vector3(0.20, 0.62, 0.0), "tl": 0.0, "lr": Vector3(-0.30, -0.44, 0.0), "tr": -58.0,
		"al": Vector3(0.80, -0.36, 0.10), "el": Vector3(0.2, -1.0, 0.2), "ar": Vector3(-0.84, -0.34, 0.12), "er": Vector3(-0.2, -1.0, 0.2)})
	out["light_3"] = {"keys": [[0, axe_load, "hold"], [1, axe_deep, "hold"], [3, axe_long, "hold"], [4, axe_hit, "hold"], [7, axe_hit, "in"], [9, axe_land, "hold"], [13, axe_land, "io"], [17, P(crash, {"hips": Vector3(0.0, 0.06, -0.34)}), "io"], [23, V]],
		"contact": 4, "reach": 1.065, "limb": "Foot_L", "hold": 1, "in": 0.06, "feet": 0.0}
	# What his own eyes see of the string: a fist comes out of a lower corner of the picture, big, beside the rival and not before him, is on him for three
	# drawings and is gone into its corner again. Hands from the shoulder, in arm lengths; the lens is a third of an arm above and inward of it.
	var low_l := Vector3(0.52, 0.52, -0.52)
	var low_r := Vector3(-0.52, 0.52, -0.52)
	var none: Dictionary = P(V, {"al": low_l, "el": Vector3(0.9, -0.5, -0.6), "pl": Vector3(-1.0, 0.0, -0.2), "ar": low_r, "er": Vector3(-0.9, -0.5, -0.6), "pr": Vector3(1.0, 0.0, -0.2)})
	var see: Dictionary = {
		"light_1": [[0, P(none, {"al": Vector3(0.44, 0.30, -0.12)}), "hold"], [1, P(none, {"al": Vector3(0.36, 0.66, 0.06), "sl": 1.25}), "hold"], [2, P(none, {"al": Vector3(0.02, 0.98, 0.10), "sl": 1.12}), "hold"], [4, P(none, {"al": Vector3(0.04, 0.96, 0.06)}), "snap"], [6, P(none, {"al": Vector3(0.50, 0.62, -0.20)}), "out"], [9, none, "hold"], [13, none]],
		"light_2": [[0, P(none, {"ar": Vector3(-0.44, 0.30, -0.12)}), "hold"], [1, P(none, {"ar": Vector3(-0.36, 0.66, 0.06), "sr": 1.25}), "hold"], [2, P(none, {"ar": Vector3(-0.02, 0.98, 0.10), "sr": 1.12}), "hold"], [4, P(none, {"ar": Vector3(-0.04, 0.96, 0.06)}), "snap"], [6, P(none, {"ar": Vector3(-0.50, 0.62, -0.20)}), "out"], [9, none, "hold"], [14, none]],
		"launch": [[0, P(none, {"al": Vector3(0.50, 0.44, -0.40)}), "hold"], [1, P(none, {"al": Vector3(0.40, 0.70, -0.16), "sl": 1.25, "pl": Vector3(-0.6, -1.0, 0.2)}), "hold"], [2, P(none, {"al": Vector3(0.10, 0.92, 0.22), "sl": 1.12, "pl": Vector3(-0.5, -1.0, 0.2)}), "hold"], [3, P(none, {"al": Vector3(0.34, 0.66, 0.66), "pl": Vector3(-0.5, -1.0, 0.0)}), "hold"], [7, P(none, {"al": Vector3(0.44, 0.58, 0.70), "pl": Vector3(-0.5, -1.0, 0.0)}), "io"], [11, P(none, {"al": Vector3(0.60, 0.56, 0.0)}), "out"], [16, none]],
		"light_3": [[0, P(none, {"ar": Vector3(-0.50, 0.50, 0.10)}), "hold"], [1, P(none, {"ar": Vector3(-0.50, 0.44, 0.72), "er": Vector3(-1.0, 0.0, 0.0)}), "hold"], [3, P(none, {"ar": Vector3(-0.34, 0.74, 0.62), "sr": 1.25, "er": Vector3(-1.0, 0.0, 0.0)}), "hold"], [4, P(none, {"ar": Vector3(-0.06, 0.96, 0.14), "sr": 1.12, "er": Vector3(-1.0, 0.0, 0.0)}), "hold"], [6, P(none, {"ar": Vector3(-0.30, 0.86, -0.30), "er": Vector3(-1.0, 0.0, 0.0)}), "out"], [9, none, "hold"], [23, none]],
	}
	for what: String in see:
		out[what]["eyes"] = see[what]
		out[what]["eyes_own"] = true
	out["light_3"]["eyes_limb"] = "Hand_R"
	# Heavy, the scythe: the fist starts behind his own back and takes the whole man round with it; the back leg leaves the floor.
	var scy_load: Dictionary = P(V, {"hips": Vector3(-0.12, -0.14, -0.36), "pelvis": Vector3(6.0, -8.0, 60.0), "chest": Vector3(10.0, -14.0, 44.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.3, 0.44, 0.0), "lr": Vector3(-0.42, -0.36, 0.0), "tr": -4.0, "yr": 64.0, "kr": Vector3(-1.0, 0.8, 0.0),
		"ar": Vector3(-0.86, -0.3, 0.24), "er": Vector3(-0.4, -1.0, 0.7), "pr": Vector3(0.3, 0.5, -1.0), "al": Vector3(0.7, 0.44, 0.1), "el": Vector3(0.9, -0.2, -0.6), "kl": Vector3(0.0, 1.0, 0.0)})
	var scy_deep: Dictionary = P(scy_load, {"hips": Vector3(-0.15, -0.2, -0.42), "pelvis": Vector3(6.0, -10.0, 68.0), "chest": Vector3(10.0, -16.0, 48.0), "ar": Vector3(-0.88, -0.3, 0.32)})
	var scy_long: Dictionary = P(V, {"hips": Vector3(0.02, 0.16, -0.26), "pelvis": Vector3(14.0, 6.0, 6.0), "chest": Vector3(14.0, 8.0, -10.0), "look": Vector3(8.0, 0.0, 0.0), "ll": Vector3(0.22, 0.52, 0.0), "lr": Vector3(-0.40, -0.26, 0.10), "tr": -40.0, "ar": Vector3(-0.92, 0.26, 0.10), "er": Vector3(-0.4, -0.4, 1.0), "pr": Vector3(0.6, 0.6, -0.6), "sr": 1.42, "al": Vector3(0.36, 0.10, -0.20)})
	var scy_hit: Dictionary = P(V, {"hips": Vector3(0.14, 0.42, -0.28), "pelvis": Vector3(20.0, 18.0, -34.0), "chest": Vector3(12.0, 14.0, -38.0), "look": Vector3(8.0, 10.0, 0.0), "ll": Vector3(0.3, 0.64, 0.0), "yl": -14.0, "kl": Vector3(0.6, 1.0, 0.0), "lr": Vector3(-0.57, -0.22, 0.39), "tr": -52.0, "yr": 30.0, "kr": Vector3(-1.0, 0.5, 0.2),
		"ar": Vector3(-0.60, 0.72, 0.06), "er": Vector3(-0.8, 0.1, 0.8), "pr": Vector3(0.5, -0.2, -0.8), "sr": 1.16, "al": Vector3(0.6, -0.34, -0.2), "el": Vector3(0.6, -1.0, 0.3)})
	var scy_push: Dictionary = P(scy_hit, {"hips": Vector3(0.15, 0.46, -0.3), "chest": Vector3(12.0, 14.0, -44.0), "lr": Vector3(-0.55, -0.17, 0.4)})
	var scy_thru: Dictionary = P(scy_hit, {"hips": Vector3(0.10, 0.42, -0.38), "pelvis": Vector3(26.0, 8.0, -58.0), "chest": Vector3(26.0, 4.0, -44.0), "look": Vector3(8.0, 6.0, 4.0), "lr": Vector3(-0.30, 0.24, 0.05), "tr": -20.0, "yr": -10.0, "kr": Vector3(-0.3, 1.0, 0.2), "ar": Vector3(0.12, 0.66, -0.40), "er": Vector3(-0.9, 0.3, 0.3), "al": Vector3(0.48, -0.44, -0.10)})
	out["heavy"] = {"keys": [[0, scy_load, "out"], [2, scy_deep, "hold"], [3, scy_long, "hold"], [4, scy_hit, "hold"], [5, scy_hit, "out"], [8, scy_push, "hold"], [9, scy_push, "snap"], [12, scy_thru, "hold"], [15, scy_thru, "io"], [19, P(V, {"hips": Vector3(0.0, 0.10, -0.30), "pelvis": Vector3(16.0, 0.0, -6.0), "chest": Vector3(24.0, 0.0, -8.0), "ar": Vector3(0.10, 0.30, -0.56), "lr": Vector3(-0.22, -0.02, 0.06)}), "io"], [25, V]], "contact": 4, "limb": "Hand_R", "hold": 1, "in": 0.07, "feet": 0.0}
	out["heavy"]["eyes"] = [[0, P(none, {"ar": Vector3(-0.44, 0.44, -0.04)}), "hold"], [1, P(none, {"ar": Vector3(-0.48, 0.46, 0.08), "er": Vector3(-1.0, -0.4, 0.2)}), "hold"], [3, P(none, {"ar": Vector3(-0.44, 0.80, 0.10), "er": Vector3(-1.0, 0.0, 0.2), "sr": 1.35}), "hold"], [4, P(none, {"ar": Vector3(-0.02, 0.98, 0.10), "er": Vector3(-1.0, 0.0, 0.2), "sr": 1.14}), "hold"],
		[6, P(none, {"ar": Vector3(0.10, 0.94, 0.0), "er": Vector3(-1.0, 0.0, 0.2)}), "snap"], [8, P(none, {"ar": Vector3(0.34, 0.52, -0.62)}), "out"], [12, none, "hold"], [25, none]]
	out["heavy"]["eyes_own"] = true

	# ---- guard ----------------------------------------------------------------------------------------------------------------------
	# A gate: square to the rival, feet far apart, deep in both knees, both forearms up like posts outside his shoulders.
	var shut: Dictionary = P(V, {"hips": Vector3(0.0, -0.10, -0.50), "pelvis": Vector3(8.0, 0.0, 28.0), "chest": Vector3(15.0, 0.0, 8.0), "look": Vector3(0.0, 0.0, 0.0), "ll": Vector3(0.52, 0.34, 0.0), "yl": 30.0, "kl": Vector3(0.9, 1.0, 0.0), "lr": Vector3(-0.56, -0.36, 0.0), "yr": 56.0, "kr": Vector3(-1.0, 0.4, 0.0), "tr": 0.0,
		"al": Vector3(0.74, 0.34, 0.36), "el": Vector3(0.8, 0.0, -1.3), "pl": Vector3(-0.3, -1.0, 0.0), "ar": Vector3(-0.76, 0.08, 0.36), "er": Vector3(-0.8, 0.0, -1.3), "pr": Vector3(0.3, -1.0, 0.0)})
	out["guard"] = {"keys": [[0, shut, "io"], [10, P(shut, {"hips": Vector3(0.0, -0.09, -0.43), "chest": Vector3(16.0, 0.0, 0.0)}), "io"], [20, shut]], "loop": true, "hold": 2, "in": 0.06, "feet": 1.0}
	# The blow that stops against it: the arms are crushed onto his chest, the body bends over them, he is driven back on his heels, then pushes the gate
	# open again. Two of them, one shoulder first and then the other.
	var crush: Dictionary = P(shut, {"hips": Vector3(0.0, -0.36, -0.52), "pelvis": Vector3(-8.0, 4.0, 30.0), "chest": Vector3(44.0, 8.0, 22.0), "look": Vector3(28.0, 6.0, 8.0), "tl": 26.0, "tr": 0.0, "kl": Vector3(0.6, 1.0, 0.0),
		"al": Vector3(0.10, 0.46, 0.26), "el": Vector3(0.9, 0.3, -0.9), "ar": Vector3(-0.16, 0.40, 0.14), "er": Vector3(-0.9, 0.3, -0.9)})
	var crush_b: Dictionary = P(crush, {"hips": Vector3(-0.08, -0.34, -0.48), "pelvis": Vector3(-14.0, -8.0, 14.0), "chest": Vector3(14.0, -14.0, -26.0), "look": Vector3(10.0, -10.0, -14.0), "al": Vector3(0.40, 0.40, 0.10), "ar": Vector3(-0.10, 0.44, 0.36)})
	var braced: Dictionary = P(shut, {"kl": Vector3(0.8, 1.0, 0.0), "hips": Vector3(0.02, -0.26, -0.52), "pelvis": Vector3(2.0, 2.0, 4.0), "chest": Vector3(32.0, 3.0, 8.0), "look": Vector3(18.0, 2.0, 4.0), "tl": 8.0, "al": Vector3(0.36, 0.42, 0.40), "ar": Vector3(-0.40, 0.38, 0.34)})
	out["guard_hit"] = {"keys": [[0, crush, "hold"], [3, crush, "out"], [7, braced, "io"], [13, shut]], "hold": 1, "in": 0.0, "feet": 1.0}
	out["guard_hit_b"] = {"keys": [[0, crush_b, "hold"], [3, crush_b, "out"], [7, P(braced, {"chest": Vector3(26.0, -4.0, -6.0)}), "io"], [13, shut]], "hold": 1, "in": 0.0, "feet": 1.0}
	# Parry: the lead arm comes from his own hip and rips the blow away outward; there it stands, arm, back and rear leg in one line, the other fist loaded low.
	var turn_away: Dictionary = P(V, {"hips": Vector3(0.14, 0.24, -0.34), "pelvis": Vector3(6.0, -6.0, 26.0), "chest": Vector3(2.0, -20.0, 14.0), "look": Vector3(4.0, -6.0, 0.0), "ll": Vector3(0.50, 0.50, 0.0), "yl": 24.0, "kl": Vector3(0.8, 1.0, 0.0), "lr": Vector3(-0.50, -0.50, 0.0), "tr": -40.0, "yr": 40.0, "kr": Vector3(-0.8, 0.8, 0.0),
		"al": Vector3(0.96, 0.10, 0.02), "el": Vector3(0.0, -0.4, -1.0), "pl": Vector3(0.0, -1.0, 0.2), "ar": Vector3(-0.70, -0.24, -0.50), "er": Vector3(-0.5, -1.0, 0.4)})
	var knock_in: Dictionary = P(turn_away, {"hips": Vector3(-0.02, 0.04, -0.38), "pelvis": Vector3(12.0, 0.0, 10.0), "chest": Vector3(22.0, 0.0, -14.0), "al": Vector3(0.10, 0.80, 0.10), "el": Vector3(0.9, 0.0, -0.5), "sl": 1.25, "ar": Vector3(-0.50, 0.10, -0.40)})
	var settle: Dictionary = P(turn_away, {"hips": Vector3(0.10, 0.18, -0.36), "chest": Vector3(6.0, -14.0, 14.0), "al": Vector3(0.92, 0.16, -0.08)})
	# Before his own eyes it is a smaller thing: the fist flies up beside the rival and stands there; an arm flung wide would leave the picture.
	var eye_long: Dictionary = P(V, {"hips": Vector3(0.02, 0.08, -0.32), "pelvis": Vector3(10.0, 0.0, 14.0), "chest": Vector3(12.0, 0.0, -6.0), "al": Vector3(-0.10, 0.62, 0.16), "sl": 1.2, "ar": Vector3(-0.62, -0.18, -0.24)})
	var eye_hit: Dictionary = P(eye_long, {"pelvis": Vector3(8.0, 0.0, 44.0), "chest": Vector3(4.0, -6.0, 34.0), "al": Vector3(0.86, 0.26, 0.34), "el": Vector3(0.6, -0.6, -0.8), "pl": Vector3(0.4, -1.0, 0.0), "sl": 1.0})
	out["parry"] = {"keys": [[0, knock_in, "hold"], [1, turn_away, "hold"], [6, turn_away, "io"], [9, settle, "io"], [16, V]], "eyes": [[0, eye_long, "hold"], [1, eye_hit, "hold"], [6, eye_hit, "io"], [16, V]], "hold": 1, "in": 0.0, "feet": 0.5}
	var palm_long: Dictionary = P(cross_long, {"ar": Vector3(0.02, 0.86, -0.10), "pr": Vector3(0.0, 1.0, -0.4)})
	var palm_hit: Dictionary = P(cross_hit, {"hips": Vector3(0.05, 0.42, -0.34), "ar": Vector3(-0.68, 0.68, -0.02), "fr": Vector3(-0.2, 0.3, 1.0), "pr": Vector3(-0.7, 0.8, 0.0)})
	out["riposte"] = {"keys": [[0, turn_away, "hold"], [1, palm_long, "hold"], [2, palm_hit, "hold"], [3, palm_hit, "out"], [7, P(palm_hit, {"hips": Vector3(0.06, 0.46, -0.36)}), "io"], [11, P(V, {"hips": Vector3(0.0, 0.10, -0.24), "pelvis": Vector3(12.0, 0.0, 10.0), "ar": Vector3(0.02, 0.30, -0.30)}), "io"], [15, V]], "contact": 2, "limb": "Hand_R", "hold": 1, "in": 0.0, "feet": 0.0, "hands_at": [[0, "fist", "claw"], [9, "fist", "fist"]]}

	# Parry and answer in one movement: the hand is on his wrist, sweeps the arm across him, and out of that turn comes the other fist, round, on the jaw.
	var sweep: Dictionary = P(turn_away, {"hips": Vector3(0.08, 0.16, -0.36), "pelvis": Vector3(10.0, -2.0, 20.0), "chest": Vector3(12.0, -8.0, 4.0), "al": Vector3(0.62, 0.62, 0.08), "el": Vector3(0.7, -0.3, -0.7), "sl": 1.1, "ar": Vector3(-0.62, -0.10, -0.42)})
	var answer_load: Dictionary = P(turn_away, {"hips": Vector3(0.12, 0.28, -0.34), "pelvis": Vector3(12.0, 0.0, 16.0), "chest": Vector3(12.0, -4.0, 4.0), "al": Vector3(0.80, 0.0, -0.10), "ar": Vector3(-0.90, 0.22, -0.10), "er": Vector3(-0.6, -0.8, 0.3)})
	var answer_long: Dictionary = P(cross_long, {"hips": Vector3(0.08, 0.30, -0.30), "ar": Vector3(-0.62, 0.74, 0.06), "er": Vector3(-1.0, 0.1, 0.4), "sr": 1.3, "al": Vector3(0.50, 0.10, -0.30)})
	var answer_hit: Dictionary = P(cross_hit, {"hips": Vector3(0.07, 0.40, -0.31), "pelvis": Vector3(18.0, -2.0, -38.0), "chest": Vector3(14.0, 0.0, -36.0), "al": Vector3(0.44, -0.10, -0.36), "er": Vector3(-1.0, 0.2, 0.5)})
	var answer_deep: Dictionary = P(answer_hit, {"hips": Vector3(0.08, 0.42, -0.33), "chest": Vector3(14.0, 0.0, -46.0)})
	out["parry_answer"] = {"keys": [[0, knock_in, "hold"], [1, sweep, "hold"], [2, turn_away, "hold"], [3, answer_load, "hold"], [4, answer_long, "hold"], [5, answer_hit, "hold"], [6, answer_hit, "out"], [9, answer_deep, "io"], [12, P(V, {"hips": Vector3(0.0, 0.10, -0.24), "pelvis": Vector3(12.0, 0.0, 10.0), "ar": Vector3(-0.10, 0.36, -0.20)}), "io"], [16, V]],
		"eyes": [[0, eye_long, "hold"], [1, eye_hit, "hold"], [3, P(eye_hit, {"ar": Vector3(-0.62, 0.20, -0.10)}), "hold"], [4, cross_long, "hold"], [5, cross_hit, "hold"], [6, cross_hit, "out"], [9, cross_deep, "io"], [16, V]], "contact": 5, "limb": "Hand_R", "hold": 1, "in": 0.0, "feet": 0.0}

	# The same against a kick: he sinks beside it, the hand scoops the shin low and takes it along the way it was going, and he comes up out of that with the fist.
	var scoop: Dictionary = P(V, {"hips": Vector3(-0.04, -0.02, -0.52), "pelvis": Vector3(16.0, 4.0, -4.0), "chest": Vector3(28.0, 10.0, -18.0), "look": Vector3(4.0, 0.0, 0.0), "ll": Vector3(0.40, 0.44, 0.0), "yl": 16.0, "kl": Vector3(0.7, 1.0, 0.0), "lr": Vector3(-0.44, -0.40, 0.0), "tr": -34.0, "yr": 40.0, "kr": Vector3(-0.9, 0.8, 0.0),
		"al": Vector3(-0.02, 0.72, -0.40), "el": Vector3(0.9, 0.1, -0.5), "pl": Vector3(0.6, 0.6, 0.0), "sl": 1.15, "ar": Vector3(-0.40, 0.34, 0.06)})
	var carry: Dictionary = P(scoop, {"hips": Vector3(0.08, 0.10, -0.48), "pelvis": Vector3(12.0, 0.0, 16.0), "chest": Vector3(22.0, 2.0, 4.0), "al": Vector3(0.60, 0.60, -0.46), "el": Vector3(0.8, -0.1, -0.5), "ar": Vector3(-0.56, 0.10, -0.24)})
	var let_go: Dictionary = P(turn_away, {"hips": Vector3(0.12, 0.20, -0.42), "pelvis": Vector3(8.0, -4.0, 28.0), "chest": Vector3(12.0, -8.0, 18.0), "al": Vector3(0.94, 0.14, -0.30), "ar": Vector3(-0.80, 0.10, -0.30), "er": Vector3(-0.6, -0.9, 0.3)})
	out["parry_leg"] = {"keys": [[0, scoop, "hold"], [1, carry, "hold"], [2, let_go, "hold"], [3, answer_load, "hold"], [4, answer_long, "hold"], [5, answer_hit, "hold"], [6, answer_hit, "out"], [9, answer_deep, "io"], [12, P(V, {"hips": Vector3(0.0, 0.10, -0.24), "pelvis": Vector3(12.0, 0.0, 10.0), "ar": Vector3(-0.10, 0.36, -0.20)}), "io"], [16, V]],
		"eyes": [[0, P(eye_long, {"al": Vector3(0.00, 0.72, -0.30)}), "hold"], [1, P(eye_hit, {"al": Vector3(0.70, 0.56, -0.24)}), "hold"], [3, P(eye_hit, {"al": Vector3(0.84, 0.30, -0.10), "ar": Vector3(-0.62, 0.20, -0.10)}), "hold"], [4, cross_long, "hold"], [5, cross_hit, "hold"], [6, cross_hit, "out"], [9, cross_deep, "io"], [16, V]], "contact": 5, "limb": "Hand_R", "hold": 1, "in": 0.0, "feet": 0.0}

	# ---- taking it ------------------------------------------------------------------------------------------------------------------
	# Light, three of them: hit on his Arm_L side, on his Arm_R side, in the body. Head and shoulders are gone from the blow in one drawing, go a little
	# farther in the next, and he drops back into the stance as fast.
	var snap: Dictionary = P(V, {"hips": Vector3(0.04, -0.24, -0.2), "pelvis": Vector3(-16.0, -10.0, 4.0), "chest": Vector3(-24.0, -16.0, -24.0), "look": Vector3(-34.0, -18.0, -44.0), "ll": Vector3(0.22, 0.34, 0.05), "tl": 22.0, "lr": Vector3(-0.34, -0.6, 0.0), "tr": -20.0, "al": Vector3(0.78, 0.36, 0.18), "el": Vector3(0.6, -0.7, -0.5), "ar": Vector3(-0.7, 0.2, -0.1), "er": Vector3(-0.6, -0.8, -0.2)})
	var from_l: Dictionary = P(V, {"hips": Vector3(-0.24, -0.20, -0.22), "pelvis": Vector3(-4.0, -20.0, 0.0), "chest": Vector3(-14.0, -34.0, -34.0), "look": Vector3(-14.0, -50.0, -58.0), "ll": Vector3(0.24, 0.30, 0.14), "tl": 24.0, "kl": Vector3(0.4, 1.0, 0.3), "lr": Vector3(-0.52, -0.42, 0.0), "tr": -10.0,
		"al": Vector3(0.90, 0.20, 0.30), "el": Vector3(0.3, -0.7, -0.4), "ar": Vector3(-0.66, -0.40, -0.50), "er": Vector3(-0.6, -0.8, 0.2)})
	var from_l2: Dictionary = P(from_l, {"hips": Vector3(-0.28, -0.24, -0.25), "chest": Vector3(-18.0, -38.0, -40.0), "look": Vector3(-20.0, -58.0, -50.0), "al": Vector3(0.84, 0.10, 0.48), "ll": Vector3(0.22, 0.28, 0.20)})
	var from_r: Dictionary = P(V, {"hips": Vector3(0.20, -0.18, -0.24), "pelvis": Vector3(-6.0, 20.0, 46.0), "chest": Vector3(-14.0, 34.0, 36.0), "look": Vector3(-14.0, 50.0, 58.0), "ll": Vector3(0.50, 0.30, 0.0), "yl": 24.0, "kl": Vector3(0.7, 1.0, 0.0), "lr": Vector3(-0.30, -0.52, 0.12), "tr": -60.0, "yr": 20.0,
		"ar": Vector3(-0.90, 0.20, 0.30), "er": Vector3(-0.3, -0.7, -0.4), "al": Vector3(0.66, -0.36, -0.52), "el": Vector3(0.6, -0.8, 0.2)})
	var from_r2: Dictionary = P(from_r, {"hips": Vector3(0.24, -0.22, -0.27), "chest": Vector3(-18.0, 38.0, 40.0), "look": Vector3(-20.0, 58.0, 50.0), "ar": Vector3(-0.84, 0.10, 0.48), "lr": Vector3(-0.30, -0.56, 0.18)})
	var belly: Dictionary = P(V, {"hips": Vector3(-0.02, -0.42, -0.24), "pelvis": Vector3(30.0, 4.0, 22.0), "chest": Vector3(47.0, 6.0, 4.0), "look": Vector3(28.0, 8.0, -8.0), "ll": Vector3(0.24, 0.20, 0.0), "tl": 16.0, "lr": Vector3(-0.30, -0.44, 0.0), "tr": -30.0, "kl": Vector3(0.2, 1.0, 0.0),
		"al": Vector3(0.40, 0.76, -0.42), "el": Vector3(0.9, 0.0, -0.3), "ar": Vector3(-0.34, 0.78, -0.40), "er": Vector3(-0.9, 0.0, -0.3)})
	var belly2: Dictionary = P(belly, {"hips": Vector3(-0.02, -0.50, -0.30), "chest": Vector3(56.0, 6.0, 4.0), "look": Vector3(38.0, 8.0, -10.0), "al": Vector3(-0.04, 0.42, -0.62), "ar": Vector3(0.02, 0.40, -0.66)})
	var again: Dictionary = P(V, {"hips": Vector3(-0.03, -0.18, -0.38), "pelvis": Vector3(18.0, 0.0, 30.0), "chest": Vector3(24.0, 2.0, 10.0), "look": Vector3(10.0, 0.0, 0.0)})
	for hit in [["hurt", from_l, from_l2], ["hurt_b", from_r, from_r2], ["hurt_c", belly, belly2]]:
		out[hit[0]] = {"keys": [[0, hit[1], "hold"], [1, hit[1], "out"], [3, hit[2], "hold"], [4, hit[2], "snap"], [7, again, "io"], [11, V]], "hold": 1, "in": 0.0, "feet": 0.3, "face": 0.1}
	# Heavy: he folds round the blow, both arms fly ahead, then he is thrown back on his heels and catches himself on one hand.
	var fold: Dictionary = P(V, {"hips": Vector3(0.0, -0.36, -0.26), "pelvis": Vector3(38.0, 0.0, 14.0), "chest": Vector3(44.0, 0.0, 4.0), "look": Vector3(40.0, 6.0, 0.0), "ll": Vector3(0.20, 0.34, 0.04), "tl": 20.0, "lr": Vector3(-0.22, -0.22, 0.03), "tr": 10.0, "yr": 20.0, "al": Vector3(0.26, 0.82, -0.36), "el": Vector3(0.9, 0.0, -0.4), "pl": Vector3(0.0, 0.0, -1.0), "ar": Vector3(-0.12, 0.84, -0.40), "er": Vector3(-0.9, 0.0, -0.4), "pr": Vector3(0.0, 0.0, -1.0), "kl": Vector3(0.2, 1.0, 0.0)})
	var off: Dictionary = P(V, {"hips": Vector3(0.12, -0.3, -0.1), "pelvis": Vector3(-20.0, 24.0, 14.0), "chest": Vector3(-26.0, 24.0, -22.0), "look": Vector3(-34.0, 18.0, -34.0), "ll": Vector3(0.46, 0.6, 0.44), "tl": 24.0, "kl": Vector3(0.5, 1.0, 0.4), "lr": Vector3(-0.22, -0.54, 0.0), "tr": -34.0, "yr": 30.0, "kr": Vector3(-0.4, 1.0, 0.0), "al": Vector3(0.66, 0.7, 0.3), "el": Vector3(0.5, -0.6, -0.6), "pl": Vector3(0.0, 0.0, -1.0), "ar": Vector3(-0.2, 0.88, 0.26), "er": Vector3(-0.7, -0.2, -0.7), "pr": Vector3(0.0, 0.0, -1.0)})
	var off2: Dictionary = P(off, {"hips": Vector3(0.2, -0.44, -0.14), "pelvis": Vector3(-26.0, 30.0, 8.0), "chest": Vector3(-30.0, 26.0, -26.0), "ll": Vector3(0.56, 0.5, 0.58), "lr": Vector3(-0.2, -0.6, 0.0), "tr": -44.0})
	var catch: Dictionary = P(V, {"hips": Vector3(0.22, -0.4, -0.4), "pelvis": Vector3(2.0, 24.0, -6.0), "chest": Vector3(8.0, 18.0, -18.0), "look": Vector3(2.0, 8.0, -6.0), "ll": Vector3(0.7, 0.06, 0.0), "kl": Vector3(0.8, 1.0, 0.0), "yl": 34.0, "lr": Vector3(-0.34, -0.52, 0.0), "tr": -40.0, "al": Vector3(0.9, -0.1, 0.3), "el": Vector3(0.2, -1.0, -0.3), "ar": Vector3(-0.3, 0.74, -0.16), "er": Vector3(-0.9, -0.3, -0.3)})
	out["hurt_heavy"] = {"keys": [[0, off, "out"], [4, off2, "hold"], [6, off2, "in"], [9, catch, "hold"], [12, catch, "io"], [15, P(catch, {"hips": Vector3(0.12, -0.32, -0.44)}), "io"], [22, V]], "hold": 1, "in": 0.05, "feet": 0.0, "face": 0.1, "hands_at": [[0, "open", "open"], [14, "fist", "fist"]]}
	# Knocked down: through the air on his back, the floor, a bounce, and still. Getting up: over one shoulder onto a knee.
	var fly: Dictionary = {"hips": Vector3(0.0, -0.10, -0.32), "pelvis": Vector3(-58.0, 6.0, 10.0), "chest": Vector3(-10.0, 0.0, 10.0), "look": Vector3(-34.0, 0.0, 14.0), "ll": Vector3(0.18, 0.62, 0.62), "tl": -20.0, "kl": Vector3(0.3, 0.3, 1.0), "lr": Vector3(-0.20, 0.50, 0.38), "tr": -30.0, "kr": Vector3(-0.3, 0.4, 1.0),
		"al": Vector3(0.62, 0.46, 0.42), "el": Vector3(0.5, -0.6, -0.6), "ar": Vector3(-0.66, 0.36, 0.34), "er": Vector3(-0.5, -0.6, -0.6)}
	# The floor: the back is stopped, arms and legs are not. One small bounce, limp; down again; he slides on, the legs fall one after the other; still.
	var slam: Dictionary = {"hips": Vector3(0.0, -0.10, -0.90), "pelvis": Vector3(-84.0, 0.0, 6.0), "chest": Vector3(10.0, 0.0, 0.0), "look": Vector3(-46.0, 0.0, 12.0), "ll": Vector3(0.26, 0.50, 0.74), "tl": -30.0, "kl": Vector3(0.4, 0.2, 1.0), "lr": Vector3(-0.24, 0.62, 0.56), "tr": -40.0, "kr": Vector3(-0.4, 0.2, 1.0),
		"al": Vector3(0.66, 0.66, 0.14), "el": Vector3(0.3, -0.2, -0.4), "pl": Vector3(0.0, 1.0, 0.0), "ar": Vector3(-0.70, 0.62, 0.04), "er": Vector3(-0.3, -0.2, -0.4), "pr": Vector3(0.0, 1.0, 0.0)}
	var bounce: Dictionary = P(slam, {"hips": Vector3(0.0, -0.12, -0.72), "pelvis": Vector3(-86.0, 0.0, 6.0), "chest": Vector3(-24.0, 0.0, 0.0), "look": Vector3(-100.0, 0.0, 12.0), "ll": Vector3(0.24, 0.72, 0.10), "tl": -34.0, "lr": Vector3(-0.22, 0.78, 0.04), "tr": -20.0, "al": Vector3(0.84, 0.10, -0.24), "ar": Vector3(-0.84, 0.06, -0.28)})
	var flat: Dictionary = P(slam, {"look": Vector3(-64.0, 0.0, 20.0), "ll": Vector3(0.24, 0.46, 0.24), "tl": -10.0, "lr": Vector3(-0.20, 0.80, 0.12), "tr": 20.0, "al": Vector3(0.86, 0.24, 0.06), "ar": Vector3(-0.80, 0.30, -0.16)})
	var lie: Dictionary = P(slam, {"chest": Vector3(6.0, 0.0, 0.0), "look": Vector3(-76.0, 0.0, 26.0), "ll": Vector3(0.24, 0.52, 0.0), "tl": 0.0, "lr": Vector3(-0.18, 0.84, 0.02), "tr": 40.0, "al": Vector3(0.80, 0.02, -0.40), "ar": Vector3(-0.74, 0.06, -0.52)})
	out["fly"] = {"keys": [[0, P(fold, {"hips": Vector3(0.0, -0.20, -0.20)}), "out"], [4, fly, "io"], [10, P(fly, {"pelvis": Vector3(-74.0, 6.0, 10.0), "ll": Vector3(0.18, 0.60, 0.70)}), "io"], [16, fly]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.0, "hands": "open"}
	out["down"] = {"keys": [[0, slam, "in"], [2, bounce, "out"], [4, P(bounce, {"hips": Vector3(0.0, -0.13, -0.69)}), "in"], [6, flat, "hold"], [7, flat, "io"], [12, lie, "hold"], [36, lie]], "hold": 1, "in": 0.04, "feet": 0.0, "face": 0.0, "hands": "open"}
	var sit: Dictionary = {"hips": Vector3(0.06, -0.12, -0.72), "pelvis": Vector3(-24.0, -20.0, -20.0), "chest": Vector3(34.0, -8.0, -8.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.24, 0.44, 0.0), "tl": 0.0, "kl": Vector3(0.5, 0.6, 1.0), "lr": Vector3(-0.50, 0.44, 0.02), "tr": -20.0, "yr": 50.0, "kr": Vector3(-0.6, 0.8, 1.0),
		"al": Vector3(0.30, 0.50, -0.20), "ar": Vector3(-0.52, -0.40, -0.72), "er": Vector3(-0.6, -1.0, 0.4), "pr": Vector3(0.0, 0.0, -1.0)}
	var kneel: Dictionary = P(V, {"hips": Vector3(-0.02, -0.06, -0.52), "pelvis": Vector3(30.0, 4.0, 20.0), "chest": Vector3(40.0, 8.0, 4.0), "look": Vector3(16.0, 0.0, 0.0), "ll": Vector3(0.28, 0.36, 0.0), "lr": Vector3(-0.28, -0.36, 0.0), "tr": -64.0, "yr": 10.0, "kr": Vector3(-0.3, 1.0, -0.4), "al": Vector3(0.36, 0.42, -0.58), "el": Vector3(1.0, -0.3, 0.2), "pl": Vector3(0.0, 0.0, -1.0), "ar": Vector3(-0.48, 0.16, -0.8), "er": Vector3(-1.0, -0.6, 0.1), "kl": Vector3(0.3, 1.0, 0.0)})
	out["getup"] = {"keys": [[0, lie, "io"], [3, lie, "in"], [9, sit, "io"], [12, sit, "io"], [18, kneel, "hold"], [21, P(kneel, {"hips": Vector3(-0.02, -0.08, -0.53), "chest": Vector3(44.0, 8.0, 4.0), "pelvis": Vector3(26.0, 4.0, 20.0)}), "io"], [25, P(kneel, {"hips": Vector3(-0.02, -0.08, -0.44)}), "io"], [31, V]], "hold": 2, "in": 0.1, "feet": 0.0, "face": 0.5, "hands_at": [[0, "open", "open"], [14, "fist", "open"], [24, "fist", "fist"]]}

	# ---- the end of a round -----------------------------------------------------------------------------------------------------------
	# Win: he does not cheer. He turns half away, rolls one shoulder and looks back over it.
	var turned: Dictionary = {"hips": Vector3(0.0, 0.0, -0.05), "pelvis": Vector3(-2.0, 0.0, -58.0), "chest": Vector3(-4.0, 0.0, -12.0), "look": Vector3(-4.0, 0.0, -30.0), "ll": Vector3(0.12, 0.10, 0.0), "yl": -34.0, "lr": Vector3(-0.12, -0.08, 0.0), "yr": 70.0, "kl": Vector3(0.6, 1.0, 0.0), "kr": Vector3(0.6, 1.0, 0.0), "tl": 0.0, "tr": 0.0,
		"al": Vector3(0.26, 0.10, -0.90), "el": Vector3(0.5, -1.0, 0.0), "pl": Vector3(-1.0, 0.0, 0.0), "ar": Vector3(-0.24, 0.10, -0.90), "er": Vector3(-0.5, -1.0, 0.0), "pr": Vector3(1.0, 0.0, 0.0)}
	var roll_up: Dictionary = P(turned, {"chest": Vector3(-8.0, -8.0, -18.0), "look": Vector3(-6.0, -12.0, -20.0), "al": Vector3(0.40, 0.30, -0.50), "el": Vector3(0.8, -0.6, 0.3)})
	var over: Dictionary = P(turned, {"chest": Vector3(-8.0, 2.0, -10.0), "look": Vector3(-10.0, -6.0, 14.0), "al": Vector3(-0.10, 0.40, -0.50), "el": Vector3(1.0, 0.0, -0.3), "pl": Vector3(-0.3, -1.0, 0.0)})
	out["win"] = {"keys": [[0, V, "io"], [10, turned, "io"], [15, turned, "io"], [20, roll_up, "io"], [27, turned, "io"], [36, over, "hold"], [54, over]], "hold": 2, "in": 0.2, "feet": 0.0, "face": 0.0}
	# Lose: the knees go first, one after the other; he stays up on them for a breath, then falls on his face.
	var knees: Dictionary = {"hips": Vector3(0.0, -0.10, -0.50), "pelvis": Vector3(4.0, 0.0, 8.0), "chest": Vector3(16.0, 6.0, 4.0), "look": Vector3(34.0, 10.0, 6.0), "ll": Vector3(0.16, -0.30, 0.0), "tl": -78.0, "yl": 0.0, "kl": Vector3(0.2, 1.0, -0.6), "lr": Vector3(-0.17, -0.38, 0.0), "tr": -80.0, "yr": 0.0, "kr": Vector3(-0.2, 1.0, -0.6),
		"al": Vector3(0.22, 0.12, -0.92), "el": Vector3(0.4, -1.0, 0.0), "pl": Vector3(-1.0, 0.0, 0.0), "ar": Vector3(-0.22, 0.10, -0.92), "er": Vector3(-0.4, -1.0, 0.0), "pr": Vector3(1.0, 0.0, 0.0)}
	var tip: Dictionary = P(knees, {"hips": Vector3(0.0, 0.10, -0.60), "pelvis": Vector3(46.0, 0.0, 8.0), "chest": Vector3(20.0, 6.0, 4.0), "look": Vector3(60.0, 10.0, 6.0), "al": Vector3(0.30, 0.20, -0.86), "ar": Vector3(-0.30, 0.10, -0.86)})
	var prone: Dictionary = {"hips": Vector3(0.0, 0.10, -0.90), "pelvis": Vector3(84.0, 0.0, 6.0), "chest": Vector3(-4.0, 0.0, 0.0), "look": Vector3(80.0, 0.0, 50.0), "ll": Vector3(0.16, -0.68, 0.0), "tl": -84.0, "yl": 10.0, "kl": Vector3(0.6, 0.4, -1.0), "lr": Vector3(-0.17, -0.74, 0.0), "tr": -84.0, "yr": 10.0, "kr": Vector3(-0.6, 0.4, -1.0),
		"al": Vector3(0.60, 0.16, 0.10), "el": Vector3(1.0, -0.2, 0.3), "ar": Vector3(-0.70, 0.02, -0.56), "er": Vector3(-1.0, 0.0, 0.0), "pr": Vector3(0.0, -1.0, 0.0)}
	out["lose"] = {"keys": [[0, snap, "hold"], [3, snap, "in"], [9, knees, "out"], [11, P(knees, {"hips": Vector3(0.0, -0.10, -0.54), "chest": Vector3(22.0, 6.0, 4.0)}), "io"], [20, knees, "in"], [24, tip, "in"], [27, prone, "out"], [29, P(prone, {"hips": Vector3(0.0, 0.10, -0.87)}), "io"], [31, prone, "hold"], [34, prone]], "hold": 1, "in": 0.03, "feet": 0.0, "face": 0.0, "hands": "open"}
	# Intro: he comes out of the smoke already in his stance, plants the front foot, and the floor hears it.
	var enter: Dictionary = P(tall, {"hips": Vector3(0.0, -0.50, -0.06), "ll": Vector3(0.12, -0.14, 0.0), "lr": Vector3(-0.12, -0.72, 0.0), "tr": -40.0, "al": Vector3(0.24, 0.12, -0.88), "el": Vector3(0.5, -1.0, 0.0)})
	var enter_mid: Dictionary = P(tall, {"hips": Vector3(0.0, -0.22, -0.05), "ll": Vector3(0.12, -0.14, 0.0), "tl": -18.0, "lr": Vector3(-0.12, 0.02, 0.18), "tr": -10.0, "kr": Vector3(-0.2, 1.0, 0.5), "al": Vector3(0.24, 0.12, -0.88), "el": Vector3(0.5, -1.0, 0.0)})
	var stamp_up: Dictionary = P(V, {"hips": Vector3(0.0, -0.06, -0.06), "chest": Vector3(-2.0, 0.0, 12.0), "ll": Vector3(0.16, 0.24, 0.30), "kl": Vector3(0.2, 1.0, 0.7), "lr": Vector3(-0.20, -0.22, 0.0), "tr": 0.0})
	out["intro"] = {"keys": [[0, enter, "io"], [8, enter_mid, "io"], [14, P(tall, {"lr": Vector3(-0.18, 0.10, 0.0)}), "io"], [20, tall, "io"], [25, stamp_up, "in"], [27, P(V, {"hips": Vector3(0.0, 0.0, -0.30), "chest": Vector3(24.0, 0.0, 12.0)}), "hold"], [32, P(V, {"hips": Vector3(0.0, 0.0, -0.27)}), "io"], [38, V]], "hold": 2, "in": 0.0, "feet": 0.0}

	# ---- the rest of what the game asks for --------------------------------------------------------------------------------------------
	# Feint: half a jab, and the elbow that was meant.
	var elbow_hit: Dictionary = P(jab_hit, {"al": Vector3(0.20, 0.46, 0.10), "el": Vector3(0.6, 1.0, 0.3), "pl": Vector3(0.0, -0.5, -1.0), "hips": Vector3(0.05, 0.42, -0.26)})
	out["feint"] = {"keys": [[0, P(jab_load, {"hips": Vector3(0.0, 0.06, -0.24)}), "hold"], [1, P(jab_long, {"sl": 1.1, "al": Vector3(0.16, 0.42, 0.06), "el": Vector3(0.9, 0.4, 0.1)}), "hold"], [2, elbow_hit, "hold"], [7, elbow_hit, "io"], [13, V]], "contact": 2, "reach": 0.944, "limb": "Elbow_L", "hold": 1, "in": 0.05, "feet": 0.0}
	# The fake that a half swipe starts: the lead hand loads and comes round as a hook, half of it, and hangs there until the thumb has decided.
	var hook_load: Dictionary = P(V, {"hips": Vector3(0.04, -0.06, -0.28), "pelvis": Vector3(10.0, 0.0, 14.0), "chest": Vector3(12.0, 0.0, -16.0), "look": Vector3(6.0, 0.0, 0.0), "al": Vector3(0.86, 0.10, 0.02), "el": Vector3(0.4, -1.0, 0.2), "pl": Vector3.ZERO, "ar": Vector3(-0.40, 0.42, 0.10), "er": Vector3(-0.6, 0.0, -1.0)})
	var hook_mid: Dictionary = P(V, {"hips": Vector3(0.04, 0.08, -0.28), "pelvis": Vector3(14.0, 0.0, 40.0), "chest": Vector3(12.0, 0.0, 14.0), "look": Vector3(6.0, 0.0, 0.0), "tr": -30.0, "al": Vector3(0.90, 0.40, 0.16), "el": Vector3(0.6, -0.6, 0.7), "pl": Vector3.ZERO, "sl": 1.2, "ar": Vector3(-0.40, 0.36, 0.06), "er": Vector3(-0.6, 0.0, -1.0)})
	var hook_half: Dictionary = P(hook_mid, {"hips": Vector3(0.03, 0.14, -0.30), "pelvis": Vector3(14.0, -2.0, 52.0), "chest": Vector3(12.0, 0.0, 26.0), "tr": -44.0, "al": Vector3(0.72, 0.54, 0.18), "sl": 1.0})
	var hook_far: Dictionary = P(hook_half, {"hips": Vector3(0.02, 0.17, -0.31), "pelvis": Vector3(14.0, -2.0, 58.0), "chest": Vector3(12.0, 0.0, 32.0)})
	var fake: Dictionary = {"keys": [[0, hook_load, "hold"], [1, hook_mid, "hold"], [2, hook_half, "out"], [6, hook_far, "io"], [10, hook_far]], "hold": 1, "in": 0.03, "feet": 0.4}
	# And what was meant: he goes on round the same way, shows his back, the eyes come over the other shoulder first, and the elbow of the far arm arrives.
	var folded: Dictionary = P(V, {"hips": Vector3(0.0, 0.0, -0.26), "pelvis": Vector3(12.0, 0.0, 0.0), "chest": Vector3(14.0, 0.0, 24.0), "ll": Vector3(0.20, 0.16, 0.0), "yl": 6.0, "kl": Vector3(0.2, 1.0, 0.0), "tl": -20.0, "lr": Vector3(-0.20, -0.18, 0.05), "yr": 14.0, "kr": Vector3(-0.3, 1.0, 0.0), "tr": -34.0,
		"al": Vector3(0.28, 0.40, 0.04), "el": Vector3(0.8, -0.2, -0.9), "ar": Vector3(-0.24, 0.40, 0.06), "er": Vector3(-1.0, -0.2, -0.3), "pl": Vector3.ZERO, "pr": Vector3.ZERO})
	var round_spot := Vector2(0.10, 0.12)
	var bow_out: Dictionary = P(folded, {"hips": Vector3(0.0, 0.0, -0.34), "chest": Vector3(12.0, 0.0, 30.0), "ar": Vector3(-0.34, 0.30, 0.10), "er": Vector3(-1.0, -0.2, 0.2), "al": Vector3(0.50, 0.20, -0.20)})
	var bow_hit: Dictionary = P(folded, {"hips": Vector3(-0.22, 0.0, -0.36), "pelvis": Vector3(4.0, -22.0, 0.0), "chest": Vector3(4.0, -14.0, 26.0), "ll": Vector3(0.52, -0.04, 0.0), "yl": 30.0, "kl": Vector3(0.6, 0.8, 0.0), "lr": Vector3(-0.62, 0.08, 0.0), "kr": Vector3(-1.0, 0.6, 0.0), "tr": 0.0, "yr": 70.0, "tl": -44.0,
		"ar": Vector3(-0.30, 0.26, 0.10), "er": Vector3(-1.0, 0.0, 0.30), "al": Vector3(0.92, -0.10, 0.10), "el": Vector3(0.3, -0.8, -0.4)})
	var bow_deep: Dictionary = P(bow_hit, {"hips": Vector3(-0.26, 0.0, -0.38), "chest": Vector3(6.0, -16.0, 36.0)})
	var spin: Dictionary = {"keys": [[0, P(spun(folded, 62.0, round_spot), {"look": Vector3(6.0, 0.0, 20.0)}), "hold"], [1, P(spun(folded, 104.0, round_spot), {"look": Vector3(6.0, 0.0, 56.0)}), "hold"], [2, P(spun(folded, 146.0, round_spot), {"look": Vector3(8.0, 0.0, 120.0)}), "hold"],
		[3, P(spun(folded, 186.0, round_spot), {"look": Vector3(6.0, 0.0, 270.0)}), "hold"], [4, P(spun(bow_out, 218.0, round_spot), {"look": Vector3(4.0, 0.0, 312.0)}), "hold"], [5, P(spun(bow_out, 246.0, round_spot), {"look": Vector3(4.0, 0.0, 336.0), "sr": 1.16}), "hold"],
		[6, P(spun(bow_hit, 262.0, round_spot), {"look": Vector3(4.0, 0.0, 348.0)}), "hold"], [7, P(spun(bow_hit, 262.0, round_spot), {"look": Vector3(4.0, 0.0, 348.0)}), "out"], [10, P(spun(bow_deep, 270.0, round_spot), {"look": Vector3(4.0, 0.0, 352.0)}), "io"],
		[13, P(spun(folded, 326.0, round_spot), {"look": Vector3(6.0, 0.0, 360.0)}), "io"], [17, P(spun(V, 360.0, round_spot), {"look": Vector3(4.0, -3.0, 360.0)})]],
		"contact": 6, "limb": "Elbow_R", "hold": 1, "in": 0.04, "feet": 0.0, "face": 0.0, "eyes_own": true,
		"eyes": [[0, P(none, {"al": Vector3(0.30, 0.74, 0.0)}), "hold"], [1, P(none, {"al": Vector3(0.50, 0.50, -0.30)}), "hold"], [2, none, "hold"], [4, P(none, {"ar": Vector3(-0.60, 0.40, -0.06), "er": Vector3(-1.0, 0.3, 0.2)}), "hold"], [5, P(none, {"ar": Vector3(-0.30, 0.50, 0.12), "er": Vector3(-1.0, 0.8, 0.3)}), "hold"],
			[6, P(none, {"ar": Vector3(0.16, 0.52, 0.14), "er": Vector3(-0.6, 1.0, 0.3)}), "hold"], [8, P(none, {"ar": Vector3(0.22, 0.50, 0.10), "er": Vector3(-0.5, 1.0, 0.2)}), "snap"], [11, none, "hold"], [17, none]]}
	out["fake"] = fake
	out["feint_spin"] = spin
	# ---- hand to hand (close_fight.gd) ------------------------------------------------------------------------------------------------
	# He reaches for him with both hands, has him by the collar and the arm, drives a knee into him and throws him: round to a side, over into the floor, up.
	var reach_out: Dictionary = P(V, {"hips": Vector3(0.0, -0.08, -0.46), "pelvis": Vector3(10.0, 0.0, 12.0), "chest": Vector3(-10.0, 0.0, 0.0), "look": Vector3(2.0, 0.0, 0.0), "ll": Vector3(0.26, 0.30, 0.0), "lr": Vector3(-0.28, -0.40, 0.0), "tr": -40.0, "al": Vector3(0.88, -0.10, 0.36), "el": Vector3(0.7, -0.4, -0.6), "pl": Vector3(-0.2, 1.0, 0.0), "ar": Vector3(-0.90, -0.10, 0.20), "er": Vector3(-0.7, -0.4, -0.6), "pr": Vector3(0.2, 1.0, 0.0)})
	var reach_far: Dictionary = P(reach_out, {"hips": Vector3(0.02, 0.44, -0.34), "pelvis": Vector3(32.0, 0.0, 6.0), "chest": Vector3(20.0, 0.0, 0.0), "look": Vector3(14.0, 0.0, 0.0), "ll": Vector3(0.24, 0.72, 0.0), "lr": Vector3(-0.26, -0.50, 0.0), "tr": -62.0, "al": Vector3(0.20, 0.94, 0.16), "el": Vector3(1.0, 0.2, 0.0), "pl": Vector3(-0.8, 0.6, 0.0), "ar": Vector3(-0.20, 0.94, 0.02), "er": Vector3(-1.0, 0.2, 0.0), "pr": Vector3(0.8, 0.6, 0.0)})
	out["seize"] = {"keys": [[0, reach_out, "in"], [2, P(reach_out, {"hips": Vector3(0.0, 0.14, -0.42), "pelvis": Vector3(20.0, 0.0, 10.0), "ll": Vector3(0.26, 0.44, 0.13), "tl": 16.0, "lr": Vector3(-0.28, -0.62, 0.0), "tr": -60.0}), "in"],
		[3, P(reach_far, {"hips": Vector3(0.02, 0.24, -0.34), "ll": Vector3(0.25, 0.56, 0.08), "tl": 20.0, "lr": Vector3(-0.27, -0.70, 0.04), "tr": -70.0, "al": Vector3(0.62, 0.74, 0.20), "ar": Vector3(-0.62, 0.74, 0.06), "sl": 1.15, "sr": 1.15}), "in"],
		[4, P(reach_far, {"hips": Vector3(0.02, 0.24, -0.36), "ll": Vector3(0.24, 0.52, 0.0)}), "out"], [7, reach_far, "io"], [14, V]], "hold": 1, "in": 0.05, "feet": 0.0, "hands_at": [[0, "claw", "claw"], [9, "fist", "fist"]]}
	var has_him: Dictionary = P(V, {"hips": Vector3(0.0, 0.06, -0.34), "pelvis": Vector3(10.0, 0.0, 10.0), "chest": Vector3(10.0, 0.0, -4.0), "look": Vector3(4.0, 0.0, 0.0), "ll": Vector3(0.26, 0.40, 0.0), "lr": Vector3(-0.28, -0.36, 0.0),
		"al": Vector3(0.28, 0.64, -0.06), "el": Vector3(0.9, -0.5, -0.6), "pl": Vector3.ZERO, "ar": Vector3(-0.22, 0.66, 0.04), "er": Vector3(-0.9, -0.5, -0.6), "pr": Vector3.ZERO})
	var tugs: Dictionary = P(has_him, {"hips": Vector3(0.03, 0.02, -0.37), "pelvis": Vector3(8.0, 3.0, 16.0), "chest": Vector3(12.0, 2.0, 6.0)})
	var tugs_b: Dictionary = P(has_him, {"hips": Vector3(-0.03, 0.05, -0.36), "pelvis": Vector3(10.0, -3.0, 4.0), "chest": Vector3(12.0, -2.0, -12.0)})
	out["has_him"] = {"keys": [[0, has_him, "io"], [5, tugs, "io"], [11, tugs_b, "io"], [16, has_him]], "loop": true, "hold": 1, "in": 0.10, "feet": 1.0, "hands": "grip"}
	# The moment he has him: the long reach stays for a breath, then one yank with the whole back, a little too far, and he stands.
	var got: Dictionary = P(reach_far, {"hips": Vector3(0.02, 0.24, -0.36), "ll": Vector3(0.24, 0.52, 0.0), "lr": Vector3(-0.27, -0.46, 0.0), "tr": -56.0, "al": Vector3(0.22, 0.86, 0.10), "ar": Vector3(-0.18, 0.88, 0.06)})
	var got_deep: Dictionary = P(got, {"hips": Vector3(0.02, 0.27, -0.38), "chest": Vector3(25.0, 0.0, 4.0)})
	var yank: Dictionary = P(has_him, {"hips": Vector3(-0.05, -0.14, -0.42), "pelvis": Vector3(-6.0, -6.0, 26.0), "chest": Vector3(-8.0, -6.0, 30.0), "look": Vector3(8.0, 0.0, 4.0), "ll": Vector3(0.24, 0.52, 0.0), "tl": 14.0, "lr": Vector3(-0.27, -0.46, 0.0), "tr": -20.0, "kl": Vector3(0.4, 1.0, 0.1), "kr": Vector3(-0.7, 1.0, 0.0), "al": Vector3(0.36, 0.46, -0.16), "ar": Vector3(-0.44, 0.34, -0.10), "er": Vector3(-1.0, -0.6, 0.1)})
	out["got_him"] = {"keys": [[0, got, "out"], [2, got_deep, "in"], [4, yank, "out"], [7, P(yank, {"hips": Vector3(-0.05, -0.16, -0.44), "chest": Vector3(-10.0, -6.0, 34.0)}), "io"], [12, has_him, "io"], [17, tugs, "io"], [22, has_him]], "hold": 1, "in": 0.03, "feet": 1.0, "hands": "grip"}
	# A held one tore himself out of these hands (or a strong push took them off): both arms fly open, he hops back and catches himself low.
	var opened: Dictionary = P(V, {"hips": Vector3(0.0, -0.16, -0.16), "pelvis": Vector3(-14.0, 0.0, 10.0), "chest": Vector3(-20.0, 0.0, 0.0), "look": Vector3(4.0, 0.0, 0.0), "ll": Vector3(0.26, 0.44, 0.10), "tl": 24.0, "lr": Vector3(-0.28, -0.40, 0.0), "tr": -46.0, "al": Vector3(0.90, 0.20, 0.34), "el": Vector3(0.3, -1.0, -0.2), "pl": Vector3.ZERO, "ar": Vector3(-0.90, 0.10, 0.28), "er": Vector3(-0.3, -1.0, -0.2), "pr": Vector3.ZERO})
	var hops: Dictionary = P(opened, {"hips": Vector3(0.0, -0.14, 0.02), "pelvis": Vector3(4.0, 0.0, 14.0), "chest": Vector3(6.0, 0.0, 6.0), "ll": Vector3(0.24, 0.32, 0.26), "tl": -26.0, "lr": Vector3(-0.26, -0.26, 0.20), "tr": -40.0, "al": Vector3(0.80, 0.36, 0.0), "ar": Vector3(-0.84, 0.10, -0.10)})
	var lands: Dictionary = P(V, {"hips": Vector3(0.0, -0.12, -0.48), "pelvis": Vector3(26.0, 0.0, 22.0), "chest": Vector3(22.0, 0.0, 6.0), "look": Vector3(2.0, 0.0, 0.0), "lr": Vector3(-0.36, -0.52, 0.0), "tr": -40.0, "al": Vector3(0.62, 0.36, -0.56), "ar": Vector3(-0.72, -0.10, -0.40)})
	out["pushed_off"] = {"keys": [[0, opened, "hold"], [1, opened, "out"], [4, hops, "in"], [7, lands, "hold"], [9, lands, "io"], [16, V]], "hold": 1, "in": 0.04, "feet": 0.0, "hands_at": [[0, "open", "open"], [9, "fist", "fist"]]}
	var knee_back: Dictionary = P(has_him, {"hips": Vector3(0.04, -0.08, -0.40), "pelvis": Vector3(26.0, 0.0, -10.0), "chest": Vector3(24.0, 0.0, 6.0), "look": Vector3(-6.0, 0.0, 0.0), "ll": Vector3(0.20, 0.24, 0.0), "lr": Vector3(-0.24, -0.62, 0.10), "tr": -66.0, "kr": Vector3(-0.3, 1.0, 0.0)})
	var knee_in: Dictionary = P(has_him, {"hips": Vector3(0.18, 0.32, -0.02), "pelvis": Vector3(-24.0, 8.0, 14.0), "chest": Vector3(30.0, 0.0, -10.0), "look": Vector3(16.0, 0.0, 0.0), "ll": Vector3(0.22, 0.10, 0.0), "tl": -46.0, "yl": 20.0, "lr": Vector3(0.06, 0.52, 0.66), "kr": Vector3(0.1, 1.0, 1.0), "tr": -60.0, "al": Vector3(0.30, 0.54, -0.34), "ar": Vector3(-0.26, 0.56, -0.30)})
	out["knee_him"] = {"keys": [[0, knee_back, "in"], [2, P(knee_back, {"hips": Vector3(0.06, 0.10, -0.24)}), "in"], [4, knee_in, "hold"], [6, knee_in, "out"], [10, has_him, "io"], [12, has_him]], "hold": 1, "in": 0.10, "feet": 0.0, "hands": "grip"}
	var under: Dictionary = P(has_him, {"hips": Vector3(0.0, 0.12, -0.46), "pelvis": Vector3(16.0, 0.0, 4.0), "chest": Vector3(20.0, 0.0, -4.0), "kl": Vector3(0.6, 1.0, 0.0), "kr": Vector3(-0.8, 1.0, 0.0)})
	var pulls: Dictionary = P(under, {"hips": Vector3(0.0, 0.06, -0.38), "pelvis": Vector3(12.0, 0.0, 0.0), "chest": Vector3(14.0, 0.0, 10.0), "ll": Vector3(0.26, 0.28, 0.0), "lr": Vector3(-0.28, -0.24, 0.0), "tr": -30.0, "al": Vector3(0.34, 0.74, 0.12), "ar": Vector3(-0.16, 0.76, 0.16)})
	var lets_go: Dictionary = P(pulls, {"hips": Vector3(0.0, 0.10, -0.36), "chest": Vector3(20.0, 0.0, 26.0), "al": Vector3(0.40, 0.80, -0.10), "ar": Vector3(0.10, 0.90, -0.06)})
	var foot_spot := Vector2(0.0, 0.05)
	# Round to the side: he steps round with the front foot, then with the back one; the hips always go first, the arms come last.
	var round_a: Dictionary = P(spun(pulls, 30.0, foot_spot), {"look": Vector3(8.0, 0.0, 14.0), "ll": Vector3(0.10, 0.44, 0.16), "yl": -40.0, "tl": 0.0, "lr": under["lr"], "yr": under["yr"], "tr": -44.0, "kr": Vector3(-0.6, 1.0, 0.0)})
	var round_b: Dictionary = P(spun(P(pulls, {"chest": Vector3(6.0, 0.0, -18.0)}), 84.0, foot_spot), {"look": Vector3(8.0, 0.0, 50.0), "ll": Vector3(-0.50, 0.26, 0.0), "yl": -96.0, "tl": 0.0, "lr": Vector3(-0.10, -0.52, 0.14), "yr": 70.0, "tr": -50.0})
	var hurls: Dictionary = P(spun(P(lets_go, {"hips": Vector3(0.0, 0.24, -0.42), "pelvis": Vector3(22.0, 0.0, 0.0), "chest": Vector3(24.0, 8.0, 40.0)}), 112.0, foot_spot), {"look": Vector3(8.0, 0.0, 112.0), "ll": Vector3(-0.50, 0.26, 0.0), "yl": -96.0, "tl": 0.0, "lr": Vector3(0.52, -0.16, 0.0), "yr": 128.0, "tr": -50.0, "sl": 1.15, "sr": 1.15})
	var hurled: Dictionary = P(hurls, {"hips": (hurls["hips"] as Vector3) + Vector3(-0.08, 0.0, -0.05), "sl": 1.0, "sr": 1.0})
	out["throw_side"] = {"keys": [[0, under, "in"], [3, round_a, "in"], [6, round_b, "in"], [8, hurls, "hold"], [9, hurled, "out"], [12, P(hurled, {"hips": (hurled["hips"] as Vector3) + Vector3(-0.02, 0.0, -0.02)}), "io"],
		[15, P(spun(V, 60.0, foot_spot), {"look": Vector3(4.0, 0.0, 50.0), "ll": Vector3(-0.50, 0.26, 0.0), "yl": -96.0, "lr": Vector3(-0.10, -0.42, 0.10), "yr": 70.0}), "io"], [17, P(V, {"pelvis": Vector3(12.0, -3.0, 44.0), "yl": -30.0, "ll": Vector3(0.08, 0.38, 0.09)}), "io"], [20, V]],
		"hold": 1, "in": 0.12, "feet": 0.0, "face": 0.0, "hands_at": [[0, "grip", "grip"], [8, "open", "open"], [13, "fist", "fist"]]}
	var lifts: Dictionary = P(V, {"hips": Vector3(0.0, -0.02, -0.10), "pelvis": Vector3(-6.0, 0.0, 6.0), "chest": Vector3(-14.0, 0.0, 0.0), "look": Vector3(-24.0, 0.0, 0.0), "ll": Vector3(0.26, 0.32, 0.0), "lr": Vector3(-0.28, -0.30, 0.0), "tr": -24.0, "al": Vector3(0.14, 0.50, 0.76), "el": Vector3(1.0, 0.0, 0.0), "pl": Vector3.ZERO, "ar": Vector3(-0.14, 0.30, 0.84), "er": Vector3(-1.0, 0.0, 0.0), "pr": Vector3.ZERO})
	var heaves: Dictionary = P(under, {"hips": Vector3(0.0, 0.14, -0.58), "pelvis": Vector3(18.0, 0.0, 0.0), "chest": Vector3(22.0, 0.0, 0.0), "look": Vector3(-6.0, 0.0, 0.0), "al": Vector3(0.20, 0.70, 0.10), "ar": Vector3(-0.20, 0.70, 0.00)})
	var slams: Dictionary = P(V, {"hips": Vector3(0.0, 0.18, -0.54), "pelvis": Vector3(33.0, 0.0, 6.0), "chest": Vector3(34.0, 0.0, 0.0), "look": Vector3(30.0, 0.0, 0.0), "ll": Vector3(0.28, 0.50, 0.0), "kl": Vector3(0.7, 1.0, 0.0), "lr": Vector3(-0.28, -0.40, 0.0), "tr": -56.0, "al": Vector3(0.18, 0.80, -0.30), "el": Vector3(0.9, 0.0, 0.3), "pl": Vector3.ZERO, "ar": Vector3(-0.18, 0.80, -0.30), "er": Vector3(-0.9, 0.0, 0.3), "pr": Vector3.ZERO})
	out["throw_down"] = {"keys": [[0, under, "in"], [2, heaves, "in"], [5, P(lifts, {"hips": Vector3(0.0, -0.02, -0.02), "tr": -50.0}), "out"], [8, P(lifts, {"hips": Vector3(0.0, -0.08, -0.06), "chest": Vector3(-24.0, 0.0, 0.0), "ll": Vector3(0.26, 0.36, 0.14), "tl": 14.0}), "in"], [10, P(slams, {"hips": Vector3(0.0, 0.14, -0.30), "pelvis": Vector3(20.0, 0.0, 4.0), "ll": Vector3(0.28, 0.48, 0.03), "al": Vector3(0.18, 0.86, 0.30), "ar": Vector3(-0.18, 0.86, 0.30), "sl": 1.12, "sr": 1.12}), "in"], [11, slams, "hold"], [12, slams, "out"], [16, P(slams, {"hips": Vector3(0.0, 0.18, -0.52)}), "io"], [23, V]], "hold": 1, "in": 0.12, "feet": 0.0, "face": 0.2, "hands_at": [[0, "grip", "grip"], [12, "open", "open"], [18, "fist", "fist"]]}
	out["throw_up"] = {"keys": [[0, under, "in"], [3, heaves, "in"], [5, P(lifts, {"sl": 1.12, "sr": 1.12}), "in"], [6, P(lifts, {"hips": Vector3(0.0, 0.02, 0.0), "tr": -54.0, "tl": -30.0}), "out"], [10, P(lifts, {"hips": Vector3(0.0, 0.0, -0.02), "tr": -46.0, "tl": -20.0, "al": Vector3(0.26, 0.30, 0.84), "ar": Vector3(-0.26, 0.26, 0.84)}), "io"], [17, V]], "hold": 1, "in": 0.12, "feet": 0.0, "face": 0.2, "hands_at": [[0, "grip", "grip"], [6, "open", "open"], [12, "fist", "fist"]]}
	# Held himself: up on his toes, both hands at the arms that have him. And out of it: both arms burst apart.
	var caught: Dictionary = P(V, {"hips": Vector3(0.0, -0.12, -0.12), "pelvis": Vector3(-6.0, 0.0, 8.0), "chest": Vector3(-8.0, 0.0, 4.0), "look": Vector3(-10.0, 0.0, 0.0), "ll": Vector3(0.18, 0.12, 0.0), "tl": -20.0, "lr": Vector3(-0.20, -0.32, 0.0), "tr": -34.0, "al": Vector3(0.18, 0.66, 0.10), "el": Vector3(0.9, -0.2, -0.6), "pl": Vector3.ZERO, "ar": Vector3(-0.18, 0.66, 0.10), "er": Vector3(-0.9, -0.2, -0.6), "pr": Vector3.ZERO})
	out["caught"] = {"keys": [[0, caught, "io"], [3, P(caught, {"chest": Vector3(-2.0, 4.0, 18.0), "hips": Vector3(0.04, -0.14, -0.16)}), "io"], [7, P(caught, {"chest": Vector3(-6.0, -4.0, -12.0), "hips": Vector3(-0.04, -0.12, -0.14)}), "io"], [10, caught]], "loop": true, "hold": 1, "in": 0.10, "feet": 1.0, "hands": "claw"}
	# The hands arrive: his head stays behind while the chest is hit, both arms fly up; then he is torn off his heels onto his toes.
	var jolt: Dictionary = P(V, {"hips": Vector3(0.0, -0.20, -0.16), "pelvis": Vector3(-12.0, 0.0, 14.0), "chest": Vector3(-18.0, 0.0, -10.0), "look": Vector3(-26.0, 8.0, -8.0), "ll": Vector3(0.24, 0.30, 0.03), "tl": 18.0, "lr": Vector3(-0.28, -0.42, 0.0), "tr": -10.0, "al": Vector3(0.84, 0.46, 0.20), "el": Vector3(0.4, -1.0, -0.4), "pl": Vector3.ZERO, "ar": Vector3(-0.84, 0.46, 0.10), "er": Vector3(-0.4, -1.0, -0.4), "pr": Vector3.ZERO})
	var torn: Dictionary = P(caught, {"hips": Vector3(0.04, -0.06, -0.14), "pelvis": Vector3(24.0, 0.0, -10.0), "chest": Vector3(20.0, 0.0, -14.0), "look": Vector3(26.0, 8.0, 6.0), "ll": Vector3(0.18, 0.06, 0.0), "tl": -44.0, "lr": Vector3(-0.20, -0.40, 0.02), "tr": -62.0, "al": Vector3(0.70, 0.30, -0.44), "ar": Vector3(-0.74, 0.10, -0.40)})
	out["seized"] = {"keys": [[0, jolt, "out"], [2, P(jolt, {"hips": Vector3(0.0, -0.24, -0.18), "look": Vector3(-32.0, 8.0, -8.0)}), "in"], [4, torn, "out"], [7, P(torn, {"hips": Vector3(0.04, -0.03, -0.12), "look": Vector3(16.0, 8.0, 6.0)}), "io"], [12, caught]], "hold": 1, "in": 0.04, "feet": 0.0, "hands": "claw"}
	# The knee: his hips are stopped and lifted, everything else goes on; for a moment he hangs over it with both feet off the floor.
	var over_knee: Dictionary = P(caught, {"hips": Vector3(0.0, -0.16, 0.08), "pelvis": Vector3(40.0, 0.0, 0.0), "chest": Vector3(46.0, 0.0, 6.0), "look": Vector3(66.0, 10.0, 8.0), "ll": Vector3(0.16, -0.30, 0.20), "tl": -60.0, "lr": Vector3(-0.18, -0.44, 0.14), "tr": -66.0, "al": Vector3(0.40, 0.74, 0.0), "ar": Vector3(-0.44, 0.70, -0.10)})
	out["kneed"] = {"keys": [[0, over_knee, "out"], [3, P(over_knee, {"hips": Vector3(0.0, -0.18, 0.10), "chest": Vector3(50.0, 0.0, 6.0)}), "io"], [6, P(caught, {"hips": Vector3(0.0, -0.10, -0.26), "pelvis": Vector3(22.0, 0.0, 4.0), "chest": Vector3(40.0, 0.0, 6.0), "look": Vector3(50.0, 8.0, 8.0)}), "io"], [13, caught]], "hold": 1, "in": 0.05, "feet": 0.0, "hands": "claw"}
	# Thrown, the whole body goes along. To the side: torn after the hands, then the legs leave the floor and swing out behind him.
	var drag: Dictionary = P(torn, {"hips": Vector3(0.0, 0.10, -0.22), "pelvis": Vector3(34.0, 10.0, -16.0), "chest": Vector3(18.0, 6.0, -10.0), "ll": Vector3(0.06, -0.24, 0.04), "tl": -50.0, "lr": Vector3(-0.34, -0.56, 0.12), "tr": -60.0, "al": Vector3(0.30, 0.86, 0.26), "ar": Vector3(-0.60, 0.40, 0.30)})
	var out_low: Dictionary = {"hips": Vector3(-0.06, -0.12, -0.10), "pelvis": Vector3(62.0, 14.0, -30.0), "chest": Vector3(6.0, 6.0, -10.0), "look": Vector3(20.0, 0.0, -12.0), "ll": Vector3(-0.22, -0.92, 0.56), "tl": -60.0, "kl": Vector3(0.3, 0.4, -1.0), "lr": Vector3(-0.60, -0.74, 0.74), "tr": -50.0, "kr": Vector3(-0.5, 0.3, -1.0), "yl": 0.0, "yr": 20.0,
		"al": Vector3(0.40, 0.50, 0.72), "el": Vector3(0.8, -0.4, 0.0), "ar": Vector3(-0.80, 0.10, 0.44), "er": Vector3(-0.5, -0.8, 0.0)}
	var out_far: Dictionary = P(out_low, {"hips": Vector3(-0.08, -0.20, 0.02), "pelvis": Vector3(58.0, 6.0, -26.0), "chest": Vector3(-6.0, 0.0, 10.0), "look": Vector3(10.0, 0.0, 0.0), "ll": Vector3(-0.16, -1.02, 0.60), "lr": Vector3(-0.50, -0.80, 0.90)})
	out["flung_side"] = {"keys": [[0, caught, "in"], [2, drag, "in"], [5, out_low, "lin"], [8, out_far]], "hold": 1, "in": 0.10, "feet": 0.0, "face": 0.0, "hands": "open"}
	# Out of the hands: feet first, then he goes over backwards and comes down on his back.
	var over_a: Dictionary = {"hips": Vector3(0.0, -0.10, -0.06), "pelvis": Vector3(14.0, 0.0, -10.0), "chest": Vector3(34.0, 0.0, 0.0), "look": Vector3(36.0, 0.0, 0.0), "ll": Vector3(0.16, -0.10, 0.30), "tl": -40.0, "kl": Vector3(0.3, 1.0, 0.3), "lr": Vector3(-0.22, -0.34, 0.44), "tr": -50.0, "kr": Vector3(-0.4, 1.0, 0.2),
		"al": Vector3(0.50, 0.80, 0.10), "el": Vector3(0.7, -0.4, -0.5), "ar": Vector3(-0.66, 0.66, 0.20), "er": Vector3(-0.7, -0.4, -0.5)}
	var over_b: Dictionary = P(fly, {"hips": Vector3(0.0, -0.12, -0.14), "pelvis": Vector3(-34.0, 4.0, 4.0), "chest": Vector3(16.0, 0.0, 4.0), "look": Vector3(-10.0, 0.0, 8.0), "ll": Vector3(0.20, 0.52, 0.62), "lr": Vector3(-0.20, 0.36, 0.40), "al": Vector3(0.50, 0.80, 0.10), "ar": Vector3(-0.60, 0.70, 0.16)})
	out["thrown_side"] = {"keys": [[0, out_far, "lin"], [3, over_a, "lin"], [6, over_b, "out"], [11, fly, "io"], [18, P(fly, {"pelvis": Vector3(-74.0, 6.0, 10.0), "ll": Vector3(0.18, 0.60, 0.70)})]], "hold": 1, "in": 0.04, "feet": 0.0, "face": 0.0, "hands": "open"}
	# Over the head: pulled down first, then up on both hands with his back bent over them, and down flat.
	var hoisted: Dictionary = {"hips": Vector3(0.0, -0.10, -0.02), "pelvis": Vector3(-46.0, 0.0, 0.0), "chest": Vector3(-14.0, 0.0, 8.0), "look": Vector3(-34.0, 0.0, 10.0), "ll": Vector3(0.16, 0.42, 0.24), "tl": -40.0, "kl": Vector3(0.3, 1.0, 0.6), "lr": Vector3(-0.18, 0.20, 0.14), "tr": -50.0, "kr": Vector3(-0.3, 1.0, 0.5),
		"al": Vector3(0.80, 0.20, 0.10), "el": Vector3(0.4, -1.0, 0.0), "ar": Vector3(-0.80, 0.30, 0.20), "er": Vector3(-0.4, -1.0, 0.0)}
	var on_top: Dictionary = P(hoisted, {"hips": Vector3(0.0, -0.10, 0.0), "pelvis": Vector3(-84.0, 0.0, 0.0), "chest": Vector3(-26.0, 0.0, 6.0), "look": Vector3(-128.0, 0.0, 14.0), "ll": Vector3(0.20, 0.56, 0.46), "tl": -50.0, "lr": Vector3(-0.18, 0.46, 0.30), "tr": -50.0, "kl": Vector3(0.3, 0.6, 1.0), "kr": Vector3(-0.3, 0.6, 1.0), "al": Vector3(0.70, -0.40, 0.50), "ar": Vector3(-0.72, -0.44, 0.40)})
	out["flung_down"] = {"keys": [[0, caught, "in"], [2, P(torn, {"hips": Vector3(0.0, 0.08, -0.26)}), "in"], [4, hoisted, "in"], [6, on_top, "io"], [8, P(on_top, {"chest": Vector3(-30.0, 0.0, 8.0), "ll": Vector3(0.20, 0.52, 0.36)}), "in"], [10, P(slam, {"hips": Vector3(0.0, -0.10, -0.50), "ll": Vector3(0.24, 0.56, 1.02), "lr": Vector3(-0.22, 0.50, 0.94), "al": Vector3(0.66, 0.50, 0.50), "ar": Vector3(-0.70, 0.46, 0.44)}), "in"], [11, slam]], "hold": 1, "in": 0.10, "feet": 0.0, "face": 0.0, "hands": "open"}
	# The player thrown down like that comes off the floor once more.
	out["thrown_down"] = {"keys": [[0, slam, "hold"], [2, bounce, "io"], [8, fly]], "hold": 1, "in": 0.03, "feet": 0.0, "face": 0.0, "hands": "open"}
	# Straight up: down into the hands, then all of him is one long arch with the legs hanging behind; in the air he goes over onto his back.
	var arch: Dictionary = {"hips": Vector3(0.0, 0.02, 0.06), "pelvis": Vector3(-10.0, 0.0, 6.0), "chest": Vector3(-30.0, 0.0, 6.0), "look": Vector3(-44.0, 0.0, 10.0), "ll": Vector3(0.14, -0.20, 0.10), "tl": -70.0, "kl": Vector3(0.2, 1.0, 0.0), "lr": Vector3(-0.16, -0.36, 0.22), "tr": -76.0, "kr": Vector3(-0.2, 1.0, 0.0),
		"al": Vector3(0.56, -0.10, -0.76), "el": Vector3(0.4, -1.0, 0.0), "ar": Vector3(-0.60, -0.20, -0.70), "er": Vector3(-0.4, -1.0, 0.0)}
	out["flung_up"] = {"keys": [[0, caught, "in"], [3, P(torn, {"hips": Vector3(0.0, 0.06, -0.34)}), "in"], [6, arch]], "hold": 1, "in": 0.10, "feet": 0.0, "face": 0.0, "hands": "open"}
	out["thrown_up"] = {"keys": [[0, arch, "out"], [5, P(arch, {"ll": Vector3(0.16, 0.10, 0.24), "lr": Vector3(-0.18, -0.10, 0.36), "pelvis": Vector3(-22.0, 0.0, 8.0), "al": Vector3(0.80, 0.10, -0.40), "ar": Vector3(-0.80, 0.0, -0.36)}), "io"], [13, P(fly, {"pelvis": Vector3(-44.0, 4.0, 8.0)}), "io"], [22, fly]], "hold": 1, "in": 0.04, "feet": 0.0, "face": 0.0, "hands": "open"}
	var bursts: Dictionary = P(V, {"hips": Vector3(0.0, -0.10, -0.30), "pelvis": Vector3(4.0, 0.0, 10.0), "chest": Vector3(-6.0, 0.0, 6.0), "look": Vector3(6.0, 0.0, 0.0), "al": Vector3(0.90, 0.24, 0.10), "el": Vector3(0.4, -1.0, 0.0), "pl": Vector3.ZERO, "ar": Vector3(-0.90, 0.24, 0.10), "er": Vector3(-0.4, -1.0, 0.0), "pr": Vector3.ZERO})
	var springs: Dictionary = P(bursts, {"hips": Vector3(0.0, -0.10, 0.0), "ll": Vector3(0.28, 0.34, 0.22), "tl": -24.0, "lr": Vector3(-0.32, -0.30, 0.18), "tr": -44.0, "al": Vector3(0.86, 0.10, -0.24), "ar": Vector3(-0.86, 0.10, -0.24)})
	out["break_free"] = {"keys": [[0, P(caught, {"hips": Vector3(0.0, -0.06, -0.36), "pelvis": Vector3(8.0, 0.0, 10.0), "chest": Vector3(24.0, 0.0, 0.0), "tl": 0.0, "tr": -10.0, "al": Vector3(-0.06, 0.56, 0.20), "ar": Vector3(0.06, 0.56, 0.10)}), "in"], [2, P(bursts, {"sl": 1.12, "sr": 1.12}), "hold"], [3, bursts, "out"], [6, springs, "in"], [9, P(lands, {"al": Vector3(0.52, 0.40, -0.40), "ar": Vector3(-0.50, 0.36, -0.20)}), "hold"], [10, lands, "io"], [16, V]], "hold": 1, "in": 0.04, "feet": 0.0, "hands_at": [[0, "fist", "fist"]]}
	for both in ["fake", "feint_spin", "parry_answer", "parry_leg", "throw_side", "flung_side", "thrown_side"]: # and all of it to the other side
		var twin: Dictionary = (out[both] as Dictionary).duplicate()
		for list in ["keys", "eyes"]:
			if twin.has(list):
				twin[list] = (twin[list] as Array).map(func(key: Array) -> Array: return [key[0], flip(key[1])] + key.slice(2))
		if twin.has("limb"):
			twin["limb"] = str(twin["limb"]).replace("_R", "_L")
		# His stance is no mirror of itself: he comes out of his own and goes back into it.
		(twin["keys"] as Array)[-1] = [twin["keys"][-1][0], P(spun(V, -360.0, round_spot), {"look": Vector3(4.0, -3.0, -360.0)}) if both == "feint_spin" else (V if both in ["parry_answer", "parry_leg", "throw_side"] else twin["keys"][-1][1])]
		if both == "throw_side": # the front foot is the same one: this way round it only has to open
			var step: Array = [{"ll": under["ll"], "yl": under["yl"], "kl": under["kl"], "lr": under["lr"], "yr": under["yr"], "kr": under["kr"], "tl": under["tl"], "tr": under["tr"]},
				{"ll": Vector3(0.38, 0.32, 0.13), "yl": 40.0, "kl": Vector3(0.7, 0.8, 0.0), "lr": under["lr"], "yr": 30.0, "kr": Vector3(-0.2, 1.0, 0.0), "tl": 0.0, "tr": -44.0},
				{"ll": Vector3(0.52, 0.04, 0.0), "yl": 92.0, "kl": Vector3(1.0, 0.1, 0.0), "lr": Vector3(-0.36, -0.16, 0.10), "yr": -40.0, "kr": Vector3(0.6, 0.9, 0.0), "tl": 0.0, "tr": -44.0},
				{"ll": Vector3(0.52, 0.04, 0.0), "yl": 100.0, "kl": Vector3(1.0, -0.1, 0.0), "lr": Vector3(-0.48, 0.06, 0.0), "yr": -70.0, "kr": Vector3(1.0, 0.3, 0.0), "tl": 0.0, "tr": -52.0}]
			step.append_array([step[3], step[3], {"ll": Vector3(0.42, 0.24, 0.10), "yl": 50.0, "kl": Vector3(0.7, 0.8, 0.0), "lr": Vector3(-0.48, 0.06, 0.0), "yr": -30.0, "kr": Vector3(0.2, 1.0, 0.0), "tl": 0.0, "tr": -40.0},
				{"ll": V["ll"], "lr": Vector3(-0.42, -0.18, 0.09), "tr": -30.0}])
			for i in range(step.size()):
				twin["keys"][i][1] = P(twin["keys"][i][1], step[i])
		out[both + "_b"] = twin
	# Cleave: both arms cross high and come down and apart.
	var cleave_load: Dictionary = P(V, {"hips": Vector3(0.0, -0.10, -0.06), "pelvis": Vector3(-10.0, 0.0, 6.0), "chest": Vector3(-18.0, 0.0, 0.0), "look": Vector3(-4.0, 0.0, 0.0), "al": Vector3(-0.22, 0.24, 0.72), "el": Vector3(1.0, 0.3, 0.0), "ar": Vector3(0.22, 0.24, 0.72), "er": Vector3(-1.0, 0.3, 0.0)})
	var cleave_hit: Dictionary = P(V, {"hips": Vector3(0.0, 0.30, -0.40), "pelvis": Vector3(30.0, 0.0, 6.0), "chest": Vector3(28.0, 0.0, 0.0), "look": Vector3(10.0, 0.0, 0.0), "ll": Vector3(0.24, 0.58, 0.0), "kl": Vector3(0.7, 1.0, 0.0), "lr": Vector3(-0.24, -0.34, 0.0), "tr": -44.0, "al": Vector3(0.66, 0.56, -0.40), "el": Vector3(0.8, -0.2, 0.4), "ar": Vector3(-0.66, 0.56, -0.40), "er": Vector3(-0.8, -0.2, 0.4)})
	out["cleave"] = {"keys": [[0, cleave_load, "out"], [2, P(cleave_load, {"hips": Vector3(0.0, -0.12, -0.02)}), "hold"], [3, P(cleave_hit, {"al": Vector3(0.10, 0.80, 0.30), "ar": Vector3(-0.10, 0.80, 0.30), "sl": 1.35, "sr": 1.35}), "hold"], [4, cleave_hit, "hold"], [9, cleave_hit, "io"], [16, V]], "contact": 4, "limb": "Hand_R", "hold": 1, "in": 0.06, "feet": 0.0}
	# Awakening: he closes round himself, then everything opens.
	var stoke: Dictionary = P(V, {"hips": Vector3(0.0, 0.0, -0.40), "pelvis": Vector3(20.0, 0.0, 0.0), "chest": Vector3(44.0, 0.0, 0.0), "look": Vector3(30.0, 0.0, 0.0), "ll": Vector3(0.28, 0.16, 0.0), "lr": Vector3(-0.28, -0.10, 0.0), "tr": 0.0, "kl": Vector3(0.8, 1.0, 0.0), "kr": Vector3(-0.8, 1.0, 0.0), "al": Vector3(-0.10, 0.52, -0.30), "el": Vector3(1.0, 0.0, 0.0), "ar": Vector3(0.10, 0.52, -0.30), "er": Vector3(-1.0, 0.0, 0.0)})
	var roar: Dictionary = P(stoke, {"hips": Vector3(0.0, 0.06, -0.24), "pelvis": Vector3(-8.0, 0.0, 0.0), "chest": Vector3(-30.0, 0.0, 0.0), "look": Vector3(-30.0, 0.0, 0.0), "al": Vector3(0.70, -0.02, -0.44), "el": Vector3(0.4, -1.0, 0.0), "pl": Vector3(0.0, 1.0, 0.2), "ar": Vector3(-0.70, -0.02, -0.44), "er": Vector3(-0.4, -1.0, 0.0), "pr": Vector3(0.0, 1.0, 0.2)})
	out["awaken"] = {"keys": [[0, V, "out"], [4, stoke, "hold"], [7, stoke, "snap"], [9, roar, "hold"], [15, roar, "io"], [22, V]], "hold": 1, "in": 0.06, "feet": 0.0, "hands_at": [[0, "fist", "fist"], [8, "claw", "claw"], [16, "fist", "fist"]]}
	# Meteor: coiled over the rival, then both fists through the floor.
	var over_top: Dictionary = P(top, {"chest": Vector3(-16.0, 0.0, 0.0), "al": Vector3(-0.10, 0.10, 0.90), "el": Vector3(1.0, 0.3, 0.0), "ar": Vector3(0.10, 0.10, 0.90), "er": Vector3(-1.0, 0.3, 0.0)})
	var through: Dictionary = P(crash, {"hips": Vector3(0.0, 0.10, -0.52), "pelvis": Vector3(38.0, 0.0, 4.0), "chest": Vector3(36.0, 0.0, 0.0), "look": Vector3(26.0, 0.0, 0.0), "al": Vector3(0.02, 0.66, -0.62), "el": Vector3(1.0, 0.0, 0.2), "pl": Vector3(-1.0, 0.0, 0.0), "ar": Vector3(-0.02, 0.66, -0.62), "er": Vector3(-1.0, 0.0, 0.2), "pr": Vector3(1.0, 0.0, 0.0)})
	out["slam"] = {"keys": [[0, over_top, "hold"], [5, over_top, "in"], [7, P(through, {"sl": 1.2, "sr": 1.2, "hips": Vector3(0.0, 0.06, -0.40)}), "hold"], [8, through, "hold"], [13, through, "io"], [20, V]], "contact": 8, "limb": "Hand_R", "hold": 1, "in": 0.06, "feet": 0.0}
	AirMoves.add(out, {"stance": V, "top": top, "down": down, "slam": slam}, P, flip, spun)
	return out

static func _dash(push: Dictionary, fly: Dictionary, fly_b: Dictionary) -> Dictionary:
	return {"keys": [[0, push, "hold"], [1, push, "snap"], [2, fly, "hold"], [4, fly_b, "hold"], [6, fly]], "hold": 2, "in": 0.0, "feet": 0.0, "face": 0.6}

static func _brake(dig: Dictionary, deep: Dictionary, stance_: Dictionary) -> Dictionary:
	return {"keys": [[0, dig, "io"], [3, deep, "hold"], [5, deep, "io"], [11, stance_]], "hold": 1, "in": 0.05, "feet": 1.0, "face": 1.0}

# A walking or running cycle that does not slide: while a foot stands it moves back exactly as fast as he goes ahead.
#   stride  metres a foot covers on the floor; ground = share of the cycle it stands; way = the direction he goes in his own axes
static func _cycle(body: Dictionary, way: Vector3, c: Dictionary) -> Dictionary:
	var n: int = int(c["drawings"])
	var keys: Array = []
	var st: float = c["ground"]
	var stride: float = c["stride"]
	for i in range(n + 1):
		var p: float = float(i) / float(n)
		var pose: Dictionary = body.duplicate()
		for s in ["l", "r"]:
			var q: float = fposmod(p + (0.0 if s == "l" else 0.5), 1.0)
			var side: float = 1.0 if s == "l" else -1.0
			var along: float
			var high: float = 0.0
			var toes: float
			if q < st: # it stands
				var u: float = q / st
				along = stride * (0.5 - u)
				toes = lerpf(10.0, 0.0, minf(1.0, u * 3.0)) if way.y > 0.5 else 0.0
				toes = lerpf(toes, (-66.0 if stride > 1.5 else -46.0) if stride > 1.0 else -26.0, smoothstep(0.55, 1.0, u))
			else: # it swings through
				var u: float = (q - st) / (1.0 - st)
				along = stride * (-0.5 + smoothstep(0.0, 1.0, u)) + sin(u * PI) * stride * 0.10
				high = float(c["lift"]) * pow(sin(PI * pow(u, 0.72)), 1.2)
				toes = lerpf(-58.0 if stride > 1.0 else -30.0, 10.0 if way.y > 0.5 else -8.0, smoothstep(0.2, 1.0, u))
			pose["l" + s] = way * along + Vector3(side * float(c["wide"]), 0.0, high) + Vector3(0.0, float((body["hips"] as Vector3).y), 0.0)
			pose["t" + s] = toes
			pose["y" + s] = 6.0 if way.y > 0.5 else (16.0 if way.y < -0.5 else 12.0)
			pose["k" + s] = Vector3(side * 0.22, 1.0, high)
		var beat: float = TAU * p
		# Lowest while a foot takes the weight, highest between the steps; the pelvis turns with the legs, the shoulders against them.
		pose["hips"] = (body["hips"] as Vector3) + Vector3(0.012 * sin(beat), 0.0, -float(c["bob"]) * cos(2.0 * beat - 0.9))
		var lean: Vector3 = c["lean"]
		var tw: float = float(c["twist"]) * cos(beat)
		pose["pelvis"] = (body["pelvis"] as Vector3) + lean + Vector3(0.0, 0.0, tw)
		pose["chest"] = (body["chest"] as Vector3) + Vector3(0.0, 0.0, -1.7 * tw)
		var arm: float = float(c["swing"]) * cos(beat + 0.35)
		if float(c["swing"]) > 0.3: # driving arms: elbows bent, the fist comes up ahead and goes back past the hip
			pose["al"] = Vector3(0.42, 0.04 - arm, -0.44 - 0.16 * cos(beat + 0.35))
			pose["ar"] = Vector3(-0.42, 0.04 + arm, -0.44 + 0.16 * cos(beat + 0.35))
		else:
			pose["al"] = (body["al"] as Vector3) + Vector3(0.0, -arm, 0.02 * cos(2.0 * beat))
			pose["ar"] = (body["ar"] as Vector3) + Vector3(0.0, arm, 0.02 * cos(2.0 * beat))
		keys.append([i, pose, "lin"])
	return {"keys": keys, "loop": true, "hold": 1 if stride > 1.0 else 2, "in": 0.18, "feet": 0.0, "speed": stride / (st * float(n) / 24.0), "sync": true}
