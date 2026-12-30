extends Node

# Applies the assigned looks to the live scene: environment, sky, sun, global
# shader values, lighting tunables, the arena batch and each fighter. Looks are
# data, so this is the only place that knows what a key drives.

const LookLibrary := preload("res://look_library.gd")
const BRUSH: Texture2D = preload("res://ui/ink/brush.png")
static var _brush: Texture2D = null

# The painted dry brush with its smaller copies, made here once: far walls would flicker without them.
static func brush_texture() -> Texture2D:
	if _brush == null:
		var picture: Image = BRUSH.get_image()
		if picture == null or picture.is_empty(): # the headless renderer keeps no pictures
			return BRUSH
		if picture.is_compressed():
			picture.decompress()
		picture.convert(Image.FORMAT_L8)
		picture.generate_mipmaps()
		_brush = ImageTexture.create_from_image(picture)
	return _brush
const SKY_SHADER := preload("res://look_sky.gdshader")
const LookFx := preload("res://look_fx.gd")
const LightShafts := preload("res://light_shafts.gd")
const A5Fx := preload("res://a5_fx.gd")
const ArenaCelScript := preload("res://arena_cel.gd")
const Skyline := preload("res://skyline.gd")
const TargetLook := preload("res://target_look.gd")
const INK_V2_FILE: String = "res://data/ink_v2_looks.json"
const PHASE_KEYS: Dictionary = {"sky_top": "p2_sky_top", "sky_horizon": "p2_sky_horizon",
	"fog_color": "p2_fog_color", "key_color": "p2_key_color", "shadow_tint": "p2_shadow_tint"}
const PHASE_BLEND_S: float = 1.4
const CHARACTER_REFRESH_S: float = 0.5
# Fighters are re-painted on a change; this often regardless, in case a slot or
# weapon swap added a mesh.
const CHARACTER_FORCE_S: float = 3.0
const PHASE_STEPS: float = 4.0

var studio: Node = null
var player: Node = null
var region: int = 0
var phase_blend: float = 0.0
var sky_material: ShaderMaterial = null
var fx_guard: Node = null
var shafts: Node3D = null
var a5_fx: Node3D = null
var _applied: Dictionary = {}
var _fighter_timer: float = 0.0
var ab_off: String = "" # benchmark A/B only: "clouds", "hatch" or "near_cut"
var _fighter_state: Array = []
var _force_left: float = 0.0
# Dirty flags: what was last written, so an unchanged value is never written again.
var _painted: Dictionary = {}
var _step_applied: Dictionary = {}

func setup(p_studio: Node, p_player: Node) -> void:
	studio = p_studio
	player = p_player
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		LookLibrary.use_scratch_dir()
	fx_guard = LookFx.new()
	fx_guard.setup(player)
	add_child(fx_guard)

func look() -> Dictionary:
	return LookLibrary.region_look(region)

func apply_region(idx: int) -> void:
	region = clampi(idx, 0, 2)
	phase_blend = 0.0
	apply()

