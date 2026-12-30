extends RefCounted

# A drawn arena is printed in six colours. A fighter who brings colours of his own looks as if he were cut out of another book. Here his colour sheet is mixed
# towards the arena's: every colour moves to the arena's colour of the same brightness, only what is meant to glow (the red of hem and blades) stays.
static func ramp(pal: Array) -> Array: # six colours as in the arena's palette (as seen on the screen, Color or "#rrggbb"), dark to light -> [linear colour, brightness]
	var out: Array = []
	for c in pal:
		var lin: Color = (c if c is Color else Color(str(c))).srgb_to_linear()
		out.append([Vector3(lin.r, lin.g, lin.b), lum(Vector3(lin.r, lin.g, lin.b))])
	return out

static func lum(c: Vector3) -> float:
	return c.dot(Vector3(0.299, 0.587, 0.114))

# c = linear. much 0 = as it was, 1 = wholly the arena's.
static func fitted(c: Vector3, steps: Array, much: float, glow: bool = true) -> Vector3: # glow = strong colours keep out of it
	if steps.is_empty():
		return c
	var l: float = lum(c)
	var there: Vector3 = steps[-1][0]
	if l <= steps[0][1]:
		there = steps[0][0]
	else:
		for i in range(1, steps.size()):
			if l <= steps[i][1]:
				there = (steps[i - 1][0] as Vector3).lerp(steps[i][0], (l - steps[i - 1][1]) / maxf(steps[i][1] - steps[i - 1][1], 0.0001))
				break
	return c.lerp(there, much * (1.0 - hot(c) if glow else 1.0))

# 1 = a strong colour of its own.
static func hot(c: Vector3) -> float:
	var high: float = maxf(c.x, maxf(c.y, c.z))
	return smoothstep(0.80, 0.95, (high - minf(c.x, minf(c.y, c.z))) / maxf(high, 0.0001)) * smoothstep(0.10, 0.25, high)

static func colour(c: Color, steps: Array, much: float) -> Color: # the same for a colour as seen on the screen
	var lin: Color = c.srgb_to_linear()
	var v: Vector3 = fitted(Vector3(lin.r, lin.g, lin.b), steps, much)
	return Color(v.x, v.y, v.z, c.a).linear_to_srgb()

# The shadow on skin there: grey with a breath of the arena's own middle colour, cool in the teal one, warm in a golden one.
static func shade(steps: Array) -> Color:
	var v: Vector3 = steps[mini(3, steps.size() - 1)][0]
	var c: Color = Color(v.x, v.y, v.z).linear_to_srgb()
	var mean: float = (c.r + c.g + c.b) / 3.0
	return Color(0.40 + (c.r - mean) * 0.25, 0.40 + (c.g - mean) * 0.25, 0.40 + (c.b - mean) * 0.25)
