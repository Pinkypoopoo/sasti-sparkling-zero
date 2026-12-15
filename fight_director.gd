extends Control

# Fight direction. Combat calls moment(id); data/grades/moments.json says which
# colour grade that moment cuts to, for how long, and which camera shot goes with
# it. The grade is a handful of global shader values, so a hard cut is free. The
# dark screen edges and grain are two quads on the existing HUD canvas, drawn
# behind the HUD: no post-processing pass and no new CanvasLayer.
# Camera shots are only offsets (shot_*) that the player camera adds to its own
# framing, so nothing has to be saved or restored when one ends.

const Grade := preload("res://grade.gd")
const ImpactFx := preload("res://impact_fx.gd")

const GRAIN_FPS: float = 12.0
const GRAIN_ALPHA: float = 0.16
const GRAIN_PX: int = 192
# Ink copies left behind a dash, per second.
const DASH_STEP_S: float = 1.0 / 12.0

var player: Node3D = null
# Wall slams and blood.
var impacts: Node3D = null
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
var _recoloured: Array = []     # [material, original, graded]
var _fog_saved: Variant = null
var _fog_graded: Color = Color.BLACK
# The region's colour LUT is off while a grade shows: it would tint the grade.
var _lut_saved: Variant = null
var _vignette_tex: GradientTexture2D = null
var _grain_tex: ImageTexture = null
var _grain_clock: float = 0.0
var _grain_offset: Vector2 = Vector2.ZERO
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
	_build_textures()
	_current = Grade.globals_of({})
	_push(_current)
	_build_tunnel()
	impacts = ImpactFx.new()
	impacts.setup(player)
	add_child(impacts)

func _exit_tree() -> void:
	# The globals outlive this scene: never leave a grade behind.
	_push(Grade.globals_of({}))
	_restore_materials()

func _build_textures() -> void:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.05), Color(1, 1, 1, 1)])
	_vignette_tex = GradientTexture2D.new()
	_vignette_tex.gradient = ramp
	_vignette_tex.fill = GradientTexture2D.FILL_RADIAL
	_vignette_tex.fill_from = Vector2(0.5, 0.5)
	_vignette_tex.fill_to = Vector2(1.08, 0.82)
	_vignette_tex.width = 256
	_vignette_tex.height = 144
	var image := Image.create(GRAIN_PX, GRAIN_PX, false, Image.FORMAT_RGBA8)
	for y in range(GRAIN_PX):
		for x in range(GRAIN_PX):
			var v: float = 1.0 if _rng.randf() < 0.5 else 0.0
			image.set_pixel(x, y, Color(v, v, v, _rng.randf()))
	_grain_tex = ImageTexture.create_from_image(image)

# One open tube hung on the camera; hidden (and free) while there is no speed.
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
	_cooldowns[id] = now + int(float(spec.get("cooldown", 0.0)) * 1000.0)
	last_moment = id
	var camera_shot: String = str(spec.get("camera", ""))
	if camera_shot != "":
		start_shot(camera_shot, int(spec.get("priority", 0)))
	var wanted: String = str(spec.get("grade", ""))
	var rank: int = int(spec.get("priority", 0))
	if wanted != "" and enabled() and preview_name == "" and (grade_name == "" or rank >= _priority):
		if show_grade(wanted, float(spec.get("seconds", 1.0)), float(spec.get("blend", 0.0))):
			_priority = rank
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
	_shot_rank = rank
	_shot_time = 0.0
	_pose_shot()
	return true

func cancel_shot() -> void:
	shot_name = ""
	shot_weight = 0.0
	shot_roll = 0.0
	shot_fov = 0.0
	shot_dist = 1.0
	shot_height = 1.0
	shot_pitch = 0.0
	shot_lag = 0.0

# A region change or duel reset ends the whole beat.
func reset_beat() -> void:
	cancel_shot()
	_shot_gap_left = 0.0
	clear_grade()
	if impacts != null:
		impacts.clear()

