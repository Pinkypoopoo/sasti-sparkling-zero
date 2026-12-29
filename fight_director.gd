extends Control

# Fight direction. Combat calls moment(id); data/grades/moments.json says which
# colour grade that moment cuts to, for how long, and which camera shot goes with
# it. The grade is a handful of global shader values, so a hard cut is free. The
# dark screen edges and film grain are part of the grade each shader already runs
# (grade_view), so there is no extra pass, quad or CanvasLayer.
# Camera shots are only offsets (shot_*) that the player camera adds to its own
# framing, so nothing has to be saved or restored when one ends.

const StallLog := preload("res://stall_log.gd")
const Grade := preload("res://grade.gd")
const ArenaCelScript := preload("res://arena_cel.gd")
const ImpactFx := preload("res://impact_fx.gd")
const Gore := preload("res://gore.gd")
const VrmFighter := preload("res://vrm_fighter.gd")

const GRAIN_FPS: float = 12.0
# Ink copies left behind a dash, per second.
const DASH_STEP_S: float = 1.0 / 12.0

var player: Node3D = null
# Wall slams and blood.
var impacts: Node3D = null
var gore: Gore = Gore.new()
var studio: Control = null
var combat: Node = null

var grade_name: String = ""     # "" = no grade
var preview_name: String = ""   # held by the Tab 5 editor until cleared
var time_left: float = 0.0
var vignette: float = 0.0
var grain: float = 0.0
# What the last moment() asked for, for the camera and the tests.
var last_moment: String = ""

# Camera offsets the player camera reads. shot_weight 0 = no shot.
var shot_name: String = ""
var shot_weight: float = 0.0
var shot_roll: float = 0.0      # degrees
var shot_fov: float = 0.0       # target field of view, 0 = unchanged
var shot_cinematic: bool = false # victory / finisher / intro beats use the flatter cinematic lens
const BEAT_SHOTS: Array[String] = ["parry_two_shot", "guard_break_low"]
const BEAT_MOMENTS: Array[String] = ["parry", "guard_break"]
const CINEMATIC_MOMENTS: Array[String] = ["ko", "defeat", "ultimate", "boss_phase2"]
var shot_dist: float = 1.0      # spring arm length multiplier
var shot_height: float = 1.0    # pivot height multiplier
var shot_pitch: float = 0.0     # degrees added
var shot_lag: float = 0.0       # seconds of whip lag

# Speed tunnel strength right now, 0..1.
var speed_amount: float = 0.0

var _shot_time: float = 0.0
var _shot_rank: int = 0
var _shot_gap_left: float = 0.0
var _tunnel: MeshInstance3D = null
var shot_side: float = 0.0 # sideways pivot shift of a close-up beat (m)
var _beat_sign: float = 1.0
var _speed_flash: float = 0.0
var _speed_gap: float = 0.0
var _speed_was_fast: bool = false
var _tunnel_mat: ShaderMaterial = null
var _dash_clock: float = 0.0

var _current: Dictionary = {}
var _from: Dictionary = {}
var _to: Dictionary = {}
var _blend_left: float = 0.0
var _blend_len: float = 0.0
# How the current beat leaves: the same blend it arrived with.
var _blend_out: float = 0.0
var _cooldowns: Dictionary = {}
# Rank of the grade on screen: a smaller beat never cuts over a bigger one.
var _priority: int = 0
const MATERIAL_CACHE_MS: int = 6000
var _mat_cache: Array = []
var _mat_cache_at: int = 0
var _recoloured: Array = []     # [material, original, graded]
var _fog_saved: Variant = null
var _fog_graded: Color = Color.BLACK
# The region's colour LUT is off while a grade shows: it would tint the grade.
var _lut_saved: Variant = null
var _grain_clock: float = 0.0
var _rng := RandomNumberGenerator.new()
var _last_usec: int = 0

