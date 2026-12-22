# Block H: 04 Dromak, the Burial King (docs/roster/04_dromak.png). Shared builders: roster_parts.py.
# The heavyweight: tomb-stone gauntlets as thick as his thighs with gold runes, a slab breastplate hung on ropes over a
# ragged sleeveless vest, stone hip slabs, a torn skirt, wrapped shins, a shaved head with a short crest.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_parts import *

STONE = mat("Slab_Stone", "stone")
EDGE = mat("SlabLip_Stone", "stone_lip")
DARK = mat("SlabSide_Stone", "stone_dark")
VEST = mat("Vest_Cloth", "vest")
SKIRT = mat("Skirt_Cloth", "skirt")
APRON = mat("Apron_Hide", "apron")
SASH = mat("Sash_Cloth", "sash")
ROPE = mat("Rope_Cloth", "rope")
LEATHER = mat("Wrap_Leather", "leather")
GOLD = mat("Rune_Glow", "accent")
INK = mat("Gap_Ink", "ink_gap")
HAIR = mat("Crest_HAIR", "hair")
SHAVE = mat("Shave_Cloth", "shave")
SCAR = mat("Face_Scar", "scar")
N = B["Neck"]

SK_TOP, SK_HEM = Y(0.97), Y(0.5)
SKIRTS = (("CoatSkirt_F", 90.0, 76.0), ("CoatSkirt_L", 6.0, 104.0), ("CoatSkirt_B", -90.0, 100.0), ("CoatSkirt_R", 174.0, 104.0))
flare = lambda t: 1.02 + 0.36 * t
begin({n: ("Hips", skirt_chain(d, SK_TOP, SK_HEM, flare)) for n, d, _s in SKIRTS})

# ---- vest: a high collar and ragged shoulder caps; dark under the stone so the gaps read as ink ---------------------------
shell("Vest", VEST, trunk_surf, steps(0, 360, 20), [Y(v) for v in (1.0, 1.08, 1.16, 1.25, 1.34, 1.405)], 0.004, "Chest", 0.0, True)
shell("Vest", INK, trunk_surf, steps(-10, 190, 14), [Y(1.17), Y(1.26), Y(1.36), Y(1.42)], 0.008, "Chest", 0.0)
drape("Vest", VEST, [(N.y - 0.085, 0.19, 0.142, N.z + 0.018, 0.05), (N.y - 0.045, 0.17, 0.138, N.z + 0.018, 0.05), (N.y + 0.004, 0.13, 0.124, N.z + 0.012, 0.045),
	(N.y + 0.034, 0.104, 0.106, N.z + 0.004, 0.04)], "UpperChest", folds=0.009)
for side, sgn in SIDES:
	ua = upper_arm(side, 0.0, -0.32, 0.3)
	us = steps(-100, 100, 10)
	vs, fs = [ua(u, v, 0.012) for v in (0.0, 0.5) for u in us], []
	fs = [(c, c + 1, 12 + c, 11 + c) for c in range(10)]
	add("Vest", VEST, vs, outward(vs, fs, lambda c, s=side: c - B[s + "UpperArm"]), side + "Shoulder")
	for c in range(10):  # torn threads over the bare shoulder
		tip = ua((us[c] + us[c + 1]) * 0.5, random.uniform(0.7, 1.0), 0.02)
		tri = [vs[11 + c], vs[12 + c], tip]
		add("Vest", VEST, tri, outward(tri, [(0, 1, 2)], lambda q, s=side: q - B[s + "UpperArm"]), side + "Shoulder")

