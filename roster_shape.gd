extends RefCounted

# Block H step 1b: a roster fighter's own build and face on the base VRM skeleton. No new bones, rest rotations kept:
# only bone heads move (translation) and the base skin is reshaped around them, so every retargeted clip still fits.
# data/roster/<id>.json
#   "body": {"scale": {key: [sx, sy, sz]}, "joint": {key: [sx, sy, sz]}}
#     key = an exact bone name, a name without its Left/Right prefix (both sides), or "~word" (every bone containing it).
#     Axes are the rest space (Y up, the model faces +Z, T-pose arms along X). "scale" shapes the skin around a bone's
#     head AND scales the offsets to its children (UpperChest x 1.25 + Shoulder x 1.25 puts the shoulder joints 25% out);
#     "joint" overrides the child-offset part only (Hips [1,1,1]: narrower pelvis skin, legs stay where they were).
#     The legs' growth lifts the hips back up, so the feet stay on the ground and the model gets taller.
#     "flat_front": [y0, y1, z0, keep] (base rest heights): the trunk's front between y0 and y1 is pressed toward the
#     plane z = z0 (keep = share of the depth past it that stays), a flat male chest instead of the base bust.
#   "face": a male face on the base head (see face_field), after the body: jaw_long, jaw_wide, chin_square, brow_fwd,
#     brow_down, eye_open (vertical scale of each eye and its socket), and in vrm_converter.gd: iris, brow_tilt, brow_drop.
#     "eyes": {...} replaces the base model's eyes and brows by drawn ones (see EYE_DEFAULTS; eye_open, iris, brow_tilt,
#     brow_drop, brow_px and line_* are then unused): the socket in the face skin closes round the new, smaller eye.
# Used by vrm_converter.gd (moves the base meshes, rests and bind poses) and tools/roster/dump_rig.gd (measures the
# reshaped body, so Blender builds the plates on the body the game will show).

# Returns {"on", "old", "new", "scale", "old_global", "lift", "head_bone"}; "on" is false without a "body" entry.
static func plan(skel: Skeleton3D, roster: Dictionary) -> Dictionary:
	var body: Dictionary = roster.get("body", {})
	var spec: Dictionary = body.get("scale", {})
	var joint_spec: Dictionary = body.get("joint", {})
	var n: int = skel.get_bone_count()
	var old := PackedVector3Array()
	var neu := PackedVector3Array()
	var scl := PackedVector3Array()
	var jnt := PackedVector3Array()
	var old_global: Array[Transform3D] = []
	old.resize(n)
	neu.resize(n)
	scl.resize(n)
	jnt.resize(n)
	old_global.resize(n)
	for b in range(n):
		old_global[b] = skel.get_bone_global_rest(b)
		old[b] = old_global[b].origin
		neu[b] = old[b]
		var bone_name: String = skel.get_bone_name(b)
		scl[b] = _lookup(bone_name, spec, Vector3.ONE)
		jnt[b] = _lookup(bone_name, joint_spec, scl[b])
	for b in _parents_first(skel):
		var p: int = skel.get_bone_parent(b)
		if p >= 0:
			neu[b] = neu[p] + jnt[p] * (old[b] - old[p])
	# Feet back on the ground: the hips and everything under them rise by what the legs grew.
	var hips: int = skel.find_bone("Hips")
	var foot: int = skel.find_bone("LeftFoot")
	var lift: float = old[foot].y - neu[foot].y if foot >= 0 else 0.0
	if hips >= 0 and absf(lift) > 0.0:
		for b in range(n):
			if b == hips or _descends(skel, b, hips):
				neu[b] += Vector3(0.0, lift, 0.0)
	return {"on": not spec.is_empty(), "old": old, "new": neu, "scale": scl, "old_global": old_global, "lift": lift,
		"head_bone": skel.find_bone("Head"), "flat_front": body.get("flat_front", [])}

static func _lookup(bone_name: String, spec: Dictionary, fallback: Vector3) -> Vector3:
	for key in spec:
		var k: String = str(key)
		var hit: bool = bone_name.contains(k.substr(1)) if k.begins_with("~") else (bone_name == k or bone_name == "Left" + k or bone_name == "Right" + k)
		if hit:
			var a: Array = spec[key]
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback

static func _parents_first(skel: Skeleton3D) -> PackedInt32Array:
	var order := PackedInt32Array()
	var stack: Array[int] = []
	for b in range(skel.get_bone_count()):
		if skel.get_bone_parent(b) < 0:
			stack.append(b)
	while not stack.is_empty():
		var b: int = stack.pop_back()
		order.append(b)
		for c in skel.get_bone_children(b):
			stack.append(c)
	return order

