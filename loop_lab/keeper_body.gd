extends Node3D

# The Tollkeeper: a giant who carries his own bell-yoke, and the bell is his head. Built from code (no model file): one skinned mesh, one material, the
# fighters' own cel shader and ink line, so every tier and arena lights him like a fighter. The node stands on the floor and looks along -Z.
#   pose    a dictionary in his own directions: x = his right, y = up, z = ahead (see BASE). Hands and feet are places, elbows and knees follow (IK).
#   tick()  writes the pose, lets cape, chains and clapper swing after it, and puts the sword into his hand
const HIGH_M: float = 3.55
const BONES: Array = [ # name, parent, place in the rest pose (arms hang, legs straight)
	["Hips", "", Vector3(0.0, 1.62, 0.0)], ["Spine", "Hips", Vector3(0.0, 1.86, 0.0)], ["Chest", "Spine", Vector3(0.0, 2.16, 0.0)],
	["Neck", "Chest", Vector3(0.0, 2.68, -0.04)], ["Head", "Neck", Vector3(0.0, 2.86, -0.10)], ["Clapper", "Head", Vector3(0.0, 3.18, -0.10)],
	["Arm_R", "Chest", Vector3(0.47, 2.54, 0.0)], ["Elbow_R", "Arm_R", Vector3(0.47, 1.86, 0.0)], ["Hand_R", "Elbow_R", Vector3(0.47, 1.20, 0.0)],
	["Arm_L", "Chest", Vector3(-0.47, 2.54, 0.0)], ["Elbow_L", "Arm_L", Vector3(-0.47, 1.86, 0.0)], ["Hand_L", "Elbow_L", Vector3(-0.47, 1.20, 0.0)],
	["Hip_R", "Hips", Vector3(0.19, 1.56, 0.0)], ["Knee_R", "Hip_R", Vector3(0.19, 0.84, 0.0)], ["Foot_R", "Knee_R", Vector3(0.19, 0.10, 0.0)],
	["Hip_L", "Hips", Vector3(-0.19, 1.56, 0.0)], ["Knee_L", "Hip_L", Vector3(-0.19, 0.84, 0.0)], ["Foot_L", "Knee_L", Vector3(-0.19, 0.10, 0.0)],
	["CapeM_0", "Chest", Vector3(0.0, 2.62, 0.20)], ["CapeM_1", "CapeM_0", Vector3(0.0, 1.95, 0.30)], ["CapeM_2", "CapeM_1", Vector3(0.0, 1.25, 0.36)],
	["CapeR_0", "Chest", Vector3(0.44, 2.62, 0.16)], ["CapeR_1", "CapeR_0", Vector3(0.50, 1.95, 0.24)], ["CapeR_2", "CapeR_1", Vector3(0.52, 1.25, 0.30)],
	["CapeL_0", "Chest", Vector3(-0.44, 2.62, 0.16)], ["CapeL_1", "CapeL_0", Vector3(-0.50, 1.95, 0.24)], ["CapeL_2", "CapeL_1", Vector3(-0.52, 1.25, 0.30)],
	["ChainR_0", "Chest", Vector3(0.92, 2.74, 0.10)], ["ChainR_1", "ChainR_0", Vector3(0.92, 2.36, 0.10)],
	["ChainL_0", "Chest", Vector3(-0.92, 2.74, 0.10)], ["ChainL_1", "ChainL_0", Vector3(-0.92, 2.36, 0.10)]]
const SWING: Dictionary = { # bone: [length to the next, stiffness, damping, how far from rest it may turn (radians)]
	"CapeM_0": [0.68, 26.0, 5.0, 0.7], "CapeM_1": [0.70, 18.0, 4.0, 0.8], "CapeM_2": [0.90, 14.0, 3.4, 0.9],
	"CapeR_0": [0.68, 26.0, 5.0, 0.7], "CapeR_1": [0.70, 18.0, 4.0, 0.8], "CapeR_2": [0.90, 14.0, 3.4, 0.9],
	"CapeL_0": [0.68, 26.0, 5.0, 0.7], "CapeL_1": [0.70, 18.0, 4.0, 0.8], "CapeL_2": [0.90, 14.0, 3.4, 0.9],
	"ChainR_0": [0.38, 34.0, 2.2, 1.3], "ChainR_1": [0.40, 24.0, 1.8, 1.4], "ChainL_0": [0.38, 34.0, 2.2, 1.3], "ChainL_1": [0.40, 24.0, 1.8, 1.4],
	"Clapper": [0.36, 60.0, 1.4, 0.62]}
# hips = the pelvis from standing straight; lean and chest = degrees (ahead, to his right, turn to his left); head likewise, over the chest;
# hr hl = hands; sword = where the blade points; edge = the blade's flat turned about its length (degrees); two = 0..1 the left hand on the grip;
# dig = metres the point may go into the ground (else it slides along it); fr fl = the soles
const BASE: Dictionary = {
	"hips": Vector3(0.0, -0.10, 0.0), "lean": Vector3(6.0, 0.0, 0.0), "chest": Vector3(10.0, 0.0, 0.0), "head": Vector3(8.0, 0.0, 0.0),
	"hr": Vector3(0.72, 1.36, 0.22), "hl": Vector3(-0.66, 1.30, 0.20), 
	"sword": Vector3(0.22, -0.52, -0.80), "edge": 0.0, "two": 0.0, "dig": 0.0, "fr": Vector3(0.27, 0.0, -0.12), "fl": Vector3(-0.27, 0.0, 0.18)}
enum Slot { CLOTH, IRON, BRONZE, WRAP, VOID, GLOW, STEEL, RAG }
const COLOURS: Array = [Color(0.050, 0.046, 0.056), Color(0.22, 0.21, 0.22), Color(0.30, 0.19, 0.10), Color(0.74, 0.68, 0.58), Color(0.005, 0.005, 0.008),
	Color(1.0, 0.86, 0.55), Color(0.46, 0.45, 0.46), Color(0.20, 0.07, 0.07)]
const KINDS: Array = [0.0, 0.0, 1.0, 2.0, 3.0, 4.0, 0.0, 0.0] # 0 cel, 1 gold rim, 2 ash rim, 3 black, 4 light: character_body_3d.gd INK_KINDS
const BLADE_M: float = 2.95
const GRIP_M: float = 0.62
const TALLY_MAX: int = 40
const LEG_M: float = 1.40           # hip to ankle, all but straight

var skel: Skeleton3D = null
var body: MeshInstance3D = null
var sword: MeshInstance3D = null
var tally: MultiMeshInstance3D = null
var pose: Dictionary = BASE.duplicate()
var feet_world: Array = [null, null] # [right, left]: Transform3D of a planted sole in the world, null = where the pose has it
var heel: Array[float] = [0.0, 0.0] # how far a heel is up in its step (radians; less than 0 = the toes)
var torn: Array[float] = [0.0, 0.0] # metres a leg is too short for its sole (loop_jank.gd)
var push: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO] # what a blow adds: [pelvis (metres), chest, head (degrees)]
var material: ShaderMaterial = null
var _id: Dictionary = {}
var _rest: Dictionary = {}
var _g: Dictionary = {}              # bone -> its transform now, in this node
var _swing: Dictionary = {}          # bone -> [direction it hangs in, in the world; its speed]
var _st: SurfaceTool = null

