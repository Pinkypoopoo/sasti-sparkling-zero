extends SkeletonModifier3D

# The body of a fighter with a movement library of his own (varkhen_moves.gd), between the drawing the clip shows and the cloth that hangs on it:
#   from one move into the next: the difference to what stood there before melts away over a few drawings, so nothing snaps
#   feet: a foot that stands stays on its spot of the floor; one that has to be somewhere else takes a step, it never slides
#   the chest, the neck and the head turn to the rival; the legs may run another way than the chest looks
#   hands: fist, open, claw, calling
# Works in drawings like the clips (motion.gd: every picture, or 24 a second and 12 for held clips); between two of them nothing moves but the feet's
# spot on the floor.
const Motion := preload("res://motion.gd")
const DRAW: float = 1.0 / 24.0
const SHAPES: Dictionary = { # thumb, index, middle, ring, little: 0 open .. 1 shut
	"fist": [1.0, 1.0, 1.0, 1.0, 1.0], "open": [0.1, 0.16, 0.12, 0.16, 0.24], "claw": [0.45, 0.42, 0.38, 0.42, 0.5], "grip": [0.9, 0.82, 0.8, 0.82, 0.86], "call": [0.8, 0.12, 0.18, 1.0, 1.0], "cup": [0.25, 0.28, 0.24, 0.28, 0.34], "two": [0.85, 0.02, 0.04, 1.0, 1.0],
}
const Limits := preload("res://pose_limits.gd")
const Touch := preload("res://body_touch.gd")
const HEAD_MAX: float = 78.0      # degrees the face may turn against the chest
const FINGERS: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Little"]

var ap: AnimationPlayer = null
var data_store: Node = null
var host: Node3D = null            # the body that carries him (its hitstop holds the picture)
var aim: Variant = null            # what he looks at, a place in the world
var legs_turn: float = 0.0         # radians the pelvis and the legs run away from where the chest looks
var sink: float = 0.0              # metres his stance gives way (a charge)
var tremble: float = 0.0           # metres
var wall: Variant = null           # a Plane: his soles belong on it, not on the floor
var eyes: bool = false             # first person: only the arms are seen, the feet are nobody's business
var shapes: Array = []             # overrides the clip's hands: [left, right] names

var _bones: PackedInt32Array = []
var _id: Dictionary = {}
var _raw: Array[Quaternion] = []
var _old_raw: Array[Quaternion] = [] # what stood on the bones when the clip changed
var _old_hips := Vector3.ZERO
var _out: Array[Quaternion] = []
var _gap: Array[Quaternion] = []
var _hips_out := Vector3.ZERO
var _hips_gap := Vector3.ZERO
var _clip: String = ""
var _at: float = -1.0
var _dur: float = 0.0
var _clock: float = 0.0
var _tick: float = 0.0
var _started: bool = false
var _feet: Array[Dictionary] = []
var _look := Vector2.ZERO
var _turned: float = 0.0
var _sunk: float = 0.0
var _front := Vector3.BACK
var _side := Vector3.LEFT
var _finger: Array = []            # [bone, rest, axis, degrees, finger, hand]
var _curl: Array = [[1.0, 1.0, 1.0, 1.0, 1.0], [1.0, 1.0, 1.0, 1.0, 1.0]]
var _time: float = 0.0
var _rest_chest := Basis.IDENTITY
var _path: Array[Vector3] = []     # the striking hand in its last drawings, against the body that carries him
var _path_at: float = 0.0
var _stroke: bool = false          # this blow has left its stroke
var _smear: MeshInstance3D = null
var accent := Color("#ff482b")
var _rest_head := Basis.IDENTITY

func setup(skel: Skeleton3D, player_ds: Node, p_ap: AnimationPlayer, rig: Array) -> void:
	name = "TargetBody"
	data_store = player_ds
	ap = p_ap
	add_to_group("target_body")
	add_to_group("made_late")
	for n in ["Hips", "Spine", "ChestLow", "Chest", "Neck", "Head", "Arm_L", "Elbow_L", "Hand_L", "Arm_R", "Elbow_R", "Hand_R", "Hip_L", "Knee_L", "Foot_L", "Hip_R", "Knee_R", "Foot_R"]:
		_id[n] = skel.find_bone(n)
	for s in ["L", "R"]:
		_id["Clav_" + s] = skel.get_bone_parent(_id["Arm_" + s])
		for c in skel.get_bone_children(_id["Foot_" + s]):
			if skel.get_bone_name(c).ends_with("Toes"):
				_id["Toe_" + s] = c
	for n in _id:
		if _id[n] >= 0 and not _bones.has(_id[n]):
			_bones.append(_id[n])
	_bones.sort() # parents first
	for b in _bones:
		_raw.append(Quaternion.IDENTITY)
		_out.append(skel.get_bone_rest(b).basis.get_rotation_quaternion())
		_gap.append(Quaternion.IDENTITY)
	_side = skel.get_bone_global_rest(_id["Arm_L"]).origin - skel.get_bone_global_rest(_id["Arm_R"]).origin
	_side.y = 0.0
	_side = _side.normalized()
	_front = Vector3.UP.cross(_side).normalized()
	_rest_chest = skel.get_bone_global_rest(_id["Chest"]).basis.orthonormalized().inverse()
	_rest_head = skel.get_bone_global_rest(_id["Head"]).basis.orthonormalized().inverse()
	for s in ["L", "R"]:
		_feet.append({"hip": _id["Hip_" + s], "knee": _id["Knee_" + s], "foot": _id["Foot_" + s], "spot": Vector3.ZERO, "held": false, "from": Vector3.ZERO, "t": 1.0, "dur": 0.0, "last": Vector3.ZERO, "turn": Basis.IDENTITY})
	for j in rig:
		var bone_name: String = skel.get_bone_name(int(j["bone"]))
		var hand: int = 0 if _under(skel, int(j["bone"]), _id["Hand_L"]) else 1
		for f in range(5):
			if bone_name.contains(FINGERS[f]):
				_finger.append([int(j["bone"]), j["rest"], j["axis"], float(j["deg"]), f, hand])

