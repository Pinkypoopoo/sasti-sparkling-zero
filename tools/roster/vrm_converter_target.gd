extends "res://vrm_converter.gd"

# The converter for the TARGET tier's own Varkhen (tools/roster/build_target.sh): his head comes finished out of Blender
# (tools/roster/head_varkhen.py), so nothing of the base face is measured, reshaped, painted or drawn on. Everything else is the normal converter,
# which stays untouched (its hash stamps every other fighter).
# Face-detail features of this head (target_face.gdshader): 9 / 10 right / left eyeball, 11 upper lash, 13 the sheet over the face with everything that is drawn.
const FEATURES: Dictionary = {1: 10, 7: 11, 0: 13} # by the draw rank of the material name (vrm_map.gd detail_rank)
const EYE_REACH: float = 0.026
const MOUTH_REACH: float = 0.020
var head_info: Dictionary = {}

func _collect(root: Node3D) -> bool:
	head_info = JSON.parse_string(FileAccess.get_file_as_string(str((roster["head"] as Dictionary)["info"])))
	if not super._collect(root):
		return false
	var neck: int = _skel.find_bone("Neck")
	var cut: float = _skel.get_bone_global_rest(neck).origin.y - 0.02
	var kept: Array = []
	for t in _tris:
		var tri: Vector3i = t["i"]
		if bool(t["detail"]):
			for v in [tri.x, tri.y, tri.z]:
				_vertex_feat[v] = int(FEATURES.get(int(t["rank"]), 13))
				if _pos[v].x < 0.0 and _vertex_feat[v] in [10, 11]:
					_vertex_feat[v] = 9 if _vertex_feat[v] == 10 else 12
		elif int(t["group"]) == 0 and not t.has("roster") and minf(_pos[tri.x].y, minf(_pos[tri.y].y, _pos[tri.z].y)) > cut:
			continue # the base neck: the new head has one
		kept.append(t)
	_tris = kept
	for v in range(_pos.size()):
		if _vertex_group[v] == 3:
			_face_paint_tile = _vertex_btex[v]
			break
	return true

# First person sees his forearms, gauntlets and fists, whole. Everything that hangs on the upper arms or the trunk (pauldrons, plates, blades, coat)
# would stand before the lens: 3 = never drawn there.
func _classify_hands() -> void:
	super._classify_hands()
	var arm := PackedByteArray() # 2 = forearm and hand, 1 = upper arm: only the sleeve itself, not the plates on it
	for b in range(_skel.get_bone_count()):
		var part: int = 0
		var up: int = b
		while up >= 0 and part == 0:
			part = 2 if _skel.get_bone_name(up).begins_with("Elbow_") else (1 if _skel.get_bone_name(up).begins_with("Arm_") else 0)
			up = _skel.get_bone_parent(up)
		arm.append(part)
	for v in range(_pos.size()):
		var share: float = 0.0
		var sleeve: bool = _vertex_group[v] == 0 or _vertex_suit[v] == 1
		for j in range(4):
			var part: int = arm[_bones[v * 4 + j]]
			share += _weights[v * 4 + j] * (1.0 if part == 2 or (part == 1 and sleeve) else 0.0)
		if share < 0.5:
			_vertex_hand[v] = 3.0
		elif _vertex_hand[v] > 1.5:
			_vertex_hand[v] = 0.0

func _shape_face() -> void:
	pass

func _paint_face_skin() -> void:
	pass

func _draw_eyes() -> void:
	pass

func _face_normals(_blend: float) -> void:
	super._face_normals(0.0) # only measures the face; the normals are Blender's