func setup(p_player: Node3D, p_combat: Node, p_studio: Control) -> void:
	player = p_player
	combat = p_combat
	studio = p_studio
	name = "FightDirector"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	show_behind_parent = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 12
	if DisplayServer.get_name() == "headless":
		Grade.use_scratch_dir()
	_current = Grade.globals_of({})
	# Read now, not at the first clash of a fight.
	Grade.moments()
	Grade.shots()
	for grade_file in Grade.names():
		Grade.load_grade(grade_file)
	_push(_current)
	_build_tunnel()
	impacts = ImpactFx.new()
	impacts.setup(player)
	add_child(impacts)
	gore.setup(player)

func _exit_tree() -> void:
	# The globals outlive this scene: never leave a grade behind.
	_push(Grade.globals_of({}))
	_restore_materials()

func _build_tunnel() -> void:
	if player == null or player.camera == null:
		return
	var tube := CylinderMesh.new()
	tube.top_radius = 1.7
	tube.bottom_radius = 1.7
	tube.height = 7.0
	tube.radial_segments = 24
	tube.rings = 0
	tube.cap_top = false
	tube.cap_bottom = false
	_tunnel_mat = ShaderMaterial.new()
	_tunnel_mat.shader = load("res://speed_tunnel.gdshader")
	_tunnel_mat.render_priority = 3
	_tunnel = MeshInstance3D.new()
	_tunnel.name = "SpeedTunnel"
	_tunnel.mesh = tube
	_tunnel.material_override = _tunnel_mat
	_tunnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tunnel.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_tunnel.position = Vector3(0.0, 0.0, -4.2)
	_tunnel.rotation.x = -PI * 0.5
	_tunnel.visible = false
	player.camera.add_child(_tunnel)

func _tune(key: String, fallback: float) -> float:
	if player == null or player.data_store == null:
		return fallback
	return player.data_store.tuning_get(key, fallback)

func enabled() -> bool:
	return player != null and player.data_store != null and player.data_store.tuning_bool("fx_beat_grades", true)

# A fight moment. Returns false when it is unknown or still cooling down.
func moment(id: String) -> bool:
	var spec: Variant = Grade.moments().get(id, null)
	if not (spec is Dictionary):
		return false
	var now: int = Time.get_ticks_msec()
	if now < int(_cooldowns.get(id, 0)):
		return false
	var cool_s: float = float(spec.get("cooldown", 0.0))
	if BEAT_MOMENTS.has(id):
		cool_s = _tune("beat_cooldown_s", 1.3) # the close-up beats share one slider
	_cooldowns[id] = now + int(cool_s * 1000.0)
	last_moment = id
	if player.tricks.enabled() and player.tricks.MOMENTS.has(id) and not CINEMATIC_MOMENTS.has(id): # an ordinary moment: one trick or none
		player.tricks.begin(id)
		return true
	var camera_shot: String = str(spec.get("camera", ""))
	if camera_shot != "":
		if start_shot(camera_shot, int(spec.get("priority", 0))):
			player.tricks.on("shot")
			shot_cinematic = CINEMATIC_MOMENTS.has(id)
			_pose_shot()
	var wanted: String = str(spec.get("grade", ""))
	var rank: int = int(spec.get("priority", 0))
	if wanted != "" and enabled() and preview_name == "" and (grade_name == "" or rank >= _priority):
		if show_grade(wanted, float(spec.get("seconds", 1.0)), float(spec.get("blend", 0.0))):
			_priority = rank
			player.tricks.on("grade")
			_blend_out = float(spec.get("blend", 0.0))
	return true

func clear_cooldowns() -> void:
	_cooldowns.clear()
	_shot_gap_left = 0.0

