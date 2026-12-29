extends Node

# The Tollkeeper's mind and weight. The game's own rival (gesture_combat.gd target_stats) stays under him as the thing your blows land on, so your moves, reach,
# damage, posture and counters are the real ones; how he walks, strikes and answers is decided here. Nothing in the game's files is changed.
const Body := preload("res://loop_lab/keeper_body.gd")
const Moves := preload("res://loop_lab/keeper_moves.gd")
const NAME: String = "THE TOLLKEEPER"
const STEP_S: float = 0.36
const BULK_M: float = 1.15

var lab: Node = null
var player: Node3D = null
var combat: Node = null
var td: Node3D = null              # the game's rival under him
var body: Body = null
var on: bool = false               # he fights; off = somebody else moves him (a scene)
var pos := Vector3.ZERO            # where he stands, on the floor
var yaw: float = 0.0
var hp: float = 1.0
var hp_max: float = 1.0
var move: String = ""
var t: float = 0.0
var speed: float = 1.0
var pause_s: float = 1.2
var struck: bool = false           # this blow has already landed on you
var flare: float = 0.0             # light in the crack, 0..1
var walk := Vector3.ZERO
var last: String = ""
@warning_ignore("shadowed_global_identifier")
var log: Array[String] = []        # what he did, for the test
var _table: Array = []
var _pose: Dictionary = {}
var _pose_was: Dictionary = {}
var _pos_was := Vector3.ZERO
var _yaw_was: float = 0.0
var _blade_was: Array[Vector3] = []
var _feet: Array = []
var _nudge := Vector3.ZERO         # your blows bend him a little
var _nudge_v := Vector3.ZERO
var _clock: float = 0.0
var _in_a_row: int = 0
var _rng := RandomNumberGenerator.new()
var _quaked: bool = false
var _warned: bool = false
var fooled: int = -1               # the body he takes for you while you play dead
var chain: bool = false            # another blow follows this one at once
var chained: bool = false
var held: int = -1                 # the body in his left hand (loop_lab/pile.gd)

func setup(p_lab: Node, p_td: Node3D) -> void:
	lab = p_lab
	player = lab.player
	combat = lab.combat
	td = p_td
	_rng.seed = 7
	process_physics_priority = 90 # after the fight and the player have moved
	process_priority = 90
	var old: Node = td.get_node_or_null("BossVeilModel")
	var path: String = str(old.get_meta("v10_model_path", "")) if old != null else ""
	if old != null:
		td.remove_child(old)
		old.queue_free()
	body = Body.new()
	body.name = "BossVeilModel" # the name every hit effect looks for
	body.set_meta("v10_model_path", path)
	body.top_level = true
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	td.add_child(body)
	body.build(player)
	for m in td.find_children("*", "MeshInstance3D", false, false):
		(m as Node3D).visible = false
	var s: Dictionary = stats()
	s["weapon"] = body
	s["anim"] = null
	s["boss_name"] = NAME
	s["max_posture"] = 620.0
	s["stats"] = _numbers()
	hp_max = lab.rule("boss_health")
	hp = hp_max
	_write_health()
	_pose = Body.BASE.duplicate()
	_pose_was = _pose
	for i in range(2):
		_feet.append({"at": Vector3.ZERO, "yaw": 0.0, "from": Vector3.ZERO, "from_yaw": 0.0, "to": Vector3.ZERO, "to_yaw": 0.0, "t": 1.0, "s": STEP_S})

# The game never kills him by itself: its "one killing blow leaves him at 1" rule holds every time, and what follows is the lab's scene.
func _numbers() -> Dictionary:
	var n: Dictionary = combat.FighterStats.of(8).duplicate(true)
	n["trait"] = "last_ember"
	return n

func stats() -> Dictionary:
	return combat.target_stats[td]

func _write_health() -> void:
	var s: Dictionary = stats()
	s["max_hp"] = hp_max
	s["hp"] = hp
	s["trait_state"] = combat.FighterTraits.fresh()

func place(at: Vector3, p_yaw: float) -> void:
	pos = Vector3(at.x, 0.0, at.z)
	yaw = p_yaw
	_pos_was = pos
	_yaw_was = yaw
	walk = Vector3.ZERO
	for i in range(2):
		var f: Dictionary = _feet[i]
		f["at"] = _home(i)
		f["yaw"] = yaw
		f["t"] = 1.0
	_blade_was.clear()
	_push_td()

func ahead() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

static func yaw_to(way: Vector3) -> float:
	return atan2(-way.x, -way.z)

