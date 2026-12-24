# Block H: 10 Maelith, the Frozen Oracle (docs/roster/roster_sheet.png, small front and side only). A crown of ice blades, an ice-pale
# face, long straight black hair, layered dark plate with shoulder lames, ice-edged coat panels over plated legs.
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from roster_wear import *

PLATE = mat("Plate_Steel", "plate")
EDGE = mat("PlateLip_Steel", "plate_lip")
CLOTH = mat("Coat_Cloth", "cloth")
DEEP = mat("Lining_Cloth", "deep")
ICE = mat("Ice_Glow", "accent")
FROST = mat("Frost_Glow", "frost")
WRAP = mat("Wrap_Cloth", "deep")
INK = mat("Seam_Ink", "ink_gap")
HAIR = mat("Hair_HAIR", "hair")
N = B["Neck"]

TOP, HEM = Y(1.0), Y(0.3)
flare = lambda t: 1.03 + 0.5 * t
PANELS = (("CoatSkirt_L", 16.0, 84.0), ("CoatSkirt_B", -90.0, 124.0), ("CoatSkirt_R", 164.0, 84.0))
chains = {"%s" % n: ("Hips", skirt_chain(d, TOP, HEM, flare)) for n, d, _s in PANELS}
nape = skull(-90, 0, 0.012)
for name, x in (("HairL", 0.05), ("HairR", -0.05)):
	chains[name] = ("Head", [nape + Vector((x, 0, 0)), Vector((x * 1.35, N.y - 0.03, -0.135)), Vector((x * 1.5, N.y - 0.22, -0.16)), Vector((x * 1.45, N.y - 0.42, -0.15))])
begin(chains)

for name, deg, span in PANELS:
	at = lambda u, t, deg=deg, span=span: hip_point(deg + span * (u - 0.5), TOP + (HEM + 0.1 * (1.0 - abs(u - 0.5) * 2.0) * (deg != -90.0) - TOP) * t, flare(min(1.15, t)))
	sheet("Coat", CLOTH, DEEP, at, [(0.0, name), (1.0, name)], 7 if span < 100 else 9, 6, 0.1, trim=(ICE, 1), inside=0.007)
	for e in (0.0, 1.0):
		v, w = [], []
		for i in range(8):
			t = i / 7
			for k in (e, e + (0.07 if e == 0.0 else -0.07)):
				p = at(k, t)
				v.append(p + Vector((p.x, 0, p.z - HIP_CZ)).normalized() * 0.004)
				w.append(chain_weight(name, t))
		add("CoatTrim", ICE, v, outward(v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(7)], lambda c: Vector((c.x, 0, c.z - HIP_CZ))), w)
for wd, m, h, end in ((1.0, ICE, 0.02, 0.5), (0.74, CLOTH, 0.0235, 0.53)): # the pointed tabard
	pts = [hip_point(90, Y(1.0) + (Y(end) - Y(1.0)) * i / 5, flare(i / 5 * 0.6)) + Vector((0, 0, h)) for i in range(6)]
	ribbon("Tabard", m, pts, [wd * 0.13] * 4 + [wd * 0.115, 0.006], Vector((1, 0, 0)), [{"Hips": 1.0 - 0.0 * i} for i in range(6)], Vector((0, 0, -1)))

# ---- cuirass, gorget, shoulders ------------------------------------------------------------------------------------------------------------------------
keel = lambda u, v: 0.02 + 0.016 * max(0.0, math.sin(math.radians(u))) ** 10
for flip in (1, -1):
	m = lambda pts: [(90 + flip * u, Y(v)) for u, v in pts]
	plate("Chest", PLATE, EDGE, trunk_surf, m([(0, 1.385), (34, 1.42), (62, 1.385), (70, 1.3), (36, 1.27), (0, 1.235)]), "UpperChest", 0.0, keel, 0.008, 0.007)
	plate("Chest", PLATE, EDGE, trunk_surf, m([(0, 1.24), (34, 1.265), (66, 1.27), (62, 1.2), (30, 1.17), (0, 1.14)]), "Chest", 0.0, lambda u, v: keel(u, v) - 0.006, 0.008, 0.007)
	plate("Belt", PLATE, EDGE, trunk_surf, m([(0, 1.03), (50, 1.07), (104, 1.05), (104, 0.99), (40, 0.975), (0, 0.925)]), "Hips", 0.0, 0.032, 0.008, 0.007)
	line("Frost", FROST, trunk_surf, m([(6, 1.36), (28, 1.325), (54, 1.34)]), 0.007, lambda u, v: keel(u, v) + 0.0012, "UpperChest")
	line("Seams", INK, trunk_surf, m([(26, 1.17), (32, 1.12), (24, 1.05)]), 0.0045, 0.008, "Spine")
