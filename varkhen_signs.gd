extends RefCounted

# Varkhen's hands in the casting mode (hand_signs.gd), drawn like varkhen_moves.gd. Original key drawings: he stands low and wide and nothing of him moves but the
# arms, two fingers of each hand lead. Each sign strikes a little past its place, comes back and stands. sign_call = he hauls on the rope of a bell nobody sees.
const Moves := preload("res://varkhen_moves.gd")

static func clips() -> Dictionary:
	var V: Dictionary = Moves.stance()
	var out: Dictionary = {}
	var ready: Dictionary = Moves.P(V, {"hips": Vector3(0.0, -0.06, -0.26), "pelvis": Vector3(4.0, 0.0, 4.0), "chest": Vector3(8.0, 0.0, 0.0), "look": Vector3(4.0, 0.0, 0.0), "ll": Vector3(0.30, 0.22, 0.0), "kl": Vector3(0.7, 1.0, 0.0), "lr": Vector3(-0.30, -0.22, 0.0), "tr": -8.0, "kr": Vector3(-0.8, 1.0, 0.0),
		"al": Vector3(-0.02, 0.56, -0.08), "el": Vector3(1.0, -0.3, -0.5), "fl": Vector3(-0.35, 0.35, 1.0), "pl": Vector3(-1.0, 0.0, 0.0), "ar": Vector3(0.02, 0.50, -0.22), "er": Vector3(-1.0, -0.3, -0.5), "fr": Vector3(0.35, 0.35, 1.0), "pr": Vector3(1.0, 0.0, 0.0)})
	out["sign_ready"] = {"keys": _stand(ready, ready), "hold": 1, "in": 0.08, "feet": 0.0, "hands": "two"}
	var signs: Dictionary = {
		"sign_rise": [{"hips": Vector3(0.0, -0.04, -0.18), "chest": Vector3(-6.0, 0.0, 0.0), "look": Vector3(-2.0, 0.0, 0.0), "al": Vector3(0.20, 0.46, 0.66), "el": Vector3(1.0, 0.0, -0.4), "fl": Vector3(-0.1, 0.0, 1.0), "pl": Vector3(-1.0, 0.2, 0.0), "ar": Vector3(-0.20, 0.46, 0.66), "er": Vector3(-1.0, 0.0, -0.4), "fr": Vector3(0.1, 0.0, 1.0), "pr": Vector3(1.0, 0.2, 0.0)},
			{"al": Vector3(0.18, 0.42, 0.82), "ar": Vector3(-0.18, 0.42, 0.82)}],
		"sign_root": [{"hips": Vector3(0.0, -0.10, -0.40), "chest": Vector3(22.0, 0.0, 0.0), "look": Vector3(14.0, 0.0, 0.0), "al": Vector3(0.10, 0.52, -0.56), "el": Vector3(1.0, -0.4, 0.2), "fl": Vector3(-0.1, 0.4, -1.0), "pl": Vector3(-0.6, 0.8, 0.0), "ar": Vector3(-0.10, 0.52, -0.56), "er": Vector3(-1.0, -0.4, 0.2), "fr": Vector3(0.1, 0.4, -1.0), "pr": Vector3(0.6, 0.8, 0.0)},
			{"hips": Vector3(0.0, -0.10, -0.46), "al": Vector3(0.10, 0.50, -0.72), "ar": Vector3(-0.10, 0.50, -0.72)}],
		"sign_open": [{"hips": Vector3(0.0, -0.02, -0.24), "chest": Vector3(-10.0, 0.0, 0.0), "look": Vector3(6.0, 0.0, 0.0), "al": Vector3(0.80, 0.34, 0.02), "el": Vector3(0.2, -0.6, -1.0), "fl": Vector3(0.7, 0.3, 0.8), "pl": Vector3(0.0, 1.0, -0.2), "ar": Vector3(-0.80, 0.34, 0.02), "er": Vector3(-0.2, -0.6, -1.0), "fr": Vector3(-0.7, 0.3, 0.8), "pr": Vector3(0.0, 1.0, -0.2)},
			{"al": Vector3(0.90, 0.24, 0.02), "ar": Vector3(-0.90, 0.24, 0.02)}],
		"sign_close": [{"hips": Vector3(0.0, -0.10, -0.30), "chest": Vector3(16.0, 0.0, 0.0), "look": Vector3(8.0, 0.0, 0.0), "al": Vector3(-0.30, 0.56, 0.06), "el": Vector3(1.0, 0.2, -0.3), "fl": Vector3(-0.9, 0.2, 0.7), "pl": Vector3(0.0, -1.0, 0.2), "ar": Vector3(0.28, 0.44, 0.00), "er": Vector3(-1.0, 0.2, -0.3), "fr": Vector3(0.9, 0.2, 0.7), "pr": Vector3(0.0, -1.0, 0.2)},
			{"al": Vector3(-0.38, 0.56, 0.06), "ar": Vector3(0.36, 0.44, 0.00)}],
		"sign_turn": [{"hips": Vector3(0.03, -0.06, -0.30), "pelvis": Vector3(4.0, 0.0, 14.0), "chest": Vector3(6.0, 6.0, 12.0), "look": Vector3(6.0, 0.0, 0.0), "al": Vector3(-0.06, 0.52, 0.42), "el": Vector3(1.0, 0.0, 0.2), "fl": Vector3(-1.0, 0.2, 0.3), "pl": Vector3(0.0, 0.5, -1.0), "ar": Vector3(0.08, 0.52, -0.52), "er": Vector3(-1.0, -0.2, 0.0), "fr": Vector3(1.0, 0.2, -0.2), "pr": Vector3(0.0, 0.5, 1.0)},
			{"al": Vector3(-0.10, 0.50, 0.56), "ar": Vector3(0.12, 0.50, -0.62)}],
	}
	for id: String in signs:
		var there: Dictionary = Moves.P(ready, (signs[id] as Array)[0])
		out[id] = {"keys": _stand(Moves.P(there, (signs[id] as Array)[1]), there), "hold": 1, "in": 0.07, "feet": 0.0, "hands": "two", "eyes_down": {"sign_rise": 0.50, "sign_turn": 0.16}.get(id, 0.0)}
	out["sign_down"] = {"keys": [[0, ready, "in"], [3, Moves.P(V, {"hips": Vector3(0.0, -0.04, -0.20), "al": Vector3(0.10, 0.44, -0.40), "ar": Vector3(-0.10, 0.40, -0.44)}), "out"], [7, V]], "hold": 1, "in": 0.10, "feet": 0.3, "hands_at": [[0, "two", "two"], [3, "fist", "fist"]]}
	# The rope: both fists high above him, one over the other; then all his weight goes down with it.
	var high: Dictionary = Moves.P(ready, {"hips": Vector3(0.02, 0.02, -0.12), "pelvis": Vector3(-2.0, 0.0, 6.0), "chest": Vector3(-10.0, 0.0, 6.0), "look": Vector3(-14.0, 0.0, 0.0), "al": Vector3(-0.14, 0.42, 0.88), "el": Vector3(0.9, 0.5, 0.0), "fl": Vector3(-1.0, 0.2, 0.0), "pl": Vector3(0.0, -1.0, 0.0), "ar": Vector3(0.20, 0.44, 0.62), "er": Vector3(-0.9, 0.5, 0.0), "fr": Vector3(1.0, 0.2, 0.0), "pr": Vector3(0.0, -1.0, 0.0)})
	var low: Dictionary = Moves.P(ready, {"hips": Vector3(0.02, -0.16, -0.46), "pelvis": Vector3(12.0, 0.0, 6.0), "chest": Vector3(24.0, 0.0, 4.0), "look": Vector3(4.0, 0.0, 0.0), "al": Vector3(-0.12, 0.46, -0.12), "el": Vector3(1.0, -0.2, 0.1), "fl": Vector3(-1.0, 0.2, 0.0), "pl": Vector3(0.0, -1.0, 0.0), "ar": Vector3(0.18, 0.44, -0.42), "er": Vector3(-1.0, -0.2, 0.1), "fr": Vector3(1.0, 0.2, 0.0), "pr": Vector3(0.0, -1.0, 0.0)})
	out["sign_call"] = {"keys": [[0, high, "in"], [5, low, "out"], [9, low, "io"], [14, high, "lin"]], "loop": true, "hold": 1, "in": 0.10, "feet": 0.0, "hands": "fist", "eyes_down": 0.22}
	return out

static func _stand(far: Dictionary, pose: Dictionary) -> Array:
	var sunk: Dictionary = Moves.P(pose, {"hips": (pose["hips"] as Vector3) + Vector3(0.0, 0.0, -0.012), "chest": (pose["chest"] as Vector3) + Vector3(1.5, 0.0, 0.0)})
	return [[0, far, "hold"], [1, far, "out"], [4, pose, "io"], [28, sunk, "io"], [52, pose, "io"], [76, sunk, "io"], [100, pose]]