func build(player: Node) -> void:
	skel = Skeleton3D.new()
	skel.name = "Bones"
	add_child(skel)
	for b in BONES:
		var i: int = skel.add_bone(b[0])
		_id[b[0]] = i
		var up: Vector3 = Vector3.ZERO
		if b[1] != "":
			skel.set_bone_parent(i, _id[b[1]])
			up = (_rest[b[1]] as Vector3)
		_rest[b[0]] = b[2]
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, (b[2] as Vector3) - up))
	skel.reset_bone_poses()
	material = _wear(player)
	body = MeshInstance3D.new()
	body.name = "KeeperBody"
	body.mesh = _body_mesh()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.extra_cull_margin = 2.0
	skel.add_child(body)
	body.skin = skel.create_skin_from_rest_transforms()
	body.skeleton = NodePath("..")
	body.set_surface_override_material(0, material)
	sword = MeshInstance3D.new()
	sword.name = "KeeperSword"
	sword.mesh = _sword_mesh()
	sword.set_surface_override_material(0, material)
	add_child(sword)
	_tally_node()
	_smear_node()
	for b in SWING:
		_swing[b] = [Vector3.DOWN, Vector3.ZERO]
	tick(0.0)

# The fighters' merged cel material with his own colours. It lives in the player's cache, so sliders, tiers and looks reach it like any other.
func _wear(player: Node) -> ShaderMaterial:
	var m: ShaderMaterial = player._ink_material(true).duplicate()
	var colours := PackedColorArray()
	var kinds := PackedFloat32Array()
	colours.resize(48)
	kinds.resize(48)
	for i in range(COLOURS.size()):
		colours[i] = COLOURS[i]
		kinds[i] = KINDS[i]
	m.set_shader_parameter("ink_palette", colours)
	m.set_shader_parameter("ink_kind", kinds)
	m.set_shader_parameter("ic_own_accent", 1.0)
	player._cel_mat_cache["loop:keeper"] = m
	player._sync_cel_materials()
	return m

func lit(slot: int, colour: Color) -> void:
	var c: PackedColorArray = material.get_shader_parameter("ink_palette")
	c[slot] = colour
	material.set_shader_parameter("ink_palette", c)

# --- the mesh -------------------------------------------------------------------------------------------------------------------------

func _vert(at: Vector3, n: Vector3, slot: int, bones: Array, share: float, line: float) -> void:
	_st.set_color(Color(0.5, line, 1.0 if slot in [Slot.IRON, Slot.BRONZE, Slot.STEEL] else 0.0, 0.0))
	_st.set_uv(Vector2.ZERO)
	_st.set_uv2(Vector2(float(slot), 0.0))
	_st.set_normal(n)
	if not bones.is_empty():
		_st.set_bones(PackedInt32Array([_id[bones[0]], _id[bones[1]], 0, 0]))
		_st.set_weights(PackedFloat32Array([1.0 - share, share, 0.0, 0.0]))
	_st.add_vertex(at)

# A tube through rings. ring = [middle, half width, half depth, bones [a, b], share of b, turn about the axis (degrees)]. `axis` = the way it runs, sides around
# it; `square` 0 round .. 1 boxy; hard = every ring keeps its own edge; inside = the lining is drawn too (cloth); rag = metres the last ring hangs unevenly.
func _tube(slot: int, rings: Array, axis: Vector3, sides: int = 12, square: float = 0.0, hard: bool = false, closed: bool = true, inside: int = -1, rag: float = 0.0, line: float = 1.0) -> void:
	var u: Vector3 = Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK
	var w: Vector3 = axis.cross(u).normalized()
	u = w.cross(axis).normalized()
	var pts: Array = []
	for r in range(rings.size()):
		var ring: Array = rings[r]
		var row: Array[Vector3] = []
		var turn: float = deg_to_rad(float(ring[5]) if ring.size() > 5 else 0.0)
		for k in range(sides):
			var a: float = TAU * float(k) / float(sides) + turn
			var c := Vector2(cos(a), sin(a))
			var box: float = 1.0 / maxf(maxf(absf(c.x), absf(c.y)), 0.001)
			c *= lerpf(1.0, minf(box, 1.32), square)
			var at: Vector3 = (ring[0] as Vector3) + u * c.x * float(ring[1]) + w * c.y * float(ring[2])
			if rag > 0.0 and r == rings.size() - 1:
				at += axis * rag * (fposmod(sin(float(k) * 12.9898 + float(slot)) * 43758.5, 1.0) - (0.65 if k % 2 == 0 else 0.0))
			row.append(at)
		pts.append(row)
	for r in range(rings.size() - 1):
		for k in range(sides):
			var j: int = (k + 1) % sides
			var q: Array = [[r, k], [r, j], [r + 1, j], [r + 1, k]]
			for t: Array in [[0, 2, 1], [0, 3, 2]]:
				_face(pts, rings, q, t, slot, sides, hard, false, line)
				if inside >= 0:
					_face(pts, rings, q, [t[0], t[2], t[1]], inside, sides, hard, true, 0.0)
	if closed:
		for e: int in [0, rings.size() - 1]:
			var n: Vector3 = axis * (-1.0 if e == 0 else 1.0)
			for k in range(sides):
				var j: int = (k + 1) % sides
				var ring: Array = rings[e]
				var tri: Array = [ring[0], pts[e][k], pts[e][j]] if e == 0 else [ring[0], pts[e][j], pts[e][k]]
				if ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).dot(n) > 0.0:
					tri = [tri[0], tri[2], tri[1]]
				for p: Vector3 in tri:
					_vert(p, n, slot, ring[3] if ring.size() > 3 else [], float(ring[4]) if ring.size() > 4 else 0.0, line)

