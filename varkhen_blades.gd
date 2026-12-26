extends RefCounted

# Varkhen with a crescent in each hand: drawn like his other moves (varkhen_moves.gd; the words of a pose stand in pose_solver.gd). A clip "w_x" takes
# the place of "x" while he is armed (weapon_mode.gd); what is not here he does as always, blades in his fists.
# Heavier than his fists: every wind-up is a drawing or two longer, every cut goes through and is caught by the whole body.
const Moves := preload("res://varkhen_moves.gd")

static func P(a: Dictionary, b: Dictionary) -> Dictionary:
	return Moves.P(a, b)

# Lower and more open than with bare hands: one blade out ahead of him, the other high behind his head like a sting.
static func stance() -> Dictionary:
	return P(Moves.stance(), {"hips": Vector3(-0.07, -0.10, -0.34), "pelvis": Vector3(16.0, -4.0, 38.0), "chest": Vector3(16.0, 5.0, 16.0), "look": Vector3(4.0, -4.0, 0.0),
		"ll": Vector3(0.32, 0.46, 0.0), "lr": Vector3(-0.40, -0.40, 0.0), "tr": -16.0,
		"al": Vector3(0.86, 0.26, -0.32), "el": Vector3(0.3, -0.8, -0.5), "pl": Vector3(0.2, -0.9, -0.3), "ar": Vector3(-0.68, -0.14, 0.54), "er": Vector3(-0.9, -0.6, 0.1), "pr": Vector3(0.5, 0.7, -0.5)})