func begin(move_name: String, p_speed: float = 1.0) -> void:
	move = move_name
	t = 0.0
	speed = p_speed
	struck = false
	_quaked = false
	_warned = false
	_table = Moves.rows(move_name, _pose.duplicate(), stance(), Body.BASE)
	_blade_was.clear()
	log.append(move_name)

func stop_move() -> void:
	move = ""
	flare = 0.0

func stance() -> Dictionary: # he drags the sword behind him
	var out: Dictionary = Body.BASE.duplicate()
	out["sword"] = Vector3(0.20, -0.43, -0.88)
	return out

func spec() -> Dictionary:
	return Moves.MOVES.get(move, {})

func angry() -> bool:
	return hp < hp_max * 0.5

# --- the fight, once a physics tick -----------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if body == null or not is_instance_valid(td):
		return
	_pos_was = pos
	_yaw_was = yaw
	_pose_was = _pose
	var frozen: bool = on and player.hitstop_timer > 0.0
	if on:
		_read_blows()
	if not frozen:
		if on:
			_solid()
			_think(delta)
		_advance(delta)
		_steps(delta)
	_carry()
	_push_td()

# What hangs from his left hand: by the collar, head up.
func _carry() -> void:
	if held < 0 or not lab.pile.bodies[held]["held"]:
		return
	_show_pose()
	var hand: Vector3 = body.bone_at("Hand_L").origin
	var up: float = -1.0 if int(lab.pile.bodies[held]["kind"]) == 0 else 1.0
	var sway: float = sin(_clock * 9.0) * 0.10
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), sway)
	var down: Vector3 = turn.y
	(lab.pile.bodies[held]["rb"] as RigidBody3D).global_transform = Transform3D(Basis(turn.x * up, turn.z * -1.0, down * up).orthonormalized(), hand - down * 0.62)
	lab.pile.touch()

func _push_td() -> void:
	if td == null or not is_instance_valid(td):
		return
	td.global_position = Vector3(pos.x, 1.0, pos.z)
	td.rotation = Vector3(0.0, yaw, 0.0)
	var s: Dictionary = stats()
	s["vel"] = Vector3.ZERO # nothing throws him
	s["home_pos"] = td.global_position
	for key in ["drop_s", "lie_down", "rise_s", "slam_hold"]:
		s.erase(key)

func _read_blows() -> void:
	var s: Dictionary = stats()
	var now: float = float(s["hp"])
	if now < hp - 0.01:
		var hurt: float = hp - now
		if move == "inspect": # he was not looking
			now -= hurt
			hurt *= 2.0
			_drop()
			begin("parried")
			lab.toll(0.8, 1.4)
		hp = maxf(0.0, now if now > 1.01 else 0.0)
		var away: Vector3 = ((pos - player.global_position) * Vector3(1, 0, 1)).normalized()
		_nudge_v += away * clampf(hurt / 60.0, 0.5, 2.4) * 2.4
		body.kick("Clapper", away * clampf(hurt / 20.0, 2.0, 9.0))
		lab.on_keeper_hurt(hurt)
		if hp <= 0.0:
			on = false
			s["hp"] = 1.0
			lab.on_keeper_dead()
			return
		_write_health()
	var state: int = int(s["ai_state"])
	if state == combat.AIState.STAGGERED:
		_drop()
		if move != "parried" and move != "kneel":
			begin("kneel" if float(s["posture"]) < 1.0 else "parried")
			lab.toll(0.7, 1.25)
	elif state != combat.AIState.IDLE:
		s["ai_state"] = combat.AIState.IDLE

func _drop() -> void:
	if held >= 0:
		lab.pile.drop(held)
		held = -1
	fooled = -1

func _to_player() -> Vector3:
	return (player.global_position - pos) * Vector3(1.0, 0.0, 1.0)

func _think(delta: float) -> void:
	var to: Vector3 = _to_player()
	var far: float = to.length()
	var m: Dictionary = spec()
	if move != "":
		if t < float(m.get("lock", 0.0)):
			_face(to, delta, 6.0)
		walk = Vector3.ZERO
		if chain and t >= float(m.get("rest", 99.0)): # no pause between two blows
			chain = false
			if far < 5.5 and absf(ahead().signed_angle_to(to.normalized(), Vector3.UP)) < 1.1:
				_choose(far)
				return
		if t >= float(m["end"]):
			if move in ["parried", "kneel"]:
				stats()["ai_state"] = combat.AIState.IDLE
				stats()["posture"] = 0.0
			move = ""
			pause_s = _rng.randf_range(0.25, 0.6) * (0.6 if angry() else 1.0) * lab.rule("boss_pause")
		return
	if fooled >= 0:
		_look_for_you(delta)
		return
	pause_s -= delta
	_face(to, delta, 2.6 if far > 3.0 else 3.6)
	var want: Vector3 = Vector3.ZERO
	var pace: float = 2.6 if not angry() else 3.6
	if far > 7.5:
		pace *= 1.7
	if far > 2.9:
		want = to.normalized() * pace
	walk = walk.lerp(want, 1.0 - exp(-5.0 * delta))
	if pause_s <= 0.0 and far < 2.6 and absf(ahead().signed_angle_to(to.normalized(), Vector3.UP)) > 1.3 and last != "whirl":
		last = "whirl"
		begin("whirl", (1.12 if angry() else 1.0) * lab.rule("boss_speed"))
	elif pause_s <= 0.0 and absf(ahead().signed_angle_to(to.normalized(), Vector3.UP)) < 0.6:
		_choose(far)

