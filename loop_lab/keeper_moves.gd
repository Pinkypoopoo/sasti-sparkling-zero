extends RefCounted

# What the Tollkeeper can do. A move is a row of drawings: [second, way, the pose (only what is drawn; a part that is not named flows on to its next drawing,
# soles, grip and the like stay as they were)]. He never stops at a drawing: each part passes through it on a smooth line (see rows()), unless the drawing is held.
#   way      "" flows through; "stop" the blow ends here at full speed (it hit the ground)
#   hit      [from, to]: while the blade is dangerous. hand = his left hand strikes instead
#   lock     until then he turns with you; after it the blow goes where it was aimed
#   go       [from, to, metres]: how far he comes along        spin  [from, to, radians]
#   feet     [[0 right or 1 left, lifts at, lands at], ...]: his own steps in this move; without it he steps when he must
#   warn     the second the crack in his bell flares, so every blow can be read
#   rest     from then on he is open and another move may begin after `end`
#   lead     how much of LEAD he uses: 1 = hips first, sword last; -1 = a blow that travels into him from the sword
#   cut      the picture was cut before it: he is in the first drawing at once
const REST: Dictionary = {}

const MOVES: Dictionary = {
	# Wide from his right to his left: weight on the back leg, the hips pull, the sword comes last and carries him round.
	"reap": {"end": 2.24, "hit": [0.80, 0.98], "lock": 0.70, "go": [0.60, 0.96, 1.5], "feet": [[1, 0.58, 0.82], [0, 0.90, 1.16]], "warn": 0.46, "rest": 1.0, "damage": 300.0, "kind": "light", "keys": [
		[0.16, "", {"hips": Vector3(-0.07, -0.24, 0.05), "chest": Vector3(15, -2, 8), "head": Vector3(6, 0, -4), "hr": Vector3(0.92, 1.44, -0.04), "sword": Vector3(0.44, -0.30, -0.85), "hl": Vector3(-0.52, 1.36, 0.46), "edge": 0.0}],
		[0.46, "", {"hips": Vector3(0.14, -0.30, -0.14), "lean": Vector3(2, 6, -24), "chest": Vector3(4, 8, -42), "head": Vector3(8, 0, 56), "hr": Vector3(1.04, 1.74, -0.62), "sword": Vector3(0.50, 0.20, -0.84), "hl": Vector3(-0.06, 1.68, 0.94), "edge": 90.0, "fr": Vector3(0.46, 0, -0.50), "fl": Vector3(-0.30, 0, 0.42)}],
		[0.74, "", {"hips": Vector3(0.17, -0.38, -0.20), "lean": Vector3(2, 8, -28), "chest": Vector3(4, 10, -50), "head": Vector3(8, 0, 64), "hr": Vector3(1.02, 1.80, -0.74), "sword": Vector3(0.36, 0.28, -0.89), "hl": Vector3(0.02, 1.70, 0.92), "fl": Vector3(-0.34, 0, 0.62)}],
		[0.87, "", {"hips": Vector3(0.0, -0.38, 0.16), "lean": Vector3(12, 0, 4), "chest": Vector3(14, 0, 6), "hr": Vector3(0.90, 1.36, 0.78), "sword": Vector3(0.80, -0.08, 0.60), "hl": Vector3(-0.86, 1.56, 0.20)}],
		[0.95, "", {"lean": Vector3(12, -2, 14), "chest": Vector3(14, -4, 36), "head": Vector3(4, 0, -22), "hr": Vector3(0.0, 1.24, 1.18), "sword": Vector3(-0.42, -0.09, 0.90), "hl": Vector3(-1.02, 1.52, -0.36)}],
		[1.05, "", {"hips": Vector3(-0.10, -0.34, 0.20), "chest": Vector3(12, -8, 56), "hr": Vector3(-0.66, 1.36, 0.70), "sword": Vector3(-0.99, 0.02, -0.02), "fr": Vector3(0.36, 0, -0.18)}],
		[1.22, "", {"hips": Vector3(-0.14, -0.30, 0.14), "lean": Vector3(8, -4, 20), "chest": Vector3(8, -8, 64), "head": Vector3(6, 0, -48), "hr": Vector3(-0.80, 1.56, 0.36), "sword": Vector3(-0.78, 0.16, -0.60), "hl": Vector3(-0.94, 1.40, -0.56)}],
		[1.42, "", {"hips": Vector3(-0.12, -0.34, 0.10), "chest": Vector3(14, -6, 56), "head": Vector3(8, 0, -42), "hr": Vector3(-0.78, 1.44, 0.44), "sword": Vector3(-0.80, 0.06, -0.60)}],
		[1.74, "", {"hips": Vector3(0.02, -0.16, 0.0), "lean": Vector3(2, 0, 0), "chest": Vector3(0, 0, 6), "head": Vector3(12, 0, -4), "hr": Vector3(0.18, 2.44, 0.84), "sword": Vector3(-0.24, 0.96, 0.12), "hl": Vector3(-0.80, 1.36, 0.10)}],
		[2.0, "", {"hr": Vector3(0.90, 2.02, 0.36), "sword": Vector3(0.62, 0.48, -0.62)}],
		[2.24, "", REST]]},
	# Straight down with both hands: he sinks, rises onto his toes, falls on the blow with all his weight, and has to pull the slab out of the ground.
	"slam": {"end": 2.48, "hit": [0.96, 1.10], "lock": 0.88, "go": [0.78, 1.04, 1.1], "feet": [[1, 0.84, 1.05]], "warn": 0.55, "rest": 1.1, "damage": 430.0, "kind": "heavy", "quake": 1.06, "keys": [
		[0.20, "", {"hips": Vector3(0.04, -0.36, -0.02), "lean": Vector3(12, 0, -8), "chest": Vector3(18, 2, -16), "head": Vector3(-4, 0, 16), "hr": Vector3(0.92, 1.40, 0.18), "sword": Vector3(0.52, -0.24, -0.82), "hl": Vector3(-0.30, 1.44, 0.66)}],
		[0.34, "", {"hr": Vector3(0.78, 2.10, 0.42), "sword": Vector3(0.48, 0.44, -0.76), "two": 0.0}],
		[0.52, "", {"hips": Vector3(0.0, 0.0, -0.12), "lean": Vector3(-8, 0, 0), "chest": Vector3(-14, 0, -8), "head": Vector3(26, 0, 4), "hr": Vector3(0.24, 2.92, 0.08), "sword": Vector3(0.08, 0.76, -0.64), "two": 1.0, "edge": 0.0, "fr": Vector3(0.34, 0, -0.34), "fl": Vector3(-0.32, 0, 0.28)}],
		[0.88, "", {"hips": Vector3(0.0, 0.0, -0.18), "lean": Vector3(-10, 0, 0), "chest": Vector3(-24, 0, -8), "head": Vector3(32, 0, 4), "hr": Vector3(0.20, 2.98, -0.18), "sword": Vector3(0.06, 0.42, -0.91), "fl": Vector3(-0.34, 0, 0.66)}],
		[0.985, "", {"hips": Vector3(0.0, -0.18, 0.12), "lean": Vector3(12, 0, 0), "chest": Vector3(10, 0, 0), "hr": Vector3(0.12, 2.66, 0.92), "sword": Vector3(0.02, 0.80, 0.60), "dig": 0.16}],
		[1.06, "stop", {"hips": Vector3(0.0, -0.54, 0.26), "lean": Vector3(26, 0, 0), "chest": Vector3(34, 0, 0), "head": Vector3(-24, 0, 0), "hr": Vector3(0.04, 1.02, 1.18), "sword": Vector3(0.0, -0.34, 0.94)}],
		[1.15, "", {"hips": Vector3(0.0, -0.47, 0.25), "chest": Vector3(28, 0, 0), "head": Vector3(-30, 0, 0), "hr": Vector3(0.04, 1.08, 1.16)}],
		[1.34, "", {"hips": Vector3(0.0, -0.58, 0.24), "lean": Vector3(24, 0, 0), "chest": Vector3(38, 0, 0), "head": Vector3(-14, 0, 0), "hr": Vector3(0.04, 1.02, 1.14), "sword": Vector3(0.0, -0.33, 0.94)}],
		[1.60, "", {"hips": Vector3(0.0, -0.50, 0.06), "lean": Vector3(18, 0, 0), "chest": Vector3(24, 4, -8), "head": Vector3(-6, 0, 4), "hr": Vector3(0.10, 1.12, 1.04), "sword": Vector3(0.03, -0.32, 0.95)}],
		[1.84, "", {"hips": Vector3(0.0, -0.26, -0.06), "lean": Vector3(2, 0, -6), "chest": Vector3(4, 4, -20), "head": Vector3(8, 0, 14), "hr": Vector3(0.44, 1.66, 0.84), "sword": Vector3(0.30, -0.08, 0.95), "two": 1.0, "hl": Vector3(-0.42, 1.52, 0.70), "dig": 0.0}],
		[2.12, "", {"hips": Vector3(0.04, -0.14, 0.0), "chest": Vector3(6, 4, -22), "head": Vector3(8, 0, 16), "hr": Vector3(0.96, 1.62, 0.36), "sword": Vector3(0.96, -0.10, 0.20), "two": 0.0, "hl": Vector3(-0.62, 1.38, 0.34)}],
		[2.48, "", REST]]},
	# The lunge: the point comes round to you first and waits; then he is there.
	"thrust": {"end": 1.96, "hit": [0.74, 0.90], "lock": 0.68, "go": [0.68, 0.88, 3.4], "feet": [[1, 0.60, 0.83], [0, 0.66, 0.93]], "warn": 0.44, "rest": 0.98, "damage": 390.0, "kind": "light", "keys": [
		[0.20, "", {"hips": Vector3(-0.05, -0.20, 0.0), "lean": Vector3(6, 0, -8), "chest": Vector3(8, 0, -14), "head": Vector3(6, 0, 18), "hr": Vector3(1.10, 1.70, 0.10), "sword": Vector3(0.98, 0.10, 0.06), "hl": Vector3(-0.40, 1.50, 0.70), "edge": 90.0}],
		[0.42, "", {"hips": Vector3(0.03, -0.34, -0.24), "lean": Vector3(4, 4, -28), "chest": Vector3(6, 4, -42), "head": Vector3(4, 0, 62), "hr": Vector3(0.76, 1.82, -0.62), "sword": Vector3(-0.04, -0.02, 1.0), "hl": Vector3(-0.24, 1.74, 1.06), "fr": Vector3(0.30, 0, -0.74), "fl": Vector3(-0.24, 0, 0.42)}],
		[0.68, "", {"hips": Vector3(0.04, -0.46, -0.34), "lean": Vector3(6, 6, -32), "chest": Vector3(8, 6, -50), "head": Vector3(2, 0, 74), "hr": Vector3(0.78, 1.78, -0.80), "sword": Vector3(-0.08, -0.04, 1.0), "hl": Vector3(-0.20, 1.72, 1.08), "fl": Vector3(-0.28, 0, 0.90)}],
		[0.79, "", {"hips": Vector3(0.0, -0.46, 0.34), "lean": Vector3(26, 0, 6), "chest": Vector3(14, 0, 24), "head": Vector3(-14, 0, -20), "hr": Vector3(0.24, 1.52, 1.26), "sword": Vector3(-0.02, -0.06, 1.0), "hl": Vector3(-0.90, 1.66, -0.40), "fr": Vector3(0.26, 0, -0.70)}],
		[0.90, "", {"hips": Vector3(0.0, -0.54, 0.44), "lean": Vector3(30, 0, 12), "chest": Vector3(16, 0, 34), "head": Vector3(-16, 0, -32), "hr": Vector3(0.10, 1.40, 1.44), "sword": Vector3(-0.03, -0.08, 1.0), "hl": Vector3(-0.98, 1.60, -0.60)}],
		[1.10, "", {"hips": Vector3(0.0, -0.57, 0.40), "lean": Vector3(28, 0, 10), "chest": Vector3(18, 0, 30), "head": Vector3(-12, 0, -28), "hr": Vector3(0.14, 1.38, 1.38), "sword": Vector3(0.0, -0.12, 0.99), "hl": Vector3(-0.96, 1.48, -0.52)}],
		[1.40, "", {"hips": Vector3(0.0, -0.32, 0.04), "lean": Vector3(8, 0, 0), "chest": Vector3(12, 2, -4), "head": Vector3(4, 0, 4), "hr": Vector3(0.66, 1.40, 0.92), "sword": Vector3(0.44, -0.16, 0.88), "hl": Vector3(-0.72, 1.34, 0.10), "fr": Vector3(0.28, 0, -0.30), "fl": Vector3(-0.28, 0, 0.30)}],
		[1.66, "", {"hr": Vector3(0.98, 1.46, 0.36), "sword": Vector3(0.95, -0.26, -0.16)}],
		[1.96, "", REST]]},
	# The back of his left hand, for somebody too close for the sword.
	"swat": {"end": 1.10, "hit": [0.36, 0.50], "hand": true, "lock": 0.30, "go": [0.26, 0.44, 0.5], "warn": 0.14, "rest": 0.6, "damage": 140.0, "kind": "light", "push": 17.0, "keys": [
		[0.22, "", {"hips": Vector3(0.06, -0.26, -0.04), "lean": Vector3(8, 2, -14), "chest": Vector3(16, 6, -38), "head": Vector3(8, 0, 44), "hl": Vector3(0.44, 1.70, 0.68), "hr": Vector3(0.84, 1.40, -0.16)}],
		[0.33, "", {"hips": Vector3(0.07, -0.30, -0.04), "chest": Vector3(18, 6, -42), "hl": Vector3(0.50, 1.66, 0.62)}],
		[0.43, "", {"hips": Vector3(-0.02, -0.30, 0.12), "lean": Vector3(12, 0, 4), "chest": Vector3(18, -4, 8), "head": Vector3(8, 0, 4), "hl": Vector3(-0.44, 1.34, 1.18)}],
		[0.52, "", {"chest": Vector3(14, -8, 34), "head": Vector3(8, 0, -22), "hl": Vector3(-1.18, 1.42, 0.62)}],
		[0.66, "", {"hips": Vector3(-0.08, -0.24, 0.08), "lean": Vector3(8, -2, 10), "chest": Vector3(10, -8, 44), "head": Vector3(8, 0, -36), "hl": Vector3(-1.34, 1.72, 0.04), "hr": Vector3(0.66, 1.42, 0.40)}],
		[1.10, "", REST]]},
	# You cling to him or stand behind him: a whole turn with the sword held out, rising.
	"whirl": {"end": 2.12, "hit": [0.66, 1.16], "lock": 0.50, "spin": [0.56, 1.22, 6.9], "feet": [[1, 0.58, 0.80], [0, 0.80, 1.02], [1, 1.02, 1.22]], "warn": 0.36, "rest": 1.25, "damage": 260.0, "kind": "light", "push": 15.0, "keys": [
		[0.16, "", {"hips": Vector3(-0.04, -0.28, 0.02), "chest": Vector3(14, -2, 10), "hr": Vector3(0.90, 1.38, 0.0), "sword": Vector3(0.50, -0.34, -0.79)}],
		[0.42, "", {"hips": Vector3(0.05, -0.50, -0.05), "lean": Vector3(8, 4, -26), "chest": Vector3(16, 8, -42), "head": Vector3(8, 0, 44), "hr": Vector3(1.10, 1.30, -0.44), "sword": Vector3(0.80, -0.20, -0.56), "edge": 90.0, "hl": Vector3(-0.26, 1.66, 0.80), "fr": Vector3(0.48, 0, -0.30), "fl": Vector3(-0.44, 0, 0.34)}],
		[0.58, "", {"hips": Vector3(0.05, -0.54, -0.05), "chest": Vector3(16, 8, -48), "head": Vector3(8, 0, 56), "hr": Vector3(1.10, 1.28, -0.52), "sword": Vector3(0.76, -0.20, -0.62)}],
		[0.74, "", {"hips": Vector3(0.0, -0.40, 0.0), "lean": Vector3(4, -4, 0), "chest": Vector3(10, -4, -14), "head": Vector3(6, 0, 24), "hr": Vector3(1.20, 1.44, 0.10), "sword": Vector3(1.0, -0.02, 0.02), "hl": Vector3(-1.10, 1.64, -0.06)}],
		[1.12, "", {"hips": Vector3(0.0, -0.18, 0.0), "lean": Vector3(0, -6, 0), "chest": Vector3(2, -8, 2), "head": Vector3(8, 0, 10), "hr": Vector3(1.16, 1.96, 0.32), "sword": Vector3(0.96, 0.18, 0.22), "hl": Vector3(-1.14, 1.76, -0.20)}],
		[1.32, "", {"hips": Vector3(-0.08, -0.26, 0.06), "lean": Vector3(8, -4, 10), "chest": Vector3(10, -6, 34), "head": Vector3(8, 0, -28), "hr": Vector3(0.40, 1.74, 1.10), "sword": Vector3(-0.12, 0.10, 0.99), "hl": Vector3(-1.04, 1.40, -0.40), "fr": Vector3(0.32, 0, -0.24), "fl": Vector3(-0.32, 0, 0.26)}],
		[1.52, "", {"hips": Vector3(-0.06, -0.34, 0.06), "chest": Vector3(16, -4, 28), "head": Vector3(6, 0, -22), "hr": Vector3(0.36, 1.46, 1.06), "sword": Vector3(-0.10, -0.26, 0.96)}],
		[1.84, "", {"hips": Vector3(0.0, -0.18, 0.0), "lean": Vector3(6, 0, 0), "chest": Vector3(10, 2, -8), "head": Vector3(8, 0, 8), "hr": Vector3(0.98, 1.46, 0.46), "sword": Vector3(0.94, -0.28, 0.18), "hl": Vector3(-0.72, 1.34, 0.12)}],
		[2.12, "", REST]]},
	# He picks one of your bodies up and throws it at you.
	"hurl": {"end": 2.00, "lock": 1.12, "warn": 0.80, "rest": 1.3, "damage": 140.0, "kind": "light", "grab": 0.46, "release": 1.18, "feet": [[1, 1.00, 1.18]], "keys": [
		[0.20, "", {"hips": Vector3(-0.04, -0.30, 0.02), "lean": Vector3(14, -4, 4), "chest": Vector3(22, -4, 8), "hl": Vector3(-0.78, 1.00, 0.62), "hr": Vector3(0.84, 1.36, -0.06)}],
		[0.44, "", {"hips": Vector3(-0.10, -0.68, 0.10), "lean": Vector3(30, -8, 10), "chest": Vector3(32, -8, 16), "head": Vector3(-14, 0, 0), "hl": Vector3(-0.56, 0.37, 0.88), "fr": Vector3(0.40, 0, -0.30), "fl": Vector3(-0.42, 0, 0.34)}],
		[0.54, "", {"hips": Vector3(-0.10, -0.66, 0.08), "chest": Vector3(31, -8, 16), "hl": Vector3(-0.58, 0.40, 0.86)}],
		[0.76, "", {"hips": Vector3(-0.06, -0.34, -0.06), "lean": Vector3(8, -4, 14), "chest": Vector3(4, 0, 32), "head": Vector3(2, 0, -30), "hl": Vector3(-1.22, 1.54, 0.30)}],
		[0.96, "", {"hips": Vector3(-0.06, -0.14, -0.20), "lean": Vector3(-6, 0, 18), "chest": Vector3(-14, 6, 44), "head": Vector3(12, 0, -52), "hl": Vector3(-1.04, 2.66, -0.40), "hr": Vector3(0.90, 1.50, 0.50), "fl": Vector3(-0.34, 0, 0.66)}],
		[1.09, "", {"hips": Vector3(-0.06, -0.18, -0.24), "chest": Vector3(-18, 6, 50), "head": Vector3(12, 0, -58), "hl": Vector3(-1.00, 2.72, -0.56)}],
		[1.19, "", {"hips": Vector3(0.0, -0.36, 0.22), "lean": Vector3(16, 0, -8), "chest": Vector3(18, 0, -10), "head": Vector3(-4, 0, 16), "hl": Vector3(-0.34, 2.40, 1.16)}],
		[1.30, "", {"hips": Vector3(0.04, -0.42, 0.26), "chest": Vector3(32, 0, -34), "head": Vector3(-8, 0, 40), "hl": Vector3(0.20, 1.28, 1.20), "hr": Vector3(0.92, 1.38, -0.40)}],
		[1.48, "", {"chest": Vector3(34, 0, -40), "hl": Vector3(0.26, 1.04, 0.92), "hr": Vector3(0.92, 1.40, -0.30)}],
		[2.00, "", REST]]},
	# You play dead and he falls for the wrong body: up by the collar, a shake, the bell held close to listen, another shake, away with it.
	"inspect": {"end": 4.4, "rest": 9.0, "grab": 0.46, "release": 3.92, "keys": [
		[0.20, "", {"hips": Vector3(-0.04, -0.30, 0.02), "lean": Vector3(14, -4, 4), "chest": Vector3(22, -4, 8), "hl": Vector3(-0.78, 1.04, 0.62)}],
		[0.44, "", {"hips": Vector3(-0.10, -0.68, 0.10), "lean": Vector3(30, -8, 10), "chest": Vector3(32, -8, 16), "head": Vector3(-14, 0, 0), "hl": Vector3(-0.56, 0.42, 0.88), "fr": Vector3(0.40, 0, -0.30), "fl": Vector3(-0.42, 0, 0.34)}],
		[0.58, "", {"hips": Vector3(-0.10, -0.66, 0.08), "chest": Vector3(32, -8, 16), "hl": Vector3(-0.56, 0.44, 0.86)}],
		[1.10, "", {"hips": Vector3(0, -0.10, -0.04), "lean": Vector3(2, 0, 0), "chest": Vector3(2, 0, 12), "head": Vector3(16, 0, 8), "hl": Vector3(-0.32, 2.10, 1.02)}],
		[1.28, "", {"hips": Vector3(0, -0.14, 0), "chest": Vector3(6, 0, 10), "head": Vector3(14, 10, 10), "hl": Vector3(-0.30, 2.04, 1.04)}],
		[1.50, "", {"head": Vector3(14, 28, 10), "hl": Vector3(-0.30, 2.05, 1.03)}],
		[1.63, "", {"chest": Vector3(6, 2, 14), "hl": Vector3(-0.62, 2.00, 0.94)}], [1.77, "", {"chest": Vector3(6, -2, 6), "hl": Vector3(-0.06, 2.06, 1.00)}], [1.91, "", {"chest": Vector3(6, 2, 14), "hl": Vector3(-0.60, 2.00, 0.94)}], [2.08, "", {"chest": Vector3(6, 0, 10), "head": Vector3(14, 20, 10), "hl": Vector3(-0.30, 2.05, 1.02)}],
		[2.44, "", {"head": Vector3(34, -22, 6), "chest": Vector3(18, 0, 8), "hl": Vector3(-0.24, 1.86, 0.92)}],
		[3.02, "", {"head": Vector3(37, -27, 6), "chest": Vector3(20, 0, 8), "hl": Vector3(-0.24, 1.85, 0.91)}],
		[3.20, "", {"hl": Vector3(-0.60, 1.98, 0.94), "chest": Vector3(8, 2, 14), "head": Vector3(14, 0, 8)}], [3.34, "", {"hl": Vector3(-0.04, 2.02, 1.00), "chest": Vector3(8, -2, 6)}],
		[3.54, "", {"hl": Vector3(-0.28, 2.0, 1.0), "chest": Vector3(6, 0, 0), "head": Vector3(10, 30, 8)}],
		[3.78, "", {"hips": Vector3(0.05, -0.20, 0.0), "hl": Vector3(0.02, 1.84, 1.02), "chest": Vector3(10, 0, -26), "head": Vector3(10, 10, 20)}],
		[3.95, "", {"hips": Vector3(-0.05, -0.20, 0.0), "hl": Vector3(-1.02, 1.84, 0.78), "chest": Vector3(6, 0, 22), "head": Vector3(8, 0, -30)}],
		[4.08, "", {"hl": Vector3(-1.34, 1.78, 0.06), "chest": Vector3(6, 0, 34), "head": Vector3(8, 0, -44)}],
		[4.40, "", REST]]},
	# The parry runs from the sword into him: blade first, then the arm, the chest, the bell; he has to step back.
	"parried": {"end": 1.35, "rest": 0.0, "lead": -1.0, "go": [0.03, 0.34, -0.4], "feet": [[0, 0.04, 0.26], [1, 0.26, 0.46]], "keys": [
		[0.11, "", {"hips": Vector3(0.02, -0.08, -0.22), "lean": Vector3(-10, 5, -12), "chest": Vector3(-20, 8, -28), "head": Vector3(-6, 6, 8), "hr": Vector3(1.10, 2.44, -0.26), "sword": Vector3(0.62, 0.66, -0.42), "hl": Vector3(-1.02, 1.70, 0.44), "two": 0.0, "fr": Vector3(0.40, 0, -0.62), "fl": Vector3(-0.34, 0, 0.10)}],
		[0.26, "", {"hips": Vector3(0.06, -0.16, -0.30), "lean": Vector3(-14, 7, -18), "chest": Vector3(-26, 12, -38), "head": Vector3(-26, 12, 0), "hr": Vector3(1.12, 2.34, -0.52), "sword": Vector3(0.52, 0.44, -0.73), "hl": Vector3(-1.14, 1.86, 0.30)}],
		[0.62, "", {"hips": Vector3(0.04, -0.34, -0.20), "lean": Vector3(4, 6, -14), "chest": Vector3(6, 10, -24), "head": Vector3(22, -8, 10), "hr": Vector3(1.06, 1.66, -0.40), "sword": Vector3(0.52, -0.22, -0.82), "hl": Vector3(-0.88, 1.36, 0.36)}],
		[0.92, "", {"hips": Vector3(0.03, -0.28, -0.12), "chest": Vector3(10, 6, -16), "head": Vector3(10, 6, 10), "hr": Vector3(0.92, 1.46, -0.16)}],
		[1.35, "", REST]]},
	# His balance is gone: one knee, and he hangs on his own sword.
	"kneel": {"end": 2.70, "rest": 0.0, "lead": -1.0, "feet": [[0, 0.16, 0.46]], "keys": [
		[0.18, "", {"hips": Vector3(0.0, -0.24, -0.20), "lean": Vector3(-10, 0, 0), "chest": Vector3(-20, 0, 0), "head": Vector3(-24, 10, 0), "hr": Vector3(0.94, 1.96, 0.16), "sword": Vector3(0.66, 0.10, 0.74), "two": 0.0, "hl": Vector3(-0.96, 1.80, 0.30)}],
		[0.46, "", {"hips": Vector3(0.0, -0.80, 0.0), "lean": Vector3(14, 0, 0), "chest": Vector3(24, 0, 6), "head": Vector3(24, -8, 0), "hr": Vector3(0.52, 1.88, 0.82), "sword": Vector3(0.16, -0.58, 0.80), "hl": Vector3(-0.60, 0.80, 0.54), "dig": 0.12, "fr": Vector3(0.30, 0, -0.66), "fl": Vector3(-0.34, 0, 0.44)}],
		[0.62, "", {"hips": Vector3(0.0, -0.90, 0.03), "lean": Vector3(18, 0, 0), "chest": Vector3(33, 0, 8), "head": Vector3(38, -10, 0), "hr": Vector3(0.50, 1.84, 0.80), "hl": Vector3(-0.50, 0.58, 0.54)}],
		[0.86, "", {"hips": Vector3(0.0, -0.86, 0.02), "chest": Vector3(29, 0, 7), "head": Vector3(31, -6, 0)}],
		[1.50, "", {"hips": Vector3(0.0, -0.89, 0.03), "chest": Vector3(33, 0, 6), "head": Vector3(36, 0, 0), "hl": Vector3(-0.50, 0.58, 0.54)}],
		[2.00, "", {"hips": Vector3(0.0, -0.86, 0.02), "lean": Vector3(16, 0, 0), "chest": Vector3(28, 0, 4), "head": Vector3(12, 4, 0), "hr": Vector3(0.50, 1.86, 0.80), "sword": Vector3(0.16, -0.58, 0.80)}],
		[2.32, "", {"hips": Vector3(0.0, -0.36, -0.02), "lean": Vector3(6, 0, 0), "chest": Vector3(12, 0, -10), "head": Vector3(8, 0, 6), "hr": Vector3(0.90, 1.72, 0.56), "sword": Vector3(0.88, -0.24, 0.40), "dig": 0.0, "fr": Vector3(0.28, 0, -0.20), "fl": Vector3(-0.28, 0, 0.24)}],
		[2.70, "", REST]]},
	# The killing: a short thrust from close by, then the blade goes up with you on it.
	"run_through": {"end": 99.0, "feet": [[1, 0.28, 0.47], [0, 0.84, 1.18]], "keys": [
		[0.14, "", {"hr": Vector3(1.02, 1.56, -0.10), "sword": Vector3(0.94, 0.02, 0.10)}],
		[0.36, "", {"hips": Vector3(0, -0.36, -0.20), "lean": Vector3(4, 0, -22), "chest": Vector3(8, 0, -36), "head": Vector3(6, 0, 52), "hr": Vector3(0.76, 1.46, -0.56), "sword": Vector3(-0.06, 0.0, 1.0), "hl": Vector3(-0.50, 1.62, 0.90), "edge": 90.0, "two": 0.0, "dig": 0.0, "fr": Vector3(0.30, 0, -0.62), "fl": Vector3(-0.26, 0, 0.70)}],
		[0.47, "", {"hips": Vector3(0, -0.44, 0.30), "lean": Vector3(22, 0, 10), "chest": Vector3(14, 0, 26), "head": Vector3(-6, 0, -26), "hr": Vector3(0.20, 1.27, 1.22), "sword": Vector3(-0.04, 0.02, 1.0), "hl": Vector3(-0.96, 1.50, -0.36)}],
		[0.56, "", {"hips": Vector3(0, -0.48, 0.34), "chest": Vector3(15, 0, 30), "hr": Vector3(0.16, 1.24, 1.30)}],
		[0.76, "", {"hips": Vector3(0, -0.50, 0.28), "lean": Vector3(20, 0, 6), "chest": Vector3(18, 0, 22), "head": Vector3(-4, 0, -20), "hr": Vector3(0.20, 1.20, 1.24), "sword": Vector3(-0.04, 0.04, 1.0), "hl": Vector3(-0.90, 1.40, -0.16)}],
		[1.36, "", {"hips": Vector3(0, -0.08, -0.04), "lean": Vector3(-5, 0, -4), "chest": Vector3(-10, 0, -8), "head": Vector3(-4, 0, 6), "hr": Vector3(0.36, 2.02, 0.90), "sword": Vector3(-0.02, 0.62, 0.78), "hl": Vector3(-0.74, 1.32, 0.22), "fr": Vector3(0.36, 0, -0.30), "fl": Vector3(-0.32, 0, 0.34)}],
		[1.72, "", {"hips": Vector3(0, -0.14, 0.0), "lean": Vector3(-2, 0, -4), "chest": Vector3(-5, 0, -8), "head": Vector3(-14, 4, 4), "hr": Vector3(0.36, 1.95, 0.92), "sword": Vector3(-0.02, 0.58, 0.81)}],
		[2.72, "", {"hips": Vector3(0, -0.08, 0.0), "hr": Vector3(0.38, 2.06, 0.88), "sword": Vector3(-0.02, 0.66, 0.75), "head": Vector3(-20, 8, 0), "chest": Vector3(-10, 0, -10)}]]},
	# You are awake again: he holds you out beside him and turns the bell towards you.
	"show": {"end": 99.0, "cut": true, "keys": [
		[0.01, "", {"hips": Vector3(0, -0.06, 0), "lean": Vector3(0, 0, 0), "chest": Vector3(2, 4, -18), "head": Vector3(4, 0, -34), "hr": Vector3(1.02, 2.02, 0.46), "sword": Vector3(0.44, 0.70, 0.56), "edge": 90.0, "hl": Vector3(-0.70, 1.28, 0.16), "two": 0.0, "dig": 0.0, "fr": Vector3(0.36, 0, -0.10), "fl": Vector3(-0.34, 0, 0.16)}],
		[1.05, "", {"hips": Vector3(0.02, -0.08, 0), "hr": Vector3(1.02, 2.00, 0.46), "sword": Vector3(0.44, 0.69, 0.57), "head": Vector3(5, 0, -34), "chest": Vector3(3, 4, -18)}],
		[1.85, "", {"head": Vector3(12, 14, 18), "chest": Vector3(6, 2, -12)}],
		[4.0, "", {"hr": Vector3(1.02, 1.98, 0.46), "head": Vector3(14, 16, 18)}]]},
	"fling": {"end": 1.40, "release": 0.50, "feet": [[1, 0.30, 0.52]], "keys": [
		[0.32, "", {"hips": Vector3(0.10, -0.26, -0.12), "lean": Vector3(0, 6, -24), "chest": Vector3(-6, 8, -44), "head": Vector3(8, 0, 50), "hr": Vector3(1.10, 2.16, -0.40), "sword": Vector3(0.70, 0.60, -0.38), "hl": Vector3(-0.40, 1.56, 0.70), "fr": Vector3(0.44, 0, -0.40), "fl": Vector3(-0.34, 0, 0.44)}],
		[0.50, "", {"hips": Vector3(0, -0.36, 0.14), "lean": Vector3(12, 0, 8), "chest": Vector3(14, 0, 16), "head": Vector3(6, 0, -10), "hr": Vector3(0.36, 1.72, 1.14), "sword": Vector3(0.16, 0.24, 0.96), "hl": Vector3(-0.86, 1.50, 0.0)}],
		[0.62, "", {"chest": Vector3(20, -4, 42), "head": Vector3(6, 0, -32), "hr": Vector3(-0.46, 1.32, 0.98), "sword": Vector3(-0.88, -0.10, 0.46)}],
		[0.78, "", {"hips": Vector3(-0.08, -0.34, 0.12), "chest": Vector3(18, -4, 48), "head": Vector3(6, 0, -38), "hr": Vector3(-0.60, 1.30, 0.80), "sword": Vector3(-0.95, -0.14, 0.26)}],
		[1.08, "", {"hips": Vector3(0.0, -0.18, 0.02), "lean": Vector3(6, 0, 0), "chest": Vector3(10, 0, 4), "hr": Vector3(0.40, 1.52, 1.02), "sword": Vector3(0.20, -0.10, 0.97), "hl": Vector3(-0.70, 1.32, 0.16)}],
		[1.26, "", {"hr": Vector3(0.94, 1.50, 0.48), "sword": Vector3(0.92, -0.26, 0.28)}],
		[1.40, "", REST]]},
	# His end: on his knees, both hands let go, the bell sinks.
	"fall": {"end": 99.0, "lead": -1.0, "feet": [[0, 0.30, 0.66], [1, 0.62, 0.98]], "keys": [
		[0.20, "", {"hips": Vector3(0, -0.22, -0.22), "lean": Vector3(-12, 0, 0), "chest": Vector3(-24, 0, 0), "head": Vector3(-34, 8, 0), "hr": Vector3(1.02, 1.96, 0.24), "sword": Vector3(0.70, 0.12, 0.70), "hl": Vector3(-1.02, 1.90, 0.22), "two": 0.0, "dig": 0.0, "fr": Vector3(0.30, 0, -0.52), "fl": Vector3(-0.30, 0, 0.06)}],
		[0.62, "", {"hips": Vector3(0, -0.44, -0.16), "lean": Vector3(-4, 0, 0), "chest": Vector3(-8, 4, 0), "head": Vector3(-12, 12, 0), "hr": Vector3(1.0, 1.36, 0.42), "sword": Vector3(0.54, -0.20, 0.82), "hl": Vector3(-0.98, 1.40, 0.36), "fr": Vector3(0.28, 0, -0.66), "fl": Vector3(-0.28, 0, -0.62)}],
		[1.02, "", {"hips": Vector3(0, -1.00, 0.0), "lean": Vector3(6, 0, 0), "chest": Vector3(12, 0, 0), "head": Vector3(22, 0, 0), "hr": Vector3(0.80, 0.60, 0.34), "hl": Vector3(-0.80, 0.60, 0.34), "sword": Vector3(0.34, -0.16, 0.93)}],
		[1.22, "", {"hips": Vector3(0, -0.94, -0.01), "chest": Vector3(4, 0, 0), "head": Vector3(8, 0, 0)}],
		[1.60, "", {"hips": Vector3(0, -0.99, 0.0), "lean": Vector3(5, 0, 0), "chest": Vector3(8, 0, 0), "head": Vector3(12, 0, 0), "hr": Vector3(0.80, 0.58, 0.34), "hl": Vector3(-0.80, 0.58, 0.34)}],
		[2.40, "", {"chest": Vector3(20, 0, 0), "head": Vector3(38, 0, 0)}],
		[3.30, "", {"hips": Vector3(0, -1.24, 0.09), "lean": Vector3(32, 0, 0), "chest": Vector3(39, 0, 0), "head": Vector3(30, 0, 0), "hr": Vector3(0.72, 0.28, 0.60), "hl": Vector3(-0.70, 0.28, 0.60)}],
		[3.60, "", {"hips": Vector3(0, -1.27, 0.10), "lean": Vector3(35, 0, 0), "chest": Vector3(41, 0, 0), "head": Vector3(33, 0, 0)}]]},
}

