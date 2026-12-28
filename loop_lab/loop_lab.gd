extends Node3D

# The loop boss, on its own and playable:  godot --path . res://loop_lab/loop.tscn
# He stabs you, lifts you on his sword, the bell tolls, and you wake in the same arena beside your old body. Nothing resets: the bodies stay, his wounds stay
# (mostly), the ground stays broken. Only his death ends it. The game's own arena, controls, blows and look are used as they are; nothing outside this folder changes.
const Keeper := preload("res://loop_lab/keeper.gd")
const Pile := preload("res://loop_lab/pile.gd")
const Bell := preload("res://loop_lab/bell.gd")
const Hud := preload("res://loop_lab/hud.gd")
const Moves := preload("res://loop_lab/keeper_moves.gd")

# Every number and every idea in one place; F2 shows them in the game.
var rules: Dictionary = {
	"boss_health": 10000.0, "boss_damage": 1.0, "boss_speed": 1.0, "boss_pause": 1.0,
	"heals_per_life": 0.30,        # share of his lost health that one of your lives pays back
	"first_scene_s": 5.2, "next_scene_s": 3.1,
	# ideas, each opens after that many deaths (0 = from the start, -1 = off)
	"blades_stay": 1.0, "he_throws": 2.0, "shield": 3.0, "play_dead": 4.0}
const IDEAS: Array = [["blades_stay", "Your blades stay in your old body: pull them out"], ["he_throws", "He picks up your bodies and throws them"], ["shield", "Lift a body as a shield, then hurl it"], ["play_dead", "Lie down among your bodies: he looks for the wrong one"]]
const USUAL: Dictionary = {"blades_stay": 1.0, "he_throws": 2.0, "shield": 3.0, "play_dead": 4.0}
const ARENA: int = 2               # Gothic Eclipse
const TOUCH_M: float = 1.9

var main: Node = null
var studio: Control = null
var player: CharacterBody3D = null
var combat: Node = null
var keeper: Keeper = null
var pile: Pile = null
var hud: Hud = null
var lens: Camera3D = null
var deaths: int = 0
var part: String = "load"          # load, fight, kill, wake, back, end
var part_s: float = 0.0
var ready_now: bool = false
var quiet_glow: bool = false
var armed_hands: bool = true       # false = your blades are still in your old body
var unarmed_told: float = 0.0
var lying: bool = false            # you play dead
var scene_len: float = 5.2
var tier: float = -1.0             # -1 = as the game is set
var _wake := Vector3.ZERO
var _wake_yaw: float = 0.0
var _side: float = 1.0
var _wide_from := Vector3.ZERO
var _wide_to := Vector3.ZERO
var _hang_x: float = 0.0           # how far along the blade you are
var _swing := Vector2.ZERO
var _swing_v := Vector2.ZERO
var _cut_from := Transform3D.IDENTITY
var _cut_fov: float = 60.0
var _flung: bool = false
var _tolled: int = 0
var _bell: AudioStream = null
var _bells: Array[AudioStreamPlayer] = []
var _bell_at: int = 0
var _shake: float = 0.0
var _seen: Dictionary = {}
var _start_yaw: float = 0.0
var _seek: int = -1                # the body he takes you for
var _seek_s: float = 0.0

func _ready() -> void:
	for a in preload("res://play_all/tests.gd").words():
		if a.begins_with("tier="):
			tier = float(a.get_slice("=", 1))
		elif a.contains("=") and rules.has(a.get_slice("=", 0)):
			rules[a.get_slice("=", 0)] = float(a.get_slice("=", 1))
	main = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	add_child(main)
	process_priority = 100
	process_physics_priority = 80 # before him
	_start.call_deferred()

