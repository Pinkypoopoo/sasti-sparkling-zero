extends RefCounted

# What the Tollkeeper can do. A move is a row of drawings: [second, how it gets there, the pose (only what changes; the rest stays as in the drawing before)].
#   ways     "in" slow start, "out" soft landing, "io" both, "snap" there at once and settling, "line"
#   hit      [from, to]: while the blade is dangerous. hand = his left hand strikes instead
#   lock     until then he turns with you; after it the blow goes where it was aimed
#   go       [from, to, metres]: how far he comes along
#   warn     the second the crack in his bell flares, so every blow can be read
#   rest     from then on he is open and another move may begin after `end`
const REST: Dictionary = {}

const MOVES: Dictionary = {
	"reap": {"end": 1.72, "hit": [0.80, 0.98], "lock": 0.70, "go": [0.62, 0.92, 1.5], "warn": 0.46, "rest": 1.0, "damage": 300.0, "kind": "light", "keys": [
		[0.36, "out", {"hips": Vector3(0.10, -0.26, -0.10), "lean": Vector3(4, 4, -22), "chest": Vector3(8, 6, -40), "head": Vector3(6, 0, 52), "hr": Vector3(1.02, 1.66, -0.62), "sword": Vector3(0.62, 0.20, -0.76), "hl": Vector3(-0.18, 1.72, 0.92), "edge": 90.0, "fr": Vector3(0.46, 0, -0.50), "fl": Vector3(-0.30, 0, 0.42)}],
		[0.76, "line", {"hr": Vector3(1.06, 1.72, -0.72), "sword": Vector3(0.50, 0.26, -0.83), "chest": Vector3(8, 8, -47)}],
		[0.86, "in", {"hips": Vector3(0.0, -0.34, 0.16), "lean": Vector3(10, 0, 6), "chest": Vector3(14, 0, 10), "head": Vector3(4, 0, -4), "hr": Vector3(0.74, 1.26, 1.02), "sword": Vector3(0.62, -0.10, 0.78), "hl": Vector3(-0.92, 1.52, 0.10), "fr": Vector3(0.34, 0, -0.30), "fl": Vector3(-0.34, 0, 0.62)}],
		[0.96, "line", {"chest": Vector3(14, -4, 40), "lean": Vector3(10, 0, 16), "hr": Vector3(-0.44, 1.22, 1.00), "sword": Vector3(-0.86, -0.06, 0.50), "hl": Vector3(-1.02, 1.52, -0.40)}],
		[1.14, "out", {"chest": Vector3(10, -8, 58), "head": Vector3(6, 0, -36), "hr": Vector3(-0.78, 1.44, 0.52), "sword": Vector3(-0.80, 0.10, -0.58), "hl": Vector3(-0.92, 1.40, -0.62)}],
		[1.72, "io", REST]]},
	"slam": {"end": 2.30, "hit": [0.98, 1.10], "lock": 0.88, "go": [0.80, 1.02, 1.1], "warn": 0.55, "rest": 1.1, "damage": 430.0, "kind": "heavy", "quake": 1.06, "keys": [
		[0.44, "out", {"hips": Vector3(0, -0.02, -0.12), "lean": Vector3(-8, 0, 0), "chest": Vector3(-14, 0, -10), "head": Vector3(26, 0, 0), "hr": Vector3(0.22, 2.96, -0.08), "sword": Vector3(0.10, 0.72, -0.68), "two": 1.0, "edge": 0.0, "fr": Vector3(0.34, 0, -0.30), "fl": Vector3(-0.32, 0, 0.30)}],
		[0.90, "io", {"hips": Vector3(0, 0.02, -0.18), "chest": Vector3(-20, 0, -10), "hr": Vector3(0.20, 3.02, -0.22), "sword": Vector3(0.10, 0.52, -0.85)}],
		[1.00, "in", {"hips": Vector3(0, -0.28, 0.16), "lean": Vector3(14, 0, 0), "chest": Vector3(20, 0, 0), "head": Vector3(-6, 0, 0), "hr": Vector3(0.08, 2.05, 1.16), "sword": Vector3(0.0, 0.10, 0.99), "fr": Vector3(0.36, 0, -0.42), "fl": Vector3(-0.36, 0, 0.60)}],
		[1.06, "line", {"hips": Vector3(0, -0.52, 0.26), "lean": Vector3(24, 0, 0), "chest": Vector3(34, 0, 0), "head": Vector3(-20, 0, 0), "hr": Vector3(0.04, 0.98, 1.22), "sword": Vector3(0.0, -0.30, 0.95)}],
		[1.70, "line", {"hr": Vector3(0.04, 1.02, 1.20)}],
		[2.30, "io", REST]]},
	"thrust": {"end": 1.70, "hit": [0.74, 0.90], "lock": 0.68, "go": [0.70, 0.86, 3.4], "warn": 0.44, "rest": 0.98, "damage": 390.0, "kind": "light", "keys": [
		[0.34, "out", {"hips": Vector3(0, -0.34, -0.26), "lean": Vector3(4, 0, -30), "chest": Vector3(6, 0, -44), "head": Vector3(4, 0, 66), "hr": Vector3(0.70, 1.78, -0.74), "sword": Vector3(-0.10, -0.03, 0.99), "hl": Vector3(-0.30, 1.72, 1.12), "edge": 90.0, "fr": Vector3(0.30, 0, -0.74), "fl": Vector3(-0.24, 0, 0.46)}],
		[0.70, "line", {"hips": Vector3(0, -0.40, -0.34), "hr": Vector3(0.70, 1.76, -0.88)}],
		[0.79, "in", {"hips": Vector3(0, -0.46, 0.42), "lean": Vector3(24, 0, 10), "chest": Vector3(16, 0, 30), "head": Vector3(-12, 0, -26), "hr": Vector3(0.16, 1.44, 1.40), "sword": Vector3(-0.02, -0.06, 1.0), "hl": Vector3(-0.98, 1.60, -0.56), "fr": Vector3(0.26, 0, -0.86), "fl": Vector3(-0.28, 0, 0.92)}],
		[1.02, "line", {"hr": Vector3(0.16, 1.42, 1.42)}],
		[1.70, "io", REST]]},
	"swat": {"end": 0.98, "hit": [0.36, 0.50], "hand": true, "lock": 0.30, "go": [0.26, 0.42, 0.5], "warn": 0.14, "rest": 0.6, "damage": 140.0, "kind": "light", "push": 17.0, "keys": [
		[0.24, "out", {"hips": Vector3(0, -0.24, 0), "chest": Vector3(20, 4, -34), "lean": Vector3(8, 0, -10), "head": Vector3(8, 0, 30), "hl": Vector3(0.48, 1.62, 0.66), "el": Vector3(-0.4, 0.6, 0.6)}],
		[0.35, "line", {"hl": Vector3(0.52, 1.58, 0.62)}],
		[0.44, "in", {"chest": Vector3(20, -4, 10), "hl": Vector3(-0.62, 1.22, 1.08), "el": Vector3(-0.8, 0.3, 0.2)}],
		[0.54, "out", {"chest": Vector3(14, -8, 34), "head": Vector3(8, 0, -20), "hl": Vector3(-1.24, 1.40, 0.26)}],
		[0.98, "io", REST]]},
	# You cling to him or stand behind him: a whole turn with the sword held out, rising.
	"whirl": {"end": 1.95, "hit": [0.66, 1.16], "lock": 0.50, "spin": [0.60, 1.16, 6.9], "warn": 0.36, "rest": 1.25, "damage": 260.0, "kind": "light", "push": 15.0, "keys": [
		[0.40, "out", {"hips": Vector3(0.0, -0.46, -0.04), "lean": Vector3(8, 0, -26), "chest": Vector3(16, 6, -40), "head": Vector3(8, 0, 40), "hr": Vector3(1.08, 1.30, -0.44), "sword": Vector3(0.74, -0.22, -0.62), "edge": 90.0, "hl": Vector3(-0.34, 1.66, 0.74), "fr": Vector3(0.48, 0, -0.30), "fl": Vector3(-0.44, 0, 0.34)}],
		[0.60, "line", {"hr": Vector3(1.10, 1.28, -0.50)}],
		[0.72, "in", {"hips": Vector3(0, -0.40, 0), "lean": Vector3(6, 0, 0), "chest": Vector3(12, 4, -14), "head": Vector3(6, 0, 20), "hr": Vector3(1.16, 1.36, 0.16), "sword": Vector3(0.98, 0.02, 0.16), "hl": Vector3(-1.06, 1.60, -0.10)}],
		[1.16, "line", {"hips": Vector3(0, -0.20, 0), "hr": Vector3(1.10, 1.84, 0.34), "sword": Vector3(0.92, 0.26, 0.28), "chest": Vector3(6, -4, 4)}],
		[1.38, "out", {"hr": Vector3(0.10, 2.06, 0.86), "sword": Vector3(-0.60, 0.36, 0.70), "chest": Vector3(6, -8, 34), "head": Vector3(8, 0, -24)}],
		[1.95, "io", REST]]},
	# He picks one of your bodies up and throws it at you.
	"hurl": {"end": 1.85, "lock": 1.12, "warn": 0.80, "rest": 1.3, "damage": 140.0, "kind": "light", "grab": 0.46, "release": 1.18, "keys": [
		[0.44, "io", {"hips": Vector3(-0.10, -0.66, 0.10), "lean": Vector3(30, -8, 10), "chest": Vector3(32, -8, 16), "head": Vector3(-14, 0, 0), "hl": Vector3(-0.56, 0.36, 0.88), "el": Vector3(-1, 0.2, -0.4), "fr": Vector3(0.40, 0, -0.30), "fl": Vector3(-0.42, 0, 0.34)}],
		[0.54, "line", {"hl": Vector3(-0.56, 0.34, 0.86)}],
		[0.96, "io", {"hips": Vector3(-0.04, -0.14, -0.20), "lean": Vector3(-6, 0, 18), "chest": Vector3(-14, 6, 44), "head": Vector3(10, 0, -50), "hl": Vector3(-0.96, 2.72, -0.52), "el": Vector3(-1, 0, 0.2)}],
		[1.10, "line", {"hl": Vector3(-0.96, 2.76, -0.62)}],
		[1.20, "in", {"hips": Vector3(0, -0.36, 0.26), "lean": Vector3(16, 0, -10), "chest": Vector3(26, 0, -24), "head": Vector3(-8, 0, 30), "hl": Vector3(-0.18, 2.10, 1.36), "fr": Vector3(0.36, 0, -0.52), "fl": Vector3(-0.30, 0, 0.60)}],
		[1.36, "out", {"hl": Vector3(0.24, 1.20, 1.10), "chest": Vector3(32, 0, -34)}],
		[1.85, "io", REST]]},
	# You play dead and he falls for the wrong body: up by the collar, a shake, the bell held close to listen, another shake, away with it.
	"inspect": {"end": 4.3, "rest": 9.0, "grab": 0.46, "release": 3.92, "keys": [
		[0.44, "io", {"hips": Vector3(-0.10, -0.66, 0.10), "lean": Vector3(30, -8, 10), "chest": Vector3(32, -8, 16), "head": Vector3(-14, 0, 0), "hl": Vector3(-0.56, 0.42, 0.88), "el": Vector3(-1, 0.2, -0.4), "fr": Vector3(0.40, 0, -0.30), "fl": Vector3(-0.42, 0, 0.34)}],
		[0.56, "line", {"hl": Vector3(-0.56, 0.40, 0.86)}],
		[1.15, "io", {"hips": Vector3(0, -0.12, 0), "lean": Vector3(4, 0, 0), "chest": Vector3(6, 0, 10), "head": Vector3(14, 0, 10), "hl": Vector3(-0.30, 2.05, 1.02), "el": Vector3(-1, -0.4, 0)}],
		[1.45, "line", {"head": Vector3(14, 26, 10)}],
		[1.60, "io", {"hl": Vector3(-0.62, 2.00, 0.94)}], [1.74, "io", {"hl": Vector3(-0.06, 2.06, 1.00)}], [1.88, "io", {"hl": Vector3(-0.62, 2.00, 0.94)}], [2.02, "io", {"hl": Vector3(-0.30, 2.05, 1.02)}],
		[2.40, "io", {"head": Vector3(34, -22, 6), "chest": Vector3(18, 0, 8), "hl": Vector3(-0.24, 1.86, 0.92)}],
		[3.05, "line", {"head": Vector3(36, -26, 6)}],
		[3.20, "io", {"hl": Vector3(-0.60, 1.98, 0.94), "head": Vector3(14, 0, 8)}], [3.34, "io", {"hl": Vector3(-0.04, 2.02, 1.00)}],
		[3.60, "io", {"hl": Vector3(-0.30, 2.0, 1.0), "head": Vector3(10, 30, 8)}],
		[3.84, "out", {"hl": Vector3(-0.10, 1.90, 0.98), "chest": Vector3(8, 0, -22)}],
		[4.00, "in", {"hl": Vector3(-1.26, 1.80, 0.36), "chest": Vector3(4, 0, 30), "head": Vector3(8, 0, -50)}],
		[4.30, "io", REST]]},
	"parried": {"end": 1.25, "rest": 0.0, "keys": [
		[0.09, "snap", {"hips": Vector3(0, -0.10, -0.30), "lean": Vector3(-14, 6, -16), "chest": Vector3(-24, 10, -34), "head": Vector3(-26, 12, 0), "hr": Vector3(1.10, 2.46, -0.42), "sword": Vector3(0.62, 0.62, -0.48), "hl": Vector3(-1.10, 1.76, 0.40), "two": 0.0, "fr": Vector3(0.40, 0, -0.62), "fl": Vector3(-0.34, 0, 0.12)}],
		[0.72, "out", {"hr": Vector3(1.06, 1.92, -0.52), "sword": Vector3(0.62, 0.10, -0.78), "head": Vector3(6, -6, 10), "chest": Vector3(-8, 10, -26)}],
		[1.25, "io", REST]]},
	"kneel": {"end": 2.60, "rest": 0.0, "keys": [
		[0.16, "snap", {"hips": Vector3(0, -0.30, -0.20), "lean": Vector3(-10, 0, 0), "chest": Vector3(-20, 0, 0), "head": Vector3(-24, 10, 0), "two": 0.0}],
		[0.55, "in", {"hips": Vector3(0, -0.86, 0.02), "lean": Vector3(16, 0, 0), "chest": Vector3(30, 0, 8), "head": Vector3(34, -10, 0), "hr": Vector3(0.56, 1.52, 0.62), "sword": Vector3(0.06, -0.98, 0.16), "hl": Vector3(-0.52, 0.56, 0.52), "fr": Vector3(0.30, 0, -0.66), "fl": Vector3(-0.34, 0, 0.44)}],
		[2.05, "line", {"head": Vector3(26, 6, 0), "chest": Vector3(27, 0, 4)}],
		[2.60, "io", REST]]},
	# The killing: a short thrust from close by, then the blade goes up with you on it.
	"run_through": {"end": 99.0, "keys": [
		[0.16, "out", {"hips": Vector3(0, -0.36, -0.20), "lean": Vector3(4, 0, -22), "chest": Vector3(8, 0, -36), "head": Vector3(6, 0, 52), "hr": Vector3(0.62, 1.40, -0.52), "sword": Vector3(-0.12, 0.0, 0.99), "hl": Vector3(-0.62, 1.60, 0.80), "edge": 90.0, "two": 0.0, "fr": Vector3(0.30, 0, -0.62), "fl": Vector3(-0.26, 0, 0.46)}],
		[0.24, "in", {"hips": Vector3(0, -0.42, 0.30), "lean": Vector3(20, 0, 10), "chest": Vector3(14, 0, 26), "head": Vector3(-6, 0, -26), "hr": Vector3(0.20, 1.26, 1.22), "sword": Vector3(-0.04, 0.02, 1.0), "hl": Vector3(-0.96, 1.50, -0.36), "fr": Vector3(0.26, 0, -0.72), "fl": Vector3(-0.28, 0, 0.74)}],
		[0.52, "line", {"hr": Vector3(0.20, 1.24, 1.24)}],
		[1.20, "io", {"hips": Vector3(0, -0.10, 0.0), "lean": Vector3(-4, 0, -4), "chest": Vector3(-8, 0, -8), "head": Vector3(-8, 0, 6), "hr": Vector3(0.36, 1.98, 0.92), "sword": Vector3(-0.02, 0.60, 0.80), "hl": Vector3(-0.72, 1.34, 0.26), "fr": Vector3(0.36, 0, -0.30), "fl": Vector3(-0.32, 0, 0.34)}],
		[2.20, "io", {"hr": Vector3(0.38, 2.06, 0.88), "sword": Vector3(-0.02, 0.66, 0.75), "head": Vector3(-20, 8, 0), "chest": Vector3(-10, 0, -10)}]]},
	# You are awake again: he holds you out beside him and turns the bell towards you.
	"show": {"end": 99.0, "keys": [
		[0.01, "line", {"hips": Vector3(0, -0.06, 0), "lean": Vector3(0, 0, 0), "chest": Vector3(2, 4, -18), "head": Vector3(4, 0, -34), "hr": Vector3(1.02, 2.02, 0.46), "sword": Vector3(0.44, 0.70, 0.56), "edge": 90.0, "hl": Vector3(-0.70, 1.28, 0.16), "two": 0.0, "fr": Vector3(0.36, 0, -0.10), "fl": Vector3(-0.34, 0, 0.16)}],
		[1.05, "line", {"hr": Vector3(1.02, 2.00, 0.46)}],
		[1.85, "io", {"head": Vector3(12, 14, 18), "chest": Vector3(6, 2, -12)}],
		[9.0, "line", {"head": Vector3(14, 16, 18)}]]},
	"fling": {"end": 1.15, "release": 0.50, "keys": [
		[0.32, "io", {"hips": Vector3(0.08, -0.24, -0.10), "lean": Vector3(0, 6, -24), "chest": Vector3(-6, 8, -44), "head": Vector3(8, 0, 50), "hr": Vector3(1.06, 2.20, -0.42), "sword": Vector3(0.66, 0.62, -0.42), "fr": Vector3(0.44, 0, -0.40), "fl": Vector3(-0.34, 0, 0.36)}],
		[0.50, "in", {"hips": Vector3(0, -0.34, 0.14), "lean": Vector3(12, 0, 10), "chest": Vector3(16, 0, 24), "head": Vector3(6, 0, -14), "hr": Vector3(0.10, 1.66, 1.18), "sword": Vector3(-0.12, 0.18, 0.98)}],
		[0.66, "out", {"chest": Vector3(20, 0, 44), "hr": Vector3(-0.56, 1.16, 0.88), "sword": Vector3(-0.80, -0.30, 0.52)}],
		[1.15, "io", REST]]},
	# His end: on his knees, both hands let go, the bell sinks.
	"fall": {"end": 99.0, "keys": [
		[0.14, "snap", {"hips": Vector3(0, -0.26, -0.24), "lean": Vector3(-14, 0, 0), "chest": Vector3(-26, 0, 0), "head": Vector3(-34, 8, 0), "hr": Vector3(0.98, 1.96, 0.20), "hl": Vector3(-1.02, 1.90, 0.22), "two": 0.0}],
		[1.00, "in", {"hips": Vector3(0, -0.98, 0.0), "lean": Vector3(4, 0, 0), "chest": Vector3(6, 0, 0), "head": Vector3(10, 0, 0), "hr": Vector3(0.80, 0.62, 0.34), "hl": Vector3(-0.80, 0.62, 0.34), "sword": Vector3(0.30, -0.10, 0.95), "fr": Vector3(0.28, 0, -0.62), "fl": Vector3(-0.28, 0, -0.60)}],
		[2.30, "io", {"chest": Vector3(20, 0, 0), "head": Vector3(38, 0, 0)}],
		[3.40, "in", {"hips": Vector3(0, -1.26, 0.10), "lean": Vector3(34, 0, 0), "chest": Vector3(40, 0, 0), "head": Vector3(30, 0, 0), "hr": Vector3(0.72, 0.30, 0.62), "hl": Vector3(-0.70, 0.30, 0.62)}]]},
}