# ---- breastplate: two pectoral slabs over three lower ones, one gold vein ----------------------------------------------------
keel = lambda base, ridge: (lambda u, v: base + ridge * max(0.0, math.sin(math.radians(u))) ** 4)
top_h, low_h = keel(0.05, 0.012), keel(0.036, 0.01)
for mirror in (False, True):
	m = lambda pts: [(180 - u if mirror else u, Y(v)) for u, v in pts]
	plate("Slab", STONE, EDGE, trunk_surf, m([(88.5, 1.385), (70, 1.41), (36, 1.415), (16, 1.37), (14, 1.31), (36, 1.272), (68, 1.268), (88.5, 1.3)]), "UpperChest", 0.0, top_h, 0.013, 0.012)
	plate("Slab", STONE, EDGE, trunk_surf, m([(64, 1.262), (34, 1.266), (12, 1.3), (6, 1.25), (16, 1.19), (40, 1.185), (62, 1.215)]), "Chest", 0.0, low_h, 0.011, 0.01)
	line("Slab", INK, trunk_surf, m([(84, 1.33), (66, 1.345), (56, 1.318), (40, 1.335), (26, 1.31)]), 0.005, lambda u, v: top_h(u, v) + 0.0012, "UpperChest")
	line("Slab", INK, trunk_surf, m([(56, 1.318), (50, 1.28)]), 0.005, lambda u, v: top_h(u, v) + 0.0012, "UpperChest")
	line("Slab", GOLD, trunk_surf, m([(46, 1.255), (38, 1.235), (42, 1.215), (30, 1.19)]), 0.01, lambda u, v: low_h(u, v) + 0.0012, "Chest")
	band_pts = m([(14, 1.225), (-14, 1.215), (-40, 1.225), (-64, 1.23)])
	line("Straps", LEATHER, trunk_surf, band_pts, 0.036, 0.03, "Chest", taper=False)
plate("Slab", STONE, EDGE, trunk_surf, [(118, Y(1.262)), (90, Y(1.29)), (62, Y(1.262)), (66, Y(1.226)), (90, Y(1.238)), (114, Y(1.226))], "Chest", 0.0, low_h, 0.01, 0.009)
line("Slab", GOLD, trunk_surf, [(38, Y(1.405)), (46, Y(1.375)), (64, Y(1.35)), (70, Y(1.31)), (78, Y(1.275))], 0.013, lambda u, v: top_h(u, v) + 0.0014, "UpperChest")
tiles("BackSlab", STONE, EDGE, trunk_surf, [-150, -110, -70, -30], [Y(1.18), Y(1.29), Y(1.4)], "UpperChest", 0.04, 0.01, 0.14, 0.006, True, 0.011)
# shoulder yokes on knotted rope
for side, sgn in SIDES:
	at = Vector((0.112 * sgn, N.y - 0.02, N.z + 0.02))
	rock("Yoke", STONE, at, [Vector((0.042, -0.012 * sgn, 0)), Vector((0.004 * sgn, 0.022, 0)), Vector((0, -0.012, 0.085))], "UpperChest", 0.25, 0.05)
	for dx in (-0.012, 0.012):
		a = at + Vector((dx, -0.004, 0.08))
		b = trunk_surf(62 if sgn > 0 else 118, Y(1.385), 0.066) + Vector((dx, 0, 0))
		add_dir = (b - a)
		s = limb(a, b, 0.009, 0.009, FRONT, Vector((1, 0, 0)))
		shell("Yoke", ROPE, s, steps(0, 360, 6), [-0.05, 1.05], 0.0, "UpperChest", 0.0)

