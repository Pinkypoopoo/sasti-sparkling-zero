extends Node
# The anime key light. Anime places its key relative to the camera so the subject
# always reads; this blends that with the world sun and publishes it, plus the
# look knobs, as global shader uniforms. One writer, no per-material pushes.
# It only READS the active camera.

# Gain on the sun energy so lit bands survive the ACES tonemap.
const KEY_GAIN: float = 1.0

var player: Node = null
var key_dir: Vector3 = Vector3(0.45, 0.64, 0.62).normalized()
static var key_now: Vector3 = Vector3(0.45, 0.64, 0.62).normalized() # the same, for whoever has no rig at hand (fx_rig.gd)
var backlit: float = 0.0
var band_params: Vector4 = Vector4.ZERO
var rim_params: Vector4 = Vector4.ZERO
var cel_params: Vector4 = Vector4.ZERO
var ref_params: Vector4 = Vector4.ZERO
var ref2_params: Vector4 = Vector4.ZERO
var outline_params: Vector4 = Vector4.ZERO
var shadow_tint: Color = Color(0.50, 0.48, 0.72)
var rim_color: Color = Color(0.95, 0.82, 0.55)
var terminator_color: Color = Color(1.0, 0.45, 0.30)

const FighterLight := preload("res://fighter_light.gd")
var strive_params: Vector4 = Vector4.ZERO
var fighter_keys: Dictionary = {} # "player" / rival instance id -> last key pushed (read by tests and stills)
var _key_cache: Dictionary = {}
var _shots: Dictionary = {}       # who -> {yaw, pitch, age, dur}

# A special or finisher swings one fighter's key for a moment (who = "player" or "rival").
func key_shot(who: String, yaw_deg: float, pitch_deg: float, seconds: float) -> void:
	_shots[who] = {"yaw": yaw_deg, "pitch": pitch_deg, "age": 0.0, "dur": seconds}

func _shot_offset(who: String, dt: float) -> Vector2:
	if not _shots.has(who):
		return Vector2.ZERO
	var shot: Dictionary = _shots[who]
	shot["age"] = float(shot["age"]) + dt
	var w: float = FighterLight.shot_weight(float(shot["age"]), float(shot["dur"]))
	if float(shot["age"]) >= float(shot["dur"]):
		_shots.erase(who)
		return Vector2.ZERO
	return Vector2(float(shot["yaw"]), float(shot["pitch"])) * w

func _push_fighter_keys(dt: float) -> void:
	var data: Node = player.data_store
	var on: bool = data.tuning_bool("fighter_key_enabled", true)
	var p_off: Vector2 = Vector2(data.tuning_get("fighter_key_yaw", 0.0), data.tuning_get("fighter_key_pitch", 0.0)) + _shot_offset("player", dt)
	var r_off: Vector2 = Vector2(data.tuning_get("rival_key_yaw", 0.0), data.tuning_get("rival_key_pitch", 0.0)) + _shot_offset("rival", dt)
	var p_key: Vector3 = FighterLight.offset_key(key_dir, p_off.x, p_off.y)
	fighter_keys["player"] = p_key
	var p_ramp: int = clampi(int(round(data.tuning_get("fighter_ramp_set", 0.0))), 0, 2)
	var combat: Node = player.get("combat")
	if combat != null and float(combat.get("eclipse_awakening_timer")) > 0.0:
		p_ramp = clampi(int(round(data.tuning_get("phase2_ramp_set", 1.0))), 0, 2) # the awakened hero reads as phase 2
	FighterLight.push(player.visual_root, p_key, on, _key_cache, p_ramp)
	if combat != null and "target_stats" in combat:
		var r_key: Vector3 = FighterLight.offset_key(key_dir, r_off.x, r_off.y)
		fighter_keys["rival"] = r_key
		for t in combat.target_stats.keys():
			if is_instance_valid(t) and t is Node3D:
				var r_ramp: int = clampi(int(round(data.tuning_get("rival_ramp_set", 0.0))), 0, 2)
				if int((combat.target_stats[t] as Dictionary).get("boss_phase", 1)) >= 2:
					r_ramp = clampi(int(round(data.tuning_get("phase2_ramp_set", 1.0))), 0, 2)
				FighterLight.push(t, r_key, on, _key_cache, r_ramp)

