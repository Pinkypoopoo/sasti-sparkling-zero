extends Node

# The TARGET tier: how the game should look, without a budget (user order of 2026-12-25). Above ULTRA, never picked by itself, and nothing of it
# exists on the other tiers: no pass, no layer, no line in a shader. It wears Ink v2 as its base. Every part has a slider and can be taken out alone.

const SCENE_SHADER: Shader = preload("res://target_scene.gdshader")
const FINISH_SHADER: Shader = preload("res://target_finish.gdshader")
const DASH_SHADER: Shader = preload("res://target_dash.gdshader")
const DASH_FADE_S: float = 0.12
const TIER: int = 4
const Debris := preload("res://target_debris.gd")
const VrmFighter := preload("res://vrm_fighter.gd")
const Ki := preload("res://target_ki.gd")
const Life := preload("res://target_life.gd")
const Gate := preload("res://target_gate.gd")
const Impact := preload("res://target_impact.gd")

var studio: Control = null
var player: Node3D = null
var on: bool = false
var sheet: MeshInstance3D = null
var layer: CanvasLayer = null
var _scene: ShaderMaterial = null
var _finish: ShaderMaterial = null
var strokes: MeshInstance3D = null
var _dash: ShaderMaterial = null
var _dash_left: float = 0.0
var _dash_way := Vector3.FORWARD
var _dash_run: float = 0.0
var _dash_shown: float = 0.0
var _rush: float = 0.0
var _rush_at: Vector3 = Vector3.ZERO
var _clock: float = 0.0
var _beat: float = 0.0
var debris: Debris = null
var ki: Ki = null
var life: Life = null
var gate: Gate = null
var impact: Impact = null
# The three finishes: dark, middle and light of the one main colour, where the middle sits, how much strong colours keep, contrast, air, shafts.
const FINISH: Array[Dictionary] = [
	{"lo": Color("#0a0306"), "mid": Color("#b8241c"), "hi": Color("#ffe2c0"), "mid_at": 0.36, "keep": 0.6, "contrast": 0.18, "haze": Color("#73100f"), "shaft": Color("#ff5933")},
	{"lo": Color("#08080a"), "mid": Color("#7a7069"), "hi": Color("#fff3e0"), "mid_at": 0.40, "keep": 1.0, "contrast": 0.34, "haze": Color("#6f665f"), "shaft": Color("#ffe3c0")},
	{"lo": Color("#080503"), "mid": Color("#a3700f"), "hi": Color("#ffe9a0"), "mid_at": 0.38, "keep": 0.35, "contrast": 0.30, "haze": Color("#4c300a"), "shaft": Color("#ffd84a")}]
var _finish_now: int = -1
var _push: float = 0.0
var _duel_s: float = 0.0
var _mana_s: float = 0.0
var _mana_was: float = 0.0
var _worn: int = -1 # 1 = he wears it, -1 = the ordinary model

func setup(p_studio: Control) -> void:
	studio = p_studio
	player = studio.player
	name = "TargetLook"
	player.heavy_contact.connect(_on_heavy)
	player.heavy_taken.connect(_on_taken)

# The rival's heavy on him: the same drawing, less stone.
func _on_taken(at: Vector3) -> void:
	if not on:
		return
	rush_to(at, 0.7)
	impact.strike(at, 1.0 if player.tricks.on("ink") else 0.9)

# How big the blow is that just landed: the third light one and the riposte are more than a jab and less than a heavy.
const LESS: Dictionary = {"light_3": 0.55, "parry_riposte": 0.5, "launch": 0.4, "feint_snap": 0.5, "jab_l": 0.35, "cross_r": 0.35}