func _start() -> void:
	for _i in range(20):
		await get_tree().process_frame
	studio = main.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var lent: Dictionary = {"vrm_model": 1.0, "fighter_model": 1.0, "ink_v2": true, "immortal_mode": true, "teach_seen": true, "perf_auto_bench": false, "auto_quality": false, "cam_view_lock": 1.0,
		"cam_fight_top": 0.5, "cam_fight_dist": 4.2, "rival_hp_mult": 1.0, "boss_phase2_enabled": false}
	if tier >= 0.0:
		lent["quality_tier"] = tier
	player.data_store.borrow(lent)
	player.apply_quality_tier()
	studio.travel_to_region(ARENA)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.practice = true
	combat.seat_rival_slot(-1)
	for _i in range(30):
		await get_tree().process_frame
	pile = Pile.new()
	add_child(pile)
	pile.setup(self)
	keeper = Keeper.new()
	add_child(keeper)
	keeper.setup(self, combat.primary_rival())
	lens = Camera3D.new()
	lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(lens)
	hud = Hud.new()
	studio.get_parent().add_child(hud)
	hud.setup(self)
	_bell = Bell.ring(98.0)
	for _i in range(3):
		var v := AudioStreamPlayer.new()
		v.stream = _bell
		v.bus = player.dash_vfx.sounds.BUS_FX
		add_child(v)
		_bells.append(v)
	begin_fight()
	ready_now = true

func begin_fight() -> void:
	deaths = 0
	pile.clear()
	hud.told = ""
	hud.lid = 1.0
	quiet_glow = false
	keeper.body.whole()
	keeper.held = -1
	keeper.fooled = -1
	keeper.body.count(0)
	keeper.hp_max = rule("boss_health")
	keeper.hp = keeper.hp_max
	keeper._write_health()
	keeper.stop_move()
	keeper.place(Vector3(0.0, 0.0, -1.5), PI)
	keeper.pause_s = 1.2
	_have_blades(true)
	combat.reset_duel() # puts you in the middle, so your place comes after it
	player.revive(Vector3(0.0, 1.0, 8.0))
	_lock()
	_scene(false)
	keeper.on = true
	hud.say("THE TOLLKEEPER", "Kill him. There is no other way out.", 2.6)

func _lock() -> void:
	player.is_locked_on = true
	player.lock_target = keeper.td

func rule(key: String) -> float:
	return float(rules[key])

func allowed(idea: String) -> bool:
	var from: float = rule(idea)
	return from >= 0.0 and deaths >= int(from)

func player_ahead() -> Vector3:
	var way: Vector3 = (keeper.pos - player.global_position) * Vector3(1, 0, 1)
	if player.is_locked_on and way.length() > 0.2:
		return way.normalized()
	return -player.visual_root.global_basis.z.normalized()

# --- sound, stone, shaking ----------------------------------------------------------------------------------------------------------------

func toll(loud: float, high: float = 1.0) -> void:
	var v: AudioStreamPlayer = _bells[_bell_at]
	_bell_at = (_bell_at + 1) % _bells.size()
	v.volume_db = linear_to_db(clampf(loud, 0.05, 1.4))
	v.pitch_scale = high
	if DisplayServer.get_name() != "headless":
		v.play()
	keeper.body.kick("Clapper", Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)) * loud)

func sfx(cue: String) -> void:
	player.dash_vfx.play_sfx(cue)

func strike(at: Vector3, power: float) -> void:
	if studio.target_tier != null and studio.target_tier.impact != null:
		studio.target_tier.impact.strike(at, power)
	elif player.fight_director != null:
		player.fight_director.impacts.hit(at, Vector3.ZERO, true, power >= 1.0)

func quake(at: Vector3, away: Vector3, power: float) -> void:
	var on := Vector3(at.x, 0.05, at.z)
	sfx("rubble")
	player.fight_director.impacts.ground_crack(on)
	if studio.target_tier != null and studio.target_tier.debris != null:
		studio.target_tier.debris.burst(on, away, power, 1.3)
	strike(on, power * 0.9)
	_shake = maxf(_shake, 0.5 * power)
	if part == "fight":
		player.cam_shake_trauma = minf(1.0, player.cam_shake_trauma + 0.5)