# ---- arms: strapped biceps, the tomb gauntlets, stone knuckles -----------------------------------------------------------------
for side, sgn in SIDES:
	wraps("ArmStrap", LEATHER, upper_arm(side), 0.58, 0.8, 2, 0.004, side + "UpperArm", 12, 0.008)
	la, hd = B[side + "LowerArm"], B[side + "Hand"]
	ax = (hd - la).normalized()
	ln = (hd - la).length
	up = (UP - ax * UP.dot(ax)).normalized()
	fr = (FRONT - ax * FRONT.dot(ax) - up * FRONT.dot(up)).normalized()
	bone = side + "LowerArm"
	mid = la + ax * ln * 0.46
	# the inner half: a rough block round the forearm; the outer half: a taller dressed slab that carries the runes
	rock("Gauntlet", DARK, mid - up * 0.012 + ax * 0.012, [ax * ln * 0.5, up * 0.078, fr * 0.09], bone, 0.24, 0.05)
	rock("Gauntlet", STONE, mid + up * 0.072 - ax * 0.018, [ax * ln * 0.66, up * 0.04, fr * 0.1], bone, 0.2, 0.0)
	rock("Gauntlet", STONE, mid + fr * 0.088 - up * 0.004 - ax * 0.02, [ax * ln * 0.42, up * 0.06, fr * 0.026], bone, 0.26, 0.04)
	top = mid + up * 0.1125 - ax * 0.018
	# local frame of the slab's outer face: a = across (front +), t = along the arm (elbow -)
	surf = lambda a, t, h: top + fr * a + ax * t + up * h
	surf.metric = lambda _u, _v: (1.0, 1.0)
	L = ln * 0.66
	# dressed faces: bevelled slabs whose lit lips draw the blocks' edges (Ink Comic paints plain stone black)
	slab = lambda w, a, b, c: [(-w, a + c), (-w + c, a), (w - c, a), (w, a + c), (w, b - c), (w - c, b), (-w + c, b), (-w, b - c)]
	plate("Gauntlet", STONE, EDGE, surf, slab(0.094, -L * 0.95, L * 0.95, 0.026), bone, -0.012, 0.004, 0.009, 0.008)
	dia = lambda c, r: [(0, c - r), (r * 0.72, c), (0, c + r), (-r * 0.72, c), (0, c - r)]
	for pts in (dia(-L * 0.42, 0.042), dia(-L * 0.42, 0.016), dia(L * 0.06, 0.036), [(0, L * 0.06 + 0.036), (0.034, L * 0.42), (0.034, L * 0.66)], [(0, L * 0.06 + 0.036), (-0.034, L * 0.42), (-0.034, L * 0.66)],
			[(0.058, -L * 0.2), (0.058, L * 0.62)], [(-0.058, -L * 0.2), (-0.058, L * 0.62)]):
		line("Rune", GOLD, surf, pts, 0.0085, 0.0056, bone, taper=False)
	for pts in ([(0.085, -L * 0.75), (0.05, -L * 0.6), (0.07, -L * 0.42)], [(-0.09, L * 0.1), (-0.07, L * 0.3), (-0.088, L * 0.5)], [(0.02, L * 0.88), (0.03, L * 0.74), (0.075, L * 0.7)]):
		line("Rune", INK, surf, pts, 0.006, 0.0056, bone)
	front = lambda a, t, h: mid + fr * (0.116 + h) + up * a + ax * (t - 0.02)
	front.metric = lambda _u, _v: (1.0, 1.0)
	plate("Gauntlet", STONE, EDGE, front, slab(0.056, -L * 0.6, L * 0.6, 0.02), bone, -0.014, 0.004, 0.008, 0.007)
	for pts in ([(0.05, -L * 0.3), (0.01, -L * 0.12), (0.02, L * 0.12), (-0.03, L * 0.34)], [(0.01, -L * 0.12), (-0.04, -L * 0.2)]):
		line("Rune", INK, front, pts, 0.006, 0.0056, bone)
	line("Rune", GOLD, front, [(0.045, L * 0.12), (0.02, L * 0.26), (0.035, L * 0.44)], 0.01, 0.0056, bone)
	for t in (0.12, 0.8):
		vv = []
		for u in steps(0, 360, 12):  # follows the block's rounded-square section
			a = math.radians(u)
			k = 1.0 / max(abs(math.cos(a)) / 0.12, abs(math.sin(a)) / 0.118) * 0.93
			for dt in (0.0, 0.085):
				vv.append(la + ax * ln * (t + dt + 0.05 * math.sin(a)) + up * math.cos(a) * k + fr * math.sin(a) * k)
		ff = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(12)]
		add("GauntletStrap", LEATHER, vv, outward(vv, ff, lambda c: (c - la) - ax * (c - la).dot(ax)), bone)
	# the inner and rear faces too: the guard turns them to the camera
	for origin, across, away, w in ((mid - up * 0.09, fr, -up, 0.074), (mid - fr * 0.09, up, -fr, 0.066)):
		face = lambda a, t, h, o=origin, c=across, n=away: o + c * a + ax * (t + 0.012) + n * h
		face.metric = lambda _u, _v: (1.0, 1.0)
		plate("Gauntlet", DARK, EDGE, face, slab(w, -ln * 0.42, ln * 0.42, 0.024), bone, -0.014, 0.005, 0.009, 0.008)
		line("Rune", INK, face, [(w * 0.5, -ln * 0.4), (w * 0.1, -ln * 0.18), (w * 0.4, ln * 0.05), (-w * 0.2, ln * 0.26)], 0.006, 0.0066, bone)
	mp = B[side + "MiddleProximal"]
	hx = (mp - hd)
	rock("Fist", STONE, hd + hx * 0.5 + up * 0.016, [hx.normalized() * 0.062, up * 0.054, fr * 0.074], side + "Hand", 0.22, 0.03)
	hand = lambda a, t, h: hd + hx * 0.5 + up * (0.072 + h) + fr * a + hx.normalized() * t
	hand.metric = lambda _u, _v: (1.0, 1.0)
	plate("Fist", STONE, EDGE, hand, slab(0.064, -0.05, 0.054, 0.018), side + "Hand", -0.014, 0.002, 0.008, 0.007)
	shell("Palm", LEATHER, limb(hd, mp, 0.04, 0.045, UP, FRONT, 1.2), steps(0, 360, 10), [-0.15, 0.4, 0.85], 0.0, side + "Hand", 0.0)
	for f in ("Index", "Middle", "Ring", "Little"):
		p0, p1 = B[side + f + "Proximal"], B[side + f + "Intermediate"]
		d = (p1 - p0)
		rock("Fist", STONE, p0.lerp(p1, 0.62) + up * 0.01, [d * 0.42, up * 0.011, fr * 0.0125], side + f + "Proximal" if side + f + "Proximal" in USED_BONES else side + "Hand", 0.2, 0.0)

