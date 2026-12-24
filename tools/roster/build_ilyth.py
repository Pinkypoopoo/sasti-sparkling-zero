# Block H: 05 Ilyth, the Cinder Widow (docs/roster/05_ilyth.png). A tall ribbed collar like a torn wing with a red inside, black
# spiked plate, red-edged corset, a long split skirt with red trim over dark leggings, claw gauntlets, a black bob over one eye.
# The sheet's bare neckline and thighs are covered here by the dark suit.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_wear import *

PLATE = mat("Plate_Steel", "plate")
EDGE = mat("PlateLip_Steel", "plate_lip")
CLOTH = mat("Skirt_Cloth", "cloth")
LINE = mat("Lining_Cloth", "lining")
GLOW = mat("Trim_Cloth", "accent")
WRAP = mat("Wrap_Cloth", "wrap")
INK = mat("Seam_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
N = B["Neck"]

TOP, HEM = Y(1.01), Y(0.3)
flare = lambda t: 1.0 + 0.62 * t
PANELS = (("Skirt_F", 90.0, 52.0), ("Skirt_L", 18.0, 66.0), ("Skirt_B", -90.0, 150.0), ("Skirt_R", 162.0, 66.0))
begin({"Coat" + n: ("Hips", skirt_chain(d, TOP, HEM, flare)) for n, d, _s in PANELS})

for name, deg, span in PANELS:
	chain = "Coat" + name
	at = lambda u, t, deg=deg, span=span: hip_point(deg + span * (u - 0.5), TOP + (HEM - TOP) * t, flare(min(1.15, t))) + Vector((0, 0, 0.006 if deg == 90.0 else 0.0))
	sheet("Skirt", CLOTH, LINE, at, [(0.0, chain), (1.0, chain)], 6 if span < 100 else 10, 6, 0.14, inside=0.007)
	for e in (0.0, 1.0): # a red line down both edges of every panel
		v, w = [], []
		for i in range(8):
			t = i / 7
			for k in (e, e + (0.09 if e == 0.0 else -0.09) * 52.0 / span):
				p = at(k, t)
				v.append(p + Vector((p.x, 0, p.z - HIP_CZ)).normalized() * 0.004)
				w.append(chain_weight(chain, t))
		add("SkirtTrim", GLOW, v, outward(v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(7)], lambda c: Vector((c.x, 0, c.z - HIP_CZ))), w)

# ---- corset: a keel of pointed lames, red seams, a plate belt ------------------------------------------------------------------
for flip in (1, -1):
	m = lambda pts: [(90 + flip * u, Y(v)) for u, v in pts]
	plate("Chest", PLATE, EDGE, trunk_surf, m([(0, 1.335), (26, 1.385), (60, 1.365), (74, 1.29), (44, 1.235), (0, 1.225)]), "UpperChest", 0.0, 0.016, 0.008, 0.007)
	line("Chest", INK, trunk_surf, m([(8, 1.32), (30, 1.27), (58, 1.28)]), 0.005, 0.0175, "UpperChest")
	line("CorsetTrim", GLOW, trunk_surf, m([(40, 1.235), (34, 1.14), (16, 1.0)]), 0.012, 0.0265, "Spine", taper=False)
	plate("Belt", PLATE, EDGE, trunk_surf, m([(22, 1.045), (52, 1.065), (98, 1.055), (104, 1.0), (60, 0.985), (30, 0.94)]), "Hips", 0.0, 0.03, 0.008, 0.007)
corset(PLATE, EDGE, [(1.24, 1.165, 0.02, 34), (1.175, 1.1, 0.024, 32), (1.11, 0.985, 0.045, 28)], lambda y: "Chest" if y > 1.2 else "Spine", 0.015)

