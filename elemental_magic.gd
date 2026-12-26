extends Node3D

# Left WEAVE magic: the flick picks the element (UP fire, DOWN stone, LEFT water,
# RIGHT air) and how long the thumb was down raises the intensity. A quick flick is
# a small fast cast; held, the ball grows, flies faster, costs more mana and hits
# harder, and at three thresholds its form changes. magic_mode 0 keeps the old
# Runic weave. Projectiles come from the combat script's own pool.

const StallLog := preload("res://stall_log.gd")
const ELEMENTS: Array[String] = ["fire", "water", "air", "stone"]
const BY_FLICK: Dictionary = {"UP": "fire", "LEFT": "water", "RIGHT": "air", "DOWN": "stone"}
const THRESHOLD_KEYS: Array[String] = ["magic_th1", "magic_th2", "magic_th3"]
const LOOK: Dictionary = {
	"fire": {"core": Color(1.0, 0.82, 0.4), "edge": Color(0.95, 0.22, 0.05), "moment": "magic_fire"},
	"water": {"core": Color(0.8, 0.96, 1.0), "edge": Color(0.1, 0.45, 0.95), "moment": "magic_water"},
	"air": {"core": Color(0.96, 1.0, 0.9), "edge": Color(0.42, 0.9, 0.68), "moment": "magic_air"},
	"stone": {"core": Color(0.78, 0.68, 0.58), "edge": Color(0.26, 0.2, 0.16), "moment": "magic_stone"},
}
const NEUTRAL: Color = Color(0.9, 0.92, 1.0)
const BASE_RADIUS: float = 0.3
const LIGHT_EVERY_S: float = 0.12
# The hand the charge orb floats at, in the fighter's own space (third person)
# and in the camera's (first person).
const HAND_TPP := Vector3(-0.45, 1.25, -0.45)
const HAND_FPP := Vector3(-0.42, -0.34, -0.95)
# Close to the lens the orb would fill the screen, so it is drawn smaller there.
const FPP_ORB_SCALE: float = 0.18 # default of the `fpp_orb_scale` slider (was 0.38: it hid the lower right of the screen)

var combat: Node = null
var player: Node3D = null
var own_pictures: bool = false  # TARGET: target_ki.gd draws charge, flight and hit; what is drawn here stays away
var element: String = ""        # picked by the flick, "" until then
var cast_count: int = 0
var last_cast: Dictionary = {}  # what the last cast spawned, for the tests
var explosions: int = 0
var _orb: MeshInstance3D = null
var _anchor: Node3D = null
var _palm_l: BoneAttachment3D = null
var _palm_r: BoneAttachment3D = null
var _palm_skel: Skeleton3D = null
var _orb_mat: ShaderMaterial = null
var _stage_shown: int = 0
var _light_clock: float = 0.0
const KiCharge := preload("res://ki_charge.gd")
var charge := KiCharge.new()   # a fighter with a "blast" table pays and is paid by it
var broken_count: int = 0

func setup(p_combat: Node, p_player: Node3D) -> void:
	combat = p_combat
	player = p_player
	name = "ElementalMagic"
	var sphere := SphereMesh.new()
	sphere.radius = BASE_RADIUS
	sphere.height = BASE_RADIUS * 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	_orb_mat = ShaderMaterial.new()
	_orb_mat.shader = preload("res://cel_fx.gdshader")
	_orb = MeshInstance3D.new()
	_orb.mesh = sphere
	_orb.material_override = _orb_mat
	_orb.visible = false
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_orb.add_to_group("fx_mesh")
	# One palm anchor, made once and reused: the charging orb rides it (1 hand = Hand_L, 2 hands = the midpoint).
	_anchor = Node3D.new()
	_anchor.name = "PalmAnchor"
	_anchor.top_level = true
	_anchor.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_anchor)
	_anchor.add_child(_orb)

func _tune(key: String, fallback: float) -> float:
	return player.data_store.tuning_get(key, fallback) if player != null and player.data_store != null else fallback

# True while the elements are the left WEAVE's magic (magic_mode 1).
func active() -> bool:
	return _tune("magic_mode", 1.0) >= 0.5

# --- numbers ----------------------------------------------------------------
# 0..1 from how long the thumb has been down, through the curve slider.
func intensity_for(hold_s: float) -> float:
	return pow(clampf(hold_s / maxf(0.2, _tune("magic_hold_s", 1.6)), 0.0, 1.0), maxf(0.3, _tune("magic_curve", 1.0)))

