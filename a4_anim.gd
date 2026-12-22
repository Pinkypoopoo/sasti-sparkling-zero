class_name A4Anim
extends RefCounted
# A4: Guilty-Gear-style animation TECHNIQUE (no copied characters, moves or shots).
#  1. Per-clip hold: key attack clips are drawn on twos or threes (a4_hold_<clip> frames at 24 per second), never in-betweened.
#  2. Key poses: a held-time overlay exaggerates anticipation and follow-through (torso lean, coil, arm pull) on 3 normals + 1 special.
#  3. Smear: a pooled ribbon mesh drawn for one held drawing along a fast hand sweep.
#  4. Impact frame: a heavy hit freezes every pose for 1-2 frames at 24 per second (plus the existing hitstop).
#  5. Locked shadow: while a key clip holds a drawing the key-light shadow and head basis keep that drawing's values.
# Everything is a function of the HELD clip time, so a held drawing is identical on every render frame.

const BASE_FPS: float = 24.0
# The 3 normals (jab, cross, heavy hook) and 1 special (cleave). Each strike side: the arm that pulls back.
const KEYS: Dictionary = {
	"jab_l": {"side": "L"},
	"cross_r": {"side": "R"},
	"hook_heavy": {"side": "R"},
	"cleave_arc": {"side": "R"},
}
# Key poses per clip: [progress, lean (deg, + = back), coil (deg, + = wind up), pull (deg, + = arm back)]. Zero at both ends.
const POSES: Dictionary = {
	"jab_l": [[0.0, 0.0, 0.0, 0.0], [0.16, 9.0, 8.0, 12.0], [0.42, -10.0, -10.0, -9.0], [0.62, -12.0, -12.0, -12.0], [1.0, 0.0, 0.0, 0.0]],
	"cross_r": [[0.0, 0.0, 0.0, 0.0], [0.18, 13.0, 18.0, 16.0], [0.45, -14.0, -22.0, -12.0], [0.7, -18.0, -26.0, -16.0], [1.0, 0.0, 0.0, 0.0]],
	"hook_heavy": [[0.0, 0.0, 0.0, 0.0], [0.26, 14.0, 30.0, 18.0], [0.52, -6.0, -40.0, -14.0], [0.76, -10.0, -48.0, -18.0], [1.0, 0.0, 0.0, 0.0]],
	"cleave_arc": [[0.0, 0.0, 0.0, 0.0], [0.26, 22.0, 32.0, 36.0], [0.56, -20.0, -52.0, -30.0], [0.8, -26.0, -58.0, -34.0], [1.0, 0.0, 0.0, 0.0]],
}
const SMEAR_MIN_M: float = 0.22
const SMEAR_MAX_LIFE_S: float = 0.15 # hard cap whatever the slider says
const SMEAR_MAX_REACH_M: float = 0.9
const SMEAR_STALE_MS: int = 300 # a previous drawing older than this is not a sweep

# Pose freeze for impact frames: every fighter's stepper checks it.
static var freeze_until_ms: int = 0

static func key_of(clip: String) -> String:
	var c: String = clip.to_lower()
	if c.ends_with("_fpp"):
		c = c.left(c.length() - 4)
	return c if KEYS.has(c) else ""

static func hold_rate(frames: float) -> float:
	return BASE_FPS / frames if frames >= 1.0 else 0.0

static func freeze(frames: float) -> void:
	if frames > 0.0:
		freeze_until_ms = maxi(freeze_until_ms, Time.get_ticks_msec() + int(roundf(frames / BASE_FPS * 1000.0)))

static func frozen() -> bool:
	return Time.get_ticks_msec() < freeze_until_ms

# Smooth interpolation of the key table at clip progress u: (lean, coil, pull) in degrees.
static func pose_at(key: String, u: float) -> Vector3:
	if not POSES.has(key):
		return Vector3.ZERO
	var rows: Array = POSES[key]
	var uu: float = clampf(u, 0.0, 1.0)
	for i in range(rows.size() - 1):
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		if uu <= float(b[0]) + 1e-6:
			var t: float = smoothstep(0.0, 1.0, (uu - float(a[0])) / maxf(1e-4, float(b[0]) - float(a[0])))
			return Vector3(lerpf(float(a[1]), float(b[1]), t), lerpf(float(a[2]), float(b[2]), t), lerpf(float(a[3]), float(b[3]), t))
	return Vector3.ZERO