var _accum: float = 0.0
var _primed: bool = false

func _ready() -> void:
	# The pause orbit moves the camera too, and the key has to follow it.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After whatever moved the camera this frame.
	process_priority = 1000
	_push_colors()

func _process(delta: float) -> void:
	tick(delta)

# Direction TOWARD a light placed beside and above the camera. Built from the
# camera's right vector, which stays horizontal even on a straight top-down shot.
static func camera_key_dir(cam_basis: Basis, yaw_offset_deg: float, pitch_deg: float) -> Vector3:
	var back: Vector3 = cam_basis.x.cross(Vector3.UP)
	if back.length_squared() < 1e-6:
		back = Vector3.BACK
	var flat: Vector3 = back.normalized().rotated(Vector3.UP, deg_to_rad(yaw_offset_deg))
	var elevation: float = deg_to_rad(pitch_deg)
	return (flat * cos(elevation) + Vector3.UP * sin(elevation)).normalized()

# Normalised lerp, not slerp: it stays continuous when the sun sits directly
# opposite the camera key (for any weight other than exactly one half).
static func blend_key(sun_dir: Vector3, cam_dir: Vector3, follow: float) -> Vector3:
	var mixed: Vector3 = sun_dir.normalized().lerp(cam_dir.normalized(), clampf(follow, 0.0, 1.0))
	if mixed.length_squared() < 1e-4:
		return cam_dir.normalized()
	return mixed.normalized()

static func smooth_key(current: Vector3, target: Vector3, weight: float) -> Vector3:
	var mixed: Vector3 = current.lerp(target, clampf(weight, 0.0, 1.0))
	if mixed.length_squared() < 1e-4:
		return target
	return mixed.normalized()

func set_region_look(atmo: Dictionary) -> void:
	shadow_tint = atmo.get("light_shadow_tint", shadow_tint)
	rim_color = atmo.get("light_rim_color", rim_color)
	terminator_color = atmo.get("npr_terminator_color", terminator_color)
	_push_colors()

func _push_colors() -> void:
	RenderingServer.global_shader_parameter_set(&"anime_shadow_tint", shadow_tint)
	RenderingServer.global_shader_parameter_set(&"anime_rim_color", rim_color)
	RenderingServer.global_shader_parameter_set(&"anime_terminator_color", terminator_color)

func tick(delta: float) -> void:
	if player == null or player.data_store == null:
		return
	_push_look()
	# The shadow steps with the pose instead of crawling between drawings.
	_accum += delta
	var rate: float = player.anime_step_rate()
	if _primed and rate > 0.0 and _accum < 1.0 / rate:
		return
	if _primed and player.a4_pose_locked():
		return
	var dt: float = _accum
	_accum = 0.0
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var data: Node = player.data_store
	var cam_basis: Basis = cam.global_basis.orthonormalized()
	var sun := player.get_node_or_null("../DirectionalLight3D") as DirectionalLight3D
	var from_camera: Vector3 = camera_key_dir(cam_basis, data.tuning_get("light_key_yaw_offset", 35.0), data.tuning_get("light_key_pitch", 40.0))
	var target: Vector3 = from_camera
	backlit = 0.0
	if sun != null:
		var to_sun: Vector3 = sun.global_basis.z.normalized()
		target = blend_key(to_sun, from_camera, data.tuning_get("light_cam_follow", 0.7))
		# 1 when the lens looks straight into the world sun.
		backlit = smoothstep(0.2, 0.9, (-cam_basis.z).dot(to_sun))
		var energy: float = sun.light_energy * KEY_GAIN
		RenderingServer.global_shader_parameter_set(&"anime_key_color", sun.light_color)
		rim_params.w = energy
		RenderingServer.global_shader_parameter_set(&"npr_rim", rim_params)
	var weight: float = 1.0 - exp(-data.tuning_get("light_key_smooth", 12.0) * dt)
	key_dir = smooth_key(key_dir, target, weight) if _primed else target
	_primed = true
	key_now = key_dir
	RenderingServer.global_shader_parameter_set(&"anime_key_dir", key_dir)
	RenderingServer.global_shader_parameter_set(&"anime_backlit", backlit)
	_push_fighter_keys(dt)

