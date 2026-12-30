extends RefCounted

# Turns a described pose into bone rotations for one fighter's own skeleton. A pose is a dictionary in the fighter's own directions:
# x = towards the Arm_L side, y = ahead, z = up; metres and degrees. Missing keys fall back to BASE.
#   hips      offset of the pelvis from standing straight; pelvis / chest = (lean ahead, lean to the Arm_L side, turn: + = Arm_L shoulder ahead)
#   look      where the face points in the world, the same three angles (0,0,0 = straight at the rival, whatever the body does)
#   al ar     hand, from its shoulder, in arm lengths, in the directions of the turned chest; el er = where the elbow points
#   pl pr     where the palm faces (zero = as the forearm brings it); fl fr = where the fingers point (zero = along the forearm)
#   orb       (x, y, z) from the middle of the chest, in arm lengths, and the half gap in w: both hands round a ball there
#   orb_t     how far the line between those hands is tipped (degrees, 90 = Arm_L above Arm_R)
#   ll lr     ball of the foot (x, y, height over the floor); kl kr = where the knee points; tl tr = toes up (+) / heel up (-); yl yr = toes outward
#   sl sr     arm stretch for a smear drawing (1 = none)
#   roll      the finished body, turned over backwards round its own middle (degrees, - = over ahead); roll_x = over sideways (+ = the Arm_L side comes up)
# Feet: the ball of the foot is what stands on the floor, so a lifted heel never slides. Arms: never quite straight, the shoulder blade goes with them,
# and the turn of an upper arm is shared with the elbow. A hand that would lie in his own body is pushed out (pose_limits.gd).
const Limits := preload("res://pose_limits.gd")

const BASE: Dictionary = {
	"hips": Vector3(0.0, 0.0, -0.03), "pelvis": Vector3.ZERO, "chest": Vector3(4.0, 0.0, 0.0), "look": Vector3.ZERO,
	"al": Vector3(0.22, 0.10, -0.90), "el": Vector3(0.5, -1.0, 0.0), "ar": Vector3(-0.22, 0.10, -0.90), "er": Vector3(-0.5, -1.0, 0.0),
	"pl": Vector3.ZERO, "pr": Vector3.ZERO, "fl": Vector3.ZERO, "fr": Vector3.ZERO, "orb": Vector4.ZERO, "orb_t": 0.0,
	"ll": Vector3(0.13, 0.10, 0.0), "lr": Vector3(-0.13, 0.04, 0.0), "kl": Vector3(0.2, 1.0, 0.0), "kr": Vector3(-0.2, 1.0, 0.0),
	"tl": 0.0, "tr": 0.0, "yl": 8.0, "yr": 8.0, "sl": 1.0, "sr": 1.0,
	"roll": 0.0, "roll_x": 0.0,
}
const REACH: float = 0.975      # of a straight arm: a drawn arm keeps a bend
const LEG_REACH: float = 0.992
const TWIST_MAX: float = 72.0   # degrees an upper arm turns in its shoulder; the rest goes to the elbow
const ROLL_MAX: float = 50.0

var skel: Skeleton3D = null
var limits: RefCounted = Limits.new()
var driven: PackedInt32Array = []  # the bones a pose writes
var stretched: PackedInt32Array = []
var _b: Dictionary = {}
var _rest: Dictionary = {}         # bone name -> global rest
var _axes := Basis.IDENTITY        # pose directions -> skeleton space
var _turns: Dictionary = {}        # bone name -> turn since rest, skeleton space
var _at: Dictionary = {}           # bone name -> position now
var _stance_y: float = 0.0
const CHAIN: Array[String] = ["Hips", "Spine", "ChestLow", "Chest", "Neck", "Head", "Clav_L", "Arm_L", "Elbow_L", "Hand_L", "Clav_R", "Arm_R", "Elbow_R", "Hand_R",
	"Hip_L", "Knee_L", "Foot_L", "Toe_L", "Hip_R", "Knee_R", "Foot_R", "Toe_R"]

