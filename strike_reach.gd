extends RefCounted

# A blow lands where the fist is. How far each drawing really reaches is measured on the fighter himself; a short step brings him to that distance while he
# winds up, his arm finds the last hand's breadth (target_body.gd), and a rival farther off is missed.
const Touch := preload("res://body_touch.gd")
const SKIN_M: float = 0.02        # the middle of a body to its front, less what the look at the rival and a bent back take from the arm
const BODIES_M: float = 0.98      # two bodies stand no nearer than this
const FIXED: Dictionary = {"hit_step_light_m": 1.4, "hit_step_swipe_m": 1.9, "hit_step_heavy_m": 2.3, "hit_back_m": 0.35, "hit_slack_m": 0.22, "hit_turn_deg": 50.0} # linked matches
const HIGH_M: float = 1.25        # a rival this far over or under him is not in front of his fist

var target: Node3D = null
var want: float = 1.1             # metres between the two when it lands
var left: float = 0.0             # of the step
var landing: bool = false
var still: bool = false

static func value(p: Node, key: String) -> float:
	return float(FIXED[key]) if p.pvp_rules else p.tune_f(key, float(FIXED[key]))

# Metres from the middle of his body to the front of the fist (or the foot) on the drawing that lands. Measured once per clip and model.
static func reach(p: Node, clip: String, contact: float) -> float:
	var model: Node = p.custom_model_root
	var ap: AnimationPlayer = p.active_anim_player
	var skel: Skeleton3D = p.active_skeleton
	if model == null or ap == null or skel == null or not ap.has_animation(clip):
		return 0.9
	var known: Dictionary = model.get_meta("fist_reach", {})
	if known.has(clip):
		return known[clip]
	if ap.get_animation(clip).has_meta("reach"): # a blow that was drawn anew keeps the reach it had
		known[clip] = float(ap.get_animation(clip).get_meta("reach"))
		model.set_meta("fist_reach", known)
		return known[clip]
	var was: String = ap.current_animation
	var at: float = ap.current_animation_position if was != "" else 0.0
	ap.play(clip)
	ap.seek(contact, true)
	var ahead: Vector3 = -p.visual_root.global_basis.z.normalized()
	var best: float = 0.55
	var limb: String = str(ap.get_animation(clip).get_meta("limb", ""))
	for l in ([limb] if limb != "" else ["Hand_L", "Hand_R"]):
		if skel.find_bone(l) >= 0:
			best = maxf(best, (Touch.tip(skel, l) - p.global_position).dot(ahead))
	if clip.begins_with("w_"): # the blade goes on where the hand ends
		best += float(p.stats.get("blade_m", 0.0))
	if was != "" and ap.has_animation(was):
		ap.play(was)
		ap.seek(at, true)
	known[clip] = best
	model.set_meta("fist_reach", known)
	return best

static func step_of(p: Node, kind: String) -> float:
	var own: float = float(p.stats["reach"]) / 5.2 if not p.stats.is_empty() else 1.0
	return value(p, {"light": "hit_step_light_m", "swipe": "hit_step_swipe_m"}.get(kind, "hit_step_heavy_m")) * own

# The farthest a blow of this kind lands from, step and arm together.
static func range_of(p: Node, kind: String, clip: String = "jab_l") -> float:
	return step_of(p, kind) + maxf(BODIES_M, reach(p, clip, 0.0834) + SKIN_M) + value(p, "hit_slack_m") * 0.5

func plan(p: Node, rivals: Array, clip: String, contact: float, kind: String) -> void:
	want = maxf(BODIES_M, reach(p, clip, contact) + SKIN_M)
	left = step_of(p, kind) if kind != "still" else 0.0
	target = null
	landing = false
	still = kind == "still" # a blast is thrown from where he stands
	var ahead: Vector3 = -p.visual_root.global_basis.z
	var best: float = INF
	for r in rivals:
		if not is_instance_valid(r) or not (r is Node3D):
			continue
		var to: Vector3 = (r as Node3D).global_position - p.global_position
		var flat: float = Vector2(to.x, to.z).length()
		var locked: bool = p.is_locked_on and p.lock_target == r
		var off: float = absf(Vector2(ahead.x, ahead.z).angle_to(Vector2(to.x, to.z))) if flat > 0.3 else 0.0
		if not locked and off > deg_to_rad(value(p, "hit_turn_deg")):
			continue
		var score: float = flat - (100.0 if locked else 0.0)
		if score < best:
			best = score
			target = r
	if target != null and not still:
		var gap: float = _gap(p)
		landing = gap <= want + left + value(p, "hit_slack_m") * 0.5 and absf(target.global_position.y - p.global_position.y) <= HIGH_M + 0.8
	if not landing: # out of reach: a short step into the air, seen to be short
		left = minf(left, 0.6)

func _gap(p: Node) -> float:
	return Vector2(target.global_position.x - p.global_position.x, target.global_position.z - p.global_position.z).length()

# Which way he strikes: at the rival he aims at, else straight ahead.
func way(p: Node) -> Vector3:
	var flat: Vector3 = ((target.global_position - p.global_position) if target != null and is_instance_valid(target) else -p.visual_root.global_basis.z) * Vector3(1.0, 0.0, 1.0)
	return flat.normalized() if flat.length() > 0.05 else -p.visual_root.global_basis.z

# The step, once a physics tick while he winds up: what is missing, spread over the time that is left.
func drive(p: Node, remaining: float, delta: float, flying: Vector3 = Vector3.ZERO) -> void:
	var ahead: Vector3 = way(p)
	var need: float = left
	if target != null and is_instance_valid(target):
		need = _gap(p) - want
		if need < 0.0:
			need = maxf(need, -value(p, "hit_back_m"))
	need = minf(need, left) if not still else 0.0
	var speed: float = need / maxf(remaining, delta)
	left -= maxf(0.0, speed * delta)
	p.velocity.x = ahead.x * speed
	p.velocity.z = ahead.z * speed
	if target != null and is_instance_valid(target) and not p.is_on_floor() and not still:
		var up: float = target.global_position.y - p.global_position.y
		if absf(up) < HIGH_M + 0.8:
			p.velocity.y = clampf(up / maxf(remaining, delta), -9.0, 9.0) + flying.y # `flying`: how fast a thrown rival goes himself

# Tests and scripted scenes let a blow land without the time for its step: the step at once.
func finish(p: Node) -> void:
	if target != null and is_instance_valid(target) and not still:
		p.global_position += way(p) * clampf(_gap(p) - want, -value(p, "hit_back_m"), left)
		left = 0.0

# Does it land on this one? Only what the arm can touch from where he stands now.
func lands_on(p: Node, r: Node3D) -> bool:
	var to: Vector3 = r.global_position - p.global_position
	var flat := Vector2(to.x, to.z)
	if flat.length() > want + value(p, "hit_slack_m") or absf(to.y) > HIGH_M:
		return false
	if flat.length() < 0.5:
		return true
	var ahead: Vector3 = way(p) if target == r else -p.visual_root.global_basis.z
	return Vector2(ahead.x, ahead.z).normalized().dot(flat.normalized()) > 0.5