static func _descends(skel: Skeleton3D, b: int, ancestor: int) -> bool:
	var p: int = skel.get_bone_parent(b)
	while p >= 0:
		if p == ancestor:
			return true
		p = skel.get_bone_parent(p)
	return false

# One skinned rest point: the weighted blend of "the bone's new head + the bone's scale around its old head".
# Exact at every joint (a parent's field at a child's head is the child's new head), smooth across weights.
static func move(shape: Dictionary, p: Vector3, ids: PackedInt32Array, ws: PackedFloat32Array) -> Vector3:
	var old: PackedVector3Array = shape["old"]
	var neu: PackedVector3Array = shape["new"]
	var scl: PackedVector3Array = shape["scale"]
	var flat: Array = shape.get("flat_front", [])
	if flat.size() == 4 and p.z > float(flat[2]):
		var win: float = smoothstep(float(flat[0]) - 0.03, float(flat[0]), p.y) * (1.0 - smoothstep(float(flat[1]), float(flat[1]) + 0.03, p.y))
		win *= 1.0 - smoothstep(0.12, 0.16, absf(p.x))
		var z0: float = float(flat[2])
		p.z = lerpf(p.z, z0 + (p.z - z0) * float(flat[3]), win)
	var out := Vector3.ZERO
	var total: float = 0.0
	for k in range(ids.size()):
		var w: float = ws[k]
		var b: int = ids[k]
		if w <= 0.0 or b < 0 or b >= old.size():
			continue
		out += (neu[b] + scl[b] * (p - old[b])) * w
		total += w
	return out / total if total > 0.0 else p

# Normals under a non-uniform scale: the inverse scale, blended the same way.
static func move_normal(shape: Dictionary, nrm: Vector3, ids: PackedInt32Array, ws: PackedFloat32Array) -> Vector3:
	var scl: PackedVector3Array = shape["scale"]
	var out := Vector3.ZERO
	for k in range(ids.size()):
		var b: int = ids[k]
		if ws[k] <= 0.0 or b < 0 or b >= scl.size():
			continue
		out += (nrm / scl[b]) * ws[k]
	return out.normalized() if out.length() > 0.000001 else nrm

# Bind pose of a base bone after its rest moved: keeps (global rest * bind) unchanged, so the reshaped rest
# positions in the vertex pool still sit where they are drawn at rest.
static func bind_after(shape: Dictionary, skel: Skeleton3D, b: int, bind: Transform3D) -> Transform3D:
	var old_global: Array = shape["old_global"]
	if b < 0 or b >= old_global.size():
		return bind
	return skel.get_bone_global_rest(b).affine_inverse() * (old_global[b] as Transform3D) * bind

# Writes the new rests: global origins from the plan, global rotations kept. Bones added after the plan keep their place.
static func apply_rests(skel: Skeleton3D, shape: Dictionary) -> void:
	var neu: PackedVector3Array = shape["new"]
	var n: int = skel.get_bone_count()
	var globals: Array[Transform3D] = []
	globals.resize(n)
	for b in range(n):
		var g: Transform3D = skel.get_bone_global_rest(b)
		if b < neu.size():
			g.origin = neu[b]
		globals[b] = g
	for b in _parents_first(skel):
		var p: int = skel.get_bone_parent(b)
		skel.set_bone_rest(b, globals[b] if p < 0 else globals[p].affine_inverse() * globals[b])
		skel.reset_bone_pose(b)

# ---- face ----------------------------------------------------------------------------------------------------------
# The drawn eye (all mm unless noted, x = outward from the eye's centre, y = up). The converter lays one card per eye and
# one strip per brow on the face; the face shader (vrm_fighter.gd) draws lid line, white, iris and pupil from these numbers.
const EYE_DEFAULTS: Dictionary = {
	"dx": 0.0, "dy": 0.0,          # eye centre against the base model's
	"w": 40.0,                     # corner to corner
	"top": 6.0, "bot": 4.0,        # opening above / below the corner line
	"slant": 0.12,                 # rise per mm outward (outer corner up)
	"lid_pow": 3.0,                # 2 = round upper lid, 5 = flat with hard corners
	"lid_w": 2.6, "low_w": 0.8,    # upper lid line / lower line thickness
	"wing": 0.18,                  # how far the lid line runs past the corners (share of the half width)
	"iris_r": 4.6, "pupil_r": 1.6, "iris_x": 0.0, "iris_y": 0.5,
	"look": 0.45, "brow_move": 0.4, # share of the base model's iris travel / brow travel in expressions
	"brow": [[-26.0, 6.0, 4.0], [0.0, 13.0, 5.0], [24.0, 20.0, 2.0]], # inner, middle, outer: [x, y, half thickness]
	"bag": 0.0,                    # shadow under the eye (height)
	"white": "#D9D2C6", "lid": "#7A6058", "iris_dark": "", # iris_dark empty = 0.35 x iris_tint
}