# Full push of the region look. Cheap enough to run on every editor drag.
func apply() -> void:
	var data: Dictionary = _blended()
	_write_shared(data)
	var atmo: Dictionary = LookLibrary.atmosphere(data)
	var env: Environment = studio.world_env.environment if studio.world_env else null
	if env != null:
		if env.sky != null:
			if sky_material == null or env.sky.sky_material != sky_material:
				sky_material = ShaderMaterial.new()
				sky_material.shader = SKY_SHADER
				env.sky.sky_material = sky_material
			for key in ["sky_top", "sky_horizon", "sky_ground"]:
				_sky(key, atmo[key])
			_sky("cloud_color", LookLibrary.color(data, "cloud_color"))
			_sky("cloud_amount", 0.0 if ab_off == "clouds" else LookLibrary.num(data, "cloud_amount", 0.5))
			_sky("sun_color", atmo["sun_color"])
			_sky("sun_dir", LookLibrary.sun_vector(data))
			_sky("a5_paint", player.data_store.tuning_get("a5_sky_paint", 1.0) * player.data_store.low_layer_share() if player != null and player.data_store != null else 0.0)
		env.ambient_light_color = atmo["ambient_color"]
		env.ambient_light_energy = atmo["ambient_energy"]
		env.fog_light_color = atmo["fog_color"]
		env.fog_density = atmo["fog_density"]
		env.fog_height = LookLibrary.num(data, "fog_height", 0.0)
		env.fog_height_density = LookLibrary.num(data, "fog_height_density", 0.0)
		env.fog_sky_affect = 0.2
	var sun: DirectionalLight3D = studio.sun_light
	if sun != null:
		var to_sun: Vector3 = LookLibrary.sun_vector(data)
		sun.global_basis = Basis.looking_at(-to_sun, Vector3.UP)
		sun.light_color = atmo["sun_color"]
		sun.light_energy = atmo["sun_energy"]
	studio.region_hud_accent = atmo["hud_accent"]
	_place_shafts(data, atmo)
	_place_skyline(data)
	_apply_a5(data)
	var angle: float = deg_to_rad(LookLibrary.num(data, "hatch_angle", 45.0))
	var hatch: float = 0.0 if ab_off == "hatch" else LookLibrary.num(data, "hatch_density", 1.0)
	RenderingServer.global_shader_parameter_set(&"anime_hatch", Vector4(hatch, cos(angle), sin(angle), 0.0))
	RenderingServer.global_shader_parameter_set(&"anime_outline_color", LookLibrary.color(data, "outline_color", Color.BLACK))
	RenderingServer.global_shader_parameter_set(&"arena_style", Vector4(LookLibrary.num(data, "wall_gradient"),
		LookLibrary.num(data, "edge_ink"), LookLibrary.num(data, "edge_rim"), LookLibrary.num(data, "edge_rim_gain")))
	if player.light_rig != null:
		player.light_rig.set_region_look(atmo)
	if player.dash_vfx != null:
		if player.dash_vfx.comic_layer != null:
			player.dash_vfx.comic_layer.max_share = player.data_store.tuning_get("fx_max_screen", 0.3)
		player.dash_vfx.set_fx_palette(LookLibrary.color(data, "fx_core"), LookLibrary.color(data, "fx_edge"))
	apply_characters(true)

# World direction toward the sun of the current region (key art and tests).
func sun_to_world() -> Vector3:
	return LookLibrary.sun_vector(_blended())

# The reference look's window light: shafts fall along the key light, from the wall on the sun's side.
func _place_shafts(data: Dictionary, atmo: Dictionary) -> void:
	if player == null or player.data_store == null or player.get_parent() == null:
		return
	if shafts == null or not is_instance_valid(shafts):
		shafts = LightShafts.new()
		shafts.name = "LightShafts"
		player.get_parent().add_child(shafts)
	var strength: float = player.data_store.tuning_get("ref_shaft_strength", 0.55) * player.data_store.low_layer_share()
	shafts.place(LookLibrary.sun_vector(data), player.arena_radius(), atmo["sun_color"], strength)

# A5 environment: the pooled mote / debris layers follow the look colours; the arena palette is two per-material uniforms.
func _apply_a5(data: Dictionary) -> void:
	if player == null or player.data_store == null or player.get_parent() == null:
		return
	if a5_fx == null or not is_instance_valid(a5_fx):
		a5_fx = A5Fx.new()
		a5_fx.setup(studio, player)
		player.get_parent().add_child(a5_fx)
	a5_fx.apply_look(data)
	var ds: Object = player.data_store
	var sketch: bool = ds.tuning_bool("ink_sketch", false)
	var desat: float = ds.tuning_get("a5_world_desat", 0.35)
	if sketch:
		desat = maxf(desat, ds.tuning_get("sketch_sat", 0.7)) # muted palette: flat desaturated colours
	ArenaCelScript.set_sketch(sketch)
	ArenaCelScript.set_floor(ds.tuning_get("c1_floor", 1.0) > 0.5)
	# The fade needs `discard`, about 1 ms on the Redmi (VISION_GAP section 6): LOW can leave it out.
	ArenaCelScript.set_occlude(ds.tuning_get("c1_occlude", 1.0) > 0.5 and (ds.quality_tier_index() > 0 or ds.tuning_bool("perf_low_occluder_fade", true)))
	var world := Vector4(desat, 0.0, ds.tuning_get("a5_flat_shadow", 0.6), 0.0)
	var paper := Vector4(ds.tuning_get("sketch_grain", 0.5) if sketch else 0.0, ds.tuning_get("sketch_lines", 0.5) if sketch else 0.0, 0.0, 0.0)
	for r in range(3):
		ArenaCelScript.material(r).set_shader_parameter("a5_world", world)
		ArenaCelScript.material(r).set_shader_parameter("sketch_world", paper)
	_apply_ink_comic(data)

