extends RefCounted

# Varkhen's drawings for the fakes up and down (half_swipe.gd) and for the fight in the air (air_fight.gd), his own and those of the one he strikes.
# Made with the words of varkhen_moves.gd, which adds them to his library; tools/bake_moves.gd bakes all of it.
# `from` = poses that live there: stance, tuck, top, down, crouch, launch (the keys of the up blow), slam (he lies).

static func add(out: Dictionary, from: Dictionary, P: Callable, flip: Callable, spun: Callable) -> void:
	_levels(out, from, P, flip)
	_air(out, from, P, spun)
	_struck(out, from, P)

# ---- high and low on the floor --------------------------------------------------------------------------------------------------------------
static func _levels(out: Dictionary, from: Dictionary, P: Callable, flip: Callable) -> void:
	var V: Dictionary = from["stance"]
	# He grows, the lead hand comes over the top: everything says "head".
	var high: Dictionary = P.call(V, {"hips": Vector3(0.0, 0.10, -0.08), "pelvis": Vector3(2.0, 0.0, -6.0), "chest": Vector3(-10.0, -8.0, -30.0), "look": Vector3(-8.0, 0.0, 0.0), "tl": -20.0, "tr": -52.0,
		"al": Vector3(0.66, -0.02, 0.66), "el": Vector3(1.0, -0.4, 0.0), "ar": Vector3(-0.28, 0.66, 0.16), "er": Vector3(-0.8, -0.8, -0.2)})
	out["fake_high"] = {"keys": [[0, high, "hold"], [1, high, "out"], [4, P.call(high, {"hips": Vector3(0.0, 0.16, -0.06), "al": Vector3(0.58, 0.16, 0.74)}), "io"], [10, P.call(high, {"hips": Vector3(0.0, 0.17, -0.07)})]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.4}
	# And away under it: down on one leg, the other one goes round over the floor and takes his feet along.
	var drops: Dictionary = P.call(V, {"hips": Vector3(0.10, -0.06, -0.46), "pelvis": Vector3(26.0, 6.0, 8.0), "chest": Vector3(30.0, 0.0, 46.0), "look": Vector3(8.0, 0.0, 10.0), "ll": Vector3(0.20, 0.16, 0.0), "tl": -40.0, "yl": 20.0, "kl": Vector3(0.6, 1.0, 0.0), "lr": Vector3(-0.60, -0.34, 0.03), "tr": -20.0, "yr": 40.0, "kr": Vector3(-0.6, 0.9, 0.5),
		"al": Vector3(0.62, 0.40, -0.52), "el": Vector3(0.9, -0.4, 0.2), "ar": Vector3(-0.60, 0.10, -0.42), "er": Vector3(-0.8, -0.6, 0.2)})
	var swings: Dictionary = P.call(drops, {"hips": Vector3(0.14, -0.10, -0.55), "pelvis": Vector3(12.0, 16.0, 0.0), "chest": Vector3(28.0, 8.0, 20.0), "lr": Vector3(-0.92, 0.36, 0.08), "yr": 30.0, "kr": Vector3(-0.2, 0.6, 1.0), "al": Vector3(0.60, 0.10, -0.74), "ar": Vector3(-0.70, 0.30, 0.10)})
	var takes: Dictionary = P.call(drops, {"hips": Vector3(0.14, -0.06, -0.60), "pelvis": Vector3(6.0, 22.0, -40.0), "chest": Vector3(30.0, 10.0, 2.0), "look": Vector3(10.0, 0.0, 0.0), "yl": 60.0, "lr": Vector3(-0.12, 1.02, 0.12), "tr": 0.0, "yr": -30.0, "kr": Vector3(0.0, 0.3, 1.0), "al": Vector3(0.66, -0.16, -0.70), "el": Vector3(0.8, -0.6, 0.0), "ar": Vector3(-0.66, 0.34, 0.24)})
	var past: Dictionary = P.call(takes, {"pelvis": Vector3(8.0, 18.0, -78.0), "chest": Vector3(28.0, 6.0, -14.0), "yl": 90.0, "lr": Vector3(0.62, 0.84, 0.08), "yr": -80.0, "ar": Vector3(-0.50, 0.60, 0.06)})
	var gathers: Dictionary = P.call(V, {"hips": Vector3(0.02, -0.02, -0.44), "pelvis": Vector3(26.0, 0.0, 4.0), "chest": Vector3(26.0, 0.0, 6.0), "ll": Vector3(0.22, 0.24, 0.0), "lr": Vector3(-0.20, -0.20, 0.0), "tr": -34.0})
	out["sweep"] = {"keys": [[0, P.call(high, {"hips": Vector3(0.06, 0.02, -0.24), "chest": Vector3(14.0, 0.0, -10.0)}), "hold"], [1, drops, "hold"], [3, swings, "hold"], [4, P.call(takes, {"lr": Vector3(-0.60, 0.86, 0.08), "pelvis": Vector3(10.0, 20.0, -20.0)}), "hold"], [5, takes, "hold"], [6, takes, "out"], [9, past, "io"], [12, P.call(gathers, {"pelvis": Vector3(20.0, 6.0, -40.0), "lr": Vector3(0.10, 0.44, 0.08), "ll": Vector3(0.20, 0.10, 0.0), "hips": Vector3(0.08, -0.06, -0.44), "kr": Vector3(0.3, 1.0, 0.2)}), "io"], [15, gathers, "io"], [19, V]],
		"contact": 5, "limb": "Foot_R", "reach": 1.05, "hold": 1, "in": 0.05, "feet": 0.0, "eyes_down": 0.6}
	# The other way: the whole man drops, eyes and hand go for the legs ...
	var low: Dictionary = P.call(V, {"hips": Vector3(0.02, 0.12, -0.52), "pelvis": Vector3(30.0, 0.0, 4.0), "chest": Vector3(36.0, 0.0, 50.0), "look": Vector3(26.0, 0.0, 0.0), "ll": Vector3(0.24, 0.44, 0.0), "kl": Vector3(0.5, 1.0, 0.0), "lr": Vector3(-0.28, -0.44, 0.0), "tr": -44.0,
		"al": Vector3(0.10, 0.74, -0.62), "el": Vector3(1.0, 0.0, 0.2), "ar": Vector3(-0.54, -0.10, -0.50), "er": Vector3(-0.7, -1.0, 0.2)})
	out["fake_low"] = {"keys": [[0, low, "hold"], [1, low, "out"], [4, P.call(low, {"hips": Vector3(0.02, 0.18, -0.56), "al": Vector3(0.02, 0.82, -0.54)}), "io"], [10, P.call(low, {"hips": Vector3(0.02, 0.19, -0.55)})]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.4}
	# ... and the far fist comes up between his hands.
	var up: Dictionary = (out["launch"] as Dictionary).duplicate()
	up["keys"] = (up["keys"] as Array).map(func(key: Array) -> Array: return [key[0], flip.call(key[1])] + key.slice(2))
	(up["keys"] as Array)[0] = [0, P.call(low, {"chest": Vector3(40.0, 0.0, 40.0), "ar": Vector3(-0.46, 0.00, -0.70), "pr": Vector3(0.3, 0.2, 1.0)}), "hold"]
	(up["keys"] as Array)[-1] = [16, from["top"]]
	up["limb"] = "Hand_R"
	up["in"] = 0.05
	out["rise"] = up
	# The rival covers his legs.
	var covers: Dictionary = P.call(V, {"hips": Vector3(0.0, -0.10, -0.46), "pelvis": Vector3(24.0, 0.0, 14.0), "chest": Vector3(34.0, 0.0, 4.0), "look": Vector3(12.0, 0.0, 0.0), "ll": Vector3(0.24, 0.24, 0.0), "lr": Vector3(-0.26, -0.24, 0.0), "tr": -30.0,
		"al": Vector3(0.24, 0.56, -0.70), "el": Vector3(1.0, -0.1, 0.3), "ar": Vector3(-0.20, 0.50, -0.72), "er": Vector3(-1.0, -0.1, 0.3)})
	out["guard_low"] = {"keys": [[0, covers, "out"], [3, P.call(covers, {"hips": Vector3(0.0, -0.08, -0.50)}), "io"], [9, covers, "io"], [14, V]], "hold": 2, "in": 0.04, "feet": 0.6}

# ---- up there ---------------------------------------------------------------------------------------------------------------------------------
static func _air(out: Dictionary, from: Dictionary, P: Callable, spun: Callable) -> void:
	var A: Dictionary = P.call(from["top"], {"hips": Vector3(0.0, 0.06, 0.0), "pelvis": Vector3(12.0, 0.0, 20.0), "chest": Vector3(14.0, 0.0, 8.0), "look": Vector3(2.0, 0.0, 0.0), "ll": Vector3(0.20, 0.36, 0.46), "tl": -34.0, "kl": Vector3(0.3, 1.0, 0.6), "lr": Vector3(-0.22, -0.34, 0.26), "tr": -58.0, "kr": Vector3(-0.2, 1.0, 0.0),
		"al": Vector3(0.36, 0.60, -0.08), "el": Vector3(0.8, -0.8, -0.2), "ar": Vector3(-0.30, 0.42, -0.10), "er": Vector3(-0.8, -0.8, -0.2)})
	# 1: a wide hook, the body swings through under it and the legs pass each other.
	var hook_load: Dictionary = P.call(A, {"pelvis": Vector3(8.0, 0.0, -26.0), "chest": Vector3(4.0, 8.0, -36.0), "al": Vector3(0.92, -0.30, 0.10), "el": Vector3(0.4, -1.0, 0.2), "ar": Vector3(-0.10, 0.62, 0.0)})
	var hook_hit: Dictionary = P.call(A, {"hips": Vector3(0.0, 0.16, 0.0), "pelvis": Vector3(20.0, 0.0, 36.0), "chest": Vector3(12.0, -8.0, 34.0), "ll": Vector3(0.22, -0.30, 0.22), "tl": -64.0, "kl": Vector3(0.2, 1.0, 0.0), "lr": Vector3(-0.20, 0.40, 0.52), "tr": -30.0, "kr": Vector3(-0.3, 1.0, 0.6), "al": Vector3(0.30, 0.94, 0.16), "el": Vector3(1.0, 0.0, 0.3), "sl": 1.14, "ar": Vector3(-0.62, 0.02, -0.20)})
	var hook_past: Dictionary = P.call(hook_hit, {"pelvis": Vector3(22.0, 0.0, 50.0), "chest": Vector3(16.0, -10.0, 46.0), "sl": 1.0, "al": Vector3(-0.34, 0.80, 0.02)})
	out["air_1"] = {"keys": [[0, hook_load, "hold"], [2, P.call(hook_hit, {"al": Vector3(0.72, 0.66, 0.14), "sl": 1.34, "chest": Vector3(10.0, -4.0, 14.0)}), "hold"], [3, hook_hit, "hold"], [4, hook_hit, "out"], [6, hook_past, "io"], [12, A]], "contact": 3, "limb": "Hand_L", "hold": 1, "in": 0.03, "feet": 0.0}
	# 2: the other fist straight down the middle, the knee comes up behind it.
	var straight: Dictionary = P.call(A, {"hips": Vector3(0.0, 0.18, 0.0), "pelvis": Vector3(16.0, 0.0, -30.0), "chest": Vector3(14.0, 6.0, -36.0), "ll": Vector3(0.18, 0.44, 0.48), "lr": Vector3(-0.20, -0.52, 0.14), "tr": -74.0, "ar": Vector3(-0.04, 1.0, 0.10), "er": Vector3(-0.9, -0.2, -0.2), "sr": 1.16, "al": Vector3(0.62, -0.20, -0.10), "el": Vector3(0.6, -1.0, 0.0)})
	out["air_2"] = {"keys": [[0, P.call(hook_past, {"ar": Vector3(-0.66, -0.34, -0.06), "chest": Vector3(10.0, 0.0, 42.0)}), "hold"], [2, P.call(straight, {"sr": 1.40, "ar": Vector3(-0.22, 0.92, 0.10), "chest": Vector3(12.0, 2.0, -12.0)}), "hold"], [3, straight, "hold"], [4, straight, "out"], [6, P.call(straight, {"chest": Vector3(18.0, 8.0, -46.0), "ar": Vector3(0.24, 0.90, -0.02), "sr": 1.0}), "io"], [12, A]], "contact": 3, "limb": "Hand_R", "hold": 1, "in": 0.02, "feet": 0.0}
	# 3: once round with the back to him, the heel arrives.
	var ball: Dictionary = P.call(A, {"pelvis": Vector3(16.0, 0.0, 0.0), "chest": Vector3(26.0, 0.0, -14.0), "look": Vector3(8.0, 0.0, -20.0), "ll": Vector3(0.16, 0.22, 0.50), "lr": Vector3(-0.18, 0.16, 0.54), "tr": -30.0, "kr": Vector3(-0.2, 1.0, 0.6), "al": Vector3(0.30, 0.50, -0.20), "ar": Vector3(-0.30, 0.50, -0.26)})
	var heel: Dictionary = P.call(A, {"hips": Vector3(0.06, 0.16, 0.02), "pelvis": Vector3(-16.0, 30.0, -62.0), "chest": Vector3(10.0, -14.0, 8.0), "look": Vector3(2.0, 0.0, 0.0), "ll": Vector3(0.20, 0.02, 0.44), "tl": -30.0, "kl": Vector3(0.7, 0.9, 0.2), "lr": Vector3(-0.08, 1.10, 1.02), "tr": 20.0, "yr": -50.0, "kr": Vector3(0.3, 0.3, 1.0),
		"al": Vector3(0.60, 0.20, 0.30), "el": Vector3(0.8, -0.4, -0.6), "ar": Vector3(-0.78, -0.30, -0.10), "er": Vector3(-0.6, -1.0, 0.1)})
	var heel_past: Dictionary = P.call(heel, {"pelvis": Vector3(-10.0, 24.0, -90.0), "lr": Vector3(0.40, 0.96, 0.80), "yr": -80.0})
	var turn: Callable = func(pose: Dictionary, deg: float) -> Dictionary:
		var done: Dictionary = spun.call(pose, deg, Vector2.ZERO)
		done["look"] = (pose["look"] as Vector3) + Vector3(0.0, 0.0, deg)
		return done
	out["air_3"] = {"keys": [[0, P.call(A, {"chest": Vector3(20.0, 0.0, -20.0)}), "hold"], [1, turn.call(ball, -90.0), "lin"], [4, turn.call(ball, -260.0), "hold"], [5, turn.call(heel, -360.0), "hold"], [6, turn.call(heel, -360.0), "out"], [8, turn.call(heel_past, -360.0), "io"], [14, turn.call(A, -360.0)]],
		"eyes": [[0, A, "hold"], [1, ball, "hold"], [5, heel, "hold"], [6, heel, "out"], [8, heel_past, "io"], [14, A]], "contact": 5, "limb": "Foot_R", "hold": 1, "in": 0.03, "feet": 0.0}
	# The last one: over ahead in a ball, the heel falls out of the sky on him.
	var axe: Dictionary = P.call(A, {"hips": Vector3(0.04, -0.04, 0.10), "pelvis": Vector3(6.0, 6.0, -26.0), "chest": Vector3(40.0, 0.0, 4.0), "look": Vector3(26.0, 0.0, 0.0), "ll": Vector3(0.20, -0.26, 0.50), "tl": -60.0, "kl": Vector3(0.4, 1.0, -0.4), "lr": Vector3(-0.06, 1.04, 0.98), "tr": 30.0, "yr": 0.0, "kr": Vector3(-0.1, 0.3, 1.0), "al": Vector3(0.66, 0.10, 0.10), "el": Vector3(0.8, -0.5, 0.0), "ar": Vector3(-0.72, -0.10, 0.06), "er": Vector3(-0.8, -0.5, 0.0)})
	var axe_past: Dictionary = P.call(axe, {"hips": Vector3(0.04, 0.02, 0.06), "pelvis": Vector3(24.0, 4.0, -20.0), "chest": Vector3(44.0, 0.0, 2.0), "lr": Vector3(-0.04, 0.86, 0.22), "tr": 0.0})
	var above: Dictionary = P.call(axe, {"pelvis": Vector3(-10.0, 6.0, -20.0), "chest": Vector3(20.0, 0.0, 0.0), "look": Vector3(10.0, 0.0, 0.0), "lr": Vector3(-0.08, 0.94, 1.10)})
	out["air_down"] = {"keys": [[0, P.call(A, {"chest": Vector3(34.0, 0.0, 0.0), "roll": -14.0}), "hold"], [1, P.call(ball, {"chest": Vector3(48.0, 0.0, 0.0), "roll": -80.0}), "lin"], [4, P.call(ball, {"chest": Vector3(44.0, 0.0, 0.0), "roll": -290.0}), "hold"], [5, P.call(above, {"roll": -350.0}), "hold"], [6, P.call(axe, {"roll": -360.0}), "hold"], [7, P.call(axe, {"roll": -360.0}), "snap"], [9, P.call(axe_past, {"roll": -368.0}), "io"], [16, P.call(A, {"roll": -360.0})]],
		"eyes": [[0, A, "hold"], [1, ball, "hold"], [4, above, "hold"], [6, axe, "hold"], [7, axe, "snap"], [9, axe_past, "io"], [16, A]], "contact": 6, "limb": "Foot_R", "hold": 1, "in": 0.03, "feet": 0.0}
	# Up once more: the foot goes up through his chin and the body after it, over backwards.
	var flick: Dictionary = P.call(A, {"hips": Vector3(0.02, 0.10, 0.02), "pelvis": Vector3(-34.0, 6.0, -10.0), "chest": Vector3(-14.0, 0.0, 0.0), "look": Vector3(-6.0, 0.0, 0.0), "ll": Vector3(0.20, 0.06, 0.34), "tl": -60.0, "kl": Vector3(0.3, 1.0, 0.2), "lr": Vector3(-0.05, 0.84, 1.48), "tr": -40.0, "yr": 0.0, "kr": Vector3(-0.1, 0.2, 1.0), "al": Vector3(0.80, -0.20, 0.10), "ar": Vector3(-0.80, -0.20, 0.10), "er": Vector3(-0.6, -0.8, 0.0)})
	out["air_up"] = {"keys": [[0, P.call(A, {"hips": Vector3(0.0, -0.04, -0.10), "pelvis": Vector3(12.0, 0.0, 10.0), "chest": Vector3(40.0, 0.0, 0.0), "lr": Vector3(-0.18, -0.46, 0.30)}), "hold"], [2, P.call(flick, {"lr": Vector3(-0.06, 0.90, 0.84), "pelvis": Vector3(-16.0, 4.0, -8.0)}), "hold"], [3, P.call(flick, {"roll": 12.0}), "hold"], [4, P.call(flick, {"roll": 16.0}), "io"], [6, P.call(flick, {"lr": Vector3(-0.12, 0.72, 0.70), "pelvis": Vector3(-30.0, 4.0, -8.0), "roll": 80.0}), "io"], [8, P.call(ball, {"pelvis": Vector3(4.0, 0.0, 0.0), "roll": 160.0}), "lin"], [11, P.call(ball, {"roll": 300.0}), "out"], [15, P.call(A, {"roll": 360.0})]],
		"eyes": [[0, A, "hold"], [2, flick, "hold"], [4, flick, "io"], [9, ball, "io"], [15, A]], "contact": 3, "limb": "Foot_R", "hold": 1, "in": 0.03, "feet": 0.0}
	# Away with him: both feet, the whole man one line.
	var coil: Dictionary = P.call(ball, {"pelvis": Vector3(-20.0, 0.0, -10.0), "chest": Vector3(44.0, 0.0, 0.0), "look": Vector3(10.0, 0.0, 0.0), "ll": Vector3(0.12, 0.44, 0.72), "lr": Vector3(-0.12, 0.44, 0.70), "tl": 0.0, "tr": 0.0})
	var plank: Dictionary = P.call(A, {"hips": Vector3(0.0, 0.10, 0.12), "pelvis": Vector3(-64.0, 0.0, -8.0), "chest": Vector3(14.0, 0.0, 0.0), "look": Vector3(-6.0, 0.0, 0.0), "ll": Vector3(0.10, 1.30, 1.10), "tl": 66.0, "yl": 4.0, "kl": Vector3(0.2, 0.2, 1.0), "lr": Vector3(-0.10, 1.30, 1.04), "tr": 66.0, "yr": 4.0, "kr": Vector3(-0.2, 0.2, 1.0),
		"al": Vector3(0.76, -0.40, 0.10), "el": Vector3(0.5, -0.8, 0.2), "ar": Vector3(-0.76, -0.40, 0.10), "er": Vector3(-0.5, -0.8, 0.2)})
	out["air_side"] = {"keys": [[0, P.call(A, {"chest": Vector3(30.0, 0.0, 0.0)}), "hold"], [1, coil, "hold"], [3, P.call(plank, {"hips": Vector3(0.0, 0.0, 0.10)}), "hold"], [4, plank, "hold"], [5, plank, "out"], [7, P.call(plank, {"hips": Vector3(0.0, -0.06, 0.10), "ll": Vector3(0.12, 0.92, 0.98), "lr": Vector3(-0.12, 0.80, 0.86)}), "io"], [11, coil, "io"], [16, A]], "contact": 4, "limb": "Foot_L", "hold": 1, "in": 0.03, "feet": 0.0}
	# Out of the air at one who stands: one leg ahead and down, everything else behind it.
	var lance: Dictionary = P.call(A, {"hips": Vector3(0.0, -0.10, 0.06), "pelvis": Vector3(-26.0, 10.0, -34.0), "chest": Vector3(26.0, 0.0, 12.0), "look": Vector3(18.0, 0.0, 0.0), "ll": Vector3(0.20, 0.06, 0.48), "tl": -40.0, "kl": Vector3(0.5, 1.0, 0.4), "lr": Vector3(-0.06, 1.10, 0.20), "tr": 24.0, "yr": -20.0, "kr": Vector3(0.0, 0.4, 1.0),
		"al": Vector3(0.40, 0.44, 0.30), "el": Vector3(0.9, -0.3, -0.4), "ar": Vector3(-0.66, -0.56, 0.30), "er": Vector3(-0.6, -0.4, 0.6)})
	out["dive_kick"] = {"keys": [[0, coil, "hold"], [1, lance, "hold"], [3, P.call(lance, {"hips": Vector3(0.0, -0.08, 0.05), "ar": Vector3(-0.68, -0.54, 0.36)}), "io"], [6, lance]], "contact": 2, "limb": "Foot_R", "hold": 1, "in": 0.05, "feet": 0.0}
	# Off him again: the foot that struck pushes away, half over backwards, open.
	out["dive_off"] = {"keys": [[0, P.call(coil, {"roll": 10.0}), "hold"], [1, P.call(coil, {"roll": 40.0}), "lin"], [5, P.call(ball, {"roll": 220.0}), "out"], [9, P.call(A, {"roll": 350.0}), "out"], [13, P.call(from["down"], {"roll": 360.0})]],
		"eyes": [[0, coil, "io"], [5, ball, "io"], [13, from["down"]]], "hold": 1, "in": 0.06, "feet": 0.0, "face": 0.3}

# ---- the one it happens to ----------------------------------------------------------------------------------------------------------------------
static func _struck(out: Dictionary, from: Dictionary, P: Callable) -> void:
	# Held up by nothing but the blows: he hangs in the air on his back foot's side, limp, and every blow throws another part of him.
	var limp: Dictionary = P.call(from["top"], {"hips": Vector3(0.0, -0.06, -0.06), "pelvis": Vector3(-34.0, 0.0, 6.0), "chest": Vector3(-6.0, 0.0, 0.0), "look": Vector3(-40.0, 0.0, 10.0), "ll": Vector3(0.20, 0.56, 0.30), "tl": -40.0, "kl": Vector3(0.3, 0.8, 0.6), "lr": Vector3(-0.22, 0.26, 0.08), "tr": -50.0, "kr": Vector3(-0.3, 1.0, 0.3),
		"al": Vector3(0.62, 0.40, 0.26), "el": Vector3(0.6, -0.6, -0.4), "ar": Vector3(-0.60, 0.44, 0.18), "er": Vector3(-0.6, -0.6, -0.4)})
	var left: Dictionary = P.call(limp, {"hips": Vector3(-0.10, -0.12, -0.04), "pelvis": Vector3(-22.0, -20.0, -14.0), "chest": Vector3(-12.0, -26.0, -34.0), "look": Vector3(-16.0, -40.0, -64.0), "ll": Vector3(0.34, 0.50, 0.40), "lr": Vector3(-0.16, 0.36, 0.10), "al": Vector3(0.90, 0.24, 0.20), "ar": Vector3(-0.40, 0.60, -0.40)})
	var right: Dictionary = P.call(limp, {"hips": Vector3(0.10, -0.12, -0.04), "pelvis": Vector3(-24.0, 20.0, 24.0), "chest": Vector3(-12.0, 26.0, 34.0), "look": Vector3(-16.0, 40.0, 64.0), "ll": Vector3(0.16, 0.52, 0.16), "lr": Vector3(-0.36, 0.30, 0.38), "al": Vector3(0.40, 0.60, -0.40), "ar": Vector3(-0.90, 0.24, 0.20)})
	var folded: Dictionary = P.call(limp, {"hips": Vector3(0.0, -0.26, 0.02), "pelvis": Vector3(26.0, 0.0, 8.0), "chest": Vector3(50.0, 0.0, 0.0), "look": Vector3(46.0, 0.0, 0.0), "ll": Vector3(0.18, 0.46, 0.40), "tl": -20.0, "lr": Vector3(-0.20, 0.42, 0.34), "tr": -20.0, "al": Vector3(0.24, 0.84, -0.22), "el": Vector3(0.9, 0.0, -0.4), "ar": Vector3(-0.20, 0.86, -0.28), "er": Vector3(-0.9, 0.0, -0.4)})
	var arched: Dictionary = P.call(limp, {"hips": Vector3(0.0, -0.02, 0.06), "pelvis": Vector3(-30.0, 0.0, 0.0), "chest": Vector3(-34.0, 0.0, 0.0), "look": Vector3(-96.0, 0.0, 0.0), "ll": Vector3(0.18, 0.20, 0.06), "tl": -70.0, "lr": Vector3(-0.20, 0.02, -0.02), "tr": -72.0, "al": Vector3(0.80, 0.10, 0.44), "ar": Vector3(-0.80, 0.10, 0.44)})
	for hit in [["air_hurt", left], ["air_hurt_b", right], ["air_hurt_c", folded], ["air_arch", arched]]:
		var hurt: Dictionary = hit[1]
		var on: Dictionary = P.call(hurt, {"look": (hurt["look"] as Vector3) * 1.12, "hips": (hurt["hips"] as Vector3) + Vector3(0.0, -0.05, 0.0)})
		out[hit[0]] = {"keys": [[0, hurt, "hold"], [1, hurt, "out"], [4, on, "io"], [12, limp, "io"], [22, P.call(limp, {"pelvis": Vector3(-44.0, 0.0, 6.0), "al": Vector3(0.64, 0.34, 0.40), "ar": Vector3(-0.62, 0.38, 0.34)})]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.0, "hands": "open"}
	# Thrown up and no more blow for now: he turns slowly on his own weight and sinks. Then his feet find the floor by themselves.
	var sinks: Dictionary = P.call(limp, {"pelvis": Vector3(-46.0, 8.0, 10.0), "al": Vector3(0.66, 0.30, 0.44), "ar": Vector3(-0.62, 0.34, 0.38), "ll": Vector3(0.24, 0.48, 0.52)})
	out["air_limp"] = {"keys": [[0, limp], [14, sinks, "io"], [28, P.call(limp, {"pelvis": Vector3(-26.0, -6.0, 2.0)}), "io"], [42, limp, "io"]], "loop": true, "in": 0.12, "feet": 0.0, "face": 0.0, "hands": "open"}
	# Down he goes, back first; arms and legs stay behind.
	var dropped: Dictionary = {"hips": Vector3(0.0, -0.10, -0.30), "pelvis": Vector3(-78.0, 0.0, 6.0), "chest": Vector3(26.0, 0.0, 0.0), "look": Vector3(-34.0, 0.0, 8.0), "ll": Vector3(0.24, 0.62, 1.16), "tl": -30.0, "kl": Vector3(0.4, 0.2, 1.0), "lr": Vector3(-0.22, 0.72, 0.98), "tr": -40.0, "kr": Vector3(-0.4, 0.2, 1.0),
		"al": Vector3(0.52, 0.66, 0.40), "el": Vector3(0.6, -0.2, -0.4), "ar": Vector3(-0.54, 0.62, 0.32), "er": Vector3(-0.6, -0.2, -0.4)}
	out["air_fall"] = {"keys": [[0, P.call(folded, {"pelvis": Vector3(-30.0, 0.0, 8.0)}), "hold"], [1, dropped, "hold"], [5, P.call(dropped, {"al": Vector3(0.58, 0.60, 0.48), "lr": Vector3(-0.22, 0.66, 1.06)}), "io"], [10, dropped]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.0, "hands": "open"}
	out["air_sink"] = {"keys": [[0, dropped]], "len": 12, "hold": 1, "in": 0.16, "feet": 0.0, "face": 0.0, "hands": "open"}
	# His legs are gone from under him: feet ahead and up, he hangs in the air for a blink, then the floor.
	var tripped: Dictionary = {"hips": Vector3(0.0, -0.12, -0.14), "pelvis": Vector3(-30.0, 10.0, 16.0), "chest": Vector3(24.0, -10.0, 0.0), "look": Vector3(16.0, 0.0, 0.0), "ll": Vector3(0.46, 0.56, 0.36), "tl": 10.0, "kl": Vector3(0.6, 0.6, 1.0), "lr": Vector3(0.16, 0.66, 0.46), "tr": 0.0, "kr": Vector3(0.1, 0.5, 1.0),
		"al": Vector3(0.84, 0.20, 0.30), "el": Vector3(0.5, -0.8, 0.0), "ar": Vector3(-0.84, 0.24, 0.24), "er": Vector3(-0.5, -0.8, 0.0)}
	out["swept"] = {"keys": [[0, tripped, "hold"], [1, tripped, "out"], [4, P.call(tripped, {"hips": Vector3(0.0, -0.12, -0.34), "pelvis": Vector3(-62.0, 8.0, 10.0), "ll": Vector3(0.36, 0.74, 0.74), "lr": Vector3(0.0, 0.80, 0.86), "look": Vector3(-8.0, 0.0, 6.0)}), "io"], [9, P.call(from["slam"], {"hips": Vector3(0.0, -0.10, -0.70)})]], "hold": 1, "in": 0.0, "feet": 0.0, "face": 0.0, "hands": "open"}
