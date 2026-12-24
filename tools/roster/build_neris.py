# Block H: 02 Neris, the Drowned Saint (docs/roster/02_neris.png). A porcelain mask with teal veins and empty eyes under a thorned
# hood, a short cape, a waist of plate lames, teal ropes with tassels, three layers of long dress with a teal hem.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_wear import *

CLOTH = mat("Dress_Cloth", "cloth")
DEEP = mat("Under_Cloth", "deep")
PANEL = mat("Panel_Cloth", "panel")
HEMM = mat("Hem_Cloth", "hem")
GLOW = mat("Rope_Cloth", "accent")
PLATE = mat("Plate_Steel", "plate")
EDGE = mat("PlateLip_Steel", "plate_lip")
WRAP = mat("Wrap_Cloth", "wrap")
MASK = mat("Mask_Bone", "mask")
INK = mat("Seam_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
N = B["Neck"]

TOP, HEM = Y(1.02), Y(0.13)
flare = lambda t: 1.02 + 1.0 * t
over = lambda t: 1.06 + 0.98 * t
HEM2 = Y(0.34)
SK = (("DressA", 90.0), ("DressB", 0.0), ("DressC", -90.0), ("DressD", 180.0))
chains = {n: ("Hips", skirt_chain(d, TOP, HEM, flare)) for n, d in SK}


def veil_at(sgn, u, t):
	"""The hood's tail down the back: u 0 = spine, 1 = beside the neck."""
	a = math.radians(-92 + 78 * u)
	r = 0.115 + 0.04 * u + 0.075 * t
	return Vector((sgn * math.cos(a) * r, SKULL_C.y - 0.03 - (0.62 - 0.16 * u) * t, SKULL_C.z - 0.0 + math.sin(a) * (0.115 + 0.06 * t)))


for side, sgn in SIDES:
	chains["Veil_%s" % side[0] + "x"] = ("UpperChest", [veil_at(sgn, 0.4, i / 3) + Vector((0, 0, 0)) for i in range(1, 4)])
begin(chains)
RING = [(0.0, "DressB"), (0.25, "DressA"), (0.5, "DressD"), (0.75, "DressC"), (1.0, "DressB")]

# ---- the dress -------------------------------------------------------------------------------------------------------------------------------
under = lambda u, t: hip_point(360.0 * u, TOP + (HEM - TOP) * t, flare(t) * (1.0 + 0.03 * t * math.sin(u * 2 * math.pi * 9)))
sheet("Under", DEEP, INK, under, RING, 24, 6, 0.0, inside=0.01)
for a0, a1, n in ((-58.0, 66.0, 9), (114.0, 238.0, 9), (238.0, 302.0, 5)):
	top_layer = lambda u, t, a0=a0, a1=a1: hip_point(a0 + (a1 - a0) * u, TOP + (HEM2 + (0.1 if a0 == 238.0 else 0.0) - TOP) * t, over(t * 0.78)) + Vector((0, 0, 0.0))
	ring = [(k / 4, RING[int(round(((a0 + (a1 - a0) * k / 4) % 360) / 90)) % 4][1]) for k in range(5)]
	sheet("Over", CLOTH, DEEP, top_layer, ring, n, 7, 0.03, trim=(GLOW, 1), inside=0.009, t_of=lambda t: t * 0.78)
for sgn in (1.0, -1.0): # the teal edges that open over the front panel
	v, w = [], []
	for i in range(9):
		t = i / 8
		for k in (0.0, 1.0):
			deg = 90.0 - sgn * (25.0 + k * (3.0 + 9.0 * t))
			v.append(hip_point(deg, TOP + (HEM2 - 0.07 * (1.0 - k) - TOP) * t, over(t * 0.78)) + Vector((0, 0, 0.007)))
			w.append(chain_weight("DressA", t * 0.78))
	add("Edge", GLOW, v, outward(v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(8)], lambda _c: FRONT), w)
