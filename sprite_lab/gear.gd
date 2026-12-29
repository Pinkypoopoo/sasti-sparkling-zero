extends RefCounted

# Dresses a fighter's 3D body for the fourth candidate: normals smoothed into big simple forms (so the shadow falls as an artist would lay it, without crumbs)
# and one clean shader (gear.gdshader). In a real build the normals would be made once in tools/roster and saved in the model.
const Angles := preload("res://sprite_lab/angles.gd")
const Hair := preload("res://sprite_lab/hair.gd")
const Rubber := preload("res://sprite_lab/rubber.gd")
const Card := preload("res://sprite_lab/card.gd")
const Fit := preload("res://sprite_lab/fit.gd")
const Flesh := preload("res://sprite_lab/flesh.gd")
const COAT: float = 0.080           # the same for the hanging coat: folds as wide as a hand, no patches
const PLATE: float = 0.050          # the breastplate is one big form
const CELL: float = 0.030           # metres: details smaller than about two of these no longer throw a shadow
var hero: float = 1.0               # 0 = the build he has today, 1 = the drawn hero
var eyes: bool = false              # seen through his own eyes: the game's ink stays, it knows where to cut the arms off
var shoulders: float = 0.050        # metres each shoulder joint stands further out
var _joints: Array = []
var _was: Array = []
var _mats: Array[ShaderMaterial] = []
var _face: ShaderMaterial = null
var _matched: bool = false
var _inks: Array = []                # [the head's ink, the shared one it was copied from]
var _lit: Array = []                 # his meshes
var _skel: Skeleton3D = null
var _model: Node3D = null
var cuts := PackedVector4Array()     # where blows have opened him (gore.gd)
var _blood := Color(0.0, 0.0, 0.0, 0.0)
var _own_colours: Array = []         # his colour sheet as it was chosen
var _steps: Array = []               # the arena's colours, [] = he wears his own
var _much: float = 0.0
var _skin_was: Dictionary = {}       # the face's two light colours: key -> [the game's, ours]
var _stale: bool = false
var _face_was: Array = []            # [the face's material, its own shader, its own ink]
var _dressed: Array = []             # [mesh, surface, the material it was given]
var sheet: bool = true               # coloured and inked like a drawing (sheet.gdshader, sheet_ink.gdshader), not with gear.gdshader and the game's ink
# Varkhen's colour sheet: slot -> [colour in the light, colour in the shadow, how readily it falls into shadow].
const SHEET: Dictionary = {
	4: ["2a2140", "0a0711", 0.0], 6: ["2a2140", "0a0711", 0.0], 7: ["2a2140", "0a0711", 0.0],
	8: ["34305a", "14112a", 0.25], 9: ["858199", "433955", 0.05], 10: ["d6cabb", "77637a", 0.0], 11: ["ecd9b0", "a37b80", 0.0], 12: ["8c4f2c", "431f2b", 0.0],
	13: ["060409", "060409", 0.0], 14: ["9691a6", "4a3d5c", 0.05], 15: ["352b52", "120d20", 0.05], 16: ["4f4869", "201933", 0.10], 17: ["f23a1e", "93101f", 0.0],
	18: ["c23d20", "64131f", 0.0], 19: ["5f5872", "2c233c", 0.0], 20: ["e2dad4", "8d7c90", 0.0]}
var head_mats: Array[ShaderMaterial] = [] # everything the head is drawn with: skin and hair, the face, their ink (angles.gd bends them together)

