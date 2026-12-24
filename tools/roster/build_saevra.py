# Block H: 07 Saevra, the Silent Vulture (docs/roster/07_saevra.png). Beaked bone mask with violet eye slits, high ponytail, a
# mantle of dark feathers with a violet lining, long feather cape, layered hip plates, plated legs.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_wear import *

PLATE = mat("Plate_Steel", "plate")
EDGE = mat("PlateLip_Steel", "plate_lip")
FEATH = mat("Feather_Cloth", "feather")
CLOTH = mat("Cape_Cloth", "cloth")
GLOW = mat("Lining_Cloth", "accent")
WRAP = mat("Wrap_Cloth", "wrap")
MASK = mat("Mask_Bone", "mask")
SHADE = mat("MaskShade_Bone", "mask_shade")
INK = mat("Seam_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
SLICK = mat("Slick_Cloth", "hair")  # combed flat: no light ring round the head
SHEEN = mat("Sheen_Cloth", "sheen")
N = B["Neck"]


def cape_at(sgn, u, t):
	"""u 0 = spine, 1 = in front of the shoulder; t 0 = collar, 1 = hem: down to the calves behind, to the elbow in front."""
	a = math.radians(-94 + 128 * u)
	ln = 1.02 - 0.62 * u ** 0.8
	r = 0.115 + 0.1 * u + (0.13 + 0.1 * u) * t
	return Vector((sgn * (0.01 + math.cos(a) * r), Y(1.445) - 0.015 * u - ln * t, -0.02 + math.sin(a) * (0.11 + 0.16 * t)))


chains = {}
for side, sgn in SIDES:
	for k, u in (("A", 0.12), ("B", 0.68)):
		chains["Cape%s_%s" % (k, side[0])] = ("UpperChest", [cape_at(sgn, u, i / 3) for i in range(4)])
top = skull(-90, 62, 0.035)
chains["Tail"] = ("Head", [top, top + Vector((-0.02, 0.05, -0.1)), top + Vector((-0.05, -0.12, -0.17)), top + Vector((-0.07, -0.32, -0.16)), top + Vector((-0.08, -0.52, -0.12))])
begin(chains)

for side, sgn in SIDES:
	at = lambda u, t, s=sgn: cape_at(s, u, t)
	sheet("Cape", CLOTH, GLOW, at, [(0.12, "CapeA_" + side[0]), (0.68, "CapeB_" + side[0])], 9, 6, 0.12, trim=(GLOW, 0) if False else None, inside=0.008)
	# feather mantle: three fans from the collar out over the shoulder, the top one stands up in points
	c = Vector((0.06 * sgn, Y(1.44), -0.01))
	for row, (count, ln, wd, lift, r) in enumerate(((7, 0.2, 0.03, -0.75, 0.115), (7, 0.2, 0.032, -0.25, 0.1), (6, 0.19, 0.03, 0.35, 0.075))):
		for i in range(count):
			a = math.radians(-78 + 150 * i / (count - 1))
			d = Vector((math.cos(a) * sgn, lift * (0.6 + 0.4 * math.cos(a)), math.sin(a) * 0.8))
			feather(FEATH if (i + row) % 3 else PLATE, c + Vector((math.cos(a) * r * sgn, 0.014 * row, math.sin(a) * r * 0.85)), d, ln * random.uniform(0.85, 1.2) * (0.75 + 0.35 * max(0.0, math.cos(a))), wd, "UpperChest" if abs(math.sin(a)) > 0.75 else side + "Shoulder")
	pauldron(side, PLATE, EDGE, [(0.1, 0.42, 62, 0.034, 0.07)])
	plate("Clasp", PLATE, EDGE, trunk_surf, [((90 - 30 * sgn), Y(1.43)), (90 - 14 * sgn, Y(1.415)), (90 - 18 * sgn, Y(1.37)), (90 - 40 * sgn, Y(1.385))], "UpperChest", 0.0, 0.05, 0.007, 0.006)
	# hip plates like folded wings
	th = thigh(side, 0.05)
	for v0, v1, h, u0, u1 in ((0.3, 0.92, 0.012, 62, 150), (0.08, 0.66, 0.024, 44, 138), (-0.14, 0.38, 0.036, 26, 124)):
		um = (u0 + u1) * 0.5 + 12
		plate("Tasset", PLATE, EDGE, th, [(u0, v0), (u1, v0 + 0.02), (u1 + 6, v1 - 0.2), (um, v1), (u0 + 4, v1 - 0.24)], side + "UpperLeg", 0.0, h, 0.009, 0.008)
	band("Strap", WRAP, thigh(side), lambda u: 0.55, 0.026, 0.006, side + "UpperLeg", 12, 0.002, False)
	# clawed fingertips over the fist
	hd, mp = B[side + "Hand"], B[side + "MiddleProximal"]
	for k in range(4):
		p = mp + Vector((0.004 * sgn, 0.018, 0.034 - 0.022 * k))
		cone("Talon", EDGE, p, Vector((0.9 * sgn, 0.15, 0)), 0.05, 0.009, side + "Hand", 4)

# collar with the violet facing
drape("Collar", CLOTH, [(N.y - 0.05, 0.135, 0.115, N.z + 0.02, 0.05), (N.y - 0.005, 0.105, 0.095, N.z + 0.016, 0.05), (N.y + 0.055, 0.112, 0.098, N.z + 0.004, 0.055)], "UpperChest", folds=0.003)
for sgn in (1.0, -1.0):
	v = [Vector((sgn * 0.03, N.y - 0.06, N.z + 0.13)), Vector((sgn * 0.075, N.y - 0.03, N.z + 0.12)), Vector((sgn * 0.115, N.y + 0.03, N.z + 0.075)), Vector((sgn * 0.07, N.y + 0.0, N.z + 0.115))]
	add("Collar", GLOW, v, outward(v, [(0, 1, 2, 3)], lambda _c: FRONT), "UpperChest")

# cuirass: chest plate, corset lames, belt
for flip in (1, -1):
	m = lambda pts: [(90 + flip * u, Y(v)) for u, v in pts]
	plate("Chest", PLATE, EDGE, trunk_surf, m([(0, 1.39), (30, 1.405), (58, 1.36), (66, 1.29), (40, 1.235), (0, 1.215)]), "UpperChest", 0.0, 0.018, 0.008, 0.007)
	line("Chest", INK, trunk_surf, m([(12, 1.39), (18, 1.31), (4, 1.23)]), 0.005, 0.0195, "UpperChest")
	line("Seams", INK, trunk_surf, m([(24, 1.21), (30, 1.14), (22, 1.06)]), 0.0045, 0.008, "Spine")
	line("Seams", INK, trunk_surf, m([(50, 1.24), (56, 1.15), (46, 1.06)]), 0.0045, 0.008, "Spine")
corset(PLATE, EDGE, [(1.245, 1.19, 0.03, 52), (1.075, 1.0, 0.045, 78)], lambda y: "Chest" if y > 1.15 else "Hips", 0.022)
bracers(PLATE, EDGE, WRAP, 0.3, 5)
legs(PLATE, EDGE, INK, knee=0.04, heel=0.035, point=0.04)

# ---- the mask: brow, eye slits, a long hooked beak; hair pulled back into a high tail ----------------------------------------
on = mask(MASK, lambda v: 0.074 - 0.45 * max(0.0, -v - 0.006) - 0.5 * max(0.0, v - 0.07), 0.104, -0.03, lift=0.012, brow=0.004, rim_mat=INK)
paint(INK, on, mirrored([[(0.012, 0.0), (0.03, 0.014), (0.06, 0.02), (0.064, 0.008), (0.044, -0.008), (0.022, -0.01)]]))
paint(GLOW, on, mirrored([[(0.017, -0.001), (0.032, 0.011), (0.059, 0.0165), (0.05, -0.001), (0.03, -0.007)]]), 0.0025)
paint(SHADE, on, mirrored([[(0.004, 0.028), (0.03, 0.034), (0.066, 0.046), (0.064, 0.034), (0.034, 0.02), (0.012, 0.01)]]), 0.001)
for pts in ([(0.0, 0.1), (0.0, 0.03)], [(0.03, 0.074), (0.022, 0.05), (0.034, 0.04)], [(-0.044, 0.066), (-0.03, 0.05)], [(0.05, -0.006), (0.044, -0.022)], [(-0.05, -0.006), (-0.044, -0.022)]):
	stroke(INK, on, pts, 0.0022, 0.0015)
root = on(0.0, 0.004, -0.012)
rows = []
for i in range(7):
	t = i / 6
	c = root + Vector((0, -0.008 - 0.118 * t ** 1.5, 0.012 + 0.115 * t - 0.03 * t * t))
	w, h = 0.021 * (1.0 - t) ** 0.8 + 0.001, 0.026 * (1.0 - t) ** 0.8 + 0.001
	rows.append([c + Vector((w, 0, 0)), c + Vector((w * 0.45, h * 0.75, h * 0.5)), c + Vector((-w * 0.45, h * 0.75, h * 0.5)), c + Vector((-w, 0, 0)), c + Vector((0, -h * 0.6, -h * 0.4))])
v = [p for r in rows for p in r]
f = [(5 * i + s, 5 * i + (s + 1) % 5, 5 * i + 5 + (s + 1) % 5, 5 * i + 5 + s) for i in range(6) for s in range(5)]
mid = [sum(r, Vector((0, 0, 0))) / 5 for r in rows]
near = lambda q: q - min(mid, key=lambda m: (m - q).length)
add("Beak", MASK, v, outward(v, [q for k, q in enumerate(f) if k % 5 != 3 and k % 5 != 4], near), "Head")
add("Beak", SHADE, v, outward(v, [q for k, q in enumerate(f) if k % 5 in (3, 4)], near), "Head")
for sgn in (1.0, -1.0): # strap to the back of the head
	v = [skull(90 - sgn * a, 6, h) + Vector((0, y, 0)) for a in (50, 80, 110, 140) for h, y in ((0.012, 0.007), (0.012, -0.007))]
	add("MaskStrap", INK, v, outward(v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(3)], lambda c: c - SKULL_C), "Head")

