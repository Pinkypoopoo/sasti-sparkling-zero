# Block H step 1: Varkhen, the Ash Warden. Builds his parts on the base VRM rig and exports them as one GLB.
#   blender -b --factory-startup --python-exit-code 1 --python tools/roster/build_varkhen.py -- <rig.json> <out.glb>
# <rig.json> comes from tools/roster/dump_rig.gd (bone positions and body sizes of the base VRM, Y up, facing +Z).
# Every part is authored in that rest space and weighted to bones BY NAME; vrm_converter.gd grafts them onto the
# base skeleton (data/roster/varkhen.json says which base meshes are hidden and which spring chains are added).
# Plates are rigid (one bone each). Coat tails hang on three 3-bone CoatSkirt chains (VRM springs at runtime).
# The back blades are their own object "Prop_BackBlades" so the game can hide them (Tab 8, LOW).
import bpy
import bmesh
import json
import os
import math
import random
import sys
from mathutils import Vector, Matrix

assert bpy.app.version >= (5, 2, 0), "Blender 5.2+ required"
bpy.ops.wm.read_factory_settings(use_empty=True)

argv = sys.argv[sys.argv.index("--") + 1:]
RIG = json.load(open(argv[0]))
OUT = argv[1]
B = {k: Vector(v) for k, v in RIG["bones"].items()}
R = RIG["radius"]
random.seed(7)


def G(p):
	"""Rig space (Y up, +Z forward) -> Blender (Z up). The glTF exporter's +Y up maps it back."""
	return Vector((p[0], -p[2], p[1]))


def srgb(hexstr):
	h = hexstr.lstrip("#")
	c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
	return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


DATA = json.load(open(argv[2])) if len(argv) > 2 else {}
PAL = DATA.get("palette", {})
HEAD = DATA.get("head", {})  # the TARGET tier's own head (head_varkhen.py) in place of the base face with cap, spikes and scar
if HEAD:
	import os
	sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
	import head_varkhen
MATS = {}


def mat(name, hexstr):
	# The converter reads the role from the name: *_HAIR = hair, Armor/Metal/Belt/Boot = gloss mask, rest = cloth.
	if name not in MATS:
		m = bpy.data.materials.new(name)  # Blender 5: a new material already has its node tree
		bsdf = m.node_tree.nodes.get("Principled BSDF")
		bsdf.inputs["Base Color"].default_value = srgb(hexstr)
		bsdf.inputs["Roughness"].default_value = 0.8
		MATS[name] = m
	return MATS[name]


# ---- armature: the bones the parts use, plus the coat-tail chains ------------------------------------------
USED = ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]
PARENT = {"Spine": "Hips", "Chest": "Spine", "UpperChest": "Chest", "Neck": "UpperChest", "Head": "Neck",
	"LeftShoulder": "UpperChest", "LeftUpperArm": "LeftShoulder", "LeftLowerArm": "LeftUpperArm", "LeftHand": "LeftLowerArm",
	"RightShoulder": "UpperChest", "RightUpperArm": "RightShoulder", "RightLowerArm": "RightUpperArm", "RightHand": "RightLowerArm",
	"LeftUpperLeg": "Hips", "LeftLowerLeg": "LeftUpperLeg", "LeftFoot": "LeftLowerLeg", "LeftToes": "LeftFoot",
	"RightUpperLeg": "Hips", "RightLowerLeg": "RightUpperLeg", "RightFoot": "RightLowerLeg", "RightToes": "RightFoot"}
CHILD = {v: k for k, v in PARENT.items()}

# Step 1b: the rig is Varkhen's reshaped body (rig.json "bones"); heights below are measured on the base model and
# mapped onto him with Y() (base bone heights "bones_base" -> his), so every plate keeps its place on the taller body.
BB = {k: Vector(v) for k, v in RIG.get("bones_base", RIG["bones"]).items()}
_CHAIN = sorted({(0.0, 0.0)} | {(BB[k].y, B[k].y) for k in ("LeftFoot", "LeftLowerLeg", "LeftUpperLeg", "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head")})


def Y(y):
	"""A height on the base model -> the same place on this fighter's body."""
	for (a0, b0), (a1, b1) in zip(_CHAIN, _CHAIN[1:]):
		if y <= a1:
			return b0 + (b1 - b0) * (y - a0) / max(a1 - a0, 1e-6)
	return y + _CHAIN[-1][1] - _CHAIN[-1][0]


SH = B["LeftUpperArm"].x / BB["LeftUpperArm"].x  # shoulder spread vs the base (1.25 = 25% broader)
TORSO = {round(t[0], 2): t for t in RIG["torso"]}


def level(y):
	"""The torso row nearest a height on this body: [y, half width, front z, back z]."""
	return TORSO[min(TORSO, key=lambda k: abs(k - y))]


# Hip ring (the belt line) and the coat-tail panels: name, centre angle (0 = +X = the model's Left, 90 = front), span.
HIP_Y = Y(1.0)
hip = level(HIP_Y)
HIP_RX, HIP_CZ, HIP_RZ = hip[1] + 0.02, (hip[2] + hip[3]) * 0.5, (hip[2] - hip[3]) * 0.5 + 0.02
TAIL_JOINTS = [Y(0.98), Y(0.76), Y(0.54)]
TAIL_END = Y(0.30)
# Sheet: open at the front over the tabard. Step 1c: the side panels wrap further and overlap the back one (which
# sits a little inside them, so the overlaps never z-fight), and the hem flares to ~2x the hip width: the sheet's
# front silhouette is 0.63 m across at the hem (tools/roster/silhouette.sh), step 1b's was 0.40 m.
PANELS = [("L", 14.0, 112.0, 1.0), ("B", -90.0, 124.0, 0.985), ("R", 166.0, 112.0, 1.0)]
COAT_FLARE = 1.05


def coat_flare(y):
	"""Hem flare of the coat at height y: 1 at the hip line, 1 + COAT_FLARE at the hem; opens fast below the hips
	(power 0.8), as the sheet's coat does over the thighs."""
	t = min(1.0, max(0.0, 1.0 - (y - TAIL_END) / (HIP_Y - TAIL_END)))
	return 1.0 + COAT_FLARE * t ** 0.8


def hip_point(deg, y, flare=1.0):
	a = math.radians(deg)
	return Vector((math.cos(a) * HIP_RX * flare, y, HIP_CZ + math.sin(a) * HIP_RZ * flare))


COAT_DEPTH = 1.3  # user review of 1c: the coat 30% deeper seen from the side (full at the hem, none at the belt)


def coat_point(deg, y, inset=1.0):
	"""A point of the coat panel: the flared hip ellipse, deepened front to back."""
	p = hip_point(deg, y, coat_flare(y) * inset)
	t = min(1.0, max(0.0, 1.0 - (y - TAIL_END) / (HIP_Y - TAIL_END)))
	p.z = HIP_CZ + (p.z - HIP_CZ) * (1.0 + (COAT_DEPTH - 1.0) * t ** 0.5)
	return p


arm_data = bpy.data.armatures.new("VarkhenRig")
arm_obj = bpy.data.objects.new("Armature", arm_data)
bpy.context.scene.collection.objects.link(arm_obj)
bpy.context.view_layer.objects.active = arm_obj
bpy.ops.object.mode_set(mode="EDIT")
eb = {}
for name in USED:
	bone = arm_data.edit_bones.new(name)
	head = B[name]
	tail = B[CHILD[name]] if name in CHILD else head + Vector((0, 0.06, 0))
	if (tail - head).length < 0.01:
		tail = head + Vector((0, 0.05, 0))
	bone.head, bone.tail = G(head), G(tail)
	eb[name] = bone
for name, parent in PARENT.items():
	eb[name].parent = eb[parent]
# TARGET: three chains across each panel instead of one (the letter after the side), so the cloth can ripple and wrap round a leg; a chain down
# the front flap; two belt ends. Their joints: target_cloth.gd.
ACROSS = [("a", -0.34), ("b", 0.0), ("c", 0.34)] if HEAD else [("", 0.0)]
for side, deg, span, inset in PANELS:
	for col, shift in ACROSS:
		prev = eb["Hips"]
		for i, y in enumerate(TAIL_JOINTS):
			bone = arm_data.edit_bones.new("CoatSkirt_%s%s_%d" % (side, col, i))
			nxt = TAIL_JOINTS[i + 1] if i + 1 < len(TAIL_JOINTS) else TAIL_END
			bone.head, bone.tail = G(coat_point(deg + span * shift, y, inset)), G(coat_point(deg + span * shift, nxt, inset))
			bone.parent = prev
			prev = bone
FLAP = [Y(1.0), Y(0.88), Y(0.76), Y(0.62)]
STRAPS = {"StrapA": (52.0, Y(0.985), 0.36), "StrapB": (38.0, Y(0.975), 0.28)}  # angle on the hip ring, top, length


def flap_point(y):
	return hip_point(90, y, 1.02 + 0.12 * (1.0 - (y - FLAP[-1]) / (FLAP[0] - FLAP[-1]))) + Vector((0, 0, 0.012))


def strap_point(name, t):
	deg, top_y, length = STRAPS[name]
	return hip_point(deg, top_y - length * t, 1.16 + 0.14 * t) + Vector((0, 0, 0.02))