# Block S "Ink Comic": the switch and sliders live in Tab 8, the palette in each region look (Tab 5, `ic_*`).
# Arena materials take their own region's palette; the fighters (one shared material) take the current region's.
var _ic_sig: Array = []

func _ink_comic_sig() -> Array:
	var ds: Object = player.data_store
	var sig: Array = [ds.tuning_bool("ink_comic", false), ds.tuning_bool("ink_v2", false), region]
	for key in CombatData.TUNING_SPEC:
		if str(key).begins_with("ic_") or str(key).begins_with("ic2_"):
			sig.append(ds.tuning_get(key))
	return sig

func _ic_color(data: Dictionary, key: String) -> Color:
	return LookLibrary.color(data, key, Color(str(LookLibrary.INK_COMIC_DEFAULTS[key])))

func _apply_ink_comic(data: Dictionary) -> void:
	if player == null or player.data_store == null:
		return
	var ds: Object = player.data_store
	var v2: bool = ds.tuning_bool("ink_v2", false)
	var on: bool = ds.tuning_bool("ink_comic", false) and not v2
	_ic_sig = _ink_comic_sig()
	ArenaCelScript.set_ink_comic(on, v2)
	if not (on or v2):
		if player.has_method("set_ink_comic"):
			player.set_ink_comic(false)
		return
	var angle: float = deg_to_rad(ds.tuning_get("ic_hatch_angle", 45.0))
	var dir := Vector2(cos(angle), sin(angle))
	var lines := Vector4(ds.tuning_get("ic_hatch_density", 26.0), ds.tuning_get("ic_hatch_width", 0.22), ds.tuning_get("ic_seam_m", 0.026), ds.tuning_get("ic_arena_hatch", 0.6))
	var shape := Vector4(ds.tuning_get("ic_tile_m", 2.0), ds.tuning_get("ic_pillar_w", 2.6), ds.tuning_get("ic_pillar_shade", 0.62), ds.tuning_get("ic_cracks", 0.35))
	for r in range(3):
		var look_r: Dictionary = data if r == region else in_ink_v2(LookLibrary.region_look(r), r)
		ArenaCelScript.set_ink_comic_values(r, {
			"ic_wall_lit": _ic_color(look_r, "ic_wall_lit"), "ic_wall_shade": _ic_color(look_r, "ic_wall_shade"),
			"ic_floor_lit": _ic_color(look_r, "ic_floor_lit"), "ic_floor_shade": _ic_color(look_r, "ic_floor_shade"),
			"ic_pillar_col": _ic_color(look_r, "ic_pillar"), "ic_ink_col": _ic_color(look_r, "ic_ink"),
			"ic_lines": lines, "ic_shape": shape, "ic_dir": dir,
			"ic2_floor_mid": LookLibrary.color(look_r, "ic_floor_mid", _ic_color(look_r, "ic_floor_shade")),
			"ic2_haze": LookLibrary.color(look_r, "ic_haze", _ic_color(look_r, "ic_wall_shade")),
			"ic2_depth": Vector4(ds.tuning_get("ic2_pool_m", 11.0), ds.tuning_get("ic2_pool_out_m", 24.0), ds.tuning_get("ic2_haze_m", 38.0), ds.tuning_get("ic2_haze", 0.55)) if look_r.has("ic_haze") else Vector4(0.0, 0.0, 9999.0, 0.0),
			"ic2_floor": Vector4(ds.tuning_get("ic2_crack_m", 3.4), ds.tuning_get("ic2_crack_w", 0.05), ds.tuning_get("ic2_crack_split", 0.6), 0.0),
			"ic2_wall": Vector4(ds.tuning_get("ic2_wall_foot", 1.1), ds.tuning_get("ic2_strokes", 5.0), ds.tuning_get("ic2_stroke_lit", 0.16), ds.tuning_get("ic2_stroke_dark", 0.5)),
			"ic2_light": Vector2(ds.tuning_get("ic2_light", 0.14), ds.tuning_get("ic2_light_m", 5.0)),
			"ic2_brush_tex": brush_texture(), "ic2_brush_m": ds.tuning_get("ic2_brush_m", 3.0),
			"ic2_edge": Vector2(ds.tuning_get("ic2_edge_w", 2.2), ds.tuning_get("ic2_uneven", 0.45))})
	if player.has_method("set_ink_comic"):
		player.set_ink_comic(on, ink_values(data), v2)

