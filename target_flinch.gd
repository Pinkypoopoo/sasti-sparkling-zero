extends SkeletonModifier3D

# TARGET tier: how the one who is hit by a ki blast gives way, laid over whatever he is doing (target_ki.gd). Three strengths: the head snaps back, he
# staggers, he is thrown and slides bent backward. Only the picture: his state, his speed and his timing belong to the fight.

const LIFE: Array[float] = [0.42, 0.85, 1.25, 0.46, 0.60, 0.72, 0.66, 1.05, 0.80, 0.70, 0.34, 0.62, 0.9, 0.66]
const OPEN: int = 7 # parried
const RISE: int = 8 # getting up over a crouch
const FACE: int = 9 # struck hard on cheek or jaw: the head goes round and away, the shoulders come after it (face_hits.gd)
const FACE_LIGHT: int = 10
const HELD: int = 12 # in somebody's hands (close_fight.gd): lasts as long as `held`, he pulls and twists, his arms at the arms that have him
const SWEPT: int = 11 # his striking arm is pushed across him and he turns with it
const LEG: int = 13 # the same with a leg that kicked
# 3 .. 6 = struck by a fist (gesture_combat.gd): the head, the chin from below, the side, the crown from above
const BY_CLIP: Dictionary = {"launch": 4, "uppercut_launch": 4, "slash_up": 4, "hook_heavy": 5, "cleave_arc": 5, "slash_down": 5, "light_3": 6, "air_slam": 6}
# degrees round the upright: a hook turns him, a jab turns the head
const TWIST: Array[Dictionary] = [{}, {}, {}, {"Head": 26.0, "Chest": 10.0}, {}, {"Hips": 18.0, "Spine": 16.0, "Chest": 22.0, "Head": 30.0}, {}, {"Hips": -10.0, "Spine": -14.0, "Chest": -26.0, "Head": 14.0}, {},
	{"Spine": 6.0, "Chest": 12.0, "Neck": 10.0, "Head": 26.0}, {"Neck": 4.0, "Head": 12.0}, {"Hips": 22.0, "Spine": 20.0, "Chest": 36.0, "Head": -20.0}, {}, {"Hips": 10.0, "Spine": 8.0, "Chest": 14.0, "Head": -34.0}]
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
	{"Spine": 5.0, "Chest": 9.0, "Neck": 12.0, "Head": 23.0, "Arm_L": -14.0, "Arm_R": -18.0},
	{"Chest": 3.0, "Neck": 6.0, "Head": 10.0},
	{"Hips": 4.0, "Spine": 5.0, "Chest": 6.0, "Hip_R": -10.0, "Knee_R": 14.0},
	{"Hips": -3.0, "Spine": -4.0, "Chest": -4.0, "Neck": 6.0, "Head": 10.0, "Hip_R": -16.0, "Knee_R": 24.0},
	{"Hips": -4.0, "Spine": -10.0, "Chest": -14.0, "Neck": 4.0, "Head": 10.0},
]
# Parried: where upper arm and forearm point then: [out to his own side, up, along the blow], and how much of it
const FLUNG: Dictionary = {"Arm_R": [Vector3(0.86, 0.46, 0.30), 1.0], "Elbow_R": [Vector3(0.62, 0.80, 0.36), 1.0], "Arm_L": [Vector3(0.80, -0.50, 0.25), 0.7]}
const PUSHED: Dictionary = {"Arm": [Vector3(-0.72, -0.10, -0.42), 0.9], "Elbow": [Vector3(-0.86, -0.22, -0.10), 0.9]}
const PUSHED_LEG: Dictionary = {"Hip": [Vector3(-0.62, -0.70, -0.40), 0.9], "Knee": [Vector3(-0.60, -0.78, 0.10), 0.9]}
const GRIPS: Dictionary = {"Arm_R": [Vector3(0.30, -0.34, -0.80), 0.85], "Elbow_R": [Vector3(-0.30, 0.30, -0.90), 0.85], "Arm_L": [Vector3(0.36, -0.20, -0.80), 0.85], "Elbow_L": [Vector3(-0.26, 0.40, -0.86), 0.85]}
var held: bool = false
# A knee into the one who is held: the hips are stopped, all above them folds over it, and comes up again slowly.
const KNEED: Dictionary = {"Hips": -10.0, "Spine": -30.0, "Chest": -32.0, "Neck": -14.0, "Head": -22.0, "Hip_L": -22.0, "Hip_R": -14.0, "Knee_L": 26.0, "Knee_R": 20.0}
const KNEED_S: float = 0.5
var kneed: float = 1.0 # how much of it is over
const ORDER: Array[String] = ["Hips", "Spine", "Chest", "Neck", "Head", "Arm_L", "Arm_R", "Hip_L", "Hip_R", "Knee_L", "Knee_R"]
var kind: int = 0
var t: float = 99.0
var way := Vector3.FORWARD
var _sway: float = 0.0
var turn: float = 1.0 # which way round a hook or a jab turns him