# ---- neck guard with a ruby, the wing collar: ribs with a torn red skin between them --------------------------------------------
drape("Neck", PLATE, [(N.y - 0.05, 0.115, 0.1, N.z + 0.018, 0.04), (N.y + 0.0, 0.07, 0.07, N.z + 0.016, 0.02), (N.y + 0.06, 0.066, 0.068, N.z + 0.014, 0.01)], "UpperChest", folds=0.0)
cone("Ruby", GLOW, Vector((0, N.y - 0.075, N.z + 0.135)), Vector((0, -0.9, 0.35)), 0.034, 0.014, "UpperChest", 4)
for side, sgn in SIDES:
	foot = [Vector((sgn * x, N.y + y, z)) for x, y, z in ((0.075, -0.06, 0.05), (0.1, -0.03, 0.0), (0.1, -0.02, -0.05), (0.07, -0.01, -0.09))]
	tips = [Vector((sgn * x, N.y + y, z)) for x, y, z in ((0.33, 0.14, 0.0), (0.29, 0.25, -0.07), (0.2, 0.33, -0.13), (0.075, 0.3, -0.18))]
	for i, (a, b) in enumerate(zip(foot, tips)):
		cone("CollarRib", PLATE, a, b - a, (b - a).length * 1.18, 0.011, "UpperChest", 5)
		cone("CollarRib", EDGE, a.lerp(b, 0.86), b - a, (b - a).length * 0.3, 0.014, "UpperChest", 5)
	for i in range(3):
		g = [foot[i], foot[i + 1], tips[i + 1].lerp(foot[i + 1], 0.12), (tips[i].lerp(tips[i + 1], 0.5)).lerp(foot[i].lerp(foot[i + 1], 0.5), 0.34), tips[i].lerp(foot[i], 0.12)]
		inner = lambda c, s=sgn: Vector((-s, 0.25, 0.9))
		add("CollarSkin", GLOW, g, outward(g, [(0, 1, 2, 3), (0, 3, 4)], inner), "UpperChest")
		back = [p - inner(p).normalized() * 0.005 for p in g]
		add("CollarBack", CLOTH, back, outward(back, [(0, 1, 2, 3), (0, 3, 4)], lambda c: -inner(c)), "UpperChest")
	pauldron(side, PLATE, EDGE, [(0.24, 0.56, 50, 0.022, 0.05), (0.06, 0.4, 58, 0.034, 0.05), (-0.16, 0.24, 66, 0.048, 0.06)])
	cone("Pauldron", EDGE, B[side + "UpperArm"] + Vector((0.02 * sgn, 0.07, 0.0)), Vector((0.75 * sgn, 0.65, 0)), 0.1, 0.02, side + "Shoulder", 4)
	band("Strap", GLOW, upper_arm(side), lambda u: 0.66, 0.02, 0.006, side + "UpperArm", 10, 0.002, False)
	th = thigh(side)
	shell("Legging", CLOTH, th, steps(0, 360, 12), [0.0, 0.5, 1.0], 0.006, side + "UpperLeg", 0.0, True)
	line("Seams", INK, th, [(-50, 0.38), (0, 0.5), (50, 0.38)], 0.008, 0.0075, side + "UpperLeg")
	# the claws: five long red nails standing out over the knuckles, so they read in a fist too
	hd, mp = B[side + "Hand"], B[side + "MiddleProximal"]
	for k in range(4):
		p = mp + Vector((0.0, 0.02, 0.036 - 0.024 * k))
		cone("ClawBase", PLATE, p - Vector((0.03 * sgn, 0, 0)), Vector((sgn, 0.22, 0)), 0.055, 0.013, side + "Hand", 5)
		lock(GLOW, p + Vector((0.01 * sgn, 0.006, 0)), Vector((sgn, 0.2, 0.1 - 0.07 * k)), 0.115, 0.0085, Vector((0, -0.055, 0)), side + "Hand", 3, 0.7, "Claws")
bracers(PLATE, EDGE, WRAP, 0.35, 4, h=0.022)
legs(PLATE, EDGE, INK, knee=0.04, heel=0.05, point=0.045)

# ---- a sharp black bob, one side falling over the right eye -------------------------------------------------------------------------
cap(HAIR)
for az, el, d, ln, wd in ((98, 40, (-0.16, -0.62, 0.62), 0.2, 0.032), (106, 40, (-0.14, -0.8, 0.55), 0.25, 0.036), (118, 38, (-0.06, -0.95, 0.42), 0.26, 0.036), (128, 36, (-0.1, -0.98, 0.3), 0.25, 0.036), (138, 30, (-0.12, -1.0, 0.18), 0.22, 0.034), (152, 24, (-0.05, -1.0, 0.1), 0.2, 0.032),
		(82, 42, (0.35, -0.35, 0.6), 0.11, 0.028), (66, 38, (0.55, -0.6, 0.35), 0.15, 0.03), (48, 32, (0.25, -1.0, 0.12), 0.2, 0.03), (34, 26, (0.1, -1.0, 0.05), 0.2, 0.03)):
	lock(HAIR, skull(az, el, 0.004), Vector(d), ln, wd, Vector((-0.02 if az > 90 else 0.0, -0.05, -0.05)))
for el, count, ln in ((58, 8, 0.15), (30, 11, 0.17), (4, 11, 0.16)):
	for k in range(count):
		az = 165 + 210 * k / (count - 1)
		p = skull(az, el, 0.002)
		o = (p - SKULL_C).normalized()
		lock(HAIR, p, Vector((o.x * 0.35, -0.7 if el < 50 else -0.15, o.z * 0.6)), ln * random.uniform(0.92, 1.08), 0.036, Vector((-o.x * 0.06, -0.12, -o.z * 0.05)))
finish()