# Every fighter-side value of both ink looks (the compare view asks for them too).
func ink_values(data: Dictionary = {}) -> Dictionary:
	if data.is_empty():
		data = _blended()
	var ds: Object = player.data_store
	var angle: float = deg_to_rad(ds.tuning_get("ic_hatch_angle", 45.0))
	return {
		"ic_skin_lit": _ic_color(data, "ic_skin_lit"), "ic_skin_shade": _ic_color(data, "ic_skin_shade"),
		"ic_cloth_lit": _ic_color(data, "ic_cloth_lit"), "ic_cloth_shade": _ic_color(data, "ic_cloth_shade"),
		"ic_accent": _ic_color(data, "ic_accent"), "ic_rim": _ic_color(data, "ic_rim"), "ic_ink_fill": _ic_color(data, "ic_ink"),
		"ic_params": Vector4(ds.tuning_get("ic_rim_px", 1.5), ds.tuning_get("ic_dark_luma", 0.18), ds.tuning_get("ic_accent_sat", 0.3), ds.tuning_get("ic_accent_shade", 0.55)),
		"ic_hatch": Vector4(ds.tuning_get("ic_hatch_density", 26.0), ds.tuning_get("ic_hatch_width", 0.22), ds.tuning_get("ic_other_shade", 0.45), ds.tuning_get("ic_hatch_skin", 0.0)),
		"ic_hatch_dir": Vector2(cos(angle), sin(angle)), "ic_ink": _ic_color(data, "ic_ink"), "ic_ink_px": ds.tuning_get("ic_outline_px", 2.6),
		"ic2_front": ds.tuning_get("ic2_front", 1.1),
		"ic2_shape": Vector4(ds.tuning_get("ic2_black", 0.3), ds.tuning_get("ic2_brush", 0.12), ds.tuning_get("ic2_brush_n", 9.0), ds.tuning_get("ic2_contour", 0.45)),
		"ic2_tone": Vector4(ds.tuning_get("ic2_mute", 0.62), ds.tuning_get("ic2_shade", 0.52), ds.tuning_get("ic2_steps", 0.9), ds.tuning_get("ic2_shadow", 0.22)),
		"ic2_cloth": Vector4(ds.tuning_get("ic2_detail", 0.02), ds.tuning_get("ic2_dark_gain", 3.6), 0.0, ds.tuning_get("ic2_cloth_min", 0.012)),
		"ic2_key": Vector4(ds.tuning_get("ic2_rim_px", 1.8), ds.tuning_get("ic2_rim_break", 0.25), ds.tuning_get("ic2_rim_side", 1.0), 0.0), "ic2_key_col": _ic_color(data, "ic_rim"),
		"tg_key": LookLibrary.color(data, "tg_key", Color("#ffeed2")), "tg_shade": LookLibrary.color(data, "tg_shade", Color("#9e6675")), "tg_rim": LookLibrary.color(data, "tg_rim", Color("#ff5729")),
		"tg_light": Vector4(ds.tuning_get("target_key", 1.25), ds.tuning_get("target_rim", 2.0), ds.tuning_get("target_rim_w", 0.34), ds.tuning_get("target_face_cut", 0.0)),
		"tg_steel": Color(0.80, 0.76, 0.74, ds.tuning_get("target_metal_dark", 0.42)),
		"tg_metal": Vector4(ds.tuning_get("target_metal", 1.0), ds.tuning_get("target_scratch", 0.8), ds.tuning_get("target_dent", 1.0), ds.tuning_get("target_worn", 1.0)),
		"ic2_line": Vector4(ds.tuning_get("ic2_line_px", 4.2), ds.tuning_get("ic2_uneven", 0.45), ds.tuning_get("ic2_line_dark", 0.8), 11.0)}

