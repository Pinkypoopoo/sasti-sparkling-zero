extends Control

# Fight direction. Combat calls moment(id); data/grades/moments.json says which
# colour grade that moment cuts to, for how long, and which camera shot goes with
# it. The grade is a handful of global shader values, so a hard cut is free. The
# dark screen edges and grain are two quads on the existing HUD canvas, drawn
# behind the HUD: no post-processing pass and no new CanvasLayer.

const Grade := preload("res://grade.gd")

const GRAIN_FPS: float = 12.0
const GRAIN_ALPHA: float = 0.16
const GRAIN_PX: int = 192

var player: Node3D = null
var studio: Control = null
var combat: Node = null

var grade_name: String = ""     # "" = no grade
var preview_name: String = ""   # held by the Tab 5 editor until cleared
var time_left: float = 0.0
var vignette: float = 0.0
var grain: float = 0.0
# What the last moment() asked for, for the camera and the tests.
var last_moment: String = ""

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
	var wanted: String = str(spec.get("grade", ""))
	var rank: int = int(spec.get("priority", 0))
	if wanted != "" and enabled() and preview_name == "" and (grade_name == "" or rank >= _priority):
		if show_grade(wanted, float(spec.get("seconds", 1.0)), float(spec.get("blend", 0.0))):
			_priority = rank
			_blend_out = float(spec.get("blend", 0.0))
	return true

func clear_cooldowns() -> void:
	_cooldowns.clear()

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