for wd, m, h in ((1.0, HEMM, 0.012), (0.8, PANEL, 0.016)): # front panel, pointed
	pts = [hip_point(90, TOP - 0.05 + (Y(0.32) - TOP) * i / 7, over(i / 7 * 0.78)) + Vector((0, 0, h)) for i in range(8)]
	ribbon("Panel", m, pts, [wd * (0.13 + 0.07 * i / 6) for i in range(7)] + [0.01], Vector((1, 0, 0)), [chain_weight("DressA", i / 7 * 0.8) for i in range(8)], Vector((0, 0, -1)))

# ---- bodice, plates, ropes -------------------------------------------------------------------------------------------------------------------------
shell("Bodice", CLOTH, trunk_surf, steps(-180, 180, 20), [Y(v) for v in (1.02, 1.1, 1.18, 1.27, 1.36, 1.43)], 0.008, "Chest", 0.0, True)
line("Bodice", HEMM, trunk_surf, [(120, Y(1.42)), (104, Y(1.36)), (90, Y(1.315)), (76, Y(1.36)), (60, Y(1.42))], 0.012, 0.0095, "UpperChest", taper=False)
for u in (52, 128):
	line("Seams", INK, trunk_surf, [(u, Y(1.4)), (u, Y(1.3)), (90 + (u - 90) * 0.7, Y(1.2))], 0.005, 0.0095, "Chest")
corset(PLATE, EDGE, [(1.215, 1.12, -0.028, 74), (1.13, 1.04, 0.0, 78), (1.05, 0.975, 0.04, 40)], lambda y: "Spine" if y > 1.08 else "Hips", 0.018)
for side, sgn in SIDES:
	for k, (v0, v1, h) in enumerate(((0.86, 0.72, 0.03), (0.95, 0.82, 0.042), (1.04, 0.92, 0.054))):
		hip = lambda deg, y, hh, k=k: hip_point(deg, y, 1.12 + 0.12 * (2 - k)) + Vector((math.cos(math.radians(deg)), 0, math.sin(math.radians(deg)))) * hh
		hip.metric = lambda _u, _v: (math.radians(1.0) * 0.2, 1.0)
		c = 90 - 92 * sgn
		plate("HipPlate", PLATE, EDGE, hip, [(c - 48, Y(v0)), (c + 48, Y(v0)), (c + 52, Y(v1 + 0.03)), (c + 4, Y(v1 - 0.03)), (c - 52, Y(v1 + 0.03))], side + "UpperLeg" if k < 2 else "Hips", None, 0.004, 0.009, 0.01)
	fa = forearm(side)
	shell("Sleeve", WRAP, upper_arm(side), steps(0, 360, 10), [0.0, 0.5, 1.02], 0.007, side + "UpperArm", 0.0, True)
	wraps("Wraps", WRAP, fa, 0.0, 1.0, 8, 0.006, side + "LowerArm", 8, 0.012)
	plate("Wraps", WRAP, WRAP, limb(B[side + "Hand"], B[side + "MiddleProximal"], 0.03, 0.03, UP, FRONT, 1.2), [(-60, -0.15), (60, -0.15), (0, 0.8)], side + "Hand", 0.0, 0.008, 0.004, 0.004)
	boot(DEEP, DEEP, side, 0.046, 0.012, 0.024, 0.02)
	shell("Boot_" + side, DEEP, shin(side), steps(0, 360, 8), [0.6, 1.0], 0.012, side + "LowerLeg", 0.0)


def rope(pts, weights, r=0.009, group="Rope"):
	"""A twisted cord: a five-sided tube whose sides turn, with ink in the grooves."""
	v, w = [], []
	for i, p in enumerate(pts):
		d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		a = d.cross(UP if abs(d.y) < 0.9 else FRONT).normalized()
		b = d.cross(a)
		for s in range(5):
			t = 2 * math.pi * s / 5 + i * 0.9
			v.append(p + (a * math.cos(t) + b * math.sin(t)) * r)
			w.append(weights[i])
	f = [(5 * i + s, 5 * i + (s + 1) % 5, 5 * i + 5 + (s + 1) % 5, 5 * i + 5 + s) for i in range(len(pts) - 1) for s in range(5)]
	near = lambda q: q - min((x.lerp(y, 0.5) for x, y in zip(pts, pts[1:])), key=lambda m: (m - q).length)
	f = outward(v, f, near)
	add(group, GLOW, v, [q for k, q in enumerate(f) if k % 5], w)
	add(group, INK, v, [q for k, q in enumerate(f) if k % 5 == 0], w)