# A body does not move all at once: how many seconds a part is ahead of the hands (the sword is behind them).
const LEAD: Dictionary = {"hips": 0.05, "lean": 0.045, "chest": 0.025, "head": -0.02, "hl": -0.02, "sword": -0.012}
const STAYS: Array[String] = ["edge", "two", "dig", "fr", "fl"] # not named in a drawing = as it was
const CENTRE := Vector3(0.0, 2.3, 0.0) # hands swing round his shoulders, not through his chest
const OVER: Dictionary = {"hr": Vector3(0.16, 2.52, 0.80), "sword": Vector3(-0.20, 0.97, 0.10)} # from his left side the blade goes back over the bell, never through him

# The move as lines: part -> [seconds, values, speeds at them]. It starts with the pose and the speed he has now, so nothing jerks when a move breaks into another.
static func rows(name: String, from: Dictionary, moving: Dictionary, home: Dictionary, base: Dictionary) -> Dictionary:
	var move: Dictionary = MOVES[name]
	var keys: Array = move["keys"]
	var ahead: float = float(move.get("lead", 1.0))
	var out: Dictionary = {}
	for part: String in base:
		var secs: Array = [0.0]
		var is_at: Array = [from.get(part, base[part])]
		var ways: Array = [""]
		if bool(move.get("cut", false)):
			is_at[0] = (keys[0][2] as Dictionary).get(part, base[part])
		elif OVER.has(part) and (from.get("hr", base["hr"]) as Vector3).x < -0.05 and float(keys[0][0]) < 0.3 and name != "parried" and name != "kneel":
			secs.append(float(keys[0][0]))
			is_at.append(OVER[part])
			ways.append("")
		for k: Array in keys:
			var drawn: Dictionary = home if (k[2] as Dictionary).is_empty() else k[2]
			if not drawn.has(part) and not (part in STAYS):
				continue
			var t: float = maxf(float(k[0]) - float(LEAD.get(part, 0.0)) * ahead, float(secs[-1]) + 0.03)
			if secs.size() == 2 and is_same(is_at[1], OVER.get(part)) and float(k[0]) <= float(keys[0][0]): # the way over the bell takes the place of the first drawing
				continue
			secs.append(t)
			is_at.append(drawn.get(part, is_at[-1]))
			ways.append(k[1])
		out[part] = _line(part, secs, is_at, ways, moving.get(part))
	return out