# Starts a camera shot. A shot already running, or the pause after one, only
# gives way to a bigger beat. forced is the Tab 5 TEST button.
func start_shot(wanted: String, rank: int = 0, forced: bool = false) -> bool:
	if not Grade.shots().has(wanted) or _tune("cam_drama", 0.8) <= 0.0:
		return false
	if not forced and (shot_name != "" or _shot_gap_left > 0.0) and rank <= _shot_rank:
		return false
	shot_name = wanted
	_beat_sign = 1.0 if randf() < 0.5 else -1.0 # the dutch roll tilts either way (+-)
	_shot_rank = rank
	_shot_time = 0.0
	if wanted == "super_cutin":
		A4Anim.freeze(_tune("a5_cutin_hold", 5.0)) # the held drawing: the pose stops for a few frames while the lens pushes in
	_pose_shot()
	return true

func cancel_shot() -> void:
	if shot_name != "" and player != null and player.has_method("camera_beat_end"):
		player.camera_beat_end()
	shot_name = ""
	shot_weight = 0.0
	shot_roll = 0.0
	shot_fov = 0.0
	shot_cinematic = false
	shot_dist = 1.0
	shot_height = 1.0
	shot_pitch = 0.0
	shot_lag = 0.0
	shot_side = 0.0

# A region change or duel reset ends the whole beat.
func reset_beat() -> void:
	cancel_shot()
	_shot_gap_left = 0.0
	clear_grade()
	_mat_cache = []
	_walk_at = -1
	if impacts != null:
		impacts.clear()
	gore.wipe()

# The data shot, with the close-up beat numbers replaced by their sliders (distance in metres over the TPP arm).
func _shot_spec(shot_id: String) -> Dictionary:
	var spec: Dictionary = (Grade.shots()[shot_id] as Dictionary).duplicate()
	var arm: float = maxf(0.5, _tune("cam_tpp_dist", 3.0))
	if shot_id == "parry_two_shot":
		spec["dist"] = _tune("beat_parry_dist", 1.85) / arm
		spec["fov"] = _tune("beat_parry_fov", 40.0)
		spec["roll"] = _tune("beat_parry_dutch", 6.0) * _beat_sign
		spec["seconds"] = _tune("beat_parry_f", 13.0) / 60.0 + _tune("beat_return_s", 0.165)
		spec["ease_out"] = _tune("beat_return_s", 0.165)
		spec["side"] = _tune("beat_parry_side", 0.6) * _beat_sign
	elif shot_id == "guard_break_low":
		spec["dist"] = _tune("beat_guard_dist", 2.0) / arm
		spec["fov"] = _tune("beat_guard_fov", 42.0)
		spec["seconds"] = _tune("beat_guard_f", 10.0) / 60.0 + _tune("beat_return_s", 0.165)
		spec["ease_out"] = _tune("beat_return_s", 0.165)
	return spec

func _pose_shot() -> void:
	var spec: Dictionary = _shot_spec(shot_name)
	var seconds: float = float(spec.get("seconds", 1.0))
	var rise: float = clampf(_shot_time / maxf(0.001, float(spec.get("ease_in", 0.1))), 0.0, 1.0)
	var fall: float = clampf((seconds - _shot_time) / maxf(0.001, float(spec.get("ease_out", 0.25))), 0.0, 1.0)
	var drama: float = clampf(_tune("cam_drama", 0.8), 0.0, 1.0)
	# A shot reads from its first frame; the camera's own smoothing softens it.
	var w: float = drama * (1.0 if _shot_time <= 0.0 else minf(rise, fall))
	shot_weight = w
	shot_roll = float(spec.get("roll", 0.0)) * w
	shot_fov = float(spec.get("fov", 0.0))
	if shot_cinematic and _tune("cam_cinematic_fov", 40.0) > 0.0:
		shot_fov = _tune("cam_cinematic_fov", 40.0) # a flatter lens for victory, finisher and intro beats; combat FOV is untouched
	if shot_name == "super_cutin":
		shot_fov = clampf(_tune("a5_cutin_fov", 40.0), 35.0, 45.0)
		shot_roll = _tune("a5_cutin_roll", 9.0) * w
	shot_dist = lerpf(1.0, float(spec.get("dist", 1.0)), w)
	shot_height = lerpf(1.0, float(spec.get("height", 1.0)), w)
	shot_pitch = float(spec.get("pitch", 0.0)) * w
	shot_lag = float(spec.get("lag", 0.0)) * w
	shot_side = float(spec.get("side", 0.0)) * w

