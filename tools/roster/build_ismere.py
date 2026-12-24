# Slot 15: Ismere, the Pale Moth. An original fighter on the CC0 sample body she replaces (docs/roster has no sheet: the design is
# this file). Kept from the sample girl the user pointed at: white hair, long ears, red eyes, dark clothes. New: a grown woman's
# build, a plaited tail over one shoulder, feathered combs, a high-necked riding coat over trousers and two moth-wing capes.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_wear import *

CLOTH = mat("Coat_Cloth", "cloth")
DEEP = mat("Lining_Cloth", "deep")
WING = mat("Wing_Cloth", "wing")
WEDGE = mat("WingEdge_Cloth", "wing_edge")
SASH = mat("Sash_Cloth", "sash")
PLATE = mat("Plate_Steel", "plate")
EDGE = mat("PlateLip_Steel", "plate_lip")
BONE = mat("Button_Bone", "accent")
INK = mat("Seam_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
N = B["Neck"]

TOP, HEM = Y(1.02), Y(0.5)
flare = lambda t: 1.0 + 0.5 * t
PANELS = (("CoatSkirt_L", 20.0, 100.0), ("CoatSkirt_B", -90.0, 120.0), ("CoatSkirt_R", 160.0, 100.0))
chains = {n: ("Hips", skirt_chain(d, TOP, HEM, flare)) for n, d, _s in PANELS}


def wing_at(sgn, u, t):
	"""One wing: u 0 = near the spine, 1 = over the shoulder; t 0 = shoulder line, 1 = hem. A rounded moth wing, longer behind."""
	a = math.radians(-96 + 112 * u)
	ln = (0.62 - 0.2 * u) * (1.0 - 0.1 * math.cos(6.0 * u))
	r = 0.1 + 0.105 * u + 0.12 * t
	y = Y(1.43) + 0.03 * math.sin(math.pi * u) - ln * t
	return Vector((sgn * (0.012 + math.cos(a) * r * 1.0), y, -0.015 + math.sin(a) * (0.105 + 0.12 * t)))


for side, sgn in SIDES:
	for k, u in (("A", 0.15), ("B", 0.8)):
		chains["Wing%s_%s" % (k, side[0])] = ("UpperChest", [wing_at(sgn, u, i / 3) for i in range(4)])
chains["Braid"] = ("Head", [SKULL_C + Vector((-0.07, -0.05, -0.07)), Vector((-0.105, N.y + 0.0, -0.045)), Vector((-0.115, N.y - 0.1, 0.09)), Vector((-0.1, N.y - 0.24, 0.13)), Vector((-0.095, N.y - 0.38, 0.13))])
begin(chains)

# ---- coat: high collar, laced front, sash ---------------------------------------------------------------------------
shell("Coat", CLOTH, trunk_surf, steps(-180, 180, 20), [Y(v) for v in (1.0, 1.08, 1.15, 1.22, 1.29, 1.36, 1.42)], 0.012, "Spine", 0.0, True)
drape("Collar", CLOTH, [(N.y - 0.045, 0.125, 0.105, N.z + 0.02, 0.03), (N.y + 0.0, 0.082, 0.078, N.z + 0.016, 0.02), (N.y + 0.052, 0.078, 0.076, N.z + 0.014, 0.012)], "UpperChest", folds=0.002)
for y0, w in ((1.385, 46), (1.33, 42), (1.275, 36), (1.22, 32), (1.165, 30)):
	line("Lace", BONE, trunk_surf, [(90 - w * 0.5, Y(y0)), (90, Y(y0 - 0.012)), (90 + w * 0.5, Y(y0))], 0.007, 0.016, "Chest", taper=True)
line("Lace", INK, trunk_surf, [(90, Y(1.41)), (90, Y(1.25)), (90, Y(1.1))], 0.005, 0.0145, "Chest", taper=False)
for u in (52, 128, -52, -128):
	line("Seams", INK, trunk_surf, [(u, Y(1.4)), (u + (6 if u > 90 or u < -90 else -6), Y(1.2)), (u, Y(1.06))], 0.0045, 0.0145, "Chest")
band("Sash", SASH, trunk_surf, lambda u: Y(1.045) + 0.01 * math.sin(math.radians(u * 2 + 40)), 0.06, 0.019, "Spine", 20, 0.007)
band("Sash", SASH, trunk_surf, lambda u: Y(1.03) - 0.012 * math.cos(math.radians(u - 30)), 0.028, 0.026, "Spine", 20, 0.005)
plate("Buckle", PLATE, BONE, trunk_surf, [(76, Y(1.075)), (90, Y(1.105)), (104, Y(1.075)), (90, Y(1.035))], "Spine", 0.0, 0.034, 0.007, 0.006)
for name, deg, span in PANELS:
	skirt("Skirt", CLOTH, name, deg, span, TOP, HEM, flare, 8, 5, 0.03, trim=(WEDGE, 0.03), lift=0.014 if name.endswith("B") else 0.022)

# ---- moth wings: ivory outside with a dark eye spot, dark lining ------------------------------------------------------
for side, sgn in SIDES:
	at = lambda u, t, s=sgn: wing_at(s, u, t)
	pair = [(0.15, "WingA_" + side[0]), (0.8, "WingB_" + side[0])]
	sheet("Wing", WING, DEEP, at, pair, 9, 6, 0.05, trim=(WEDGE, 1))
	out = lambda u, t, h, s=sgn: wing_at(s, u, t) + Vector((wing_at(s, u, t).x, 0, wing_at(s, u, t).z)).normalized() * h
	for rad, m, h in ((1.0, WEDGE, 0.006), (0.62, BONE, 0.009), (0.32, INK, 0.012)):
		ring = [(0.45 + 0.16 * rad * math.cos(2 * math.pi * k / 10), 0.62 + 0.13 * rad * math.sin(2 * math.pi * k / 10)) for k in range(10)]
		v = [out(u, t, h) for u, t in ring]
		w = [chain_weight("WingB_" + side[0], 0.62)] * 10
		add("WingSpot", m, v, outward(v, [tuple(range(10))], lambda c: Vector((c.x, 0, c.z))), w)
	for u in (0.2, 0.45, 0.72):
		v = [out(u + d, t, 0.005) for t in (0.04, 0.24, 0.44) for d in (-0.012, 0.012)]
		w = [chain_weight("WingA_" + side[0] if u < 0.4 else "WingB_" + side[0], t) for t in (0.04, 0.24, 0.44) for _ in (0, 1)]
		add("WingVein", WEDGE, v, outward(v, [(0, 1, 3, 2), (2, 3, 5, 4)], lambda c: Vector((c.x, 0, c.z))), w)
	pauldron(side, PLATE, EDGE, [(-0.12, 0.2, 62, 0.036, 0.05), (0.14, 0.36, 54, 0.026, 0.05)])
	cone("Clasp", BONE, Vector((0.075 * sgn, Y(1.425), 0.075)), Vector((0.4 * sgn, -0.3, 1)), 0.02, 0.018, "UpperChest", 6)
	# feathered combs: a stem and barbs, swept back over each ear
	root = skull(90 - 58 * sgn, 38, 0.004)
	d = Vector((0.5 * sgn, 0.85, -0.55)).normalized()
	cone("Comb", WEDGE, root, d, 0.17, 0.007, "Head", 4)
	for k in range(6):
		for s in (1.0, -1.0):
			feather(BONE, root + d * (0.035 + 0.02 * k), d + Vector((0.55 * s, 0.05, 0.45 * s)), 0.05 * (1.0 - 0.09 * k), 0.007, "Head", Vector((0, 0.3, 1)), "Comb")

bracers(PLATE, EDGE, DEEP, 0.12, 5)
legs(PLATE, EDGE, INK, point=0.035)
for side, sgn in SIDES:
	th = thigh(side)
	shell("Trouser", DEEP, th, steps(0, 360, 12), [0.0, 0.35, 0.7, 1.0], lambda u, v: 0.02 + 0.012 * math.sin(math.pi * v), side + "UpperLeg", 0.0, True)

# ---- hair: a parted fringe, chin-length sides cut on a slant, everything else in one plait -------------------------------
cap(HAIR)
for az, el, d, ln, wd in ((74, 36, (0.5, -0.45, 0.5), 0.12, 0.028), (62, 32, (0.5, -0.7, 0.35), 0.14, 0.028), (92, 37, (0.12, -0.55, 0.6), 0.09, 0.02), (106, 36, (-0.3, -0.55, 0.55), 0.12, 0.026), (120, 33, (-0.4, -0.75, 0.35), 0.15, 0.028)):
	lock(HAIR, skull(az, el, 0.003), Vector(d), ln, wd, Vector((0.0, -0.25, -0.12)))
for sgn, ln in ((1.0, 0.2), (-1.0, 0.15)):
	for k, az in enumerate((48, 36, 24)):
		lock(HAIR, skull(90 - (90 - az) * sgn, 24 - 5 * k, 0.004), Vector((0.12 * sgn, -1.0, 0.12 - 0.06 * k)), ln - 0.02 * k, 0.024, Vector((-0.1 * sgn, 0.0, 0.05)))
for el, count, ln in ((62, 7, 0.13), (34, 8, 0.14), (6, 8, 0.12), (-20, 6, 0.09)):
	for k in range(count):
		az = 188 + 164 * k / (count - 1) + random.uniform(-6, 6)
		p = skull(az, el, 0.0)
		lock(HAIR, p, Vector((-0.25 - p.x * 1.5, -0.8, -0.25 + 0.2 * (p.z < -0.05))), ln, 0.036, Vector((-0.05, -0.1, 0.15)))
# the plait: crossing lobes down the chain
_p, pts = chains["Braid"]
for k in range(13):
	t = k / 13
	x = t * 4
	i = min(3, int(x))
	c = pts[i].lerp(pts[i + 1], x - i)
	dd = (pts[i + 1] - pts[i]).normalized()
	s = 1.0 if k % 2 else -1.0
	wd = 0.036 * (1.0 - 0.35 * t)
	a = dd.cross(FRONT if abs(dd.z) < 0.8 else UP).normalized()
	b = dd.cross(a)
	v = [c - dd * 0.04 + a * wd * 0.9 * s, c + b * wd + a * wd * 0.4 * s, c + dd * 0.05 - a * wd * 0.6 * s, c - b * wd + a * wd * 0.4 * s, c + a * wd * 1.25 * s]
	add("Braid", HAIR, v, outward(v, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (0, 3, 2, 1)], lambda q: q - c), [chain_weight("Braid", t)] * 5)
tail = pts[-1]
band_c = [chain_weight("Braid", 1.0)]
v = [tail + Vector((0.018 * math.cos(k * 1.257), 0.02, 0.018 * math.sin(k * 1.257))) for k in range(5)] + [tail + Vector((0, -0.09, 0))]
add("BraidTip", SASH, v, outward(v, [(k, (k + 1) % 5, 5) for k in range(5)], lambda q: q - tail), band_c * 6)
finish()