for y0, dip, h in ((1.125, 0.02, 0.036), (1.06, 0.045, 0.042)):
	rope([trunk_surf(360 * k / 26, Y(y0) - dip * max(0.0, math.cos(math.radians(360 * k / 26 - 62))), h) for k in range(27)], [{"Spine" if y0 > 1.1 else "Hips": 1.0}] * 27, 0.011)
kn = trunk_surf(62, Y(1.015), 0.05)
rope([kn + Vector((0.016 * math.cos(k), 0.018 * math.sin(k), 0.006 * k / 3)) for k in range(8)], [{"Hips": 1.0}] * 8, 0.011)
for dx, ln in ((-0.012, 0.3), (0.03, 0.4)):
	pts = [hip_point(62 - dx * 200, Y(1.0) - ln * i / 10, over(ln * i / 10)) + Vector((dx, 0, 0.022)) for i in range(11)]
	ws = [chain_weight("DressA", ln * i / 10) for i in range(11)]
	rope(pts, ws)
	end = pts[-1]
	hull("Tassel", GLOW, [end + Vector((0.013 * math.cos(k * 1.05), 0.0, 0.013 * math.sin(k * 1.05))) for k in range(6)] + [end + Vector((0.021 * math.cos(k * 1.05), -0.085 - 0.012 * (k % 2), 0.021 * math.sin(k * 1.05))) for k in range(6)], "DressA_1")

# ---- the short cape with thorns, the hood, the mask, the hair --------------------------------------------------------------------------------------------
drape("Scarf", CLOTH, [(N.y - 0.06, 0.15, 0.125, N.z + 0.02, 0.06), (N.y - 0.015, 0.13, 0.112, N.z + 0.018, 0.04), (N.y + 0.035, 0.086, 0.086, N.z + 0.014, 0.02)], "UpperChest", folds=0.012)
for side, sgn in SIDES:
	ua = upper_arm(side)
	shell("Cape", CLOTH, ua, steps(-100, 100, 10), [-0.42, -0.2, 0.05, 0.35, 0.62], lambda u, v: 0.026 + 0.03 * max(0.0, v) + 0.012 * math.cos(math.radians(u * 3)) * max(0.0, v), side + "UpperArm", 0.006, True)
	line("CapeHem", HEMM, ua, [(-100, 0.58), (-50, 0.6), (0, 0.61), (50, 0.6), (100, 0.58)], 0.012, 0.05, side + "UpperArm", taper=False)
	for u in range(-90, 91, 30):
		cone("Thorn", HEMM, ua(u, 0.61, 0.045), ua(u, 0.75, 0.05) - ua(u, 0.61, 0.045), 0.028, 0.008, side + "UpperArm", 4)
	at = lambda u, t, s=sgn: veil_at(s, u, 0.02 + 0.98 * t)
	sheet("VeilTail", CLOTH, DEEP, at, [(0.0, "Veil_%sx" % side[0]), (1.0, "Veil_%sx" % side[0])], 5, 5, 0.03, trim=(HEMM, 1), inside=0.008, t_of=lambda t: max(0.0, t - 0.33) / 0.67)
hood_line = lambda d: -0.75 if d.z < 0.42 else 9.0
HK = lambda az, el, h: SKULL_C + (skull(az, el, h) - SKULL_C) * 1.0 + Vector((0, 0.012 * max(0.0, math.sin(math.radians(el))), 0))
verts, idx, faces = [], {}, []
for r, el in enumerate(steps(90, -40, 9)):
	for s, az in enumerate(steps(58, -238, 22)): # open in front, over the brow at the crown
		front = max(0.0, math.cos(math.radians(az - 90))) if el > 40 else 0.0
		idx[(r, s)] = len(verts)
		verts.append(HK(az, max(el, 34) if el > 40 and False else el, 0.034 + 0.01 * front))
