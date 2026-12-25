extends RefCounted

# What a body can do: how far each joint of a fighter may turn, and where his own body is, so no hand goes into it.
# Everything is measured in the skeleton's own space from bone positions, so it holds for every rig that uses our bone names.
# Used by tools/anim_audit.gd (finding wrong frames) and the gate; the numbers are drawn-animation limits, a little past a real body.

# joint -> degrees
const MAX: Dictionary = {
	"elbow": 150.0,      # bend; 0 = a straight arm
	"shoulder back": 62.0, # upper arm behind the line of the shoulders
	"shoulder across": 50.0, # upper arm past the middle, in front of the chest
	"shoulder twist": 100.0,
	"wrist": 62.0,
	"wrist twist": 60.0,
	"knee": 150.0,
	"knee side": 82.0,   # the knee points away from where the pelvis looks
	"thigh back": 58.0,
	"thigh up": 128.0,
	"neck": 62.0,        # head against chest, lean
	"head turn": 88.0,   # head against chest, round the spine
	"waist turn": 78.0,  # chest against pelvis, round the spine
	"waist lean": 72.0,
}
const HAND: float = 0.045   # half a fist
const FOREARM: float = 0.04

var ankle: float = 0.08
var _b: Dictionary = {}
var _rest: Dictionary = {}
var _front := Vector3.BACK
var _side := Vector3.LEFT   # towards Arm_L
var _torso: Array = []      # [bone, along up from the bone (m) low, high, half width, front, back]
var _head: Array = []       # [centre in the head bone's space, radius]

func setup(skel: Skeleton3D) -> void:
	for n in ["Hips", "Spine", "Chest", "Neck", "Head", "Arm_L", "Arm_R", "Elbow_L", "Elbow_R", "Hand_L", "Hand_R", "Hip_L", "Hip_R", "Knee_L", "Knee_R", "Foot_L", "Foot_R"]:
		_b[n] = skel.find_bone(n)
		_rest[n] = skel.get_bone_global_rest(_b[n])
	_side = ((_rest["Arm_L"] as Transform3D).origin - (_rest["Arm_R"] as Transform3D).origin)
	_side.y = 0.0
	_side = _side.normalized()
	_front = Vector3.UP.cross(_side).normalized()
	ankle = (_rest["Foot_L"] as Transform3D).origin.y
	_measure(skel)

func sizes() -> String:
	var out := PackedStringArray()
	for t in _torso:
		out.append("%s %.2f..%.2f w%.2f f%.2f b%.2f" % t)
	for n in ["Arm_L", "Elbow_L", "Hand_L", "Hip_L", "Knee_L", "Foot_L", "Head"]:
		out.append("%s %s" % [n, str((_rest[n] as Transform3D).origin.snappedf(0.001))])
	return "\n  ".join(out)

# Half width and depth of the trunk, from the skin that hangs on it.
func _measure(skel: Skeleton3D) -> void:
	var names: Array = ["Hips", "Spine", "Chest"]
	var top: Array = [(_rest["Spine"] as Transform3D).origin.y, (_rest["Chest"] as Transform3D).origin.y, (_rest["Neck"] as Transform3D).origin.y]
	var found: Dictionary = {}
	for n in names:
		found[n] = [[], [], []]
	for node in skel.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		var binds: PackedInt32Array = PackedInt32Array()
		for i in range(mi.skin.get_bind_count()):
			var b: int = mi.skin.get_bind_bone(i)
			binds.append(b if b >= 0 else skel.find_bone(mi.skin.get_bind_name(i)))
		for s in range(mi.mesh.get_surface_count()):
			var a: Array = mi.mesh.surface_get_arrays(s)
			var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per: int = int(float(bones.size()) / float(maxi(1, pts.size())))
			for v in range(0, pts.size(), 3):
				var best: int = 0
				for k in range(per):
					if w[v * per + k] > w[v * per + best]:
						best = k
				if w[v * per + best] < 0.6:
					continue
				for n in names:
					if binds[bones[v * per + best]] == _b[n]:
						var p: Vector3 = pts[v]
						(found[n][0] as Array).append(absf(p.dot(_side)))
						(found[n][1] as Array).append(p.dot(_front))
						(found[n][2] as Array).append(-p.dot(_front))
	for i in range(3):
		var n: String = names[i]
		var from: float = (_rest[n] as Transform3D).origin.y
		var m: Array = []
		for k in range(3):
			var list: Array = found[n][k]
			list.sort()
			m.append(float(list[int(list.size() * 0.8)]) if not list.is_empty() else 0.1)
		_torso.append([n, 0.0, float(top[i]) - from, minf(m[0], 0.2), clampf(m[1], 0.07, 0.17), clampf(m[2], 0.06, 0.16)])
	_head = [Vector3(0.0, 0.08, 0.0) + _front * 0.02, 0.1]

