extends RefCounted

# Where on a face a fist lands, and what the blow does to that face (switch "new_hits", solo fights only). Which spot belongs to which blow stands in SPOT;
# target_body.gd brings the fist there, target_face.gd bends cheek and jaw, target_flinch.gd throws the head round, target_ki.gd starts it.
const SPOT: Dictionary = {"jab_l": "cheek", "cross_r": "cheek", "slash_side": "cheek", "launch": "chin", "uppercut_launch": "chin", "slash_up": "chin", "hook_heavy": "jaw", "slash_down": "jaw",
	"feint_snap": "cheek", "feint_spin": "cheek", "feint_spin_b": "cheek", "parry_riposte": "jaw", "parry_answer": "jaw", "parry_answer_b": "jaw", "parry_leg": "jaw", "parry_leg_b": "jaw", "rise": "chin", "air_1": "cheek", "air_2": "jaw"}
# From the head bone, in Varkhen's own size (his neck stands 1.509 high): [to the struck side, up, ahead]
const AT: Dictionary = {"cheek": Vector3(0.056, 0.014, 0.080), "jaw": Vector3(0.052, -0.022, 0.072), "chin": Vector3(0.0, -0.046, 0.086)}
const NECK_M: float = 1.509
const STRONG: Array[String] = ["hook_heavy", "slash_down", "feint_spin", "feint_spin_b", "parry_riposte", "parry_answer", "parry_answer_b", "parry_leg", "parry_leg_b"] # these bend the jaw too

static func on(p: Node) -> bool:
	return p != null and not p.pvp_rules and p.data_store != null and p.tune_bool("new_hits", true)

# The game's name of the blow without its first-person variant; "" for a blade, that one still looks for the body.
static func blow_of(clip: String) -> String:
	return "" if clip.begins_with("w_") else clip.trim_suffix("_fpp")

static func strong(clip: String) -> bool:
	return STRONG.has(blow_of(clip))

# +1 = the struck man's own left cheek, -1 his right, 0 from below. The rig's Arm_L is the arm on his right (see target_moves.gd _way), the bones of the
# face are named as he is: a blow of Hand_L comes from the striker's right and meets the left cheek of the man before him. Out of a spin the elbow comes
# round the other way.
static func side_of(clip: String, limb: String) -> int:
	if str(SPOT.get(blow_of(clip), "")) == "chin":
		return 0
	var side: int = 1 if limb.ends_with("L") else -1
	return -side if blow_of(clip).begins_with("feint_spin") else side

static func skeleton_of(who: Node) -> Skeleton3D:
	if who == null or not is_instance_valid(who):
		return null
	for s in who.find_children("*", "Skeleton3D", true, false):
		if (s as Skeleton3D).find_bone("Head") >= 0 and (s as Skeleton3D).is_visible_in_tree():
			return s
	return null

# The axes of a head in the world: x = his own left, y = up, z = where the face looks.
static func axes(skel: Skeleton3D) -> Transform3D:
	var b: int = skel.find_bone("Head")
	var pose: Transform3D = skel.global_transform * skel.get_bone_global_pose(b)
	return Transform3D(pose.basis.orthonormalized() * skel.get_bone_global_rest(b).basis.orthonormalized().inverse(), pose.origin)

# {at, out} in the world, {} when that spot does not look at the striker: then the nearest skin has to do.
static func spot(skel: Skeleton3D, clip: String, limb: String, from: Vector3) -> Dictionary:
	var what: String = str(SPOT.get(blow_of(clip), ""))
	if what == "" or skel == null or skel.find_bone("Head") < 0:
		return {}
	var head: Transform3D = axes(skel)
	var local: Vector3 = AT[what]
	local.x *= float(side_of(clip, limb))
	var neck: int = skel.find_bone("Neck")
	var big: float = skel.global_basis.get_scale().y * (skel.get_bone_global_rest(neck).origin.y / NECK_M if neck >= 0 else 1.0)
	var away: Vector3 = (from - head.origin) * Vector3(1.0, 0.0, 1.0)
	if away.length() > 0.05 and head.basis.z.dot(away.normalized()) < 0.1:
		return {}
	return {"at": head * (local * big), "out": (head.basis * local).normalized()}

# Which way the blow pushes the head, flat: a hook goes across, a straight one mostly on.
static func push(clip: String, side: int, ahead: Vector3) -> Vector3:
	var across: float = 1.3 if strong(clip) else 0.5
	var right: Vector3 = ahead.cross(Vector3.UP).normalized() # the striker's right, where the struck man has his left cheek
	return (ahead - right * across * float(side)).normalized()