func setup(p_skel: Skeleton3D) -> void:
	skel = p_skel
	limits.setup(skel)
	for n in CHAIN:
		_b[n] = skel.find_bone(n)
	for s in ["L", "R"]: # bones our names do not cover: the shoulder blade over the arm, the toes under the foot
		var up: int = skel.get_bone_parent(_b["Arm_" + s])
		_b["Clav_" + s] = up if up != _b["Chest"] else -1
		for c in skel.get_bone_children(_b["Foot_" + s]):
			if skel.get_bone_name(c).ends_with("Toes"):
				_b["Toe_" + s] = c
	for n in CHAIN:
		if _b[n] >= 0:
			_rest[n] = skel.get_bone_global_rest(_b[n])
			driven.append(_b[n])
	for n in ["Elbow_L", "Hand_L", "Elbow_R", "Hand_R"]:
		stretched.append(_b[n])
	var side: Vector3 = _origin("Arm_L") - _origin("Arm_R")
	side.y = 0.0
	side = side.normalized()
	_axes = Basis(side, Vector3.UP.cross(side).normalized(), Vector3.UP) # x, y, z of a pose
	_stance_y = _origin("Hips").y

func _origin(n: String) -> Vector3:
	return (_rest[n] as Transform3D).origin

func _parent(n: String) -> String:
	var p: int = skel.get_bone_parent(_b[n])
	for k in CHAIN:
		if _b[k] == p:
			return k
	return ""

# (lean ahead, lean to the L side, turn) in pose directions -> a turn in skeleton space.
func _rot(v: Vector3) -> Basis:
	var q := Quaternion(Vector3(0.0, 0.0, 1.0), deg_to_rad(v.z)) * Quaternion(Vector3(0.0, 1.0, 0.0), deg_to_rad(v.y)) * Quaternion(Vector3(1.0, 0.0, 0.0), deg_to_rad(-v.x))
	return _axes * Basis(q) * _axes.inverse()

func _w(v: Vector3) -> Vector3:
	return _axes * v

func _place(n: String) -> void:
	var p: String = _parent(n)
	_at[n] = _origin(n) if p == "" else _at[p] + (_turns[p] as Basis) * (_origin(n) - _origin(p))

static func _frame(dir: Vector3, pole: Vector3) -> Basis:
	var x: Vector3 = dir.normalized()
	var y: Vector3 = pole - x * pole.dot(x)
	if y.length_squared() < 1.0e-8:
		y = x.cross(Vector3.RIGHT if absf(x.x) < 0.9 else Vector3.UP)
	y = y.normalized()
	return Basis(x, y, x.cross(y))

func get_or(pose: Dictionary, key: String) -> Variant:
	return pose.get(key, BASE[key])

# Writes the pose onto the skeleton. Returns what is still wrong with it (pose_limits findings), [] = clean.
func apply(pose: Dictionary) -> Array:
	var push: Dictionary = {"L": Vector3.ZERO, "R": Vector3.ZERO}
	var lift: Dictionary = {"L": Vector3.ZERO, "R": Vector3.ZERO}
	for _try in range(7):
		_solve(pose, push, lift)
		_write(pose)
		var moved: bool = false
		for s in ["L", "R"]:
			var out: Array = limits.push_out(skel, s)
			if (out[0] as Vector3).length() > 0.002:
				push[s] += (out[0] as Vector3) * 1.1
				moved = true
			if (out[1] as Vector3).length() > 0.002:
				lift[s] += (out[1] as Vector3) * 9.0
				moved = true
		if not moved:
			break
	return limits.check(skel)

func _solve(pose: Dictionary, push: Dictionary, lift: Dictionary) -> void:
	var pelvis: Vector3 = get_or(pose, "pelvis")
	var chest: Vector3 = get_or(pose, "chest")
	_turns["Hips"] = _rot(pelvis)
	_at["Hips"] = _origin("Hips") + _w(get_or(pose, "hips"))
	# The spine shares the bend: a third each, a little more turn high up.
	var part: Array = [["Spine", 0.28, 0.2], ["ChestLow", 0.32, 0.35], ["Chest", 0.4, 0.45]]
	if _b["ChestLow"] < 0:
		part = [["Spine", 0.45, 0.4], ["Chest", 0.55, 0.6]]
	for p in part:
		_place(p[0])
		_turns[p[0]] = (_turns[_parent(p[0])] as Basis) * _rot(Vector3(chest.x * float(p[1]), chest.y * float(p[1]), chest.z * float(p[2])))
	var body: Basis = _turns["Chest"]
	# The face looks where it is told; the neck takes its share on the way.
	var look: Quaternion = _rot(get_or(pose, "look")).get_rotation_quaternion()
	var from: Quaternion = body.get_rotation_quaternion()
	var nod: Quaternion = from.inverse() * look
	var far: float = nod.get_angle()
	if far > deg_to_rad(84.0):
		nod = Quaternion.IDENTITY.slerp(nod, deg_to_rad(84.0) / far)
	_place("Neck")
	_turns["Neck"] = Basis(from * Quaternion.IDENTITY.slerp(nod, 0.42))
	_place("Head")
	_turns["Head"] = Basis(from * nod)
	var yaw: Basis = _rot(Vector3(0.0, 0.0, pelvis.z + chest.z))
	var orb: Vector4 = get_or(pose, "orb")
	for s in ["L", "R"]:
		_arm(s, pose, body, yaw, orb, push[s], lift[s])
		_leg(s, pose)