static func clips() -> Dictionary:
	var V: Dictionary = Moves.stance()
	var W: Dictionary = stance()
	var out: Dictionary = {}

	# ---- drawing and putting back ----------------------------------------------------------------------------------------------------
	# Both hands over the shoulders; he dips, rips them up and out, cuts the air once and is there.
	var reach: Dictionary = P(V, {"hips": Vector3(-0.02, 0.0, -0.36), "pelvis": Vector3(24.0, 0.0, 16.0), "chest": Vector3(26.0, 0.0, 4.0), "look": Vector3(6.0, 0.0, 0.0),
		"al": Vector3(0.48, -0.02, 0.64), "el": Vector3(1.0, 0.05, -0.5), "ar": Vector3(-0.48, -0.02, 0.64), "er": Vector3(-1.0, 0.05, -0.5), "pl": Vector3(0.0, 0.0, 0.0), "pr": Vector3(0.0, 0.0, 0.0)})
	var grab: Dictionary = P(reach, {"hips": Vector3(-0.02, -0.02, -0.40), "chest": Vector3(30.0, 0.0, 4.0)})
	var rip: Dictionary = P(V, {"hips": Vector3(0.0, 0.04, -0.12), "pelvis": Vector3(4.0, 0.0, 16.0), "chest": Vector3(-18.0, 0.0, 6.0), "look": Vector3(-4.0, 0.0, 0.0),
		"al": Vector3(0.70, 0.10, 0.62), "el": Vector3(0.6, -0.6, -0.4), "ar": Vector3(-0.70, 0.10, 0.62), "er": Vector3(-0.6, -0.6, -0.4), "sl": 1.12, "sr": 1.12})
	var cross: Dictionary = P(W, {"hips": Vector3(0.0, 0.06, -0.42), "pelvis": Vector3(26.0, 0.0, 20.0), "chest": Vector3(30.0, 0.0, 0.0), "al": Vector3(0.70, 0.30, -0.56), "ar": Vector3(-0.78, 0.10, -0.50), "er": Vector3(-0.8, -0.6, 0.2)})
	out["w_draw"] = {"keys": [[0, reach, "io"], [3, grab, "hold"], [4, grab, "snap"], [6, rip, "hold"], [7, rip, "snap"], [8, cross, "hold"], [10, cross, "io"], [14, W]], "grab": 4, "hold": 1, "in": 0.07, "feet": 0.6, "face": 0.4}
	# Back: one turn of the wrists, over the shoulders, home.
	var flourish: Dictionary = P(W, {"hips": Vector3(-0.02, -0.04, -0.18), "pelvis": Vector3(4.0, 0.0, 28.0), "chest": Vector3(-8.0, 0.0, 8.0), "al": Vector3(0.70, 0.24, 0.50), "el": Vector3(0.7, -0.5, -0.4), "ar": Vector3(-0.72, 0.14, 0.50), "er": Vector3(-0.7, -0.5, -0.4)})
	out["w_sheath"] = {"keys": [[0, W, "io"], [3, flourish, "hold"], [4, flourish, "io"], [7, reach, "hold"], [9, grab, "io"], [11, reach, "io"], [16, V]], "grab": 8, "hold": 1, "in": 0.08, "feet": 0.6}

	# ---- standing and going ----------------------------------------------------------------------------------------------------------
	# He never stands still: the weight goes from the back leg to the front one and home again, the high blade circles, the low one dips and flicks.
	var fore: Dictionary = P(W, {"hips": Vector3(0.05, 0.05, -0.31), "pelvis": Vector3(19.0, 3.0, 30.0), "chest": Vector3(12.0, -4.0, 10.0), "look": Vector3(3.0, 0.0, 0.0), "tr": -34.0, "al": Vector3(0.84, 0.34, -0.14), "pl": Vector3(0.3, -0.8, -0.5), "ar": Vector3(-0.74, 0.0, 0.62)})
	var high: Dictionary = P(W, {"hips": Vector3(0.00, -0.02, -0.28), "chest": Vector3(6.0, 2.0, 18.0), "al": Vector3(0.88, 0.22, -0.20), "ar": Vector3(-0.70, -0.20, 0.66), "pr": Vector3(0.3, 0.8, -0.4)})
	var deep: Dictionary = P(W, {"hips": Vector3(-0.12, -0.16, -0.40), "pelvis": Vector3(14.0, -7.0, 44.0), "chest": Vector3(22.0, 8.0, 20.0), "tl": 6.0, "al": Vector3(0.82, 0.30, -0.44), "ar": Vector3(-0.60, -0.22, 0.44)})
	var flick: Dictionary = P(deep, {"al": Vector3(0.86, 0.32, -0.30), "pl": Vector3(-0.1, -1.0, 0.0), "chest": Vector3(20.0, 7.0, 18.0)})
	out["w_idle"] = {"keys": [[0, W, "io"], [11, fore, "io"], [15, fore, "io"], [25, high, "io"], [36, deep, "io"], [39, flick, "io"], [42, deep, "io"], [52, W]], "loop": true, "hold": 2, "in": 0.2, "feet": 1.0}
	var prowl: Dictionary = P(W, {"hips": Vector3(0.0, 0.03, -0.24), "pelvis": Vector3(18.0, 0.0, 24.0), "chest": Vector3(20.0, 0.0, 10.0)})
	out["w_walk"] = Moves._cycle(prowl, Vector3(0.0, 1.0, 0.0), {"stride": 0.92, "ground": 0.42, "drawings": 12, "lift": 0.13, "bob": 0.022, "twist": 7.0, "swing": 0.04, "lean": Vector3(3.0, 0.0, 0.0), "wide": 0.15})
	out["w_walk_b"] = Moves._cycle(P(prowl, {"pelvis": Vector3(4.0, 0.0, 26.0), "chest": Vector3(12.0, 0.0, 12.0), "hips": Vector3(0.0, -0.05, -0.22)}), Vector3(0.0, -1.0, 0.0), {"stride": 0.80, "ground": 0.44, "drawings": 12, "lift": 0.10, "bob": 0.018, "twist": 5.0, "swing": 0.03, "lean": Vector3.ZERO, "wide": 0.16})
	out["w_walk_l"] = Moves._cycle(P(prowl, {"pelvis": Vector3(14.0, 5.0, 18.0)}), Vector3(1.0, 0.0, 0.0), {"stride": 0.66, "ground": 0.46, "drawings": 12, "lift": 0.09, "bob": 0.02, "twist": 2.0, "swing": 0.02, "lean": Vector3(0.0, 3.0, 0.0), "wide": 0.20})
	out["w_walk_r"] = Moves._cycle(P(prowl, {"pelvis": Vector3(14.0, -5.0, 28.0)}), Vector3(-1.0, 0.0, 0.0), {"stride": 0.66, "ground": 0.46, "drawings": 12, "lift": 0.09, "bob": 0.02, "twist": 2.0, "swing": 0.02, "lean": Vector3(0.0, -3.0, 0.0), "wide": 0.20})
	# Running he drags them behind him, low and wide, and the arms do not swing.
	var race: Dictionary = P(W, {"hips": Vector3(0.0, 0.17, -0.2), "pelvis": Vector3(28.0, 0.0, 4.0), "chest": Vector3(32.0, 0.0, 0.0), "look": Vector3(10.0, 0.0, 0.0),
		"al": Vector3(0.66, -0.46, -0.20), "el": Vector3(0.4, -0.6, 0.6), "pl": Vector3(-0.4, 0.8, -0.4), "ar": Vector3(-0.66, -0.46, -0.20), "er": Vector3(-0.4, -0.6, 0.6), "pr": Vector3(0.4, 0.8, -0.4)})
	out["w_run"] = Moves._cycle(race, Vector3(0.0, 1.0, 0.0), {"stride": 1.55, "ground": 0.20, "drawings": 10, "lift": 0.24, "bob": 0.070, "twist": 11.0, "swing": 0.06, "lean": Vector3(4.0, 0.0, 0.0), "wide": 0.07})

	# ---- the string of three ---------------------------------------------------------------------------------------------------------
	# One: the high blade comes round flat from behind him and goes all the way across.
	var one_load: Dictionary = P(W, {"hips": Vector3(-0.10, -0.16, -0.36), "pelvis": Vector3(8.0, -6.0, 52.0), "chest": Vector3(10.0, -6.0, 30.0), "look": Vector3(6.0, 0.0, 0.0), "ar": Vector3(-0.84, -0.26, 0.24), "er": Vector3(-0.5, -0.8, 0.5), "pr": Vector3(0.4, 0.4, -1.0), "al": Vector3(0.62, 0.46, 0.04)})
	var one_long: Dictionary = P(W, {"hips": Vector3(0.0, 0.14, -0.30), "pelvis": Vector3(14.0, 0.0, 8.0), "chest": Vector3(14.0, 0.0, -8.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.28, 0.58, 0.04), "tr": -36.0, "ar": Vector3(-0.92, -0.06, 0.14), "er": Vector3(-0.7, -0.4, 0.5), "pr": Vector3(0.5, 0.3, -1.0), "sr": 1.26, "al": Vector3(0.50, 0.10, -0.30)})
	var one_hit: Dictionary = P(W, {"hips": Vector3(0.05, 0.32, -0.34), "pelvis": Vector3(18.0, 2.0, -20.0), "chest": Vector3(14.0, 4.0, -26.0), "look": Vector3(6.0, 4.0, 0.0), "ll": Vector3(0.28, 0.64, 0.0), "lr": Vector3(-0.32, -0.44, 0.0), "tr": -52.0, "yr": 20.0, "kr": Vector3(-0.4, 1.0, 0.0),
		"ar": Vector3(-0.92, 0.12, 0.04), "er": Vector3(-0.9, 0.1, 0.0), "pr": Vector3(0.5, 0.1, -1.0), "sr": 1.08, "al": Vector3(0.66, -0.30, -0.10), "el": Vector3(0.4, -1.0, 0.2)})
	var one_thru: Dictionary = P(one_hit, {"hips": Vector3(0.07, 0.36, -0.40), "pelvis": Vector3(22.0, 4.0, -36.0), "chest": Vector3(20.0, 6.0, -36.0), "ar": Vector3(0.22, 0.70, -0.24), "sr": 1.0, "al": Vector3(0.60, -0.46, 0.10)})
	out["w_jab_l"] = {"keys": [[0, one_load, "out"], [1, one_load, "hold"], [2, one_long, "hold"], [3, one_hit, "hold"], [4, one_hit, "out"], [6, one_thru, "hold"], [9, one_thru, "io"], [15, W]], "contact": 3, "limb": "Hand_R", "hold": 1, "in": 0.06, "feet": 0.0}
	# Two: from under everything, both edges up through him; it takes them off the floor.
	var two_load: Dictionary = P(W, {"hips": Vector3(0.04, 0.02, -0.5), "pelvis": Vector3(24.0, 4.0, -6.0), "chest": Vector3(34.0, 0.0, -14.0), "look": Vector3(4.0, 0.0, 0.0), "al": Vector3(0.62, -0.30, -0.56), "el": Vector3(0.6, -0.8, 0.3), "ar": Vector3(-0.62, -0.30, -0.56), "er": Vector3(-0.6, -0.8, 0.3)})
	var two_long: Dictionary = P(W, {"hips": Vector3(0.02, 0.22, -0.26), "pelvis": Vector3(8.0, 0.0, 10.0), "chest": Vector3(4.0, 0.0, 4.0), "look": Vector3(-6.0, 0.0, 0.0), "ll": Vector3(0.24, 0.54, 0.0), "tr": -50.0, "al": Vector3(0.3, 0.8, -0.34), "ar": Vector3(-0.3, 0.8, -0.34), "sl": 1.26, "sr": 1.26, "er": Vector3(-0.7, 0.0, -0.8)})
	var two_hit: Dictionary = P(W, {"hips": Vector3(0.02, 0.34, -0.06), "pelvis": Vector3(4.0, 0.0, 20.0), "chest": Vector3(-10.0, 0.0, 8.0), "look": Vector3(-14.0, 0.0, 0.0), "ll": Vector3(0.24, 0.52, 0.0), "tl": -40.0, "kl": Vector3(0.2, 1.0, 0.0), "lr": Vector3(-0.28, -0.16, 0.12), "tr": -58.0, "yr": 10.0, "kr": Vector3(-0.2, 1.0, 0.0),
		"al": Vector3(0.16, 0.94, -0.04), "el": Vector3(0.7, 0.0, -0.8), "pl": Vector3(-1.0, 0.0, 0.0), "ar": Vector3(-0.16, 0.94, -0.04), "er": Vector3(-0.7, 0.0, -0.8), "pr": Vector3(1.0, 0.0, 0.0)})
	var two_air: Dictionary = P(two_hit, {"hips": Vector3(0.02, 0.28, 0.04), "pelvis": Vector3(-8.0, 0.0, 26.0), "chest": Vector3(-26.0, 0.0, 10.0), "al": Vector3(0.66, 0.06, 0.74), "ar": Vector3(-0.66, 0.06, 0.74), "ll": Vector3(0.20, 0.44, 0.40), "tl": -36.0, "kl": Vector3(0.2, 1.0, 0.7), "lr": Vector3(-0.24, -0.26, 0.0), "tr": -72.0})
	var open: Dictionary = P(two_air, {"hips": Vector3(0.0, 0.02, 0.02), "pelvis": Vector3(20.0, 0.0, 16.0), "chest": Vector3(16.0, 0.0, 4.0), "look": Vector3(6.0, 0.0, 0.0), "al": Vector3(0.84, 0.10, 0.30), "ar": Vector3(-0.84, 0.0, 0.24), "lr": Vector3(-0.28, -0.36, 0.36)})
	out["w_launch"] = {"keys": [[0, two_load, "hold"], [1, two_load, "hold"], [2, two_long, "hold"], [3, two_hit, "hold"], [5, two_hit, "out"], [8, two_air, "hold"], [12, two_air, "io"], [17, open]], "contact": 3, "limb": "Hand_L", "hold": 1, "in": 0.06, "feet": 0.0}
	# Three: both over his head, and down through him into the floor.
	var three_load: Dictionary = P(open, {"hips": Vector3(0.0, 0.06, -0.02), "pelvis": Vector3(-22.0, 0.0, 8.0), "chest": Vector3(-32.0, 0.0, 0.0), "look": Vector3(-6.0, 0.0, 0.0), "ll": Vector3(0.20, -0.10, 0.34), "tl": -60.0, "kl": Vector3(0.3, 1.0, -0.2), "lr": Vector3(-0.20, -0.30, 0.42), "tr": -70.0, "kr": Vector3(-0.3, 1.0, -0.2),
		"al": Vector3(0.34, -0.20, 0.82), "el": Vector3(1.0, 0.4, 0.2), "ar": Vector3(-0.34, -0.20, 0.82), "er": Vector3(-1.0, 0.4, 0.2)})
	var three_long: Dictionary = P(three_load, {"pelvis": Vector3(8.0, 0.0, 4.0), "chest": Vector3(8.0, 0.0, 0.0), "al": Vector3(0.22, 0.80, 0.48), "ar": Vector3(-0.22, 0.80, 0.48), "sl": 1.26, "sr": 1.26, "ll": Vector3(0.20, 0.10, 0.30)})
	var three_hit: Dictionary = P(three_load, {"hips": Vector3(0.0, 0.20, -0.18), "pelvis": Vector3(42.0, 0.0, 0.0), "chest": Vector3(36.0, 0.0, 0.0), "look": Vector3(26.0, 0.0, 0.0), "al": Vector3(0.16, 0.82, -0.36), "el": Vector3(1.0, 0.0, 0.2), "ar": Vector3(-0.16, 0.82, -0.36), "er": Vector3(-1.0, 0.0, 0.2),
		"ll": Vector3(0.24, 0.16, 0.26), "tl": -30.0, "kl": Vector3(0.4, 1.0, 0.3), "lr": Vector3(-0.24, -0.56, 0.44), "tr": -76.0, "kr": Vector3(-0.3, 0.8, -0.6)})
	var three_land: Dictionary = P(W, {"hips": Vector3(0.0, 0.10, -0.54), "pelvis": Vector3(36.0, 0.0, 10.0), "chest": Vector3(34.0, 0.0, 0.0), "look": Vector3(14.0, 0.0, 0.0), "ll": Vector3(0.36, 0.36, 0.0), "kl": Vector3(0.4, 1.0, 0.0), "lr": Vector3(-0.40, -0.30, 0.0), "tr": -34.0, "al": Vector3(0.66, 0.26, -0.58), "el": Vector3(0.9, -0.4, 0.2), "ar": Vector3(-0.72, 0.16, -0.54), "er": Vector3(-0.9, -0.4, 0.2)})
	out["w_light_3"] = {"keys": [[0, three_load, "out"], [3, three_load, "hold"], [4, three_long, "hold"], [5, three_hit, "hold"], [8, three_hit, "in"], [10, three_land, "hold"], [15, three_land, "io"], [25, W]], "contact": 5, "limb": "Hand_L", "hold": 1, "in": 0.06, "feet": 0.0}

	# ---- heavy -----------------------------------------------------------------------------------------------------------------------
	# Both blades far behind his right side, then the whole man goes round with them; they pass through and pull him on.
	var heavy_load: Dictionary = P(W, {"hips": Vector3(-0.14, -0.20, -0.42), "pelvis": Vector3(8.0, -8.0, 62.0), "chest": Vector3(12.0, -12.0, 46.0), "look": Vector3(6.0, 0.0, 0.0), "ll": Vector3(0.32, 0.46, 0.0), "kl": Vector3(0.0, 1.0, 0.0), "lr": Vector3(-0.44, -0.38, 0.0), "tr": -4.0, "yr": 64.0, "kr": Vector3(-1.0, 0.8, 0.0),
		"ar": Vector3(-0.86, -0.32, 0.26), "er": Vector3(-0.4, -1.0, 0.7), "pr": Vector3(0.3, 0.5, -1.0), "al": Vector3(-0.10, 0.50, 0.10), "el": Vector3(0.8, 0.3, -0.5)})
	var heavy_long: Dictionary = P(W, {"hips": Vector3(0.02, 0.16, -0.30), "pelvis": Vector3(14.0, 6.0, 6.0), "chest": Vector3(14.0, 8.0, -10.0), "look": Vector3(8.0, 0.0, 0.0), "ll": Vector3(0.26, 0.54, 0.0), "lr": Vector3(-0.44, -0.26, 0.10), "tr": -40.0, "ar": Vector3(-0.92, -0.1, 0.12), "er": Vector3(-0.4, -0.4, 1.0), "pr": Vector3(0.6, 0.6, -0.6), "sr": 1.36, "al": Vector3(0.50, 0.40, -0.10)})
	var heavy_hit: Dictionary = P(W, {"hips": Vector3(0.12, 0.40, -0.30), "pelvis": Vector3(20.0, 14.0, -34.0), "chest": Vector3(12.0, 12.0, -18.0), "look": Vector3(8.0, 8.0, 0.0), "ll": Vector3(0.30, 0.62, 0.0), "yl": -14.0, "kl": Vector3(0.6, 1.0, 0.0), "lr": Vector3(-0.54, -0.18, 0.34), "tr": -52.0, "yr": 30.0, "kr": Vector3(-1.0, 0.5, 0.2),
		"ar": Vector3(-0.93, 0.06, 0.06), "er": Vector3(-0.8, 0.1, 0.8), "pr": Vector3(0.5, -0.1, -0.8), "sr": 1.12, "al": Vector3(0.78, -0.20, 0.10), "el": Vector3(0.4, -1.0, 0.3)})
	var heavy_push: Dictionary = P(heavy_hit, {"hips": Vector3(0.13, 0.44, -0.32), "chest": Vector3(12.0, 12.0, -24.0), "lr": Vector3(-0.54, -0.14, 0.38)})
	var heavy_thru: Dictionary = P(heavy_hit, {"hips": Vector3(0.10, 0.42, -0.46), "pelvis": Vector3(28.0, 6.0, -56.0), "chest": Vector3(28.0, 4.0, -42.0), "look": Vector3(8.0, 6.0, 4.0), "lr": Vector3(-0.36, 0.20, 0.05), "tr": -20.0, "yr": -10.0, "kr": Vector3(-0.3, 1.0, 0.2), "ar": Vector3(0.14, 0.70, -0.38), "er": Vector3(-0.9, 0.3, 0.3), "sr": 1.0, "al": Vector3(0.70, -0.44, 0.24)})
	out["w_hook_heavy"] = {"keys": [[0, heavy_load, "out"], [3, P(heavy_load, {"hips": Vector3(-0.16, -0.23, -0.46)}), "hold"], [4, heavy_long, "hold"], [5, heavy_hit, "hold"], [6, heavy_hit, "out"], [10, heavy_push, "hold"], [11, heavy_push, "snap"], [14, heavy_thru, "hold"], [18, heavy_thru, "io"], [28, W]], "contact": 5, "limb": "Hand_R", "hold": 1, "in": 0.08, "feet": 0.0}

	# ---- guard -----------------------------------------------------------------------------------------------------------------------
	var shut: Dictionary = P(W, {"hips": Vector3(0.0, -0.10, -0.48), "pelvis": Vector3(8.0, 0.0, 28.0), "chest": Vector3(20.0, 0.0, 8.0), "look": Vector3(10.0, 0.0, 0.0), "ll": Vector3(0.50, 0.34, 0.0), "yl": 30.0, "kl": Vector3(0.7, 1.0, 0.0), "lr": Vector3(-0.54, -0.36, 0.0), "yr": 56.0, "kr": Vector3(-1.0, 0.4, 0.0), "tr": 0.0,
		"al": Vector3(0.66, 0.42, 0.20), "el": Vector3(0.9, -0.2, -0.8), "pl": Vector3(-0.8, -0.5, 0.0), "ar": Vector3(-0.72, 0.30, 0.20), "er": Vector3(-0.9, -0.2, -0.8), "pr": Vector3(0.8, -0.5, 0.0)})
	# The same gate with steel in it (varkhen_moves.gd): crushed, driven back, open again.
	var crush: Dictionary = P(shut, {"hips": Vector3(0.05, -0.32, -0.48), "pelvis": Vector3(-4.0, 6.0, 12.0), "chest": Vector3(36.0, 6.0, 14.0), "look": Vector3(22.0, 4.0, 6.0), "tl": 22.0, "tr": 10.0, "al": Vector3(0.30, 0.44, 0.16), "ar": Vector3(-0.28, 0.42, 0.10)})
	out["w_guard_hit"] = {"keys": [[0, crush, "hold"], [3, crush, "out"], [7, P(shut, {"hips": Vector3(0.02, -0.24, -0.48), "chest": Vector3(30.0, 2.0, 6.0)}), "io"], [13, shut]], "hold": 1, "in": 0.0, "feet": 1.0}
	# Spent: both points on the floor beside him, he hangs between them and pumps air.
	var spent: Dictionary = P(W, {"hips": Vector3(-0.02, -0.06, -0.26), "pelvis": Vector3(34.0, 4.0, 14.0), "chest": Vector3(46.0, 8.0, 0.0), "look": Vector3(38.0, 8.0, 4.0), "ll": Vector3(0.36, 0.30, 0.0), "lr": Vector3(-0.38, -0.30, 0.0), "tr": -10.0,
		"al": Vector3(0.62, 0.14, -0.66), "el": Vector3(0.9, -0.5, 0.0), "pl": Vector3(-0.4, 0.8, -0.4), "ar": Vector3(-0.62, 0.10, -0.66), "er": Vector3(-0.9, -0.5, 0.0), "pr": Vector3(0.4, 0.8, -0.4)})
	var heave: Dictionary = P(spent, {"hips": Vector3(-0.01, -0.08, -0.16), "pelvis": Vector3(26.0, 3.0, 14.0), "chest": Vector3(24.0, 6.0, 0.0), "look": Vector3(16.0, 6.0, 2.0), "al": Vector3(0.70, 0.06, -0.58), "ar": Vector3(-0.70, 0.02, -0.58)})
	out["w_idle_tired"] = {"keys": [[0, spent, "io"], [8, heave, "io"], [10, heave, "io"], [22, spent]], "loop": true, "hold": 2, "in": 0.3, "feet": 1.0}
	out["w_guard"] = {"keys": [[0, shut, "io"], [10, P(shut, {"hips": Vector3(0.0, -0.12, -0.44), "chest": Vector3(25.0, 0.0, 2.0)}), "io"], [20, shut]], "loop": true, "hold": 2, "in": 0.07, "feet": 1.0}
	return out