# Any change to a sky value redraws its radiance map, so only real changes go in.
func _sky(param: String, value: Variant) -> void:
	if sky_material.get_shader_parameter(param) != value:
		sky_material.set_shader_parameter(param, value)

# Painted shadows and floor patterns are baked, so they follow on demand.
func rebake() -> void:
	if studio.arena_batch != null:
		studio.arena_batch.set_paint(LookLibrary.sun_vector(look()), int(LookLibrary.num(look(), "floor_pattern")))

# force = true rewrites everything (a look edit, the 3 s safety net); otherwise a
# fighter whose values and mesh layout are unchanged is skipped.
func apply_characters(force: bool = false) -> void:
	_paint_fighter(player.custom_model_root, LookLibrary.load_look(LookLibrary.assigned("hero")), force)
	var model: Node = player.get_parent().find_child("BossVeilModel", true, false)
	_paint_fighter(model, LookLibrary.load_look(LookLibrary.assigned("rival")), force)

func _paint_fighter(root: Node, data: Dictionary, force: bool) -> void:
	if root == null:
		return
	var rim: Color = LookLibrary.color(data, "char_rim_color")
	rim.a = LookLibrary.num(data, "char_rim_mix")
	var ink: Color = LookLibrary.color(data, "char_outline_color", Color.BLACK)
	ink.a = LookLibrary.num(data, "char_outline_mult", 1.0)
	if root == player.custom_model_root and player.fpp_lens_active():
		ink.a *= player.data_store.tuning_get("fpp_outline_mult", 1.5)
	var near_cut: float = 0.0
	if root == player.custom_model_root and player.fpp_lens_active() and (player.active_model_path == player.HERO_MODEL_PATH or player.VrmFighter.is_fighter(root)):
		near_cut = player.data_store.tuning_get("fpp_near_cut", 0.47)
		# A negative value tells the near-cut shader to keep the torso (Tab 8 "show torso").
		if player.tune_bool("fpp_show_torso", false):
			near_cut = -maxf(near_cut, 0.001)
	var cut_params := Vector4(0.0, 0.0, 1.0, 0.0)
	if near_cut != 0.0:
		var ds = player.data_store
		cut_params = Vector4(ds.tuning_get("fpp_sleeve_cap_m", 0.14), ds.tuning_get("fpp_outline_taper_m", 0.30), ds.tuning_get("fpp_outline_taper_min", 0.4), 0.0)
	var signature: Array = [rim, ink, near_cut, cut_params, ab_off, root.get_child_count(), root.get_instance_id()]
	if not force and _painted.get(root.get_instance_id(), []) == signature and (near_cut == 0.0 or player.near_cut_worn(root)):
		return
	_painted[root.get_instance_id()] = signature
	if root == player.custom_model_root:
		player.set_near_cut(root, near_cut != 0.0 or ab_off == "near_cut")
	for node in root.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).set_instance_shader_parameter("fpp_near", near_cut if near_cut == 0.0 or not player.legs_shown or not str(node.name).begins_with("Slot_LowerSkirt_") else -0.3)
		(node as MeshInstance3D).set_instance_shader_parameter("fpp_cut_params", cut_params)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.set_instance_shader_parameter("char_rim", Vector4(rim.r, rim.g, rim.b, rim.a))
		mi.set_instance_shader_parameter("char_outline", Vector4(ink.r, ink.g, ink.b, ink.a))