func _arm(s: String, pose: Dictionary, body: Basis, yaw: Basis, orb: Vector4, push: Vector3, lift: Vector3) -> void:
	var low: String = s.to_lower()
	var sign_x: float = 1.0 if s == "L" else -1.0
	var away: Vector3 = _w(Vector3(sign_x, 0.0, 0.0))
	var upper: float = (_origin("Elbow_" + s) - _origin("Arm_" + s)).length()
	var fore: float = (_origin("Hand_" + s) - _origin("Elbow_" + s)).length()
	var whole: float = upper + fore
	var long: float = float(get_or(pose, "s" + low))
	var root: Vector3 = _at["Chest"] + body * (_origin("Arm_" + s) - _origin("Chest")) # the shoulder as the chest holds it
	var goal: Vector3 = root + yaw * _w(get_or(pose, "a" + low)) * whole * long
	var palm: Vector3 = get_or(pose, "p" + low)
	var fingers: Vector3 = get_or(pose, "f" + low)
	if orb.w > 0.0: # both hands round a ball: palms to its middle
		var mid: Vector3 = _at["Chest"] + body * ((_origin("Arm_L") + _origin("Arm_R")) * 0.5 - _origin("Chest"))
		var centre: Vector3 = mid + yaw * _w(Vector3(orb.x, orb.y, orb.z)) * whole
		var tip: float = deg_to_rad(float(get_or(pose, "orb_t")))
		goal = centre + yaw * _w(Vector3(sign_x * orb.w * cos(tip), -0.05, sign_x * orb.w * sin(tip)))
		palm = Vector3(-sign_x * cos(tip), 0.12, -sign_x * sin(tip)) if palm == Vector3.ZERO else palm
		fingers = Vector3(-sign_x * 0.25, 1.0, 0.35) if fingers == Vector3.ZERO else fingers
	goal += push
	# The shoulder blade follows the arm: ahead when it reaches, up when it rises.
	var want: Vector3 = body.inverse() * (goal - root) / whole
	var ahead: float = want.dot(_axes.y)
	var clav: Basis = body
	if _b["Clav_" + s] >= 0:
		var fore_deg: float = clampf(ahead * 20.0, -14.0, 22.0)
		var up_deg: float = clampf((want.dot(Vector3.UP) + 0.35) * 18.0, -5.0, 24.0)
		var sweep := Basis(Vector3.UP, deg_to_rad(fore_deg) * signf(Vector3.UP.cross(away).dot(_axes.y)))
		var hitch := Basis(_axes.y, deg_to_rad(up_deg) * signf(_axes.y.cross(away).dot(Vector3.UP)))
		_place("Clav_" + s)
		clav = body * sweep * hitch
		_turns["Clav_" + s] = clav
		_place("Arm_" + s)
	else:
		_place("Arm_" + s)
	var start: Vector3 = _at["Arm_" + s]
	upper *= long
	fore *= long
	var to: Vector3 = goal - start
	var d: float = clampf(to.length(), absf(upper - fore) + 0.09, (upper + fore) * REACH)
	var u: Vector3 = to.normalized()
	var pole: Vector3 = yaw * _w(get_or(pose, "e" + low)).normalized() + lift
	pole = (pole - u * pole.dot(u))
	pole = pole.normalized() if pole.length_squared() > 1.0e-6 else -(yaw * _axes.y)
	var along: float = (upper * upper - fore * fore + d * d) / (2.0 * d)
	var out: float = sqrt(maxf(upper * upper - along * along, 0.0))
	var mid_arm: Vector3 = start + u * along + pole * out
	var end: Vector3 = start + u * d
	var rest_up: Basis = _frame(_origin("Elbow_" + s) - _origin("Arm_" + s), -_axes.y)
	var rest_fore: Basis = _frame(_origin("Hand_" + s) - _origin("Elbow_" + s), -_axes.y)
	var t_up: Basis = _frame(mid_arm - start, pole) * rest_up.inverse()
	var t_fore: Basis = _frame(end - mid_arm, pole) * rest_fore.inverse()
	# An upper arm that would wring the shoulder gives part of its turn to the elbow.
	var turn: float = Limits.twist_deg((clav.inverse() * t_up).get_rotation_quaternion(), away)
	if absf(turn) > TWIST_MAX:
		var roll: float = clampf(absf(turn) - TWIST_MAX, 0.0, ROLL_MAX) * signf(turn)
		t_up = Basis((mid_arm - start).normalized(), deg_to_rad(-roll)) * t_up
	_turns["Arm_" + s] = t_up
	_at["Elbow_" + s] = mid_arm
	_at["Hand_" + s] = end
	# Hand: a palm that faces somewhere turns the forearm for half of the way; the wrist bends for the fingers.
	var dir: Vector3 = (end - mid_arm).normalized()
	var t_hand: Basis = t_fore
	if palm != Vector3.ZERO:
		var now: Vector3 = t_fore * Vector3.DOWN
		var goal_palm: Vector3 = yaw * _w(palm)
		now = (now - dir * now.dot(dir)).normalized()
		goal_palm = goal_palm - dir * goal_palm.dot(dir)
		if goal_palm.length_squared() > 1.0e-4:
			var angle: float = clampf(now.signed_angle_to(goal_palm.normalized(), dir), deg_to_rad(-105.0), deg_to_rad(105.0))
			t_hand = Basis(dir, angle) * t_fore
			t_fore = Basis(dir, angle * 0.6) * t_fore
	if fingers != Vector3.ZERO:
		var point: Vector3 = (yaw * _w(fingers)).normalized()
		var bend: float = dir.angle_to(point)
		if bend > 0.01:
			t_hand = Basis(dir.cross(point).normalized(), minf(bend, deg_to_rad(54.0))) * t_hand
	_turns["Elbow_" + s] = t_fore
	_turns["Hand_" + s] = t_hand