func footfall(_at: Vector3, far: float) -> void:
	if far > 0.35 and part != "load":
		player.cam_shake_trauma = minf(1.0, player.cam_shake_trauma + 0.05)

func ash_at(at: Vector3) -> void:
	player.dash_vfx.spawn_cel_smoke(at + Vector3.UP * 0.2, 3, Vector3.UP, 0.8)

func on_keeper_hurt(_much: float) -> void:
	pass

# --- the ideas ----------------------------------------------------------------------------------------------------------------------------

func _have_blades(yes: bool) -> void:
	armed_hands = yes
	if player.weapon != null and is_instance_valid(player.weapon):
		if not yes:
			player.put_weapon_away()
	for n in player.active_skeleton.get_children():
		if n is MeshInstance3D and String(n.name).ends_with("Prop_BackBlades"):
			(n as MeshInstance3D).visible = yes # the two blades cut out of it (weapon_mode.gd) go with it

# What G would do now: [word, text].
func offer() -> Array:
	if part != "fight" or player.state == player.MoveState.HITSTUN:
		return []
	if lying:
		return ["rise", "G  get up"]
	if pile.shield >= 0:
		return ["hurl", "G  hurl your body at him"]
	var feet: Vector3 = player.global_position - Vector3.UP * 0.8
	if not armed_hands and pile.near(feet, TOUCH_M, true) >= 0:
		return ["pull", "G  pull your blades out"]
	if allowed("shield") and pile.near(feet, TOUCH_M) >= 0:
		return ["lift", "G  lift your body as a shield"]
	return []

func act() -> void:
	var o: Array = offer()
	if o.is_empty():
		return
	var feet: Vector3 = player.global_position - Vector3.UP * 0.8
	match str(o[0]):
		"pull":
			pile.bodies[pile.near(feet, TOUCH_M, true)]["blade"] = false
			pile._dirty = 1.0
			_have_blades(true)
			player._wear_weapon()
			player.play_combat_clip("w_draw", "", 0.45)
			if player.weapon != null:
				player.weapon.arm(player, true) # out of the body straight into his fists
			sfx("deflect_clang")
			keeper.log.append("you pulled your blades")
		"lift":
			var i: int = pile.near(feet, TOUCH_M)
			if pile.bodies[i]["blade"]:
				_have_blades(true)
			pile.lift(i)
			sfx("vanish")
			keeper.log.append("you lifted a body")
		"hurl":
			pile.hurl_shield(keeper.pos + Vector3.UP * 1.7)
			player.play_character_anim("cleave")
			sfx("slash_heavy")
			keeper.log.append("you hurled a body")
		"rise":
			_play_dead(false)

func on_thrown_at_him(at: Vector3) -> void:
	var s: Dictionary = keeper.stats()
	s["hp"] = maxf(1.0, float(s["hp"]) - 160.0)
	s["posture"] = float(s["max_posture"])
	s["ai_state"] = combat.AIState.STAGGERED
	s["stagger_timer"] = 1.2
	strike(at, 1.0)
	sfx("punch_heavy")

func on_thrown_at_you(at: Vector3, speed: Vector3) -> void:
	if part != "fight" or player.dash_evades():
		return
	if pile.shield >= 0:
		pile.break_shield(speed * 0.4 + Vector3.UP * 3.0)
		sfx("guard")
		return
	var hurt: float = 140.0 * rule("boss_damage") * (0.3 if player.state == player.MoveState.GUARD or combat.sonic_sway_holding else 1.0)
	keeper.log.append("your body hit you")
	if player.hp - hurt <= 0.0:
		on_you_die()
		return
	player.take_damage(hurt, "heavy_hit")
	player.apply_hitstun(0.5, (speed * Vector3(1, 0, 1)).normalized() * 9.0 + Vector3.UP * 4.0)
	player.hit_feel("heavy", speed.normalized())
	strike(at, 0.9)
	sfx("punch_heavy")