func _pose_shot() -> void:
	var spec: Dictionary = Grade.shots()[shot_name]
	var seconds: float = float(spec.get("seconds", 1.0))
	var rise: float = clampf(_shot_time / maxf(0.001, float(spec.get("ease_in", 0.1))), 0.0, 1.0)
	var fall: float = clampf((seconds - _shot_time) / maxf(0.001, float(spec.get("ease_out", 0.25))), 0.0, 1.0)
	var drama: float = clampf(_tune("cam_drama", 0.8), 0.0, 1.0)
	# A shot reads from its first frame; the camera's own smoothing softens it.
	var w: float = drama * (1.0 if _shot_time <= 0.0 else minf(rise, fall))
	shot_weight = w
	shot_roll = float(spec.get("roll", 0.0)) * w
	shot_fov = float(spec.get("fov", 0.0))
	shot_dist = lerpf(1.0, float(spec.get("dist", 1.0)), w)
	shot_height = lerpf(1.0, float(spec.get("height", 1.0)), w)
	shot_pitch = float(spec.get("pitch", 0.0)) * w
	shot_lag = float(spec.get("lag", 0.0)) * w

func _advance_shot(dt: float) -> void:
	_shot_gap_left = maxf(0.0, _shot_gap_left - dt)
	if shot_name == "":
		if _shot_gap_left <= 0.0:
			_shot_rank = 0
		return
	_shot_time += dt
	if _shot_time >= float(Grade.shots()[shot_name].get("seconds", 1.0)):
		cancel_shot()
		_shot_gap_left = _tune("cam_shot_gap", 2.0)
		return
	_pose_shot()

# Streaks and dash ink copies while the fighter is dashing or flying.
func _advance_speed(dt: float) -> void:
	if _tunnel == null or player.data_store == null:
		return
	var dashing: bool = int(player.state) == int(player.MoveState.DASH)
	var fast: bool = dashing or player.velocity.length() > _tune("fx_speed_threshold", 16.0)
	var on: bool = fast and player.data_store.tuning_bool("fx_speed_lines", true) and player.data_store.quality_tier_index() > 0
	speed_amount = move_toward(speed_amount, 1.0 if on else 0.0, dt * (12.0 if on else 5.0))
	_tunnel.visible = speed_amount > 0.01
	if _tunnel.visible:
		_tunnel_mat.set_shader_parameter("intensity", speed_amount * _tune("fx_speed_strength", 0.7))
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
	_start_blend(Grade.globals_of(grade), blend)
	vignette = Grade.num(grade, "vignette")
	grain = Grade.num(grade, "grain")
	if player.data_store.quality_tier_index() == 0:
		grain = 0.0
	_recolour(grade)
	queue_redraw()
	return true

func clear_grade(blend: float = 0.0) -> void:
	grade_name = ""
	_priority = 0
	time_left = 0.0
	vignette = 0.0
	grain = 0.0
	_start_blend(Grade.globals_of({}), blend)
	_restore_materials()
	queue_redraw()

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
	var seen: Dictionary = {}
	for node in scene.find_children("*", "GeometryInstance3D", true, false):
		var geo := node as GeometryInstance3D
		var list: Array = [geo.material_override]
		if geo is MeshInstance3D and (geo as MeshInstance3D).mesh != null:
			var mi := geo as MeshInstance3D
			for s in range(mi.mesh.get_surface_count()):
				list.append(mi.get_active_material(s))
		for entry in list:
			var mat := entry as Material
			while mat != null:
				if mat is BaseMaterial3D and not seen.has(mat):
					seen[mat] = true
					var base := mat as BaseMaterial3D
					var original: Color = base.albedo_color
					var graded: Color = Grade.apply_to(original, grade)
					base.albedo_color = graded
					_recoloured.append([base, original, graded])
				mat = mat.next_pass
	var world := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world != null and world.environment != null:
		_fog_saved = world.environment.fog_light_color
		_fog_graded = Grade.apply_to(_fog_saved, grade)
		world.environment.fog_light_color = _fog_graded
		_lut_saved = world.environment.adjustment_enabled
		world.environment.adjustment_enabled = false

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

func _process(_delta: float) -> void:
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
			_grain_offset = Vector2(_rng.randi_range(0, GRAIN_PX - 1), _rng.randi_range(0, GRAIN_PX - 1))
			queue_redraw()

func _draw() -> void:
	var view: Vector2 = get_viewport_rect().size
	if vignette > 0.0 and grade_name != "":
		var lo: Color = Grade.color(Grade.load_grade(grade_name), "lo")
		draw_texture_rect(_vignette_tex, Rect2(Vector2.ZERO, view), false, Color(lo.r * 0.4, lo.g * 0.4, lo.b * 0.4, vignette))
	if grain > 0.0:
		draw_texture_rect(_grain_tex, Rect2(-_grain_offset, view + _grain_offset), true, Color(1, 1, 1, grain * GRAIN_ALPHA))
