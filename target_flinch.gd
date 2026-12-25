extends SkeletonModifier3D

# TARGET tier: how the one who is hit by a ki blast gives way, laid over whatever he is doing (target_ki.gd). Three strengths: the head snaps back, he
# staggers, he is thrown and slides bent backward. Only the picture: his state, his speed and his timing belong to the fight.

const LIFE: Array[float] = [0.42, 0.85, 1.25]
# bone -> degrees it tips along the blow (+ = away from it), per strength
const BEND: Array[Dictionary] = [
	{"Chest": 9.0, "Neck": 16.0, "Head": 34.0},
	{"Hips": 8.0, "Spine": 16.0, "Chest": 18.0, "Neck": 8.0, "Head": 22.0, "Arm_L": -34.0, "Arm_R": -46.0, "Hip_L": -14.0, "Knee_R": 22.0},
	{"Hips": 20.0, "Spine": 20.0, "Chest": 16.0, "Neck": -12.0, "Head": -18.0, "Arm_L": -78.0, "Arm_R": -66.0, "Hip_L": -52.0, "Hip_R": -30.0, "Knee_L": 46.0, "Knee_R": 34.0},
]
const ORDER: Array[String] = ["Hips", "Spine", "Chest", "Neck", "Head", "Arm_L", "Arm_R", "Hip_L", "Hip_R", "Knee_L", "Knee_R"]
var kind: int = 0
var t: float = 99.0
var way := Vector3.FORWARD

func start(p_kind: int, p_way: Vector3) -> void:
	kind = clampi(p_kind, 0, 2)
	way = Vector3(p_way.x, 0.0, p_way.z).normalized()
	t = 0.0

func strength() -> float:
	var x: float = t / LIFE[kind]
	if x >= 1.0:
		return 0.0
	var hit: float = 1.0 - pow(1.0 - minf(t / 0.05, 1.0), 2.0) # there within three frames
	var hold: float = [0.18, 0.30, 0.48][kind]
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
		skel.set_bone_global_pose(b, g)