func dress(model: Node3D) -> void:
	var meta: Dictionary = model.get_meta("vrm_fighter")
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var head: Vector3 = skel.get_bone_global_rest(skel.find_bone("Head")).origin + Vector3(0.0, 0.08, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://sprite_lab/sheet.gdshader" if sheet else "res://sprite_lab/gear.gdshader")
	if sheet:
		_colours(mat, str(meta["name"]))
	mat.set_shader_parameter("albedo_tex", load(str(meta["albedo_atlas"])))
	var kinds: PackedFloat32Array = (meta["kinds"] as PackedFloat32Array).duplicate()
	kinds.resize(48)
	mat.set_shader_parameter("kinds", kinds)
	_model = model
	if not (skel.get_node_or_null("TargetFace") is Node): # not Varkhen: only the drawn light, his own build and his own hair
		hero = 0.0
		mat.set_shader_parameter("own_hair", 0.0 if sheet and not _sheet_of(str(meta["name"])).is_empty() else 1.0)
	widen(skel, shoulders * hero)
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if not dresses(mi):
			continue
		var part: String = _part(mi.name)
		var old: Array = _worn(mi)
		var made: ArrayMesh = _made(mi, mi.mesh, head, part, hero)
		_was.append([mi, mi.mesh, made])
		mi.mesh = made
		for s in range(made.get_surface_count()):
			if made.surface_get_name(s) == "VrmFace" and old[s] != null:
				_face = old[s] as ShaderMaterial # stays the same object: target_face.gd writes the expression into it
				_face_was = [_face, _face.shader, _face.next_pass]
				_face.shader = taught(_face.shader, true)
				mi.set_surface_override_material(s, _face)
				if sheet and not eyes:
					_face.next_pass = pens()
				_own_ink(_face, true)
				head_mats.append(_face)
			else:
				var own: ShaderMaterial = mat.duplicate()
				own.shader = taught(mat.shader, part == "head")
				own.next_pass = pens() if sheet and not eyes else ((old[s] as Material).next_pass if old[s] != null else null)
				own.set_meta("instead_of", old[s])
				own.set_shader_parameter("torso", 1.0 if part == "torso" else 0.0)
				own.set_shader_parameter("head", 1.0 if part == "head" else 0.0)
				if part == "blades":
					own.set_shader_parameter("rim_from", 0.88)
				_mats.append(own)
				_own_ink(own, part == "head")
				if part == "head":
					head_mats.append(own)
				mi.set_surface_override_material(s, own)
				_dressed.append([mi, s, own])

static func dresses(mi: MeshInstance3D) -> bool:
	return mi.mesh is ArrayMesh and (str(mi.mesh.surface_get_name(0)).begins_with("Vrm") or str(mi.name).begins_with("Prop_"))

# [shader, ink] the drawn face had before it was dressed.
func face_before(face: ShaderMaterial) -> Array:
	return [_face_was[1], _face_was[2]] if not _face_was.is_empty() and _face_was[0] == face else [face.shader, face.next_pass]

# By hand for Varkhen, for the others from sheets.json (make_sheets.gd). JSON has no whole numbers for keys, so the slots are read as text.
static func _sheet_of(who: String) -> Dictionary:
	if who.contains("Varkhen"):
		return SHEET
	if _sheets.is_empty():
		_sheets = JSON.parse_string(FileAccess.get_file_as_string("res://sprite_lab/sheets.json"))
	return _sheets.get(who, {})

func _colours(mat: ShaderMaterial, who: String) -> void:
	var from: Dictionary = _sheet_of(who)
	var lit: PackedVector4Array = []
	var dark: PackedVector4Array = []
	lit.resize(48)
	dark.resize(48)
	for key in from:
		var slot: int = int(str(key))
		var a: Color = Color(str(from[key][0])).srgb_to_linear()
		var b: Color = Color(str(from[key][1])).srgb_to_linear()
		lit[slot] = Vector4(a.r, a.g, a.b, 1.0)
		dark[slot] = Vector4(b.r, b.g, b.b, float(from[key][2]))
	mat.set_shader_parameter("lit_col", lit)
	mat.set_shader_parameter("dark_col", dark)
	_own_colours = [lit, dark]

# His colours moved towards the arena's (fit.gd). steps = [] gives him his own back. Hatching belongs to a drawn arena too.
func paint(steps: Array, much: float) -> void:
	_steps = steps if much > 0.0 else []
	_much = much
	if _own_colours.is_empty():
		return
	var out: Array[PackedVector4Array] = [[], []]
	for k in range(2):
		for v: Vector4 in _own_colours[k]:
			var c := Vector3(v.x, v.y, v.z)
			if Fit.hot(c) > 0.5: # a colour he is known by stays; only the arena's own one, red, may shine at full strength
				if not (c.x > c.y and c.x > c.z):
					c = c.lerp(Fit.fitted(c, _steps, 1.0, false), 0.40 * much if not _steps.is_empty() else 0.0)
				out[k].append(Vector4(c.x, c.y, c.z, v.w))
				continue
			if not _steps.is_empty(): # and as much light and dark as the arena has: steel up towards the paper, shadows down towards the ink
				c *= lerpf(1.0, lerpf(0.75, 1.75, smoothstep(0.03, 0.22, Fit.lum(c))) if k == 0 else 0.55, much)
				c = c.min(Vector3.ONE * 0.92)
			c = Fit.fitted(c, _steps, much * (0.72 if k == 0 else 0.85))
			out[k].append(Vector4(c.x, c.y, c.z, v.w))
	tune("lit_col", out[0])
	tune("dark_col", out[1])
	tune("hatch", 0.0 if _steps.is_empty() else much)
	tune("rim_col", Color(1.0, 0.36, 0.14) if _steps.is_empty() else Fit.colour(Color(0.95, 0.85, 0.75), _steps, much))
	_matched = false

# The light on the skin of face and body: the drawn face has it as two colours, the body follows them (_match_skin).
func _paint_skin() -> void:
	for key: String in ["tg_key", "tg_shade"]:
		var now: Variant = _face.get_shader_parameter(key)
		if not (now is Color):
			now = Color(1.0, 0.93, 0.82) if key == "tg_key" else Color(0.62, 0.40, 0.46)
		if _skin_was.has(key) and now == _skin_was[key][1]:
			now = _skin_was[key][0]
		var want: Color = now
		if not _steps.is_empty():
			want = (now as Color).lerp(Color(0.95, 0.97, 0.90) if key == "tg_key" else Color(0.36, 0.40, 0.44), _much * 0.7)
		_skin_was[key] = [now, want]
		_face.set_shader_parameter(key, want)

# The two pens of the drawn look, thin inside and thick outside.
static var _pens: ShaderMaterial = null
static var _sheets: Dictionary = {}

static func pens() -> ShaderMaterial:
	if _pens == null:
		_pens = ShaderMaterial.new()
		_pens.shader = load("res://sprite_lab/sheet_ink.gdshader")
		var thick: ShaderMaterial = _pens.duplicate()
		var values: Dictionary = {"outer": 1.0, "wide": 0.0085, "least": 2.6, "most": 12.0, "back": 0.45, "living": 0.35}
		for key in values:
			thick.set_shader_parameter(key, values[key])
		_pens.next_pass = thick
	return _pens

# The bends (rubber.gd, angles.gd) are a few lines at the start of vertex(). They go into a copy of a shader and never into the game's own: a shader that is on
# the stage must not be rewritten while its pipelines are still being built (Godot 4.7 then waits for ever), and taken off, nothing of this is left.
static var _taught: Dictionary = {}  # [shader, for a head] -> [copy, the text it was made from]

static func taught(from: Shader, is_head: bool) -> Shader:
	var key: String = "%d %s" % [from.get_instance_id(), is_head]
	if not _taught.has(key) or _taught[key][1] != from.code:
		var made := Shader.new()
		var text: String = Card.teach(from.code)
		if is_head:
			text = Flesh.teach_face(Hair.teach(Angles.teach(text)))
		made.code = Rubber.teach_text(text)
		_taught[key] = [made, from.code, from]
	return _taught[key][0]

# Is what he wears still from here? A new model, or a tier that dressed him again, says no.
func worn_by(model: Node3D) -> bool:
	if _was.is_empty() or model != _model or _stale:
		return false
	for w in _was:
		if not is_instance_valid(w[0]):
			return false
	for d in _dressed:
		if (d[0] as MeshInstance3D).get_surface_override_material(d[1]) != d[2]:
			return false
	return true

# Gives everything back that is still from here; what the game has changed meanwhile stays as the game wants it.
func undress() -> void:
	for j in _joints:
		if is_instance_valid(j[0]):
			(j[0] as Skeleton3D).set_bone_pose_position(j[1], j[2])
	_joints.clear()
	for w in _was:
		if is_instance_valid(w[0]) and (w[0] as MeshInstance3D).mesh == w[2] and w[1] != w[2]:
			var mi: MeshInstance3D = w[0]
			var worn: Array = _worn(mi)
			mi.mesh = w[1]
			for s in range(worn.size()):
				mi.set_surface_override_material(s, worn[s])
	if is_instance_valid(_model): # all of them: a blade that was drawn meanwhile was made in these clothes
		for n in _model.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			for s in range(mi.get_surface_override_material_count()):
				var mat: Material = mi.get_surface_override_material(s)
				if mat in _mats:
					mi.set_surface_override_material(s, mat.get_meta("instead_of"))
	if not _face_was.is_empty():
		(_face_was[0] as ShaderMaterial).shader = _face_was[1]
		(_face_was[0] as ShaderMaterial).next_pass = _face_was[2]
		for key: String in _skin_was:
			if (_face_was[0] as ShaderMaterial).get_shader_parameter(key) == _skin_was[key][1]:
				(_face_was[0] as ShaderMaterial).set_shader_parameter(key, _skin_was[key][0])
	_skin_was.clear()
	_face_was.clear()
	_was.clear()
	_mats.clear()
	head_mats.clear()
	_inks.clear()
	_dressed.clear()
	_lit.clear()
	_face = null
	_matched = false
	_stale = false
	cuts = PackedVector4Array()

# His own light, held a little to the left above the lens in every view: one clear light side, one shadow side, and a face that can be read from anywhere.
# Turns in steps of 15 degrees, so the shadow shapes stand still while the lens drifts.
func light(eye: Camera3D, model: Node3D, held: bool = false) -> void: # held = the drawing keeps still (card.gd): so does its light
	if _lit.is_empty():
		_lit = model.find_children("*", "MeshInstance3D", true, false)
		_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	var yaw: float = eye.global_rotation.y if held else snappedf(eye.global_rotation.y, deg_to_rad(15.0))
	var key: Vector3 = Vector3(-0.62, 0.62, 0.48).normalized().rotated(Vector3.UP, yaw)
	var chest: Vector3 = (_skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone("Chest"))).origin
	if Engine.get_process_frames() % 15 == 0 or not _matched:
		_match_skin()
		_follow_ink()
		_matched = true
	for m in _mats:
		m.set_shader_parameter("chest_at", Vector4(chest.x, chest.y, chest.z, 0.55))
	for n in _lit:
		if is_instance_valid(n):
			(n as MeshInstance3D).set_instance_shader_parameter("fighter_key", Vector4(key.x, key.y, key.z, 1.0))