func _under(skel: Skeleton3D, bone: int, top: int) -> bool:
	while bone >= 0:
		if bone == top:
			return true
		bone = skel.get_bone_parent(bone)
	return false

func _tune(key: String, fallback: float) -> float:
	return data_store.tuning_get(key, fallback) if data_store != null else fallback

# For the warm-up behind the curtain: the stroke of a fist.
func warm_meshes() -> Array[MeshInstance3D]:
	return [(load("res://target_smear.gd") as GDScript).sample()]

# A teleport or a new round: whatever stood there before is forgotten.
func rest() -> void:
	_started = false
	for f in _feet:
		f["held"] = false
		f["t"] = 1.0

func _meta(key: String, fallback: Variant) -> Variant:
	if ap == null or not ap.has_animation(_clip):
		return fallback
	return ap.get_animation(_clip).get_meta(key, fallback)

# More than one drawing of the same move can be apart.
static func _far_apart(a: Array[Quaternion], b: Array[Quaternion]) -> bool:
	for i in range(a.size()):
		if a[i].angle_to(b[i]) > 0.2:
			return true
	return false

func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or ap == null or not is_instance_valid(ap):
		return
	var clip: String = ap.assigned_animation
	var at: float = ap.current_animation_position if ap.is_playing() else _at
	if not ap.has_animation(clip) or not ap.get_animation(clip).has_meta("in"):
		_started = false
		return # a shared clip: shown as it is
	var held: bool = host != null and is_instance_valid(host) and float(host.get("hitstop_timer")) > 0.0
	if not held:
		_time += delta
	for i in range(_bones.size()):
		_raw[i] = skel.get_bone_pose_rotation(_bones[i])
	var hips: Vector3 = skel.get_bone_pose_position(_id["Hips"])
	var fresh: bool = clip != _clip or (at < _at - 0.02 and not _loops(clip))
	var drawn: bool = fresh or not is_equal_approx(at, _at)
	_clip = clip
	_at = at
	if fresh:
		_dur = float(_meta("in", 0.12)) * _tune("target_blend", 1.0) if _started else 0.0
		_old_raw = _raw.duplicate()
		_old_hips = hips
	# Who only says play() still has the last drawing of the old clip on the bones for a picture or two: the way from one move into the next is
	# measured when the first drawing of the new one is really there. Without this the rival jumped from move to move.
	var arrived: bool = false
	if not fresh and not _old_raw.is_empty() and _raw != _old_raw:
		arrived = hips.distance_to(_old_hips) > 0.04 or _far_apart(_raw, _old_raw)
		_old_raw = []
	if fresh or arrived:
		_clock = 0.0
		for i in range(_bones.size()):
			_gap[i] = (_out[i] * _raw[i].inverse()).normalized()
		_hips_gap = _hips_out - hips
	_started = true
	if not held:
		_clock += delta
		_tick += delta
	# While he comes out of the last move every drawing at 24 a second counts, also in a clip that is drawn on twos.
	var step: float = Motion.step()
	var melting: bool = _clock <= _dur + step
	if _tick >= step - 1e-4:
		_tick = maxf(0.0, fmod(_tick, step)) if _tick > step else 0.0
		drawn = drawn or melting or not eyes
		_ease_extras(step / DRAW)
	if drawn:
		var w: float = 0.0 if _dur <= 0.0 else 1.0 - smoothstep(0.0, 1.0, (_clock + step) / (_dur + step))
		for i in range(_bones.size()):
			_out[i] = (Quaternion.IDENTITY.slerp(_gap[i], w) * _raw[i]).normalized() if w > 0.001 else _raw[i]
		_hips_out = hips + _hips_gap * w
	for i in range(_bones.size()):
		skel.set_bone_pose_rotation(_bones[i], _out[i])
	var shake := Vector3(sin(_time * 71.0), sin(_time * 53.0 + 1.3), sin(_time * 61.0 + 2.1)) * tremble
	skel.set_bone_pose_position(_id["Hips"], _hips_out + (Vector3.ZERO if eyes else Vector3.DOWN * _sunk) + shake * 0.3)
	if not eyes:
		if absf(_turned) > 0.01:
			_turn_legs(skel)
		_turn_to_rival(skel)
	else:
		_before_the_eyes(skel)
	_catch(skel)
	_hold_on(skel, 0.0 if held and not _grips_on else delta) # nobody lets go while the picture stands
	_touch(skel)
	if not eyes:
		_stand(skel, delta if not held else 0.0)
	if drawn:
		_trace(skel, fresh)
	_hands(skel, delta)
	if springs != null and is_instance_valid(springs):
		_carry_cloth(skel)