# Adds the key-pose overlay after the mixer. It reads the held clip time only, so held drawings are identical every frame.
class KeyPose extends SkeletonModifier3D:
	var ap: AnimationPlayer = null
	var data: Node = null
	var bones: Dictionary = {}

	func setup(skel: Skeleton3D) -> void:
		for n in ["Spine", "Chest", "Arm_L", "Arm_R"]:
			bones[n] = skel.find_bone(n)

	func _process_modification_with_delta(_delta: float) -> void:
		var skel: Skeleton3D = get_skeleton()
		if skel == null or ap == null or not is_instance_valid(ap) or data == null or not ap.is_playing():
			return
		var key: String = A4Anim.key_of(ap.current_animation)
		# A fighter's own clip carries its anticipation and follow-through already (Block M2): the overlay is the shared clips'.
		var amount: float = data.tuning_get("a4_key_pose", 1.0) * float(ap.get_meta("a4_overlay", 1.0))
		if key == "" or amount <= 0.0 or int(bones.get("Spine", -1)) < 0 or int(bones.get("Chest", -1)) < 0:
			return
		var u: float = ap.current_animation_position / maxf(ap.current_animation_length, 0.05)
		var p: Vector3 = A4Anim.pose_at(key, u) * amount
		if p == Vector3.ZERO:
			return
		var up: Vector3 = (skel.global_basis.inverse() * Vector3.UP).normalized()
		var right: Vector3 = skel.get_bone_global_pose(int(bones["Arm_R"])).origin - skel.get_bone_global_pose(int(bones["Arm_L"])).origin
		right = (right - up * right.dot(up)).normalized()
		var fwd: Vector3 = up.cross(right).normalized()
		var lean_axis: Vector3 = fwd.cross(up).normalized() # + angle tilts the torso back
		_rotate(skel, int(bones["Spine"]), lean_axis, deg_to_rad(p.x * 0.4))
		_rotate(skel, int(bones["Chest"]), lean_axis, deg_to_rad(p.x * 0.6))
		_rotate(skel, int(bones["Spine"]), up, deg_to_rad(p.y * 0.4))
		_rotate(skel, int(bones["Chest"]), up, deg_to_rad(p.y * 0.6))
		var arm: String = "Arm_" + str(A4Anim.KEYS[key]["side"])
		_rotate(skel, int(bones[arm]), lean_axis, deg_to_rad(p.z))

	func _rotate(skel: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
		if bone < 0 or is_zero_approx(angle):
			return
		var parent: int = skel.get_bone_parent(bone)
		var parent_basis: Basis = skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
		var global_basis_now: Basis = skel.get_bone_global_pose(bone).basis
		var wanted: Basis = Basis(axis, angle) * global_basis_now
		skel.set_bone_pose_rotation(bone, (parent_basis.inverse() * wanted).get_rotation_quaternion())

# Pooled smear ribbon: one mesh per fighter, rebuilt only on a new drawing, hidden when the next drawing lands.
class Smear extends MeshInstance3D:
	var life: float = 0.0
	var ap: AnimationPlayer = null
	var imm: ImmediateMesh = null
	var tri_count: int = 0

	func _init() -> void:
		name = "A4Smear"
		add_to_group("a4_smear")
		process_mode = Node.PROCESS_MODE_ALWAYS # sees the pause, so it can clear itself
		top_level = true
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		imm = ImmediateMesh.new()
		mesh = imm
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;\nuniform vec3 ink : source_color = vec3(0.04, 0.03, 0.06);\nuniform vec3 edge : source_color = vec3(0.95, 0.93, 0.9);\nvarying float v_t;\n#include \"res://grade.gdshaderinc\"\nvoid vertex() { v_t = UV.x; }\nvoid fragment() { ALBEDO = GRADE_VIEW(mix(edge, ink, step(0.55, v_t))); ALPHA = step(0.03, v_t); }\n"
		var mat := ShaderMaterial.new()
		mat.shader = shader
		material_override = mat
		visible = false

	# Triangle strip from the previous drawing's hand to this one; the leading edge is wide, the tail a point.
	func show_sweep(from: Vector3, to: Vector3, cam_fwd: Vector3, width: float, seconds: float) -> void:
		var dir: Vector3 = (to - from).limit_length(A4Anim.SMEAR_MAX_REACH_M)
		from = to - dir
		var side: Vector3 = dir.cross(cam_fwd)
		if dir.length_squared() < 1e-6 or side.length_squared() < 1e-8:
			return
		side = side.normalized()
		imm.clear_surfaces()
		imm.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var count: int = 7
		for i in range(count):
			var t: float = float(i) / float(count - 1)
			var centre: Vector3 = from.lerp(to, t) + side * sin(PI * t) * 0.05 * dir.length()
			var half: float = width * pow(t, 0.8)
			imm.surface_set_uv(Vector2(t, 0.0))
			imm.surface_add_vertex(centre + side * half)
			imm.surface_set_uv(Vector2(t, 1.0))
			imm.surface_add_vertex(centre - side * half)
		imm.surface_end()
		tri_count = (count - 1) * 2
		life = minf(seconds, A4Anim.SMEAR_MAX_LIFE_S)
		visible = true

	func tick(delta: float) -> void:
		if visible:
			life -= delta
			if life <= 0.0:
				visible = false

	func clear() -> void:
		visible = false
		life = 0.0
		if ap != null and is_instance_valid(ap) and ap.has_meta("a4_prev"):
			ap.remove_meta("a4_prev")

	# A ribbon dies with its life, with the pause, and the moment its fighter is no longer in a key attack clip.
	func _process(delta: float) -> void:
		if not visible:
			return
		if get_tree().paused or ap == null or not is_instance_valid(ap) or not ap.is_playing() or (A4Anim.key_of(ap.current_animation) == "" and str(ap.get_meta("a4_limb", "")) == ""):
			clear()
			return
		tick(delta)

	func triangles() -> int:
		return tri_count

# Called by the stepper once per drawn pose.
static func on_step(ap: AnimationPlayer, host: Node, key: String) -> void:
	if host == null or host.data_store == null:
		return
	var skel: Skeleton3D = (ap.get_meta("a4_skel") if ap.has_meta("a4_skel") else null) as Skeleton3D
	if skel == null or not is_instance_valid(skel):
		return
	# The limb that strikes: an own clip names it (a heel), a shared one has its side.
	var limb: String = str(ap.get_meta("a4_limb", ""))
	var hand: int = skel.find_bone(limb if limb != "" else "Hand_" + str(KEYS[key]["side"]))
	if hand < 0:
		return
	var now: Vector3 = skel.global_transform * skel.get_bone_global_pose(hand).origin
	var clip: String = ap.current_animation
	var u: float = ap.current_animation_position / maxf(ap.current_animation_length, 0.05)
	var prev: Variant = ap.get_meta("a4_prev") if ap.has_meta("a4_prev") else null
	var prev_clip: String = str(ap.get_meta("a4_prev_clip")) if ap.has_meta("a4_prev_clip") else ""
	var prev_ms: int = int(ap.get_meta("a4_prev_ms")) if ap.has_meta("a4_prev_ms") else 0
	var stale: bool = Time.get_ticks_msec() - prev_ms > SMEAR_STALE_MS
	ap.set_meta("a4_prev", now)
	ap.set_meta("a4_prev_clip", clip)
	ap.set_meta("a4_prev_ms", Time.get_ticks_msec())
	var smear_len: float = host.data_store.tuning_get("a4_smear", 1.0)
	var smear: Smear = (ap.get_meta("a4_smear") if ap.has_meta("a4_smear") else null) as Smear
	if smear_len <= 0.0 or smear == null or not is_instance_valid(smear) or not (prev is Vector3) or prev_clip != clip or stale:
		return
	if u < 0.2 or u > 0.9 or host.has_method("fpp_lens_active") and host.fpp_lens_active():
		return
	var moved: Vector3 = now - (prev as Vector3)
	if moved.length() < SMEAR_MIN_M:
		return
	var cam: Camera3D = host.get_viewport().get_camera_3d()
	var cam_fwd: Vector3 = -cam.global_basis.z if cam != null else Vector3.FORWARD
	var tail: Vector3 = (prev as Vector3).lerp(now, 1.0 - clampf(smear_len, 0.0, 1.5))
	smear.show_sweep(tail, now, cam_fwd, host.data_store.tuning_get("a4_smear_width", 0.14), clampf(host.data_store.tuning_get("a4_smear_life", 0.09), 0.02, SMEAR_MAX_LIFE_S))

# One-time wiring per animation player: finds its skeleton, adds the key-pose overlay and the smear ribbon.
static func ensure(ap: AnimationPlayer, host: Node) -> void:
	if ap.has_meta("a4_ready"):
		return
	ap.set_meta("a4_ready", true)
	var model: Node = ap.get_parent()
	var skel: Skeleton3D = _find_skeleton(model)
	if skel == null:
		return
	ap.set_meta("a4_skel", skel)
	var pose := KeyPose.new()
	pose.name = "A4KeyPose"
	pose.ap = ap
	pose.data = host.data_store
	pose.setup(skel)
	skel.add_child(pose)
	var smear := Smear.new()
	smear.ap = ap
	host.add_child(smear)
	# The ribbon hangs on the host, not on the model: a model swap (fighter select) must take it along.
	ap.tree_exiting.connect(smear.queue_free, CONNECT_ONE_SHOT)
	ap.set_meta("a4_smear", smear)

# Round reset / duel retry / revive / pause: every pooled ribbon goes at once.
static func clear_all(tree: SceneTree) -> void:
	if tree == null:
		return
	for n in tree.get_nodes_in_group("a4_smear"):
		if n.has_method("clear"):
			n.call("clear")

static func _find_skeleton(n: Node) -> Skeleton3D:
	if n == null:
		return null
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null
