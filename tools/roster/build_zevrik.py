# Block H: 03 Zevrik, the Hollow Gale (docs/roster/03_zevrik.png). Shared builders: roster_parts.py.
# Slim aerial duelist: wound scarf with two long green-tipped tails, layered winged chest plate with green veins,
# plated forearms and tall pointed boots over a ribbed dark suit, a torn half-skirt, hair swept up and back.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_parts import *

PLATE = mat("Plate_Steel", "plate")
EDGE = mat("PlateLip_Steel", "plate_lip")
SCARF = mat("Scarf_Cloth", "scarf")
CLOTH = mat("Skirt_Cloth", "cloth")
WRAP = mat("Wrap_Cloth", "wrap")
GLOW = mat("Vein_Glow", "accent")
INK = mat("Seam_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
N = B["Neck"]

# ---- spring chains: the skirt (side, back, side) and the two scarf tails -------------------------------------------
SKIRT_TOP, SKIRT_HEM = Y(1.0), Y(0.6)
SKIRT = (("CoatSkirt_L", 14.0, 84.0), ("CoatSkirt_B", -90.0, 124.0), ("CoatSkirt_R", 166.0, 84.0))
skirt_flare = lambda t: 1.0 + 0.32 * t
chains = {name: ("Hips", skirt_chain(deg, SKIRT_TOP, SKIRT_HEM, skirt_flare)) for name, deg, _s in SKIRT}


def tail_curve(sgn, t):
	"""Sheet: from behind the shoulder, out past the hip, the tip beside the calf."""
	pts = [Vector((0.085, N.y - 0.05, -0.115)), Vector((0.17, Y(1.15), -0.2)), Vector((0.2, Y(0.72), -0.22)), Vector((0.275, Y(0.25), -0.15))]
	a, b, c, d = pts
	u = 1.0 - t
	p = a * u ** 3 + b * 3 * u * u * t + c * 3 * u * t * t + d * t ** 3
	return Vector((p.x * sgn, p.y, p.z))


for side, sgn in SIDES:
	chains["ScarfTail_" + side[0]] = ("UpperChest", [tail_curve(sgn, i / 4) for i in range(5)])
begin(chains)

# ---- scarf ---------------------------------------------------------------------------------------------------------
low = drape("Scarf", SCARF, [(N.y - 0.06, 0.172, 0.132, N.z + 0.024, 0.05), (N.y - 0.026, 0.178, 0.138, N.z + 0.024, 0.05),
	(N.y + 0.0, 0.15, 0.124, N.z + 0.02, 0.06), (N.y + 0.012, 0.11, 0.1, N.z + 0.016, 0.05)], "UpperChest", folds=0.014)
top = drape("ScarfTop", SCARF, [(N.y - 0.022, 0.12, 0.114, N.z + 0.02, 0.05), (N.y + 0.018, 0.124, 0.116, N.z + 0.02, 0.036),
	(N.y + 0.052, 0.104, 0.102, N.z + 0.016, 0.026), (N.y + 0.068, 0.082, 0.086, N.z + 0.012, 0.02)], "UpperChest", folds=0.011)
for srf, pts in ((low, [(150, 1.6), (118, 1.1), (88, 0.7), (60, 0.5)]), (low, [(40, 1.7), (66, 1.2), (96, 0.9)]), (low, [(136, 0.9), (108, 0.4), (84, 0.15)]), (top, [(140, 1.7), (108, 1.2), (74, 0.8), (46, 0.6)]),
		(top, [(48, 1.9), (76, 1.5), (100, 1.3)]), (low, [(-150, 1.5), (-110, 1.0), (-70, 0.8)]), (top, [(-40, 1.6), (-80, 1.1), (-130, 0.9)])):
	line("Scarf", INK, srf, pts, 0.007, 0.003, "UpperChest")
for side, sgn in SIDES:
	name = "ScarfTail_" + side[0]
	n = 10
	pts = [tail_curve(sgn, i / n) for i in range(n + 1)]
	wd = [0.07, 0.085, 0.1, 0.112, 0.122, 0.128, 0.13, 0.126, 0.11, 0.07, 0.004]
	ws = [chain_weight(name, i / n) for i in range(n + 1)]
	across = Vector((0.8 * sgn, 0, -0.6))
	ribbon("ScarfTail", SCARF, pts, wd, across, ws, Vector((-0.6 * sgn, 0, -0.8)), tip=(GLOW, 8))
	# Sheet: a green burning edge and two streaks licking up from the tip.
	face_out = Vector((0.6 * sgn, 0, 0.8))
	for lo, off, w in ((4, 0.46, 0.016), (6, 0.12, 0.02), (6, -0.3, 0.016)):
		for flip in (1.0, -1.0):
			strip = [pts[i] + across * wd[i] * off + face_out * (0.003 if flip > 0 else -0.007) for i in range(lo, 9)]
			sw = [w * (0.15 + 0.85 * k / (len(strip) - 1)) for k in range(len(strip))]
			v = [q for p, s in zip(strip, sw) for q in (p - across * s * 0.5, p + across * s * 0.5)]
			f = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(strip) - 1)]
			add("ScarfTail", GLOW, v, outward(v, f, lambda _c, s=flip: face_out * s), [ws[i] for i in range(lo, 9) for _k in (0, 1)])