# Everything he is drawn with, pens included.
func mats() -> Array:
	var out: Array = _mats.duplicate()
	if _face != null:
		out.append(_face)
	for pair in _inks:
		out.append(pair[0])
	return out

# The ink shells are shared by everybody on the stage; he needs his own, because they are bent with him.
func _own_ink(mat: ShaderMaterial, is_head: bool) -> void:
	while mat.next_pass is ShaderMaterial:
		var from: ShaderMaterial = mat.next_pass
		mat.next_pass = from.duplicate()
		mat = mat.next_pass
		mat.shader = taught(from.shader, is_head)
		if is_head:
			mat.set_shader_parameter("head", 1.0)
			head_mats.append(mat)
		_inks.append([mat, from])

# An arena or a slider changes the shared ink: the head's own copy follows.
func _follow_ink() -> void:
	for pair in _inks:
		for u in (pair[1] as ShaderMaterial).shader.get_shader_uniform_list():
			var key: String = u["name"]
			var value: Variant = (pair[1] as ShaderMaterial).get_shader_parameter(key)
			if key != "head" and value != (pair[0] as ShaderMaterial).get_shader_parameter(key):
				(pair[0] as ShaderMaterial).set_shader_parameter(key, value)
	for key in _taught: # the game wrote a shader anew (tier, look): what he wears was made from the old text
		if _taught[key][1] != (_taught[key][2] as Shader).code:
			_stale = true