for r in range(9):
	for s in range(22):
		faces.append((idx[(r, s)], idx[(r, s + 1)], idx[(r + 1, s + 1)], idx[(r + 1, s)]))
add("Hood", CLOTH, verts, outward(verts, faces, lambda c: c - SKULL_C), "Head", True)
inner = [SKULL_C + (p - SKULL_C) * 0.94 for p in verts]
add("HoodLining", INK, inner, [tuple(reversed(q)) for q in outward(inner, faces, lambda c: c - SKULL_C)], "Head", True)
rim = [HK(58, el, 0.036) for el in steps(-40, 56, 7)] + [HK(az, 58 + 6 * math.sin(math.radians((az - 58) / 64 * 180)), 0.037) for az in steps(64, 116, 5)] + [HK(122, el, 0.036) for el in steps(56, -40, 7)]
brow = [HK(az, 58 + 6 * math.sin(math.radians((az - 58) / 64 * 180)), 0.036) for az in steps(58, 122, 6)] + [HK(az, 90 - 24 * abs(math.sin(math.radians(az - 90))) * 0 - 4, 0.036) for az in steps(122, 58, 6)]
add("Hood", CLOTH, brow, outward(brow, [(i, i + 1, 12 - i, 13 - i) for i in range(6)], lambda c: c - SKULL_C), "Head", True)
for i, (a, b) in enumerate(zip(rim, rim[1:])):
	o = (a.lerp(b, 0.5) - SKULL_C).normalized()
	d = (b - a).normalized()
	s = d.cross(o).normalized() * 0.008
	q = [a - s, a + s, b + s, b - s, a - s - o * 0.012, a + s - o * 0.012, b + s - o * 0.012, b - s - o * 0.012]
	add("HoodRim", HEMM, q, outward(q, [(0, 1, 2, 3), (0, 3, 7, 4), (1, 5, 6, 2)], lambda c, m=(a.lerp(b, 0.5) - o * 0.006): c - m), "Head")
	if i % 2 == 0:
		cone("Thorn", HEMM, a.lerp(b, 0.5), o + Vector((0, 0.1, 0.35)), 0.02, 0.007, "Head", 4)
on = mask(MASK, lambda v: 0.07 - 0.55 * max(0.0, -v - 0.02) - 0.3 * max(0.0, v - 0.055), 0.106, -0.082, lift=0.009, brow=0.002, rim_mat=INK)
paint(INK, on, mirrored([[(0.013, -0.001), (0.026, 0.009), (0.044, 0.012), (0.06, 0.006), (0.046, -0.006), (0.026, -0.007)]]))
paint(HEMM, on, [[(-0.017, -0.05), (-0.006, -0.0475), (0.0, -0.0485), (0.006, -0.0475), (0.017, -0.05), (0.007, -0.0535), (-0.007, -0.0535)]], 0.001)
for pts, m, w in (([(0.02, 0.098), (0.024, 0.066), (0.008, 0.046), (0.0, 0.03)], GLOW, 0.005), ([(0.042, -0.009), (0.042, -0.022), (0.037, -0.03), (0.039, -0.046)], GLOW, 0.0042), ([(0.012, 0.018), (0.034, 0.026), (0.06, 0.02)], INK, 0.0022), ([(0.006, -0.022), (0.009, -0.03), (0.002, -0.032)], INK, 0.002), ([(0.04, 0.06), (0.05, 0.044)], INK, 0.0018)):
	for s in (1.0, -1.0):
		stroke(m, on, [(u * s, v) for u, v in pts], w, 0.0012)
for sgn in (1.0, -1.0):
	for k, (az, ln, wd) in enumerate(((40, 0.42, 0.026), (30, 0.36, 0.026), (18, 0.3, 0.024))):
		lock(HAIR, skull(90 - (90 - az) * sgn, 20, 0.012), Vector((0.04 * sgn, -1.0, 0.16 - 0.05 * k)), ln, wd, Vector((0.02 * sgn, 0.0, 0.02)), "Head" if k else "Head", 4)
finish()