var whip: float = 1.0 # slider face_whip, for the two of the face
var _tail: Dictionary = {} # what he was still doing when the next one began: it fades under it, so the body does not jump
const TAIL_S: float = 0.10

# A broken bone (gore.gd): elbow or knee stands the wrong way for so long, then he sets it himself with a jerk. 0 = it stays so.
var broken_bone: String = ""
var _broken_s: float = 0.0
signal set_again

func snap(bone: String, seconds: float) -> void:
	broken_bone = bone
	_broken_s = seconds if seconds > 0.0 else INF

func _broken(skel: Skeleton3D, delta: float) -> void:
	_broken_s -= delta
	if _broken_s <= 0.0:
		broken_bone = ""
		set_again.emit()
		return
	var b: int = skel.find_bone(broken_bone)
	var above: int = skel.find_bone(broken_bone.replace("Elbow", "Arm").replace("Knee", "Hip"))
	var tip: int = skel.find_bone(broken_bone.replace("Elbow", "Hand").replace("Knee", "Foot"))
	if b < 0 or above < 0 or tip < 0:
		return
	var g: Transform3D = skel.get_bone_global_pose(b)
	var upper: Vector3 = (g.origin - skel.get_bone_global_pose(above).origin).normalized()
	var lower: Vector3 = (skel.get_bone_global_pose(tip).origin - g.origin).normalized()
	var over: Vector3 = lower - upper * lower.dot(upper) # the way this joint bends
	if over.length() < 0.15:
		over = Vector3.UP - upper * upper.y
	var wrong: Vector3 = (upper * 0.35 - over.normalized() * 0.85 + upper.cross(over.normalized()) * 0.35).normalized()
	g.basis = Basis(Quaternion(lower, wrong)) * g.basis
	skel.set_bone_global_pose(b, g)

func start(p_kind: int, p_way: Vector3) -> void:
	_tail = {}
	if p_kind >= FACE or (kind >= FACE and t < LIFE[kind]):
		_tail = {"kind": kind, "way": way, "turn": turn, "k": strength(), "t": 0.0}
	kind = clampi(p_kind, 0, BEND.size() - 1)
	way = Vector3(p_way.x, 0.0, p_way.z).normalized()
	t = 0.0

func strength() -> float:
	var x: float = t / LIFE[kind]
	if x >= 1.0:
		return 0.0
	if kind == RISE:
		return smoothstep(0.0, 0.30, x) * (1.0 - smoothstep(0.62, 1.0, x))
	var hit: float = 1.0 - pow(1.0 - minf(t / 0.05, 1.0), 2.0) # there within three frames
	if kind == SWEPT or kind == LEG: # a whole limb goes with the hand that pushes it: over a few pictures, never in one
		hit = smoothstep(0.0, 0.10, t)
	var hold: float = [0.18, 0.30, 0.48, 0.22, 0.34, 0.36, 0.40, 0.55, 0.45, 0.40, 0.30, 0.55, 0.30, 0.45][kind]
	var back: float = 1.0 - smoothstep(hold, 1.0, x)
	return hit * back * (1.0 + 0.08 * sin(t * 38.0) * (1.0 - x))

var stand: Callable = Callable() # metres the struck body trembles by right now (target_ki.gd), 0 when the picture runs

func _process_modification_with_delta(delta: float) -> void:
	_give_way(delta)
	if broken_bone != "" and get_skeleton() != null:
		_broken(get_skeleton(), delta)