# First person: he sees two arms and no trunk. So the shoulders have to stay where no picture shows them, close under and beside the lens, wherever he
# looks and however far a drawing leans: seen from outside a sleeve ends in nothing. The drawings are made for a look straight at the rival; when he looks
# down or up they go along. The hands stay where they are drawn, the arms are as long as that takes.
const SHOULDERS_FROM := Vector3(-0.04, -0.32, -0.05) # where the middle between them may be, seen from the lens (right, up, back)
const SHOULDERS_TO := Vector3(0.04, -0.19, 0.16)

func _before_the_eyes(skel: Skeleton3D) -> void:
	var share: float = _tune("eyes_carry", 1.0)
	var lens: Camera3D = host.get("camera") as Camera3D if host != null and is_instance_valid(host) else null
	if share <= 0.0 or lens == null or not lens.is_inside_tree():
		return
	var ahead: Vector3 = -lens.global_basis.z
	var flat := Vector3(ahead.x, 0.0, ahead.z)
	if flat.length_squared() < 0.0001:
		return
	var right: Vector3 = flat.normalized().cross(Vector3.UP)
	var look: float = asin(clampf(ahead.y, -1.0, 1.0))
	var level := Basis(right, look) * Basis(right, Vector3.UP, -flat.normalized()) # the lens without its lean to the side
	var place: Transform3D = skel.global_transform
	var tilt := Basis(right, (look - deg_to_rad(_tune("eyes_level_deg", -14.0))) * share)
	var hips: Transform3D = place * skel.get_bone_global_pose(_id["Hips"])
	var turned := Transform3D(tilt * hips.basis.orthonormalized(), lens.global_position + tilt * (hips.origin - lens.global_position))
	skel.set_bone_pose_rotation(_id["Hips"], _local_turn(skel, _id["Hips"], turned.basis))
	_hips_to(skel, turned.origin)
	var hands: Array[Vector3] = []
	for s in ["L", "R"]:
		hands.append(skel.get_bone_global_pose(_id["Hand_" + s]).origin)
	# A chest that is turned far brings one of them before the lens: it stands square to where he looks.
	var line: Vector3 = place.basis * (skel.get_bone_global_pose(_id["Arm_L"]).origin - skel.get_bone_global_pose(_id["Arm_R"]).origin)
	var still := place.basis.orthonormalized()
	_spin(skel, _id["Spine"], still.inverse() * Basis(Quaternion.IDENTITY.slerp(Quaternion(line.normalized(), level.x), share)) * still)
	var mid: Vector3 = place * ((skel.get_bone_global_pose(_id["Arm_L"]).origin + skel.get_bone_global_pose(_id["Arm_R"]).origin) * 0.5)
	var seen: Vector3 = level.inverse() * (mid - lens.global_position)
	_hips_to(skel, turned.origin + level * (seen.clamp(SHOULDERS_FROM, SHOULDERS_TO) - seen) * share)
	for i in range(2):
		var s: String = ["L", "R"][i]
		var wrist: Quaternion = skel.get_bone_pose_rotation(_id["Hand_" + s])
		_leg(skel, {"hip": _id["Arm_" + s], "knee": _id["Elbow_" + s], "foot": _id["Hand_" + s]}, hands[i], Basis.IDENTITY)
		skel.set_bone_pose_rotation(_id["Hand_" + s], wrist)

func _local_turn(skel: Skeleton3D, bone: int, world: Basis) -> Quaternion:
	var p: int = skel.get_bone_parent(bone)
	var over: Basis = skel.global_basis.orthonormalized() * (skel.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis.IDENTITY)
	return (over.inverse() * world).get_rotation_quaternion()

func _hips_to(skel: Skeleton3D, world: Vector3) -> void:
	var p: int = skel.get_bone_parent(_id["Hips"])
	var over: Transform3D = skel.global_transform * (skel.get_bone_global_pose(p) if p >= 0 else Transform3D.IDENTITY)
	skel.set_bone_pose_position(_id["Hips"], over.affine_inverse() * world)

# Only his eyes know how long his arm is: what it cannot reach it grows by, both halves alike. The hips could not help, they are out of the picture.
func _grow(skel: Skeleton3D, upper: int, lower: int, times: float) -> void:
	for bone: int in [upper, lower]:
		var now: Vector3 = skel.get_bone_pose_position(bone)
		var most: float = skel.get_bone_rest(bone).origin.length() * _tune("eyes_long_arm", 3.0)
		skel.set_bone_pose_position(bone, now * minf(times, maxf(1.0, most / maxf(now.length(), 0.001))))

# Who borrows these drawings wears the add-on's springs (skirt, hair), made for a calm walk: thrown up, turned over or dashing their ends stayed behind so
# far that the skirt hung over his head. Most of the way of the hips is given to the ends as well; the rest still streams.
var springs: Node = null
var _hips_was := Transform3D.IDENTITY
var _hips_known: bool = false