# ---- waist ------------------------------------------------------------------------------------------------------------------------
band("Sash", VEST, trunk_surf, lambda u: Y(1.055), 0.05, 0.014, "Spine", 20, 0.006)
band("Sash", SASH, trunk_surf, lambda u: Y(1.012) + 0.008 * math.sin(math.radians(2 * u)), 0.056, 0.022, "Hips", 20, 0.009)
band("Sash", SASH, trunk_surf, lambda u: Y(0.97) - 0.006 * math.sin(math.radians(2 * u)), 0.05, 0.026, "Hips", 20, 0.008)
band("Rope", ROPE, trunk_surf, lambda u: Y(1.005) + 0.03 * math.cos(math.radians(u)), 0.018, 0.036, "Hips", 20, 0.006)
band("Rope", ROPE, trunk_surf, lambda u: Y(0.955) - 0.022 * math.cos(math.radians(u - 30)), 0.018, 0.04, "Hips", 20, 0.006)
for i, (name, deg, span) in enumerate(SKIRTS):
	skirt("Skirt", SKIRT, name, deg, span, SK_TOP, SK_HEM, flare, 7, 4, 0.11, lift=0.014 * (i % 2))
# the stiff hide apron in front, pointed at the bottom
ap = lambda u, y: hip_point(u, y, flare((SK_TOP - y) / (SK_TOP - SK_HEM)) + 0.12)
ap_rows = [(Y(0.965), 58, 122), (Y(0.85), 60, 120), (Y(0.74), 62, 118), (Y(0.7), 80, 100)]
av = [ap(a0 + (a1 - a0) * c / 4, y) for y, a0, a1 in ap_rows for c in range(5)]
aw = [chain_weight("CoatSkirt_F", (SK_TOP - y) / (SK_TOP - SK_HEM)) for y, _a, _b in ap_rows for _c in range(5)]
two_sided("Apron", APRON, av, [(5 * r + c, 5 * r + c + 1, 5 * r + c + 6, 5 * r + c + 5) for r in range(3) for c in range(4)], aw, lambda _p: Vector((0, 0, -1)), False)
for side, sgn in SIDES:
	th = thigh(side, 0.07, 0.0, 1.0, 0.95)
	shell("HipSlab", INK, th, steps(18, 118, 5), [-0.1, 0.15, 0.42], 0.0, side + "UpperLeg", 0.006)
	tiles("HipSlab", STONE, EDGE, th, [14, 68, 122], [0.28, 0.5], side + "UpperLeg", 0.012, 0.01, 0.08, 0.002, False, 0.01)
	tiles("HipSlab", STONE, EDGE, th, [12, 68, 124], [0.08, 0.31], side + "UpperLeg", 0.022, 0.01, 0.08, 0.002, False, 0.01)
	tiles("HipSlab", STONE, EDGE, th, [10, 68, 126], [-0.14, 0.11], side + "UpperLeg", 0.032, 0.01, 0.08, 0.002, False, 0.01)
	line("HipSlab", GOLD, th, [(44, -0.12), (40, 0.0), (48, 0.09)], 0.009, 0.0355, side + "UpperLeg")
	line("HipSlab", GOLD, th, [(48, 0.12), (36, 0.2), (30, 0.29)], 0.009, 0.0255, side + "UpperLeg")

	# ---- legs ------------------------------------------------------------------------------------------------------------------
	sh = shin(side, 0.004, 0.0, 1.0, 0.86)
	wraps("LegWrap", LEATHER, sh, 0.24, 0.98, 6, 0.012, side + "LowerLeg", 10, 0.014)
	shell("KneePad", APRON, sh, steps(-140, 140, 10), [0.0, 0.18, 0.36], lambda u, v: 0.022 + 0.03 * v, side + "LowerLeg", 0.006)
	plate("Knee", STONE, EDGE, sh, [(-58, -0.12), (0, -0.2), (58, -0.12), (64, 0.04), (0, 0.12), (-64, 0.04)], side + "LowerLeg", 0.0, lambda u, v: 0.048 + 0.012 * math.cos(math.radians(u)) ** 4, 0.014, 0.012)
	plate("Knee", STONE, EDGE, sh, [(-52, 0.12), (0, 0.17), (52, 0.12), (50, 0.3), (0, 0.37), (-50, 0.3)], side + "LowerLeg", 0.0, lambda u, v: 0.044 + 0.01 * math.cos(math.radians(u)) ** 4, 0.012, 0.01)
	line("Knee", INK, sh, [(-26, -0.14), (2, -0.05), (-12, 0.07)], 0.005, lambda u, v: 0.0495 + 0.012 * math.cos(math.radians(u)) ** 4, side + "LowerLeg")
	shell("BootTop", LEATHER, sh, steps(0, 360, 12), [0.82, 0.95, 1.1], lambda u, v: 0.024, side + "LowerLeg", 0.0)
	plate("BootTop", STONE, EDGE, sh, [(-60, 0.8), (0, 0.76), (60, 0.8), (56, 1.0), (0, 1.05), (-56, 1.0)], side + "LowerLeg", 0.0, 0.04, 0.009, 0.008)
	boot(LEATHER, STONE, side, 0.062, 0.004, 0.042)

