extends SceneTree

# Block H step 1: measures a base VRM so tools/roster/*.py can build parts that fit it in Blender.
#   godot --headless --path . -s res://tools/roster/dump_rig.gd -- <base_vrm_name> <out.json>
# Writes, in the VRM's own rest space (metres, Y up, the model faces +Z, its Left side on +X):
#   bones      name -> [x, y, z] global rest position (importer names: Hips, LeftUpperArm, ...)
#   radius     limb bone -> mean distance of its skin from the bone segment
#   torso      per 5 cm level: half width and front/back depth of the trunk (arms left out)
#   head       box of the head skin
#   feet       box of each foot's skin
#   face       front-most face skin points on a grid (for decals such as a scar)

const LIMBS: Dictionary = {
	"LeftUpperArm": "LeftLowerArm", "LeftLowerArm": "LeftHand", "RightUpperArm": "RightLowerArm", "RightLowerArm": "RightHand",
	"LeftUpperLeg": "LeftLowerLeg", "LeftLowerLeg": "LeftFoot", "RightUpperLeg": "RightLowerLeg", "RightLowerLeg": "RightFoot",
	"Neck": "Head",
}

func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		print("ROSTER_RIG_FAIL usage: -- <base_vrm_name> <out.json>")
		quit(1)
		return
	var packed: PackedScene = load("res://models/vrm/%s.vrm" % args[0]) as PackedScene
	if packed == null:
		print("ROSTER_RIG_FAIL cannot load models/vrm/%s.vrm" % args[0])
		quit(1)
		return
	var vrm: Node = packed.instantiate()
	var skel: Skeleton3D = vrm.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var bones: Dictionary = {}
	for b in range(skel.get_bone_count()):
		var o: Vector3 = skel.get_bone_global_rest(b).origin
		bones[skel.get_bone_name(b)] = [snappedf(o.x, 0.0001), snappedf(o.y, 0.0001), snappedf(o.z, 0.0001)]
	# Skin vertices with their strongest bone.
	var pts: Array = [] # [Vector3, bone name, material name, normal]
	for node in vrm.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			var mname: String = mat.resource_name if mat != null else ""
			if not mname.contains("SKIN"):
				continue
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var bw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per: int = int(float(bi.size()) / float(maxi(verts.size(), 1))) # 4 or 8 influences per vertex
			for v in range(verts.size()):
				var best: int = 0
				for k in range(1, per):
					if bw[v * per + k] > bw[v * per + best]:
						best = k
				var bname: String = mi.skin.get_bind_name(bi[v * per + best])
				pts.append([verts[v], bname, mname, norms[v]])
	var radius: Dictionary = {}
	for limb in LIMBS:
		var a: Vector3 = skel.get_bone_global_rest(skel.find_bone(limb)).origin
		var c: Vector3 = skel.get_bone_global_rest(skel.find_bone(LIMBS[limb])).origin
		var total: float = 0.0
		var n: int = 0
		for p in pts:
			if p[1] == limb:
				total += (p[0] as Vector3).distance_to(Geometry3D.get_closest_point_to_segment(p[0], a, c))
				n += 1
		radius[limb] = snappedf(total / maxf(n, 1.0), 0.0001)
	var torso: Array = []
	var y: float = 0.85
	while y <= 1.5:
		var w: float = 0.0
		var front: float = -1.0
		var back: float = 1.0
		for p in pts:
			var q: Vector3 = p[0]
			if absf(q.y - y) < 0.025 and not (p[1] as String).contains("Arm") and not (p[1] as String).contains("Hand") and not (p[1] as String).contains("Shoulder") and (p[2] as String).contains("Body"):
				w = maxf(w, absf(q.x))
				front = maxf(front, q.z)
				back = minf(back, q.z)
		if w > 0.0:
			torso.append([snappedf(y, 0.01), snappedf(w, 0.001), snappedf(front, 0.001), snappedf(back, 0.001)])
		y += 0.05
	var head := AABB()
	var first: bool = true
	var feet: Dictionary = {"LeftFoot": AABB(), "RightFoot": AABB()}
	var feet_first: Dictionary = {"LeftFoot": true, "RightFoot": true}
	var face: Array = []
	for p in pts:
		var q: Vector3 = p[0]
		if p[1] == "Head":
			head = AABB(q, Vector3.ZERO) if first else head.expand(q)
			first = false
		for side in ["Left", "Right"]:
			var f: String = side + "Foot"
			if p[1] == f or p[1] == side + "Toes":
				feet[f] = AABB(q, Vector3.ZERO) if feet_first[f] else (feet[f] as AABB).expand(q)
				feet_first[f] = false
		if (p[2] as String).contains("Face_00_SKIN") and (p[3] as Vector3).z > 0.3:
			face.append([snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf((p[3] as Vector3).x, 0.001), snappedf((p[3] as Vector3).y, 0.001), snappedf((p[3] as Vector3).z, 0.001)])
	var out: Dictionary = {
		"base": args[0], "bones": bones, "radius": radius, "torso": torso,
		"head": [head.position.x, head.position.y, head.position.z, head.size.x, head.size.y, head.size.z],
		"feet": {}, "face": face,
	}
	for f in feet:
		var box: AABB = feet[f]
		out["feet"][f] = [box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z]
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string(JSON.stringify(out, "\t"))
	file.close()
	vrm.free()
	print("ROSTER_RIG_OK %s bones=%d face_points=%d torso_levels=%d" % [args[1], bones.size(), face.size(), torso.size()])
	quit(0)