# Light and shadow on skin exactly as target_face.gdshader tones() makes them, as factors on the skin's own colour.
func _match_skin() -> void:
	if _face == null or not (_skel.get_node_or_null("TargetFace") is Node):
		return
	_paint_skin()
	var own: Vector3 = _linear(_face.get_shader_parameter("skin"), Color(0.8, 0.64, 0.56))
	var earth: Vector3 = _linear(_face.get_shader_parameter("ic2_earth"), Color(0.82, 0.72, 0.58))
	var tone: Vector4 = _face.get_shader_parameter("ic2_tone") if _face.get_shader_parameter("ic2_tone") is Vector4 else Vector4(0.62, 0.52, 0.42, 0.22)
	var grey := Vector3(0.299, 0.587, 0.114)
	var b: Vector3 = own * _linear(_face.get_shader_parameter("ic_skin_tint"), Color.WHITE)
	b = b.lerp(earth / earth.dot(grey) * b.dot(grey), tone.x * 0.4)
	tune("skin_own", own)
	tune("skin_lit", b / own * _linear(_face.get_shader_parameter("tg_key"), Color(1.0, 0.93, 0.82)) * 0.92)
	tune("skin_dark", b / own * lerpf(tone.y, 1.0, 0.25) * _linear(_face.get_shader_parameter("tg_shade"), Color(0.62, 0.40, 0.46)) * 1.45)

static func _linear(got: Variant, fallback: Color) -> Vector3:
	var c: Color = (got if got is Color else fallback).srgb_to_linear()
	return Vector3(c.r, c.g, c.b)

# Where blows have opened him (gore.gd).
func opened(at: PackedVector4Array, blood: Color) -> void:
	if at == cuts and blood == _blood:
		return
	cuts = at.duplicate()
	_blood = blood
	tune("tg_wound", at)
	tune("tg_blood", blood)

# Everything that swells and tears with him (flesh.gd): his clothes and their pens, not the head.
func flesh() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for m in _mats + _inks.map(func(pair: Array) -> ShaderMaterial: return pair[0]):
		if not head_mats.has(m):
			out.append(m)
	return out

func tune(key: String, value: Variant) -> void:
	for m in _mats:
		m.set_shader_parameter(key, value)

func _worn(mi: MeshInstance3D) -> Array:
	var out: Array = []
	for s in range(mi.mesh.get_surface_count()):
		out.append(mi.get_surface_override_material(s))
	return out

# --- the build ------------------------------------------------------------------------------------------------------------
# A drawn hero's proportions, given to the mesh in its rest pose: wide shoulders, deep chest, narrow waist, full arms and thighs. Rest pose: arms out along x,
# front +z; shoulder joint 0.136 m from the middle, waist at 1.12, chest at 1.39.
static func _line(at: float, keys: Array) -> float: # [[place, value], ...] with soft steps between
	if at <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if at <= keys[i][0]:
			return lerpf(keys[i - 1][1], keys[i][1], smoothstep(keys[i - 1][0], keys[i][0], at))
	return keys[-1][1]