# How many of the three thresholds this intensity has passed.
func stage_for(i: float) -> int:
	if ruled():
		return KiCharge.stage(i)
	var stage: int = 0
	for key in THRESHOLD_KEYS:
		if i >= _tune(key, 0.3):
			stage += 1
	return stage

func size_for(e: String, i: float) -> float:
	return lerpf(_tune("magic_%s_size" % e, 1.0), _tune("magic_%s_size_max" % e, 2.4), i)

func speed_for(e: String, i: float) -> float:
	return lerpf(_tune("magic_%s_speed" % e, 40.0), _tune("magic_%s_speed_max" % e, 70.0), i)

func damage_for(e: String, i: float) -> float:
	return _tune("magic_%s_dmg" % e, 100.0) * (1.0 + _tune("magic_dmg_growth", 1.4) * i) * player.base_power

func mana_for(e: String, i: float) -> float:
	return _tune("magic_%s_mana" % e, 14.0) * (1.0 + _tune("magic_mana_growth", 1.6) * i)

# The most intensity the current mana can pay for (-1 = not even a quick cast).
func affordable(e: String, wanted: float) -> float:
	var base: float = mana_for(e, 0.0)
	if player.mana < base:
		return -1.0
	var growth: float = _tune("magic_mana_growth", 1.6)
	if growth <= 0.0:
		return wanted
	return minf(wanted, (player.mana / base - 1.0) / growth)

# --- input ------------------------------------------------------------------
# The flick direction, while the thumb is still down. The last flick wins.
func pick(dir_str: String) -> void:
	element = str(BY_FLICK.get(dir_str, element))
	_stage_shown = stage_for(held_intensity())

func ruled() -> bool:
	return player != null and not KiCharge.table(player.stats, "ki").is_empty()

# He really gathers something: one thumb with an element, or both.
func charging() -> bool:
	return ruled() and charge.on

# Physics tick (gesture_combat.gd). One thumb on WEAVE: standing still picks the fire by itself after a moment; every tick is paid as it goes.
func tick_charge(delta: float) -> void:
	if not ruled() or combat.is_spell_weaving():
		return
	if combat.left_weave_touch_id == -1:
		charge.reset()
		return
	if charge.on and _stopped():
		break_off()
		return
	if player.hitstop_timer > 0.0:
		return
	if element == "" and not charge.on:
		if combat._left_orb_moved or charge.t < 0.24:
			charge.t = 0.0 if combat._left_orb_moved else charge.t + delta # a thumb that steers is no charge
			return
		element = "fire"
	if charge.tick(KiCharge.table(player.stats, "ki"), delta, player) == "release":
		var e: String = element
		element = ""
		combat.left_weave_touch_id = -1
		combat.current_swipe_chain.clear()
		cast(e, charge.intensity(KiCharge.table(player.stats, "ki")))
		charge.reset()

# A hit, a dash or a raised guard takes it out of his hands.
func _stopped() -> bool:
	return player.is_defeated or player.state in [player.MoveState.HITSTUN, player.MoveState.DASH, player.MoveState.GUARD]

func break_off() -> void:
	broken_count += 1
	element = ""
	_orb.visible = false
	charge.reset()
	combat.left_weave_touch_id = -1
	combat.current_swipe_chain.clear()
	combat.last_combat_action = "BLAST BROKEN OFF"
	if player.has_own_library() and player.state != player.MoveState.HITSTUN and player.state != player.MoveState.DASH:
		player.play_combat_clip("ki_broken", "", 0.2)

func held_intensity() -> float:
	if combat.left_weave_touch_id == -1:
		return 0.0
	if ruled():
		return charge.intensity(KiCharge.table(player.stats, "ki")) if charge.on else 0.0
	return intensity_for(Time.get_ticks_msec() / 1000.0 - float(combat.left_press_time))

# The thumb came up: cast what was picked, as strong as the hold and the mana allow.
func release() -> bool:
	var e: String = element
	element = ""
	_orb.visible = false
	if e == "":
		return false
	var i: float = held_intensity_at_release()
	return cast(e, i)

# left_weave_touch_id is cleared after the release handler runs, so the hold is
# still readable here.
func held_intensity_at_release() -> float:
	if ruled():
		return charge.intensity(KiCharge.table(player.stats, "ki")) if charge.on else 0.0
	return intensity_for(Time.get_ticks_msec() / 1000.0 - float(combat.left_press_time))