func _face(pts: Array, rings: Array, q: Array, t: Array, slot: int, sides: int, hard: bool, back: bool, line: float) -> void:
	var p: Array = [pts[q[t[0]][0]][q[t[0]][1]], pts[q[t[1]][0]][q[t[1]][1]], pts[q[t[2]][0]][q[t[2]][1]]]
	var flat: Vector3 = -((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).normalized() # Godot winds clockwise
	for i in range(3):
		var r: int = q[t[i]][0]
		var k: int = q[t[i]][1]
		var ring: Array = rings[r]
		var n: Vector3 = flat
		if not hard:
			var round_n: Vector3 = ((pts[r][(k + 1) % sides] as Vector3) - (pts[r][(k + sides - 1) % sides] as Vector3)).cross((pts[mini(r + 1, rings.size() - 1)][k] as Vector3) - (pts[maxi(r - 1, 0)][k] as Vector3)).normalized()
			if round_n.dot(flat) < 0.0:
				round_n = -round_n
			n = round_n if round_n.length_squared() > 0.5 else flat
		_vert(p[i], n, slot, ring[3] if ring.size() > 3 else [], float(ring[4]) if ring.size() > 4 else 0.0, line)
	if back:
		return

func _r(at: Vector3, wide: float, deep: float, a: String, b: String = "", share: float = 0.0, turn: float = 0.0) -> Array:
	return [at, wide, deep, [a, b if b != "" else a], share, turn]

func _body_mesh() -> ArrayMesh:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	var down := Vector3.DOWN
	# The trunk: a starved chest under wrappings, a sash, a rib cage of iron bands.
	_tube(Slot.CLOTH, [_r(Vector3(0, 1.52, 0), 0.22, 0.17, "Hips"), _r(Vector3(0, 1.70, 0), 0.20, 0.15, "Hips", "Spine", 0.4), _r(Vector3(0, 1.92, -0.01), 0.17, 0.13, "Spine", "Chest", 0.3),
		_r(Vector3(0, 2.18, -0.03), 0.27, 0.19, "Chest"), _r(Vector3(0, 2.44, -0.02), 0.37, 0.21, "Chest"), _r(Vector3(0, 2.62, 0.02), 0.30, 0.17, "Chest"), _r(Vector3(0, 2.74, 0.0), 0.12, 0.11, "Chest", "Neck", 0.6)], up, 14, 0.25)
	for i in range(4):
		var y: float = 2.02 + 0.125 * float(i)
		var wide: float = [0.225, 0.275, 0.335, 0.375][i]
		_tube(Slot.IRON, [_r(Vector3(0, y - 0.03, -0.03), wide, 0.165 + 0.012 * i, "Chest", "Spine", 0.4 if i == 0 else 0.0), _r(Vector3(0, y, -0.035), wide + 0.03, 0.195 + 0.012 * i, "Chest", "Spine", 0.4 if i == 0 else 0.0),
			_r(Vector3(0, y + 0.03, -0.03), wide + 0.005, 0.17 + 0.012 * i, "Chest", "Spine", 0.4 if i == 0 else 0.0)], up, 14, 0.25, true, false)
	_tube(Slot.WRAP, [_r(Vector3(0, 1.80, -0.005), 0.195, 0.150, "Hips", "Spine", 0.6), _r(Vector3(0, 1.90, -0.012), 0.185, 0.145, "Spine", "Chest", 0.3), _r(Vector3(0, 1.98, -0.018), 0.205, 0.155, "Spine", "Chest", 0.6)], up, 14, 0.25, true, false)
	_tube(Slot.WRAP, [_r(Vector3(0.02, 2.50, -0.02), 0.385, 0.222, "Chest"), _r(Vector3(-0.02, 2.58, -0.005), 0.345, 0.205, "Chest"), _r(Vector3(0, 2.66, 0.015), 0.27, 0.17, "Chest")], up, 14, 0.25, true, false)
	_tube(Slot.RAG, [_r(Vector3(0, 1.60, 0), 0.25, 0.20, "Hips"), _r(Vector3(0, 1.69, 0), 0.265, 0.21, "Hips"), _r(Vector3(0, 1.78, 0), 0.22, 0.17, "Hips", "Spine", 0.4)], up, 12, 0.2, true, false)
	# The skirt of his robe, torn, open where the knees push through.
	var skirt: Array = []
	for row in [[1.70, 0.245, 0.195, 0.0], [1.42, 0.31, 0.26, 0.30], [1.05, 0.37, 0.33, 0.55], [0.62, 0.43, 0.41, 0.62], [0.36, 0.47, 0.46, 0.62]]:
		skirt.append(row)
	_skirt(skirt)
	_tube(Slot.RAG, [_r(Vector3(0, 1.68, -0.205), 0.12, 0.018, "Hips"), _r(Vector3(0, 1.25, -0.295), 0.135, 0.018, "Hips"), _r(Vector3(0, 0.70, -0.37), 0.11, 0.015, "Hips")], down, 8, 0.8, false, true, -1, 0.12)
	# Legs: thin, in iron.
	for s: String in ["R", "L"]:
		var x: float = 0.19 if s == "R" else -0.19
		_tube(Slot.CLOTH, [_r(Vector3(x, 1.58, 0), 0.115, 0.125, "Hip_" + s), _r(Vector3(x, 1.2, 0), 0.10, 0.11, "Hip_" + s), _r(Vector3(x, 0.86, 0), 0.075, 0.08, "Hip_" + s, "Knee_" + s, 0.5)], down, 10)
		_tube(Slot.IRON, [_r(Vector3(x, 0.98, -0.02), 0.085, 0.10, "Hip_" + s, "Knee_" + s, 0.4), _r(Vector3(x, 0.86, -0.05), 0.105, 0.125, "Hip_" + s, "Knee_" + s, 0.6), _r(Vector3(x, 0.76, -0.02), 0.085, 0.095, "Knee_" + s)], down, 8, 0.0, true)
		_tube(Slot.IRON, [_r(Vector3(x, 0.78, 0), 0.075, 0.085, "Knee_" + s), _r(Vector3(x, 0.55, 0.01), 0.095, 0.11, "Knee_" + s), _r(Vector3(x, 0.16, 0), 0.06, 0.07, "Knee_" + s, "Foot_" + s, 0.4)], down, 8, 0.0, true)
		_tube(Slot.IRON, [_r(Vector3(x, 0.09, 0.13), 0.06, 0.07, "Foot_" + s), _r(Vector3(x, 0.09, 0.0), 0.085, 0.10, "Foot_" + s), _r(Vector3(x, 0.06, -0.18), 0.08, 0.065, "Foot_" + s), _r(Vector3(x, 0.03, -0.38), 0.035, 0.03, "Foot_" + s)], Vector3.FORWARD, 8, 0.4, true)
	# Arms: too long, in pale wrappings; iron on the shoulder, the forearm and the hands.
	for s: String in ["R", "L"]:
		var x: float = 0.47 if s == "R" else -0.47
		var a: String = "Arm_" + s
		var e: String = "Elbow_" + s
		var h: String = "Hand_" + s
		_tube(Slot.WRAP, [_r(Vector3(x, 2.60, 0), 0.10, 0.11, a), _r(Vector3(x, 2.36, 0), 0.105, 0.115, a), _r(Vector3(x, 2.05, 0), 0.075, 0.08, a), _r(Vector3(x, 1.86, 0), 0.07, 0.075, a, e, 0.5), _r(Vector3(x, 1.66, 0), 0.085, 0.09, e), _r(Vector3(x, 1.26, 0), 0.05, 0.055, e, h, 0.4)], down, 10)
		for i in range(3):
			_tube(Slot.IRON, [_r(Vector3(x * (1.0 + 0.05 * i), 2.70 - 0.13 * i, 0), 0.10 + 0.03 * i, 0.12 + 0.025 * i, a, "Chest", 0.55 - 0.25 * i), _r(Vector3(x * (1.10 + 0.05 * i), 2.60 - 0.14 * i, 0), 0.165 + 0.01 * i, 0.185 + 0.005 * i, a, "Chest", 0.55 - 0.25 * i)], down, 10, 0.2, true, false, Slot.VOID)
		_tube(Slot.IRON, [_r(Vector3(x, 1.80, 0), 0.10, 0.11, e), _r(Vector3(x, 1.72, 0), 0.12, 0.13, e), _r(Vector3(x, 1.36, 0), 0.075, 0.085, e), _r(Vector3(x, 1.31, 0), 0.095, 0.105, e)], down, 8, 0.0, true, false, Slot.VOID)
		_tube(Slot.IRON, [_r(Vector3(x, 1.27, 0), 0.05, 0.07, h), _r(Vector3(x, 1.18, 0), 0.055, 0.095, h), _r(Vector3(x, 1.10, 0), 0.045, 0.085, h)], down, 8, 0.5, true)
		var inward: float = -signf(x)
		for f in range(4): # hooked fingers, closed round the grip on the right
			var z: float = -0.075 + 0.05 * float(f)
			var bend: float = 0.085 if s == "R" else 0.045
			_tube(Slot.IRON, [_r(Vector3(x, 1.12, z), 0.022, 0.022, h), _r(Vector3(x + inward * 0.01, 1.02, z), 0.021, 0.021, h), _r(Vector3(x + inward * bend, 0.95 if s == "L" else 0.985, z), 0.018, 0.018, h), _r(Vector3(x + inward * bend * 1.7, 0.86 if s == "L" else 1.03, z), 0.004, 0.004, h)], down, 5, 0.0, true)
		_tube(Slot.IRON, [_r(Vector3(x + inward * 0.03, 1.18, -0.08), 0.024, 0.024, h), _r(Vector3(x + inward * 0.09, 1.10, -0.13), 0.02, 0.02, h), _r(Vector3(x + inward * 0.11, 1.00, -0.13), 0.004, 0.004, h)], down, 5, 0.0, true)
	# The yoke: the beam a bell hangs from, across his shoulders, with chains at both ends.
	_tube(Slot.IRON, [_r(Vector3(-1.02, 2.80, 0.12), 0.05, 0.05, "Chest"), _r(Vector3(-0.96, 2.80, 0.12), 0.085, 0.085, "Chest"), _r(Vector3(-0.60, 2.78, 0.13), 0.07, 0.07, "Chest"), _r(Vector3(0, 2.80, 0.15), 0.10, 0.09, "Chest"),
		_r(Vector3(0.60, 2.78, 0.13), 0.07, 0.07, "Chest"), _r(Vector3(0.96, 2.80, 0.12), 0.085, 0.085, "Chest"), _r(Vector3(1.02, 2.80, 0.12), 0.05, 0.05, "Chest")], Vector3.RIGHT, 6, 0.6, true)
	for x: float in [-0.66, -0.30, 0.30, 0.66]:
		_tube(Slot.BRONZE, [_r(Vector3(x - 0.035, 2.79, 0.135), 0.095, 0.095, "Chest"), _r(Vector3(x + 0.035, 2.79, 0.135), 0.095, 0.095, "Chest")], Vector3.RIGHT, 8, 0.4, true)
	for s: String in ["R", "L"]:
		var x: float = 0.92 if s == "R" else -0.92
		for i in range(8):
			var y: float = 2.70 - 0.092 * float(i)
			var on: String = "Chain%s_%d" % [s, 0 if i < 4 else 1]
			var flat: bool = i % 2 == 0
			_tube(Slot.IRON, [_r(Vector3(x, y + 0.052, 0.10), 0.012, 0.012, on), _r(Vector3(x, y, 0.10), 0.034 if flat else 0.013, 0.013 if flat else 0.034, on), _r(Vector3(x, y - 0.052, 0.10), 0.012, 0.012, on)], down, 6, 0.0, true)
		var end: String = "Chain%s_1" % s
		_bell(Vector3(x, 1.95, 0.10), 0.085, 0.17, end, end, 8)
	# The great bell.
	_bell(Vector3(0, 3.48, -0.10), 0.36, 0.72, "Head", "Clapper", 20)
	_tube(Slot.CLOTH, [_r(Vector3(0, 2.62, -0.02), 0.13, 0.12, "Chest", "Neck", 0.5), _r(Vector3(0, 2.86, -0.06), 0.075, 0.075, "Neck"), _r(Vector3(0, 3.05, -0.10), 0.06, 0.06, "Head")], up, 8)
	_crack()
	_cape()
	_st.index()
	var mesh: ArrayMesh = _st.commit()
	mesh.surface_set_name(0, "Keeper")
	return mesh

func _bell(top: Vector3, wide: float, high: float, on: String, tongue: String, sides: int) -> void:
	var rows: Array = []
	for r in [[0.0, 0.16], [0.03, 0.42], [0.12, 0.56], [0.38, 0.64], [0.68, 0.76], [0.86, 0.92], [0.95, 1.04], [1.0, 1.0]]:
		rows.append(_r(top + Vector3.DOWN * high * float(r[0]), wide * float(r[1]), wide * float(r[1]), on))
	_tube(Slot.BRONZE, rows, Vector3.DOWN, sides, 0.0, false, false, Slot.VOID)
	for at in [[0.30, 0.655], [0.74, 0.835]]: # raised bands
		var y: Vector3 = top + Vector3.DOWN * high * float(at[0])
		_tube(Slot.BRONZE, [_r(y + Vector3.UP * high * 0.018, wide * float(at[1]), wide * float(at[1]), on), _r(y, wide * (float(at[1]) + 0.045), wide * (float(at[1]) + 0.045), on), _r(y - Vector3.UP * high * 0.018, wide * (float(at[1]) + 0.01), wide * (float(at[1]) + 0.01), on)], Vector3.DOWN, sides, 0.0, true, false)
	_tube(Slot.IRON, [_r(top + Vector3.UP * wide * 0.36, wide * 0.10, wide * 0.24, on), _r(top + Vector3.UP * wide * 0.16, wide * 0.12, wide * 0.32, on), _r(top - Vector3.UP * 0.01, wide * 0.10, wide * 0.20, on)], Vector3.DOWN, 6, 0.5, true)
	_tube(Slot.IRON, [_r(top + Vector3.DOWN * high * 0.42, wide * 0.045, wide * 0.045, tongue), _r(top + Vector3.DOWN * high * 0.86, wide * 0.06, wide * 0.06, tongue), _r(top + Vector3.DOWN * high * 0.96, wide * 0.17, wide * 0.17, tongue),
		_r(top + Vector3.DOWN * high * 1.06, wide * 0.19, wide * 0.19, tongue), _r(top + Vector3.DOWN * high * 1.15, wide * 0.08, wide * 0.08, tongue)], Vector3.DOWN, 8)

# The crack down the front of the great bell, lit from inside: his only eye.
func _crack() -> void:
	var line: Array = [[-0.16, 0.05, 0.004], [-0.10, 0.12, 0.020], [-0.145, 0.22, 0.034], [-0.06, 0.33, 0.046], [-0.10, 0.44, 0.056], [0.0, 0.56, 0.040], [-0.03, 0.66, 0.030], [0.025, 0.72, 0.012]]
	for i in range(line.size() - 1):
		var pts: Array = []
		for k in [i, i + 1]:
			for side: float in [-1.0, 1.0]:
				var y: float = 3.48 - 0.72 * float(line[k][1]) / 0.72 * 0.98
				var a: float = (float(line[k][0]) + side * float(line[k][2])) * 2.6
				var r: float = _bell_at((3.48 - y) / 0.72) * 0.36 + 0.034
				pts.append(Vector3(sin(a) * r, y, -0.10 - cos(a) * r))
		for t: Array in [[0, 1, 2], [1, 3, 2]]:
			var n: Vector3 = Vector3(sin(float(line[i][0]) * 2.6), 0.0, -cos(float(line[i][0]) * 2.6))
			var tri: Array = [pts[t[0]], pts[t[1]], pts[t[2]]]
			if ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).dot(n) > 0.0:
				tri = [tri[0], tri[2], tri[1]]
			for p: Vector3 in tri:
				_vert(p, n, Slot.GLOW, ["Head", "Head"], 0.0, 0.0)