func _on_heavy(at: Vector3) -> void:
	if not on:
		return
	var power: float = float(LESS.get(str(player.current_anim_clip).trim_suffix("_fpp").trim_prefix("w_"), 1.0))
	rush_to(at, power)
	_push = maxf(_push, power)
	impact.strike(at, (1.0 if player.tricks.enabled() else power) if player.tricks.on("ink") else minf(power, 0.9))
	if life != null:
		life.shock(at, power)
	for cloth in get_tree().get_nodes_in_group("target_cloth"):
		var thrown: Vector3 = (cloth as Node3D).global_position - at
		thrown.y = 0.0
		cloth.whip(thrown.normalized() * 7.0 * power)
	var rival: Node3D = studio.combat.primary_rival()
	var hard: float = _tune("target_debris", 1.0)
	if debris != null and rival != null:
		var away: Vector3 = rival.global_position - player.global_position
		away.y = 0.0
		var ground: Vector3 = Vector3(rival.global_position.x, rival.global_position.y - 1.0, rival.global_position.z)
		if ground.y < 0.6: # standing or just off the floor: high in the air nothing breaks
			ground.y = 0.0
			if power > 0.95 and _tune("target_throw", 24.0) > 0.0 and not player.pvp_rules and studio.combat.target_stats.has(rival): # alone against the machine he is thrown; a match keeps its numbers
				(studio.combat.target_stats[rival] as Dictionary)["vel"] = away.normalized() * _tune("target_throw", 24.0)
				ki.plough(rival, 0.6)
				_rest(studio.combat, studio.combat.target_stats[rival])
			if hard > 0.0:
				debris.burst(ground, away.normalized(), hard, power)

static func wanted(ds: Node) -> bool:
	return ds != null and ds.quality_tier_index() >= TIER

func _tune(key: String, fallback: float) -> float:
	return player.data_store.tuning_get(key, fallback)

func _env() -> Environment:
	var we := player.get_node_or_null("../WorldEnvironment") as WorldEnvironment
	return we.environment if we != null else null

func _switch(to: bool) -> void:
	on = to
	studio.look_director.apply()
	var env: Environment = _env()
	if env != null:
		env.glow_enabled = false
	_finish_now = -1
	if on and sheet == null:
		sheet = MeshInstance3D.new()
		sheet.name = "TargetSheet"
		var quad := QuadMesh.new()
		quad.size = Vector2(2.0, 2.0)
		sheet.mesh = quad
		sheet.extra_cull_margin = 16384.0
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_scene = ShaderMaterial.new()
		_scene.shader = SCENE_SHADER
		_scene.render_priority = -120
		sheet.material_override = _scene
		add_child(sheet)
		strokes = sheet.duplicate()
		strokes.name = "TargetDash"
		_dash = ShaderMaterial.new()
		_dash.shader = DASH_SHADER
		_dash.render_priority = 120
		strokes.material_override = _dash
		strokes.visible = false
		add_child(strokes)
		layer = CanvasLayer.new()
		layer.name = "TargetFinish"
		layer.layer = -1 # over the 3D picture, under the HUD
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_finish = ShaderMaterial.new()
		_finish.shader = FINISH_SHADER
		rect.material = _finish
		layer.add_child(rect)
		add_child(layer)
		debris = Debris.new()
		add_child(debris)
		ki = Ki.new()
		add_child(ki)
		ki.setup(player, studio.combat, debris)
		life = Life.new()
		life.name = "TargetLife"
		add_child(life)
		impact = Impact.new()
		add_child(impact)
		impact.setup(player, ki, debris)
		gate = Gate.new()
		gate.name = "EastGate"
		add_child(gate)
	elif not on and sheet != null:
		ki.leave()
		ki = null
		debris.queue_free()
		debris = null
		life.queue_free()
		life = null
		impact.queue_free()
		impact = null
		gate.tick(0.0, player, studio.combat, studio.arena_bounds, {}) # this tier is over: shut, and nobody behind it
		gate.queue_free()
		gate = null
		if studio.look_director.skyline != null:
			studio.look_director.skyline.set_stir(0.0)
		player.target_push = 0.0
		player.ko_s = 0.0
		studio.mana_shown = 1.0
		studio.self_modulate.a = 1.0
		sheet.queue_free()
		strokes.queue_free()
		strokes = null
		player.dash_vfx.body_stays = false
		layer.queue_free()
		sheet = null
		layer = null

# The thin light on an outline and the light on the floor, in the colours each arena has already.
const LIGHTS: Array = [[Color("f3ead9"), Color("8d8a86")], [Color("ffe9a0"), Color("8a6f22")], [Color("ffb094"), Color("a02a22")]]