func joints(skel: Skeleton3D) -> Dictionary:
	var out: Dictionary = {}
	for n in _b:
		out[n] = skel.get_bone_global_pose(_b[n]).origin
	return out

# The turn of a bone since rest, in skeleton space.
func _turn(skel: Skeleton3D, n: String) -> Basis:
	return skel.get_bone_global_pose(_b[n]).basis.orthonormalized() * (_rest[n] as Transform3D).basis.orthonormalized().inverse()

static func twist_deg(q: Quaternion, axis: Vector3) -> float:
	var d: float = Vector3(q.x, q.y, q.z).dot(axis)
	return rad_to_deg(wrapf(2.0 * atan2(d, q.w), -PI, PI))

# Every measured angle of the pose as it stands: {name + side: degrees}
func angles(skel: Skeleton3D) -> Dictionary:
	var at: Dictionary = joints(skel)
	var hips: Basis = _turn(skel, "Hips")
	var chest: Basis = _turn(skel, "Chest")
	var head: Basis = _turn(skel, "Head")
	var out: Dictionary = {}
	var waist: Quaternion = (hips.inverse() * chest).get_rotation_quaternion()
	out["waist turn"] = absf(twist_deg(waist, Vector3.UP))
	out["waist lean"] = rad_to_deg((waist * Vector3.UP).angle_to(Vector3.UP))
	var nod: Quaternion = (chest.inverse() * head).get_rotation_quaternion()
	out["head turn"] = absf(twist_deg(nod, Vector3.UP))
	out["neck"] = rad_to_deg((nod * Vector3.UP).angle_to(Vector3.UP))
	for s in ["L", "R"]:
		var away: Vector3 = _side if s == "L" else -_side
		var upper: Vector3 = (at["Elbow_" + s] - at["Arm_" + s]).normalized()
		var fore: Vector3 = (at["Hand_" + s] - at["Elbow_" + s]).normalized()
		out["elbow " + s] = rad_to_deg(upper.angle_to(fore))
		var u: Vector3 = chest.inverse() * upper
		out["shoulder back " + s] = rad_to_deg(asin(clampf(-u.dot(_front), -1.0, 1.0)))
		out["shoulder across " + s] = rad_to_deg(asin(clampf(-u.dot(away), -1.0, 1.0)))
		var arm_turn: Quaternion = (chest.inverse() * _turn(skel, "Arm_" + s)).get_rotation_quaternion()
		out["shoulder twist " + s] = absf(twist_deg(arm_turn, away))
		var hand_turn: Quaternion = (_turn(skel, "Elbow_" + s).inverse() * _turn(skel, "Hand_" + s)).get_rotation_quaternion()
		out["wrist twist " + s] = absf(twist_deg(hand_turn, away))
		out["wrist " + s] = rad_to_deg((hand_turn * away).angle_to(away))
		var thigh: Vector3 = (at["Knee_" + s] - at["Hip_" + s]).normalized()
		var shin: Vector3 = (at["Foot_" + s] - at["Knee_" + s]).normalized()
		var bend: float = rad_to_deg(thigh.angle_to(shin))
		out["knee " + s] = bend
		var t: Vector3 = hips.inverse() * thigh
		out["thigh back " + s] = rad_to_deg(atan2(-t.dot(_front), -t.y)) if t.y < 0.0 else 0.0
		out["thigh up " + s] = rad_to_deg(t.angle_to(Vector3.DOWN)) if t.dot(_front) > 0.0 else 0.0
		if bend > 25.0: # which way the knee looks
			var look: Vector3 = hips.inverse() * (thigh - shin)
			look = Quaternion(Vector3.DOWN, t).inverse() * (look - t * look.dot(t)) # as if the thigh hung down
			out["knee side " + s] = rad_to_deg(absf(Vector2(look.dot(_front), look.dot(_side)).angle()))
	return out