# ---- winged chest plate: three layers, each with a lit lip, green veins on the top one ------------------------------
keel = lambda base, ridge: (lambda u, v: base + ridge * max(0.0, math.sin(math.radians(u))) ** 10)
UPPER = [(90, 1.385), (62, 1.418), (30, 1.42), (10, 1.375), (16, 1.312), (44, 1.33), (64, 1.292), (90, 1.255)]
MIDDLE = [(90, 1.285), (64, 1.32), (36, 1.345), (8, 1.335), (2, 1.262), (18, 1.236), (34, 1.262), (62, 1.218), (90, 1.172)]
FANG = [(62, 1.245), (34, 1.285), (6, 1.27), (4, 1.205), (24, 1.19), (40, 1.212), (56, 1.168)]
for poly, h in ((FANG, keel(0.014, 0.0)), (MIDDLE, keel(0.024, 0.012)), (UPPER, keel(0.036, 0.016))):
	for mirror in (False, True):
		p = [(180 - u if mirror else u, Y(v)) for u, v in poly]
		plate("Chest", PLATE, EDGE, trunk_surf, p, "UpperChest" if poly is UPPER else "Chest", 0.0, h, 0.009, 0.007)
for mirror in (False, True):
	m = lambda pts: [(180 - u if mirror else u, Y(v)) for u, v in pts]
	h = lambda u, v: keel(0.036, 0.016)(u, v) + 0.0012
	line("Chest", GLOW, trunk_surf, m([(20, 1.405), (40, 1.372), (62, 1.348), (80, 1.31)]), 0.011, h, "UpperChest")
	line("Chest", GLOW, trunk_surf, m([(62, 1.348), (60, 1.405)]), 0.008, h, "UpperChest")
	line("Chest", GLOW, trunk_surf, m([(40, 1.372), (22, 1.335)]), 0.008, h, "UpperChest")
	line("Chest", INK, trunk_surf, m([(84, 1.375), (66, 1.362), (58, 1.33)]), 0.005, h, "UpperChest")
line("Chest", GLOW, trunk_surf, [(118, Y(1.262)), (104, Y(1.225)), (92, Y(1.195))], 0.01, lambda u, v: keel(0.024, 0.012)(u, v) + 0.0012, "Chest")
# back: one plate between the shoulder blades, a spine ridge below
for mirror in (False, True):
	p = [(-180 - u if mirror else u, Y(v)) for u, v in [(-90, 1.40), (-60, 1.41), (-30, 1.39), (-24, 1.31), (-58, 1.27), (-90, 1.2)]]
	plate("Back", PLATE, EDGE, trunk_surf, p, "UpperChest", 0.0, 0.022, 0.009, 0.007)
# ribbed suit: ink seams down the belly and flanks
for u in (18, 40, 58, 74, 106, 122, 140, 162, -30, -60, -120, -150):
	line("Seams", INK, trunk_surf, [(u, Y(1.06)), (u, Y(1.12)), (u, Y(1.2))], 0.0045, 0.004, "Spine", taper=False)