# Where the two are on the screen, for the shader that calms the arena behind them. Most in the brass arena: there everything has one colour.
func _stand_free() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var who: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
	var size_px: Vector2 = get_viewport().get_visible_rect().size
	var all: Array = [player if not player.fpp_lens_active() else null, studio.combat.primary_rival()]
	for i in range(2):
		var one: Node3D = all[i] as Node3D
		if cam == null or one == null or not is_instance_valid(one) or cam.is_position_behind(one.global_position):
			continue
		var far: float = cam.global_position.distance_to(one.global_position)
		var at: Vector2 = cam.unproject_position(one.global_position + Vector3.UP * 0.1) / size_px
		who[i] = Vector4(at.x, at.y, 1.05 / (2.0 * tan(deg_to_rad(cam.fov) * 0.5) * maxf(far, 0.5)), far)
	_scene.set_shader_parameter("who", who)
	var stand: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
	for i in range(2):
		var one: Node3D = all[i] as Node3D
		if one != null and is_instance_valid(one):
			var high: float = maxf(0.0, one.global_position.y - 1.0)
			stand[i] = Vector4(one.global_position.x, 0.0, one.global_position.z, 1.0 if high < 2.5 else 0.0)
	_scene.set_shader_parameter("stand", stand)
	var feet: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
	for i in range(2):
		var one: Node3D = [player, studio.combat.primary_rival()][i] as Node3D
		if one != null and is_instance_valid(one):
			var low: Vector3 = one.get_global_transform_interpolated().origin
			feet[i] = Vector4(low.x, maxf(0.0, low.y - 1.0), low.z, 1.0)
	_scene.set_shader_parameter("body_at", feet)
	var tone: Array = LIGHTS[clampi(studio.region_idx, 0, 2)]
	_scene.set_shader_parameter("edge_col", Color(tone[0], _tune("target_edge", 0.9)))
	_scene.set_shader_parameter("edge_px", _tune("target_edge_px", 2.2))
	_scene.set_shader_parameter("pool_col", Color(tone[1], _tune("target_pool", 0.7)))
	_scene.set_shader_parameter("part", _tune("target_part_%d" % clampi(studio.region_idx, 0, 2), 0.5))

# A heavy blow pulls the picture toward its point for a moment.
func rush_to(point: Vector3, power: float) -> void:
	_rush = maxf(_rush, clampf(power, 0.0, 1.0))
	_rush_at = point

func _process(delta: float) -> void:
	if player == null or player.data_store == null:
		return
	if wanted(player.data_store) != on:
		_switch(not on)
	_wear()
	if not on:
		return
	_paint()
	_feel(delta)
	_draw_dash(delta)
	var env: Environment = _env()
	var glow: float = _tune("target_glow", 0.8)
	if env != null:
		env.glow_enabled = glow > 0.0
		env.glow_intensity = glow
		env.glow_strength = 1.05
		env.glow_bloom = 0.04
		env.glow_hdr_threshold = 0.72
		env.glow_hdr_scale = 1.6
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_scene.set_shader_parameter("mirror", _tune("target_mirror", 0.6))
	_scene.set_shader_parameter("haze", _tune("target_haze", 0.5))
	_scene.set_shader_parameter("shafts", _tune("target_shafts", 0.5))
	_stand_free()
	if studio.look_director.skyline != null:
		studio.look_director.skyline.set_beams(_tune("target_beams", 0.4))
		studio.look_director.skyline.set_stir(life.stir if life.visible else 0.0)
		_uncover(studio.look_director.skyline)
	life.follow(delta, studio.region_idx, studio.look_director.skyline, studio.look_director.look(), _tune("target_life", 1.0), _tune("target_wind", 1.0))
	gate.tick(delta, player, studio.combat, studio.arena_bounds, studio.look_director.look())
	var sky: Vector3 = studio.look_director.sun_direction()
	_scene.set_shader_parameter("light_dir", sky)
	_rush = maxf(0.0, _rush - delta * 4.5)
	_clock += delta * 12.0
	var cam: Camera3D = get_viewport().get_camera_3d()
	var at := Vector2(0.5, 0.5)
	if cam != null and _rush > 0.0 and not cam.is_position_behind(_rush_at):
		at = cam.unproject_position(_rush_at) / get_viewport().get_visible_rect().size
	_finish.set_shader_parameter("rush", _rush * _tune("target_rush", 1.0))
	_finish.set_shader_parameter("rush_at", at)
	_finish.set_shader_parameter("clock", floorf(_clock))
	_finish.set_shader_parameter("grade", _tune("target_grade", 0.6))
	_finish.set_shader_parameter("halo", _tune("target_halo", 0.35))
	_finish.set_shader_parameter("grain", _tune("target_grain", 0.05))
	_finish.set_shader_parameter("vignette", _tune("target_vignette", 0.45))
	impact.tick(delta, _scene, _finish, studio.region_idx)
	_finish.set_shader_parameter("flash", ki.flash if ki != null and not Impact.calm(player.data_store) else 0.0)
	_finish.set_shader_parameter("beat", _heartbeat(delta))

