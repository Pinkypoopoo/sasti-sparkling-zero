# Block H: 08 Kharzul, the Fault Walker (docs/roster/08_kharzul.png). Shared builders: roster_parts.py.
# Broad, bare-armed and lopsided: one huge horned rock pauldron on his left with glowing faults, a cracked stone cuirass
# under a leather harness, bandaged right arm, stone vambrace on the left, sash and jade-trimmed kilt, shaggy long hair.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_parts import *

STONE = mat("Plate_Stone", "stone")
EDGE = mat("PlateLip_Stone", "stone_lip")
VEST = mat("Vest_Cloth", "vest")
KILT = mat("Kilt_Cloth", "kilt")
WRAPSKIRT = mat("Overskirt_Cloth", "overskirt")
SASH = mat("Sash_Cloth", "sash")
BANDAGE = mat("Bandage_Cloth", "bandage")
LEATHER = mat("Harness_Leather", "leather")
IRON = mat("Ring_Metal", "iron")
GLOW = mat("Fault_Glow", "accent")
INK = mat("Gap_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
SCAR = mat("Face_Scar", "scar")
N = B["Neck"]

KILT_TOP, KILT_HEM = Y(0.97), Y(0.52)
KILTS = (("CoatSkirt_F", 90.0, 84.0), ("CoatSkirt_L", 4.0, 100.0), ("CoatSkirt_B", -90.0, 100.0), ("CoatSkirt_R", 176.0, 100.0))
kilt_flare = lambda t: 1.0 + 0.42 * t
SASH_DEG = 68.0
chains = {n: ("Hips", skirt_chain(d, KILT_TOP, KILT_HEM, kilt_flare)) for n, d, _s in KILTS}
chains["SashTail"] = ("Hips", [hip_point(SASH_DEG, Y(0.99) - i * 0.13, 1.16 + 0.1 * i) for i in range(4)])
begin(chains)

# ---- torso: a dark vest, then stone laid on it with ink-dark gaps ------------------------------------------------------
shell("Vest", INK, trunk_surf, steps(-20, 200, 16), [Y(1.03), Y(1.12), Y(1.22), Y(1.32), Y(1.415)], 0.007, "Chest", 0.0)
drape("Vest", VEST, [(N.y - 0.075, 0.15, 0.118, N.z + 0.018, 0.045), (N.y - 0.05, 0.142, 0.112, N.z + 0.018, 0.045), (N.y - 0.035, 0.112, 0.094, N.z + 0.014, 0.045)], "UpperChest", folds=0.006)
keel = lambda base, ridge: (lambda u, v: base + ridge * max(0.0, math.sin(math.radians(u))) ** 6)
for mirror in (False, True):
	m = lambda pts: [(180 - u if mirror else u, Y(v)) for u, v in pts]
	# pectoral slabs, then the ribs and belly as a jittered stone wall
	plate("Cuirass", STONE, EDGE, trunk_surf, m([(88.5, 1.40), (60, 1.415), (24, 1.40), (6, 1.34), (14, 1.285), (46, 1.262), (74, 1.268), (88.5, 1.288)]), "UpperChest", 0.0, keel(0.034, 0.012), 0.01, 0.008)
	plate("Cuirass", STONE, EDGE, trunk_surf, m([(88.5, 1.275), (70, 1.255), (56, 1.25), (54, 1.205), (70, 1.18), (88.5, 1.185)]), "Chest", 0.0, keel(0.026, 0.008), 0.008, 0.007)
	plate("Cuirass", STONE, EDGE, trunk_surf, m([(52, 1.25), (22, 1.27), (4, 1.255), (2, 1.205), (24, 1.185), (50, 1.2)]), "Chest", 0.0, 0.026, 0.008, 0.007)
	plate("Cuirass", STONE, EDGE, trunk_surf, m([(88.5, 1.172), (69, 1.168), (52, 1.19), (46, 1.15), (56, 1.105), (74, 1.09), (88.5, 1.095)]), "Chest", 0.0, keel(0.022, 0.006), 0.008, 0.007)
	plate("Cuirass", STONE, EDGE, trunk_surf, m([(44, 1.186), (24, 1.172), (8, 1.18), (10, 1.13), (30, 1.115), (42, 1.14)]), "Chest", 0.0, 0.02, 0.008, 0.007)
	plate("Cuirass", STONE, EDGE, trunk_surf, m([(88.5, 1.083), (72, 1.078), (58, 1.09), (60, 1.045), (88.5, 1.035)]), "Spine", 0.0, 0.018, 0.007, 0.006)
	hh = lambda u, v: keel(0.034, 0.012)(u, v) + 0.001
	line("Cuirass", INK, trunk_surf, m([(70, 1.41), (62, 1.375), (70, 1.345), (60, 1.31), (64, 1.27)]), 0.005, hh, "UpperChest")
	line("Cuirass", INK, trunk_surf, m([(62, 1.375), (40, 1.36), (26, 1.375)]), 0.004, hh, "UpperChest")
	line("Cuirass", INK, trunk_surf, m([(40, 1.36), (34, 1.315), (20, 1.3)]), 0.004, hh, "UpperChest")
tiles("BackStone", STONE, EDGE, trunk_surf, [-154, -122, -90, -58, -26], [Y(1.13), Y(1.22), Y(1.31), Y(1.40)], "UpperChest", 0.026, 0.008)

# ---- harness: a strap over his right shoulder and one across the chest, a ring by the pauldron --------------------------
strap_h = lambda u, v: 0.05 + 0.006 * max(0.0, math.sin(math.radians(u)))
line("Harness", LEATHER, trunk_surf, [(170, Y(1.225)), (150, Y(1.24)), (120, Y(1.275)), (90, Y(1.315)), (62, Y(1.355)), (42, Y(1.39))], 0.036, strap_h, "UpperChest", taper=False)
line("Harness", LEATHER, trunk_surf, [(136, Y(1.43)), (130, Y(1.38)), (122, Y(1.32)), (116, Y(1.28))], 0.034, lambda u, v: strap_h(u, v) + 0.003, "UpperChest", taper=False)
line("Harness", LEATHER, trunk_surf, [(-130, Y(1.43)), (-100, Y(1.36)), (-60, Y(1.29)), (-20, Y(1.24)), (4, Y(1.225))], 0.036, 0.034, "UpperChest", taper=False)
def ring_at(u, v, h, rad, tube=0.006, seg=10):
	"""An iron ring lying on the chest."""
	c, nrm = trunk_surf(u, v, h), (trunk_surf(u, v, 0.05) - trunk_surf(u, v, 0.0)).normalized()
	a = UP.cross(nrm).normalized()
	b = nrm.cross(a)
	vs, fs = [], []
	for i in range(seg):
		t = 2 * math.pi * i / seg
		d = a * math.cos(t) + b * math.sin(t)
		vs += [c + d * (rad - tube) , c + d * rad + nrm * tube, c + d * (rad + tube), c + d * rad - nrm * tube]
	for i in range(seg):
		j = (i + 1) % seg
		fs += [(4 * i + k, 4 * i + (k + 1) % 4, 4 * j + (k + 1) % 4, 4 * j + k) for k in range(4)]
	def out(q):
		d = q - c
		d -= nrm * d.dot(nrm)
		return q - (c + d.normalized() * rad)
	add("Harness", IRON, vs, outward(vs, fs, out), "UpperChest")
ring_at(47, Y(1.375), 0.06, 0.03)
ring_at(128, Y(1.36), 0.06, 0.02)

# ---- the rock pauldron (his left): a faceted boulder shell with three horns, lit faults, two lames below -----------------
ua, la = B["LeftUpperArm"], B["LeftLowerArm"]
rad = R["LeftUpperArm"]
cap_s = limb(ua + Vector((-0.075, 0.03, 0)), ua + Vector((0.135, 0.018, 0)), rad + 0.062, rad + 0.078, UP, FRONT, 1.08, lambda t: 0.74 + 0.34 * math.sin(min(1.0, t * 1.25) * math.pi * 0.5))
shell("Pauldron", INK, cap_s, steps(-122, 122, 10), [0.02, 0.35, 0.7, 0.98], 0.0, "LeftUpperArm", 0.012)
rough = lambda u, v: 0.022 + 0.008 * math.sin(u * 0.11 + v * 5.0)
CAP_US = [-124, -84, -44, -4, 40, 82, 124]
tiles("Pauldron", STONE, EDGE, cap_s, CAP_US, [-0.02, 0.33, 0.68, 1.04], "LeftUpperArm", 0.026, 0.007, 0.22, 0.009, True, 0.01)
# built in T-pose: on the lowered arm "up" is back along the bone (-X), so the horns lean that way to stand up in game
for u, v, d, ln, r0 in ((-10, 0.3, (-1.0, 0.7, -0.1), 0.2, 0.075), (6, 0.66, (-0.42, 1.0, 0.1), 0.16, 0.07), (-60, 0.36, (-0.8, 0.45, -0.7), 0.13, 0.06), (48, 0.14, (-1.0, 0.5, 0.45), 0.1, 0.05)):
	cone("Pauldron", STONE, cap_s(u, v, 0.012), Vector(d), ln, r0, "LeftUpperArm", 5)
for pts in ([(62, 0.12), (56, 0.34), (70, 0.52), (88, 0.62), (96, 0.84)], [(70, 0.52), (52, 0.72), (58, 0.94)], [(56, 0.34), (34, 0.3), (24, 0.12)], [(88, 0.62), (108, 0.5)],
		[(-62, 0.2), (-70, 0.46), (-92, 0.6), (-88, 0.88)], [(-70, 0.46), (-46, 0.62), (-50, 0.9)]):
	line("Pauldron", GLOW, cap_s, pts, 0.013, 0.04, "LeftUpperArm")
for k in range(2):
	s = limb(ua + Vector((0.115 + 0.05 * k, 0.006, 0)), ua + Vector((0.178 + 0.05 * k, 0.0, 0)), rad + 0.052 - 0.012 * k, rad + 0.046 - 0.012 * k, UP, FRONT)
	plate("PauldronLame", STONE, EDGE, s, [(-104, 0.0), (0, 0.0), (104, 0.0), (100, 0.9), (52, 1.02), (0, 0.9), (-52, 1.02), (-100, 0.9)], "LeftUpperArm", -0.006, 0.006, 0.008, 0.006)

# ---- arms ------------------------------------------------------------------------------------------------------------------
band("Strap", LEATHER, upper_arm("Left"), lambda u: 0.82, 0.045, 0.004, "LeftUpperArm", 10, 0.003, False)
wraps("Bandage", BANDAGE, upper_arm("Right"), 0.42, 0.78, 3, 0.005, "RightUpperArm", 10, 0.007)
wraps("Bandage", BANDAGE, forearm("Right"), 0.02, 1.02, 8, 0.006, "RightLowerArm", 10, 0.008)
for side, m_ in (("Right", BANDAGE), ("Left", LEATHER)):
	hd, mp = B[side + "Hand"], B[side + "MiddleProximal"]
	shell("Palm", m_, limb(hd, mp, 0.034, 0.039, UP, FRONT, 1.2), steps(0, 360, 10), [-0.1, 0.4, 0.8], 0.0, side + "Hand", 0.0)
fl = forearm("Left")
wraps("Wraps", LEATHER, fl, 0.05, 1.0, 6, 0.005, "LeftLowerArm", 8, 0.006)
plate("Vambrace", STONE, EDGE, fl, [(-78, 0.12), (-40, -0.08), (0, -0.16), (46, -0.06), (80, 0.16), (70, 0.4), (0, 0.5), (-70, 0.4)], "LeftLowerArm", 0.004, 0.034, 0.01, 0.008)
plate("Vambrace", STONE, EDGE, fl, [(-74, 0.42), (0, 0.52), (74, 0.42), (82, 0.72), (58, 0.96), (0, 1.02), (-58, 0.96), (-82, 0.72)], "LeftLowerArm", 0.004, 0.028, 0.01, 0.008)
hd, mp = B["LeftHand"], B["LeftMiddleProximal"]
plate("Vambrace", STONE, EDGE, limb(hd, mp, 0.036, 0.04, UP, FRONT, 1.2), [(-62, 0.0), (62, 0.0), (56, 0.72), (0, 0.86), (-56, 0.72)], "LeftHand", 0.0, 0.018, 0.008, 0.006)
for pts in ([(-20, -0.05), (6, 0.14), (-14, 0.36)], [(20, 0.52), (-6, 0.7), (22, 0.92)]):
	line("Vambrace", INK, fl, pts, 0.005, 0.0355, "LeftLowerArm")

# ---- waist: sash with a hanging tail, jade-trimmed overskirt, torn kilt ------------------------------------------------------
for k, (y, w, h) in enumerate(((1.018, 0.045, 0.018), (0.985, 0.05, 0.026), (0.955, 0.045, 0.03))):
	band("Sash", SASH, trunk_surf, lambda u, y=y, k=k: Y(y) + 0.012 * math.sin(math.radians(u * (1 + k) + 40 * k)), w, h, "Hips", 20, 0.009)
over = lambda t: 1.14 + 0.26 * t
for deg, span, hem in ((44.0, 104.0, 0.8), (146.0, 124.0, 0.77), (-90.0, 160.0, 0.79)):
	name = "CoatSkirt_L" if deg == 44.0 else ("CoatSkirt_R" if deg == 146.0 else "CoatSkirt_B")
	# rides on the hips: short, so it only takes the first joint of the kilt chain below it
	cols = 8
	us = steps(deg - span / 2, deg + span / 2, cols)
	slope = lambda u: 0.05 * max(0.0, math.sin(math.radians(u))) ** 4  # sheet: the two front halves part upward at the centre
	vs, ws, fs = [], [], []
	ts = (0.0, 0.5, 0.86, 1.0)
	for t in ts:
		for u in us:
			y = Y(0.975) + (Y(hem) + slope(u) - Y(0.975)) * t
			vs.append(hip_point(u, y, over(t)))
			ws.append({"Hips": 1.0 - 0.45 * t, name + "_0": 0.45 * t} if t > 0 else {"Hips": 1.0})
	n = cols + 1
	fs = [(r * n + c, r * n + c + 1, (r + 1) * n + c + 1, (r + 1) * n + c) for r in range(3) for c in range(cols)]
	inward = lambda p: Vector((-p.x, 0, HIP_CZ - p.z)).normalized()
	two_sided("Overskirt", WRAPSKIRT, vs[:3 * n], fs[:2 * cols], ws[:3 * n], inward)
	two_sided("Overskirt", GLOW, vs[2 * n:], [tuple(i - 2 * n for i in f) for f in fs[2 * cols:]], ws[2 * n:], inward)
for i, (name, deg, span) in enumerate(KILTS):
	skirt("Kilt", KILT, name, deg, span, KILT_TOP, KILT_HEM, kilt_flare, 7, 4, 0.1, lift=0.012 * (i % 2))
# two jade stripes running down the front of the kilt
for u in (104.0, 74.0):
	stripe = [hip_point(u, KILT_TOP + (KILT_HEM - KILT_TOP) * t, kilt_flare(t)) + Vector((0, 0, 0.006)) for t in (0.2, 0.45, 0.7, 0.96)]
	ribbon("Kilt", GLOW, stripe, [0.016] * 4, Vector((1, 0, 0)), [chain_weight("CoatSkirt_F", t) for t in (0.2, 0.45, 0.7, 0.96)], Vector((0, 0, -1)))
band("Belt", LEATHER, trunk_surf, lambda u: Y(0.915) - 0.03 * math.cos(math.radians(u)), 0.03, 0.05, "Hips", 20, 0.004)
tail = [hip_point(SASH_DEG, Y(0.99) - 0.39 * t, 1.2 + 0.26 * t) + Vector((0, 0, 0.022)) for t in steps(0, 1, 6)]
tw = [chain_weight("SashTail", t) for t in steps(0, 1, 6)]
ribbon("SashTail", SASH, tail, [0.05, 0.07, 0.078, 0.08, 0.082, 0.08, 0.05], Vector((0.93, 0, -0.36)), tw, Vector((-0.36, 0, -0.93)))
rock("SashKnot", SASH, tail[0] + Vector((0, 0.012, 0.004)), [Vector((0.034, 0, -0.012)), Vector((0, 0.032, 0)), Vector((0.006, 0, 0.018))], "Hips")

# ---- legs: leather wraps, stone knees and shins, worn boots --------------------------------------------------------------------
for side, sgn in SIDES:
	sh = shin(side, 0.004)
	wraps("LegWraps", LEATHER, sh, 0.12, 0.98, 6, 0.012, side + "LowerLeg", 10, 0.012)
	plate("Knee", STONE, EDGE, sh, [(-66, 0.04), (-40, -0.16), (0, -0.24), (40, -0.16), (66, 0.04), (44, 0.16), (0, 0.24), (-44, 0.16)], side + "LowerLeg", 0.0,
		lambda u, v: 0.04 + 0.016 * math.cos(math.radians(u)) ** 6, 0.012, 0.01)
	plate("Greave", STONE, EDGE, sh, [(-56, 0.22), (0, 0.3), (56, 0.22), (60, 0.42), (30, 0.66), (0, 0.72), (-30, 0.66), (-60, 0.42)], side + "LowerLeg", 0.0,
		lambda u, v: 0.034 + 0.012 * math.cos(math.radians(u)) ** 6, 0.01, 0.008)
	line("Knee", INK, sh, [(-24, -0.12), (4, -0.02), (-10, 0.12)], 0.005, lambda u, v: 0.0415 + 0.016 * math.cos(math.radians(u)) ** 6, side + "LowerLeg")
	shell("BootTop", LEATHER, sh, steps(0, 360, 12), [0.8, 0.94, 1.08], lambda u, v: 0.02 + 0.006 * (1.08 - v), side + "LowerLeg", 0.0)
	boot(STONE, STONE, side, 0.058, 0.0, 0.036)

# ---- hair: shaggy, parted in the middle, to the shoulders -----------------------------------------------------------------------
cap(HAIR, lambda d: hairline(d, -0.8, 0.36), 0.011)
for k in range(30):  # back and sides, three hanging layers
	layer = k // 10
	az = 168 + 204 * (k % 10) / 9 + random.uniform(-8, 8)
	p = skull(az, (46, 18, -14)[layer] + random.uniform(-6, 6), -0.002)
	out = (p - SKULL_C).normalized()
	lock(HAIR, p, Vector((out.x * 0.26, -0.8, out.z * 0.3 - 0.06)), (0.15, 0.17, 0.16)[layer] * random.uniform(0.85, 1.2), 0.03, Vector((out.x * 0.1, -0.16, out.z * 0.1)))
for k in range(11):  # crown layer: lies down over the cap, away from the parting
	az = 200 + 14 * k if k < 6 else (150 - 12 * (k - 6) if k % 2 else 30 + 12 * (k - 6))
	p = skull(az, 74 + random.uniform(-8, 6), -0.006)
	out = (p - SKULL_C).normalized()
	lock(HAIR, p, Vector((out.x * 1.0, 0.06, out.z * 1.0 - 0.3)), random.uniform(0.11, 0.15), 0.036, Vector((out.x * 0.1, -0.6, -0.1)))
for sgn in (1.0, -1.0):  # the skull bulges past the cap over the temples: a broad strand each side covers it
	for az, el in ((52, 60), (36, 54)):
		lock(HAIR, skull(az if sgn > 0 else 180 - az, el, 0.014), Vector((0.55 * sgn, -0.7, 0.15)), 0.17, 0.036, Vector((0.0, -0.2, -0.1)))
for sgn in (1.0, -1.0):  # curtains framing the face, from the centre part
	for az, el, ln, w, dx in ((82, 44, 0.12, 0.02, 0.44), (68, 42, 0.17, 0.026, 0.3), (52, 36, 0.21, 0.028, 0.12), (34, 28, 0.23, 0.03, -0.02), (14, 20, 0.22, 0.03, -0.05)):
		p = skull(az if sgn > 0 else 180 - az, el, 0.011)
		lock(HAIR, p, Vector((dx * sgn, -0.72, 0.34 * math.sin(math.radians(az)))), ln, w, Vector((0.02 * sgn, -0.24, -0.16 * math.sin(math.radians(az)))))

# ---- scars -----------------------------------------------------------------------------------------------------------------------
el_, er = B["LeftEye"], B["RightEye"]
face_mark(SCAR, [((er.x - 0.014, er.y + 0.058), (er.x + 0.012, er.y + 0.03)), ((er.x - 0.02, er.y - 0.012), (er.x - 0.032, er.y - 0.045)),
	((0.012, er.y - 0.018), (-0.014, er.y - 0.01)), ((el_.x + 0.024, el_.y - 0.014), (el_.x + 0.006, el_.y - 0.04))], 0.0026)

finish()