# One part as a line: {at seconds, v values, into and out: the speed before and after each drawing}. A `ball` turns: v are directions; hands have `far` as well.
static func _line(part: String, secs: Array, is_at: Array, ways: Array, start: Variant) -> Dictionary:
	if part == "hr" or part == "hl": # in which direction from the shoulders, and how far
		var far: Array = is_at.map(func(p: Vector3) -> float: return (p - CENTRE).length())
		var way: Array = is_at.map(func(p: Vector3) -> Vector3: return (p - CENTRE).normalized())
		var turn_v := Vector3.ZERO
		var out_v: float = 0.0
		if start != null:
			out_v = (start as Vector3).dot(way[0])
			turn_v = ((start as Vector3) - (way[0] as Vector3) * out_v) / float(far[0])
		var line: Dictionary = _with_speeds(secs, way, ways, turn_v, true)
		line["far"] = _with_speeds(secs, far, ways, out_v, false)
		return line
	if part == "sword":
		return _with_speeds(secs, is_at.map(func(p: Vector3) -> Vector3: return p.normalized()), ways, start if start != null else Vector3.ZERO, true)
	return _with_speeds(secs, is_at, ways, start if start != null else is_at[0] * 0.0, false)

static func _with_speeds(secs: Array, v: Array, ways: Array, start: Variant, ball: bool) -> Dictionary:
	var into: Array = [start]
	for i in range(1, v.size()):
		if ball:
			into.append(_turning(secs, v, ways, i))
		elif v[i] is Vector3:
			var m := Vector3.ZERO
			for c in range(3):
				m[c] = _slope(secs, v[i - 1][c], v[i][c], v[mini(i + 1, v.size() - 1)][c], ways, i)
			into.append(m)
		else:
			into.append(_slope(secs, v[i - 1], v[i], v[mini(i + 1, v.size() - 1)], ways, i))
	var out: Array = into.duplicate()
	for i in range(1, v.size()):
		if ways[i] == "stop":
			out[i] = into[i] * 0.0
	return {"at": secs, "v": v, "into": into, "out": out, "ball": ball}