static func _hill(x: float, y: float, cx: float, cy: float, rx: float, ry: float) -> float:
	var d: float = Vector2((x - cx) / rx, (y - cy) / ry).length_squared()
	return exp(-d * 1.4)

# How far the surface swells here (metres): chest, belly, back.
static func _swell(p: Vector3) -> float:
	var x: float = absf(p.x)
	if p.z > 0.0:
		var chest: float = _hill(x, p.y, 0.078, 1.385, 0.075, 0.062) * smoothstep(0.004, 0.030, x) * smoothstep(1.300, 1.345, p.y)
		var belly: float = 0.0
		for row in [1.262, 1.205, 1.150]:
			belly = maxf(belly, _hill(x, p.y, 0.038, row, 0.034, 0.026))
		var flank: float = _hill(x, p.y, 0.125, 1.235, 0.030, 0.070)
		return (chest * 0.034 + belly * 0.011 + flank * 0.008) * smoothstep(0.0, 0.05, p.z)
	var blade: float = _hill(x, p.y, 0.085, 1.390, 0.060, 0.075)
	var spine: float = -0.010 * exp(-x * x / 0.0003) * smoothstep(1.05, 1.15, p.y) * (1.0 - smoothstep(1.42, 1.50, p.y))
	return (blade * 0.020 + spine) * smoothstep(0.0, 0.05, -p.z)

static func _build(p: Vector3, part: String, slot: int, much: float) -> Vector3:
	var q: Vector3 = p
	if part == "arms":
		var x: float = absf(p.x)
		var t: float = (x - 0.136) / 0.45 # 0 shoulder, 0.5 elbow, 1 wrist
		if slot == 16 or slot == 11 or slot <= 2 or slot == 8:
			var fat: float = _line(t, [[-0.10, 1.25], [0.08, 1.62], [0.20, 1.42], [0.30, 1.62], [0.48, 1.18], [0.62, 1.40], [0.92, 1.05], [1.02, 1.0]])
			fat = lerpf(1.0, fat, much)
			var front: float = 0.010 * _hill(t, 0.0, 0.28, 0.0, 0.16, 1.0) * much # the biceps lies in front
			q.y = 1.457 + (p.y - 1.457) * fat
			q.z = -0.003 + (p.z + 0.003) * fat + front
		else: # plates sit on the bigger arm
			var up: float = lerpf(1.0, _line(t, [[0.0, 1.20], [0.5, 1.12], [1.0, 1.04]]), much)
			q.y = 1.457 + (p.y - 1.457) * up
			q.z = p.z * up
		return q
	if part == "blades":
		return p
	if part == "head":
		var neck: float = 1.0 + 0.12 * much * (1.0 - smoothstep(1.495, 1.530, p.y)) # below the chin only: the drawn face lies a hair's breadth over the skin and would dip into it
		return Vector3(p.x * neck, p.y, -0.02 + (p.z + 0.02) * neck)
	if p.y > 0.98 and part == "torso":
		var wide: float = _line(p.y, [[0.98, 1.0], [1.12, 0.90], [1.22, 1.02], [1.36, 1.24], [1.44, 1.30], [1.50, 1.15]])
		var deep: float = _line(p.y, [[0.98, 1.0], [1.12, 0.94], [1.24, 1.02], [1.38, 1.18], [1.46, 1.12], [1.52, 1.05]])
		return Vector3(p.x * lerpf(1.0, wide, much), p.y, 0.01 + (p.z - 0.01) * lerpf(1.0, deep, much))
	if part == "legs" and p.y < 1.0 and slot in [12, 14, 15]: # trousers and greaves, each round its own leg
		var side: float = 0.073 if p.x > 0.0 else -0.073
		var thick: float = lerpf(1.0, _line(p.y, [[0.05, 1.0], [0.30, 1.16], [0.42, 1.24], [0.60, 1.08], [0.80, 1.26], [0.98, 1.10]]), much)
		return Vector3(side + (p.x - side) * thick, p.y, p.z * thick)
	return q

static func _part(n: String) -> String:
	if n.begins_with("Prop_"):
		return "blades"
	return {"Slot_HeadMask_HERO": "head", "Slot_UpperGarb_HERO": "torso", "VRM_Arms": "arms", "Slot_LowerSkirt_HERO": "legs"}.get(n, "legs")