cone("Gem", ICE, trunk_surf(90, Y(1.0), 0.034), Vector((0, -0.4, 1)), 0.03, 0.02, "Hips", 4)
drape("Gorget", PLATE, [(N.y - 0.055, 0.13, 0.112, N.z + 0.018, 0.04), (N.y - 0.005, 0.078, 0.076, N.z + 0.016, 0.02), (N.y + 0.048, 0.072, 0.072, N.z + 0.014, 0.01)], "UpperChest", folds=0.0)
for side, sgn in SIDES:
	pauldron(side, PLATE, EDGE, [(0.3, 0.6, 50, 0.022, 0.05), (0.1, 0.42, 58, 0.034, 0.05), (-0.16, 0.24, 68, 0.048, 0.05)])
	line("Frost", FROST, upper_arm(side), [(-46, 0.12), (0, 0.2), (46, 0.12)], 0.007, 0.0492, side + "UpperArm")
	th = thigh(side, 0.05)
	plate("Tasset", PLATE, EDGE, th, [(28, -0.05), (120, -0.05), (128, 0.3), (78, 0.5), (24, 0.32)], side + "UpperLeg", 0.0, 0.016, 0.009, 0.008)
	shell("Legging", DEEP, thigh(side), steps(0, 360, 10), [0.0, 0.5, 1.0], 0.006, side + "UpperLeg", 0.0, True)
bracers(PLATE, EDGE, WRAP, 0.3, 4)
legs(PLATE, EDGE, INK, knee=0.04, heel=0.03, point=0.04)

# ---- crown: a band and five blades of ice, the middle one tallest --------------------------------------------------------------------------------------------
band_at = lambda az, h, y: skull(az, 34, h) + Vector((0, y, 0))
rim = [(az, 0.014) for az in steps(-10, 190, 14)]
for y0, y1, m, h in ((-0.012, 0.014, ICE, 0.014), (-0.005, 0.007, FROST, 0.0165)):
	v = [band_at(az, h, y) for az, _h in rim for y in (y0, y1)]
	add("Crown", m, v, outward(v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(14)], lambda c: Vector((c.x, 0, c.z - SKULL_C.z))), "Head")
for az, ln, wd, lean in ((90, 0.21, 0.024, 0.0), (62, 0.15, 0.021, 0.16), (118, 0.15, 0.021, -0.16), (36, 0.19, 0.022, 0.34), (144, 0.19, 0.022, -0.34)):
	p = band_at(az, 0.014, 0.0)
	out = Vector((p.x, 0, p.z - SKULL_C.z)).normalized()
	feather(ICE, p, Vector((lean, 1.0, 0.0)) + out * 0.18, ln, wd, "Head", out, "Crown")
	feather(FROST, p + out * 0.006, Vector((lean, 1.0, 0.0)) + out * 0.18, ln * 0.6, wd * 0.45, "Head", out, "Crown")
	hang = p + out * 0.002
	feather(ICE, hang, Vector((0, -1.0, 0.0)) + out * 0.1, 0.035 if az == 90 else 0.022, 0.009, "Head", out, "Crown")

# ---- hair: parted, straight as rain ------------------------------------------------------------------------------------------------------------------------------
cap(HAIR)
for sgn in (1.0, -1.0):
	for k, (az, el, ln) in enumerate(((50, 34, 0.3), (38, 28, 0.42), (26, 22, 0.46), (12, 14, 0.44))):
		p = skull(90 - (90 - az) * sgn, el, 0.006)
		lock(HAIR, p, Vector((0.22 * sgn if k == 0 else 0.03 * sgn, -1.0, 0.1 - 0.05 * k)), ln, 0.027, Vector((0.0, 0.0, 0.0)), "Head", 4)
for el, count, ln in ((56, 7, 0.2), (26, 9, 0.24), (-2, 9, 0.24)):
	for k in range(count):
		az = 180 + 180 * k / (count - 1)
		p = skull(az, el, 0.003)
		o = (p - SKULL_C).normalized()
		lock(HAIR, p, Vector((o.x * 0.12, -1.0, o.z * 0.2)), ln, 0.036, Vector((0, 0, -0.02)))
strand(HAIR, "HairL", 0.052, 0.056, 8, Vector((1, 0, 0)), 0.4)
strand(HAIR, "HairR", 0.052, 0.056, 8, Vector((1, 0, 0)), 0.4)
finish()