func _leg(s: String, pose: Dictionary) -> void:
	var low: String = s.to_lower()
	var sign_x: float = 1.0 if s == "L" else -1.0
	_place("Hip_" + s)
	var ball: Vector3 = get_or(pose, "l" + low)
	var toes: float = float(get_or(pose, "t" + low))
	var foot: Basis = _rot(Vector3(-toes, 0.0, -float(get_or(pose, "y" + low)) * sign_x))
	var toe_rest: Vector3 = _origin("Toe_" + s) if _b["Toe_" + s] >= 0 else _origin("Foot_" + s) + _axes.y * 0.115 + Vector3.DOWN * 0.066
	var ankle: Vector3
	var stand := Vector3(0.0, toe_rest.y, 0.0)
	var offset: Vector3 = _origin("Foot_" + s) - toe_rest
	if toes <= 0.0: # on the ball of the foot
		ankle = _w(ball) + stand + foot * offset
	else: # on the heel, which stands where it would with the foot flat
		var flat: Basis = _rot(Vector3(0.0, 0.0, -float(get_or(pose, "y" + low)) * sign_x))
		var heel_down := Vector3(0.0, -_origin("Foot_" + s).y, 0.0) - _axes.y * 0.05
		ankle = _w(ball) + stand + flat * offset + flat * heel_down - foot * heel_down
	var start: Vector3 = _at["Hip_" + s]
	var l1: float = (_origin("Knee_" + s) - _origin("Hip_" + s)).length()
	var l2: float = (_origin("Foot_" + s) - _origin("Knee_" + s)).length()
	var to: Vector3 = ankle - start
	var d: float = clampf(to.length(), absf(l1 - l2) + 0.2, (l1 + l2) * LEG_REACH)
	var u: Vector3 = to.normalized()
	var pole: Vector3 = _w(get_or(pose, "k" + low))
	pole = (pole - u * pole.dot(u)).normalized()
	var along: float = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var knee: Vector3 = start + u * along + pole * sqrt(maxf(l1 * l1 - along * along, 0.0))
	var end: Vector3 = start + u * d
	_turns["Hip_" + s] = _frame(knee - start, pole) * _frame(_origin("Knee_" + s) - _origin("Hip_" + s), _axes.y).inverse()
	_turns["Knee_" + s] = _frame(end - knee, pole) * _frame(_origin("Foot_" + s) - _origin("Knee_" + s), _axes.y).inverse()
	_at["Knee_" + s] = knee
	_at["Foot_" + s] = end
	_turns["Foot_" + s] = foot
	if _b["Toe_" + s] >= 0: # the toes stay flat on the floor under a lifted heel
		_turns["Toe_" + s] = _rot(Vector3(-toes * (0.25 if toes < 0.0 else 1.0), 0.0, -float(get_or(pose, "y" + low)) * sign_x))
		_at["Toe_" + s] = end + foot * (toe_rest - _origin("Foot_" + s))