# Broad shoulders need the joints further out, not only the mesh. Same place left and right, a few centimetres; the clips turn joints and never move them.
func widen(skel: Skeleton3D, metres: float) -> void:
	for s in ["L", "R"]:
		var arm: int = skel.find_bone("Arm_" + s)
		var up: int = skel.get_bone_parent(arm)
		var rest: Transform3D = skel.get_bone_rest(arm)
		var out: Vector3 = skel.get_bone_global_rest(arm).origin
		out = Vector3(signf(out.x), 0.0, 0.0) * metres
		_joints.append([skel, arm, rest.origin])
		skel.set_bone_pose_position(arm, rest.origin + skel.get_bone_global_rest(up).basis.inverse() * out)

static func _cell(part: String, slot: int) -> float:
	return COAT if part == "legs" and slot == 16 else (PLATE if part == "torso" and slot in [8, 9] else CELL)

# The drawn face lies over the skin of the head: both are one skin, or the shadow would tear along the seam.
static func _kin(part: String, slot: int) -> int:
	return 2 if part == "head" and slot >= 9 and slot <= 13 else slot

# --- the smoothing --------------------------------------------------------------------------------------------------------
# About 0.9 s of arithmetic for one fighter and one build. It is done once per game and kept; prepare() does it beside the game so that nothing stops.
static var _kept: Dictionary = {}    # [mesh, part, build] -> [new mesh, old mesh]
static var _busy: Dictionary = {}    # the same key -> [task, the numbers, old mesh]

static func _key(src: Mesh, part: String, much: float) -> String:
	return "%d %s %.2f" % [src.get_instance_id(), part, much]

static func _made(mi: MeshInstance3D, src: ArrayMesh, head: Vector3, part: String, much: float) -> ArrayMesh:
	var key: String = _key(src, part, much)
	if _busy.has(key):
		_finish(key)
	if not _kept.has(key):
		var parts: Array = _take(mi, src)
		_smooth(parts, head, part, much)
		_kept[key] = [_give(src, parts), src]
	return _kept[key][0]

# Call every frame until it says true: then dress() with this build takes no time.
static func prepare(model: Node3D, build: float) -> bool:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var much: float = build if skel.get_node_or_null("TargetFace") is Node else 0.0
	var head: Vector3 = skel.get_bone_global_rest(skel.find_bone("Head")).origin + Vector3(0.0, 0.08, 0.0)
	var done: bool = true
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if not dresses(mi):
			continue
		var part: String = _part(mi.name)
		var key: String = _key(mi.mesh, part, much)
		if _kept.has(key):
			continue
		if not _busy.has(key):
			var parts: Array = _take(mi, mi.mesh)
			_busy[key] = [WorkerThreadPool.add_task(_smooth.bind(parts, head, part, much)), parts, mi.mesh]
			done = false
		elif WorkerThreadPool.is_task_completed(_busy[key][0]):
			_finish(key)
		else:
			done = false
	return done

static func _finish(key: String) -> void:
	WorkerThreadPool.wait_for_task_completion(_busy[key][0])
	_kept[key] = [_give(_busy[key][2], _busy[key][1]), _busy[key][2]]
	_busy.erase(key)

# Before the game closes: a task that nobody waits for makes Godot hang on its way out.
static func close() -> void:
	for key in _busy:
		WorkerThreadPool.wait_for_task_completion(_busy[key][0])
	_busy.clear()
	_kept.clear()
	_taught.clear()

static func _take(mi: MeshInstance3D, src: ArrayMesh) -> Array: # [[arrays, is the drawn face, which of its bones carry hanging cloth], ...]
	var hang := PackedByteArray()
	if mi.skin != null:
		var skel: Node = mi.get_node_or_null(mi.skeleton)
		for i in range(mi.skin.get_bind_count()):
			var bone: String = mi.skin.get_bind_name(i)
			if bone.is_empty() and skel is Skeleton3D and mi.skin.get_bind_bone(i) >= 0:
				bone = (skel as Skeleton3D).get_bone_name(mi.skin.get_bind_bone(i))
			hang.append(1 if bone.begins_with("CoatSkirt") or bone.begins_with("Flap") else 0)
	var parts: Array = []
	for s in range(src.get_surface_count()):
		var face: bool = src.surface_get_name(s) == "VrmFace"
		parts.append([_trimmed(src.surface_get_arrays(s)) if face else src.surface_get_arrays(s), face, hang])
	return parts

# Where the sheet the face is drawn on found no jaw under it, its rim was left standing in the air: two splinters of skin beside the chin.
static func _trimmed(a: Array) -> Array:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for i in range(0, ix.size(), 3):
		var loose: bool = false
		for k in range(3):
			var v: Vector3 = p[ix[i + k]]
			loose = loose or absf(v.x) > 0.052 and v.z > 0.050 and v.y < 1.60 - (0.0595 - absf(v.x)) * 4.0
		if not loose:
			keep.append_array([ix[i], ix[i + 1], ix[i + 2]])
	a[Mesh.ARRAY_INDEX] = keep
	return a