static func _bell_at(t: float) -> float:
	var rows: Array = [[0.0, 0.16], [0.03, 0.42], [0.12, 0.56], [0.38, 0.64], [0.68, 0.76], [0.86, 0.92], [0.95, 1.04], [1.0, 1.0]]
	for i in range(rows.size() - 1):
		if t <= float(rows[i + 1][0]):
			return lerpf(rows[i][1], rows[i + 1][1], (t - float(rows[i][0])) / (float(rows[i + 1][0]) - float(rows[i][0])))
	return 1.0

# Cloth round both legs: its front half follows the nearer leg.
func _skirt(rows: Array) -> void:
	var sides: int = 18
	var grid: Array = []
	for r in range(rows.size()):
		var row: Array = []
		for k in range(sides):
			var a: float = TAU * float(k) / float(sides)
			var fold: float = 1.0 + (0.10 if k % 2 == 0 else -0.05) * float(r) / float(rows.size() - 1)
			var at := Vector3(cos(a) * float(rows[r][1]) * fold, float(rows[r][0]), sin(a) * float(rows[r][2]) * fold)
			if r == rows.size() - 1:
				at.y += 0.30 * (fposmod(sin(float(k) * 78.233) * 43758.5, 1.0) - 0.35)
			row.append([at, "Hip_R" if at.x > 0.0 else "Hip_L", float(rows[r][3]) * smoothstep(0.0, 0.16, absf(at.x))])
		grid.append(row)
	_sheet(grid, true, Slot.CLOTH, Slot.VOID, "Hips")