func cancel() -> void:
	element = ""
	_orb.visible = false

# --- the cast ---------------------------------------------------------------
func cast(e: String, wanted: float) -> bool:
	if not LOOK.has(e) or player == null or player.is_defeated:
		return false
	if ruled():
		return _cast_ruled(e, clampf(wanted, 0.0, 1.0))
	var i: float = affordable(e, clampf(wanted, 0.0, 1.0))
	if i < 0.0:
		combat.mana_dry_timer = combat.MANA_DRY_TIME
		combat.last_combat_action = "MANA DRY!"
		return false
	var cost: float = mana_for(e, i)
	if not combat.spend_mana(cost):
		return false
	var stage: int = stage_for(i)
	var look: Dictionary = LOOK[e]
	var scale_to: float = size_for(e, i)
	var speed: float = speed_for(e, i)
	var dmg: float = damage_for(e, i)
	var slot: Dictionary = _spawn(e, scale_to, speed, dmg, 40.0 + 60.0 * i, i, stage)
	cast_count += 1
	last_cast = {"element": e, "intensity": i, "stage": stage, "size": scale_to, "speed": speed, "damage": dmg, "mana": cost, "spawned": not slot.is_empty()}
	combat.last_combat_action = "%s %s" % [e.to_upper(), ["", " II", " III", " MAX"][stage]]
	player.cam_big_spell_timer = 0.6
	player.trigger_cast_pose(look["edge"])
	var before: Vector3 = -player.camera.global_basis.z if player.camera != null else -player.global_basis.z
	player.fx_light_pulse(palm_world() + before * 1.1, look["edge"], 0.8 + 0.8 * i, 0.08)
	if not slot.is_empty():
		combat.stroke_behind(slot["mesh"], look["edge"], scale_to)
	if player.dash_vfx != null:
		if not own_pictures:
			player.dash_vfx.spawn_step_sigil(player.global_position, look["edge"], 1.2 + 1.0 * i)
		player.dash_vfx.play_sfx("dual_cast_fire")
	if stage >= 3 and not own_pictures:
		player.moment(str(look["moment"]))
	return not slot.is_empty()

# By the table: what the hold has paid counts, a tap is paid now. The ball leaves on the drawing that throws it; a hit before that stops it like a blow.
func _cast_ruled(e: String, i: float) -> bool:
	var tab: Dictionary = KiCharge.table(player.stats, "ki")
	var stage: int = KiCharge.stage(i)
	while stage > 0 and KiCharge.mana(tab, stage) > charge.paid + player.mana + 0.01:
		stage -= 1
	var owed: float = maxf(0.0, KiCharge.mana(tab, stage) - charge.paid)
	if owed > player.mana + 0.01:
		combat.mana_dry_timer = combat.MANA_DRY_TIME
		combat.last_combat_action = "MANA DRY!"
		charge.reset()
		return false
	player.mana = maxf(0.0, player.mana - owed)
	var paid: float = charge.paid + owed
	charge.reset()
	cast_count += 1
	var dmg: float = KiCharge.damage(tab, stage) * _tune("magic_%s_dmg" % e, 120.0) / 120.0 * player.base_power
	last_cast = {"element": e, "intensity": i, "stage": stage, "size": size_for(e, i), "speed": speed_for(e, i), "damage": dmg, "mana": paid, "spawned": true}
	combat.last_combat_action = "%s %s" % [e.to_upper(), ["", " II", " III", " MAX"][stage]]
	player.cam_big_spell_timer = 0.6
	var clip: String = player.play_combat_clip("ki_tap" if stage == 0 else "ki_fire", "cleave_arc", 0.42 if stage == 0 else 0.9)
	combat._begin_strike(clip, (2.0 if stage == 0 else 5.0) / 60.0, _let_go.bind(e, i, stage, dmg), "still")
	combat._strike["move"] = combat.FighterStats.Move.KI0 + stage
	player.slash_anim_lock = maxf(player.slash_anim_lock, 0.42 if stage == 0 else 0.9)
	return true