func _look_for_you(delta: float) -> void:
	var to: Vector3 = (lab.pile.at(fooled) - pos) * Vector3(1, 0, 1)
	_face(to, delta, 3.0)
	walk = walk.lerp(to.normalized() * 2.0 if to.length() > 1.05 else Vector3.ZERO, 1.0 - exp(-5.0 * delta))
	if to.length() < 1.3:
		held = fooled
		fooled = -1
		pause_s = 1.0
		begin("inspect")

func _choose(far: float) -> void:
	var pick: String = ""
	var quick: float = (1.18 if angry() else 1.0) * lab.rule("boss_speed")
	var throw_at: int = lab.pile.near(pos, 3.0) if lab.allowed("he_throws") else -1
	if throw_at >= 0 and far > 5.0 and last != "hurl" and _rng.randf() < 0.75:
		pick = "hurl"
	elif far < 1.9 and last != "swat" or player.global_position.y > 2.2 and far < 2.6:
		pick = "swat" if player.global_position.y < 2.0 and (last == "whirl" or _rng.randf() < 0.6) else "whirl"
	elif far < 3.9:
		pick = ["reap", "slam", "reap", "thrust"][_rng.randi_range(0, 3)]
	elif far < 6.4:
		pick = "thrust" if _rng.randf() < 0.6 else "slam"
		if pick == "slam" and far > 4.6:
			pick = "thrust"
	else:
		pause_s = 0.15
		return
	if pick == last:
		_in_a_row += 1
		if _in_a_row >= 2: # never the same blow three times
			pick = "slam" if last != "slam" else "reap"
			_in_a_row = 0
	else:
		_in_a_row = 0
	last = pick
	if pick == "hurl":
		held = throw_at
		var way: Vector3 = (lab.pile.at(throw_at) - pos) * Vector3(1, 0, 1)
		yaw = lerp_angle(yaw, yaw_to(way if way.length() > 0.3 else _to_player()), 0.5)
	begin(pick, quick)
	chain = pick != "hurl" and not chained and _rng.randf() < (0.75 if angry() else 0.35)
	chained = chain # at most two in a row

func _face(way: Vector3, delta: float, rate: float) -> void:
	if way.length() < 0.2:
		return
	var goal: float = yaw_to(way)
	yaw = rotate_toward(yaw, goal, rate * delta)

func _advance(delta: float) -> void:
	var m: Dictionary = spec()
	if move != "":
		var before: float = t
		t += delta * speed
		if m.has("spin"):
			var w: Array = m["spin"]
			yaw += _part(w, before) * float(w[2])
		if m.has("go"):
			var g: Array = m["go"]
			var room: float = maxf(0.0, _to_player().length() - 1.5) if on else 99.0
			pos += ahead() * minf(_part(g, before) * float(g[2]), room)
		_pose = Moves.at(_table, Body.BASE, t)
		var warn: float = float(m.get("warn", -1.0))
		if warn >= 0.0 and t >= warn and not _warned:
			_warned = true
			flare = 1.0
			lab.sfx("unblockable_warn" if str(m["kind"]) == "heavy" else "slash")
		if on:
			_strike(m, before)
	else:
		pos += walk * delta
		var goal: Dictionary = stance()
		var swing: float = sin(_clock * 1.5)
		goal["hips"] = Vector3(0.0, -0.10 - 0.05 * minf(1.0, walk.length() / 3.0) + 0.012 * swing, 0.0)
		goal["chest"] = Vector3(12.0 + 1.4 * swing, 2.0 * sin(_clock * 0.7), 3.0 * sin(_clock * 0.5))
		goal["head"] = Vector3(8.0, 6.0 * sin(_clock * 0.9), 0.0)
		_pose = Moves.between(_pose, goal, Body.BASE, 1.0 - exp(-7.0 * delta))
	_clock += delta
	flare = maxf(0.0, flare - delta * 1.6)
	pos = player.keep_inside_arena(pos + Vector3.UP, 1.6) * Vector3(1, 0, 1)
	_nudge_v += (-_nudge * 90.0 - _nudge_v * 11.0) * delta
	_nudge += _nudge_v * delta