func _cape() -> void:
	var grid: Array = []
	var down: Array = [[2.76, 0], [2.42, 0], [1.95, 1], [1.60, 1], [1.25, 2], [0.80, 2], [0.32, 2]]
	var across: int = 14
	for r in range(down.size()):
		var row: Array = []
		var t: float = float(r) / float(down.size() - 1)
		for k in range(across + 1):
			var x: float = lerpf(-1.0, 1.0, float(k) / float(across))
			var wide: float = lerpf(0.50, 0.80, t)
			var at := Vector3(x * wide, float(down[r][0]), lerpf(0.20, 0.40, t) - 0.20 * x * x * (1.0 - 0.4 * t) + (0.05 if k % 2 == 0 else -0.05) * t)
			if r == down.size() - 1:
				at.y += 0.75 * (fposmod(sin(float(k) * 39.425) * 43758.5, 1.0) - 0.3) * (0.5 + 0.5 * absf(x))
			var side: String = "CapeR_%d" if x > 0.0 else "CapeL_%d"
			row.append([at, side % int(down[r][1]), smoothstep(0.1, 0.9, absf(x)), "CapeM_%d" % int(down[r][1])])
		grid.append(row)
	_sheet(grid, false, Slot.CLOTH, Slot.RAG, "")

# A cloth from a grid of [place, bone, its share, other bone]. Both faces are drawn.
func _sheet(grid: Array, ring: bool, slot: int, lining: int, base_bone: String) -> void:
	var n_k: int = (grid[0] as Array).size()
	var middle := Vector3(0.0, 0.0, 0.0)
	for r in range(grid.size() - 1):
		for k in range(n_k if ring else n_k - 1):
			var j: int = (k + 1) % n_k
			for t: Array in [[[r, k], [r, j], [r + 1, j]], [[r, k], [r + 1, j], [r + 1, k]]]:
				var p: Array = [grid[t[0][0]][t[0][1]], grid[t[1][0]][t[1][1]], grid[t[2][0]][t[2][1]]]
				var n: Vector3 = ((p[1][0] - p[0][0]) as Vector3).cross(p[2][0] - p[0][0]).normalized()
				var out: Vector3 = ((p[0][0] as Vector3) - middle) * Vector3(1, 0, 1)
				if n.dot(out) < 0.0:
					n = -n
				for face in [[n, slot, 1.0], [-n, lining, 0.0]]:
					var tri: Array = p.duplicate()
					if ((tri[1][0] - tri[0][0]) as Vector3).cross(tri[2][0] - tri[0][0]).dot(face[0]) > 0.0:
						tri = [tri[0], tri[2], tri[1]]
					for v: Array in tri:
						var other: String = v[3] if v.size() > 3 else base_bone
						_vert((v[0] as Vector3) + (face[0] as Vector3) * 0.006, face[0], face[1], [other, v[1]], v[2], face[2])

func _sword_mesh() -> ArrayMesh:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	_tube(Slot.WRAP, [[Vector3(0, -GRIP_M, 0), 0.030, 0.030], [Vector3(0, 0.10, 0), 0.034, 0.034]], up, 8, 0.0, true)
	_tube(Slot.IRON, [[Vector3(0, -GRIP_M - 0.10, 0), 0.02, 0.02], [Vector3(0, -GRIP_M - 0.04, 0), 0.065, 0.05], [Vector3(0, -GRIP_M + 0.02, 0), 0.04, 0.04]], up, 6, 0.0, true)
	_tube(Slot.IRON, [[Vector3(-0.30, 0.16, 0), 0.02, 0.02], [Vector3(-0.22, 0.13, 0), 0.05, 0.045], [Vector3(0, 0.12, 0), 0.075, 0.065], [Vector3(0.22, 0.13, 0), 0.05, 0.045], [Vector3(0.30, 0.16, 0), 0.02, 0.02]], Vector3.RIGHT, 6, 0.5, true)
	# The blade: a slab with a ground edge on both sides, notched by use, and a point.
	var left: Array = [[0.16, 0.13], [0.55, 0.155], [0.80, 0.160], [0.84, 0.135], [0.90, 0.162], [1.45, 0.170], [1.50, 0.150], [1.57, 0.172], [2.10, 0.178], [2.42, 0.180], [2.95, 0.0]]
	var right: Array = [[0.16, 0.13], [0.50, 0.150], [1.05, 0.165], [1.10, 0.125], [1.19, 0.166], [1.78, 0.172], [1.82, 0.158], [1.87, 0.174], [2.12, 0.178], [2.42, 0.180], [2.95, 0.0]]
	for i in range(left.size() - 1):
		for front: float in [1.0, -1.0]:
			var core: Array = []
			var edge: Array = []
			for k in [i, i + 1]:
				var thick: float = 0.034 * (1.0 if k < left.size() - 1 else 0.0)
				var share: float = 0.62 if k < left.size() - 1 else 0.0
				core.append([Vector3(-float(left[k][1]) * share, (float(left[k][0]) + float(right[k][0])) * 0.5, thick * front), Vector3(float(right[k][1]) * share, (float(left[k][0]) + float(right[k][0])) * 0.5, thick * front)])
				edge.append([Vector3(-float(left[k][1]), left[k][0], 0.0), Vector3(float(right[k][1]), right[k][0], 0.0)])
			_quad([core[0][0], core[0][1], core[1][1], core[1][0]], Vector3(0, 0, front), Slot.IRON)
			_quad([edge[0][0], core[0][0], core[1][0], edge[1][0]], Vector3(-0.5, 0, front), Slot.STEEL)
			_quad([core[0][1], edge[0][1], edge[1][1], core[1][1]], Vector3(0.5, 0, front), Slot.STEEL)
	_st.index()
	return _st.commit()