func _carry_cloth(skel: Skeleton3D) -> void:
	var now: Transform3D = (skel.global_transform * skel.get_bone_global_pose(_id["Hips"])).orthonormalized()
	if _hips_known:
		var way: Transform3D = now * _hips_was.affine_inverse()
		var share: float = _tune("borrowed_cloth", 0.72)
		for chain in springs.spring_bones_internal:
			for tip in chain.verlets:
				tip.current_tail = (tip.current_tail as Vector3).lerp(way * (tip.current_tail as Vector3), share)
				tip.prev_tail = (tip.prev_tail as Vector3).lerp(way * (tip.prev_tail as Vector3), share)
	_hips_was = now
	_hips_known = true

# --- The last hand's breadth: the clip strikes the air in front of him, the rival stands a little higher, lower or beside it. Over the two drawings
# before the one that lands the arm goes to the nearest spot of the rival's body, stays there while the blow is held and goes back into the clip.
var _mark: Skeleton3D = null       # whose body
var _mark_clip: String = ""
var _mark_by := Vector3.ZERO       # how far the fist is taken out of the drawing, in the world
var _mark_done: bool = false       # it has landed: the way stays as it was then

# `spot`: asks for the exact place (face_hits.gd), {} = the nearest skin.
func aim_fist(at: Node3D, clip: String, spot: Callable = Callable()) -> void:
	_mark = null
	_mark_spot = spot
	_mark_on = Vector3.ZERO
	_mark_clip = clip.trim_suffix("_fpp")
	_mark_done = false
	_mark_by = Vector3.ZERO
	if at == null:
		return
	for s in at.find_children("*", "Skeleton3D", true, false):
		if (s as Skeleton3D).find_bone("Chest") >= 0 and (s as Skeleton3D).is_visible_in_tree():
			_mark = s
			return

func fist_landed() -> void:
	_mark_now = true

var _mark_now: bool = false
var _mark_spot := Callable()
var _mark_on := Vector3.ZERO       # where the way ended when it landed: the fist goes on with the face from there, a hand's breadth at most
const FOLLOW_M: float = 0.16
const EYES_WAY_M: float = 1.6      # first person: the arm alone goes the way that arm and hips go together
var _mark_exact: bool = false