# ---- arms: seams, strap, wrapped forearm, winged vambrace, half gloves -----------------------------------------------
for side, sgn in SIDES:
	ua = upper_arm(side)
	for u in (0, 45, 90, 150):
		line("Seams", INK, ua, [(u, 0.12), (u, 0.5), (u, 0.92)], 0.004, 0.003, side + "UpperArm", taper=False)
	band("Strap", WRAP, ua, lambda u: 0.52, 0.03, 0.006, side + "UpperArm", 10, 0.002, False)
	fa = forearm(side)
	wraps("Wraps", WRAP, fa, 0.12, 0.98, 7, 0.005, side + "LowerArm", 8, 0.006)
	plate("Vambrace", PLATE, EDGE, fa, [(-72, 0.3), (-66, 0.1), (-28, -0.02), (0, -0.2), (28, -0.02), (66, 0.1), (72, 0.3), (50, 0.5), (0, 0.62), (-50, 0.5)],
		side + "LowerArm", 0.006, lambda u, v: 0.026 + 0.012 * max(0.0, 0.3 - v), 0.008, 0.006)
	plate("Vambrace", PLATE, EDGE, fa, [(-62, 0.5), (0, 0.56), (62, 0.5), (74, 0.78), (46, 0.98), (0, 1.06), (-46, 0.98), (-74, 0.78)], side + "LowerArm", 0.006, 0.019, 0.007, 0.006)
	hd, mp = B[side + "Hand"], B[side + "MiddleProximal"]
	palm = limb(hd, mp, 0.031, 0.036, UP, FRONT, 1.2)
	shell("Glove", WRAP, palm, steps(0, 360, 10), [-0.1, 0.4, 0.85], 0.0, side + "Hand", 0.0)
	plate("Vambrace", PLATE, EDGE, palm, [(-50, 0.0), (0, -0.05), (50, 0.0), (42, 0.62), (0, 0.78), (-42, 0.62)], side + "Hand", 0.0, 0.012, 0.006, 0.005)

# ---- waist: crossed sash, hip plates, torn half-skirt -----------------------------------------------------------------
band("Sash", WRAP, trunk_surf, lambda u: Y(1.035) + 0.012 * math.sin(math.radians(u * 2)), 0.05, 0.02, "Spine", 20, 0.008)
band("Sash", CLOTH, trunk_surf, lambda u: Y(0.985) + 0.03 * math.cos(math.radians(u)), 0.052, 0.026, "Hips", 20, 0.009)
band("Sash", WRAP, trunk_surf, lambda u: Y(0.975) - 0.035 * math.cos(math.radians(u)), 0.036, 0.032, "Hips", 20, 0.006)
for name, deg, span in SKIRT:
	skirt("Skirt", CLOTH, name, deg, span, SKIRT_TOP, SKIRT_HEM, skirt_flare, 8, 4, 0.1, lift=0.012 if name.endswith("B") else 0.02)
for side, sgn in SIDES:
	th = thigh(side, 0.05)
	plate("Tasset", PLATE, EDGE, th, [(30, 0.2), (118, 0.22), (122, 0.42), (78, 0.56), (28, 0.44)], side + "UpperLeg", None, 0.004, 0.009, 0.008)
	plate("Tasset", PLATE, EDGE, th, [(22, -0.08), (112, -0.1), (128, 0.18), (80, 0.31), (20, 0.24)], side + "UpperLeg", 0.0, 0.018, 0.009, 0.008)
	if side == "Right":
		band("Strap", WRAP, thigh(side), lambda u: 0.62, 0.026, 0.008, side + "UpperLeg", 12, 0.002, False)