# Ink v2 brings its own colours for some regions (data/ink_v2_looks.json). The region's look itself is never touched.
var _v2_looks: Dictionary = {}

func in_ink_v2(data: Dictionary, idx: int) -> Dictionary:
	if player == null or player.data_store == null or not player.data_store.tuning_bool("ink_v2", false):
		return data
	if _v2_looks.is_empty():
		_v2_looks = JSON.parse_string(FileAccess.get_file_as_string(INK_V2_FILE))
	data = data.merged(_v2_looks.get(str(idx), {}), true)
	if player.data_store.quality_tier_index() == 4: # TARGET (target_look.gd): the same file's "t" entries on top
		data = data.merged(_v2_looks.get("t%d" % idx, {}), true)
		if idx == 2:
			data = data.merged(_v2_looks.get("t2_%d" % TargetLook.finish_of(player), {}), true)
	return data

func sun_direction() -> Vector3:
	return LookLibrary.sun_vector(_blended())

# The drawn horizon stands only in Ink v2 and only where one was made.
var skyline: Node3D = null

func _place_skyline(data: Dictionary) -> void:
	var wanted: bool = player.data_store.tuning_bool("ink_v2", false) and Skyline.has_region(region) and player.data_store.tuning_bool("ic2_skyline", true)
	var ring: float = player.arena_radius()
	if skyline != null and (not wanted or skyline.region != region or skyline.colours != str(data.get("sk_open", "")) + str(data.get("sk_far", "")) or not is_equal_approx(skyline.ring, ring)):
		skyline.queue_free()
		skyline = null
	if wanted and skyline == null and player.get_parent() != null:
		skyline = Skyline.new()
		skyline.build(region, ring, data)
		player.get_parent().add_child.call_deferred(skyline)
	if shafts != null and is_instance_valid(shafts):
		shafts.visible = not wanted # its bright slabs belong to the old walls
	# Two metres before the wall: there no block of any arena is cut (at 0.6 m half a slab of the Megastructure folded to the middle).
	ArenaCelScript.material(region).set_shader_parameter("ic2_ring", ring - 2.0 if wanted else 0.0)

func _blended() -> Dictionary:
	var data: Dictionary = in_ink_v2(look(), region)
	if phase_blend <= 0.0:
		return data
	var blend: float = _phase_step()
	var out: Dictionary = data.duplicate()
	for key in PHASE_KEYS:
		if data.has(PHASE_KEYS[key]):
			out[key] = "#" + LookLibrary.color(data, key).lerp(LookLibrary.color(data, PHASE_KEYS[key]), blend).to_html(false)
	return out

# The look owns the shared lighting values; remember what was written so a later
# difference can only mean a Tab 8 edit.
func _write_shared(data: Dictionary) -> void:
	for key in LookLibrary.SHARED_KEYS:
		if data.has(key):
			player.data_store.tuning[key] = float(data[key])
			_applied[key] = float(data[key])

# The light on the floor lies under the fight: between the two while they are close, else under the player.
var _pool_at: Vector2 = Vector2.INF

func _move_pool() -> void:
	var at: Vector3 = player.global_position
	var rival: Node3D = studio.combat.primary_rival() if studio.combat != null else null
	if rival != null and rival.global_position.distance_to(at) < 16.0:
		at = at.lerp(rival.global_position, 0.5)
	var flat := Vector2(at.x, at.z)
	if _pool_at.distance_to(flat) > 0.05:
		_pool_at = flat
		ArenaCelScript.material(region).set_shader_parameter("ic2_pool", flat)