# Every arena has a finish of its own: ash and ember in the Ink Cathedral, brass in the Megastructure, blood moon in the Gothic Eclipse. 1 to 3 force one.
const BY_ARENA: Array[int] = [1, 2, 0]

static func finish_of(who: Node) -> int:
	var forced: int = int(round(who.data_store.tuning_get("target_finish", 0.0)))
	return clampi(forced - 1, 0, 2) if forced > 0 else BY_ARENA[clampi(who.current_region_index(), 0, 2)]

func _paint() -> void:
	var want: int = finish_of(player)
	if want == _finish_now:
		return
	_finish_now = want
	studio.look_director.apply()
	var f: Dictionary = FINISH[want]
	for key in ["lo", "mid", "hi", "mid_at", "keep", "contrast"]:
		_finish.set_shader_parameter(key, f[key])
	_scene.set_shader_parameter("haze_col", f["haze"])
	_scene.set_shader_parameter("shaft_col", f["shaft"])

# His own model comes and goes with the tier.
func _wear() -> void:
	var want: int = 1 if on else -1
	if want == _worn:
		return
	var was: int = _worn
	_worn = want
	if on:
		studio.look_director.apply() # each face has its own share of shadow
	if was < 0 and not on:
		return
	if player.custom_model_root != null and player.data_store.tuning_get("fighter_model", 0.0) > 0.5:
		player.swap_custom_model(player.requested_model_path if player.requested_model_path != "" else "res://models/hero.glb")

# The strokes of a dash: they stand in the air along the way he really takes, and are gone 0.22 s after it.
func _draw_dash(delta: float) -> void:
	player.dash_vfx.body_stays = true
	var going: bool = player.state == player.MoveState.DASH and _tune("target_dash", 1.0) > 0.0
	if going:
		var way: Vector3 = player.velocity if player.velocity.length_squared() > 1.0 else player.dash_dir
		if _dash_left < DASH_FADE_S: # a new one
			_dash_way = way.normalized()
			_dash_run = 0.0
			_dash.set_shader_parameter("seed", floorf(randf() * 97.0))
		_dash_way = _dash_way.slerp(way.normalized(), 0.3).normalized() if _dash_way.dot(way.normalized()) > -0.95 else way.normalized()
		_dash_left = DASH_FADE_S
	else:
		_dash_left = maxf(0.0, _dash_left - delta)
	strokes.visible = _dash_left > 0.0
	if not strokes.visible:
		return
	_dash_run += delta * (maxf(player.velocity.length(), 8.0) if going else 8.0)
	_dash_shown += delta
	if _dash_shown < 1.0 / 30.0 and _dash_run > 3.0:
		return
	_dash_shown = 0.0
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var size_px: Vector2 = get_viewport().get_visible_rect().size
	var mid: Vector3 = player.global_position
	var at := Vector2(0.5, 0.5)
	var tall: float = 0.25
	if not cam.is_position_behind(mid):
		at = cam.unproject_position(mid) / size_px
		tall = absf(cam.unproject_position(mid + Vector3.UP * 1.15).y - cam.unproject_position(mid - Vector3.UP * 1.05).y) / size_px.y * 0.5
	_dash.set_shader_parameter("who", Vector4(at.x, at.y, maxf(tall * 0.62 * size_px.y / size_px.x, 0.02), maxf(tall, 0.04)))
	_dash.set_shader_parameter("way", cam.global_basis.orthonormalized().inverse() * _dash_way)
	_dash.set_shader_parameter("run", _dash_run)
	# The strokes brake with him: what stands still draws no speed.
	var pace: float = clampf(player.velocity.length() / maxf(player.dash.length / maxf(player.dash.time, 0.05), 1.0), 0.0, 1.0) if going else 0.35
	_dash.set_shader_parameter("amount", (_dash_left / DASH_FADE_S if not going else 1.0) * pace * _tune("target_dash", 1.0))