# You lie still among your own bodies. He loses you, walks to the wrong one, lifts it by the collar, shakes it, listens. If you hit him then, it hurts twice.
func _play_dead(on: bool) -> void:
	lying = on
	keeper.fooled = -1
	if on:
		player.velocity = Vector3.ZERO
		if player.weapon != null and is_instance_valid(player.weapon) and player.weapon.armed:
			player.put_weapon_away()
		player.play_combat_clip("down", "ko_collapse", 999.0)
		var wrong: int = -1
		var near: float = 99.0
		for i in range(pile.bodies.size()):
			var off: float = pile.at(i).distance_to(player.global_position)
			if off > 2.4 and off < near and not pile.bodies[i]["held"]:
				near = off
				wrong = i
		keeper.fooled = wrong
		keeper.log.append("you play dead")
	else:
		player.slash_anim_lock = 0.0
		if player.state != player.MoveState.DASH and not combat.strike_pending():
			player.play_combat_clip("getup", "", 0.45)

# --- dying --------------------------------------------------------------------------------------------------------------------------------

func on_you_die() -> void:
	if part != "fight":
		return
	if lying:
		_play_dead(false)
	keeper.on = false
	if pile.shield >= 0:
		pile.break_shield(Vector3.UP * 2.0)
	if keeper.held >= 0:
		pile.throw(keeper.held, pile.at(keeper.held), keeper.pos + keeper.ahead() * 3.0, 9.0)
		pile.bodies[keeper.held]["flying"] = 0.0
		keeper.held = -1
	scene_len = rule("first_scene_s") if deaths == 0 else rule("next_scene_s")
	deaths += 1
	keeper.log.append("death %d" % deaths)
	_scene(true)
	_go("kill")
	_flung = false
	_tolled = 0
	_hang_x = 0.40
	_swing = Vector2(0.0, -0.3)
	_swing_v = Vector2(0.0, 5.0)
	var to: Vector3 = (player.global_position - keeper.pos) * Vector3(1, 0, 1)
	keeper.yaw = Keeper.yaw_to(to if to.length() > 0.2 else keeper.ahead())
	keeper._yaw_was = keeper.yaw
	keeper.begin("run_through")
	player.hp = player.max_hp # the scene hides the bars
	player.velocity = Vector3.ZERO
	_find_wake()
	# seen from the open side, so no pillar stands in the picture
	var room: Array = [0.0, 0.0]
	var middle: Vector3 = keeper.pos + Vector3.UP * 1.6
	for k in range(2):
		var way: Vector3 = keeper.ahead().rotated(Vector3.UP, -1.25 if k == 0 else 1.25)
		room[k] = _free(middle, way, 7.0)
	_side = -1.0 if float(room[0]) >= float(room[1]) else 1.0
	_cut_from = player.camera.global_transform
	_cut_fov = player.camera.fov

func _free(from: Vector3, way: Vector3, far: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + way * far, 1)
	var skip: Array[RID] = [player.get_rid()]
	if keeper.td is CollisionObject3D:
		skip.append((keeper.td as CollisionObject3D).get_rid())
	q.exclude = skip
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	return far if hit.is_empty() else from.distance_to(hit["position"])

# A free place about eight metres off, from which he can be seen.
func _find_wake() -> void:
	var best: float = -1.0
	for k in range(12):
		var way: Vector3 = keeper.ahead().rotated(Vector3.UP, TAU * float(k) / 12.0 + 0.4)
		var spot: Vector3 = keeper.pos + way * 6.4
		if (player.keep_inside_arena(spot, 4.0) - spot).length() > 0.05:
			continue
		var worth: float = 0.0
		for off in [-0.24, -0.06, 0.0, 0.06, 0.24]:
			worth += _free(keeper.pos + Vector3.UP * 1.4, way.rotated(Vector3.UP, off), 9.5)
		worth += _free(spot + Vector3.UP, way.cross(Vector3.UP), 1.5) + _free(spot + Vector3.UP, -way.cross(Vector3.UP), 1.5)
		worth += 1.5 * way.dot(keeper.ahead()) # rather where you were looking from
		if pile.near(spot, 1.3) >= 0:
			worth -= 3.0 # not inside an old body
		if worth > best:
			best = worth
			_wake = spot
	_wake_yaw = Keeper.yaw_to(keeper.pos - _wake)