func _touch(skel: Skeleton3D) -> void:
	if _mark_clip == "" or _clip.trim_suffix("_fpp") != _mark_clip or (_mark != null and not is_instance_valid(_mark)):
		return
	var limb: String = str(_meta("limb", ""))
	if limb == "":
		return
	var from_contact: float = _at * 24.0 - float(_meta("contact", 2))
	var w: float = smoothstep(-2.4, 0.0, from_contact) if from_contact <= 0.0 else 1.0 - smoothstep(3.0, 7.0, from_contact)
	if w <= 0.001:
		return
	var elbow: bool = limb.begins_with("Elbow")
	var side: String = limb[6] if elbow else limb[5]
	var kick: bool = limb.begins_with("Foot")
	if not _mark_done and _mark != null:
		var fist: Vector3 = Touch.tip(skel, limb)
		var near: Dictionary = Touch.nearest(_mark, fist)
		if _clip.begins_with("w_") and skel.has_node("WeaponMode"): # the edge has to find it, not the hand
			near["gap"] = INF
			for point: Vector3 in skel.get_node("WeaponMode").cutting(limb[5]):
				var at_edge: Dictionary = Touch.nearest(_mark, point)
				if float(at_edge["gap"]) < float(near["gap"]):
					near = at_edge
					fist = point
		var way: Vector3 = (near["at"] as Vector3) - fist
		way += way.normalized() * 0.02 if float(near["gap"]) > 0.0 else Vector3.ZERO
		var exact: Dictionary = _mark_spot.call(_mark, limb) if _mark_spot.is_valid() else {}
		_mark_exact = not exact.is_empty()
		if _mark_exact: # a little into it, the way the blow goes
			way = (exact["at"] as Vector3) - (exact["out"] as Vector3) * 0.012 - fist
			_mark_by = way.limit_length(_tune("face_arm_m", 0.75) if not eyes else EYES_WAY_M)
			if _mark_now or (from_contact > 0.2 and _mark_on == Vector3.ZERO):
				_mark_on = _mark_by
			elif _mark_on != Vector3.ZERO:
				_mark_by = _mark_on + (_mark_by - _mark_on).limit_length(FOLLOW_M)
				_mark_done = from_contact > 1.2 and float(host.get("hitstop_timer") if host != null and is_instance_valid(host) else 0.0) <= 0.0
		else:
			_mark_by = way.limit_length(_tune("hit_arm_m", 0.6) if not eyes else EYES_WAY_M)
			if _mark_now or from_contact > 0.2:
				_mark_done = true
	_mark_now = false
	if _mark_by.length() < 0.005:
		return
	var by: Vector3 = (skel.global_basis.inverse() if _mark_exact else skel.global_basis.orthonormalized().inverse()) * _mark_by * w
	var soles: Array[Transform3D] = []
	if _mark_exact and not eyes: # up to a face goes the whole man: the hips rise and lean in, the feet stay where they are
		for f in _feet:
			soles.append(skel.get_bone_global_pose(f["foot"]))
	if elbow: # the whole body goes in behind it
		if not eyes:
			skel.set_bone_pose_position(_id["Hips"], skel.get_bone_pose_position(_id["Hips"]) + by)
			_keep_soles(skel, soles)
		else:
			_elbow_to(skel, side, by)
		return
	if not soles.is_empty():
		var rise := Vector3(0.0, clampf(by.y * 0.5, -0.12, 0.26), 0.0)
		skel.set_bone_pose_position(_id["Hips"], skel.get_bone_pose_position(_id["Hips"]) + rise)
		by -= rise
	if kick: # the leg finds him like an arm does; what it cannot reach the hips give
		var foot: Dictionary = _feet[0 if side == "L" else 1]
		var hip: Vector3 = skel.get_bone_global_pose(foot["hip"]).origin
		var sole: Transform3D = skel.get_bone_global_pose(foot["foot"])
		var leg: float = hip.distance_to(skel.get_bone_global_pose(foot["knee"]).origin) + skel.get_bone_global_pose(foot["knee"]).origin.distance_to(sole.origin)
		var far: float = (sole.origin + by).distance_to(hip) - leg * 0.985
		if far > 0.0 and not eyes:
			skel.set_bone_pose_position(_id["Hips"], skel.get_bone_pose_position(_id["Hips"]) + (sole.origin + by - hip).normalized() * minf(far, 0.36))
		_leg(skel, foot, sole.origin + by, sole.basis.orthonormalized())
		return
	var hands: Array = [side]
	var other: String = "L" if side == "R" else "R"
	var a: Vector3 = skel.get_bone_global_pose(_id["Hand_" + side]).origin
	var b: Vector3 = skel.get_bone_global_pose(_id["Hand_" + other]).origin
	if a.distance_to(b) < 0.24: # both hands in one hammer
		hands.append(other)
	# What the arm alone cannot reach the shoulders give: the hips go along by the rest.
	var root: Vector3 = skel.get_bone_global_pose(_id["Arm_" + side]).origin
	var long: float = root.distance_to(skel.get_bone_global_pose(_id["Elbow_" + side]).origin) + skel.get_bone_global_pose(_id["Elbow_" + side]).origin.distance_to(a)
	var over: float = (a + by).distance_to(root) - long * 0.985
	var goals: Dictionary = {}
	var knuckles: Dictionary = {}
	for h in hands:
		goals[h] = skel.get_bone_global_pose(_id["Hand_" + h])
		knuckles[h] = skel.global_transform.affine_inverse() * Touch.fist(skel, h)
	if over > 0.0 and not eyes:
		var give: Vector3 = ((a + by) - root).normalized() * minf(over, 0.52 if _mark_exact else 0.36)
		skel.set_bone_pose_position(_id["Hips"], skel.get_bone_pose_position(_id["Hips"]) + give)
	_keep_soles(skel, soles)
	for h in hands:
		var bone: int = _id["Hand_" + h]
		var wrist: Quaternion = skel.get_bone_pose_rotation(bone) # the hand stays as it sits on the forearm: no broken wrist
		var goal: Vector3 = (goals[h] as Transform3D).origin + by
		var point: Vector3 = (knuckles[h] if _mark_exact else skel.global_transform.affine_inverse() * Touch.fist(skel, h)) + by # the knuckles, not the wrist, have to arrive
		for _k in range(3):
			_leg(skel, {"hip": _id["Arm_" + h], "knee": _id["Elbow_" + h], "foot": bone}, goal, Basis.IDENTITY)
			skel.set_bone_pose_rotation(bone, wrist)
			goal += point - skel.global_transform.affine_inverse() * Touch.fist(skel, h)

# Is it a leg that strikes now?
func kicks() -> bool:
	var clip: String = str(ap.assigned_animation) if ap != null and is_instance_valid(ap) else ""
	return clip.begins_with("knee_him") or clip.begins_with("dive_off") or (clip != "" and ap.has_animation(clip) and str(ap.get_animation(clip).get_meta("limb", "")).begins_with("Foot"))

# First person, the elbow: the upper arm goes there, the forearm stays as it lies across the picture.
func _elbow_to(skel: Skeleton3D, side: String, by: Vector3) -> void:
	var arm: int = _id["Arm_" + side]
	var bone: int = _id["Elbow_" + side]
	var root: Vector3 = skel.get_bone_global_pose(arm).origin
	var now: Transform3D = skel.get_bone_global_pose(bone)
	var to: Vector3 = now.origin + by - root
	if to.length() < 0.05:
		return
	var lies: Basis = now.basis.orthonormalized()
	_spin(skel, arm, Basis(Quaternion((now.origin - root).normalized(), to.normalized())))
	skel.set_bone_pose_position(bone, skel.get_bone_pose_position(bone) * clampf(to.length() / maxf(now.origin.distance_to(root), 0.01), 1.0, 4.0))
	_spin(skel, bone, lies * skel.get_bone_global_pose(bone).basis.orthonormalized().inverse())

# The hand that catches a blow at the wrist (gesture_combat.gd): it is there on the first drawing of the clip, goes along with the pushed arm and lets go.
var _catch_side: String = ""
var _catch_spot := Callable()
var _catch_clip: String = ""
var _catch_by := Vector3.ZERO

func catch_wrist(clip: String, side: String, spot: Callable) -> void:
	_catch_clip = clip.trim_suffix("_fpp")
	_catch_side = side
	_catch_spot = spot
	_catch_by = Vector3.ZERO