if HEAD:
	for name, spots in [("Flap", [flap_point(y) for y in FLAP])] + [(n, [strap_point(n, t) for t in (0.0, 0.34, 0.67, 1.0)]) for n in STRAPS]:
		prev = eb["Hips"]
		for i in range(len(spots) - 1):
			bone = arm_data.edit_bones.new("%s_%d" % (name, i))
			bone.head, bone.tail = G(spots[i]), G(spots[i + 1])
			bone.parent = prev
			prev = bone
if HEAD:
	import numpy as np
	for chain, joints in head_varkhen.CHAINS.items():
		at = [Vector(p) for p in head_varkhen.rig(np.array(joints, float))]
		prev = eb["Head"]
		for i in range(len(at) - 1):
			bone = arm_data.edit_bones.new("%s_%d" % (chain, i))
			bone.head, bone.tail = G(at[i]), G(at[i + 1])
			bone.parent = prev
			prev = bone
bpy.ops.object.mode_set(mode="OBJECT")

PARTS = []
DETAIL = int(DATA.get("detail", 1))  # 2 on the TARGET tier's own model (tools/roster/build_target.sh): rounder plates, a finer coat


def part(name, material, verts, faces, weights, smooth=False, thick=None):
	"""verts in rig space; weights: one {bone: w} per vertex (or one dict for a rigid part).
	thick: per vertex +1 / -1 / 0 = on the +Z / -Z slab face / neither. Exported as the colour attribute "Thick"
	(red = +1, green = -1); the game pushes those faces apart along rest Z (Tab 8 fighter_blade_thick_cm)."""
	me = bpy.data.meshes.new(name)
	me.from_pydata([G(v) for v in verts], [], faces)
	me.materials.append(material)
	if thick is not None:
		attr = me.color_attributes.new(name="Thick", type="FLOAT_COLOR", domain="POINT")
		flat = []
		for s in thick:
			flat += [1.0 if s > 0 else 0.0, 1.0 if s < 0 else 0.0, 0.0, 1.0]
		attr.data.foreach_set("color", flat)
		me.color_attributes.active_color_name = "Thick"
		me.color_attributes.default_color_name = "Thick"
	me.update()
	if DETAIL > 1 and name.startswith(("Coat", "Tabard", "Ember")):
		import bmesh
		bm = bmesh.new()
		bm.from_mesh(me)
		layer = bm.verts.layers.int.new("src")
		for i, vert in enumerate(bm.verts):
			vert[layer] = i + 1
		bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True, smooth=0.6)
		near = [Vector(co) for co in (G(p) for p in verts)]
		per0 = weights if isinstance(weights, list) else [weights] * len(verts)
		grown = []
		for vert in bm.verts:
			order = sorted(range(len(near)), key=lambda k: (near[k] - vert.co).length_squared)[:2]
			d = [max((near[k] - vert.co).length, 1e-5) for k in order]
			w = {}
			for k, dist in zip(order, d):
				for bone_name, share in per0[k].items():
					w[bone_name] = w.get(bone_name, 0.0) + share * (1.0 / dist)
			total = sum(w.values())
			grown.append({b: s / total for b, s in w.items()})
		bm.to_mesh(me)
		bm.free()
		weights = grown
		verts = [None] * len(grown)
		smooth = True
	obj = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(obj)
	if smooth:
		me.shade_smooth()
		me.set_sharp_from_angle(angle=math.radians(50))
	else:
		me.shade_flat()
	per = weights if isinstance(weights, list) else [weights] * len(verts)
	for i, wd in enumerate(per):
		for bone, w in wd.items():
			vg = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
			vg.add([i], w, "REPLACE")
	obj.parent = arm_obj
	mod = obj.modifiers.new("Armature", "ARMATURE")
	mod.object = arm_obj
	PARTS.append(obj)
	return obj


def frame(axis):
	"""Two unit vectors perpendicular to axis; u leans toward +Y (up), so arc angle 90 = top."""
	axis = axis.normalized()
	ref = Vector((0, 1, 0)) if abs(axis.y) < 0.9 else Vector((0, 0, 1))
	v = axis.cross(ref).normalized()
	u = v.cross(axis).normalized()
	return u, v


def shell(p0, p1, r0, r1, a0, a1, segs, thick, squash=1.0, rings=2, flare_fn=None):
	"""A closed plate: part of a (tapered, elliptic) tube between p0 and p1, arc a0..a1 degrees, with thickness.
	Angle 0 = the u axis (up-ish), 90 = v. Returns verts, faces."""
	axis = p1 - p0
	u, v = frame(axis)
	verts, faces = [], []
	segs, rings = segs * DETAIL, (rings - 1) * DETAIL + 1
	cols = segs + 1
	for layer, dr in enumerate((0.0, -thick)):
		for ri in range(rings):
			t = ri / (rings - 1)
			c = p0 + axis * t
			r = r0 + (r1 - r0) * t + dr
			if flare_fn:
				r *= flare_fn(t)
			for si in range(cols):
				a = math.radians(a0 + (a1 - a0) * si / segs)
				verts.append(c + u * math.cos(a) * r + v * math.sin(a) * r * squash)
	n = rings * cols

	def idx(layer, ri, si):
		return layer * n + ri * cols + si
	full = abs(a1 - a0) >= 359.0
	for ri in range(rings - 1):
		for si in range(segs):
			faces.append((idx(0, ri, si), idx(0, ri, si + 1), idx(0, ri + 1, si + 1), idx(0, ri + 1, si)))
			faces.append((idx(1, ri, si), idx(1, ri + 1, si), idx(1, ri + 1, si + 1), idx(1, ri, si + 1)))
	for si in range(segs):  # ring rims
		faces.append((idx(0, 0, si), idx(1, 0, si), idx(1, 0, si + 1), idx(0, 0, si + 1)))
		r_last = rings - 1
		faces.append((idx(0, r_last, si), idx(0, r_last, si + 1), idx(1, r_last, si + 1), idx(1, r_last, si)))
	if not full:  # side rims
		for ri in range(rings - 1):
			for si in (0, segs):
				q = (idx(0, ri, si), idx(0, ri + 1, si), idx(1, ri + 1, si), idx(1, ri, si))
				faces.append(q if si == 0 else tuple(reversed(q)))
	return verts, faces


def rigid(name, material, vf, bone, smooth=False):
	return part(name, material, vf[0], vf[1], {bone: 1.0}, smooth, vf[2] if len(vf) > 2 else None)


PLATE = mat("Varkhen_Plate_Armor", PAL.get("plate", "#24222A"))
EDGE = mat("Varkhen_PlateEdge_Armor", PAL.get("plate_edge", "#4A4650"))
COAT = mat("Varkhen_Coat_Cloth", PAL.get("coat", "#121016"))
EMBER = mat("Varkhen_Ember_Cloth", PAL.get("ember", "#FF482B"))
BANDAGE = mat("Varkhen_Bandage_Cloth", PAL.get("bandage", "#B8A894"))
LEATHER = mat("Varkhen_Strap_Belt", PAL.get("leather", "#3B2A22"))
HAIR = mat("Varkhen_Spikes_HAIR", PAL.get("hair", "#0E0D12"))
SCAR = mat("Varkhen_Scar_Cloth", PAL.get("scar", "#7A3A36"))
BLADE = mat("Varkhen_Blade_Metal", PAL.get("blade", "#2E2C34"))
BLADE_EDGE = mat("Varkhen_BladeEdge_Metal", PAL.get("blade_edge", "#9A96A2"))

def cones(name, material, specs, bone, sides=5):
	sides *= DETAIL
	"""specs: (base, direction, length, radius). One rigid object of pointed cones (spikes, horns)."""
	verts, faces = [], []
	for base, direction, length, radius in specs:
		direction = direction.normalized()
		u, v = frame(direction)
		b0 = len(verts)
		for s in range(sides):
			a = 2 * math.pi * s / sides
			verts.append(base + (u * math.cos(a) + v * math.sin(a)) * radius - direction * 0.008)
		verts.append(base + direction * length)
		for s in range(sides):
			faces.append((b0 + s, b0 + (s + 1) % sides, b0 + sides))
	return rigid(name, material, (verts, faces), bone)