# ---- tall plated boots -------------------------------------------------------------------------------------------------
for side, sgn in SIDES:
	sh = shin(side, 0.0, 0.0, 1.0, 0.9)
	calf = lambda t: 0.012 + 0.016 * math.sin(math.pi * min(1.0, max(0.0, t * 1.1)))
	shell("Greave", PLATE, sh, steps(-180, 180, 12), [0.05, 0.3, 0.55, 0.8, 0.98], lambda u, v: calf(v), side + "LowerLeg", 0.0)
	plate("Greave", PLATE, EDGE, sh, [(-52, 0.3), (0, 0.38), (52, 0.3), (58, 0.62), (34, 0.9), (0, 0.98), (-34, 0.9), (-58, 0.62)], side + "LowerLeg", None,
		lambda u, v: calf(v) + 0.012 + 0.012 * math.cos(math.radians(u)) ** 6, 0.008, 0.008)
	plate("Knee", PLATE, EDGE, sh, [(-74, 0.1), (-58, -0.02), (-26, -0.06), (0, -0.2), (26, -0.06), (58, -0.02), (74, 0.1), (48, 0.24), (0, 0.4), (-48, 0.24)], side + "LowerLeg", 0.0,
		lambda u, v: 0.036 + 0.018 * math.cos(math.radians(u)) ** 6, 0.01, 0.009)
	band("Greave", PLATE, sh, lambda u: 0.86 + 0.03 * math.cos(math.radians(u)), 0.05, 0.02, side + "LowerLeg", 12, 0.004, False)
	cone("Boot_" + side, EDGE, B[side + "Foot"] + Vector((0, 0.0, -0.045)), Vector((0.12 * sgn, 0.75, -0.6)), 0.1, 0.014, side + "Foot", 4)
	boot(PLATE, PLATE, side, 0.05, 0.02, 0.022, 0.03)

# ---- hair: swept up, back and to his left; a long fringe over the right eye ---------------------------------------------
cap(HAIR)


def swept(p, d, keep=0.3):
	"""Eye pass: a strand that starts beside the head runs up/back instead of out (sheet: a narrow head from the front)."""
	x = p.x - SKULL_C.x
	keep = keep + 0.25 if x > 0 else keep # his left keeps more of the sweep
	k = min(1.0, abs(x) / (SKULL_R.x * 0.6))
	return Vector((d.x * (1.0 - (1.0 - keep) * k), d.y, d.z)) if d.x * x > 0 else d


# crown and back: big wedges combed back and to his left; lower rows lie closer to the neck
for el, count, ln, wd in ((70, 6, 0.15, 0.046), (46, 9, 0.17, 0.044), (20, 8, 0.13, 0.04), (-8, 6, 0.1, 0.032)):
	for k in range(count):
		az = ((165 if el > 30 else 192) + (210 if el > 30 else 156) * k / (count - 1) if el < 60 else 60 * k) + random.uniform(-8, 8)
		p = skull(az, el + random.uniform(-5, 5), -0.01)
		out = (p - SKULL_C).normalized()
		low = max(0.0, min(1.0, (46 - el) / 54.0))
		comb = Vector((0.2, 0.55, -0.75)).lerp(Vector((0.05, -0.55, -0.6)), low)
		lock(HAIR, p, swept(p, out * 0.4 + comb), ln * random.uniform(0.85, 1.2), wd, Vector((0.03, 0.12 * (1.0 - low), -0.12)))
# from the forehead line up and over, so the hair starts at strands and not at an edge
for k in range(9):
	az = 50 + 11 * k
	p = skull(az, 25 + random.uniform(-2, 3), -0.004)
	lean = 0.3 if az < 105 else -0.45
	lock(HAIR, p, swept(p, Vector((lean, 0.85, 0.3)), 0.3), random.uniform(0.13, 0.17), 0.034, Vector((lean * 0.1, 0.05, -0.55)))
# two flicks out over the right temple, one on the left (sheet)
for az, el, d, ln, wd in ((146, 40, (-0.5, 0.7, -0.05), 0.12, 0.028), (158, 30, (-0.25, 0.2, -0.6), 0.1, 0.026), (32, 44, (0.6, 0.8, -0.3), 0.16, 0.036), (14, 24, (0.42, 0.5, -0.5), 0.1, 0.026)):
	lock(HAIR, skull(az, el, -0.004), Vector(d), ln, wd, Vector((0.0, 0.0, -0.15)))
# the long fringe over the right eye, one strand down between the eyes, short sideburns
for az, el, d, ln, wd in ((94, 34, (-0.05, -0.5, 0.6), 0.12, 0.018), (106, 34, (-0.28, -0.6, 0.55), 0.16, 0.027), (118, 32, (-0.26, -0.7, 0.45), 0.18, 0.03), (131, 28, (-0.14, -0.85, 0.3), 0.17, 0.025),
		(158, 4, (0.0, -1.0, 0.1), 0.09, 0.016), (22, 4, (0.0, -1.0, 0.1), 0.08, 0.014)):
	lock(HAIR, skull(az, el, 0.004), Vector(d), ln, wd, Vector((0.06, -0.35, -0.2)))

finish()