func _advance_shot(dt: float) -> void:
	_shot_gap_left = maxf(0.0, _shot_gap_left - dt)
	if shot_name == "":
		if _shot_gap_left <= 0.0:
			_shot_rank = 0
		return
	_shot_time += dt
	if _shot_time >= float(_shot_spec(shot_name).get("seconds", 1.0)):
		var was_beat: bool = BEAT_SHOTS.has(shot_name)
		cancel_shot()
		_shot_gap_left = _tune("beat_cooldown_s", 1.3) if was_beat else _tune("cam_shot_gap", 2.0)
		return
	_pose_shot()

# C1 stage 4: tells the arena shader where the player is on screen, so walls and pillars in front of them dither away.
func _advance_occlude() -> void:
	if player == null or player.camera == null or not is_instance_valid(player.camera):
		return
	var radius: float = _tune("c1_occlude_radius", 0.2)
	if player.fpp_blend > 0.3 or _tune("c1_occlude", 1.0) < 0.5:
		radius = 0.0
	var head: Vector3 = player.global_position + Vector3(0.0, 1.1, 0.0)
	var vp: Vector2 = player.get_viewport().get_visible_rect().size
	var uv: Vector2 = player.camera.unproject_position(head) / Vector2(maxf(1.0, vp.x), maxf(1.0, vp.y))
	var depth: float = -(player.camera.global_transform.affine_inverse() * head).z
	ArenaCelScript.set_occlude_focus(uv, depth, radius, _tune("c1_occlude_max", 0.9))

# Streaks and dash ink copies while the fighter is dashing or flying.
func _advance_speed(dt: float) -> void:
	if _tunnel == null or player.data_store == null:
		return
	var dashing: bool = int(player.state) == int(player.MoveState.DASH)
	var fast_now: bool = dashing or player.velocity.length() > _tune("fx_speed_line_ms", 14.0)
	# C1: the lines are a flash of 6-10 frames at the start of a dash / burst / fast move, not a sustained tunnel.
	if fast_now and not _speed_was_fast and _speed_gap <= 0.0:
		_speed_flash = _tune("fx_speed_flash_s", 0.15)
		_speed_gap = 0.6 # no strobing: a new flash needs a pause
	_speed_was_fast = fast_now
	var fast: bool = fast_now and _speed_flash > 0.0
	_speed_flash = maxf(0.0, _speed_flash - dt)
	_speed_gap = maxf(0.0, _speed_gap - dt)
	var charge_power: float = _tune("a5_charge_lines", 0.6) if VrmFighter.is_charging(player) else 0.0
	var on: bool = (fast or charge_power > 0.0) and player.data_store.tuning_bool("fx_speed_lines", true) and player.data_store.quality_tier_index() in [1, 2, 3] # TARGET draws its own (target_dash.gdshader)
	speed_amount = move_toward(speed_amount, 1.0 if on else 0.0, dt * (12.0 if on else 5.0))
	_tunnel.visible = speed_amount > 0.01
	if _tunnel.visible:
		_tunnel_mat.set_shader_parameter("width_k", _tune("fx_speed_width", 0.5))
		_tunnel_mat.set_shader_parameter("margin", _tune("fx_speed_margin", 0.18))
		_tunnel_mat.set_shader_parameter("intensity", speed_amount * (_tune("fx_speed_strength", 0.7) if fast else charge_power))
	_dash_clock += dt
	if dashing and _dash_clock >= DASH_STEP_S and player.punch_fx != null:
		_dash_clock = 0.0
		player.punch_fx.dash_multiples(player.global_position, player.velocity)