# ---- pauldrons (sheet: massive, a domed cap with a spiked crest and lames stepping down the upper arm) ------------
# Step 1c: ~1.6x step 1b (the user's call: oversize the armour, not the body). The cap is a bell, narrow where it
# meets the cowl and full over the arm; each lame tucks under the one above and stands off the arm by its radius; the
# arcs narrow down the arm so a bent forearm clears the front, and the last lame ends above the elbow.
PAUL = 1.6
for side, sgn in (("Left", 1.0), ("Right", -1.0)) if DETAIL == 1 else ():
	ua, la = B[side + "UpperArm"], B[side + "LowerArm"]
	along = (la - ua).normalized()
	r = R[side + "UpperArm"]
	lift = Vector((0, 0.026 * PAUL, 0))
	# (start along the arm, length, radius off the arm axis, arc half-angle, rings, bell profile)
	layers = ((-0.07, 0.14, r + 0.088 * PAUL, 116, 4, True), (0.045, 0.085, r + 0.07 * PAUL, 110, 2, False),
		(0.105, 0.07, r + 0.058 * PAUL, 104, 2, False), (0.155, 0.06, r + 0.046 * PAUL, 98, 2, False))
	for k, (start, length, rad, half, rings, bell) in enumerate(layers):
		p0 = ua + along * start + lift * (1.0 - 0.3 * k)
		p1 = p0 + along * length
		prof = (lambda t: 0.58 + 0.42 * math.sin(t * math.pi * 0.5) ** 0.5) if bell else None
		rigid("Pauldron_%s_%d" % (side, k), PLATE if k % 2 == 0 else EDGE,
			shell(p0, p1, rad, rad * 0.92, -half, half, 12 if bell else 10, 0.012, 0.92, rings=rings, flare_fn=prof), side + "UpperArm")
	crest = []
	for j, (t, ln) in enumerate(((-0.03, 0.11), (0.02, 0.1), (0.07, 0.08))):
		base = ua + along * t + lift + Vector((0, (r + 0.088 * PAUL) * (0.72 + 0.12 * j), 0))
		# Up the arm toward the shoulder and outward: on a lowered arm the spikes stand up, as on the sheet.
		crest.append((base, Vector((0, 0.7, 0)) - along * 0.6 + Vector((0, 0, -0.15 * (j - 1))), ln, 0.022))
	cones("PauldronSpikes_%s" % side, EDGE, crest, side + "UpperArm")

# The TARGET tier's own plates (order of 2026-12-27): low where they meet the neck, so eyes and mouth stay free from both sides in stance, guard and light
# combo (tools/face_free.gd measures it), and wider from plate to plate down the arm, so the outline stays heavy. They sit turned to the back, the cap follows
# the arm only in part, and the spikes point back and outward, never at his face.
# (start along the arm, length, height off the arm axis there and at its lower edge, arc half-angle, rings, share of the upper arm)
LOW_PLATES = ((-0.030, 0.100, 0.030, 0.066, 104, 4, 0.55), (0.050, 0.090, 0.052, 0.096, 106, 3, 0.80), (0.120, 0.080, 0.054, 0.096, 102, 3, 1.0), (0.180, 0.065, 0.044, 0.080, 96, 3, 1.0))
LOW_TURN = 24.0  # degrees to the back
for side, sgn in (("Left", 1.0), ("Right", -1.0)) if DETAIL > 1 else ():
	ua, la = B[side + "UpperArm"], B[side + "LowerArm"]
	along = (la - ua).normalized()
	r = R[side + "UpperArm"]
	u, v = frame(along)
	for k, (start, length, near, far, half, rings, share) in enumerate(LOW_PLATES):
		p0 = ua + along * start
		plate_vf = shell(p0, p0 + along * length, r + near, r + far, -half - LOW_TURN * sgn, half - LOW_TURN * sgn, 12 if k == 0 else 10, 0.012, 0.96, rings=rings)
		part("Pauldron_%s_%d" % (side, k), PLATE if k % 2 == 0 else EDGE, plate_vf[0], plate_vf[1], {side + "UpperArm": share, side + "Shoulder": 1.0 - share} if share < 1.0 else {side + "UpperArm": 1.0})
	crest = []
	for t, off, turn, ln in ((0.045, 0.058, 30.0, 0.115), (0.085, 0.066, 46.0, 0.13), (0.135, 0.066, 36.0, 0.10)):
		a = math.radians(-turn * sgn)
		out = u * math.cos(a) + v * math.sin(a)
		crest.append((ua + along * t + out * (r + off), out * 0.75 + along * 0.45 + Vector((0, 0, -0.45)), ln, 0.024))
	cones("PauldronSpikes_%s" % side, EDGE, crest, side + "UpperArm")

# ---- chest: breastplate (upper chest), two abdominal bands (chest), back plate, high coat collar ----------------
def trunk(y):
	keys = sorted(TORSO)
	lo = max([k for k in keys if k <= y] or [keys[0]])
	t = TORSO[lo]
	hw = min(t[1], 0.2)  # the dump leaves arms, hands and fingers out, so the width is the trunk's own
	return hw, (t[2] + t[3]) * 0.5, (t[2] - t[3]) * 0.5


def trunk_plate(name, material, rows, a0, a1, bone, segs=12, dip=0.0, keel=0.0):
	"""A plate round the trunk through rows [(height, standoff off the body)], bottom to top, 8 mm thick.
	dip > 0 pulls the edges down at the front centre (chevron plates); keel > 0 raises a ridge down the front centre."""
	verts, faces = [], []
	segs *= DETAIL
	cols = segs + 1
	nr = len(rows)
	last = nr - 1
	for layer, dt in enumerate((0.0, -0.008)):
		for ri, (y, pad) in enumerate(rows):
			hw, cz, rz = trunk(y)
			dr = pad + dt
			for si in range(cols):
				a = math.radians(a0 + (a1 - a0) * si / segs)
				front = max(0.0, math.sin(a))
				v_dip = dip * front ** 3 * (1.0 if ri in (0, last) else 0.5)
				ridge = keel * front ** 8
				verts.append(Vector((math.cos(a) * (hw + dr), y - v_dip, cz + math.sin(a) * (rz + dr) + ridge)))
	n = nr * cols

	def idx(layer, ri, si):
		return layer * n + ri * cols + si
	for ri in range(nr - 1):
		for si in range(segs):
			faces.append((idx(0, ri, si), idx(0, ri + 1, si), idx(0, ri + 1, si + 1), idx(0, ri, si + 1)))
			faces.append((idx(1, ri, si), idx(1, ri, si + 1), idx(1, ri + 1, si + 1), idx(1, ri + 1, si)))
	for si in range(segs):  # bottom and top rims
		faces.append((idx(0, 0, si), idx(0, 0, si + 1), idx(1, 0, si + 1), idx(1, 0, si)))
		faces.append((idx(0, last, si), idx(1, last, si), idx(1, last, si + 1), idx(0, last, si + 1)))
	for ri in range(nr - 1):  # side rims
		for si in (0, segs):
			q = (idx(0, ri, si), idx(1, ri, si), idx(1, ri + 1, si), idx(0, ri + 1, si))
			faces.append(q if si == segs else tuple(reversed(q)))  # same winding as step 1's bands
	return rigid(name, material, (verts, faces), bone)


def trunk_strip(name, material, rows, a0, a1, bone, segs, dip, keel):
	"""One-sided band on a trunk plate (same dip and keel rules, every row takes the full dip): a lit edge or an ink gap."""
	verts, faces = [], []
	segs *= DETAIL
	cols = segs + 1
	for y, pad in rows:
		hw, cz, rz = trunk(y)
		for si in range(cols):
			a = math.radians(a0 + (a1 - a0) * si / segs)
			front = max(0.0, math.sin(a))
			verts.append(Vector((math.cos(a) * (hw + pad), y - dip * front ** 3, cz + math.sin(a) * (rz + pad) + keel * front ** 8)))
	for ri in range(len(rows) - 1):
		for si in range(segs):
			faces.append((ri * cols + si, (ri + 1) * cols + si, (ri + 1) * cols + si + 1, ri * cols + si + 1))
	return rigid(name, material, (verts, faces), bone)


# Step 1c: the chest plate stands 4-5 cm off the body and closes in at the top under the cowl, so no gap shows from the
# third-person camera. User review of 1c: no gloss on the cuirass (its flat facets lit up as cream squares). As on the
# sheet it is one keeled breastplate over chevron lames: each plate overlaps the next, its lower edge catches the light
# and a dark ink gap runs under it. Names without "Armor" = no gloss mask (vrm_map.gd is_gloss_material).
CUIRASS = mat("Varkhen_Cuirass_Plate", PAL.get("cuirass", "#5A5857"))
CUIRASS_EDGE = mat("Varkhen_CuirassLip_Plate", PAL.get("plate_lip", "#979491"))
GAP = mat("Varkhen_CuirassGap_Ink", PAL.get("ink_gap", "#060508"))
# (name, bottom y, bottom pad, top y, top pad, arc, bone, dip, keel), top to bottom
LAMES = [
	("Breastplate", Y(1.262), 0.05, Y(1.445), 0.016, (-22, 202), "UpperChest", 0.05, 0.022),
	("Fauld_0", Y(1.198), 0.05, Y(1.285), 0.034, (-10, 190), "Chest", 0.052, 0.014),
	("Fauld_1", Y(1.136), 0.05, Y(1.222), 0.032, (-6, 186), "Chest", 0.052, 0.012),
	("Fauld_2", Y(1.072), 0.05, Y(1.16), 0.03, (0, 180), "Spine", 0.052, 0.01),
]
for li, (name, yb, pb, yt, pt, (a0, a1), bone, dip, keel) in enumerate(LAMES):
	rows = [(yb, pb), (yt, pt)] if li else [(yb, pb), (Y(1.34), 0.05), (Y(1.41), 0.042), (yt, pt)]
	trunk_plate(name, CUIRASS, rows, a0, a1, bone, 16 if li == 0 else 14, dip=dip, keel=keel)
	trunk_strip(name + "Lip", CUIRASS_EDGE, [(yb - 0.001, pb + 0.003), (yb + 0.011, pb + 0.0025)], a0, a1, bone, 16, dip, keel)
	if li + 1 < len(LAMES):
		_n, nb, npb, nt, npt, (g0, g1), nbone, ndip, nkeel = LAMES[li + 1]
		# On the next plate, right under this one's edge (which dips a little less / more than it: follow this edge).
		pad = npt + (npb - npt) * (nt - yb + 0.008) / (nt - nb) + 0.003
		trunk_strip(name + "Gap", GAP, [(yb - 0.022, pad + 0.002), (yb + 0.002, pad)], g0, g1, nbone, 16, dip, nkeel)
