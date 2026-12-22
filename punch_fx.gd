extends Node

# Block C: hand-drawn punch dressing for the player. It watches the fist during a
# punch clip; when a stepped pose snaps it forward it smears the arm (fighter
# shader), drops faded ink copies along the path in a rapid chain, and lands the
# speed lines and starburst queued by the hit. Everything is pooled.

const GHOST_POOL: int = 8
const BURST_POOL: int = 4
const WINDOW_S: float = 0.6
const BURST_S: float = 0.14
# A burst whose punch never snaps (clip cut short) still lands.
const PENDING_S: float = 0.2
const SNAP_MIN_M: float = 0.12
const SMEAR_RADIUS: float = 0.34

const BURST_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
uniform vec3 core_color : source_color = vec3(1.0, 0.97, 0.9);
uniform vec3 edge_color : source_color = vec3(0.9, 0.2, 0.2);
uniform float lines = 8.0;
uniform float grow = 0.0;
uniform float seed = 0.0;
#include "res://grade.gdshaderinc"

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + seed;
	// Six-point starburst in the middle.
	float star = 0.2 + 0.2 * abs(fract(a * 3.0 / 3.14159) - 0.5) * 2.0;
	// Speed lines thinning outward, pushed further as the burst ages.
	float spoke = abs(fract(a * lines / 6.28318 + seed) - 0.5);
	float line = step(spoke, 0.07 * (1.0 - r)) * step(0.42 + grow * 0.3, r) * step(r, 1.0);
	float body = step(r, star * (1.0 - grow * 0.5));
	if (body + line < 0.5) {
		discard;
	}
	ALBEDO = GRADE_VIEW(r < star * 0.6 ? core_color : (line > 0.5 ? core_color : edge_color));
	ALPHA = 1.0 - grow * grow;
}
"""

var player: Node = null
var enabled: bool = true # off only for the benchmark's A/B
var ghosts: Array[Dictionary] = []
var bursts: Array[Dictionary] = []
var chain: int = 0
var smear_count: int = 0
var ghost_count: int = 0
var burst_count: int = 0
var smear_left: float = 0.0
var _limb: String = ""
var _side: String = "R"
var _window: float = 0.0
var _prev: Vector3 = Vector3.ZERO
var _last_ms: int = -100000
var _pending: Array = []

func setup(p_player: Node) -> void:
	player = p_player
	# After the skeleton has posed for this frame, before the coverage guard.
	process_priority = 500
	var ghost_mesh := BoxMesh.new()
	ghost_mesh.size = Vector3(0.11, 0.1, 0.14)
	for i in range(GHOST_POOL):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ghosts.append({"mi": _make(ghost_mesh, mat), "mat": mat, "t": 0.0, "life": 0.14})
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var shader := Shader.new()
	shader.code = BURST_SHADER
	for i in range(BURST_POOL):
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = 2
		bursts.append({"mi": _make(quad, mat), "mat": mat, "t": 0.0})

func _make(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.top_level = true
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.add_to_group("fx_mesh")
	add_child(mi)
	return mi

func meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for b in bursts:
		out.append(b["mi"])
	return out

func _tune(key: String, fallback: float) -> float:
	return player.data_store.tuning_get(key, fallback)

# A punch clip just started.
func punch(clip: String) -> void:
	_side = "L" if clip.begins_with("jab_l") else "R"
	_limb = str(player.VrmFighter.move_of(player.custom_model_root, clip).get("limb", "")) # a heel instead of a fist (Block M2)
	var now: int = Time.get_ticks_msec()
	chain = chain + 1 if now - _last_ms <= int(_tune("punch_chain_s", 0.45) * 1000.0) else 1
	_last_ms = now
	_window = WINDOW_S
	_prev = _local_fist()
	# In a barrage the next tap would cut the wind-up off before the arm ever
	# extends, so chained punches open on the extended drawing.
	if chain >= 2 and player.active_anim_player != null:
		var heavy: bool = clip.begins_with("hook") or clip.begins_with("upper") or clip.begins_with("light_3")
		player.active_anim_player.seek((3.0 if heavy else 1.0) / 12.0, true)

func punching() -> bool:
	return _window > 0.0

# A punch connected at `at`; the burst waits for the drawing that reaches it.
func contact(at: Vector3, heavy: bool) -> void:
	if not enabled:
		return
	_pending.append({"at": at, "heavy": heavy, "wait": PENDING_S})

func _fist_world() -> Vector3:
	var skel: Skeleton3D = player.active_skeleton
	if skel == null or not is_instance_valid(skel):
		return player.global_position
	var bone: int = skel.find_bone(_limb if _limb != "" else "Hand_" + _side)
	if bone < 0:
		return player.global_position
	var pose: Transform3D = skel.global_transform * skel.get_bone_global_pose(bone)
	# The bone is the wrist; the knuckles sit a little further out.
	return pose.origin + (Vector3.ZERO if _limb != "" else pose.basis.x.normalized() * (0.07 if _side == "L" else -0.07))

# Relative to the body, so running or dashing never counts as a punch.
func _local_fist() -> Vector3:
	var model: Node3D = player.custom_model_root
	if model == null:
		return Vector3.ZERO
	return model.global_transform.affine_inverse() * _fist_world()

func _process(delta: float) -> void:
	if player == null or player.data_store == null:
		return
	_fade(delta)
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i]["wait"] -= delta
		if _pending[i]["wait"] <= 0.0:
			_burst(_pending[i]["at"], _pending[i]["heavy"])
			_pending.remove_at(i)
	var model: Node3D = player.custom_model_root
	if _window > 0.0 and model != null:
		_window -= delta
		var now: Vector3 = _local_fist()
		if now.distance_to(_prev) >= SNAP_MIN_M:
			_snap(model.global_transform * _prev, _fist_world())
		_prev = now
	if smear_left > 0.0:
		smear_left -= delta
		if smear_left <= 0.0:
			_set_smear(Vector3.ZERO)
		else:
			_apply_smear()

var _smear_motion: Vector3 = Vector3.ZERO

# In first person the forearm is a few tens of cm from the lens, so a full smear drags rear vertices
# back through the near plane and their triangles tear across the screen (X2 item 3): a much shorter smear there.
func smear_len_now() -> float:
	var full: float = _tune("punch_smear_len", 0.8)
	if player.fpp_lens_active():
		return minf(full, _tune("fpp_smear_len", 0.12))
	return full

func _snap(from: Vector3, to: Vector3) -> void:
	var motion: Vector3 = to - from
	# Only the outbound drawing smears, not the recovery.
	var forward: Vector3 = -player.visual_root.global_transform.basis.z
	if motion.dot(forward) <= 0.0:
		return
	smear_count += 1
	var rate: float = maxf(1.0, player.anime_step_rate()) if player.anime_step_rate() > 0.0 else 12.0
	var frames: float = _tune("punch_smear_frames", 1.0)
	if frames > 0.0:
		smear_left = frames / rate
		_set_smear(motion.limit_length(1.0) * smear_len_now())
	if chain >= 2 and enabled:
		var count: int = int(_tune("punch_ghosts", 3.0))
		for i in range(count):
			var k: float = float(i + 1) / float(count + 1)
			# A shallow arc, so the copies read as one swinging path.
			var at: Vector3 = from.lerp(to, k) + Vector3.UP * sin(PI * k) * 0.06
			_ghost(at, to - from, 0.25 + 0.5 * k)
	for i in range(_pending.size() - 1, -1, -1):
		_burst(_pending[i]["at"], _pending[i]["heavy"])
		_pending.remove_at(i)

func _set_smear(motion: Vector3) -> void:
	_smear_motion = motion
	if motion == Vector3.ZERO:
		smear_left = 0.0
	_apply_smear()

func _apply_smear() -> void:
	var model: Node3D = player.custom_model_root
	if model == null:
		return
	var fist: Vector3 = _fist_world()
	var on: bool = _smear_motion != Vector3.ZERO
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var inverse: Transform3D = mi.global_transform.affine_inverse()
		var point: Vector3 = inverse * fist
		var motion: Vector3 = inverse.basis * _smear_motion
		mi.set_instance_shader_parameter("smear_point", Vector4(point.x, point.y, point.z, SMEAR_RADIUS if on else 0.0))
		mi.set_instance_shader_parameter("smear_vec", Vector4(motion.x, motion.y, motion.z, _tune("punch_boil", 0.008) if on else 0.0))

func _ghost(at: Vector3, along: Vector3, alpha: float) -> void:
	var slot: Dictionary = ghosts[ghost_count % GHOST_POOL]
	ghost_count += 1
	var mi: MeshInstance3D = slot["mi"]
	mi.global_position = at
	if along.length_squared() > 0.0001 and absf(along.normalized().dot(Vector3.UP)) < 0.95:
		mi.look_at(at + along)
	mi.scale = Vector3.ONE * _tune("punch_ghost_size", 1.0)
	mi.visible = true
	slot["t"] = _tune("punch_ghost_fade", 0.14)
	slot["life"] = slot["t"]
	(slot["mat"] as StandardMaterial3D).albedo_color = Color(0.05, 0.03, 0.09, alpha)
	slot["alpha"] = alpha

# A dash leaves the same ink copies a punch does, stretched along the path.
func dash_multiples(at: Vector3, motion: Vector3) -> void:
	if not enabled or motion.length_squared() < 1.0:
		return
	var along: Vector3 = motion.normalized()
	for i in range(int(_tune("punch_dash_ghosts", 2.0))):
		var back: Vector3 = at - along * (0.5 + 0.3 * float(i)) + Vector3.UP * (0.55 + 0.6 * float(i % 3))
		_ghost(back, motion, 0.55 - 0.1 * float(i))
		(ghosts[(ghost_count - 1) % GHOST_POOL]["mi"] as MeshInstance3D).scale.z *= 4.0

func _burst(at: Vector3, heavy: bool) -> void:
	var ev: Dictionary = CombatData.get_feel_event("heavy_hit" if heavy else "light_hit")
	var slot: Dictionary = bursts[burst_count % BURST_POOL]
	burst_count += 1
	var mi: MeshInstance3D = slot["mi"]
	var mat: ShaderMaterial = slot["mat"]
	mi.global_position = at
	mi.scale = Vector3.ONE * _tune("punch_burst_size", 1.1) * float(ev.get("burst", 1.0))
	mi.visible = true
	mat.set_shader_parameter("lines", float(ev.get("lines", 8)) * _tune("punch_line_mult", 1.0))
	mat.set_shader_parameter("seed", randf() * TAU)
	mat.set_shader_parameter("grow", 0.0)
	if player.dash_vfx != null:
		mat.set_shader_parameter("core_color", player.dash_vfx.fx_core_color)
		mat.set_shader_parameter("edge_color", player.dash_vfx.fx_edge_color)
	slot["t"] = BURST_S
	player.add_punch_kick(float(ev.get("kick_deg", 1.2)))

func _fade(delta: float) -> void:
	for slot in ghosts:
		if slot["t"] <= 0.0:
			continue
		slot["t"] -= delta
		(slot["mat"] as StandardMaterial3D).albedo_color.a = float(slot["alpha"]) * clampf(float(slot["t"]) / float(slot["life"]), 0.0, 1.0)
		if slot["t"] <= 0.0:
			(slot["mi"] as MeshInstance3D).visible = false
	for slot in bursts:
		if slot["t"] <= 0.0:
			continue
		slot["t"] -= delta
		(slot["mat"] as ShaderMaterial).set_shader_parameter("grow", clampf(1.0 - float(slot["t"]) / BURST_S, 0.0, 1.0))
		if slot["t"] <= 0.0:
			(slot["mi"] as MeshInstance3D).visible = false