# Cuts (blend 0) or blends to a grade; seconds 0 holds it until cleared.
func show_grade(wanted: String, seconds: float, blend: float = 0.0) -> bool:
	var grade: Dictionary = Grade.load_grade(wanted)
	if grade.is_empty():
		return false
	grade_name = wanted
	time_left = seconds
	_start_blend(Grade.globals_of(grade, player.data_store.quality_tier_index() > 0), blend)
	vignette = Grade.num(grade, "vignette")
	grain = Grade.num(grade, "grain")
	if player.data_store.quality_tier_index() == 0:
		grain = 0.0
	_recolour(grade)
	return true

func clear_grade(blend: float = 0.0) -> void:
	grade_name = ""
	_priority = 0
	time_left = 0.0
	vignette = 0.0
	grain = 0.0
	_start_blend(Grade.globals_of({}), blend)
	_restore_materials()

# The Tab 5 editor: hold a grade while its sliders move ("" lets go).
func set_preview(wanted: String) -> void:
	preview_name = wanted
	if wanted == "":
		clear_grade()
	else:
		show_grade(wanted, 0.0)

# Re-applies the held grade after one of its values changed.
func refresh() -> void:
	if grade_name != "":
		show_grade(grade_name, time_left)

func _start_blend(target: Dictionary, seconds: float) -> void:
	_to = target
	_blend_len = seconds
	_blend_left = seconds
	if seconds <= 0.0:
		_current = target.duplicate()
		_push(_current)
		return
	_from = _current.duplicate()
	# Coming from no grade, only the strength needs to travel; from a grade to
	# none, the colours stay while the strength falls.
	if float(_from.get("grade_strength", 0.0)) <= 0.0:
		_from = target.duplicate()
		_from["grade_strength"] = 0.0
	elif float(target.get("grade_strength", 0.0)) <= 0.0:
		_to = _from.duplicate()
		_to["grade_strength"] = 0.0

func _push(values: Dictionary) -> void:
	for key in values:
		RenderingServer.global_shader_parameter_set(key, values[key])

# The strength the shaders are using right now.
func strength() -> float:
	return float(_current.get("grade_strength", 0.0))

# Engine materials and fog have no grade in their shader, so their colours are
# swapped on the cut and put back afterwards. The region LUT steps aside too.
func _recolour(grade: Dictionary) -> void:
	_restore_materials()
	if studio == null or not is_inside_tree():
		return
	var scene: Node = studio.get_parent()
	for base in _engine_materials(scene):
		var original: Color = base.albedo_color
		var graded: Color = Grade.apply_to(original, grade)
		base.albedo_color = graded
		_recoloured.append([base, original, graded])
	var world := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world != null and world.environment != null:
		_fog_saved = world.environment.fog_light_color
		_fog_graded = Grade.apply_to(_fog_saved, grade)
		world.environment.fog_light_color = _fog_graded
		_lut_saved = world.environment.adjustment_enabled
		world.environment.adjustment_enabled = false

# Every StandardMaterial3D the scene draws with. Walking the whole tree costs a frame (50 ms on the Redmi, at a clash or a
# parry), so a beat only ever reads the list: it is rebuilt a slice per frame between beats, and at once only when there is none.
# What stands under a node with the meta "own_colours" is never graded and never searched: listing the drowned country at an ultimate took 8 to 10 ms on a computer, and nothing in it is graded.
const WALK_PER_FRAME: int = 120
var _walk: Array = []
var _walk_at: int = -1
var _walk_seen: Dictionary = {}

func _engine_materials(scene: Node) -> Array:
	if _mat_cache.is_empty():
		_mat_cache_at = Time.get_ticks_msec()
		var seen: Dictionary = {}
		var left: Array = [scene]
		while not left.is_empty():
			_walk_one(left, seen)
		_mat_cache = seen.keys()
	return _mat_cache.filter(func(m: Variant) -> bool: return is_instance_valid(m))