# The speed at a drawing: none where the part turns back or rests, else between the speeds before and after it, so it never shoots past a drawing.
static func _slope(secs: Array, was: float, now: float, then: float, ways: Array, i: int) -> float:
	var h0: float = float(secs[i]) - float(secs[i - 1])
	var d0: float = (now - was) / h0
	if ways[i] == "stop":
		return d0 * 1.6
	if i == secs.size() - 1:
		return 0.0
	var h1: float = float(secs[i + 1]) - float(secs[i])
	var d1: float = (then - now) / h1
	return 0.0 if d0 * d1 <= 0.0 else _mean(d0, d1, h0, h1)

static func _mean(d0: float, d1: float, h0: float, h1: float) -> float:
	return 3.0 * (h0 + h1) / ((2.0 * h1 + h0) / d0 + (h1 + 2.0 * h0) / d1)

static func _turning(secs: Array, u: Array, ways: Array, i: int) -> Vector3: # the same for a direction
	var h0: float = float(secs[i]) - float(secs[i - 1])
	var a: Vector3 = way_to(u[i], u[i - 1]) / -h0
	if ways[i] == "stop":
		return a * 1.6
	if i == secs.size() - 1:
		return Vector3.ZERO
	var h1: float = float(secs[i + 1]) - float(secs[i])
	var b: Vector3 = way_to(u[i], u[i + 1]) / h1
	var along: float = a.dot(b)
	if along <= 0.0 or a.length() < 0.001 or b.length() < 0.001:
		return Vector3.ZERO
	return (a.normalized() + b.normalized()).normalized() * _mean(a.length(), b.length(), h0, h1) * along / (a.length() * b.length())