# The drawn mouth, json "face" -> "mouth" (mm). Needs "eyes" too: both live on the same face cards.
const MOUTH_DEFAULTS: Dictionary = {
	"dy": 0.0,          # mouth line against the base model's slit
	"w": 48.0,          # corner to corner
	"frown": 4.0,       # how far the corners sit below the middle
	"line_w": 2.2,      # ink thickness in the middle (corners taper)
	"lip_w": 16.0,      # short stroke under the lower lip (0 = none)
	"lip_y": 8.0,       # its distance below the mouth line
	"open": 7.0,        # opening at mouth value 2 (shout, pain), teeth on top
	"shade": 1.0,       # 1 = painted shadow under the lower lip
	"teeth": "#CFC6B8", "inside": "#2A1214",
}

static func mouth_spec(face: Dictionary) -> Dictionary:
	if not face.has("mouth") or not face.has("eyes"):
		return {}
	var spec: Dictionary = MOUTH_DEFAULTS.duplicate(true)
	spec.merge(face["mouth"] as Dictionary, true)
	return spec

static func eye_spec(face: Dictionary) -> Dictionary:
	if not face.has("eyes"):
		return {}
	var spec: Dictionary = EYE_DEFAULTS.duplicate(true)
	spec.merge(face["eyes"] as Dictionary, true)
	return spec

# Closes the socket (the hole in the face skin the base eye sits in) down to the drawn eye. holes: one per side,
# {"c": hole centre, "h": hole half size, "tc": new centre, "th": new half size} (Vector2, rest XY); the skin around
# follows and fades out, never past the nose.
static func eye_field(holes: Array, head_z: float, p: Vector3) -> Vector3:
	if p.z < head_z:
		return p
	for hole in holes:
		var c: Vector2 = hole["c"]
		var h: Vector2 = hole["h"]
		var d := Vector2(p.x - c.x, p.y - c.y)
		var k: float = (1.0 - smoothstep(h.x, h.x * 1.7, absf(d.x))) * (1.0 - smoothstep(h.y, h.y * 2.6, absf(d.y)))
		if k > 0.0:
			var to: Vector2 = (hole["tc"] as Vector2) + d * (hole["th"] as Vector2) / h
			return Vector3(lerpf(p.x, to.x, k), lerpf(p.y, to.y, k), p.z)
	return p

# lm (landmarks, measured by the converter on the reshaped head): "head" = Head bone origin, "eye_y" = mean eye height,
# "eyes" = [left eye centre, right eye centre], "eye_half" = Vector2(half width, half height) of one eye.
# A smooth field over the front of the head; the caller blends it by each vertex's Head weight, and applies it to the
# roster's own Head parts too (scar, hair), so decals stay on the skin.
static func face_field(f: Dictionary, lm: Dictionary, p: Vector3) -> Vector3:
	var head: Vector3 = lm["head"]
	var front: float = smoothstep(head.z - 0.03, head.z + 0.02, p.z)
	if front <= 0.0:
		return p
	var q: Vector3 = p
	var rel: float = p.y - float(lm["eye_y"])
	# Longer lower face, wider jaw, square chin: everything under the cheekbones.
	var jaw_top: float = -0.02
	if rel < jaw_top:
		var below: float = jaw_top - rel
		var t: float = clampf(below / 0.065, 0.0, 1.0)
		q.y -= below * float(f.get("jaw_long", 0.0)) * front
		var wide: float = lerpf(float(f.get("jaw_wide", 0.0)) * smoothstep(0.0, 0.45, t), float(f.get("chin_square", 0.0)), smoothstep(0.6, 1.0, t))
		q.x = head.x + (p.x - head.x) * (1.0 + wide * front)
	# Brow ridge: a band above the eyes comes forward and down.
	var band: float = smoothstep(0.012, 0.026, rel) * (1.0 - smoothstep(0.05, 0.07, rel)) * front
	q.z += float(f.get("brow_fwd", 0.0)) * band
	q.y -= float(f.get("brow_down", 0.0)) * band
	# Narrower eyes: each eye and the skin round it squash toward the eye's centre line.
	var open: float = float(f.get("eye_open", 1.0))
	if open < 1.0:
		var half: Vector2 = lm["eye_half"]
		for c in (lm["eyes"] as Array):
			var centre: Vector3 = c
			var fx: float = 1.0 - smoothstep(half.x, half.x * 1.6, absf(p.x - centre.x))
			var fy: float = 1.0 - smoothstep(half.y, half.y * 2.4, absf(p.y - centre.y))
			var k: float = fx * fy * front
			if k > 0.0:
				q.y -= (p.y - centre.y) * (1.0 - open) * k
	return q