func _catch(skel: Skeleton3D) -> void:
	if _catch_clip == "":
		return
	if _clip.trim_suffix("_fpp") != _catch_clip:
		_catch_clip = ""
		return
	var w: float = 1.0 - smoothstep(1.2, 3.0, _at * 24.0)
	if w <= 0.001:
		return
	var at: Variant = _catch_spot.call()
	if at is Vector3:
		_catch_by = ((at as Vector3) - Touch.fist(skel, _catch_side)).limit_length(0.9)
	_hand_to(skel, _catch_side, skel.global_basis.inverse() * _catch_by * w, 0.4)

# One hand is taken so far out of its drawing (skeleton space); what the arm cannot reach the hips give, `give` at most.
func _hand_to(skel: Skeleton3D, side: String, by: Vector3, give: float) -> void:
	var hand: int = _id["Hand_" + side]
	var a: Vector3 = skel.get_bone_global_pose(hand).origin
	var root: Vector3 = skel.get_bone_global_pose(_id["Arm_" + side]).origin
	var elbow: Vector3 = skel.get_bone_global_pose(_id["Elbow_" + side]).origin
	var over: float = (a + by).distance_to(root) - (root.distance_to(elbow) + elbow.distance_to(a)) * 0.985
	var point: Vector3 = skel.global_transform.affine_inverse() * Touch.fist(skel, side) + by
	if over > 0.0 and not eyes:
		var soles: Array[Transform3D] = []
		for f in _feet:
			soles.append(skel.get_bone_global_pose(f["foot"]))
		skel.set_bone_pose_position(_id["Hips"], skel.get_bone_pose_position(_id["Hips"]) + ((a + by) - root).normalized() * minf(over, give))
		_keep_soles(skel, soles)
	var wrist: Quaternion = skel.get_bone_pose_rotation(hand)
	var goal: Vector3 = a + by
	for _k in range(3):
		_leg(skel, {"hip": _id["Arm_" + side], "knee": _id["Elbow_" + side], "foot": hand}, goal, Basis.IDENTITY)
		skel.set_bone_pose_rotation(hand, wrist)
		goal += point - skel.global_transform.affine_inverse() * Touch.fist(skel, side)

# Hands that hold somebody (close_fight.gd), clip or no clip, until they let go. {"L" / "R": asks for the place in the world}
var _grips: Dictionary = {}
var _grips_on: bool = false
var _grip_w: float = 0.0

func grip(spots: Dictionary) -> void:
	_grips = spots
	_grips_on = true

func let_go() -> void:
	_grips_on = false

func _hold_on(skel: Skeleton3D, delta: float) -> void:
	if _grips.is_empty():
		return
	_grip_w = move_toward(_grip_w, 1.0 if _grips_on else 0.0, delta / 0.08)
	if _grip_w <= 0.0:
		if not _grips_on:
			_grips = {}
		return
	for side: String in _grips:
		var at: Variant = (_grips[side] as Callable).call()
		if at is Vector3:
			var by: Vector3 = ((at as Vector3) - Touch.fist(skel, side)).limit_length(0.7)
			_hand_to(skel, side, skel.global_basis.inverse() * by * smoothstep(0.0, 1.0, _grip_w), 0.12)

func _keep_soles(skel: Skeleton3D, soles: Array[Transform3D]) -> void:
	for k in range(soles.size()):
		_leg(skel, _feet[k], soles[k].origin, soles[k].basis.orthonormalized())

func _loops(clip: String) -> bool:
	return ap.get_animation(clip).loop_mode != Animation.LOOP_NONE

# The fist's way through its drawings; on the drawing that lands it leaves a stroke.
func _trace(skel: Skeleton3D, fresh: bool) -> void:
	if fresh:
		_path.clear()
		_stroke = false
	var limb: String = str(_meta("limb", ""))
	if limb == "" or not _id.has(limb):
		return
	var at_body: Vector3 = host.global_position if host != null and is_instance_valid(host) else skel.global_position
	var hand: Transform3D = skel.global_transform * skel.get_bone_global_pose(_id[limb])
	if _path.size() > 1 and _clock - _path_at < DRAW * 0.8: # the last point is on its way, two before it are a drawing apart each
		_path[-1] = hand.origin - at_body
	else:
		_path.append(hand.origin - at_body)
		_path_at = _clock
	if _stroke or _path.size() < 3 or absf(_at * 24.0 - float(_meta("contact", -9))) > 0.3:
		return
	_stroke = true
	if _smear == null:
		_smear = (load("res://target_smear.gd") as GDScript).new()
		skel.add_child(_smear)
	var width: float = _tune("target_smear_width", 0.26) * 0.62 * _tune("target_smear", 1.0)
	if width > 0.01:
		var back: Vector3 = skel.global_transform * skel.get_bone_global_pose(_id["Chest"]).origin
		_smear.draw_stroke(_path[-3] + at_body, _path[-2] + at_body, _path[-1] + at_body, back, width, accent)