func _part(span: Array, before: float) -> float: # which share of [from, to] this tick covers
	var wide: float = float(span[1]) - float(span[0])
	return clampf((t - float(span[0])) / wide, 0.0, 1.0) - clampf((before - float(span[0])) / wide, 0.0, 1.0)

# Nobody stands inside him.
func _solid() -> void:
	var off: Vector3 = _to_player()
	if off.length() < BULK_M and player.global_position.y < 3.6 and player.state != player.MoveState.DASH:
		var way: Vector3 = off.normalized() if off.length() > 0.05 else ahead()
		player.global_position += way * minf(BULK_M - off.length(), 0.12)

# While the blade is dangerous it is the blade itself that hits: where it was a tick ago and where it is now, not a circle round him.
func _strike(m: Dictionary, before: float) -> void:
	if m.has("grab") and before < float(m["grab"]) and t >= float(m["grab"]) and held >= 0:
		lab.pile.take(held)
	if move == "inspect" and before < float(m["release"]) and t >= float(m["release"]) and held >= 0: # not this one
		lab.pile.throw(held, body.bone_at("Hand_L").origin, pos + ahead().rotated(Vector3.UP, 1.4) * 5.0 + Vector3.UP * 0.3, 11.0)
		lab.pile.bodies[held]["flying"] = 0.0
		held = -1
	if m.has("release") and move == "hurl" and before < float(m["release"]) and t >= float(m["release"]) and held >= 0:
		lab.pile.throw(held, body.bone_at("Hand_L").origin, player.global_position + player.velocity * 0.22, 15.0)
		held = -1
		lab.sfx("slash_heavy")
	if m.has("quake") and not _quaked and t >= float(m["quake"]):
		_quaked = true
		_show_pose()
		lab.quake(body.blade_at(0.86), ahead(), 1.0)
		_heavy_wave(body.blade_at(0.86) * Vector3(1, 0, 1))
	if not m.has("hit"):
		return
	var h: Array = m["hit"]
	if t < float(h[0]) or before > float(h[1]):
		_blade_was.clear()
		return
	_show_pose()
	var now: Array[Vector3] = [body.blade_at(0.02), body.blade_at(1.0)]
	if bool(m.get("hand", false)):
		var fist: Vector3 = body.bone_at("Hand_L").origin
		now = [fist, body.bone_at("Elbow_L").origin]
	if _blade_was.is_empty():
		_blade_was = now
		if not bool(m.get("hand", false)):
			lab.sfx("slash_heavy")
	for k in range(1, 7):
		var a: Vector3 = _blade_was[0].lerp(now[0], float(k) / 6.0)
		var b: Vector3 = _blade_was[1].lerp(now[1], float(k) / 6.0)
		lab.pile.swept(a, b, (now[1] - _blade_was[1]) * 60.0)
		if not struck and _touches(a, b):
			struck = true
			var was: String = move
			_land(m)
			if move != was: # parried, or that was your death
				return
	_blade_was = now

func _touches(a: Vector3, b: Vector3) -> bool:
	var feet: Vector3 = player.global_position - Vector3.UP * 0.85
	var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(a, b, feet, feet + Vector3.UP * 1.6)
	return near[0].distance_to(near[1]) < 0.44

# The ring of a slam: close by it throws you even where the blade did not touch.
func _heavy_wave(at: Vector3) -> void:
	var off: Vector3 = (player.global_position - at) * Vector3(1, 0, 1)
	lab.pile.blast(at, 3.2, 5.5)
	if not struck and off.length() < 1.7 and player.global_position.y < 1.5:
		struck = true
		_land(spec())