static func _give(src: ArrayMesh, parts: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in range(parts.size()):
		var a: Array = parts[s][0]
		var flags: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if a[Mesh.ARRAY_CUSTOM0] != null else 0
		if a[Mesh.ARRAY_BONES] != null and (a[Mesh.ARRAY_BONES] as PackedInt32Array).size() == (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
		out.surface_set_name(s, src.surface_get_name(s))
		out.surface_set_material(s, src.surface_get_material(s))
	return out

# One triangle of every surface, stored exactly as _give() stores the whole (warm.gd).
static func first_triangles(src: ArrayMesh) -> ArrayMesh:
	var parts: Array = []
	for s in range(src.get_surface_count()):
		var a: Array = src.surface_get_arrays(s)
		var many: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for k in range(Mesh.ARRAY_MAX):
			if k != Mesh.ARRAY_INDEX and a[k] != null:
				@warning_ignore("integer_division")
				a[k] = a[k].slice(0, a[k].size() / many * 3)
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
		a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0])
		parts.append([a])
	return _give(src, parts)

static func _smooth(parts: Array, head: Vector3, part: String, much: float) -> void:
	var is_head: bool = part == "head"
	var sums: Dictionary = {}
	for s in range(parts.size()):
		var a: Array = parts[s][0]
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var slots: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		for i in range(p.size()):
			var from: Vector3 = p[i]
			p[i] = _build(from, part, int(slots[i].x + 0.5), much)
			if part == "torso" and from.y > 0.98 and from.y < 1.52:
				var hill: float = _swell(from) * much
				p[i] += Vector3(from.x * 1.1, 0.0, from.z).normalized() * hill # by place, not by normal: seams stay shut
		a[Mesh.ARRAY_VERTEX] = p
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3): # big faces count more
			var area: float = (p[ix[i + 1]] - p[ix[i]]).cross(p[ix[i + 2]] - p[ix[i]]).length() + 1e-9
			for k in range(3):
				var j: int = ix[i + k]
				var c: float = _cell(part, int(u[j].x + 0.5))
				var key := Vector4i(floori(p[j].x / c), floori(p[j].y / c), floori(p[j].z / c), _kin(part, int(u[j].x + 0.5)))
				var got: Array = sums.get(key, [Vector3.ZERO, Vector3.ZERO, 0.0])
				got[0] += nn[j] * area
				got[1] += p[j] * area
				got[2] += area
				sums[key] = got
	_hulls(parts)
	for s in range(parts.size()):
		var a: Array = parts[s][0]
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var face: bool = parts[s][1]
		var hang: PackedByteArray = _hanging(a, parts[s][2])
		var rest: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0] if a[Mesh.ARRAY_CUSTOM0] != null else PackedFloat32Array()
		var known: Dictionary = {}
		for i in range(p.size()):
			if known.has(p[i]) and known[p[i]][1] == int(u[i].x + 0.5) and (known[p[i]][0] as Vector3).dot(nn[i]) > 0.3:
				nn[i] = known[p[i]][0]
				continue
			var slot: int = int(u[i].x + 0.5)
			var c: float = _cell(part, slot)
			var at := Vector3i(floori(p[i].x / c), floori(p[i].y / c), floori(p[i].z / c))
			var sum: Vector3 = Vector3.ZERO
			for x in range(-1, 2):
				for y in range(-1, 2):
					for z in range(-1, 2):
						var got: Variant = sums.get(Vector4i(at.x + x, at.y + y, at.z + z, _kin(part, slot)))
						if got == null:
							continue
						var mid: Vector3 = got[1] / got[2]
						var w: float = exp(-mid.distance_squared_to(p[i]) / (c * c * 1.6))
						if (got[0] as Vector3).dot(nn[i]) > 0.0: # the far side of a thin plate does not count
							sum += got[0] * w
			var soft: Vector3 = sum.normalized() if sum.length() > 1e-12 else nn[i]
			if is_head and (face or slot <= 2): # the skin of the head: half of it is a plain egg
				var egg: Vector3 = ((p[i] - head) / Vector3(0.075, 0.115, 0.095)) / Vector3(0.075, 0.115, 0.095)
				# Jaw and neck take their light from the place alone, never from the triangles: a border that runs along a strip of them comes out as a saw.
				soft = soft.lerp(egg.normalized(), lerpf(0.55, 0.96, 1.0 - smoothstep(1.600, 1.635, p[i].y))).normalized()
				# The front of the face takes the light as one plane down to the edge of the chin: no red beard when he is seen from above or from the side.
				var plane: float = smoothstep(0.10, 0.45, soft.z) * smoothstep(1.522, 1.560, p[i].y) * (1.0 - 0.6 * smoothstep(0.022, 0.058, absf(p[i].x)))
				plane *= 1.0 - smoothstep(0.30, 0.60, -nn[i].y) # what looks at the floor is the underside of the jaw and stays dark
				soft = Vector3(soft.x, soft.y * (1.0 - 0.75 * plane), soft.z).normalized()
				soft = soft.lerp(Vector3(soft.x * 0.4, -1.0, 0.0), 0.8 * smoothstep(0.40, 0.70, -nn[i].y) * (1.0 - smoothstep(1.560, 1.585, p[i].y))).normalized()
				var pillar: Vector3 = Vector3(p[i].x, -0.02, p[i].z + 0.02).normalized()
				soft = soft.lerp(pillar, 1.0 - smoothstep(1.505, 1.540, p[i].y)).normalized()
			if is_head and slot in [4, 6, 7]: # hair: every clump keeps its own planes, only a little of the ball of the head in it
				soft = nn[i].lerp((p[i] - head).normalized(), 0.20).normalized()
			if part == "torso": # the forms of chest and belly go into the light as well, sharper than the mesh could carry them
				var o: Vector3 = Vector3(p[i].x / 1.15, p[i].y, p[i].z)
				var gx: float = (_swell(o + Vector3(0.002, 0.0, 0.0)) - _swell(o - Vector3(0.002, 0.0, 0.0))) / 0.004
				var gy: float = (_swell(o + Vector3(0.0, 0.002, 0.0)) - _swell(o - Vector3(0.0, 0.002, 0.0))) / 0.004
				soft = (soft - Vector3(gx, gy, 0.0) * 0.8 * much).normalized()
			if hang[i] == 1: # the coat is lit as one bell; its folds are drawn (sheet.gdshader)
				soft = Vector3(p[i].x, 0.10, p[i].z * 1.1).normalized() * (1.0 if Vector3(p[i].x, 0.0, p[i].z).dot(nn[i]) >= 0.0 else -1.0)
			known[p[i]] = [soft, slot]
			nn[i] = soft
		if not rest.is_empty():
			for i in range(p.size()):
				if hang[i] == 1:
					rest[i * 4 + 3] = 2.0 # "this is the coat"
			a[Mesh.ARRAY_CUSTOM0] = rest
		a[Mesh.ARRAY_NORMAL] = nn