# How far a point of the eyeball or the lash lies up the opening: 0 on the lower lid, 1 on the upper one (the ball), metres above the lower lid (the lash).
func _bake_expression_centres() -> void:
	_vertex_dy.resize(_pos.size())
	_vertex_dy.fill(0.0)
	var jaw: int = _skel.find_bone("FaceJaw_0")
	for v in range(_pos.size()):
		if _vertex_feat[v] == 13: # how much of the jaw's way this point of the sheet goes
			for j in range(4):
				if _bones[v * 4 + j] == jaw:
					_vertex_dy[v] += _weights[v * 4 + j]
		if _vertex_feat[v] < 9 or _vertex_feat[v] > 12:
			continue
		var x: float = absf(_pos[v].x)
		var lids: Array = head_info["lids"]
		var a: Array = lids[0]
		var b: Array = lids[-1]
		for i in range(lids.size() - 1):
			if x >= float(lids[i][0]) and x <= float(lids[i + 1][0]):
				a = lids[i]
				b = lids[i + 1]
				break
		var k: float = clampf((x - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-6), 0.0, 1.0)
		var low: float = lerpf(float(a[1]), float(b[1]), k)
		var high: float = lerpf(float(a[2]), float(b[2]), k)
		_vertex_dy[v] = (_pos[v].y - low) / maxf(high - low, 0.0015) if _vertex_feat[v] < 11 else maxf(minf(_pos[v].y, high) - low, 0.0)

func _bake_strive_masks() -> void:
	var drawn: PackedVector3Array = _nor.duplicate()
	super._bake_strive_masks()
	var eye := Vector3(float(head_info["eye"][0]), float(head_info["eye"][1]), float(head_info["eye"][2]))
	var mouth := Vector3(0.0, float(head_info["mouth"][1]), float(head_info["mouth"][2]))
	for v in range(_pos.size()):
		if _vertex_group[v] == 3:
			var p := Vector3(absf(_pos[v].x), _pos[v].y, _pos[v].z)
			var jaw: float = smoothstep(-0.045, -0.075, _pos[v].y - eye.y) # the line of the jaw is the thickest of the face
			_vertex_width[v] = lerpf(0.85, 0.89, jaw) * smoothstep(EYE_REACH * 0.8, EYE_REACH * 1.25, p.distance_to(eye)) * smoothstep(MOUTH_REACH * 0.8, MOUTH_REACH * 1.4, p.distance_to(mouth))
		elif _vertex_group[v] == 1:
			_nor[v] = drawn[v].lerp(_nor[v], 0.35).normalized() # every clump keeps its lit and its dark plane
			_vertex_width[v] = 0.85 # below the light inner edge's limit: no pale wire round the hair

# One skin per node: the second surface numbers its bones by its own list, so they are renumbered to the shared one.
func _merge_skin(existing: Skin, unit: Dictionary) -> Skin:
	var merged: Skin = super._merge_skin(existing, unit)
	var at: Dictionary = {}
	for i in range(merged.get_bind_count()):
		at[merged.get_bind_name(i)] = i
	var own: Skin = unit["skin"]
	var ids: PackedInt32Array = (unit["arrays"] as Array)[Mesh.ARRAY_BONES]
	for i in range(ids.size()):
		ids[i] = int(at[own.get_bind_name(ids[i])])
	(unit["arrays"] as Array)[Mesh.ARRAY_BONES] = ids
	return merged

func _eye_uniforms() -> Dictionary:
	var h: Dictionary = roster["head"]
	var top := PackedFloat32Array()
	var low := PackedFloat32Array()
	var cm: Array = head_info["lid_cm"]
	for i in range(8):
		top.append(float(cm[i][2]))
		low.append(float(cm[i][1]))
	return {"own_head": true, "lid_top": top, "lid_low": low, "lid_x": Vector2(float(cm[0][0]), float(cm[7][0])), "skin": Color(str((roster["palette"] as Dictionary)["skin"])), "iris_col": Color(str(h["iris"])), "iris_dark": Color(str(h["iris_dark"])), "ball_white": Color(str(h["white"])), "lid": Color(str(h["lid"])),
		"ink": Color(str((roster["palette"] as Dictionary)["skin_ink"])), "eye_glow": float(h.get("glow", 0.5))}