static func ease_of(way: String, x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	match way:
		"in":
			return x * x * x
		"out":
			return 1.0 - pow(1.0 - x, 3.0)
		"io":
			return x * x * (3.0 - 2.0 * x)
		"snap":
			return 1.0 - pow(1.0 - x, 5.0)
	return x

const CENTRE := Vector3(0.0, 2.3, 0.0) # hands swing round his shoulders, not through his chest

static func between(a: Dictionary, b: Dictionary, base: Dictionary, x: float) -> Dictionary:
	if x <= 0.0:
		return a
	var out: Dictionary = {}
	for key in base:
		var p: Variant = a.get(key, base[key])
		var q: Variant = b.get(key, base[key])
		if key == "hr" or key == "hl":
			out[key] = CENTRE + _arc((p as Vector3) - CENTRE, (q as Vector3) - CENTRE, x)
		elif key == "sword":
			out[key] = _arc((p as Vector3).normalized(), (q as Vector3).normalized(), x)
		else:
			out[key] = lerp(p, q, x)
	return out

static func _arc(p: Vector3, q: Vector3, x: float) -> Vector3:
	var far: float = p.angle_to(q)
	if far < 0.02 or far > 3.0:
		return p.lerp(q, x)
	return p.normalized().slerp(q.normalized(), x) * lerpf(p.length(), q.length(), x)

# The whole poses of a move, each key on top of the one before; the last one comes home to `home`.
static func rows(name: String, from: Dictionary, home: Dictionary, base: Dictionary) -> Array:
	var out: Array = [[0.0, "line", from]]
	var now: Dictionary = from.duplicate()
	for key in base:
		if not now.has(key):
			now[key] = base[key]
	for k in MOVES[name]["keys"]:
		now = now.duplicate()
		var change: Dictionary = home if (k[2] as Dictionary).is_empty() else k[2]
		for key in change:
			now[key] = change[key]
		out.append([k[0], k[1], now])
	return out

static func at(table: Array, base: Dictionary, t: float) -> Dictionary:
	for i in range(table.size() - 1):
		if t < float(table[i + 1][0]):
			var span: float = float(table[i + 1][0]) - float(table[i][0])
			return between(table[i][2], table[i + 1][2], base, ease_of(table[i + 1][1], (t - float(table[i][0])) / maxf(span, 0.001)))
	return table[-1][2]
