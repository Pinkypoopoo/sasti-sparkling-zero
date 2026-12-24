# Block H: 06 Othren, the Tide Collector (docs/roster/06_othren.png). A crossed robe with a pale edge, a wide blue sash with two long
# ends, baggy trousers tied at the knee, bandaged shins and sandals, and on his back a rune wheel of driftwood, bone and spikes.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_wear import *

ROBE = mat("Robe_Cloth", "cloth")
DEEP = mat("Trouser_Cloth", "deep")
PALE = mat("RobeEdge_Cloth", "edge")
SASH = mat("Sash_Cloth", "accent")
WOOD = mat("Wheel_Wood", "wood")
IRON = mat("Bracer_Iron", "plate")
LIP = mat("BracerLip_Iron", "plate_lip")
BONE = mat("Spoke_Bone", "bone")
WRAP = mat("Strap_Cloth", "wrap")
BAND = mat("Bandage_Cloth", "bandage")
INK = mat("Seam_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
SLICK = mat("Slick_Cloth", "hair")  # combed flat: no light ring round the head
SHEEN = mat("Sheen_Cloth", "sheen")
N = B["Neck"]

TOP, HEM = Y(1.0), Y(0.58)
flare = lambda t: 1.03 + 0.34 * t
PANELS = (("CoatSkirt_L", 12.0, 110.0), ("CoatSkirt_B", -90.0, 110.0), ("CoatSkirt_R", 150.0, 134.0))
chains = {n: ("Hips", skirt_chain(d, TOP, HEM, flare)) for n, d, _s in PANELS}
knot = trunk_surf(66, Y(1.03), 0.05)
for name, dx, ln in (("SashEnd_A", 0.0, 0.42), ("SashEnd_B", 0.05, 0.34)):
	chains[name] = ("Hips", [knot + Vector((dx * i / 3, -ln * i / 3, 0.02 + 0.03 * i / 3)) for i in range(4)])
begin(chains)

# ---- robe: loose body, wide sleeves to the elbow, the crossed pale edge ----------------------------------------------------------
shell("Robe", ROBE, trunk_surf, steps(-180, 180, 20), [Y(v) for v in (0.98, 1.05, 1.13, 1.21, 1.3, 1.38, 1.435)], lambda u, v: 0.014 + 0.013 * max(0.0, math.sin((v - Y(0.98)) / 0.42 * math.pi)), "Chest", 0.0, True)
for pts, w in (([(142, 1.44), (120, 1.36), (92, 1.24), (62, 1.1), (54, 1.04)], 0.042), ([(38, 1.44), (60, 1.37), (84, 1.29)], 0.042)):
	line("RobeEdge", PALE, trunk_surf, [(u, Y(v)) for u, v in pts], w, 0.042 if len(pts) > 3 else 0.039, "Chest", taper=False)
line("Seams", INK, trunk_surf, [(150, Y(1.42)), (128, Y(1.32)), (104, Y(1.21)), (76, Y(1.07))], 0.006, 0.0435, "Chest")
for pts in ([(20, 1.3), (30, 1.2), (24, 1.1)], [(160, 1.28), (148, 1.18), (152, 1.08)], [(-60, 1.32), (-70, 1.2)], [(-120, 1.32), (-110, 1.2)]):
	line("Seams", INK, trunk_surf, [(u, Y(v)) for u, v in pts], 0.006, 0.034, "Chest")
drape("Neck", DEEP, [(N.y - 0.045, 0.12, 0.105, N.z + 0.02, 0.04), (N.y + 0.0, 0.084, 0.082, N.z + 0.016, 0.025), (N.y + 0.05, 0.074, 0.076, N.z + 0.014, 0.014)], "UpperChest", folds=0.006)
for side, sgn in SIDES:
	ua = upper_arm(side)
	shell("Sleeve", ROBE, ua, steps(0, 360, 12), [-0.18, 0.15, 0.5, 0.85, 1.06], lambda u, v: 0.022 + 0.02 * max(0.0, v), side + "UpperArm", 0.006, True)
	for u in (30, 120, 220, 310):
		line("Seams", INK, ua, [(u, 0.1), (u + 14, 0.5), (u - 6, 0.95)], 0.0055, 0.0445, side + "UpperArm")
	plate("RobeShoulder", ROBE, INK, ua, [(-70, -0.2), (70, -0.2), (62, 0.22), (0, 0.3), (-62, 0.22)], side + "Shoulder", 0.0, 0.05, 0.006, 0.006)
	fa = forearm(side)
	shell("SleeveEnd", ROBE, fa, steps(0, 360, 12), [-0.06, 0.12, 0.2], lambda u, v: 0.034 - 0.1 * max(0.0, v), side + "LowerArm", 0.0, True)
	wraps("Wraps", WRAP, fa, 0.2, 0.98, 5, 0.005, side + "LowerArm", 8, 0.008)
	plate("Bracer", IRON, LIP, fa, [(-62, 0.16), (0, 0.08), (62, 0.16), (56, 0.68), (0, 0.74), (-56, 0.68)], side + "LowerArm", 0.005, 0.022, 0.008, 0.006)
	plate("Bracer", IRON, LIP, fa, [(-50, 0.74), (0, 0.78), (50, 0.74), (42, 1.02), (0, 1.1), (-42, 1.02)], side + "LowerArm", 0.005, 0.02, 0.007, 0.006)
	for v0 in (0.24, 0.6):
		band("Cord", SASH, fa, lambda u, v0=v0: v0 + 0.02 * math.cos(math.radians(u)), 0.011, 0.024, side + "LowerArm", 10, 0.003, False)
	# pack straps that carry the wheel
	line("Pack", WRAP, trunk_surf, [(90 - 38 * sgn, Y(1.44)), (90 - 36 * sgn, Y(1.34)), (90 - 56 * sgn, Y(1.24)), (90 - 88 * sgn, Y(1.18))], 0.032, 0.041, "UpperChest", taper=False)
	plate("Buckle", IRON, LIP, trunk_surf, [(90 - 27 * sgn, Y(1.355)), (90 - 46 * sgn, Y(1.355)), (90 - 46 * sgn, Y(1.325)), (90 - 27 * sgn, Y(1.325))], "UpperChest", 0.0, 0.048, 0.005, 0.004)

# ---- sash and coat skirt ----------------------------------------------------------------------------------------------------------------
for k in range(4):
	band("Sash", SASH, trunk_surf, lambda u, k=k: Y(0.995) + 0.024 * k + 0.008 * math.sin(math.radians(u * 2 + 70 * k)), 0.032, 0.036 + 0.004 * (k % 2), "Hips" if k < 2 else "Spine", 20, 0.006)
hull("Knot", SASH, [knot + Vector((x, y, z)) for x in (-0.03, 0.03) for y in (-0.028, 0.03) for z in (-0.01, 0.026)], "Hips")
for name, wd in (("SashEnd_A", 0.056), ("SashEnd_B", 0.046)):
	pts = [chains[name][1][0].lerp(chains[name][1][3], i / 6) + Vector((0, 0, 0.012 * math.sin(i))) for i in range(7)]
	ribbon("SashEnds", SASH, pts, [wd * (0.8 + 0.2 * i / 6) for i in range(7)], Vector((1, 0, -0.25)).normalized(), [chain_weight(name, i / 6) for i in range(7)], Vector((-0.2, 0, -1)).normalized())
for name, deg, span in PANELS:
	skirt("Skirt", ROBE, name, deg, span, TOP, HEM, flare, 8, 5, 0.09, trim=(PALE, 0.035) if name.endswith("R") else None, lift={"L": 0.012, "B": 0.018, "R": 0.026}[name[-1]])
strip = [hip_point(96, TOP + (HEM - TOP) * i / 5, flare(i / 5)) + Vector((0, 0, 0.034)) for i in range(6)]
ribbon("SkirtEdge", PALE, strip, [0.04, 0.042, 0.046, 0.05, 0.052, 0.04], Vector((1, 0, 0)), [chain_weight("CoatSkirt_R", i / 5) for i in range(6)], Vector((0, 0, -1)))

# ---- baggy trousers, bandaged shins, sandals ------------------------------------------------------------------------------------------------
for side, sgn in SIDES:
	shell("Trouser", DEEP, thigh(side), steps(0, 360, 12), [0.0, 0.4, 0.75, 1.0], lambda u, v: 0.02 + 0.04 * v, side + "UpperLeg", 0.0, True)
	sh = shin(side)
	shell("Trouser", DEEP, sh, steps(0, 360, 12), [-0.12, 0.05, 0.2, 0.31, 0.35], lambda u, v: 0.05 + 0.018 * math.sin(math.radians(u * 5)) * (v > 0.0) - 0.034 * (v > 0.32), side + "LowerLeg", 0.0, True)
	wraps("Bandage", BAND, sh, 0.32, 0.98, 6, 0.012, side + "LowerLeg", 10, 0.012)
	for v0, tilt in ((0.4, 0.05), (0.62, -0.05), (0.84, 0.04)):
		band("Cord", WRAP, sh, lambda u, v0=v0, tilt=tilt: v0 + tilt * math.cos(math.radians(u)), 0.01, 0.022, side + "LowerLeg", 10, 0.002, False)
	box = RIG["feet"][side + "Foot"]
	fx, z0, ln = box[0] + box[3] * 0.5, box[2], box[5]
	outline = [(-0.026, 0.0), (0.026, 0.0), (0.036, 0.45), (0.044, 0.75), (0.026, 1.0), (-0.026, 1.0), (-0.04, 0.75), (-0.032, 0.45)]
	for t0, t1, bone in ((0.0, 0.62, side + "Foot"), (0.6, 1.0, side + "Toes")):
		pts = [Vector((fx + x, y, z0 + ln * min(max(t, t0), t1))) for x, t in outline for y in (box[1] - 0.012, box[1] + 0.006)]
		hull("Sandal", WRAP, pts, bone)
	foot = limb(Vector((fx, box[1] + 0.05, z0 + 0.01)), Vector((fx, box[1] + 0.03, z0 + ln * 0.7)), 0.05, 0.044, UP, Vector((1, 0, 0)), 0.85)
	for v0, tilt in ((0.5, 0.2), (0.62, -0.2), (0.98, 0.0)):
		band("SandalStrap", WRAP, foot, lambda u, v0=v0, tilt=tilt: v0 + tilt * math.sin(math.radians(u)), 0.014, 0.004, side + "Foot", 10, 0.002, False)

# ---- the wheel: two rings, bone spokes, spikes, blue runes, lashings --------------------------------------------------------------------------
WC, OUT_R, IN_R = Vector((0, N.y + 0.05, -0.27)), 0.34, 0.165
at = lambda r, a, z=0.0: WC + Vector((math.cos(a) * r, math.sin(a) * r, z))
for rad, half, m, seg in ((OUT_R, 0.03, WOOD, 28), (IN_R, 0.014, WOOD, 18)):
	v = [at(rad + dr * half, 2 * math.pi * k / seg, dz * half * 0.7) for k in range(seg) for dr, dz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
	f = [(4 * k + s, 4 * k + (s + 1) % 4, (4 * k + 4 + (s + 1) % 4) % (4 * seg), (4 * k + 4 + s) % (4 * seg)) for k in range(seg) for s in range(4)]
	add("Wheel", m, v, outward(v, f, lambda c, rad=rad: c - (WC + (Vector((c.x, c.y, WC.z)) - WC).normalized() * rad)), "UpperChest")
for k in range(8):
	a = math.pi * 0.5 + 2 * math.pi * k / 8
	d = at(1.0, a) - WC
	cone("WheelSpike", IRON, at(OUT_R + 0.02, a), d, 0.1 if k % 2 == 0 else 0.065, 0.024, "UpperChest", 4)
	bone_surf = limb(at(IN_R, a), at(OUT_R - 0.02, a), 0.012, 0.012, FRONT, d.cross(FRONT), 1.0, lambda t: 1.0 + 1.1 * (abs(t - 0.5) * 2.0) ** 3)
	shell("WheelSpoke", BONE, bone_surf, steps(0, 360, 6), [0.0, 0.15, 0.5, 0.85, 1.0], 0.0, "UpperChest", 0.0)
	for off in (-0.09, 0.09):
		seg = [at(OUT_R + r, a + off + s * 0.012, z) for r, z in ((-0.036, 0.026), (0.036, 0.026), (0.036, -0.026), (-0.036, -0.026)) for s in (-1, 1)]
		add("WheelLash", WRAP, seg, outward(seg, [(2 * i, 2 * i + 1, (2 * i + 3) % 8, (2 * i + 2) % 8) for i in range(4)], lambda c, a=a, off=off: c - at(OUT_R, a + off)), "UpperChest")
	b = a + math.pi / 8 # a rune between two spokes, front and back
	for z, face in ((0.0225, 1.0), (-0.0225, -1.0)):
		for (x0, y0), (x1, y1) in (((-0.014, -0.012), (-0.002, 0.014)), ((-0.002, 0.014), (0.012, 0.002)), ((0.012, 0.002), (0.004, -0.014)))[: 2 + k % 2]:
			e = Vector((math.cos(b), math.sin(b), 0))
			g = Vector((-e.y, e.x, 0))
			p, q = at(OUT_R, b, z) + g * x0 + e * y0, at(OUT_R, b, z) + g * x1 + e * y1
			n = Vector((-(q - p).y, (q - p).x, 0)).normalized() * 0.0035
			r = [p - n, p + n, q + n, q - n]
			add("Rune", SASH, r, outward(r, [(0, 1, 2, 3)], lambda _c, face=face: FRONT * face), "UpperChest")
for sgn in (1.0, -1.0): # two struts to the pack
	cone("WheelStrut", WRAP, Vector((0.07 * sgn, Y(1.38), -0.08)), WC + Vector((0.12 * sgn, -0.11, 0)) - Vector((0.07 * sgn, Y(1.38), -0.08)), 0.2, 0.016, "UpperChest", 5)

# ---- hair: everything combed up into a knot, two loose strands at the temples --------------------------------------------------------------------
cap(SLICK, lambda d: hairline(d, front=0.2 - 0.35 * max(0.0, 0.12 - abs(d.x))))
bun = skull(-90, 78, 0.03)
for el, count in ((27, 11), (12, 9), (-14, 8)):
	for k in range(count):
		az = 28 + 124 * k / (count - 1) if el == 27 else 186 + 168 * k / (count - 1)
		p = skull(az, el, 0.007)
		lock(SHEEN if k % 3 == 1 else SLICK, p, (bun - p).normalized() + (p - SKULL_C).normalized() * 0.3, (bun - p).length * 0.92, 0.044, Vector((0, 0.03, 0)))
hull("Bun", HAIR, [bun + Vector((0.034 * math.cos(a) * math.cos(e), 0.012 + 0.032 * math.sin(e), 0.034 * math.sin(a) * math.cos(e))) for a in steps(0, 5.5, 6) for e in (-0.9, 0.0, 0.9)], "Head")
band("BunTie", SASH, limb(bun - Vector((0, 0.03, 0)), bun, 0.022, 0.022, FRONT, Vector((1, 0, 0))), lambda u: 0.1, 0.012, 0.004, "Head", 8, 0.002, False)
for sgn in (1.0, -1.0):
	lock(HAIR, skull(90 - 34 * sgn, 32, 0.004), Vector((0.35 * sgn, -0.9, 0.25)), 0.17, 0.011, Vector((-0.02 * sgn, 0.0, -0.05)))
	lock(HAIR, skull(90 - 84 * sgn, 0, 0.002), Vector((0.02 * sgn, -1.0, 0.1)), 0.11, 0.013)
for dx in (-0.6, 0.1, 0.7):
	lock(HAIR, bun + Vector((0, 0.02, -0.02)), Vector((dx, 0.5, -0.7)), 0.09, 0.009, Vector((dx * 0.03, -0.05, 0)))
finish()
