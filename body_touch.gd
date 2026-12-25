extends RefCounted

# Where the body of a fighter really is: a few round limbs along the bones. How far a fist is from it, and the spot of it a fist should land on.
# Every model shares the rig's bone names, so this fits all of them.
const LIMBS: Array = [ # bone, bone, radius in shares of the shoulder height
	["Hips", "Spine", 0.105], ["Spine", "Chest", 0.105], ["Chest", "Neck", 0.115], ["Neck", "Head", 0.06], ["Head", "", 0.085]]
const KNUCKLES_M: float = 0.10    # from the wrist to the front of the fist
const HEAD_UP_M: float = 0.09     # the middle of the skull over its bone

# [from, to, radius] in the world.
static func limbs(skel: Skeleton3D) -> Array:
	var out: Array = []
	var place: Transform3D = skel.global_transform
	var high: float = 1.36
	var neck: int = skel.find_bone("Neck")
	if neck >= 0:
		high = maxf(0.4, (place * skel.get_bone_global_rest(neck).origin).distance_to(place.origin))
	for l in LIMBS:
		var a: int = skel.find_bone(l[0])
		if a < 0:
			continue
		var pose: Transform3D = place * skel.get_bone_global_pose(a)
		var from: Vector3 = pose.origin
		var to: Vector3
		if str(l[1]) == "":
			from += pose.basis.y.normalized() * HEAD_UP_M * 0.6
			to = pose.origin + pose.basis.y.normalized() * HEAD_UP_M * 1.4
		else:
			var b: int = skel.find_bone(l[1])
			if b < 0:
				continue
			to = place * skel.get_bone_global_pose(b).origin
		out.append([from, to, float(l[2]) * high])
	return out

# {gap: metres from the skin (negative = in it), at: the spot of the skin nearest to `point`}
static func nearest(skel: Skeleton3D, point: Vector3) -> Dictionary:
	var best: Dictionary = {"gap": INF, "at": point}
	for l in limbs(skel):
		var on: Vector3 = Geometry3D.get_closest_point_to_segment(point, l[0], l[1])
		var gap: float = point.distance_to(on) - float(l[2])
		if gap < float(best["gap"]):
			var out: Vector3 = (point - on).normalized() if point.distance_to(on) > 0.001 else Vector3.UP
			best = {"gap": gap, "at": on + out * float(l[2])}
	return best

# The front of a fist in the world.
static func fist(skel: Skeleton3D, side: String) -> Vector3:
	var hand: Vector3 = skel.get_bone_global_pose(skel.find_bone("Hand_" + side)).origin
	var elbow: Vector3 = skel.get_bone_global_pose(skel.find_bone("Elbow_" + side)).origin
	return skel.global_transform * (hand + (hand - elbow).normalized() * KNUCKLES_M)

static func toes(skel: Skeleton3D, side: String) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Foot_" + side)).origin

# The point of a limb that strikes: a fist, an elbow, a foot.
static func tip(skel: Skeleton3D, limb: String) -> Vector3:
	if limb.begins_with("Hand"):
		return fist(skel, limb[5])
	if limb.begins_with("Elbow"):
		var elbow: Vector3 = skel.get_bone_global_pose(skel.find_bone(limb)).origin
		var root: Vector3 = skel.get_bone_global_pose(skel.find_bone("Arm_" + limb[6])).origin
		return skel.global_transform * (elbow + (elbow - root).normalized() * 0.05)
	return toes(skel, limb[5])

# The nearest fist, elbow or foot: {gap, at, limb}
static func blow(from: Skeleton3D, to: Skeleton3D) -> Dictionary:
	var best: Dictionary = {"gap": INF}
	for limb in ["Hand_L", "Hand_R", "Elbow_L", "Elbow_R", "Foot_L", "Foot_R"]:
		if from.find_bone(limb) < 0:
			continue
		var n: Dictionary = nearest(to, tip(from, limb))
		if float(n["gap"]) < float(best["gap"]):
			best = n
			best["limb"] = limb
	return best