# What the game asks for beside the clip follows in drawings too.
func _ease_extras(drawings: float) -> void: # how many of 24 a second have gone by
	_turned = move_toward(_turned, legs_turn, 0.24 * drawings)
	_sunk = lerpf(_sunk, sink, 1.0 - pow(0.65, drawings))
	var want := Vector2.ZERO
	var skel: Skeleton3D = get_skeleton()
	if aim is Vector3:
		var head: Vector3 = skel.global_transform * skel.get_bone_global_pose(_id["Head"]).origin
		var to: Vector3 = skel.global_basis.orthonormalized().inverse() * ((aim as Vector3) - head)
		var flat: float = Vector2(to.dot(_side), to.dot(_front)).length()
		if flat > 0.3:
			want = Vector2(clampf(atan2(to.dot(_side), to.dot(_front)), -1.15, 1.15), clampf(atan2(to.y, flat), -0.6, 0.6))
	want *= float(_meta("face", 1.0)) * _tune("target_face_rival", 1.0)
	_look = _look.lerp(want, 1.0 - pow(0.6, drawings))

func _spin(skel: Skeleton3D, bone: int, by: Basis) -> void:
	var p: int = skel.get_bone_parent(bone)
	var over: Basis = skel.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis.IDENTITY
	skel.set_bone_pose_rotation(bone, (over.inverse() * by * skel.get_bone_global_pose(bone).basis.orthonormalized()).get_rotation_quaternion())

func _turn_to_rival(skel: Skeleton3D) -> void:
	if _look.length_squared() < 0.0004:
		return
	var way: float = signf(Vector3.UP.cross(_front).dot(_side)) # a positive turn about up brings the face to the L side or away from it
	var free: float = 1.0 # a head that is already turned far has only the rest of the way left
	for part in [["ChestLow", 0.12], ["Chest", 0.14], ["Neck", 0.3], ["Head", 0.44]]:
		if part[0] == "Neck":
			var chest: Basis = skel.get_bone_global_pose(_id["Chest"]).basis.orthonormalized() * _rest_chest
			var head: Basis = skel.get_bone_global_pose(_id["Head"]).basis.orthonormalized() * _rest_head
			var now: float = Limits.twist_deg((chest.inverse() * head).get_rotation_quaternion(), Vector3.UP)
			var more: float = rad_to_deg(_look.x * 0.74 * way)
			if absf(more) > 1.0:
				free = clampf((clampf(now + more, -HEAD_MAX, HEAD_MAX) - now) / more, 0.0, 1.0)
		if int(_id[part[0]]) >= 0:
			var share: float = float(part[1]) * free
			var yaw := Basis(Vector3.UP, _look.x * share * way)
			var pitch := Basis((yaw * _side).normalized(), -_look.y * share * signf(_side.cross(_front).dot(Vector3.DOWN)))
			_spin(skel, _id[part[0]], pitch * yaw)
	# Looking up or down may not break the neck either: what is too much goes back.
	var under: Basis = skel.get_bone_global_pose(_id["Chest"]).basis.orthonormalized() * _rest_chest
	var over: Basis = skel.get_bone_global_pose(_id["Head"]).basis.orthonormalized() * _rest_head
	var up_now: Vector3 = over * Vector3.UP
	var lean: float = (under * Vector3.UP).angle_to(up_now)
	var most: float = deg_to_rad(float(Limits.MAX["neck"]) - 2.0)
	if lean > most:
		_spin(skel, _id["Head"], Basis(up_now.cross(under * Vector3.UP).normalized(), lean - most))

# The pelvis goes with the way he runs, the spine gives it back, so chest and arms stay with the rival.
func _turn_legs(skel: Skeleton3D) -> void:
	_spin(skel, _id["Hips"], Basis(Vector3.UP, _turned))
	for part in [["Spine", 0.25], ["ChestLow", 0.3], ["Chest", 0.3]]:
		if int(_id[part[0]]) >= 0:
			_spin(skel, _id[part[0]], Basis(Vector3.UP, -_turned * float(part[1])))