func _let_go(e: String, i: float, stage: int, dmg: float, kind: int = 0) -> void:
	var look: Dictionary = LOOK[e]
	var slot: Dictionary = _spawn(e, size_for(e, i), speed_for(e, i), dmg, 40.0 + 60.0 * i, i, stage)
	var before: Vector3 = -player.camera.global_basis.z if player.camera != null else -player.global_basis.z
	player.fx_light_pulse(palm_world() + before * 1.1, look["edge"], 0.8 + 0.8 * i, 0.08)
	player.vibrate("light" if stage == 0 else "heavy")
	if stage >= 2:
		player.velocity -= before * (3.0 + 3.0 * float(stage - 2)) # the throw pushes him back
	if slot.is_empty():
		return
	slot["move"] = (combat.FighterStats.Move.KI0 if kind == 0 else combat.FighterStats.Move.CAST0) + stage
	combat.stroke_behind(slot["mesh"], look["edge"], size_for(e, i))
	if player.dash_vfx != null:
		player.dash_vfx.play_sfx("dual_cast_fire")
	if stage >= 3 and not own_pictures:
		player.moment(str(look["moment"]))

# Takes a free slot of the combat script's projectile pool.
func _spawn(e: String, scale_to: float, speed: float, dmg: float, posture: float, i: float, stage: int) -> Dictionary:
	var look: Dictionary = LOOK[e]
	for p in combat.projectiles:
		if p["timer"] > 0.0:
			continue
		var mi: MeshInstance3D = p["mesh"]
		var mat: ShaderMaterial = p["mat"]
		var palm: Vector3 = palm_world()
		var aim: Vector3 = -player.camera.global_transform.basis.z
		if player.is_locked_on and is_instance_valid(player.lock_target):
			aim = ((player.lock_target.global_position + Vector3(0, 1.0, 0)) - palm).normalized()
		mi.global_position = release_origin(palm, aim)
		p["vel"] = aim * speed
		p["timer"] = 2.2
		p["dmg"] = dmg
		p["posture"] = posture
		p["element"] = e
		p["intensity"] = i
		p["stage"] = stage
		p["radius"] = 2.4 * maxf(0.6, scale_to * 0.7)
		p["light_at"] = 0.0
		p["move"] = 0
		mat.set_shader_parameter("core_color", look["core"])
		mat.set_shader_parameter("edge_color", look["edge"])
		mi.scale = Vector3.ONE * scale_to
		# Stone is a lump, air a long thin blade: same mesh, different squash.
		if e == "stone":
			mi.scale = Vector3(scale_to, scale_to * 0.8, scale_to * 1.1)
		elif e == "air":
			mi.scale = Vector3(scale_to * 0.45, scale_to * 0.45, scale_to * 1.9)
			mi.look_at(mi.global_position + aim)
		mi.visible = true
		return p
	return {}

# Bone attachments follow the posed (IK'd) hands; reading bone poses directly misses the IK.
func _ensure_palms() -> bool:
	var skel: Skeleton3D = player.active_skeleton
	if skel == null or not is_instance_valid(skel) or skel.find_bone("Hand_L") < 0 or skel.find_bone("Hand_R") < 0:
		return false
	if _palm_skel != skel or not is_instance_valid(_palm_l) or not is_instance_valid(_palm_r):
		if is_instance_valid(_palm_l):
			_palm_l.queue_free()
		if is_instance_valid(_palm_r):
			_palm_r.queue_free()
		_palm_l = _make_palm(skel, "Hand_L")
		_palm_r = _make_palm(skel, "Hand_R")
		_palm_skel = skel
	return true

func _make_palm(skel: Skeleton3D, bone: String) -> BoneAttachment3D:
	var att := BoneAttachment3D.new()
	att.name = "Palm_" + bone
	att.bone_name = bone
	skel.add_child(att)
	return att

# Where the orb sits and a cast starts: Hand_L for the one-hand charge, the midpoint of both hands for a dual cast.
func palm_world() -> Vector3:
	if not _ensure_palms():
		return _fallback_hand()
	var left: Vector3 = _palm_l.global_position
	if combat.is_spell_weaving() or (charging() and player.has_own_library()):
		return left.lerp(_palm_r.global_position, 0.5) + _between()
	return left

# The bones are the wrists; what he holds lies between the palms, a little further out.
func _between() -> Vector3:
	if not player.has_own_library():
		return Vector3.ZERO
	var chest: Vector3 = player.active_skeleton.global_transform * player.active_skeleton.get_bone_global_pose(player.active_skeleton.find_bone("Chest")).origin
	var way: Vector3 = _palm_l.global_position.lerp(_palm_r.global_position, 0.5) - chest
	way.y = 0.0
	return way.normalized() * 0.08 if way.length() > 0.05 else Vector3.ZERO