func _go(next: String) -> void:
	part = next
	part_s = 0.0

# In a scene the game stands still and this camera sees; outside of it nothing here touches the camera.
func _scene(on: bool) -> void:
	player.p5_camera_override = on
	studio.visible = not on
	if on:
		lens.make_current()
	else:
		player.camera.make_current()

func on_keeper_dead() -> void:
	keeper.begin("fall")
	_go("end")
	_scene(true)
	# You stand before him, not in him, on the side the lens is not on.
	var chest: Vector3 = keeper.pos + Vector3.UP * 1.5
	_side = 1.0 if _free(chest, keeper.ahead().rotated(Vector3.UP, 0.85), 7.0) >= _free(chest, keeper.ahead().rotated(Vector3.UP, -0.85), 7.0) else -1.0
	var spot: Vector3 = keeper.pos + keeper.ahead().rotated(Vector3.UP, -0.55 * _side) * 3.1
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(spot.x, 0.9, spot.z)
	player.reset_physics_interpolation()
	player.visual_root.global_rotation.y = Keeper.yaw_to(keeper.pos - spot)
	player.slash_anim_lock = 0.0
	player.play_combat_clip("w_idle_tired" if player.weapon_armed() else "idle_tired", "idle", 0.0)
	_tolled = 0
	keeper.log.append("loop broken after %d" % deaths)
	toll(1.3, 0.8)
	strike(keeper.pos + Vector3.UP * 2.4, 1.0)

func skip() -> void:
	if part == "kill" and part_s > 0.5:
		part_s = maxf(part_s, _kill_len())
	elif part == "wake" and part_s > 0.3:
		part_s = maxf(part_s, _wake_len())

func _kill_len() -> float: # the lids are closed at the end of it
	return scene_len * 0.50

func _wake_len() -> float:
	return scene_len * 0.50

func _physics_process(delta: float) -> void:
	if not ready_now:
		return
	unarmed_told = maxf(0.0, unarmed_told - delta)
	if part == "fight":
		_fight(delta)

func _fight(_delta: float) -> void:
	if not armed_hands and player.weapon != null and is_instance_valid(player.weapon) and (player.weapon.armed or player.weapon.busy()):
		player.put_weapon_away() # there is nothing on his back
		hud.hint("Your blades are still in your old body.")
	if lying:
		player.velocity = Vector3.ZERO
		if combat.strike_pending() or Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3 or player.state == player.MoveState.DASH:
			_play_dead(false)
	if deaths > 0:
		for idea in IDEAS:
			if allowed(idea[0]) and not _seen.has(idea[0]) and idea[0] != "he_throws":
				_seen[idea[0]] = true
				if deaths == int(rule(idea[0])):
					hud.hint(["Your blades are still in your old body.", "", "A dead body can still take a blow for you.", "Hold still among the dead (C), and he may take you for one."][IDEAS.find(idea)])

func _process(delta: float) -> void:
	if not ready_now:
		return
	part_s += delta
	_shake = maxf(0.0, _shake - delta * 1.6)
	match part:
		"load":
			if part_s > 0.05:
				_go("fight")
		"kill":
			_killing(delta)
		"wake":
			_waking(delta)
		"back":
			_coming_back(delta)
		"end":
			_ending(delta)