func _stand(skel: Skeleton3D, delta: float) -> void:
	var place: Transform3D = skel.global_transform
	var planted: float = float(_meta("feet", 0.0)) * _tune("target_feet", 1.0)
	var speed: float = 0.0
	if host is CharacterBody3D:
		speed = Vector2((host as CharacterBody3D).velocity.x, (host as CharacterBody3D).velocity.z).length()
		if not (host as CharacterBody3D).is_on_floor():
			planted = 0.0
	var lifted: float = _tune("target_step_lift", 0.09)
	if wall is Plane:
		_on_the_wall(skel, place)
		return
	for k in range(2):
		var f: Dictionary = _feet[k]
		var pose: Transform3D = skel.get_bone_global_pose(f["foot"])
		var goal: Vector3 = place * pose.origin
		var where: Vector3 = goal
		if planted > 0.05 and speed < 1.2:
			if not bool(f["held"]):
				f["held"] = true
				f["from"] = f["last"] if (f["last"] as Vector3) != Vector3.ZERO and (f["last"] as Vector3).distance_to(goal) < 1.6 else goal
				f["spot"] = goal
				f["t"] = 0.0
				var far: float = (f["from"] as Vector3).distance_to(goal)
				f["dur"] = clampf(far * 0.5, 0.0, 0.24) + (0.05 if k == 1 and far > 0.2 else 0.0)
			elif float(f["t"]) >= float(f["dur"]) and (f["spot"] as Vector3).distance_to(goal) > lerpf(0.30, 0.14, planted):
				f["from"] = f["spot"] # the body has turned or drifted away from it: a step
				f["spot"] = goal
				f["t"] = 0.0
				f["dur"] = 0.18
			f["t"] = float(f["t"]) + delta
			if float(f["t"]) < float(f["dur"]):
				var u: float = floorf(float(f["t"]) / Motion.step() + 1.0) * Motion.step() / float(f["dur"])
				var way: float = smoothstep(0.0, 1.0, u)
				f["spot"] = (f["spot"] as Vector3).lerp(goal, 0.5) # the body may still be moving
				where = (f["from"] as Vector3).lerp(f["spot"], way)
				where.y = maxf(where.y, goal.y) + sin(clampf(u, 0.0, 1.0) * PI) * minf(lifted, (f["from"] as Vector3).distance_to(f["spot"]) * 0.5)
			else:
				where = f["spot"]
				where.y = goal.y
		else:
			f["held"] = false
			if _dur > 0.0 and _clock <= _dur + DRAW: # out of the last move: over the floor, not through it
				var melt: float = clampf(_clock / maxf(_dur, 0.001), 0.0, 1.0)
				where.y += sin(melt * PI) * lifted * 0.5
			where.y = maxf(where.y, place.origin.y + 0.10 * place.basis.get_scale().y) if host == null or not (host is CharacterBody3D) or (host as CharacterBody3D).is_on_floor() else where.y
		f["last"] = where
		if where.distance_squared_to(goal) > 1.0e-6 or _sunk > 0.001:
			_leg(skel, f, place.affine_inverse() * where, pose.basis)

# Running on a wall: what the drawing has as height over the floor is the distance from the stone.
func _on_the_wall(skel: Skeleton3D, place: Transform3D) -> void:
	var stone: Plane = wall
	for f in _feet:
		var pose: Transform3D = skel.get_bone_global_pose(f["foot"])
		var goal: Vector3 = place * pose.origin
		var want: float = 0.11 + maxf(0.0, pose.origin.y - 0.16) * 0.75
		var where: Vector3 = goal + stone.normal * (want - stone.distance_to(goal))
		f["held"] = false
		f["last"] = where
		# The sole turns to the stone, half of the way: the ankle has to be able to.
		var up: Vector3 = place.basis.orthonormalized().inverse() * stone.normal
		var sole: Basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, up), 0.55)) * pose.basis.orthonormalized()
		_leg(skel, f, place.affine_inverse() * where, sole)

# Two bones to a new ankle; the knee keeps the side the drawing gave it, the foot its angle to the floor.
func _leg(skel: Skeleton3D, f: Dictionary, ankle: Vector3, foot: Basis) -> void:
	var a: Vector3 = skel.get_bone_global_pose(f["hip"]).origin
	var b: Vector3 = skel.get_bone_global_pose(f["knee"]).origin
	var c: Vector3 = skel.get_bone_global_pose(f["foot"]).origin
	var l1: float = a.distance_to(b)
	var l2: float = b.distance_to(c)
	var to: Vector3 = ankle - a
	if eyes and to.length() > (l1 + l2) * 0.985:
		_grow(skel, f["knee"], f["foot"], to.length() / ((l1 + l2) * 0.985))
		b = skel.get_bone_global_pose(f["knee"]).origin
		c = skel.get_bone_global_pose(f["foot"]).origin
		l1 = a.distance_to(b)
		l2 = b.distance_to(c)
	var d: float = clampf(to.length(), absf(l1 - l2) + 0.05, (l1 + l2) * 0.995)
	var u: Vector3 = to.normalized()
	var pole: Vector3 = b - a - (c - a).normalized() * (b - a).dot((c - a).normalized())
	pole = pole if pole.length() > 0.01 else _front
	pole = (pole - u * pole.dot(u)).normalized()
	var along: float = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var knee: Vector3 = a + u * along + pole * sqrt(maxf(l1 * l1 - along * along, 0.0))
	_spin(skel, f["hip"], Basis(Quaternion((b - a).normalized(), (knee - a).normalized())))
	var c2: Vector3 = skel.get_bone_global_pose(f["foot"]).origin
	_spin(skel, f["knee"], Basis(Quaternion((c2 - knee).normalized(), (a + u * d - knee).normalized())))
	var over: Basis = skel.get_bone_global_pose(f["knee"]).basis.orthonormalized()
	skel.set_bone_pose_rotation(f["foot"], (over.inverse() * foot.orthonormalized()).get_rotation_quaternion())

func _hands(skel: Skeleton3D, delta: float) -> void:
	var names: Array = shapes
	if names.is_empty():
		var word: String = str(_meta("hands", "fist"))
		names = [word, word]
		for row in _meta("hands_at", []):
			if _at * 24.0 >= float(row[0]) - 0.01:
				names = [row[1], row[2]]
	var quick: float = minf(1.0, delta * 22.0)
	for h in range(2):
		var want: Array = SHAPES.get(names[h], SHAPES["fist"])
		for f in range(5):
			_curl[h][f] = lerpf(_curl[h][f], want[f], quick)
	for j in _finger:
		skel.set_bone_pose_rotation(j[0], (j[1] as Quaternion) * Quaternion(j[2], deg_to_rad(j[3]) * float(_curl[j[5]][j[4]])))