func pull_tuning() -> void:
	var changed: Dictionary = {}
	for key in _applied:
		var now: float = player.data_store.tuning_get(key, _applied[key])
		if not is_equal_approx(now, _applied[key]):
			_applied[key] = now
			look()[key] = now
			changed[key] = now
	if not changed.is_empty():
		LookLibrary.save_keys(LookLibrary.assigned("region_%d" % region), changed)

func _process(delta: float) -> void:
	if player == null or player.data_store == null or _applied.is_empty():
		return
	pull_tuning()
	var combat: Node = studio.combat
	var target: float = 1.0 if combat != null and int(combat.get("boss_phase")) >= 2 else 0.0
	if not is_equal_approx(phase_blend, target):
		# A few hard steps, so the phase change is not a full re-push every frame.
		var before: float = _phase_step()
		phase_blend = move_toward(phase_blend, target, delta / PHASE_BLEND_S)
		if not is_equal_approx(before, _phase_step()):
			apply()
	if player.data_store.tuning_bool("ink_v2", false):
		_move_pool()
	_fighter_timer -= delta
	_force_left -= delta
	var fpp: bool = player.fpp_lens_active()
	if _fighter_timer <= 0.0 or (not _fighter_state.is_empty() and _fighter_state[0] != fpp):
		_fighter_timer = CHARACTER_REFRESH_S
		# A Tab 8 edit of the Ink Comic switch or a slider shows within half a second.
		if _ink_comic_sig() != _ic_sig:
			apply()
		var model: Node = player.get_parent().find_child("BossVeilModel", true, false)
		var state: Array = [fpp,
			player.custom_model_root.get_instance_id() if player.custom_model_root != null else 0,
			model.get_instance_id() if model != null else 0,
			player.data_store.tuning_get("fpp_near_cut", 0.47), player.data_store.tuning_get("fpp_outline_mult", 1.5), player.tune_bool("fpp_show_torso", false),
			player.data_store.tuning_get("fpp_sleeve_cap_m", 0.14), player.data_store.tuning_get("fpp_outline_taper_m", 0.30), player.data_store.tuning_get("fpp_outline_taper_min", 0.4)]
		if state != _fighter_state or _force_left <= 0.0 or fpp:
			var forced: bool = _force_left <= 0.0
			if forced:
				_step_applied.clear()
			_fighter_state = state
			if forced: # first person looks twice a second: that must not put off the safety net, or a cut that was lost stays lost
				_force_left = CHARACTER_FORCE_S
			apply_characters(forced)
		watch_effects()

func _phase_step() -> float:
	return roundf(phase_blend * PHASE_STEPS) / PHASE_STEPS

# Every solid effect shape that could fill the frame goes under the coverage cap.
func watch_effects() -> void:
	if studio.combat != null:
		for p in studio.combat.projectiles:
			fx_guard.watch(p["mesh"])
	if player.dash_vfx != null:
		for p in player.dash_vfx.cel_smoke_pool:
			fx_guard.watch(p["mi"])
		# Rings and arcs are hollow, so bounding them is stricter than the rule asks.
		for mesh in player.dash_vfx.sigil_rings:
			fx_guard.watch(mesh)
		for mesh in player.dash_vfx.slash_arcs:
			for part in mesh.find_children("*", "MeshInstance3D", true, false):
				fx_guard.watch(part)
			if mesh is MeshInstance3D:
				fx_guard.watch(mesh)
	if player.punch_fx != null:
		for mesh in player.punch_fx.meshes():
			fx_guard.watch(mesh)
	if studio.fp_mod != null:
		for mesh in studio.fp_mod.fx_meshes():
			fx_guard.watch(mesh)
	var fps: float = player.data_store.tuning_get("fx_step_fps", 12.0)
	for mesh in fx_guard.watched:
		var mat := mesh.material_override as ShaderMaterial
		if mat != null and not is_equal_approx(float(_step_applied.get(mesh.get_instance_id(), -1.0)), fps):
			_step_applied[mesh.get_instance_id()] = fps
			mat.set_shader_parameter("step_fps", fps)
