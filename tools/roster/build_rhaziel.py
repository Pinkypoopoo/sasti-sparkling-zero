# Block H: 09 Rhaziel, the Furnace Pilgrim (docs/roster/09_rhaziel.png). A helm with a tall fluted chimney and a burning slit, a grate
# for a breastplate with fire behind it, a torn pilgrim's robe with embers in the hem, chains round the waist, iron cuffs, grey hair.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_wear import *

IRON = mat("Plate_Iron", "plate")
EDGE = mat("PlateLip_Iron", "plate_lip")
ROBE = mat("Robe_Cloth", "cloth")
RAG = mat("Rag_Cloth", "rag")
WRAP = mat("Wrap_Cloth", "wrap")
FIRE = mat("Furnace_Glow", "accent")
HOT = mat("Core_Glow", "hot")
CHAIN = mat("Chain_Metal", "chain")
INK = mat("Seam_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
N = B["Neck"]

TOP, HEM = Y(1.0), Y(0.28)
flare = lambda t: 1.05 + 0.5 * t
PANELS = (("CoatSkirt_L", 14.0, 104.0), ("CoatSkirt_B", -90.0, 116.0), ("CoatSkirt_R", 166.0, 104.0), ("CoatSkirt_F", 90.0, 60.0))
chains = {n: ("Hips", skirt_chain(d, TOP, HEM if n[-1] != "F" else Y(0.42), flare)) for n, d, _s in PANELS}
back = skull(-90, -18, 0.03)
chains["Mane"] = ("Head", [back, back + Vector((0, -0.12, -0.05)), back + Vector((0.01, -0.26, -0.08)), back + Vector((0.02, -0.4, -0.12))])
begin(chains)

# ---- robe: two layers, burnt hem ----------------------------------------------------------------------------------------------------------------
shell("Robe", ROBE, trunk_surf, steps(-180, 180, 18), [Y(v) for v in (0.98, 1.08, 1.18, 1.3, 1.42)], 0.016, "Spine", 0.0, True)
for name, deg, span in PANELS:
	if name[-1] != "F":
		skirt("Skirt", ROBE, name, deg, span, TOP, HEM, flare, 8, 5, 0.12, trim=(FIRE, 0.03), lift=0.01)
	short = lambda t: flare(t * 0.6) + 0.06
	skirt("Rag", RAG, name, deg, span, TOP, Y(0.62) if name[-1] != "F" else Y(0.42), short if name[-1] != "F" else (lambda t: flare(t) + 0.03), 6, 4, 0.13, lift=0.026 if name[-1] != "F" else 0.034)
drape("Scarf", RAG, [(N.y - 0.075, 0.185, 0.145, N.z + 0.02, 0.075), (N.y - 0.035, 0.17, 0.135, N.z + 0.02, 0.055), (N.y + 0.0, 0.135, 0.115, N.z + 0.018, 0.04), (N.y + 0.03, 0.1, 0.095, N.z + 0.014, 0.025)], "UpperChest", folds=0.014)

# ---- the furnace: a glowing chest behind a barred, ridged breastplate --------------------------------------------------------------------------------
shell("Furnace", FIRE, trunk_surf, steps(28, 152, 10), [Y(1.13), Y(1.24), Y(1.35)], 0.024, "Chest", 0.0)
shell("Furnace", HOT, trunk_surf, steps(70, 110, 4), [Y(1.17), Y(1.31)], 0.0255, "Chest", 0.0)
keel = lambda u, v: 0.036 + 0.022 * max(0.0, math.sin(math.radians(u))) ** 8
for flip in (1, -1):
	m = lambda pts: [(90 + flip * u, Y(v)) for u, v in pts]
	plate("Breast", IRON, EDGE, trunk_surf, m([(0, 1.39), (30, 1.4), (58, 1.385), (64, 1.335), (0, 1.335)]), "UpperChest", 0.0, keel, 0.007, 0.006)
	plate("Breast", IRON, EDGE, trunk_surf, m([(0, 1.145), (62, 1.165), (80, 1.12), (40, 1.075), (0, 1.045)]), "Chest", 0.0, keel, 0.008, 0.007)
	plate("Breast", IRON, EDGE, trunk_surf, m([(56, 1.35), (86, 1.33), (90, 1.13), (56, 1.15)]), "Chest", 0.0, keel, 0.007, 0.006)
	for u in (0, 14, 27, 40):
		plate("Grate", IRON, EDGE, trunk_surf, m([(u - 3.6, 1.345), (u + 3.6, 1.345), (u + 3.6, 1.135), (u - 3.6, 1.135)]) if u else [(86, Y(1.345)), (94, Y(1.345)), (94, Y(1.135)), (86, Y(1.135))], "Chest", 0.026, keel, 0.003, 0.004)
	line("PackStrap", WRAP, trunk_surf, m([(44, 1.43), (46, 1.38)]), 0.03, 0.046, "UpperChest", taper=False)

for side, sgn in SIDES:
	ua = upper_arm(side)
	shell("Sleeve", ROBE, ua, steps(0, 360, 12), [-0.15, 0.3, 0.7, 1.04], lambda u, v: 0.018 + 0.012 * v, side + "UpperArm", 0.0, True)
	shell("SleeveRag", RAG, ua, steps(-115, 115, 12), [-0.34, -0.1, 0.2, 0.5], lambda u, v: 0.036 + 0.026 * max(0.0, v), side + "UpperArm", 0.005, True)
	for k in range(9):
		u0 = -112 + 25 * k
		p, q, r = ua(u0, 0.49, 0.048), ua(u0 + 24, 0.49, 0.048), ua(u0 + 12, random.uniform(0.62, 0.82), 0.052)
		v = [p, q, r, p.lerp(q, 0.5) - UP * 0.001]
		for face in (1.0, -1.0):
			add("SleeveRag", RAG, v[:3], outward(v[:3], [(0, 1, 2)], lambda c, ua=ua, face=face: (c - ua(0, 0.5, -0.046).lerp(ua(180, 0.5, -0.046), 0.5)) * face), side + "UpperArm")
	fa = forearm(side)
	wraps("Wraps", WRAP, fa, 0.02, 0.86, 6, 0.012, side + "LowerArm", 9, 0.016)
	band("Cuff", IRON, fa, lambda u: 0.84, 0.045, 0.03, side + "LowerArm", 12, 0.006, False)
	for u in (0, 90, 180, 270):
		cone("CuffRivet", EDGE, fa(u, 0.93, 0.034), fa(u, 0.93, 0.05) - fa(u, 0.93, 0.03), 0.014, 0.01, side + "LowerArm", 4)
	hd, mp = B[side + "Hand"], B[side + "MiddleProximal"]
	wraps("Wraps", WRAP, limb(hd, mp, 0.031, 0.036, UP, FRONT, 1.2), 0.0, 0.85, 3, 0.002, side + "Hand", 8, 0.006)
	shell("Trouser", ROBE, thigh(side), steps(0, 360, 10), [0.0, 0.5, 1.0], 0.02, side + "UpperLeg", 0.0, True)
	band("KneeWrap", WRAP, shin(side), lambda u: 0.02 + 0.02 * math.cos(math.radians(u * 3)), 0.09, 0.03, side + "LowerLeg", 10, 0.008, False)
legs(IRON, EDGE, INK, knee=0.03, shin_h=0.016, point=0.012)

# ---- chains: links alternate flat and upright ---------------------------------------------------------------------------------------------------------------
def link(c, d, n, bone):
	"""One link: a squared ring of four bars along d, lying across n."""
	d, n = d.normalized(), n.normalized()
	s = n.cross(d).normalized()
	o = [c + d * a * 0.02 + s * b * 0.0125 for a, b in ((-1, -0.6), (-0.6, -1), (0.6, -1), (1, -0.6), (1, 0.6), (0.6, 1), (-0.6, 1), (-1, 0.6))]
	i = [c + (p - c) * 0.52 for p in o]
	v = [p + n * h for p in o + i for h in (0.0042, -0.0042)]
	f = []
	for k in range(8):
		j = (k + 1) % 8
		f += [(2 * k, 2 * j, 2 * j + 1, 2 * k + 1), (16 + 2 * k, 16 + 2 * j, 2 * j, 2 * k), (2 * k + 1, 2 * j + 1, 17 + 2 * j, 17 + 2 * k)]
	add("Chain", CHAIN, v, outward(v, f, lambda q: q - c if abs((q - c).dot(n)) < 0.003 else n * (q - c).dot(n)), bone)


for y0, dip, ph, h in ((1.045, 0.012, 90, 0.034), (1.0, 0.045, 30, 0.046), (0.985, 0.045, 150, 0.052)):
	pts = [trunk_surf(360 * k / 30, Y(y0) + dip * math.cos(math.radians(360 * k / 30 - ph)), h) for k in range(30)]
	for k, p in enumerate(pts):
		out = Vector((p.x, 0, p.z - HIP_CZ)).normalized()
		d = pts[(k + 1) % 30] - pts[k - 1]
		link(p, d, out if k % 2 else d.cross(out), "Hips")
hang = hip_point(62, Y(0.99), 1.3)
for k in range(7):
	link(hang + Vector((0, -0.034 * k, 0.004 * k)), Vector((0, -1, 0)), FRONT if k % 2 else Vector((1, 0, 0)), "Hips" if k < 2 else "CoatSkirt_F_0")

# ---- the helm --------------------------------------------------------------------------------------------------------------------------------------------------------
helm = lambda az, y, h: Vector((math.cos(math.radians(az)) * (0.104 + h), y, SKULL_C.z + math.sin(math.radians(az)) * (0.122 + h + 0.014 * max(0.0, math.sin(math.radians(az))) ** 12)))
helm.metric = lambda _u, _v: (math.radians(1.0) * 0.11, 1.0)
E0, CH, BR = EYE_Y, EYE_Y - 0.095, EYE_Y + 0.05
shell("HelmDark", INK, helm, steps(20, 160, 10), [CH + 0.01, E0, BR], 0.006, "Head", 0.0)
paintable = lambda pts, h, m: add("HelmFire", m, [helm(90 + u, E0 + v, h) for u, v in pts], outward([helm(90 + u, E0 + v, h) for u, v in pts], [tuple(range(len(pts)))], lambda _c: FRONT), "Head")
for flip in (1, -1):
	paintable([(0, 0.012), (flip * 12, 0.016), (flip * 40, 0.028), (flip * 40, 0.012), (flip * 14, 0.0), (flip * 5, -0.02), (flip * 3, -0.07), (0, -0.075)], 0.0085, FIRE)
	paintable([(0, 0.008), (flip * 12, 0.011), (flip * 28, 0.018), (flip * 12, 0.004), (0, -0.03)], 0.0095, HOT)
	m = lambda pts: [(90 + flip * u, E0 + v) for u, v in pts]
	plate("Helm", IRON, EDGE, helm, m([(5, -0.022), (13, -0.002), (44, 0.008), (92, 0.012), (92, -0.055), (58, -0.07), (30, -0.095), (4, -0.115)]), "Head", 0.0, 0.017, 0.006, 0.005, 15.0)
	for u in (18, 29):
		line("Helm", INK, helm, m([(u, -0.022), (u - 1, -0.075)]), 0.007, 0.0178, "Head", taper=False)
	plate("Helm", IRON, EDGE, helm, m([(0, 0.022), (14, 0.022), (46, 0.034), (92, 0.036), (92, 0.075), (40, 0.075), (0, 0.092)]), "Head", 0.0, 0.021, 0.007, 0.006, 15.0)
	cone("Rivet", EDGE, helm(90 + flip * 62, E0 + 0.056, 0.02), helm(90 + flip * 62, E0 + 0.056, 0.04) - helm(90 + flip * 62, E0 + 0.056, 0.02), 0.016, 0.011, "Head", 6)
shell("Helm", IRON, helm, steps(182, 358, 10), [E0 - 0.02, E0 + 0.03, E0 + 0.08], 0.014, "Head", 0.006)
shell("HelmNape", IRON, helm, steps(196, 344, 8), [E0 - 0.045, E0 - 0.012], lambda u, v: 0.03 if v < E0 - 0.03 else 0.018, "Head", 0.006)
H0, H1 = E0 + 0.07, E0 + 0.38
crown = lambda az, y, h: Vector((math.cos(math.radians(az)) * (0.098 - 0.034 * min(1.0, (y - H0) / 0.24) + 0.008 * max(0.0, (y - H0 - 0.26) / 0.05) + h), y, SKULL_C.z + 0.02 * (y - H0) / 0.31 + math.sin(math.radians(az)) * (0.116 - 0.05 * min(1.0, (y - H0) / 0.24) + 0.008 * max(0.0, (y - H0 - 0.26) / 0.05) + h)))
crown.metric = lambda _u, _v: (math.radians(1.0) * 0.08, 1.0)
shell("Chimney", INK, crown, steps(0, 360, 16), [H0 - 0.01, H0 + 0.12, H0 + 0.24, H1 - 0.02], 0.0, "Head", 0.0)
for k in range(8): # flutes: ribs with ink between them
	a = 45 * k + 22.5
	plate("Chimney", IRON, EDGE, crown, [(a - 18, H0 + 0.0), (a + 18, H0 + 0.0), (a + 17, H1 - 0.06), (a, H1 - 0.03), (a - 17, H1 - 0.06)], "Head", 0.0, 0.007, 0.006, 0.005, 20.0)
shell("ChimneyLip", EDGE, crown, steps(0, 360, 16), [H1 - 0.035, H1], 0.009, "Head", 0.012)
glow = [crown(22.5 * k, H1 - 0.012, -0.003) for k in range(16)]
add("ChimneyFire", FIRE, glow, outward(glow, [tuple(range(16))], lambda _c: UP), "Head")

# ---- hair: a grey mane under the nape, two locks over the collar -------------------------------------------------------------------------------------------------------
strand(HAIR, "Mane", 0.055, 0.05, 7, Vector((1, 0, 0)), 0.45)
for sgn in (1.0, -1.0):
	for k in range(4):
		az = -90 + sgn * (34 + 22 * k)
		p = skull(az, -22, 0.012)
		lock(HAIR, p, Vector((0.35 * sgn, -0.9, -0.3 + 0.16 * k)), 0.26 - 0.02 * k, 0.026, Vector((0.05 * sgn, 0.0, -0.06 + 0.05 * k)), "Head", 4)
	lock(HAIR, Vector((0.09 * sgn, E0 - 0.07, SKULL_C.z + 0.02)), Vector((0.1 * sgn, -1.0, 0.28)), 0.25, 0.024, Vector((0.02 * sgn, 0.0, 0.05)), "Head", 4)
finish()