func _walk_one(left: Array, seen: Dictionary) -> void:
	var node: Variant = left.pop_back()
	if not is_instance_valid(node) or (node as Node).has_meta("own_colours"):
		return
	if node is GeometryInstance3D:
		_collect_materials(node as GeometryInstance3D, seen)
	left.append_array((node as Node).get_children())

func _collect_materials(geo: GeometryInstance3D, seen: Dictionary) -> void:
	var list: Array = [geo.material_override]
	if geo is MeshInstance3D and (geo as MeshInstance3D).mesh != null:
		var mi := geo as MeshInstance3D
		for surface in range(mi.mesh.get_surface_count()):
			list.append(mi.get_active_material(surface))
	for entry in list:
		var mat := entry as Material
		while mat != null:
			if mat is BaseMaterial3D:
				seen[mat] = true
			mat = mat.next_pass

func _advance_material_walk() -> void:
	if grade_name != "" or studio == null or not is_inside_tree():
		return
	if _walk_at < 0:
		if not _mat_cache.is_empty() and Time.get_ticks_msec() - _mat_cache_at < MATERIAL_CACHE_MS:
			return
		if studio.has_method("arena_loading") and studio.arena_loading():
			return
		_walk = [studio.get_parent()]
		_walk_seen = {}
		_walk_at = 0
		return
	for _i in range(WALK_PER_FRAME):
		if _walk.is_empty():
			break
		_walk_one(_walk, _walk_seen)
	if _walk.is_empty():
		_mat_cache = _walk_seen.keys()
		_mat_cache_at = Time.get_ticks_msec()
		_walk = []
		_walk_seen = {}
		_walk_at = -1

func _restore_materials() -> void:
	for entry in _recoloured:
		var base: BaseMaterial3D = entry[0]
		if not is_instance_valid(base):
			continue
		# Only undo our own change: code may have recoloured it since.
		var now: Color = base.albedo_color
		var graded: Color = entry[2]
		if Color(now.r, now.g, now.b).is_equal_approx(Color(graded.r, graded.g, graded.b)):
			var original: Color = entry[1]
			base.albedo_color = Color(original.r, original.g, original.b, now.a)
	_recoloured.clear()
	if _fog_saved != null and is_inside_tree():
		var world := studio.get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
		if world != null and world.environment != null:
			if world.environment.fog_light_color.is_equal_approx(_fog_graded):
				world.environment.fog_light_color = _fog_saved
			if not world.environment.adjustment_enabled:
				world.environment.adjustment_enabled = bool(_lut_saved)
		_fog_saved = null

func _process(delta: float) -> void:
	gore.tick()
	if not StallLog.on:
		_do_process(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_process(delta)
	StallLog.add("camera director", t0)

func _do_process(_delta: float) -> void:
	# Wall clock: hitstop and slow motion must not stretch a cut.
	var now: int = Time.get_ticks_usec()
	var dt: float = float(now - _last_usec) / 1000000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	advance(dt, get_tree().paused)

func advance(dt: float, paused: bool = false) -> void:
	if _blend_left > 0.0:
		_blend_left = maxf(0.0, _blend_left - dt)
		var w: float = 1.0 - _blend_left / maxf(0.001, _blend_len)
		for key in _to:
			_current[key] = lerp(_from.get(key, _to[key]), _to[key], w)
		_push(_current)
	if paused:
		return
	_advance_shot(dt)
	_advance_speed(dt)
	_advance_occlude()
	_advance_material_walk()
	# The editor's preview comes back after a region change cleared it.
	if preview_name != "" and grade_name == "":
		show_grade(preview_name, 0.0)
	if time_left > 0.0 and preview_name == "":
		time_left -= dt
		if time_left <= 0.0:
			clear_grade(_blend_out)
	if grain > 0.0:
		_grain_clock += dt
		if _grain_clock >= 1.0 / GRAIN_FPS:
			_grain_clock = fmod(_grain_clock, 1.0 / GRAIN_FPS)
			RenderingServer.global_shader_parameter_set("grade_seed", float(_rng.randi_range(0, 9999)))