# A cast never starts inside the body or in front of the lens: at least magic_release_fwd_m along the aim ray,
# measured from the eye (first person) or the chest (third person).
func release_origin(palm: Vector3, aim: Vector3) -> Vector3:
	var ref: Vector3 = player.camera.global_position if player.fpp_view_active else player.global_position + Vector3(0.0, 1.2, 0.0)
	var wanted: float = _tune("magic_release_fwd_m", 0.9)
	var along: float = (palm - ref).dot(aim)
	return palm if along >= wanted else palm + aim * (wanted - along)

func _fallback_hand() -> Vector3:
	if player.fpp_view_active:
		return player.camera.global_transform * HAND_FPP
	return player.visual_root.global_transform * (HAND_TPP * Vector3(1.0, player.char_height, 1.0)) if player.visual_root != null else player.global_position + Vector3(0.0, 1.2, 0.0)

# --- flight and impact (called from the combat script's projectile tick) ------
func fly(p: Dictionary, delta: float) -> void:
	_light_clock += delta
	if _light_clock >= LIGHT_EVERY_S:
		_light_clock = 0.0
		var look: Dictionary = LOOK[p["element"]]
		player.fx_light_pulse((p["mesh"] as MeshInstance3D).global_position, look["edge"], 0.5 + 0.6 * float(p["intensity"]), 0.1)
	if p["element"] == "stone":
		(p["mesh"] as MeshInstance3D).rotate_object_local(Vector3.RIGHT, 6.0 * delta)

func on_hit(p: Dictionary, t: Node3D) -> void:
	if int(p.get("move", 0)) > 0: # over the wire in a linked match; the phone that is hit judges it
		combat._note_move(int(p["move"]))
		p["move"] = 0
	combat.hush = own_pictures
	_on_hit(p, t)
	combat.hush = false

func _on_hit(p: Dictionary, t: Node3D) -> void:
	var e: String = p["element"]
	var i: float = p["intensity"]
	var stage: int = p["stage"]
	var look: Dictionary = LOOK[e]
	var s: Dictionary = combat.target_stats[t]
	var dir: Vector3 = (p["vel"] as Vector3).normalized()
	var at: Vector3 = (p["mesh"] as MeshInstance3D).global_position
	var dmg: float = p["dmg"]
	var post: float = p["posture"]
	match e:
		"fire":
			combat.apply_damage(t, dmg, post, dir * (5.0 + 5.0 * i) + Vector3(0.0, 3.0, 0.0), stage >= 2)
			s["burn_t"] = _tune("magic_fire_burn_s", 3.0) * (0.6 + 0.8 * i)
			s["burn_dps"] = dmg * 0.12
		"water":
			combat.apply_damage(t, dmg, post, dir * (9.0 + 9.0 * i) + Vector3(0.0, 1.5, 0.0))
			s["slow_t"] = _tune("magic_water_slow_s", 3.0) * (0.6 + 0.8 * i)
			s["slow_mult"] = lerpf(0.6, 0.3, i)
		"air":
			combat.apply_damage(t, dmg, post, dir * (3.0 + 3.0 * i), false, "FEINT")
			var down_for: float = 0.5 + 1.2 * i
			if int(s.get("ai_state", 0)) != combat.AIState.DEAD:
				s["ai_state"] = combat.AIState.STAGGERED
				s["state_timer"] = maxf(float(s.get("state_timer", 0.0)), down_for)
				# From the second threshold on the wind drags the rival in.
				if stage >= 2:
					var pull: Vector3 = player.global_position - t.global_position
					pull.y = 0.0
					s["vel"] = pull.normalized() * (10.0 + 10.0 * i)
		"stone":
			# HEAVY breaks a raised guard; the knockback is what throws it into a wall.
			combat.apply_damage(t, dmg, post * 1.4, dir * (13.0 + 15.0 * i) + Vector3(0.0, 3.5, 0.0), stage >= 2, "HEAVY")
	player.fx_hit_flash(combat._rival_model_root(t), "finisher" if stage >= 3 else ("heavy_hit" if stage >= 1 else "light_hit"))
	player.fx_light_pulse(at, look["edge"], 1.2 + 1.2 * i, 0.12)
	if player.dash_vfx != null and not own_pictures:
		player.dash_vfx.spawn_step_sigil(at, look["edge"], 1.5 + 1.5 * i)
	if stage >= 2 and (e == "fire" or e == "stone"):
		_explode(p, at)

