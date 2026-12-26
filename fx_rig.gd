extends Node
# Block 0 fight look: two fake VFX point lights, a flat hit flash and hard-edged
# blob shadows. Everything here is data pushed to global / instance shader
# uniforms or a pooled quad: no extra lights, no screen reads, no post passes.
#
# Lights are published as four global vec4s (fx_light0_pos/col, fx_light1_pos/col)
# and read by the fighter cel shader through LIGHT_GLSL, which Block 3 reuses for
# the arena materials. It only READS the host player and the combat manager.

const StallLog := preload("res://stall_log.gd")
const LightRig := preload("res://light_rig.gd")
const SLOT_COUNT: int = 2
const BLOB_POOL: int = 4
const BLOB_MAX_HEIGHT: float = 4.0
const BLOB_GROUND_LIFT: float = 0.04
const BLOB_BASE_RADIUS: float = 0.62
const FLASH_REF_FPS: float = 60.0
const ONEBIT_KIND: String = "onebit" # C1 stage 3: heavy hit / parry / KO impact frame
const FLASH_MIN_FRAMES: int = 2
const FLASH_MAX_FRAMES: int = 3

const BONE_WHITE: Color = Color(0.96, 0.93, 0.84)
const CRIMSON: Color = Color(0.86, 0.06, 0.1)
const GOLD: Color = Color(1.0, 0.82, 0.3)
const EMBER: Color = Color(1.0, 0.42, 0.06)

# Shared by every material that wants the fake lights. Two hard bands, so the
# light reads as a drawn glow and never as a soft gradient.
const LIGHT_GLSL: String = """
global uniform vec4 fx_light0_pos; // xyz world position, w radius (m)
global uniform vec4 fx_light0_col; // rgb colour, a level (0 = off)
global uniform vec4 fx_light1_pos;
global uniform vec4 fx_light1_col;

vec3 fx_light_cel(vec3 wp, vec3 wn, vec4 lp, vec4 lc) {
	vec3 result = vec3(0.0);
	if (lc.a > 0.002) {
		vec3 d = lp.xyz - wp;
		float dist = length(d);
		float atten = clamp(1.0 - dist / max(lp.w, 0.1), 0.0, 1.0) * lc.a;
		float band = step(0.18, atten) * 0.55 + step(0.5, atten) * 0.45;
		float facing = step(-0.15, dot(wn, d / max(dist, 0.001)));
		result = lc.rgb * band * facing;
	}
	return result;
}

vec3 fx_lights_total(vec3 wp, vec3 wn) {
	return fx_light_cel(wp, wn, fx_light0_pos, fx_light0_col) + fx_light_cel(wp, wn, fx_light1_pos, fx_light1_col);
}
"""