func _give_way(delta: float) -> void:
	if t >= LIFE[kind]:
		return
	t += delta * (4.0 if kind == HELD and not held else 1.0) # let go, his arms are his own again at once
	if held and kind == HELD:
		t = minf(t, 0.2)
		_sway += delta
	var skel: Skeleton3D = get_skeleton()
	var k: float = strength()
	if skel == null or k <= 0.0 or way.length_squared() < 0.5:
		return
	if not _tail.is_empty():
		_tail["t"] = float(_tail["t"]) + delta
		var rest: float = float(_tail["k"]) * (1.0 - float(_tail["t"]) / TAIL_S)
		if rest > 0.0:
			_give(skel, int(_tail["kind"]), _tail["way"], float(_tail["turn"]), rest)
		else:
			_tail = {}
	_give(skel, kind, way, turn, k)
	var by: float = stand.call() if stand.is_valid() and kind >= 3 else 0.0
	if by > 0.0:
		var hips: int = skel.find_bone("Hips")
		var side: Vector3 = (skel.global_basis.inverse() * way.cross(Vector3.UP)).normalized() * by / maxf(0.001, skel.global_basis.get_scale().y)
		skel.set_bone_pose_position(hips, skel.get_bone_pose_position(hips) + side * (1.0 if Engine.get_physics_frames() % 4 < 2 else -1.0))
	if kind == HELD:
		turn = sin(_sway * 13.0)
		if kneed < 1.0:
			kneed = minf(1.0, kneed + delta / KNEED_S)
			_tip(skel, KNEED, way, k * minf(kneed * KNEED_S / 0.05, 1.0) * (1.0 - smoothstep(0.35, 1.0, kneed)))
		_fling(skel, minf(k, 1.0), GRIPS)
		for bone: String in ["Chest", "Head"]:
			var b: int = skel.find_bone(bone)
			var g: Transform3D = skel.get_bone_global_pose(b)
			g.basis = Basis(Vector3.UP, deg_to_rad(7.0) * k * sin(_sway * 13.0)) * g.basis
			skel.set_bone_global_pose(b, g)
	if kind == OPEN:
		_fling(skel, minf(k, 1.0), FLUNG)
	elif kind == SWEPT:
		var arm: String = "_L" if turn > 0.0 else "_R"
		_fling(skel, minf(k, 1.0), {"Arm" + arm: PUSHED["Arm"], "Elbow" + arm: PUSHED["Elbow"]})
	elif kind == LEG:
		var leg: String = "_L" if turn > 0.0 else "_R"
		_fling(skel, minf(k, 1.0), {"Hip" + leg: PUSHED_LEG["Hip"], "Knee" + leg: PUSHED_LEG["Knee"]})

func _tip(skel: Skeleton3D, by: Dictionary, along: Vector3, k: float) -> void:
	var axis: Vector3 = (skel.global_basis.orthonormalized().inverse() * Vector3.UP.cross(along)).normalized()
	for bone in ORDER:
		var b: int = skel.find_bone(bone) if by.has(bone) else -1
		if b < 0:
			continue
		var g: Transform3D = skel.get_bone_global_pose(b)
		g.basis = Basis(axis, deg_to_rad(float(by[bone])) * k) * g.basis
		skel.set_bone_global_pose(b, g)

func _give(skel: Skeleton3D, how: int, along: Vector3, round_by: float, k: float) -> void:
	k *= whip if how >= FACE else 1.0
	var axis: Vector3 = (skel.global_basis.orthonormalized().inverse() * Vector3.UP.cross(along)).normalized()
	for bone in ORDER:
		if not BEND[how].has(bone):
			continue
		var b: int = skel.find_bone(bone)
		if b < 0:
			continue
		var g: Transform3D = skel.get_bone_global_pose(b)
		g.basis = Basis(axis, deg_to_rad(float(BEND[how][bone])) * k) * g.basis
		if (TWIST[how] as Dictionary).has(bone):
			g.basis = Basis(Vector3.UP, deg_to_rad(float(TWIST[how][bone])) * k * round_by) * g.basis
		skel.set_bone_global_pose(b, g)

func _fling(skel: Skeleton3D, k: float, goals: Dictionary) -> void:
	var blow: Vector3 = (skel.global_basis.orthonormalized().inverse() * way).normalized()
	var right: int = skel.find_bone("Arm_R")
	var left: int = skel.find_bone("Arm_L")
	if right < 0 or left < 0:
		return
	var across: Vector3 = skel.get_bone_global_pose(right).origin - skel.get_bone_global_pose(left).origin
	across = (across - Vector3.UP * across.y).normalized()
	for bone: String in goals:
		var b: int = skel.find_bone(bone)
		var tip: int = skel.find_bone(bone.replace("Elbow", "Hand").replace("Arm", "Elbow").replace("Knee", "Foot").replace("Hip", "Knee"))
		if b < 0 or tip < 0:
			continue
		var g: Transform3D = skel.get_bone_global_pose(b)
		var now: Vector3 = (skel.get_bone_global_pose(tip).origin - g.origin).normalized()
		var to: Vector3 = goals[bone][0]
		var goal: Vector3 = (across * to.x * (1.0 if bone.ends_with("R") else -1.0) + Vector3.UP * to.y + blow * to.z).normalized()
		g.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(now, goal), k * float(goals[bone][1]))) * g.basis
		skel.set_bone_global_pose(b, g)