static func way_to(u: Vector3, v: Vector3) -> Vector3: # from one direction to another, as long as the angle between them
	var side: Vector3 = v - u * u.dot(v)
	return side.normalized() * u.angle_to(v) if side.length_squared() > 1.0e-10 else Vector3.ZERO

static func _off(u: Vector3, by: Vector3) -> Vector3:
	var a: float = by.length()
	return (u * cos(a) + by * (sin(a) / a)).normalized() if a > 1.0e-5 else u

static func _arc(p: Vector3, q: Vector3, x: float) -> Vector3:
	return _off(p, way_to(p, q) * x)

static func at(table: Dictionary, t: float) -> Dictionary:
	var out: Dictionary = {}
	for part: String in table:
		var line: Dictionary = table[part]
		out[part] = _on(line, t)
		if line.has("far"):
			out[part] = CENTRE + (out[part] as Vector3) * float(_on(line["far"], t))
	return out

static func _on(line: Dictionary, t: float) -> Variant:
	var at_s: Array = line["at"]
	var v: Array = line["v"]
	if t >= float(at_s[-1]):
		return v[-1]
	var i: int = 0
	while t >= float(at_s[i + 1]):
		i += 1
	var h: float = float(at_s[i + 1]) - float(at_s[i])
	var x: float = clampf((t - float(at_s[i])) / h, 0.0, 1.0)
	var m: Variant = line["out"][i]
	var n: Variant = line["into"][i + 1]
	if line["ball"]:
		var b: Vector3 = _off(v[i], (m as Vector3) * h / 3.0)
		var c: Vector3 = _off(v[i + 1], (n as Vector3) * h / -3.0)
		var bc: Vector3 = _arc(b, c, x)
		return _arc(_arc(_arc(v[i], b, x), bc, x), _arc(bc, _arc(c, v[i + 1], x), x), x)
	var x2: float = x * x
	var x3: float = x2 * x
	return v[i] * (2.0 * x3 - 3.0 * x2 + 1.0) + m * ((x3 - 2.0 * x2 + x) * h) + v[i + 1] * (3.0 * x2 - 2.0 * x3) + n * ((x3 - x2) * h)

