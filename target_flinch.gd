extends SkeletonModifier3D

# TARGET tier: how the one who is hit by a ki blast gives way, laid over whatever he is doing (target_ki.gd). Three strengths: the head snaps back, he
# staggers, he is thrown and slides bent backward. Only the picture: his state, his speed and his timing belong to the fight.

const LIFE: Array[float] = [0.42, 0.85, 1.25, 0.46, 0.60, 0.72, 0.66, 1.05, 0.80]
const OPEN: int = 7 # parried
const RISE: int = 8 # getting up over a crouch
# 3 .. 6 = struck by a fist (gesture_combat.gd): the head, the chin from below, the side, the crown from above
const BY_CLIP: Dictionary = {"launch": 4, "uppercut_launch": 4, "slash_up": 4, "hook_heavy": 5, "cleave_arc": 5, "slash_down": 5, "light_3": 6, "air_slam": 6}
# degrees round the upright: a hook turns him, a jab turns the head
const TWIST: Array[Dictionary] = [{}, {}, {}, {"Head": 26.0, "Chest": 10.0}, {}, {"Hips": 18.0, "Spine": 16.0, "Chest": 22.0, "Head": 30.0}, {}, {"Hips": -10.0, "Spine": -14.0, "Chest": -26.0, "Head": 14.0}, {}]
# bone -> degrees it tips along the blow (+ = away from it), per strength
const BEND: Array[Dictionary] = [
	{"Chest": 9.0, "Neck": 16.0, "Head": 34.0},
	{"Hips": 8.0, "Spine": 16.0, "Chest": 18.0, "Neck": 8.0, "Head": 22.0, "Arm_L": -34.0, "Arm_R": -46.0, "Hip_L": -14.0, "Knee_R": 22.0},
	{"Hips": 20.0, "Spine": 20.0, "Chest": 16.0, "Neck": -12.0, "Head": -18.0, "Arm_L": -78.0, "Arm_R": -66.0, "Hip_L": -52.0, "Hip_R": -30.0, "Knee_L": 46.0, "Knee_R": 34.0},
	{"Spine": 6.0, "Chest": 10.0, "Neck": 18.0, "Head": 30.0, "Arm_L": -16.0, "Arm_R": -22.0},
	{"Hips": 10.0, "Spine": 14.0, "Chest": 20.0, "Neck": 20.0, "Head": 34.0, "Arm_L": 34.0, "Arm_R": 40.0, "Hip_L": -20.0, "Knee_L": 26.0},
	{"Hips": 10.0, "Spine": 12.0, "Chest": 14.0, "Neck": 6.0, "Head": 14.0, "Arm_L": -44.0, "Arm_R": -30.0, "Hip_R": -18.0, "Knee_R": 28.0},
	{"Hips": -26.0, "Spine": -20.0, "Chest": -24.0, "Neck": -20.0, "Head": -26.0, "Arm_L": 40.0, "Arm_R": 46.0, "Hip_L": 12.0, "Hip_R": 16.0, "Knee_L": 30.0, "Knee_R": 34.0},
	{"Hips": 10.0, "Spine": 16.0, "Chest": 20.0, "Neck": 6.0, "Head": 12.0, "Hip_L": -22.0, "Knee_L": 30.0, "Knee_R": 20.0},
	{"Spine": -26.0, "Chest": -26.0, "Neck": 10.0, "Head": 26.0, "Arm_L": 30.0, "Arm_R": 22.0, "Hip_L": 78.0, "Hip_R": 60.0, "Knee_L": -112.0, "Knee_R": -104.0},
]
# Parried: where upper arm and forearm point then: [out to his own side, up, along the blow], and how much of it
const FLUNG: Dictionary = {"Arm_R": [Vector3(0.86, 0.46, 0.30), 1.0], "Elbow_R": [Vector3(0.62, 0.80, 0.36), 1.0], "Arm_L": [Vector3(0.80, -0.50, 0.25), 0.7]}
const ORDER: Array[String] = ["Hips", "Spine", "Chest", "Neck", "Head", "Arm_L", "Arm_R", "Hip_L", "Hip_R", "Knee_L", "Knee_R"]
var kind: int = 0
var t: float = 99.0
var way := Vector3.FORWARD
var turn: float = 1.0 # which way round a hook or a jab turns him

func start(p_kind: int, p_way: Vector3) -> void:
	kind = clampi(p_kind, 0, RISE)
	way = Vector3(p_way.x, 0.0, p_way.z).normalized()
	t = 0.0

func strength() -> float:
	var x: float = t / LIFE[kind]
	if x >= 1.0:
		return 0.0
	if kind == RISE:
		return smoothstep(0.0, 0.30, x) * (1.0 - smoothstep(0.62, 1.0, x))
	var hit: float = 1.0 - pow(1.0 - minf(t / 0.05, 1.0), 2.0) # there within three frames
	var hold: float = [0.18, 0.30, 0.48, 0.22, 0.34, 0.36, 0.40, 0.55, 0.45][kind]
	var back: float = 1.0 - smoothstep(hold, 1.0, x)
	return hit * back * (1.0 + 0.08 * sin(t * 38.0) * (1.0 - x))

func _process_modification_with_delta(delta: float) -> void:
	if t >= LIFE[kind]:
		return
	t += delta
	var skel: Skeleton3D = get_skeleton()
	var k: float = strength()
	if skel == null or k <= 0.0 or way.length_squared() < 0.5:
		return
	var axis: Vector3 = (skel.global_basis.orthonormalized().inverse() * Vector3.UP.cross(way)).normalized()
	for bone in ORDER:
		if not BEND[kind].has(bone):
			continue
		var b: int = skel.find_bone(bone)
		if b < 0:
			continue
		var g: Transform3D = skel.get_bone_global_pose(b)
		g.basis = Basis(axis, deg_to_rad(float(BEND[kind][bone])) * k) * g.basis
		if (TWIST[kind] as Dictionary).has(bone):
			g.basis = Basis(Vector3.UP, deg_to_rad(float(TWIST[kind][bone])) * k * turn) * g.basis
		skel.set_bone_global_pose(b, g)
	if kind == OPEN:
		_fling(skel, minf(k, 1.0))

func _fling(skel: Skeleton3D, k: float) -> void:
	var blow: Vector3 = (skel.global_basis.orthonormalized().inverse() * way).normalized()
	var right: int = skel.find_bone("Arm_R")
	var left: int = skel.find_bone("Arm_L")
	if right < 0 or left < 0:
		return
	var across: Vector3 = skel.get_bone_global_pose(right).origin - skel.get_bone_global_pose(left).origin
	across = (across - Vector3.UP * across.y).normalized()
	for bone: String in FLUNG:
		var b: int = skel.find_bone(bone)
		var tip: int = skel.find_bone(bone.replace("Elbow", "Hand").replace("Arm", "Elbow"))
		if b < 0 or tip < 0:
			continue
		var g: Transform3D = skel.get_bone_global_pose(b)
		var now: Vector3 = (skel.get_bone_global_pose(tip).origin - g.origin).normalized()
		var to: Vector3 = FLUNG[bone][0]
		var goal: Vector3 = (across * to.x * (1.0 if bone.ends_with("R") else -1.0) + Vector3.UP * to.y + blow * to.z).normalized()
		g.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(now, goal), k * float(FLUNG[bone][1]))) * g.basis
		skel.set_bone_global_pose(b, g)