trunk_plate("Backplate", CUIRASS, [(Y(1.22), 0.034), (Y(1.38), 0.036), (Y(1.44), 0.014)], 198, 342, "UpperChest", 10)
trunk_strip("BackplateLip", CUIRASS_EDGE, [(Y(1.22) - 0.001, 0.037), (Y(1.22) + 0.011, 0.0372)], 198, 342, "UpperChest", 10, 0.0, 0.0)
# Sheet: a thick black scarf wound round the neck up to the chin (the coat's cowl); grows with the thicker neck.
neck = B["Neck"]
neck_grow = R["Neck"] - 0.0377
if HEAD:
	# TARGET: the collar ends well below the chin, stands open at the throat and higher at the nape.
	vs, fs = shell(neck + Vector((0, -0.060, 0.006)), neck + Vector((0, 0.020, -0.004)), 0.104 + neck_grow, 0.080 + neck_grow, 0, 360, 20, 0.012, 0.95, rings=4,
		flare_fn=lambda t: 1.0 + 0.10 * math.sin(math.pi * t) + 0.05 * t)
	for p in vs:
		a = math.atan2(p.x, p.z - neck.z)  # 0 = the throat
		up = max(0.0, (p.y - neck.y + 0.060) / 0.080)
		p.y += up * (0.022 * (1.0 - math.cos(a)) * 0.5 - 0.030 * max(0.0, 1.0 - abs(a) / 0.55))
	rigid("Cowl", COAT, (vs, fs), "UpperChest", smooth=True)
else:
	rigid("Cowl", COAT, shell(neck + Vector((0, -0.045, 0.005)), neck + Vector((0, 0.075, 0.012)), 0.092 + neck_grow, 0.072 + neck_grow, 0, 360, 14, 0.014, 0.92,
		rings=3, flare_fn=lambda t: 1.0 + 0.08 * math.sin(math.pi * t)), "UpperChest")

# ---- arms: bandaged forearms, gauntlets, hand plates -------------------------------------------------------------
for side in ("Left", "Right"):
	la, hd = B[side + "LowerArm"], B[side + "Hand"]
	along = (hd - la)
	r = R[side + "LowerArm"]
	# Sheet: the whole forearm is wrapped, elbow to gauntlet: overlapping turns, every other one standing proud.
	wrap_v, wrap_f = [], []
	for k in range(7):
		t0 = 0.03 + k * 0.078
		vf = shell(la + along * t0, la + along * (t0 + 0.09), r + 0.007 + 0.003 * (k % 2), r + 0.009 + 0.003 * (k % 2), 0, 360, 8, 0.004, 1.0)
		wrap_f += [tuple(i + len(wrap_v) for i in f) for f in vf[1]]
		wrap_v += vf[0]
	rigid("Bandage_%s" % side, BANDAGE, (wrap_v, wrap_f), side + "LowerArm")
	# Step 1c: heavy flared gauntlets (sheet: blocky cuffs twice the forearm), a thick rim, a bigger hand plate.
	# json "cuff": where it begins and ends on the forearm (1 = the wrist), how far it stands off there and there. Without it the big ones of the sheet,
	# whose rim lies over the back of the hand.
	c = DATA.get("cuff")
	if os.environ.get("SSZ_CUFF"): # trying sizes: from,to,near,far
		c = [float(x) for x in os.environ["SSZ_CUFF"].split(",")]
	if c:
		rigid("Gauntlet_%s" % side, PLATE, shell(la + along * c[0], la + along * c[1], r + c[2], r + c[3], 0, 360, 12, 0.008, 1.0,
			rings=3, flare_fn=lambda t: 1.0 + 0.06 * t * t), side + "LowerArm")
		rigid("GauntletRim_%s" % side, EDGE, shell(la + along * (c[1] - 0.035), la + along * (c[1] + 0.012), r + c[3] + 0.005, r + c[3] + 0.007, 0, 360, 12, 0.007, 1.0), side + "LowerArm")
	else:
		rigid("Gauntlet_%s" % side, PLATE, shell(la + along * 0.56, hd + along * 0.02, r + 0.03, r + 0.05, 0, 360, 12, 0.01, 1.0,
			rings=3, flare_fn=lambda t: 1.0 + 0.1 * t * t), side + "LowerArm")
		rigid("GauntletRim_%s" % side, EDGE, shell(hd - along * 0.03, hd + along * 0.035, r + 0.056, r + 0.06, 0, 360, 12, 0.01, 1.0), side + "LowerArm")
	hand_dir = (B[side + "MiddleProximal"] - hd)
	hs = hand_dir.length / max((BB[side + "MiddleProximal"] - BB[side + "Hand"]).length, 1e-6)  # his hands are bigger
	rigid("HandPlate_%s" % side, PLATE, shell(hd + hand_dir * (0.18 if c else 0.05), hd + hand_dir * (0.86 if c else 1.05), 0.036 * hs, 0.031 * hs, *((-44, 44, 5, 0.006, 1.2) if c else (-78, 78, 7, 0.008, 1.35))), side + "Hand")

# ---- legs: greaves, knee cops, boot shafts, sabatons ---------------------------------------------------------------
for side in ("Left", "Right"):
	kn, ft = B[side + "LowerLeg"], B[side + "Foot"]
	r = R[side + "LowerLeg"]
	down = ft - kn
	# Step 1c: thicker greaves standing ~3.5 cm off the shin, a big pointed knee cop, heavier boots.
	rigid("Greave_%s" % side, PLATE, shell(kn + down * 0.1, kn + down * 0.92, r + 0.036, r + 0.026, -20, 200, 12, 0.01, 1.0,
		rings=3, flare_fn=lambda t: 1.0 + 0.14 * math.sin(math.pi * t)), side + "LowerLeg")
	rigid("KneeCop_%s" % side, EDGE, shell(kn + Vector((0, 0.08, 0.012)), kn + Vector((0, -0.065, 0.026)), r + 0.05, r + 0.04, 0, 180, 10, 0.01, 1.0,
		rings=3, flare_fn=lambda t: 1.0 + 0.18 * math.sin(math.pi * t)), side + "LowerLeg")
	box = RIG["feet"][side + "Foot"]
	fx = box[0] + box[3] * 0.5
	heel = Vector((fx, box[1] + box[4] * 0.85, box[2] + 0.01))
	toe = Vector((fx, box[1] + 0.025, box[2] + box[5] - 0.005))
	rigid("BootShaft_%s" % side, LEATHER, shell(ft + Vector((0, -0.01, 0)), ft + Vector((0, 0.14, 0)), 0.06, 0.056, 0, 360, 12, 0.008, 1.0), side + "LowerLeg")
	mid = heel.lerp(toe, 0.45)
	rigid("Sabaton_%s" % side, PLATE, shell(heel, mid, 0.056, 0.05, 0, 360, 12, 0.008, 0.75), side + "Foot")
	rigid("SabatonToe_%s" % side, EDGE, shell(mid - (toe - heel) * 0.05, toe, 0.05, 0.03, 0, 360, 12, 0.008, 0.7), side + "Toes")

# ---- leather belts: one level, one slung low across the left hip, a buckle ----------------------------------------
def ring(name, material, y_at, width, pad, bone, segs=20):
	segs *= DETAIL
	verts, faces = [], []
	cols = segs
	for layer, dr in enumerate((pad, pad - 0.006)):
		for dy in (0.0, width):
			for si in range(cols):
				a = 2 * math.pi * si / segs
				x = math.cos(a) * (HIP_RX + dr - 0.02)
				z = HIP_CZ + math.sin(a) * (HIP_RZ + dr - 0.02)
				verts.append(Vector((x, y_at(x) + dy, z)))
	n = 2 * cols
	for si in range(segs):
		s1 = (si + 1) % segs
		faces.append((si, s1, cols + s1, cols + si))
		faces.append((n + si, n + cols + si, n + cols + s1, n + s1))
		faces.append((si, n + si, n + s1, s1))
		faces.append((cols + si, cols + s1, n + cols + s1, n + cols + si))
	return rigid(name, material, (verts, faces), bone)


ring("Belt_0", LEATHER, lambda x: Y(1.005), 0.034, 0.012, "Hips")
ring("Belt_1", LEATHER, lambda x: Y(0.955) - 0.11 * max(x, -0.05), 0.026, 0.02, "Hips")
ring("Belt_2", LEATHER, lambda x: Y(0.955) - 0.11 * max(-x, -0.05), 0.024, 0.026, "Hips")  # sheet: two belts crossing low