func _land(m: Dictionary) -> void:
	var heavy: bool = str(m["kind"]) == "heavy"
	if lab.pile.shield >= 0 and lab.pile.stops(pos):
		lab.pile.break_shield(ahead() * 9.0 + Vector3.UP * 4.0)
		player.hit_feel("heavy", ahead())
		lab.sfx("guard")
		return
	var s: Dictionary = stats()
	if combat.parry_window_timer > 0.0 and player.state != player.MoveState.HITSTUN and not heavy:
		combat._perform_deflect_parry(td, s, false)
		begin("parried")
		log.append("you parried")
		lab.toll(0.8, 1.5)
		return
	if player.dash_evades():
		log.append("you dodged")
		struck = true
		return
	var guard: bool = combat.sonic_sway_holding or player.state == player.MoveState.GUARD
	var damage: float = float(m["damage"]) * lab.rule("boss_damage")
	if guard and not heavy:
		combat._trigger_sonic_sway(true)
		player.guard_struck(player.global_position - pos)
		damage *= 0.25
		log.append("you blocked")
		if player.hp - damage > 0.0:
			player.take_damage(damage, "light_hit")
		else:
			lab.on_you_die()
		return
	log.append("hit you: " + move)
	if player.hp - damage <= 0.0:
		lab.on_you_die()
		return
	var away: Vector3 = (player.global_position - pos) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.1 else ahead()
	player.take_damage(damage, "heavy_hit" if damage > 200.0 else "light_hit")
	player.apply_hitstun(0.42, away * float(m.get("push", 12.0)) + Vector3.UP * 3.5)
	player.hit_feel("heavy", away)
	lab.sfx("punch_heavy")
	if damage > 200.0:
		lab.strike(player.global_position + Vector3.UP * 0.3, 1.0)

# --- the picture ------------------------------------------------------------------------------------------------------------------------

func _home(i: int) -> Vector3: # where a sole wants to stand
	var local: Vector3 = Body.dir(_pose.get("fr" if i == 0 else "fl", Body.BASE["fr" if i == 0 else "fl"]))
	return pos + Basis(Vector3.UP, yaw) * (local * Vector3(1, 0, 1)) + walk * 0.24

# Planted feet: a sole stays where it stands until he has left it behind, then it steps; never both, unless he leaps.
func _steps(delta: float) -> void:
	var worst: int = -1
	var most: float = 0.0
	for i in range(2):
		var f: Dictionary = _feet[i]
		if float(f["t"]) < 1.0:
			f["t"] = minf(1.0, float(f["t"]) + delta / float(f["s"]))
			f["to"] = _home(i) if float(f["t"]) < 0.75 else f["to"]
			var x: float = float(f["t"])
			var e: float = x * x * (3.0 - 2.0 * x)
			f["at"] = (f["from"] as Vector3).lerp(f["to"], e) + Vector3.UP * sin(x * PI) * minf(0.24, 0.06 + 0.16 * (f["from"] as Vector3).distance_to(f["to"]))
			f["yaw"] = lerp_angle(f["from_yaw"], yaw, e)
			if x >= 1.0:
				lab.footfall(f["at"], minf(1.0, (f["from"] as Vector3).distance_to(f["to"])))
			continue
		var off: float = (f["at"] as Vector3).distance_to(_home(i)) + absf(angle_difference(f["yaw"], yaw)) * 0.4
		if off > most:
			most = off
			worst = i
	var stepping: bool = float(_feet[0]["t"]) < 1.0 or float(_feet[1]["t"]) < 1.0
	var limit: float = 0.30 if move == "" and walk.length() > 0.5 else 0.16
	if worst >= 0 and most > limit and (not stepping or most > 1.15):
		var f: Dictionary = _feet[worst]
		f["from"] = f["at"]
		f["from_yaw"] = f["yaw"]
		f["to"] = _home(worst)
		f["t"] = 0.0
		f["s"] = clampf(0.62 / maxf(walk.length(), 0.8), 0.24, STEP_S) if move == "" else clampf(0.30 - most * 0.10, 0.10, 0.26)

func _show_pose() -> void: # the pose of this very tick, for what the blade touches
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	body.pose = _pose
	_give_feet()
	body.tick(0.0)

func _give_feet() -> void:
	for i in range(2):
		body.feet_world[i] = Transform3D(Basis(Vector3.UP, float(_feet[i]["yaw"])), _feet[i]["at"])

func _process(delta: float) -> void:
	if body == null or not is_instance_valid(body):
		return
	var x: float = Engine.get_physics_interpolation_fraction()
	var turn := Basis(Vector3.UP, lerp_angle(_yaw_was, yaw, x))
	if _nudge.length() > 0.002:
		turn = Basis(Vector3.UP.cross(_nudge).normalized(), minf(_nudge.length() * 0.5, 0.16)) * turn
	body.global_transform = Transform3D(turn, _pos_was.lerp(pos, x))
	body.pose = Moves.between(_pose_was, _pose, Body.BASE, x) if x < 0.999 else _pose
	_give_feet()
	body.tick(delta)
	var hot: float = 0.75 + 0.12 * sin(_clock * 3.1) + flare * 1.9 + (0.5 if angry() else 0.0)
	body.lit(Body.Slot.GLOW, Color(1.0, 0.50, 0.20) * hot if not lab.quiet_glow else Color(0.02, 0.01, 0.01))