# ---- head: shaved sides, a short swept crest, scars --------------------------------------------------------------------------------
cap(SHAVE, lambda d: hairline(d, -0.42, 0.34), -0.003)
for k in range(13):  # a low strip from the forehead line over the crown to the nape, combed back
	t = k / 12
	arc = 33 + 176 * t  # degrees over the head in the middle plane: 0 = straight ahead, 90 = crown
	az, el = (90, arc) if arc < 90 else (270, 180 - arc)
	if el < -6:
		continue
	for off in (-1, 0, 1):
		p = skull(az, el, -0.006) + Vector((0.019 * off, -0.003 * abs(off), 0))
		out = (p - SKULL_C).normalized()
		lean = out * 0.75 + Vector((0.14 * off, 0.12, -0.75 if t > 0.12 else -0.25))
		lock(HAIR, p, lean, (0.066 - 0.016 * abs(off) - 0.02 * t) * random.uniform(0.9, 1.15), 0.026, Vector((0.0, 0.05, -0.25)), flat=0.8)
lock(HAIR, skull(96, 34, 0.0), Vector((-0.25, 0.1, 1.0)), 0.05, 0.011, Vector((-0.1, -0.7, 0)))
le, re = B["LeftEye"], B["RightEye"]
face_mark(SCAR, [((re.x - 0.002, re.y + 0.052), (re.x + 0.014, re.y + 0.022)), ((le.x + 0.012, le.y + 0.056), (le.x + 0.02, le.y + 0.03)), ((le.x + 0.02, le.y - 0.02), (le.x + 0.008, le.y - 0.048))], 0.0026)

finish()