func _quad(p: Array, side: Vector3, slot: int) -> void:
	for t: Array in [[0, 1, 2], [0, 2, 3]]:
		var tri: Array = [p[t[0]], p[t[1]], p[t[2]]]
		var n: Vector3 = ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
		if n.length_squared() < 0.5:
			continue
		if n.dot(side) < 0.0:
			n = -n
		if ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).dot(n) > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for v: Vector3 in tri:
			_vert(v, n, slot, [], 0.0, 1.0)

# One glowing stroke on the blade for every life he took, in fives like on a prison wall.
func _tally_node() -> void:
	tally = MultiMeshInstance3D.new()
	tally.name = "Tally"
	var stroke := BoxMesh.new()
	stroke.size = Vector3(0.014, 0.085, 0.084)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stroke
	mm.instance_count = TALLY_MAX
	for i in range(TALLY_MAX):
		@warning_ignore("integer_division")
		var five: int = i / 5
		var k: int = i % 5
		var at := Vector3(-0.054 + 0.036 * float(k), 0.42 + 0.155 * float(five), 0.0)
		var turn := Basis.IDENTITY
		if k == 4: # the fifth crosses the four
			at.x = 0.0
			turn = Basis(Vector3.BACK, deg_to_rad(62.0)).scaled_local(Vector3(1.0, 1.75, 1.0))
		mm.set_instance_transform(i, Transform3D(turn, at))
	mm.visible_instance_count = 0
	tally.multimesh = mm
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = COLOURS[Slot.GLOW]
	tally.material_override = glow
	tally.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sword.add_child(tally)

func count(lives: int) -> void:
	tally.multimesh.visible_instance_count = mini(lives, TALLY_MAX)

# --- the pose -------------------------------------------------------------------------------------------------------------------------

static func dir(v: Vector3) -> Vector3: # his directions -> this node's
	return Vector3(v.x, v.y, -v.z)

static func _turn(v: Vector3) -> Basis: # degrees ahead, to his right, turned to his left
	return Basis(Vector3.UP, deg_to_rad(v.z)) * Basis(Vector3.BACK, deg_to_rad(-v.y)) * Basis(Vector3.RIGHT, deg_to_rad(-v.x))

func of(key: String) -> Variant:
	return pose.get(key, BASE[key])

func _child(name_: String, parent: String, turn: Basis) -> void:
	var up: Transform3D = _g[parent]
	_g[name_] = Transform3D(turn, up * ((_rest[name_] as Vector3) - (_rest[parent] as Vector3)))

static func _along(way: Vector3, front: Vector3) -> Basis: # a bone that hangs down at rest, turned along `way`, its front towards `front`
	var y: Vector3 = -way.normalized()
	var z: Vector3 = -(front - y * front.dot(y))
	if z.length_squared() < 1.0e-6:
		z = y.cross(Vector3.RIGHT)
	z = z.normalized()
	return Basis(y.cross(z), y, z)

# Where an elbow points: down, back and out while the hand is before him, and from there it turns with the arm. The one direction in which that would flip over is
# behind his back and up, where no hand goes.
static func _elbow(way: Vector3, chest: Basis, out: float) -> Vector3:
	var usual: Vector3 = chest * Vector3(0.35 * out, -0.35, -0.85).normalized()
	var pole: Vector3 = chest * Vector3(0.80 * out, -0.55, 0.25)
	var u: Vector3 = way.normalized()
	return Quaternion(usual, u) * pole if usual.dot(u) > -0.999 else pole

# Two bones from `from` towards `goal`; returns [first turn, joint, second turn, end].
static func _limb(from: Vector3, goal: Vector3, a: float, b: float, pole: Vector3, front_is_pole: bool) -> Array:
	var to: Vector3 = goal - from
	var d: float = clampf(to.length(), absf(a - b) + 0.12, (a + b) * 0.985)
	var u: Vector3 = to.normalized() if to.length_squared() > 1.0e-6 else Vector3.DOWN
	var p: Vector3 = pole - u * pole.dot(u)
	p = p.normalized() if p.length_squared() > 1.0e-6 else u.cross(Vector3.RIGHT).normalized()
	var x: float = (a * a - b * b + d * d) / (2.0 * d)
	var joint: Vector3 = from + u * x + p * sqrt(maxf(a * a - x * x, 0.0))
	var end: Vector3 = from + u * d
	var face: Vector3 = p if front_is_pole else -p
	return [_along(joint - from, face), joint, _along(end - joint, face), end]