# He runs you through and lifts you.
func _killing(delta: float) -> void:
	var t: float = keeper.t
	var in_at: float = 0.215
	var x: float = clampf(t / 0.16, 0.0, 1.0)
	var you: Vector3 = player.global_position
	if t < in_at and not pile.hanging: # you two are pulled to the length of his arm
		var want: Vector3 = keeper.pos + keeper.ahead() * 2.9
		player.global_position = Vector3(lerpf(you.x, want.x, 0.3), lerpf(you.y, 0.9, 0.3), lerpf(you.z, want.z, 0.3))
		player.visual_root.global_rotation.y = lerp_angle(player.visual_root.global_rotation.y, keeper.yaw + PI, 0.4)
	elif not pile.hanging:
		pile.hang(armed_hands)
		pile.fresh.take("clutch", 0.05)
		player.visible = false
		strike(_on_blade(), 1.0)
		sfx("punch_heavy")
		sfx("shatter")
		_shake = 0.9
		player.fight_director.impacts.splat(_on_blade() * Vector3(1, 0, 1) + Vector3.UP * 0.04, 1.6)
	if pile.hanging:
		_dangle(delta, 0.40 + 0.10 * smoothstep(0.5, 1.6, t))
		if t > 0.62 and _tolled == 0:
			_tolled = 1
			pile.fresh.take("hang", 0.75)
		if t > minf(1.05, _kill_len() * 0.55) and _tolled == 1:
			_tolled = 2
			toll(1.2, 0.72)
			keeper.flare = 1.0
			keeper.body.count(deaths)
	# From the side, low, so he stands against the windows; it creeps nearer and up with you.
	var ahead: Vector3 = keeper.ahead()
	var out: Vector3 = ahead.rotated(Vector3.UP, 1.25 * _side)
	var e: float = smoothstep(0.0, _kill_len(), part_s)
	var from: Vector3 = keeper.pos + ahead * 1.3 + out * lerpf(4.9, 4.1, e) + Vector3.UP * lerpf(0.75, 1.15, e)
	var to: Vector3 = keeper.pos + ahead * lerpf(1.5, 1.35, e) + Vector3.UP * lerpf(1.35, 2.05, smoothstep(0.5, 1.4, t))
	var cut: Transform3D = Transform3D(Basis.IDENTITY, from).looking_at(to, Vector3.UP)
	if t < in_at:
		_look(_cut_from.interpolate_with(cut, 0.10 * x), _cut_fov, delta)
	else:
		_look(cut, 52.0, delta)
	hud.lid = 1.0 - smoothstep(_kill_len() - 0.42, _kill_len() - 0.05, part_s)
	if part_s >= _kill_len():
		_wake_up()

func _on_blade() -> Vector3:
	return keeper.body.blade_at(_hang_x)

# You hang by the chest and swing after the blade.
func _dangle(delta: float, along: float) -> void:
	_hang_x = along
	_swing_v += (-_swing * 38.0 - _swing_v * 2.6) * delta
	_swing += _swing_v * delta
	var turn: Basis = Basis(Vector3.UP, keeper.yaw + PI) # you face him
	turn = Basis(turn.x, _swing.y * 0.35) * Basis(turn.z, _swing.x * 0.35 + 0.05) * turn
	pile.hang_at(_on_blade(), turn)

func _wake_up() -> void:
	_go("wake")
	hud.lid = 0.0
	pile.fresh.take("hang", 0.0)
	_swing = Vector2(0.5, 0.2)
	_swing_v = Vector2(0.0, 2.0)
	keeper.yaw = Keeper.yaw_to(_wake - keeper.pos) + 0.35
	keeper._yaw_was = keeper.yaw
	keeper.begin("show")
	keeper.place(keeper.pos, keeper.yaw)
	keeper.hp = minf(keeper.hp_max, keeper.hp + (keeper.hp_max - keeper.hp) * rule("heals_per_life"))
	keeper._write_health()
	player.revive(Vector3(_wake.x, 1.0, _wake.z))
	player.visual_root.global_rotation.y = _wake_yaw
	player.visible = false
	if allowed("blades_stay"):
		_have_blades(false)
	hud.death(deaths)