# A3 part 2 item 9: ACES is the shipped tonemap; the Tab 8 switch compares it against Linear (flat colours pass through 1:1).
var _tonemap_applied: int = -1
func _apply_tonemap(data: Node) -> void:
	var want: int = 0 if data.tuning_bool("tonemap_linear", false) else 3
	if want == _tonemap_applied:
		return
	var we: Node = player.get_node_or_null("../WorldEnvironment")
	if we is WorldEnvironment and (we as WorldEnvironment).environment != null:
		(we as WorldEnvironment).environment.tonemap_mode = want as Environment.ToneMapper
		_tonemap_applied = want

# Slider-driven values: written only when they change.
func _push_look() -> void:
	var data: Node = player.data_store
	_apply_tonemap(data)
	var terminator: float = 0.0
	if data.tuning_bool("npr_terminator_enabled", true):
		terminator = data.tuning_get("npr_terminator_width", 0.05)
	var band := Vector4(data.tuning_get("npr_shadow_floor", 0.04), data.tuning_get("npr_band_softness", 0.01), terminator, data.tuning_get("npr_hair_ring_pos", 0.55))
	if band != band_params:
		band_params = band
		RenderingServer.global_shader_parameter_set(&"npr_band", band)
	var rim := Vector4(data.tuning_get("npr_rim_width", 0.22), data.tuning_get("npr_rim_strength", 0.9) / 0.9, data.tuning_get("light_backlit_boost", 0.5), rim_params.w)
	if rim != rim_params:
		rim_params = rim
		RenderingServer.global_shader_parameter_set(&"npr_rim", rim)
	var cel := Vector4(data.tuning_get("npr_mid_tone", 0.0), data.tuning_get("npr_rim_flat_guard", 1.0), data.tuning_get("npr_hair_ring_width", 0.07), data.tuning_get("npr_hair_ring_strength", 0.8))
	if cel != cel_params:
		cel_params = cel
		RenderingServer.global_shader_parameter_set(&"npr_cel", cel)
	var ref := Vector4(data.tuning_get("ref_saturation", 0.35), data.tuning_get("ref_shadow_flat", 0.8), data.tuning_get("ref_shadow_tone", 0.08), data.tuning_get("ref_shadow_blue", 0.35))
	if ref != ref_params:
		ref_params = ref
		RenderingServer.global_shader_parameter_set(&"npr_ref", ref)
	var ref2 := Vector4(data.tuning_get("ref_arena_bright", 0.4), data.tuning_get("ref_shaft_strength", 0.55), data.tuning_get("ref_fold_strength", 0.8), data.tuning_get("ref_fold_thr", 0.85))
	if ref2 != ref2_params:
		ref2_params = ref2
		RenderingServer.global_shader_parameter_set(&"npr_ref2", ref2)
	var strive := Vector4(data.tuning_get("strive_threshold", 0.08), data.tuning_get("strive_bias_strength", 0.3), 1.0 if data.tuning_bool("strive_cel", true) else 0.0, 1.0 if data.tuning_bool("tone_ramp_enabled", true) else 0.0)
	if strive != strive_params:
		strive_params = strive
		RenderingServer.global_shader_parameter_set(&"npr_strive", strive)
	var min_px: float = data.tuning_get("npr_outline_min_px", 1.0)
	var outline := Vector4(data.tuning_get("npr_outline_px", 2.0), min_px, maxf(min_px, data.tuning_get("npr_outline_max_px", 4.0)), data.tuning_get("npr_outline_tint", 0.03))
	if outline != outline_params:
		outline_params = outline
		RenderingServer.global_shader_parameter_set(&"npr_outline", outline)