func tick(delta: float) -> void:
	if _shards != null and _shards.visible:
		_fall_apart(delta)
	var hips: Basis = _turn(of("lean"))
	_g["Hips"] = Transform3D(hips, (_rest["Hips"] as Vector3) + dir((of("hips") as Vector3) + (push[0] as Vector3)))
	var soles: Array[Transform3D] = []
	var sink: float = 0.0
	for i in range(2): # a leg too short for its step: behind him the heel comes up and the toes stay, and for the rest he sinks into the step
		var sole := Transform3D(Basis.IDENTITY, dir(of("fr" if i == 0 else "fl")))
		if feet_world[i] != null:
			sole = global_transform.affine_inverse() * (feet_world[i] as Transform3D)
		var hip: Vector3 = (_g["Hips"] as Transform3D) * ((_rest["Hip_R" if i == 0 else "Hip_L"] as Vector3) - (_rest["Hips"] as Vector3))
		var to: Vector3 = hip - (sole.origin + sole.basis.y * 0.10)
		var short: float = maxf(0.0, to.length() - LEG_M + 0.12)
		var need: float = 1.2 * (1.0 - exp(-short * short / 0.035)) * smoothstep(0.25, -0.25, to.z)
		var up: float = Vector2(need, maxf(heel[i], 0.0)).length() + minf(heel[i], 0.0)
		var on: Vector3 = Vector3(0.0, 0.02, -0.32) if up > 0.0 else Vector3.ZERO # he rolls over his toes, or comes down on the heel
		var stays: Vector3 = sole * on
		sole.basis = sole.basis * Basis(Vector3.RIGHT, -up)
		sole.origin = stays - sole.basis * on
		soles.append(sole)
		to = hip - (sole.origin + sole.basis.y * 0.10)
		var wide: float = minf(Vector2(to.x, to.z).length(), LEG_M * 0.93)
		var deep: float = to.y - sqrt(LEG_M * LEG_M - wide * wide)
		sink = Vector2(sink, (deep + sqrt(deep * deep + 0.012)) * 0.5).length() # softly, so no knee snaps straight
	_g["Hips"] = Transform3D(hips, (_g["Hips"] as Transform3D).origin - Vector3.UP * sink)
	var bend: Vector3 = (of("chest") as Vector3) + (push[1] as Vector3)
	_child("Spine", "Hips", hips * _turn(bend * 0.4))
	var chest: Basis = hips * _turn(bend)
	_child("Chest", "Spine", chest)
	var nod: Vector3 = (of("head") as Vector3) + (push[2] as Vector3)
	_child("Neck", "Chest", chest * _turn(nod * 0.4))
	_child("Head", "Neck", chest * _turn(nod))
	# The sword hand, then the other one, on the grip if he holds with both.
	var blade: Vector3 = dir(of("sword")).normalized()
	var blade_b := Basis.IDENTITY
	for s: String in ["R", "L"]:
		_child("Arm_" + s, "Chest", chest)
		var from: Vector3 = (_g["Arm_" + s] as Transform3D).origin
		var goal: Vector3 = dir(of("hr" if s == "R" else "hl"))
		if s == "L" and float(of("two")) > 0.0:
			goal = goal.lerp((_g["Hand_R"] as Transform3D).origin - blade * 0.40, float(of("two")))
		var l: Array = _limb(from, goal, 0.68, 0.66, _elbow(goal - from, chest, 1.0 if s == "R" else -1.0), false)
		if s == "R": # the ground stops the blade
			var low: float = (-float(of("dig")) - ((l[3] as Vector3).y - (l[2] as Basis).y.y * 0.10)) / BLADE_M
			if blade.y < low:
				blade = (blade * Vector3(1, 0, 1)).normalized() * sqrt(maxf(1.0 - low * low, 0.0)) + Vector3.UP * low
			var flat: Vector3 = Vector3.UP if absf(blade.y) < 0.92 else Vector3(0.0, 0.0, 1.0)
			var side: Vector3 = blade.cross(flat).normalized()
			blade_b = Basis(side, blade, side.cross(blade)) * Basis(Vector3.UP, deg_to_rad(float(of("edge"))))
		_g["Arm_" + s] = Transform3D(l[0], from)
		_g["Elbow_" + s] = Transform3D(l[2], l[1])
		var hand: Basis = l[2]
		if s == "R" or float(of("two")) > 0.5: # the fist closes across the grip
			var arm: Vector3 = -(l[2] as Basis).y
			var over: Vector3 = blade - arm * blade.dot(arm)
			if over.length_squared() > 0.02:
				over = over.normalized()
				hand = Basis(over.cross(-arm).normalized() * -1.0, -arm, -over).orthonormalized()
				if hand.determinant() < 0.0:
					hand.x = -hand.x
		_g["Hand_" + s] = Transform3D(hand, l[3])
	sword.transform = Transform3D(blade_b, (_g["Hand_R"] as Transform3D).origin + ((_g["Hand_R"] as Transform3D).basis.y * -0.10))
	for i in range(2):
		var s: String = ["R", "L"][i]
		_child("Hip_" + s, "Hips", hips)
		var from: Vector3 = (_g["Hip_" + s] as Transform3D).origin
		var sole: Transform3D = soles[i]
		var ankle: Vector3 = sole.origin + sole.basis.y * 0.10
		var l: Array = _limb(from, ankle, 0.72, 0.74, -hips.z + Vector3((0.25 if s == "R" else -0.25), 0.0, 0.0), true)
		torn[i] = (l[3] as Vector3).distance_to(ankle)
		_g["Hip_" + s] = Transform3D(l[0], from)
		_g["Knee_" + s] = Transform3D(l[2], l[1])
		_g["Foot_" + s] = Transform3D(sole.basis.orthonormalized(), l[3])
	_let_swing(delta)
	for b in BONES:
		var up: Transform3D = _g[b[1]] if b[1] != "" else Transform3D.IDENTITY
		var local: Transform3D = up.affine_inverse() * (_g[b[0]] as Transform3D)
		skel.set_bone_pose_position(_id[b[0]], local.origin)
		skel.set_bone_pose_rotation(_id[b[0]], local.basis.orthonormalized().get_rotation_quaternion())
	skel.set_bone_pose_scale(_id["Head"], Vector3.ONE * (0.001 if broken else 1.0))

# Everything that hangs: each piece is a pendulum in the world, pulled down, dragged behind by the way its root moves.
func _let_swing(delta: float) -> void:
	var place: Basis = global_transform.basis.orthonormalized() if is_inside_tree() else Basis.IDENTITY
	var here: Vector3 = global_position if is_inside_tree() else Vector3.ZERO
	for name_: String in SWING:
		var parent: String = ""
		for b in BONES:
			if b[0] == name_:
				parent = b[1]
		var spec: Array = SWING[name_]
		_child(name_, parent, (_g[parent] as Transform3D).basis)
		var root: Vector3 = here + place * (_g[name_] as Transform3D).origin
		var state: Array = _swing[name_]
		if state.size() < 3:
			state.append(root)
		var rest_way: Vector3 = place * (_g[parent] as Transform3D).basis * Vector3.DOWN
		var want: Vector3 = Vector3.DOWN.slerp(rest_way.normalized(), 0.35) if rest_way.angle_to(Vector3.DOWN) < 3.0 else Vector3.DOWN
		if name_.begins_with("Cape"):
			want = (want + place * Vector3(0.0, 0.0, 0.10)).normalized()
		if delta > 0.0:
			var steps: int = clampi(ceili(delta / 0.0085), 1, 6)
			var moved: Vector3 = ((root - (state[2] as Vector3)) / delta).limit_length(26.0)
			for _i in range(steps):
				var dt: float = delta / float(steps)
				var way: Vector3 = state[0]
				var pull: Vector3 = (want - way) * float(spec[1]) - moved * (1.5 if name_ != "Clapper" else 2.4) / maxf(float(spec[0]), 0.2)
				var v: Vector3 = (state[1] as Vector3) + pull * dt
				v -= v * minf(1.0, float(spec[2]) * dt)
				way += v * dt
				var most: float = float(spec[3])
				way = way.normalized()
				var off: float = want.angle_to(way)
				if off > most and off < 3.1:
					way = want.slerp(way, most / off)
					v *= 0.6
				state[0] = way
				state[1] = v - way * v.dot(way)
		state[2] = root
		var local: Vector3 = place.inverse() * (state[0] as Vector3)
		var from: Vector3 = (_g[parent] as Transform3D).basis * Vector3.DOWN
		var by := Quaternion(from.normalized(), local.normalized()) if from.normalized().dot(local.normalized()) > -0.999 else Quaternion.IDENTITY
		_g[name_] = Transform3D(Basis(by) * (_g[parent] as Transform3D).basis, (_g[name_] as Transform3D).origin)

# --- the smear a fast blade leaves: a flat crescent of paint, broad at the blade and gone after a few pictures -----------------------------