# The pen's own directions: one per place, the mean of every face that meets there, so a line never tears at a hard edge. They lie in the tangents, which
# bend with the bones.
static func _hulls(parts: Array) -> void:
	var sums: Dictionary = {}
	for part in parts:
		var p: PackedVector3Array = part[0][Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = part[0][Mesh.ARRAY_INDEX]
		var nn: PackedVector3Array = part[0][Mesh.ARRAY_NORMAL]
		for i in range(0, ix.size(), 3):
			var across: Vector3 = (p[ix[i + 1]] - p[ix[i]]).cross(p[ix[i + 2]] - p[ix[i]])
			if across.length_squared() < 1e-18:
				continue
			across = across.normalized() * (1.0 if across.dot(nn[ix[i]] + nn[ix[i + 1]] + nn[ix[i + 2]]) >= 0.0 else -1.0)
			for k in range(3):
				var at: Vector3 = p[ix[i + k]]
				var u: Vector3 = (p[ix[i + (k + 1) % 3]] - at).normalized()
				var v: Vector3 = (p[ix[i + (k + 2) % 3]] - at).normalized()
				var key: Vector3i = Vector3i((at * 20000.0).round())
				sums[key] = (sums.get(key, Vector3.ZERO) as Vector3) + across * acos(clampf(u.dot(v), -1.0, 1.0)) # the wider the corner, the more it counts
	for part in parts:
		var p: PackedVector3Array = part[0][Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = part[0][Mesh.ARRAY_NORMAL]
		var pen_way := PackedFloat32Array()
		pen_way.resize(p.size() * 4)
		for i in range(p.size()):
			var way: Vector3 = sums.get(Vector3i((p[i] * 20000.0).round()), Vector3.ZERO)
			way = way.normalized() if way.length_squared() > 1e-6 else nn[i]
			pen_way[i * 4] = way.x
			pen_way[i * 4 + 1] = way.y
			pen_way[i * 4 + 2] = way.z
			pen_way[i * 4 + 3] = 1.0
		part[0][Mesh.ARRAY_TANGENT] = pen_way

# Which points hang on the coat's own bones.
static func _hanging(a: Array, cloth: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	var bones: Variant = a[Mesh.ARRAY_BONES]
	var n: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	out.resize(n)
	if bones == null or not cloth.has(1):
		return out
	@warning_ignore("integer_division")
	var per: int = (bones as PackedInt32Array).size() / n
	for i in range(n):
		var much: float = 0.0
		for k in range(per):
			if cloth[bones[i * per + k]] == 1:
				much += a[Mesh.ARRAY_WEIGHTS][i * per + k]
		out[i] = 1 if much > 0.5 else 0
	return out
