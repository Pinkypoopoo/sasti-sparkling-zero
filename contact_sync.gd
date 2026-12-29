extends RefCounted

# Contact sync: a strike hurts on the drawing that reaches the target, not when the button goes down.
# The combat tick owns the clock. It shows wind-up drawings (24 per second) squeezed into the fighter's wind-up time, then puts
# up the contact drawing and lands the blow in the same physics tick. While "swing" is on a player, the normal stepper waits.

const DRAWINGS_PER_S: float = 24.0
const Motion := preload("res://motion.gd")
# Clip time of the drawing that reaches farthest (measured per clip; vrm_runtime_test and contact_test hold them to it).
const CONTACT: Dictionary = {"jab_l": 0.0834, "cross_r": 0.0834, "light_3": 0.25, "hook_heavy": 0.25, "uppercut_launch": 0.25,
	"slash_side": 0.2, "slash_up": 0.2167, "slash_down": 0.3, "cleave_arc": 0.25, "feint_snap": 0.25, "air_slam": 0.32, "parry_riposte": 0.1667, "seize": 0.1667, "kick": 0.1667}
# The older Void Wanderer build (demo_fighter.glb) is keyed slower.
const CONTACT_DEMO: Dictionary = {"jab_l": 0.1667, "cross_r": 0.2083, "hook_heavy": 0.375, "uppercut_launch": 0.3333, "slash_side": 0.3333,
	"slash_up": 0.25, "slash_down": 0.25, "cleave_arc": 0.2917, "feint_snap": 0.25, "air_slam": 0.32, "parry_riposte": 0.1667}

# `own` = the roster fighter's entry for this clip (json "contact" when his drawing lands at another time than the shared one).
static func contact_of(clip: String, demo: bool = false, own: Dictionary = {}) -> float:
	var key: String = clip.trim_suffix("_fpp")
	if own.has("contact"):
		return float(own["contact"])
	return float((CONTACT_DEMO if demo else CONTACT).get(key, CONTACT.get(key, 0.0834)))

# Clip time shown `t` seconds after the press: whole drawings only (or every picture, motion.gd), never the contact drawing early.
static func windup_pose(t: float, wind: float, contact: float, per_s: float = DRAWINGS_PER_S) -> float:
	var held: float = floorf(t * per_s + 1e-4) / per_s
	return clampf(contact * held / maxf(wind, 0.001), 0.0, maxf(0.0, contact - 0.816 / per_s))

static func pose(ap: AnimationPlayer, clip: String, t: float, wind: float, contact: float) -> void:
	if ap == null or not is_instance_valid(ap) or not ap.has_animation(clip):
		return
	ap.set_meta("swing", clip)
	_put(ap, clip, windup_pose(t, wind, contact, Motion.per_s if ap.get_animation(clip).has_meta("in") else DRAWINGS_PER_S))

static func strike(ap: AnimationPlayer, clip: String, contact: float) -> void:
	if ap == null or not is_instance_valid(ap):
		return
	ap.remove_meta("swing")
	if not ap.has_animation(clip):
		return
	_put(ap, clip, minf(contact, ap.get_animation(clip).length))
	# The contact drawing is held for one whole step before the follow-through.
	ap.set_meta("step_clip", clip)
	ap.set_meta("step_accum", 0.0)
	ap.set_meta("contact_frame", Engine.get_physics_frames())

static func _put(ap: AnimationPlayer, clip: String, at: float) -> void:
	if ap.current_animation != clip:
		ap.play(clip)
	if not is_equal_approx(ap.current_animation_position, at) or at == 0.0:
		ap.seek(at, true)

static func release(ap: Variant) -> void:
	if is_instance_valid(ap) and ap is AnimationPlayer and (ap as AnimationPlayer).has_meta("swing"):
		(ap as AnimationPlayer).remove_meta("swing")