const BLOB_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
global uniform vec4 anime_shadow_tint;
#include "res://grade.gdshaderinc"
instance uniform float blob_alpha : instance_index(0) = 0.0;
instance uniform vec2 figure : instance_index(1) = vec2(0.0); // Ink v2: the quad in metres (across, along); 0 = the ellipse
float limb(vec2 p, vec2 a, vec2 b, float ra, float rb) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	return length(p - a - ab * t) - mix(ra, rb, t);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Hard edge on purpose: a drawn ink ellipse, not a soft contact shadow.
	ALBEDO = GRADE_VIEW(vec3(0.0027, 0.0027, 0.0037)); // #09090C, unlit flat ink (C1)
	float a = step(dot(p, p), 1.0) * blob_alpha;
	if (figure.x > 0.0) {
		// A drawn figure thrown on the floor: legs, a flaring coat, shoulders, head; the edge wobbles like a brush.
		vec2 q = vec2(p.x * figure.x * 0.5, UV.y * figure.y - 0.18);
		q.x += sin(q.y * 17.0) * 0.012 + sin(q.y * 41.0 + 1.3) * 0.007;
		float d = limb(q, vec2(-0.20, 0.0), vec2(-0.10, 0.75), 0.10, 0.13);
		d = min(d, limb(q, vec2(0.22, 0.02), vec2(0.09, 0.75), 0.09, 0.13));
		d = min(d, limb(q, vec2(0.0, 0.35), vec2(0.0, 1.25), 0.24 + 0.03 * sin(q.x * 40.0), 0.21));
		d = min(d, limb(q, vec2(-0.20, 1.30), vec2(-0.40, 0.85), 0.10, 0.06));
		d = min(d, limb(q, vec2(0.20, 1.30), vec2(0.42, 0.92), 0.10, 0.06));
		d = min(d, limb(q, vec2(0.0, 1.45), vec2(0.0, 1.64), 0.09, 0.13));
		a = step(d, 0.0) * step(0.02, blob_alpha);
	}
	ALPHA = a;
}
"""

class LightSlot extends RefCounted:
	var live: bool = false
	var pos: Vector3 = Vector3.ZERO
	var color: Color = Color.WHITE
	var peak: float = 0.0
	var from_level: float = 0.0
	var level: float = 0.0
	var age: float = 0.0
	var attack: float = 0.06
	var hold: float = 0.06
	var decay: float = 0.4

var player: Node = null
var slots: Array[LightSlot] = []
var blobs: Array[MeshInstance3D] = []
var _blob_mat: ShaderMaterial = null
# What was last written to the global uniforms (the dummy renderer cannot read them back).
var pushed_pos: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
var pushed_col: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
# root instance id -> {"meshes": Array[MeshInstance3D], "left": float}
var _flashes: Dictionary = {}
var _cam_yaw: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(SLOT_COUNT):
		slots.append(LightSlot.new())
	_blob_mat = ShaderMaterial.new()
	_blob_mat.shader = Shader.new()
	_blob_mat.shader.code = BLOB_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	for i in range(BLOB_POOL):
		var mi := MeshInstance3D.new()
		mi.name = "BlobShadow%d" % i
		mi.mesh = quad
		mi.material_override = _blob_mat
		mi.top_level = true
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		blobs.append(mi)

func _exit_tree() -> void:
	clear_flashes()

# ---------------------------------------------------------------- pure helpers

# Smooth attack from wherever the level already is, a hold, then a smooth decay.
# Continuous everywhere, so a light never pops on or off.
static func level_at(age: float, from_level: float, peak: float, attack: float, hold: float, decay: float) -> float:
	if age <= 0.0:
		return from_level
	if age < attack:
		return lerpf(from_level, peak, smoothstep(0.0, 1.0, age / maxf(attack, 0.0001)))
	if age < attack + hold:
		return peak
	var u: float = (age - attack - hold) / maxf(decay, 0.0001)
	if u >= 1.0:
		return 0.0
	return peak * (1.0 - smoothstep(0.0, 1.0, u))

static func light_count_for_tier(tier: int) -> int:
	return 1 if tier <= 0 else SLOT_COUNT

# x = size multiplier, y = alpha multiplier. It shrinks and fades with height.
static func blob_shape(height: float) -> Vector2:
	var t: float = clampf(height / BLOB_MAX_HEIGHT, 0.0, 1.0)
	return Vector2(lerpf(1.0, 0.45, t), lerpf(1.0, 0.12, t))

static func flash_color(kind: String) -> Color:
	match kind:
		"red_white", "crimson_vignette":
			return CRIMSON
		_:
			return BONE_WHITE

static func flash_wanted(kind: String) -> bool:
	return kind != "none" and kind != ""

static func flash_frames(flash_f: int) -> int:
	return clampi(flash_f, FLASH_MIN_FRAMES, FLASH_MAX_FRAMES)

# ---------------------------------------------------------------- tuning access

func _tune(key: String, fallback: float) -> float:
	if player == null or player.data_store == null:
		return fallback
	return float(player.data_store.tuning_get(key, fallback))

func _tune_bool(key: String, fallback: bool) -> bool:
	if player == null or player.data_store == null:
		return fallback
	return bool(player.data_store.tuning_bool(key, fallback))

func active_slot_count() -> int:
	if player == null or player.data_store == null:
		return SLOT_COUNT
	return light_count_for_tier(int(player.data_store.quality_tier_index()))

# ---------------------------------------------------------------- fake lights

# Returns the slot index used, or -1 when the pulse was dropped (lights off, or a
# stronger glow is already holding the only slot).
func pulse(world_pos: Vector3, color: Color, intensity: float = 1.0, hold: float = 0.06) -> int:
	if not _tune_bool("fx_lights_enabled", true) or intensity <= 0.0:
		return -1
	var usable: int = active_slot_count()
	var pick: int = -1
	for i in range(usable):
		if not slots[i].live:
			pick = i
			break
	if pick < 0:
		pick = 0
		for i in range(1, usable):
			if _strength(slots[i]) < _strength(slots[pick]):
				pick = i
		if _strength(slots[pick]) > intensity * 1.6:
			return -1
	var s: LightSlot = slots[pick]
	s.from_level = s.level if s.live else 0.0
	s.live = true
	s.pos = world_pos
	s.color = color
	s.peak = intensity
	s.age = 0.0
	s.attack = _tune("fx_light_attack_ms", 60.0) / 1000.0
	s.hold = maxf(0.0, hold)
	s.decay = _tune("fx_light_decay_ms", 420.0) / 1000.0
	return pick

# A pulse still rising or holding counts as its peak, so it cannot be stolen by a
# weak newcomer in the frames before the first tick.
func _strength(s: LightSlot) -> float:
	return s.peak if s.age < s.attack + s.hold else s.level

func live_light_count() -> int:
	var n: int = 0
	for s in slots:
		if s.live:
			n += 1
	return n

func tick_lights(delta: float) -> void:
	var enabled: bool = _tune_bool("fx_lights_enabled", true)
	var usable: int = active_slot_count()
	var strength: float = _tune("fx_light_strength", 1.0)
	var radius: float = _tune("fx_light_radius", 8.0)
	for i in range(SLOT_COUNT):
		var s: LightSlot = slots[i]
		if s.live and (not enabled or i >= usable):
			s.live = false
			s.level = 0.0
		if s.live:
			s.age += delta
			if s.age >= s.attack + s.hold + s.decay:
				s.live = false
				s.level = 0.0
			else:
				s.level = level_at(s.age, s.from_level, s.peak, s.attack, s.hold, s.decay)
		var pos4 := Vector4(s.pos.x, s.pos.y, s.pos.z, radius)
		var col4 := Vector4(s.color.r, s.color.g, s.color.b, s.level * strength if s.live else 0.0)
		if col4 != pushed_col[i] or (s.live and pos4 != pushed_pos[i]):
			pushed_col[i] = col4
			pushed_pos[i] = pos4
			RenderingServer.global_shader_parameter_set(StringName("fx_light%d_pos" % i), pos4)
			RenderingServer.global_shader_parameter_set(StringName("fx_light%d_col" % i), col4)

# ---------------------------------------------------------------- hit flash

# Flat colour over the whole fighter for 2-3 frames (at a 60 Hz reference, so a
# 120 Hz panel does not shorten it). Timed in real seconds, so hitstop and KO
# slow-mo neither freeze nor stretch it.
func flash(root: Node3D, kind: String, flash_f: int = 2) -> bool:
	if root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return false
	if not _tune_bool("fx_hit_flash_enabled", true) or not flash_wanted(kind):
		return false
	var key: int = root.get_instance_id()
	var meshes: Array[MeshInstance3D] = []
	if _flashes.has(key):
		meshes = _flashes[key]["meshes"]
	else:
		_collect_meshes(root, meshes)
	var c: Color = flash_color(kind)
	var amount: float = clampf(_tune("fx_hit_flash_strength", 0.85), 0.0, 1.0) * (0.45 if _tune_bool("reduce_flash", false) else 1.0)
	var frames: int = flash_frames(flash_f)
	if kind == ONEBIT_KIND:
		amount = 2.0 # the character shader reads alpha > 1.5 as "flip to 1-bit black and white"
		frames = clampi(flash_f, 1, 6)
	for mi in meshes:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter("hit_flash", Vector4(c.r, c.g, c.b, amount))
	_flashes[key] = {"meshes": meshes, "left": float(frames) / FLASH_REF_FPS}
	return true

func active_flash_count() -> int:
	return _flashes.size()

func tick_flashes(real_delta: float) -> void:
	if _flashes.is_empty():
		return
	var done: Array = []
	for key in _flashes.keys():
		var entry: Dictionary = _flashes[key]
		entry["left"] = float(entry["left"]) - real_delta
		if float(entry["left"]) <= 0.0:
			_clear_flash_meshes(entry["meshes"])
			done.append(key)
	for key in done:
		_flashes.erase(key)

func clear_flashes() -> void:
	for key in _flashes.keys():
		_clear_flash_meshes(_flashes[key]["meshes"])
	_flashes.clear()

func _clear_flash_meshes(meshes: Array) -> void:
	for mi in meshes:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).set_instance_shader_parameter("hit_flash", Vector4.ZERO)

func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D and n.visible and not n.name.begins_with("BlobShadow"):
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)

# ---------------------------------------------------------------- blob shadows

# Gathers {node, hidden} for the player and every live rival.
func _shadow_targets() -> Array:
	var out: Array = []
	if player == null:
		return out
	out.append({"node": player, "hidden": float(player.get("ragdoll_timer")) > 0.0 or bool(player.get("is_defeated"))})
	var combat: Node = player.get("combat")
	if combat != null and "target_stats" in combat:
		for t in combat.target_stats.keys():
			if not is_instance_valid(t) or not (t is Node3D):
				continue
			var st: int = int((combat.target_stats[t] as Dictionary).get("ai_state", 0))
			out.append({"node": t, "hidden": st == combat.AIState.RAGDOLL_KO or st == combat.AIState.DEAD})
	return out

func _ground_y(space: PhysicsDirectSpaceState3D, from: Vector3, exclude: Array[RID]) -> float:
	if space == null:
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.6, from + Vector3.DOWN * 14.0)
	q.exclude = exclude
	q.collide_with_areas = false
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return float((hit["position"] as Vector3).y)

func tick_blobs() -> void:
	var enabled: bool = _tune_bool("fx_blob_shadow_enabled", true) and player != null and player.is_inside_tree()
	var targets: Array = _shadow_targets() if enabled else []
	var exclude: Array[RID] = []
	for entry in targets:
		if entry["node"] is CollisionObject3D:
			exclude.append((entry["node"] as CollisionObject3D).get_rid())
	var space: PhysicsDirectSpaceState3D = null
	if enabled:
		space = player.get_world_3d().direct_space_state
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var flat := Vector2(-cam.global_basis.z.x, -cam.global_basis.z.z)
		if flat.length_squared() > 0.0004:
			_cam_yaw = atan2(-flat.x, -flat.y)
	var base_alpha: float = _tune("fx_blob_shadow_alpha", 0.55)
	var base_size: float = _tune("fx_blob_shadow_size", 1.0)
	var key: Vector3 = LightRig.key_now
	var away := Vector3(-key.x, 0.0, -key.z)
	var drawn: bool = _tune_bool("ink_v2", false) and _tune_bool("ic2_cast_shadow", true) and away.length_squared() > 0.001
	for i in range(BLOB_POOL):
		var mi: MeshInstance3D = blobs[i]
		if i >= targets.size() or bool(targets[i]["hidden"]) or not (targets[i]["node"] as Node3D).is_visible_in_tree():
			mi.visible = false
			continue
		var node: Node3D = targets[i]["node"]
		var ground: float = _ground_y(space, node.global_position, exclude)
		var shape: Vector2 = blob_shape(maxf(0.0, node.global_position.y - ground))
		var unit: float = clampf(node.global_basis.get_scale().x, 0.8, 2.6)
		var r: float = BLOB_BASE_RADIUS * base_size * shape.x * unit
		mi.global_transform = Transform3D(Basis(Vector3.UP, _cam_yaw) * Basis.from_scale(Vector3(r * 2.0, 1.0, r * 1.44)), Vector3(node.global_position.x, ground + BLOB_GROUND_LIFT, node.global_position.z))
		mi.set_instance_shader_parameter("blob_alpha", clampf(base_alpha * shape.y, 0.0, 1.0))
		var figure := Vector2.ZERO
		if drawn:
			# Away from the light, longer the lower it stands; in the air it slides off along the same way.
			figure = Vector2(1.2, 2.0) * unit
			var feet: float = maxf(0.0, node.global_position.y - ground - 1.0 * unit)
			var stretch: float = clampf(away.length() / maxf(key.y, 0.1), 0.45, 1.3)
			var along: Vector3 = away.normalized()
			var quad := Vector2(figure.x, figure.y * stretch) * lerpf(1.0, 0.7, clampf(feet / BLOB_MAX_HEIGHT, 0.0, 1.0))
			var mid: Vector3 = Vector3(node.global_position.x, ground + BLOB_GROUND_LIFT, node.global_position.z) + along * (quad.y * 0.5 - 0.18 * unit + feet * stretch)
			mi.global_transform = Transform3D(Basis(Vector3.UP.cross(along) * quad.x, Vector3.UP, along * quad.y), mid)
			figure = Vector2(1.2, 2.0)
		mi.set_instance_shader_parameter("figure", figure)
		mi.visible = true

# ---------------------------------------------------------------- ticks

func _process(delta: float) -> void:
	if not StallLog.on:
		_do_process(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_process(delta)
	StallLog.add("lights and shadows", t0)

func _do_process(delta: float) -> void:
	tick_lights(delta)
	tick_flashes(delta / maxf(Engine.time_scale, 0.05))

func _physics_process(delta: float) -> void:
	if not StallLog.on:
		_do_physics(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_physics(delta)
	StallLog.add("lights and shadows", t0)

func _do_physics(_delta: float) -> void:
	tick_blobs()