def chain_weight(name, heights, y):
	"""Weights down a hanging chain whose joints sit at the heights (top first, the last one is only the end)."""
	if y >= heights[0]:
		return {"Hips": 1.0}
	for i in range(len(heights) - 1):
		if y >= heights[i + 1] or i == len(heights) - 2:
			t = min(1.0, (heights[i] - y) / max(heights[i] - heights[i + 1], 1e-6))
			before = "Hips" if i == 0 else "%s_%d" % (name, i - 1)
			return {before: 0.5 - t, "%s_%d" % (name, i): 0.5 + t} if t < 0.5 else {"%s_%d" % (name, i): 1.0}


if HEAD:  # two belt ends with a steel tip
	for name in STRAPS:
		_deg, top_y, length = STRAPS[name]
		heights = [top_y - length * t for t in (0.0, 0.34, 0.67, 1.0)]
		sv, sf, sw = [], [], []
		n_rows = 13
		for dz in (0.0, -0.005):
			for i in range(n_rows):
				t = i / (n_rows - 1)
				p = strap_point(name, t)
				wide = 0.017 * (1.0 if t < 0.93 else 0.45)
				for dx in (-wide, wide):
					sv.append(p + Vector((dx, 0, dz)))
					sw.append(chain_weight(name, heights, p.y))
		for i in range(n_rows - 1):
			a, b = i * 2, (n_rows + i) * 2
			sf += [(a, a + 1, a + 3, a + 2), (b, b + 2, b + 3, b + 1), (a, a + 2, b + 2, b), (a + 1, b + 1, b + 3, a + 3)]
		cut = (n_rows - 3) * 4
		part("Strap_" + name, LEATHER, sv, sf[:cut], sw)
		part("StrapTip_" + name, EDGE, sv, sf[cut:], sw)

# Sheet: a torn dark tabard hanging in front from the belts (short, so a kick does not push through it).
tab_v, tab_f, tab_w = [], [], []
tab_rows = (Y(1.0), Y(0.86), Y(0.72)) if not HEAD else (Y(1.0), Y(0.94), Y(0.88), Y(0.82), Y(0.76), Y(0.69), Y(0.62))
tab_cols = 5
TAB_LO, TAB_HI = (Y(0.7) if not HEAD else FLAP[-1]), Y(1.0)
for ri, y in enumerate(tab_rows):
	for ci in range(tab_cols):
		a = 90 - 24 + 48 * ci / (tab_cols - 1)
		yy = y - (random.uniform(0.0, 0.06) if ri == len(tab_rows) - 1 and 0 < ci < tab_cols - 1 else 0.0)
		p = hip_point(a, yy, 1.02 + 0.12 * (1.0 - (yy - TAB_LO) / (TAB_HI - TAB_LO)))
		tab_v.append(p + Vector((0, 0, 0.01)))
		tab_w.append({"Hips": 1.0} if not HEAD else chain_weight("Flap", FLAP, yy))
for ri in range(len(tab_rows) - 1):
	for ci in range(tab_cols - 1):
		tab_f.append((ri * tab_cols + ci, ri * tab_cols + ci + 1, (ri + 1) * tab_cols + ci + 1, (ri + 1) * tab_cols + ci))
n_tab = len(tab_v)
part("Tabard", COAT, tab_v + [p - Vector((0, 0, 0.004)) for p in tab_v], tab_f + [tuple(reversed([i + n_tab for i in f])) for f in tab_f], tab_w + tab_w)

# Sheet: layered plates over each hip (tassets), riding the thigh.
for side, a0, a1 in (("Left", -165, -15), ("Right", 15, 165)):
	ul = B[side + "UpperLeg"]
	r = R[side + "UpperLeg"]
	for k in range(3):  # step 1c: three lames standing further out, so the hips carry the silhouette into the coat
		top = ul + Vector((0, 0.06 - 0.06 * k, 0))
		rigid("Tasset_%s_%d" % (side, k), PLATE if k % 2 == 0 else EDGE, shell(top, top + Vector((0, -0.09, 0)), r + 0.07 - 0.006 * k, r + 0.084 - 0.006 * k, a0, a1, 10, 0.01, 1.0), side + "UpperLeg")
front = hip_point(90, Y(1.005))
bx = [Vector((front.x + dx, front.y + dy, front.z + 0.004 + dz)) for dz in (0.0, 0.012) for dy in (0.0, 0.034) for dx in (-0.022, 0.022)]
rigid("Buckle", EDGE, (bx, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]), "Hips")

# ---- torn coat tails: three panels on the CoatSkirt chains, frayed ember ends -------------------------------------
def tail_weight(side, y):
	if y >= TAIL_JOINTS[0]:
		return {"Hips": 1.0}
	j = TAIL_JOINTS + [TAIL_END]
	for i in range(len(TAIL_JOINTS)):
		if y >= j[i + 1]:
			t = (j[i] - y) / (j[i] - j[i + 1])
			w = {"CoatSkirt_%s_%d" % (side, i): 1.0 - t}
			if i + 1 < len(TAIL_JOINTS):
				w["CoatSkirt_%s_%d" % (side, i + 1)] = t
			else:
				w = {"CoatSkirt_%s_%d" % (side, i): 1.0}
			return w
	return {"CoatSkirt_%s_2" % side: 1.0}


def across_weight(side, across, y):
	"""TARGET: shared between the two nearest of the panel's three chains (across -0.5 .. 0.5)."""
	if not HEAD:
		return tail_weight(side, y)
	x = min(2.0, max(0.0, (across + 0.34) / 0.34))
	i = min(1, int(x))
	out = {}
	for col, share in ((ACROSS[i][0], 1.0 - (x - i)), (ACROSS[i + 1][0], x - i)):
		for bone, w in tail_weight(side + col, y).items():
			if w * share > 0.0:
				out[bone] = out.get(bone, 0.0) + w * share
	return out