# Between two poses close to each other (the picture between two ticks).
static func between(a: Dictionary, b: Dictionary, base: Dictionary, x: float) -> Dictionary:
	if x <= 0.0:
		return a
	var out: Dictionary = {}
	for part: String in base:
		var p: Variant = a.get(part, base[part])
		var q: Variant = b.get(part, base[part])
		out[part] = _arc((p as Vector3).normalized(), (q as Vector3).normalized(), x) if part == "sword" else lerp(p, q, x)
	return out

# How fast each part moved from one pose to the next; no faster than a body can carry on.
static func speeds(was: Dictionary, now: Dictionary, base: Dictionary, delta: float) -> Dictionary:
	var out: Dictionary = {}
	for part: String in base:
		var p: Variant = was.get(part, base[part])
		var q: Variant = now.get(part, base[part])
		if part in STAYS:
			out[part] = q * 0.0
		elif part == "sword":
			var u: Vector3 = (q as Vector3).normalized()
			out[part] = (way_to(u, (p as Vector3).normalized()) / -delta).limit_length(16.0)
		else:
			out[part] = ((q - p) / delta).limit_length(9.0 if part in ["hr", "hl", "hips"] else 420.0)
	return out

# Drawn towards a pose as if by a spring that does not swing past; it keeps the speed he has. Returns the new pose, `moving` is changed.
static func pulled(now: Dictionary, moving: Dictionary, goal: Dictionary, base: Dictionary, stiff: float, delta: float) -> Dictionary:
	var out: Dictionary = {}
	for part: String in base:
		var p: Variant = now.get(part, base[part])
		var q: Variant = goal.get(part, base[part])
		if part in ["fr", "fl"]:
			out[part] = q
			moving[part] = Vector3.ZERO
			continue
		var v: Variant = moving.get(part, p * 0.0)
		var off: Variant = -way_to((p as Vector3).normalized(), (q as Vector3).normalized()) if part == "sword" else p - q
		var j: Variant = (v + off * stiff) * delta # critically damped, exact for any step
		var keep: float = exp(-stiff * delta)
		var next: Variant = (off + j) * keep
		moving[part] = (v - j * stiff) * keep
		out[part] = _off((p as Vector3).normalized(), next - off) if part == "sword" else q + next
	return out