cap(SLICK, lambda d: hairline(d, front=0.24))
for el, count in ((30, 11), (14, 11), (-14, 9)):
	for k in range(count):
		az = 20 + 140 * k / (count - 1) if el == 30 else -20 + (220 + 0) * k / (count - 1)
		az = az if el == 30 else 180 + az if az < 0 else (190 + 160 * k / (count - 1))
		p = skull(az, el, 0.007)
		d = (top - p).normalized()
		lock(SHEEN if k % 3 == 1 else SLICK, p, d + (p - SKULL_C).normalized() * 0.25, (top - p).length * 0.95, 0.044, Vector((0, 0.03, 0)))
shell("HairTie", INK, limb(top - Vector((0, 0.012, 0)), top + Vector((-0.004, 0.022, -0.012)), 0.024, 0.021, FRONT, Vector((1, 0, 0))), steps(0, 360, 8), [0.0, 1.0], 0.0, "Head", 0.0)
strand(HAIR, "Tail", 0.036, 0.05, 9, Vector((1, 0, 0)), 0.7)
for dx, ln, up in ((0.05, 0.13, 0.7), (-0.06, 0.15, 0.6), (0.02, 0.12, 0.95), (-0.02, 0.17, 0.35)):
	lock(HAIR, top + Vector((0, 0.01, -0.015)), Vector((dx * 8, up, -0.6)), ln, 0.022, Vector((dx, -0.12, -0.05)))
finish()