EMBER_BAND = 0.12  # step 1c: a heavier burnt hem (was 0.09)
for side, deg, span, inset in PANELS:
	cols = 9
	rows_y = [HIP_Y + 0.02, Y(0.9), Y(0.76), Y(0.62), Y(0.48), TAIL_END + EMBER_BAND]
	coat_v, coat_f, coat_w = [], [], []
	ember_v, ember_f, ember_w = [], [], []
	cut = [random.uniform(-0.05, 0.04) for _ in range(cols)]
	cut[0] = cut[-1] = 0.03
	for ri, y in enumerate(rows_y):
		for ci in range(cols):
			a = deg - span * 0.5 + span * ci / (cols - 1)
			yy = y + (cut[ci] if ri == len(rows_y) - 1 else 0.0)
			coat_v.append(coat_point(a, yy, inset))
			coat_w.append(across_weight(side, (a - deg) / span, yy))
	for ri in range(len(rows_y) - 1):
		for ci in range(cols - 1):
			q = (ri * cols + ci, ri * cols + ci + 1, (ri + 1) * cols + ci + 1, (ri + 1) * cols + ci)
			coat_f.append(q)
	# Frayed ember ends: a band under the torn edge, cut into uneven teeth.
	last = (len(rows_y) - 1) * cols
	for ci in range(cols):
		ember_v.append(coat_v[last + ci].copy())
		ember_w.append(coat_w[last + ci])
	teeth = (cols - 1) * 2
	for ti in range(teeth + 1):
		a = deg - span * 0.5 + span * ti / teeth
		base_y = rows_y[-1] + (cut[min(ti // 2, cols - 1)])
		drop = EMBER_BAND * (random.uniform(0.9, 1.6) if ti % 2 == 1 else random.uniform(0.2, 0.55))
		yy = base_y - drop
		ember_v.append(coat_point(a, yy, inset))
		ember_w.append(across_weight(side, (a - deg) / span, yy))
	for ci in range(cols - 1):
		t0 = cols + ci * 2
		ember_f.append((ci, ci + 1, t0 + 1))
		ember_f.append((ci, t0 + 1, t0))
		ember_f.append((ci + 1, t0 + 2, t0 + 1))
	# Cloth is drawn from both sides (the cel shader culls back faces): a mirrored copy, nudged inward.
	for (vs, fs, ws, material, label) in ((coat_v, coat_f, coat_w, COAT, "Coat"), (ember_v, ember_f, ember_w, EMBER, "Ember")):
		n = len(vs)
		inner = []
		for p in vs:
			d = Vector((p.x, 0.0, p.z - HIP_CZ))
			inner.append(p - d.normalized() * 0.004 if d.length > 0 else p.copy())
		faces = list(fs) + [tuple(reversed([i + n for i in f])) for f in fs]
		part("%sTail_%s" % (label, side), material, vs + inner, faces, ws + ws, smooth=True)

# TARGET only: the coat is still cloth, but its hem and its two front edges carry a worn steel band, sewn on, so it bends with them. One piece each:
# a line of ink runs round every loose part, and separate plates looked like a string of beads.
if DETAIL > 1:
	for side, deg, span, inset in PANELS:
		tv, tf, tw = [], [], []

		def band(grid):
			"""grid[row][column] = (angle, height): a strip a little off the cloth, with a back."""
			base, wide, tall = len(tv), len(grid[0]), len(grid)
			for lift in (0.007, 0.002):
				for row in grid:
					for a, y in row:
						p = coat_point(a, y, inset)
						d = Vector((p.x, 0.0, p.z - HIP_CZ)).normalized()
						tv.append(p + d * lift)
						tw.append(across_weight(side, (a - deg) / span, y))
			at = lambda k, r, c: base + k * wide * tall + r * wide + c
			for r in range(tall - 1):
				for c in range(wide - 1):
					tf.append((at(0, r, c), at(0, r, c + 1), at(0, r + 1, c + 1), at(0, r + 1, c)))
					tf.append((at(1, r + 1, c), at(1, r + 1, c + 1), at(1, r, c + 1), at(1, r, c)))
			rim = [(0, c) for c in range(wide)] + [(r, wide - 1) for r in range(1, tall)] + [(tall - 1, c) for c in range(wide - 2, -1, -1)] + [(r, 0) for r in range(tall - 2, 0, -1)]
			for k, (r, c) in enumerate(rim):
				r2, c2 = rim[(k + 1) % len(rim)]
				tf.append((at(0, r2, c2), at(0, r, c), at(1, r, c), at(1, r2, c2)))

		top, hem = Y(0.86), TAIL_END + EMBER_BAND
		left = deg - span * 0.5
		band([[(left + span * c / 16, y) for c in range(17)] for y in (hem + 0.062, hem + 0.022, hem - 0.014)])
		if side != "B":  # up both edges of the front, narrower towards the belt
			for edge in (-1.0, 1.0):
				rows = 12
				grid = []
				for r in range(rows + 1):
					t = r / rows
					wide = span * (0.050 + 0.032 * t)
					ends = sorted((deg + edge * span * 0.5, deg + edge * (span * 0.5 - wide)))
					grid.append([(ends[0], top + (hem + 0.062 - top) * t), (ends[1], top + (hem + 0.062 - top) * t)])
				band(grid)
		part("CoatTrim_%s" % side, PLATE, tv, tf, tw)

# ---- hair: a cap over the skull with short spikes, swept back -----------------------------------------------------
hb = RIG["head"]
skull_c = Vector((0.0, hb[1] + hb[4] * 0.5 + 0.004, hb[2] + hb[5] * 0.5))
skull_r = Vector((0.098, hb[4] * 0.5 + 0.012, hb[5] * 0.5 + 0.008))


def hairline(d):
	# Hair covers the top and back of the skull; the face stays clear, the temples come down to the ear line.
	front = max(0.0, min(1.0, (d.z + 0.1) / 0.75))
	return -0.62 * (1.0 - front) + 0.34 * front


cap_v, cap_f = [], []
ring_n, seg_n = (9, 16) if DETAIL == 1 else (12, 48)
grid = {}
for ri in range(ring_n + 1):
	el = math.pi * 0.5 - math.pi * 0.9 * ri / ring_n
	for si in range(seg_n):
		az = 2 * math.pi * si / seg_n
		if DETAIL > 1:  # every meridian ends exactly on the hairline: no steps; clear of the ear
			lo, hi = -math.pi * 0.42, math.pi * 0.5
			for _ in range(24):
				m = (lo + hi) * 0.5
				dm = Vector((math.cos(m) * math.cos(az), math.sin(m), math.cos(m) * math.sin(az)))
				ear = 0.34 * max(0.0, 1.0 - abs(math.sin(az) - 0.12) / 0.5) if abs(math.cos(az)) > 0.5 else 0.0
				brow = 0.17 * max(0.0, (math.sin(az) - 0.55) / 0.45)  # higher over the forehead: the points of the locks draw the line there
				if math.sin(m) < hairline(dm) + ear + brow:
					lo = m
				else:
					hi = m
			el = math.pi * 0.5 - (math.pi * 0.5 - hi) * ri / ring_n
		d = Vector((math.cos(el) * math.cos(az), math.sin(el), math.cos(el) * math.sin(az)))
		if DETAIL == 1 and d.y < hairline(d) and ri > 0:
			continue
		grid[(ri, si)] = len(cap_v)
		out = 1.03 + 0.07 * max(0.0, -d.z)  # fuller at the back, or the skull shows through
		cap_v.append(skull_c + Vector((d.x * skull_r.x, d.y * skull_r.y, d.z * skull_r.z)) * out)
for ri in range(ring_n):
	for si in range(seg_n):
		s1 = (si + 1) % seg_n
		k = [(ri, si), (ri, s1), (ri + 1, s1), (ri + 1, si)]
		if all(q in grid for q in k):
			cap_f.append(tuple(grid[q] for q in k))  # this order faces outward
		elif ri == 0 and (ri + 1, si) in grid and (ri + 1, s1) in grid:
			pass
top = len(cap_v)
cap_v.append(skull_c + Vector((0, skull_r.y, 0)))
for si in range(seg_n):
	s1 = (si + 1) % seg_n
	if (1, si) in grid and (1, s1) in grid:
		cap_f.append((top, grid[(1, s1)], grid[(1, si)]))
if not HEAD:
	part("HairCap", HAIR, cap_v, cap_f, {"Head": 1.0}, smooth=True)

spk_v, spk_f = [], []


def spike(base, direction, length, radius, sides=5):
	direction = direction.normalized()
	u, v = frame(direction)
	b0 = len(spk_v)
	for s in range(sides):
		a = 2 * math.pi * s / sides
		spk_v.append(base + (u * math.cos(a) + v * math.sin(a)) * radius - direction * 0.01)
	spk_v.append(base + direction * length)
	for s in range(sides):
		spk_f.append((b0 + s, b0 + (s + 1) % sides, b0 + sides))


def on_skull(az, el, off):
	"""A point off the skull: az 90 = front, 0 = his left ear, -90 = back; el up; off = times the skull's radius."""
	a, e = math.radians(az), math.radians(el)
	d = Vector((math.cos(e) * math.cos(a), math.sin(e), math.cos(e) * math.sin(a)))
	return skull_c + Vector((d.x * skull_r.x, d.y * skull_r.y, d.z * skull_r.z)) * off, d


def lock(points, width, thick):
	"""One lock of hair: a flat blade along `points` (3 or more), widest near the root, a sharp tip. Three-sided, so it keeps one clean edge."""
	b0 = len(spk_v)
	n = len(points)
	for k in range(n - 1):
		along = (points[k + 1] - points[max(0, k - 1)]).normalized()
		out = (points[k] - skull_c).normalized()
		side = along.cross(out).normalized()
		w = width * (0.75, 1.0, 0.72, 0.4)[min(k, 3)]
		spk_v.append(points[k] + side * w)
		spk_v.append(points[k] - side * w)
		spk_v.append(points[k] + out * thick * (1.0 if k else 0.4))
	spk_v.append(points[-1])
	for k in range(n - 2):
		for c in range(3):
			a, b = b0 + k * 3 + c, b0 + k * 3 + (c + 1) % 3
			spk_f.append((a, b, b + 3, a + 3))
	for c in range(3):
		a, b = b0 + (n - 2) * 3 + c, b0 + (n - 2) * 3 + (c + 1) % 3
		spk_f.append((a, b, b0 + (n - 1) * 3))


# Sheet (look round 4): one dark mass swept back from the brow over the crown in broad pointed locks, short at the sides and the neck,
# three loose strands on the forehead. The needles of step 1 are gone.
def swept(az0, el0, rise, length, width, lift, turn=0.0):
	"""A lock that starts at az0/el0, runs back over the skull and lifts off at its tip."""
	pts = []
	for k, (t, off) in enumerate(((0.0, 1.0), (0.30, 1.14 + rise), (0.70, 1.20 + rise * 1.5), (1.0, 1.20 + rise * 1.7 + lift))):
		root, d = on_skull(az0, el0, 1.0)
		back = Vector((d.x * 0.55 + turn, 0.30, -1.0)).normalized()
		q = d + back * (length * t / 0.1)
		q.normalize()
		pts.append(skull_c + Vector((q.x * skull_r.x, q.y * skull_r.y, q.z * skull_r.z)) * off)
	lock(pts, width, 0.013)


for k in range(9):  # from the brow up and back
	x = (k - 4) / 4.0
	swept(90 - x * 54, 27 + 6 * (1 - abs(x)) + (k % 2) * 4, 0.17 - 0.07 * abs(x), 0.090 + 0.014 * (k % 3), 0.024, 0.12 + 0.10 * (k % 2), 0.10 * x)
for k in range(9):  # over the crown
	x = (k - 4) / 4.0
	swept(90 - x * 95, 62 - 10 * abs(x), 0.17 - 0.05 * abs(x), 0.080 + 0.014 * ((k + 1) % 3), 0.026, 0.18 + 0.12 * ((k + 1) % 2), 0.16 * x)
for k in range(9):  # the back of the head, tips out and down
	x = (k - 4) / 4.0
	r0, d0 = on_skull(-90 - x * 62, 38 - (k % 2) * 12, 1.03)
	out = Vector((d0.x * 0.9, -0.10 - 0.25 * (k % 2), -1.0)).normalized()
	lock([r0, r0 + (out + d0 * 0.4).normalized() * 0.028, r0 + out * 0.058 + d0 * 0.012, r0 + out * (0.085 + 0.012 * (k % 3)) + Vector((0, -0.012, 0))], 0.022, 0.012)
for k in range(7):  # the neck, short
	x = (k - 3) / 3.0
	r0, d0 = on_skull(-90 - x * 58, 4 - (k % 2) * 10, 1.0)
	lock([r0, r0 + d0 * 0.012 + Vector((0, -0.020, 0)), r0 + d0 * 0.012 + Vector((0, -0.048, 0))], 0.020, 0.008)
for sgn in (1.0, -1.0):  # the sides, short and combed back, and a sideburn before the ear
	for k in range(4):
		r0, d0 = on_skull(90 - sgn * (62 + 16 * k), 26 - 7 * k + 6 * (k % 2), 1.0)
		lock([r0, r0 + d0 * 0.012 + Vector((0, 0.006, -0.024)), r0 + d0 * 0.016 + Vector((0, 0.012, -0.058))], 0.017, 0.008)
	r0, d0 = on_skull(90 - sgn * 72, -4, 1.0)
	lock([r0, r0 + d0 * 0.004 + Vector((0, -0.028, 0.002)), r0 + Vector((0, -0.062, 0.006))], 0.012, 0.006)
for k in range(9):  # the hairline itself: short points of uneven depth over the brow, deepest at the temples
	x = (k - 4) / 4.0
	r0, d0 = on_skull(90 - x * 58, 30, 1.075)
	drop = (0.012, 0.021, 0.014, 0.024, 0.016)[k % 5] + 0.012 * abs(x)
	lock([r0 + Vector((0, 0.012, 0)), r0 + d0 * 0.001 + Vector((0, -drop * 0.4, 0.001)), r0 + d0 * -0.002 + Vector((x * 0.004, -drop, 0))], 0.019, 0.004)
for az, dx, ln in ((101, -0.35, 0.062), (86, 0.25, 0.050), (77, 0.60, 0.040)):  # loose strands on the forehead
	r0, d0 = on_skull(az, 32, 1.09)
	lock([r0, r0 + Vector((dx * 0.012, 0.004, 0.018)), r0 + Vector((dx * 0.022, -ln * 0.45, 0.027)), r0 + Vector((dx * 0.020, -ln, 0.020))], 0.0075, 0.005)
if DETAIL > 1:
	# TARGET: the same swept shape in a few big clumps. Each is a bent blade with a lens-shaped section, broad in the middle, one clean tip, and
	# most of them carry a smaller one that splits off near the end.
	spk_v, spk_f = [], []

	def clump(points, width, thick, samples=9):
		b0 = len(spk_v)
		n = len(points)

		def at(t):
			x = t * (n - 1)
			i = min(int(x), n - 2)
			f = x - i
			p0, p1, p2, p3 = (points[max(0, min(n - 1, i + o))] for o in (-1, 0, 1, 2))
			return 0.5 * ((2 * p1) + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3)
		for k in range(samples):
			t = k / samples
			p, q = at(t), at(min(1.0, t + 0.04))
			along = (q - p).normalized()
			out = (p - skull_c).normalized()
			side = along.cross(out).normalized()
			up = side.cross(along).normalized()
			w = width * min(1.0, 0.55 + 1.5 * t) * (1.0 - max(0.0, t - 0.3) / 0.7) ** 0.8
			h = thick * (1.0 - t) ** 0.7
			for a, b in ((1.0, 0.0), (0.55, 0.75), (0.0, 1.0), (-0.55, 0.75), (-1.0, 0.0), (0.0, -0.55)):
				spk_v.append(p + side * (w * a) + up * (h * b))
		spk_v.append(points[-1].copy())
		tip = len(spk_v) - 1
		for k in range(samples - 1):
			for c in range(6):
				a, b = b0 + k * 6 + c, b0 + k * 6 + (c + 1) % 6
				spk_f.append((a, a + 6, b + 6, b))
		for c in range(6):
			spk_f.append((b0 + (samples - 1) * 6 + (c + 1) % 6, b0 + (samples - 1) * 6 + c, tip))

	def sweep(az, el, reach, lift, width, thick, turn=0.0, split=True):
		root, d = on_skull(az, el, 0.99)
		back = Vector((d.x * 0.55 + turn, 0.34, -1.0)).normalized()
		pts = []
		for t, off in ((0.0, 1.0), (0.28, 1.20), (0.62, 1.30), (1.0, 1.30 + lift)):
			q = d + back * (reach * t / 0.1)
			q.normalize()
			pts.append(skull_c + Vector((q.x * skull_r.x, q.y * skull_r.y, q.z * skull_r.z)) * off)
		clump(pts, width, thick)
		if split:
			a, b = pts[1], pts[2]
			outward = (b - skull_c).normalized()
			clump([a, a.lerp(b, 0.6) + outward * 0.012, b + outward * 0.030 + Vector((turn * 0.05 + d.x * 0.02, 0.012, 0))], width * 0.5, thick * 0.6, 6)

	for x, reach, lift, w in ((-0.95, 0.105, 0.16, 0.030), (-0.52, 0.125, 0.30, 0.036), (-0.05, 0.110, 0.40, 0.040), (0.46, 0.130, 0.26, 0.037), (0.93, 0.100, 0.18, 0.030)):
		sweep(90 - x * 54, 31 + 7 * (1 - abs(x)), reach, lift, w, 0.024, 0.12 * x)
	for x, reach, lift, w in ((-0.9, 0.095, 0.34, 0.036), (-0.3, 0.115, 0.46, 0.042), (0.35, 0.100, 0.40, 0.041), (0.95, 0.090, 0.30, 0.036)):
		sweep(90 - x * 100, 62 - 9 * abs(x), reach, lift, w, 0.026, 0.18 * x)
	for x, ln, w in ((-0.85, 0.085, 0.034), (-0.3, 0.115, 0.040), (0.28, 0.100, 0.040), (0.85, 0.090, 0.034)):  # the back, tips out
		r0, d0 = on_skull(-90 - x * 62, 28, 1.02)
		away = Vector((d0.x * 0.9, -0.22, -1.0)).normalized()
		clump([r0, r0 + (away + d0 * 0.6).normalized() * ln * 0.4, r0 + away * ln * 0.8 + d0 * 0.012, r0 + away * ln * 1.15 + Vector((0, -0.02, 0))], w, 0.020)
	for x, w in ((-0.75, 0.030), (0.0, 0.036), (0.75, 0.030)):  # the neck
		r0, d0 = on_skull(-90 - x * 60, 2, 1.02)
		clump([r0, r0 + d0 * 0.018 + Vector((0, -0.03, 0)), r0 + d0 * 0.022 + Vector((0, -0.075, 0))], w, 0.014, 7)
	for sgn in (1.0, -1.0):
		for az, el, ln, w in ((60, 24, 0.075, 0.026), (92, 14, 0.070, 0.026)):
			r0, d0 = on_skull(90 - sgn * az, el, 1.01)
			clump([r0, r0 + d0 * 0.016 + Vector((0, 0.010, -ln * 0.45)), r0 + d0 * 0.022 + Vector((0, 0.016, -ln))], w, 0.013, 7)
		r0, d0 = on_skull(90 - sgn * 78, 12, 1.02)  # the sideburn grows out of the hair and ends before the ear
		clump([r0, r0 + d0 * 0.004 + Vector((0, -0.028, 0.0)), r0 + Vector((0, -0.062, 0.002))], 0.020, 0.007, 6)
	for x, drop, w in ((-0.8, 0.030, 0.026), (-0.35, 0.020, 0.024), (0.12, 0.026, 0.026), (0.55, 0.019, 0.024), (0.9, 0.032, 0.025)):  # the hairline
		r0, d0 = on_skull(90 - x * 58, 32, 1.05)
		clump([r0 + Vector((0, 0.018, 0)), r0 + d0 * 0.006, r0 + d0 * -0.002 + Vector((x * 0.005, -drop, 0.001))], w, 0.008, 6)
	for az, dx, ln, w in ((104, -0.5, 0.078, 0.010), (80, 0.45, 0.056, 0.009)):  # two loose strands
		r0, d0 = on_skull(az, 36, 1.10)
		clump([r0, r0 + Vector((dx * 0.014, 0.006, 0.022)), r0 + Vector((dx * 0.030, -ln * 0.5, 0.034)), r0 + Vector((dx * 0.026, -ln, 0.022))], w, 0.006, 8)
if not HEAD:
	part("HairSpikes", HAIR, spk_v, spk_f, {"Head": 1.0}, smooth=DETAIL > 1)
# The sheen of the sheet: a few short grey strokes along the front locks.
SHEEN = mat("Varkhen_Sheen_HAIR", PAL.get("sheen", "#4E4B56"))
spk_v, spk_f = [], []
for x, el, ln, w in ((-0.58, 50, 0.022, 0.6), (-0.40, 53, 0.058, 1.25), (-0.27, 58, 0.030, 0.6), (0.10, 60, 0.046, 0.8), (0.52, 50, 0.040, 1.0)):
	pts = []
	for t in (0.0, 0.5, 1.0):
		r0, d0 = on_skull(90 - x * 54, el + t * ln * 420, (1.40 if DETAIL == 1 else 1.46) - 0.05 * abs(x) + 0.05 * t)
		pts.append(r0 + Vector((x * 0.004 * t, 0, 0)))
	lock(pts, 0.0056 * w, 0.006)
if not HEAD:
	part("HairSheen", SHEEN, spk_v, spk_f, {"Head": 1.0}, smooth=False)

# ---- face scar: a thin painted stroke over the left brow and cheek (the eye itself is left alone) ------------------
face = [Vector(p[:3]) for p in RIG["face"]]
face_n = [Vector(p[3:]) for p in RIG["face"]]


def on_face(x, y):
	best, bn, bd = None, None, 1e9
	for p, n in zip(face, face_n):
		dd = (p.x - x) ** 2 + (p.y - y) ** 2
		if dd < bd:
			best, bn, bd = p, n, dd
	return Vector((x, y, best.z)), bn.normalized()


# Sheet: a diagonal slash across his right cheek under the eye, and a nick through the right brow.
eye = B["RightEye"]
scar_v, scar_f = [], []
for stroke in (((eye.x + 0.012, eye.y - 0.014), (eye.x - 0.026, eye.y - 0.05)), ((eye.x + 0.002, eye.y + 0.032), (eye.x - 0.012, eye.y + 0.014))):
	steps = 6
	b0 = len(scar_v)
	(x0, y0), (x1, y1) = stroke
	side = Vector((y1 - y0, -(x1 - x0), 0)).normalized()
	for s in range(steps + 1):
		t = s / steps
		p, n = on_face(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t)
		w = 0.004 * math.sin(math.pi * max(0.08, min(0.92, t)))
		p = p + n * 0.002
		scar_v.append(p + side * w)
		scar_v.append(p - side * w)
	for s in range(steps):
		a = b0 + s * 2
		q = (a, a + 1, a + 3, a + 2)
		# Face it outward (away from the skull) whatever way the stroke runs.
		n_q = (scar_v[q[1]] - scar_v[q[0]]).cross(scar_v[q[2]] - scar_v[q[0]])
		_p, n_face = on_face(*stroke[0])
		scar_f.append(q if n_q.dot(n_face) > 0.0 else tuple(reversed(q)))
if HEAD:
	made = head_varkhen.build(HEAD, PAL, (part, mat, G))
	head_varkhen.hair(made, PAL, (part, mat, G), HEAD)
else:
	part("Scar", SCAR, scar_v, scar_f, {"Head": 1.0})

# ---- back blades (prop): sheet = two crescents rising from behind the shoulders like horns -----------------------
# Each blade is a "C" opening inward: root hidden behind the pauldron, belly swinging out past the shoulder,
# tip curling in above the head. Leans back a little (side view). Ember-red stripe along the inner edge.
uc = B["UpperChest"]
back_z = level(Y(1.3))[3] - 0.07
# Step 1b: a wider crescent (fatter belly) on the broader frame, swept ~42 deg so the side view shows the crescent too,
# and a 2.4 cm slab ("thick_base_cm" in the json; Tab 8 fighter_blade_thick_cm can push the faces further apart).
BSP = SH ** 0.5  # the span grows with the shoulders, but less: the sheet's tips stay inside the pauldrons' line
BLADE_CTRL = tuple(Vector((x * BSP, Y(y), 0.0)) for x, y in ((0.15, 1.36), (0.38, 1.53), (0.34, 1.86), (0.11, 1.93)))
BLADE_SEGS = 20
BLADE_SLAB = 0.012
BLADE_SWEEP = 0.9


def bezier(ctrl, t):
	a, b, c, d = ctrl
	u = 1.0 - t
	return a * u * u * u + b * 3 * u * u * t + c * 3 * u * t * t + d * t * t * t


def blade(sgn):
	"""Returns (body, edge, ember) (verts, faces, slab sides) for one blade; sgn +1 = model's left (+X)."""
	mirror = lambda p: Vector((p.x * sgn, p.y, p.z))
	outer, inner = [], []
	for i in range(BLADE_SEGS + 1):
		t = i / BLADE_SEGS
		c = bezier(BLADE_CTRL, t)
		tan = bezier(BLADE_CTRL, min(1.0, t + 0.01)) - bezier(BLADE_CTRL, max(0.0, t - 0.01))
		n_out = Vector((tan.y, -tan.x, 0.0)).normalized()
		w = 0.01 + 0.165 * math.sin(math.pi * t) ** 0.7 * (1.0 - 0.3 * t)  # sheet: heavy blades, widest low on the belly
		# Lean back with height, and sweep the outer belly back (~42 deg) so the side view reads as a crescent too.
		z = back_z - 0.11 * t * t - (c.x - BLADE_CTRL[0].x) * BLADE_SWEEP
		outer.append(Vector((c.x, c.y, z)) + n_out * w * 0.3)
		inner.append(Vector((c.x, c.y, z)) - n_out * w * 0.7)
	body_v, body_f, body_t = [], [], []
	for dz in (BLADE_SLAB, -BLADE_SLAB):
		for i in range(BLADE_SEGS + 1):
			body_v.append(mirror(outer[i] + Vector((0, 0, dz))))
			body_v.append(mirror(inner[i] + Vector((0, 0, dz))))
			body_t += [1 if dz > 0 else -1] * 2
	m = 2 * (BLADE_SEGS + 1)
	for i in range(BLADE_SEGS):
		a, b, c, d = 2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2
		body_f += [(a, d, c, b), (m + a, m + b, m + c, m + d), (a, m + a, m + d, d), (b, c, m + c, m + b)]
	body_f += [(0, 1, m + 1, m), (2 * BLADE_SEGS, m + 2 * BLADE_SEGS, m + 2 * BLADE_SEGS + 1, 2 * BLADE_SEGS + 1)]
	if sgn < 0:
		body_f = [tuple(reversed(f)) for f in body_f]
	# Honed outer edge: a thin ridge just outside the outer rim; ember stripe: a band on both faces at the inner rim.
	edge_v, edge_f, emb_v, emb_f, edge_t, emb_t = [], [], [], [], [], []
	for i in range(BLADE_SEGS + 1):
		o, n_ = outer[i], (outer[i] - inner[i])
		k = n_.length
		n_ = n_.normalized() if k > 1e-6 else Vector((1, 0, 0))
		edge_v += [mirror(o + Vector((0, 0, 0.008))), mirror(o + n_ * 0.014), mirror(o - Vector((0, 0, 0.008)))]
		edge_t += [1, 0, -1]
		band = min(0.026, k * 0.45)
		for dz in (BLADE_SLAB + 0.0005, -BLADE_SLAB - 0.0005):
			emb_v += [mirror(inner[i] + Vector((0, 0, dz))), mirror(inner[i] + n_ * band + Vector((0, 0, dz)))]
			emb_t += [1 if dz > 0 else -1] * 2
	for i in range(BLADE_SEGS):
		a = 3 * i
		edge_f += [(a, a + 3, a + 4, a + 1), (a + 1, a + 4, a + 5, a + 2)]
		a = 4 * i
		emb_f += [(a, a + 4, a + 5, a + 1), (a + 2, a + 3, a + 7, a + 6)]
	if sgn > 0:  # the strips are built facing inward; the mirrored side flips back by itself
		edge_f = [tuple(reversed(f)) for f in edge_f]
		emb_f = [tuple(reversed(f)) for f in emb_f]
	return (body_v, body_f, body_t), (edge_v, edge_f, edge_t), (emb_v, emb_f, emb_t)


def merge(parts_vf):
	vs, fs, ts = [], [], []
	for p in parts_vf:
		fs += [tuple(i + len(vs) for i in q) for q in p[1]]
		ts += list(p[2]) if len(p) > 2 else [0] * len(p[0])
		vs += p[0]
	return vs, fs, ts


L, Rb = blade(1.0), blade(-1.0)
# Harness: a leather bar across the upper back that both blade roots sit in (no slab: the slider leaves it alone).
hx = [Vector((dx, Y(1.37) + dy, back_z + 0.012 + dz)) for dz in (0.0, 0.03) for dy in (-0.03, 0.03) for dx in (-0.19 * BSP, 0.19 * BSP)]
blades = rigid("Prop_BackBlades", BLADE, merge([L[0], Rb[0]]), "UpperChest")
edge_obj = rigid("Prop_BackBladesEdge", BLADE_EDGE, merge([L[1], Rb[1]]), "UpperChest")
ember_obj = rigid("Prop_BackBladesEmber", EMBER, merge([L[2], Rb[2]]), "UpperChest")
harness = rigid("Prop_BackBladesHarness", LEATHER, (hx, [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)], [0] * 8), "UpperChest")
# One object per prop: join the strips and harness into the blades (materials stay per face).
bpy.ops.object.select_all(action="DESELECT")
for o in (blades, edge_obj, ember_obj, harness):
	o.select_set(True)
bpy.context.view_layer.objects.active = blades
bpy.ops.object.join()

# ---- export --------------------------------------------------------------------------------------------------------
tris = 0
for o in bpy.context.scene.objects:
	if o.type == "MESH":
		o.data.calc_loop_triangles()
		tris += len(o.data.loop_triangles)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False, export_skins=True,
	export_animations=False, export_morph=False, export_materials="EXPORT", use_selection=False,
	export_vertex_color="ACTIVE")  # the blades' "Thick" slab sides; parts without a colour attribute export none
print("ROSTER_PARTS_OK %s objects=%d tris=%d bones=%d" % (OUT, len([o for o in bpy.context.scene.objects if o.type == "MESH"]), tris, len(arm_data.bones)))