# First you see the floor, then him, and what hangs from his sword.
func _waking(delta: float) -> void:
	var n: float = part_s / _wake_len()
	_dangle(delta, 0.50)
	var up: float = smoothstep(0.42, 0.95, n)
	var turn: float = smoothstep(0.10, 0.52, n)
	var from: Vector3 = Vector3(_wake.x, lerpf(0.30, 1.52, up), _wake.z) + Basis(Vector3.UP, _wake_yaw) * Vector3(lerpf(0.10, 0.0, up), 0.0, sin(up * PI) * -0.18)
	var him: Vector3 = keeper.pos + Vector3.UP * lerpf(1.9, 2.25, up)
	var side: Vector3 = Basis(Vector3.UP, _wake_yaw) * Vector3(-3.4, 0.0, 0.0)
	var view: Transform3D = Transform3D(Basis.IDENTITY, from).looking_at(him + side * (1.0 - turn) - Vector3.UP * 1.0 * (1.0 - turn), Vector3.UP)
	view.basis = view.basis * Basis(Vector3(0, 0, 1), deg_to_rad(lerpf(64.0, 0.0, smoothstep(0.14, 0.80, n)) + sin(n * 9.0) * 2.0 * (1.0 - up)))
	_look(view, lerpf(58.0, 55.0, up), delta)
	# opens a little, closes once more, opens
	var lid: float = smoothstep(0.02, 0.13, n) * 0.45
	lid = lerpf(lid, 0.06, smoothstep(0.17, 0.23, n))
	hud.lid = lerpf(lid, 1.0, smoothstep(0.25, 0.42, n))
	if n >= 1.0:
		hud.lid = 1.0
		_go("back")
		_cut_from = lens.global_transform
		_cut_fov = lens.fov
		keeper.begin("fling")
		combat.reset_duel()
		player.revive(Vector3(_wake.x, 1.0, _wake.z))
		player.visual_root.global_rotation.y = _wake_yaw
		keeper._write_health()
		player.p5_camera_override = false
		studio.visible = true
		_lock()

# The view goes over to the game's own camera while he throws the old body off his blade.
func _coming_back(delta: float) -> void:
	var let: float = float(Moves.MOVES["fling"]["release"])
	if not _flung:
		_dangle(delta, 0.50 + 0.42 * smoothstep(let - 0.14, let, keeper.t))
		if keeper.t >= let:
			_flung = true
			var way: Vector3 = (_wake - keeper.pos).normalized()
			var blade: bool = pile.fresh.blades and allowed("blades_stay")
			pile.let_go(way.rotated(Vector3.UP, 0.22 * _side) * 6.5 + Vector3.UP * 2.2, Vector3.UP.cross(way) * 2.6, blade)
			sfx("slash_heavy")
	var x: float = clampf(part_s / 0.62, 0.0, 1.0)
	var e: float = x * x * (3.0 - 2.0 * x)
	var goal: Transform3D = player.camera.global_transform
	var now: Transform3D = _cut_from.interpolate_with(goal, e)
	player.visible = now.origin.distance_to(Vector3(player.global_position.x, now.origin.y, player.global_position.z)) > 0.75 or x >= 1.0
	_look(now, lerpf(_cut_fov, player.camera.fov, e), delta)
	if x >= 1.0:
		player.camera.make_current()
	if keeper.t >= 1.15:
		keeper.stop_move()
		keeper.pause_s = 0.35
		keeper.on = true
		_go("fight")