const SMEAR_S: float = 0.085        # how old its end is
const SMEAR_FROM: float = 26.0      # metres a second of the point; slower than that nothing is drawn
var _smear: MeshInstance3D = null
var _cuts: Array = []              # [seconds ago, hilt, way of the blade, how strong]

func _smear_node() -> void:
	_smear = MeshInstance3D.new()
	_smear.name = "Smear"
	_smear.mesh = ImmediateMesh.new()
	_smear.top_level = true
	_smear.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_smear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smear.custom_aabb = AABB(Vector3(-100, -5, -100), Vector3(200, 40, 200))
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_smear.material_override = paint
	add_child(_smear)

func smear(delta: float, cutting: bool) -> void:
	var hilt: Vector3 = sword.global_position
	var way: Vector3 = sword.global_basis.y.normalized()
	for c: Array in _cuts:
		c[0] = float(c[0]) + delta
	while not _cuts.is_empty() and float(_cuts[-1][0]) > SMEAR_S:
		_cuts.pop_back()
	var fast: float = 0.0
	if not _cuts.is_empty() and delta > 0.0:
		fast = (hilt + way * BLADE_M).distance_to((_cuts[0][1] as Vector3) + (_cuts[0][2] as Vector3) * BLADE_M) / delta
	_cuts.push_front([0.0, hilt, way, smoothstep(SMEAR_FROM, SMEAR_FROM * 2.0, fast) if cutting and fast < 260.0 else 0.0])
	var mesh: ImmediateMesh = _smear.mesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES) # always one tiny triangle inside him: the graphics chip has met this paint before the first blow
	for _i in range(3):
		mesh.surface_set_color(Color(1, 1, 1, 0))
		mesh.surface_add_vertex(hilt)
	for i in range(_cuts.size() - 1):
		if float(_cuts[i][3]) <= 0.0:
			continue
		for k in range(4): # the blade turned between the two pictures; four pieces make it round
			var a: Array = _cut(i, float(k) * 0.25)
			var b: Array = _cut(i, float(k + 1) * 0.25)
			for band: Array in [[0.0, 0.72, PAINT_DARK], [0.72, 1.0, PAINT_LIGHT]]: # two flat tones, no fade
				var q: Array = [(a[0] as Vector3).lerp(a[1], band[0]), (a[0] as Vector3).lerp(a[1], band[1]), (b[0] as Vector3).lerp(b[1], band[1]), (b[0] as Vector3).lerp(b[1], band[0])]
				for n: int in [0, 1, 2, 0, 2, 3]:
					mesh.surface_set_color(band[2])
					mesh.surface_add_vertex(q[n])
	mesh.surface_end()

const PAINT_DARK := Color(0.10, 0.07, 0.08, 0.72)
const PAINT_LIGHT := Color(1.0, 0.90, 0.78, 0.95)

func _cut(i: int, x: float) -> Array: # [inner end, outer end] of the crescent there
	var a: Array = _cuts[i]
	var b: Array = _cuts[i + 1]
	var way: Vector3 = ((a[2] as Vector3).slerp(b[2], x) if (a[2] as Vector3).angle_to(b[2]) > 0.001 else a[2])
	var hilt: Vector3 = (a[1] as Vector3).lerp(b[1], x)
	var old: float = clampf(lerpf(a[0], b[0], x) / SMEAR_S, 0.0, 1.0)
	var tip: Vector3 = hilt + way * BLADE_M * 0.99
	return [tip.lerp(hilt + way * BLADE_M * 0.42, (1.0 - old) * float(a[3])), tip]

# --- his end ------------------------------------------------------------------------------------------------------------------------------

const SHARDS: int = 26
var broken: bool = false
var _shards: MultiMeshInstance3D = null
var _flying: Array = []            # [Transform3D, speed, spin]

# The bell bursts: pieces of its own wall fly off and stay on the ground.
func shatter() -> void:
	broken = true
	if _shards == null:
		_st = SurfaceTool.new()
		_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var p: Array = [Vector3(-0.09, -0.13, 0.0), Vector3(0.12, -0.08, 0.02), Vector3(0.05, 0.13, 0.0), Vector3(-0.10, 0.07, -0.03)]
		for t: Array in [[0, 2, 1], [0, 3, 2]]:
			for back: bool in [false, true]:
				var tri: Array = [p[t[0]], p[t[2 if back else 1]], p[t[1 if back else 2]]]
				var n: Vector3 = ((tri[2] - tri[0]) as Vector3).cross(tri[1] - tri[0]).normalized()
				for v: Vector3 in tri:
					_vert(v + n * 0.012, n, Slot.BRONZE, [], 0.0, 1.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _st.commit()
		mm.instance_count = SHARDS
		_shards = MultiMeshInstance3D.new()
		_shards.multimesh = mm
		_shards.material_override = material
		_shards.top_level = true
		_shards.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_shards.custom_aabb = AABB(Vector3(-100, -5, -100), Vector3(200, 40, 200))
		add_child(_shards)
	_shards.global_transform = Transform3D.IDENTITY
	_shards.visible = true
	_flying.clear()
	var head: Transform3D = bone_at("Head")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in range(SHARDS):
		var a: float = TAU * float(i) / 9.0
		var out := Vector3(sin(a), rng.randf_range(-0.2, 0.9), cos(a))
		@warning_ignore("integer_division")
		var at := Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5)) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.6, 1.5)), head.origin + out * Vector3(0.24, 0.0, 0.24) + Vector3.UP * (float(i / 9) * 0.22))
		_flying.append([at, out * rng.randf_range(2.0, 5.5) + Vector3.UP * 1.8, Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9))])
	_fall_apart(0.0)

func _fall_apart(delta: float) -> void:
	for i in range(_flying.size()):
		var f: Array = _flying[i]
		var t: Transform3D = f[0]
		if t.origin.y > 0.03:
			f[1] = (f[1] as Vector3) + Vector3.DOWN * 11.0 * delta
			t.origin += (f[1] as Vector3) * delta
			t.basis = Basis((f[2] as Vector3).normalized(), (f[2] as Vector3).length() * delta) * t.basis
			if t.origin.y <= 0.03: # one hop, then it lies flat
				t.origin.y = 0.029 if (f[1] as Vector3).length() < 4.0 else 0.031
				f[1] = (f[1] as Vector3) * Vector3(0.45, -0.28, 0.45)
				f[2] = (f[2] as Vector3) * 0.4
				if t.origin.y < 0.03:
					t.basis = Basis(Vector3.UP, float(i)) * Basis(Vector3.RIGHT, PI * 0.5)
			f[0] = t
		_shards.multimesh.set_instance_transform(i, t)

func whole() -> void:
	broken = false
	if _shards != null:
		_shards.visible = false

func kick(name_: String, by: Vector3) -> void:
	if _swing.has(name_):
		_swing[name_][1] = (_swing[name_][1] as Vector3) + by

# --- places others ask for --------------------------------------------------------------------------------------------------------------

func bone_at(name_: String) -> Transform3D:
	return global_transform * (_g[name_] as Transform3D)

# A point on the blade, 0 = guard .. 1 = tip, in the world.
func blade_at(share: float) -> Vector3:
	return sword.global_transform * Vector3(0.0, lerpf(0.16, BLADE_M, share), 0.0)