func _write(pose: Dictionary) -> void:
	for n in CHAIN:
		if _b[n] < 0:
			continue
		var p: int = skel.get_bone_parent(_b[n])
		var over: Basis = skel.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis.IDENTITY
		var mine: Basis = (_turns[n] as Basis) * (_rest[n] as Transform3D).basis.orthonormalized()
		skel.set_bone_pose_rotation(_b[n], (over.inverse() * mine).get_rotation_quaternion().normalized())
	var above: Transform3D = skel.get_bone_global_pose(skel.get_bone_parent(_b["Hips"])) if skel.get_bone_parent(_b["Hips"]) >= 0 else Transform3D.IDENTITY
	skel.set_bone_pose_position(_b["Hips"], above.affine_inverse() * (_at["Hips"] as Vector3))
	for s in ["L", "R"]:
		var long: float = float(get_or(pose, "s" + s.to_lower()))
		for n in ["Elbow_" + s, "Hand_" + s]:
			skel.set_bone_pose_position(_b[n], skel.get_bone_rest(_b[n]).origin * long)
	var over_deg: float = float(get_or(pose, "roll"))
	var side_deg: float = float(get_or(pose, "roll_x"))
	if over_deg != 0.0 or side_deg != 0.0:
		var hips: int = _b["Hips"]
		var now: Transform3D = skel.get_bone_global_pose(hips)
		var by := Basis(_axes.x, deg_to_rad(over_deg)) * Basis(_axes.y, deg_to_rad(-side_deg))
		var middle: Vector3 = now.origin + Vector3.UP * 0.06
		var turned := Transform3D(by * now.basis, middle + by * (now.origin - middle))
		var local: Transform3D = above.affine_inverse() * turned
		skel.set_bone_pose_rotation(hips, local.basis.get_rotation_quaternion().normalized())
		skel.set_bone_pose_position(hips, local.origin)

# ---- between two poses ----------------------------------------------------------------------------------------------------------------
# Hands swing on an arc round the shoulder instead of cutting straight through the body; everything else goes in a line.
static func between(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if t <= 0.0:
		return a
	if t >= 1.0:
		return b
	var out: Dictionary = {}
	for key in BASE:
		var x: Variant = a.get(key, BASE[key])
		var y: Variant = b.get(key, BASE[key])
		if key == "al" or key == "ar":
			var u: Vector3 = x
			var v: Vector3 = y
			var arc: float = u.angle_to(v)
			if arc > 0.05 and arc < 2.9 and u.length() > 0.05 and v.length() > 0.05:
				out[key] = u.normalized().slerp(v.normalized(), t) * lerpf(u.length(), v.length(), t)
			else:
				out[key] = u.lerp(v, t)
		elif key == "orb":
			var p: Vector4 = x
			var q: Vector4 = y
			out[key] = p.lerp(q, t) if p.w > 0.0 and q.w > 0.0 else (p if t < 0.5 else q)
		elif x is Vector3:
			out[key] = (x as Vector3).lerp(y, t)
		else:
			out[key] = lerpf(float(x), float(y), t)
	return out

static func ease_of(kind: String, t: float) -> float:
	match kind:
		"in":
			return t * t
		"out":
			return 1.0 - (1.0 - t) * (1.0 - t)
		"snap":
			return 1.0 - pow(1.0 - t, 4.0)
		"hold":
			return 0.0
		"io":
			return smoothstep(0.0, 1.0, t)
	return t

# keys = [[drawing, pose, how it goes on to the next], ...] -> the pose of one drawing.
static func pose_at(keys: Array, drawing: float) -> Dictionary:
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if drawing < float(b[0]):
			return between(a[1], b[1], ease_of(str(a[2]) if a.size() > 2 else "io", (drawing - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0]))))
	return keys[keys.size() - 1][1]