# The lens closes in on a heavy hit and lets go within a third of a second; the HUD steps back while a string runs; a new round sweeps the floor.
func _feel(delta: float) -> void:
	_push = maxf(0.0, _push - delta * 3.4)
	player.target_push = _tune("target_push", 7.0) * _push * _push
	var combat: Node = studio.combat
	var busy: bool = combat.combo_hits >= 2 and combat.combo_timer > 0.0 and combat.result_state == "" and not studio.in_menu()
	studio.self_modulate.a = move_toward(studio.self_modulate.a, _tune("target_hud", 0.25) if busy else 1.0, delta * 5.0)
	# Beaten: the drawing, the flight and the fall belong to the picture alone. Then he poses, and only then the card comes.
	var real: float = delta / maxf(Engine.time_scale, 0.05)
	player.ko_s = player.ko_s + real if combat.result_state == "VICTORY" else 0.0
	if player.ko_holds():
		studio.self_modulate.a = move_toward(studio.self_modulate.a, 0.0, real * 20.0)
	# Mana: seen while he gathers or has just spent some, else it only lies across his feet.
	var used: bool = combat.magic != null and combat.magic.charging() or player.mana < _mana_was - 0.5 or studio._mana_dry_flash > 0.0
	_mana_was = player.mana
	_mana_s = 1.6 if used else maxf(0.0, _mana_s - delta)
	studio.mana_shown = move_toward(studio.mana_shown, 1.0 if _mana_s > 0.0 or _tune("target_hud", 0.25) >= 1.0 else 0.0, delta * 6.0)
	if combat.duel_elapsed < _duel_s and debris != null:
		debris.clear()
		impact.clear()
	_duel_s = combat.duel_elapsed

# Two beats and a pause, faster the less is left; nothing above a quarter of the health.
func _heartbeat(delta: float) -> float:
	var left: float = player.hp / maxf(1.0, player.max_hp)
	if left > 0.25 or player.hp <= 0.0 or studio.in_menu():
		_beat = 0.0
		return 0.0
	_beat = fmod(_beat + delta * lerpf(1.7, 1.05, left * 4.0), 1.0)
	var pulse: float = exp(-pow((_beat - 0.10) * 16.0, 2.0)) + 0.7 * exp(-pow((_beat - 0.32) * 14.0, 2.0))
	return clampf(pulse, 0.0, 1.0) * lerpf(1.0, 0.45, left * 4.0) * _tune("target_heartbeat", 1.0)

# A drawn column never hides one of the two fighters: it dissolves round both of them.
func _uncover(wall: Node) -> void:
	var a := Vector4.ZERO
	var b := Vector4.ZERO
	var most: float = _tune("target_uncover", 0.95)
	var cam: Camera3D = player.get_viewport().get_camera_3d()
	if most > 0.0 and cam != null:
		if player.fpp_blend < 0.3:
			a = wall.cover_of(cam, player.global_position + Vector3.UP * 0.1)
		var him: Node3D = player.combat.primary_rival() if player.combat != null else null
		if him != null and is_instance_valid(him):
			b = wall.cover_of(cam, him.global_position + Vector3.UP * 0.1)
	wall.set_cover(a, b, most)

# The throw ends the player's string, so the thrown one must not profit from it: no side-step out of the air into the next blow (a miss of the player
# used to call it), no answer to mashing while he flies, and he is up a little later. His blows and his health are the same.
var throws: int = 0

func _rest(combat: Node, s: Dictionary) -> void:
	throws += 1
	var more: float = _tune("target_throw_rest", 0.4)
	if more <= 0.0 or combat.ai_mode == combat.AIMode.STATIC_BAG or not (int(s["ai_state"]) in [combat.AIState.LAUNCHED, combat.AIState.IDLE, combat.AIState.PURSUIT]) or float(s["hp"]) <= 0.0:
		return
	s["ai_state"] = combat.AIState.LAUNCHED
	s["state_timer"] = maxf(float(s["state_timer"]), 0.75) + more
	combat.ai_counter_glint_timer = 0.0
	combat.ai_pending_punish = ""
	combat.ai_spam_read = 0.0
	s["thrown_s"] = float(s["state_timer"]) + 0.1
	s["evade_cd"] = maxf(float(s.get("evade_cd", 0.0)), float(s["state_timer"]) + 0.1)
	s["gap_cd"] = maxf(float(s.get("gap_cd", 0.0)), 0.75 + more * 1.5)