# How deep a ball lies in the trunk or the head (metres; negative = free).
func depth(skel: Skeleton3D, p: Vector3, radius: float) -> Array:
	var most: float = -1.0
	var where: String = ""
	for t in _torso:
		var x: Transform3D = skel.get_bone_global_pose(_b[t[0]])
		var turn: Basis = _turn(skel, t[0])
		var q: Vector3 = turn.inverse() * (p - x.origin)
		if q.y < float(t[1]) - radius or q.y > float(t[2]) + radius:
			continue
		var a: float = float(t[3])
		var f: float = q.dot(_front) + (_rest[t[0]] as Transform3D).origin.dot(_front)
		var c: float = float(t[4]) if f > 0.0 else float(t[5])
		var sideways: float = q.dot(_side)
		var r: float = Vector2(sideways / a, f / c).length()
		var free: float = (r - 1.0) * Vector2(sideways, f).length() / maxf(r, 0.001) # metres to the skin on this line
		var d: float = radius - free
		if d > most:
			most = d
			where = t[0]
	var h: Transform3D = skel.get_bone_global_pose(_b["Head"])
	var centre: Vector3 = h.origin + _turn(skel, "Head") * (_head[0] as Vector3)
	var dh: float = radius + float(_head[1]) - p.distance_to(centre)
	if dh > most:
		most = dh
		where = "Head"
	return [most, where]

# The way out for one arm that lies in the body: [shift of the hand, shift of the elbow], zero = free. Trunk: sideways out of it; head: away from its middle.
func push_out(skel: Skeleton3D, s: String) -> Array:
	var hand: Vector3 = skel.get_bone_global_pose(_b["Hand_" + s]).origin
	var elbow: Vector3 = skel.get_bone_global_pose(_b["Elbow_" + s]).origin
	var out: Array = [Vector3.ZERO, Vector3.ZERO]
	for probe in [[fist(skel, s), HAND, 0], [hand, FOREARM, 0], [hand.lerp(elbow, 0.5), FOREARM, 0], [hand.lerp(elbow, 0.5), FOREARM, 1], [elbow, FOREARM, 1]]:
		var d: Array = depth(skel, probe[0], probe[1])
		if float(d[0]) <= 0.004:
			continue
		var x: Transform3D = skel.get_bone_global_pose(_b[d[1]])
		var way: Vector3 = (probe[0] as Vector3) - x.origin
		if d[1] == "Head":
			way -= _turn(skel, "Head") * (_head[0] as Vector3)
		else:
			var up: Vector3 = _turn(skel, d[1]) * Vector3.UP
			way -= up * way.dot(up)
			if way.length() < 0.03:
				way = _turn(skel, d[1]) * _front
		var step: Vector3 = way.normalized() * (float(d[0]) + 0.004)
		if step.length() > (out[int(probe[2])] as Vector3).length():
			out[int(probe[2])] = step
	return out

# The middle of the fist, the wrist and the middle of the forearm.
func fist(skel: Skeleton3D, s: String) -> Vector3:
	var hand: Transform3D = skel.get_bone_global_pose(_b["Hand_" + s])
	var away: Vector3 = _side if s == "L" else -_side
	return hand.origin + _turn(skel, "Hand_" + s) * away * 0.06

# Findings: [{what, by (past the limit), is}]
func check(skel: Skeleton3D) -> Array:
	var out: Array = []
	var a: Dictionary = angles(skel)
	for key in a:
		var limit: float = MAX[key.trim_suffix(" L").trim_suffix(" R")]
		if float(a[key]) > limit:
			out.append({"what": key, "by": float(a[key]) - limit, "is": a[key]})
	for s in ["L", "R"]:
		var hand: Vector3 = skel.get_bone_global_pose(_b["Hand_" + s]).origin
		var elbow: Vector3 = skel.get_bone_global_pose(_b["Elbow_" + s]).origin
		for probe in [["fist", fist(skel, s), HAND], ["wrist", hand, FOREARM], ["forearm", hand.lerp(elbow, 0.5), FOREARM], ["elbow", elbow, FOREARM]]:
			var d: Array = depth(skel, probe[1], probe[2])
			if float(d[0]) > 0.01:
				out.append({"what": "%s %s in %s" % [probe[0], s, d[1]], "by": float(d[0]) * 100.0, "is": float(d[0]) * 100.0})
	return out