# He kneels, the crack runs through the bell, it bursts, and every body you left turns to ash.
func _ending(delta: float) -> void:
	var t: float = keeper.t
	var ahead: Vector3 = keeper.ahead()
	var a: float = lerpf(0.55, 1.15, smoothstep(0.0, 5.0, part_s))
	var from: Vector3 = keeper.pos + ahead.rotated(Vector3.UP, a * _side) * lerpf(4.4, 6.4, smoothstep(2.0, 5.0, part_s)) + Vector3.UP * lerpf(1.1, 1.9, smoothstep(1.5, 5.0, part_s))
	var view: Transform3D = Transform3D(Basis.IDENTITY, from).looking_at(keeper.pos + Vector3.UP * lerpf(2.0, 0.9, smoothstep(0.6, 3.4, part_s)), Vector3.UP)
	if _tolled >= 2: # from far off: you, him, and everything you left here
		view = Transform3D(Basis.IDENTITY, _wide_from.lerp(_wide_to, 0.05 * smoothstep(4.0, 9.0, part_s))).looking_at(_wide_to, Vector3.UP)
	_look(view, 48.0, delta)
	player.visible = true
	if t < 2.4:
		keeper.flare = 0.6 + 0.4 * sin(part_s * 24.0) * smoothstep(1.0, 2.4, t)
	if t > 2.5 and _tolled == 0:
		_tolled = 1
		toll(1.4, 0.5)
		var head: Vector3 = keeper.body.bone_at("Head").origin + Vector3.UP * 0.2
		strike(head, 1.0)
		sfx("shatter")
		sfx("ko")
		_shake = 1.0
		keeper.body.shatter()
		if studio.target_tier != null and studio.target_tier.debris != null:
			studio.target_tier.debris.burst(head * Vector3(1, 0, 1) + Vector3.UP * 0.1, ahead, 1.0, 1.0)
		quiet_glow = true
	if part_s > 4.0 and _tolled == 1: # and now all of them at once
		_tolled = 2
		_wide_shot()
		pile.falling_s = 0.0
	if part_s > 7.2 and _tolled == 2:
		_tolled = 3
		hud.told = "THE LOOP IS BROKEN"
		hud.told_small = "It took %d of your lives.   R  again" % deaths if deaths > 0 else "He never took one life.   R  again"

func _wide_shot() -> void:
	var sum: Vector3 = keeper.pos + player.global_position
	for i in range(pile.bodies.size()):
		sum += pile.at(i)
	sum = sum / float(pile.bodies.size() + 2) * Vector3(1, 0, 1)
	var wide: float = 3.0
	for i in range(pile.bodies.size()):
		wide = maxf(wide, (pile.at(i) - sum).length())
	_wide_to = sum + Vector3.UP * 0.7
	var best: float = -1.0
	for k in range(16):
		var way := Vector3(sin(TAU * k / 16.0), 0.0, cos(TAU * k / 16.0))
		var far: float = minf(wide, 7.0) + 2.6
		var worth: float = 0.0
		for off in [-0.22, 0.0, 0.22]:
			worth += _free(_wide_to + Vector3.UP * 0.6, way.rotated(Vector3.UP, off), far + 1.0)
		if worth > best:
			best = worth
			_wide_from = _wide_to + way * minf(far, _free(_wide_to + Vector3.UP * 0.6, way, far + 1.0) - 0.4) + Vector3.UP * 2.9

func _look(view: Transform3D, fov: float, _delta: float) -> void:
	var s: float = _shake * _shake * 0.10
	lens.fov = fov
	lens.global_transform = view.translated_local(Vector3(randf_range(-s, s), randf_range(-s, s), 0.0))

func _unhandled_input(event: InputEvent) -> void:
	_input_key(event)

func _input_key(event: InputEvent) -> void:
	if not ready_now:
		return
	if part in ["kill", "wake"] and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed() and not event.is_echo():
		skip()
		return
	if event is InputEventScreenTouch and event.pressed and part == "fight" and hud.on_prompt((event as InputEventScreenTouch).position):
		act()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_G:
				act()
			KEY_C:
				if part == "fight" and allowed("play_dead"):
					_play_dead(not lying)
			KEY_F2:
				hud.menu = not hud.menu
			KEY_R:
				if part == "end" or hud.menu:
					hud.menu = false
					begin_fight()
			_:
				if hud.menu:
					hud.menu_key((event as InputEventKey).keycode)