# From the second threshold, fire and stone also hurt everyone around the impact.
func _explode(p: Dictionary, at: Vector3) -> void:
	explosions += 1
	var stage: int = p["stage"]
	var radius: float = _tune("magic_blast_radius", 3.2) * (1.0 + 0.45 * float(stage - 2))
	for other in combat.target_stats.keys():
		if is_instance_valid(other) and other is Node3D:
			var gap: float = (other as Node3D).global_position.distance_to(at)
			if gap <= radius and not (other == p.get("hit", null)):
				var falloff: float = 1.0 - 0.5 * gap / radius
				var out: Vector3 = ((other as Node3D).global_position - at).normalized()
				combat.apply_damage(other as Node3D, float(p["dmg"]) * 0.6 * falloff, 30.0, out * 9.0 + Vector3(0.0, 4.0, 0.0))
	if player.dash_vfx != null:
		player.dash_vfx.check_destruction(at, radius, Vector3.UP, stage >= 3)
		if own_pictures:
			return
		player.dash_vfx.spawn_meteor_impact(Vector3(at.x, 0.0, at.z))
		player.dash_vfx.spawn_cel_smoke(at, 6, Vector3.UP, 1.0 + 0.5 * float(stage - 2))
	combat.trigger_impact_slash(at, -35.0, 1.0 + 0.2 * float(stage - 2))

# --- rival status (burn, slow), once per physics tick ------------------------
func tick_status(t: Node3D, s: Dictionary, delta: float) -> void:
	if float(s.get("slow_t", 0.0)) > 0.0:
		s["slow_t"] = float(s["slow_t"]) - delta
	if float(s.get("burn_t", 0.0)) <= 0.0:
		return
	s["burn_t"] = float(s["burn_t"]) - delta
	s["burn_acc"] = float(s.get("burn_acc", 0.0)) + delta
	if float(s["burn_acc"]) < 0.5 or int(s.get("ai_state", 0)) == combat.AIState.DEAD:
		return
	var tick: float = float(s["burn_dps"]) * float(s["burn_acc"])
	s["burn_acc"] = 0.0
	s["hp"] = maxf(0.0, float(s["hp"]) - tick)
	combat._pop_damage_number(t.global_position + Vector3(0, 1.9, 0), tick, Color(1.0, 0.5, 0.15), false)
	player.fx_light_pulse(t.global_position + Vector3(0, 1.0, 0), LOOK["fire"]["edge"], 0.5, 0.1)
	if float(s["hp"]) <= 0.0:
		combat._kill_rival(t, s)

# How fast a rival acts: water slows its cadence and its walking.
func slow_factor(s: Dictionary) -> float:
	return float(s.get("slow_mult", 1.0)) if float(s.get("slow_t", 0.0)) > 0.0 else 1.0

# --- the charge orb -----------------------------------------------------------
func _process(delta: float) -> void:
	if not StallLog.on:
		_do_process(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_process(delta)
	StallLog.add("magic", t0)

func _do_process(_delta: float) -> void:
	if _orb == null or player == null or combat == null or not active():
		return
	var dual: bool = combat.is_spell_weaving()
	if (combat.left_weave_touch_id == -1 and not dual) or (ruled() and not dual and not charge.on):
		_orb.visible = false
		_stage_shown = 0
		return
	var i: float = float(combat.cast_charge) if dual else held_intensity()
	var stage: int = stage_for(i)
	var look: Dictionary = LOOK.get(element, {})
	var core: Color = look.get("core", NEUTRAL)
	var edge: Color = look.get("edge", NEUTRAL.darkened(0.3))
	_orb_mat.set_shader_parameter("core_color", core)
	_orb_mat.set_shader_parameter("edge_color", edge)
	var in_fpp: bool = player.fpp_view_active
	_anchor.global_position = palm_world() - (player.camera.global_transform.basis.y * _tune("fpp_orb_drop_m", 0.05) if in_fpp else Vector3.ZERO)
	# Small at first, then it swells; each threshold gives it a visible jump.
	_orb.scale = Vector3.ONE * (0.25 + 0.9 * i + 0.12 * float(stage)) * (_tune("fpp_orb_scale", FPP_ORB_SCALE) if in_fpp else 1.0)
	_orb.visible = true
	if stage > _stage_shown and not dual:
		player.fx_light_pulse(_anchor.global_position, edge, 1.2 + 0.3 * float(stage), 0.1)
		if player.dash_vfx != null:
			if not own_pictures:
				player.dash_vfx.spawn_step_sigil(player.global_position, edge, 1.0 + 0.4 * float(stage))
	_stage_shown = stage
