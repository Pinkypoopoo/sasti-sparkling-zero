extends Node

# The dragon as somebody one fights (Claude's proposal, 12-29). Out in the deep lies a round of stone with a crane at its north side; what hangs from the crane's
# chains lies under water, and the dragon keeps everybody away from it. Whoever steps on the round calls it. Its body lies in rings round the stone, its neck stands
# out of the water, and it bites, sweeps, throws water, dives and leaps right over the round. In the end it is not killed: the ring round its neck breaks, and it was the ring
# that kept it here. Then the bell comes up.
#
# The game's own rival stands unseen inside the dragon's head as the thing that is hit, so every blow, spell, parry, lock-on and the health bar are the real ones (the same
# way as loop_lab/keeper.gd). His own picture and his numbers come back when the dragon has gone.
const Map := preload("res://world_lab/map.gd")
const NAME: String = "VAURETH, THE CHAINED DEEP"
const RING: float = 53.0            # m from the middle of the round to where its neck comes out of the water
const HEALTH: float = 9000.0
const NEAR_LENS: float = 1.7        # m, nearer than this the lens looks for another side
const LAND: float = 0.42            # the stone lies so high
const FROM: Array[float] = [0.35, 2.35, 3.05, -0.35, 1.05] # where it may come up, rad; never behind the crane
var guest: Node = null
var world: Node3D = null
var dragon: Node3D = null
var player: Node3D = null
var combat: Node = null
var td: Node3D = null
var on: bool = false                # the fight
var moves: bool = false             # it is led from here (a little longer than the fight: it has to go down)
var beaten: bool = false
var state: String = "sleep"
var s: float = 0.0                  # s in this state
var hp: float = HEALTH
var gaze: float = 0.0
var head_way := Vector3.FORWARD
var tuck: float = 0.0               # it holds its chin to its neck and looks at you from under its brow
var log_of: Array[String] = []      # what it did, for the checks
var damage: float = 1.0             # everything it does times this (play.gd dragon_damage)
var _at := Vector3(0, -40, 0)       # where the head begins, and which way it looks; now and a tick ago
var _at_was := Vector3(0, -40, 0)
var _look := Vector3.UP
var _look_was := Vector3.UP
var _vel := Vector3.ZERO
var _theta: float = 0.35
var _theta_was: float = 0.35
var _side: float = 1.0              # which way round its body lies
var _arch: float = 0.0              # how far its rings come out of the water
var _arch_goal: float = 0.0
var _pause: float = 1.0
var _last: String = ""
var _spot := Vector3.ZERO
var _done: bool = false
var _again: int = 0
var _hurt_s: float = 0.0            # you were just hit: not again at once
var _line := Curve3D.new()
var _run: float = -1.0              # m along the leap, < 0 = no leap
var _run_was: float = -1.0
var _wave := Vector3.ZERO           # from where the ring of water goes over the round
var _wave_r: float = -1.0
var _wave_s: float = 0.0
var _jet: MeshInstance3D
var _jet_mat: ShaderMaterial
var _jet_hit: float = 0.0
var _jet_wall: float = 0.0
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _was: Dictionary = {}           # the rival's own numbers
var _was_ai: int = 0
var _rng := RandomNumberGenerator.new()
var _bell: Node3D
var _bell_links: Array[MultiMesh] = []
var _bell_up: float = 0.0           # 0 in the deep .. 1 under the crane
var _bell_rung: int = 0
var _near: PackedInt32Array = []     # pieces of its body near the lens
var _view: float = -1.0              # the view the player had chosen, < 0 = not changed
var _low: float = 0.0               # s in which its head lies on the stone and can be struck

func _init(p_guest: Node) -> void:
	guest = p_guest

func _ready() -> void:
	world = guest.world
	player = guest.player
	combat = guest.combat
	dragon = world.flock.dragon
	dragon.lead = self
	_rng.seed = 5
	process_physics_priority = 90
	_jet_mat = world.mat("jet")
	_jet = _own(_tube(18, 14), _jet_mat)
	_mark_mat = world.mat("mark")
	_mark_mat.render_priority = 3
	var flat := PlaneMesh.new()
	flat.size = Vector2(2, 2)
	_mark = _own(flat, _mark_mat)
	_hang_bell()
	world.repaint()

func _own(mesh: Mesh, m: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 90))
	mi.visible = false
	world.add_child(mi)
	return mi

func _tube(n: int, rows: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(rows):
		for i in range(n):
			for e in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_uv(Vector2(float(i + int(e[0])) / float(n), float(j + int(e[1])) / float(rows)))
				st.add_vertex(Vector3(0, 0, float(j + int(e[1])) / float(rows)))
	st.index()
	return st.commit()

static func mid() -> Vector3:
	return Vector3(Map.ROUND.x, 0.0, Map.ROUND.y)

func _out(a: float) -> Vector3:
	return Vector3(cos(a), 0.0, sin(a))

# --- when it comes and when it goes -------------------------------------------------------------------------------------------------------------------------

func calls() -> bool: # somebody is near and it is still bound: it goes on no walks
	return guest.fierce and not beaten and player.global_position.distance_to(mid()) < 85.0

func begin() -> void:
	td = combat.primary_rival()
	if td == null or not combat.target_stats.has(td) or player.pvp_rules:
		return
	guest.alone = true
	_was_ai = combat.ai_mode
	_view = float(player.data_store.tuning_get("cam_view_lock", 0.0)) # this fight is seen from outside: with 27 m of head against his face there is nothing to see
	player.data_store.borrow({"cam_view_lock": 1.0})
	_dress()
	hp = HEALTH
	_write()
	for i in range(Map.STARTS.size()): # who falls begins here again
		if Map.STARTS[i][0] == "round":
			guest.place = i
	on = true
	moves = true
	_theta = FROM[0]
	_theta_was = _theta
	_side = 1.0
	_arch = 0.0
	_arch_goal = 0.0
	_run = -1.0
	_at = mid() + _out(_theta) * 40.0 + Vector3.DOWN * 34.0
	_at_was = _at
	_look = Vector3.UP
	_look_was = _look
	_vel = Vector3.ZERO
	dragon.anger = 0.0
	dragon.bound = true
	dragon._chain.clear()
	dragon._under = true
	_go("rise")

# The rival gets the dragon's numbers; his own are kept for afterwards.
func _dress() -> void:
	var st: Dictionary = combat.target_stats[td]
	_was = {}
	for k in ["hp", "max_hp", "boss_name", "max_posture", "stats", "posture"]:
		_was[k] = st.get(k)
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var numbers: Dictionary = combat.FighterStats.of(8).duplicate(true)
	numbers["trait"] = "last_ember" # the game itself never kills it: its last blow leaves it at 1, and what follows is told here
	st["stats"] = numbers
	st["boss_name"] = NAME
	st["max_posture"] = 520.0
	st["max_hp"] = HEALTH

func _write() -> void:
	var st: Dictionary = combat.target_stats[td]
	st["hp"] = hp
	st["trait_state"] = combat.FighterTraits.fresh()

func _give_back() -> void: # the rival is himself again
	if td == null or not is_instance_valid(td) or not combat.target_stats.has(td):
		return
	var st: Dictionary = combat.target_stats[td]
	for k in _was:
		st[k] = _was[k]
	st["hp"] = st["max_hp"]
	st["posture"] = 0.0
	st["ai_state"] = combat.AIState.IDLE
	st["vel"] = Vector3.ZERO
	combat.ai_mode = _was_ai

func _go(what: String) -> void:
	state = what
	s = 0.0
	_done = false
	log_of.append(what)
	if log_of.size() > 60:
		log_of.pop_front()

func _finish(won: bool) -> void:
	on = false
	_jet.visible = false
	_mark.visible = false
	_wave_r = -1.0
	_give_back()
	if _view >= 0.0 and player.view_lock() == 1: # unless he has chosen anew meanwhile
		player.data_store.borrow({"cam_view_lock": _view})
	_view = -1.0
	if won:
		beaten = true
		_go("yield")
		dragon.act("yield")
		player.is_locked_on = false
		player.lock_target = null
	else:
		guest.alone = false
		_go("leave")

func _angry() -> bool:
	return hp < HEALTH * 0.5

# --- the fight, once a physics tick -------------------------------------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if guest.world != world: # he is in another world
		return
	if world == null or player == null:
		return
	_tend_bell(dt)
	if not moves:
		var off: Vector3 = player.global_position - mid()
		if guest.fierce and not beaten and str(combat.result_state).is_empty() and not player.is_defeated and Vector2(off.x, off.z).length() < Map.ROUND_R - 3.0 and off.y < 9.0:
			if dragon.t < 0.0:
				begin()
			else:
				dragon.t = maxf(dragon.t, dragon.lasts - 8.0) # it is out on a walk of its own: it breaks that off
		if beaten and guest.alone and Vector2(off.x, off.z).length() > 74.0:
			guest.alone = false # the rival may come after you again
		return
	_at_was = _at
	_look_was = _look
	_theta_was = _theta
	_run_was = _run
	tuck = lerpf(tuck, 0.36 if state in ["watch", "come", "rage"] or (state == "rise" and s > 3.0) else 0.0, 1.0 - exp(-(4.0 if state in ["watch", "come", "rise", "rage"] else 9.0) * dt))
	if on and (not str(combat.result_state).is_empty() or player.global_position.distance_to(mid()) > 110.0):
		_finish(false)
	var still: bool = on and player.hitstop_timer > 0.0
	if on:
		_read_blows()
	if not still:
		s += dt
		_hurt_s -= dt
		_low = maxf(0.0, _low - dt)
		_arch = lerpf(_arch, _arch_goal, 1.0 - exp(-1.4 * dt))
		call("_do_" + state, dt)
		_tick_wave(dt)
		_solid()
	if on:
		_push_td()

# Its head is drawn to a place and a direction; hard = how quickly.
func _seek(goal: Vector3, way: Vector3, hard: float, dt: float) -> void:
	_vel += ((goal - _at) * hard * hard - _vel * 2.0 * hard) * dt
	_at += _vel * dt
	_turn_to(way, hard * 1.3, dt)

func _turn_to(way: Vector3, hard: float, dt: float) -> void:
	var w: Vector3 = way.normalized()
	if _look.dot(w) < -0.98:
		w = (w + Vector3.UP * 0.3).normalized()
	_look = _look.slerp(w, 1.0 - exp(-hard * dt)).normalized()

func _chest() -> Vector3:
	return player.global_position + Vector3.UP * 0.4

func _do_rise(dt: float) -> void:
	gaze = 0.0
	if s < 1.6: # under water, and the water heaves
		_seek(mid() + _out(_theta) * 47.0 + Vector3.DOWN * 25.0, Vector3.UP, 2.0, dt)
		return
	_arch_goal = 1.0
	var up: float = smoothstep(1.6, 4.0, s)
	_seek(mid() + _out(_theta) * lerpf(46.0, 43.0, up) + Vector3.UP * 17.0, Vector3.UP.lerp((_chest() - _at).normalized(), smoothstep(2.4, 4.2, s)), 1.7, dt)
	if s > 4.4 and not _done:
		_done = true
		dragon.act("roar")
		dragon._said = 1
		_tell(NAME, 3.6)
		player.is_locked_on = true
		player.lock_target = td
	if s > 8.4:
		_pause = 0.4
		_go("watch")

func _do_come(dt: float) -> void: # up again somewhere else
	_arch_goal = 1.0
	_seek(mid() + _out(_theta) * 43.0 + Vector3.UP * 13.0, Vector3.UP.lerp((_chest() - _at).normalized(), smoothstep(0.5, 1.3, s)), 2.5, dt)
	if s > 2.2:
		_pause = 0.35
		_go("watch")

func _do_watch(dt: float) -> void:
	gaze = 0.0
	var sway: float = sin(world.clock * 0.7) * 0.13
	_seek(mid() + _out(_theta + sway) * 42.0 + Vector3.UP * (12.5 + 1.6 * sin(world.clock * 0.9)), _chest() + player.velocity * 0.15 - _at, 2.2, dt)
	_pause -= dt * (1.5 if _angry() else 1.0)
	if _pause <= 0.0 and not player.is_defeated:
		_choose()

func _choose() -> void:
	var off: Vector3 = player.global_position - mid()
	var bag: Array[String] = ["bite", "bite", "sweep", "jet", "dive"]
	if _angry():
		bag = ["bite", "bite", "sweep", "jet", "leap", "leap"]
	if absf(angle_difference(atan2(off.z, off.x), _theta)) > 2.2 and off.length() > 9.0: # you keep behind the middle: it comes round or spits
		bag = ["jet", "dive", "leap" if _angry() else "dive"]
	var pick: String = _last
	while pick == _last:
		pick = bag[_rng.randi() % bag.size()]
	_last = pick
	_again = 1 if pick == "bite" and _angry() else 0
	if pick == "bite":
		dragon.act("bite")
	elif pick == "jet":
		dragon.act("spit")
	elif pick == "leap":
		_wave_s = 1.0 # after this dive it leaps
		pick = "dive"
	_go(pick)

func _do_bite(dt: float) -> void:
	var fast: float = 1.0 if not _angry() else 1.12
	var u: float = s * fast
	if u < 0.80:
		if u < 0.62:
			_spot = _chest() + player.velocity * Vector3(1, 0, 1) * 0.12
			var off: Vector3 = (_spot - mid()) * Vector3(1, 0, 1)
			_spot = mid() + off.limit_length(33.0) + Vector3.UP * LAND
		_show_mark(_spot, 4.2, u / 1.06)
		_seek(mid() + _out(_theta) * 44.0 + Vector3.UP * 18.0, _spot - _at, 4.6, dt)
		return
	var from: Vector3 = mid() + _out(_theta) * 40.0
	var flat: Vector3 = ((_spot - from) * Vector3(1, 0, 1)).normalized()
	var lie: Vector3 = _spot - flat * 21.5 + Vector3.UP * 5.6
	if u < 1.06: # there it goes
		var k: float = (u - 0.80) / 0.26
		_vel = Vector3.ZERO
		_at = _at.lerp(lie, k * k * 0.75 + 0.05)
		_turn_to(flat + Vector3.DOWN * 0.24, 26.0, dt)
		_show_mark(_spot, 4.2, u / 1.06)
		return
	if not _done:
		_done = true
		_at = lie
		_mark.visible = false
		world.hit(_spot, flat + Vector3.DOWN, 0.95)
		_shake(_spot)
		_low = 2.4
		var gap: Vector3 = player.global_position - _spot
		if Vector2(gap.x, gap.z).length() < 3.9 and gap.y < 7.0:
			if _strike(240.0, flat, true):
				_go("stuck")
				return
	_seek(lie + Vector3.UP * 0.25 * sin(s * 5.0), flat + Vector3.DOWN * 0.12, 7.0, dt)
	if u > (1.75 if _again > 0 else 3.1):
		if _again > 0:
			_again -= 1
			dragon.act("bite")
			_go("bite")
		else:
			_calm(0.9)

func _do_sweep(dt: float) -> void: # its head goes flat over the stone from one side to the other
	var inward: Vector3 = -_out(_theta)
	var turn: float = -1.15 + 2.30 * smoothstep(0.95, 1.75, s)
	var way: Vector3 = inward.rotated(Vector3.UP, turn * _side) + Vector3.DOWN * 0.10
	if s < 0.95:
		_seek(mid() + _out(_theta) * 31.0 + Vector3.UP * lerpf(11.0, 6.3, smoothstep(0.0, 0.8, s)), way, 5.0, dt)
		if s > 0.1 and not _done:
			dragon.act("hiss")
			_done = true
		return
	_seek(mid() + _out(_theta) * 31.0 + Vector3.UP * 6.0, way, 14.0, dt)
	if s < 1.85:
		var tip: Vector3 = _at + _look * 27.0
		var p: Vector3 = player.global_position
		var near: Vector3 = Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0, p.z), Vector3(_at.x, 0, _at.z), Vector3(tip.x, 0, tip.z))
		if near.distance_to(Vector3(p.x, 0, p.z)) < 3.4 and p.y < 9.5:
			if _strike(185.0, inward.rotated(Vector3.UP, (turn + 1.4) * _side), true):
				_go("stuck")
				return
		if fmod(s, 0.12) < dt:
			world.chip(tip * Vector3(1, 0, 1) + Vector3.UP * (LAND + 0.1), Vector3.UP, 0.6, _look * 6.0)
	else:
		_low = maxf(_low, 0.2)
	if s > 3.0:
		_calm(0.8)

func _mouth() -> Vector3:
	return _at + _look * 21.0 + Vector3.DOWN * 2.2

func _do_jet(dt: float) -> void:
	var across: Vector3 = _look.cross(Vector3.UP).normalized()
	if s < 1.15:
		_spot = _chest() + across * 9.0 * _side
		_spot.y = LAND
		_seek(mid() + _out(_theta) * 44.0 + Vector3.UP * 15.0, _spot - _at, 3.6, dt)
		return
	if s > 3.2:
		_jet.visible = false
		_seek(mid() + _out(_theta) * 42.0 + Vector3.UP * 12.5, _chest() - _at, 2.6, dt)
		if s > 3.9:
			_calm(0.7)
		return
	var goal: Vector3 = Vector3(player.global_position.x, LAND, player.global_position.z)
	_spot += (goal - _spot).limit_length((11.0 if _angry() else 8.6) * dt)
	_seek(mid() + _out(_theta) * 43.0 + Vector3.UP * 13.0, _spot - _at + Vector3.UP * 2.0, 5.0, dt)
	var from: Vector3 = _mouth()
	var to: Vector3 = _spot
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var met: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if not met.is_empty() and (met["collider"] as Node).is_in_group("arena_boundary"): # a pillar stops it, for a while
		to = met["position"]
		_jet_wall += dt
		if _jet_wall > 0.85:
			_jet_wall = 0.0
			world.hit(to, _look, 1.1)
	_show_jet(from, to, smoothstep(1.15, 1.35, s) * (1.0 - smoothstep(3.05, 3.2, s)))
	_jet_hit -= dt
	if _jet_hit <= 0.0:
		_jet_hit = 0.10
		world.spray.burst(to, 0.9, _look * 8.0)
		world.dash(to, to + _look * Vector3(1, 0, 1) * 1.5, 0.5)
		if to.y < 1.4:
			world.field.hurt(to, 1.3, 0.5, 0.2)
	var chest: Vector3 = _chest()
	if chest.distance_to(Geometry3D.get_closest_point_to_segment(chest, from, to)) < 1.7:
		_strike(100.0, (_look * Vector3(1, 0, 1)).normalized(), false)

func _do_dive(dt: float) -> void:
	_arch_goal = 0.0
	if s < 1.5:
		_seek(mid() + _out(_theta) * 50.0 + Vector3.DOWN * 34.0 * smoothstep(0.15, 1.0, s) + Vector3.UP * 14.0 * (1.0 - smoothstep(0.0, 0.6, s)), _out(_theta) * 0.6 + Vector3.DOWN * smoothstep(0.0, 0.7, s) * 1.6 + Vector3.UP * 0.2, 3.4, dt)
		return
	if not _done:
		_done = true
		var next: float = _theta
		for i in range(8):
			next = FROM[_rng.randi() % FROM.size()]
			if absf(angle_difference(next, _theta)) > 0.9:
				break
		_spot = Vector3(next, 0, 0)
	var left: float = angle_difference(_theta, _spot.x)
	_theta += clampf(left, -1.5 * dt, 1.5 * dt)
	_theta_was = _theta
	_at = mid() + _out(_theta) * 48.0 + Vector3.DOWN * 25.0
	_at_was = _at
	_look = Vector3.UP
	_look_was = _look
	_vel = Vector3.ZERO
	if world.waves.size() > 1: # one sees where it swims
		var p: Vector3 = mid() + _out(_theta) * 40.0
		world.waves[1].drop(Vector2(p.x, p.z), Vector2(p.x, p.z), 5.5, -26.0, 1.6)
	if absf(left) < 0.05 and s > 2.1:
		_side = 1.0 if _rng.randf() < 0.5 else -1.0
		if _wave_s > 0.0:
			_wave_s = 0.0
			_leap()
		else:
			_go("come")

# Out of the water on one side, over the round, into the water on the other; then the wave it made comes over the stone.
func _leap() -> void:
	_line.clear_points()
	var a: float = _theta
	var aside: Vector3 = _out(a + PI * 0.5) * _rng.randf_range(-6.0, 6.0)
	var way: Array = [mid() + _out(a) * 47.0 + Vector3.DOWN * 34.0, mid() + _out(a) * 42.0 + Vector3.UP * 2.0, mid() + _out(a) * 24.0 + aside + Vector3.UP * 24.0, mid() + aside + Vector3.UP * 31.0, mid() - _out(a) * 25.0 + aside + Vector3.UP * 21.0, mid() - _out(a) * 42.0 + Vector3.DOWN * 3.0, mid() - _out(a) * 56.0 + Vector3.DOWN * 42.0]
	for i in range(way.size()):
		var go: Vector3 = ((way[mini(i + 1, way.size() - 1)] as Vector3) - (way[maxi(i - 1, 0)] as Vector3)) * 0.5
		_line.add_point(way[i], -go / 3.0, go / 3.0)
	_line.bake_interval = 2.0
	_run = 8.0
	_run_was = _run
	_go("leap")

func _do_leap(dt: float) -> void:
	_run += (46.0 if s < 2.2 else 62.0) * dt
	gaze = 0.0
	if s > 0.45 and not _done:
		_done = true
		dragon.act("roar")
		dragon.doing_t = 0.9
		dragon._said = 1
	var ends: float = _line.get_baked_length()
	if _run > ends - 34.0 and _wave_r < 0.0 and _again == 0:
		_again = 1
		_wave = mid() - _out(_theta) * 40.0
		_wave_r = 14.0
		_shake(_wave)
	if _run > ends + dragon.Mesh_of.LONG + 6.0:
		_again = 0
		_run = -1.0
		_theta = wrapf(_theta + PI, -PI, PI)
		if absf(angle_difference(_theta, -PI * 0.5)) < 0.7: # not behind the crane
			_theta = -0.35 if _theta > -PI * 0.5 else -2.8
		_theta_was = _theta
		_at = mid() + _out(_theta) * 48.0 + Vector3.DOWN * 25.0
		_at_was = _at
		_look = Vector3.UP
		_look_was = _look
		_vel = Vector3.ZERO
		_go("come")

func _tick_wave(dt: float) -> void:
	if _wave_r < 0.0:
		return
	var before: float = _wave_r
	_wave_r += 19.0 * dt
	if int(before / 2.2) != int(_wave_r / 2.2): # its front, drawn as spray wherever it goes over stone
		var toward: float = atan2(mid().z - _wave.z, mid().x - _wave.x)
		for i in range(9):
			var a: float = toward + (float(i) - 4.0) * 0.12
			var p: Vector3 = _wave + _out(a) * _wave_r
			if p.distance_to(mid()) < Map.ROUND_R + 2.0:
				world.spray.crown(p + Vector3.UP * LAND, 1.9, 2.6 + 0.8 * _rng.randf(), 0.75, 0.3)
		var front: Vector3 = _wave + _out(toward) * _wave_r
		world.dash(front - _out(toward) * 2.0, front, 0.8)
	if world.waves.size() > 1 and before < 20.0:
		var p := Vector2(_wave.x, _wave.z)
		world.waves[1].drop(p, p, 9.0, 60.0, 4.0)
	var off: Vector3 = (player.global_position - _wave) * Vector3(1, 0, 1)
	if on and absf(off.length() - _wave_r) < 1.3 and player.global_position.y < LAND + 2.2: # one jumps over it
		_strike(150.0, off.normalized(), false)
	if _wave_r > 72.0:
		_wave_r = -1.0

func _do_stuck(dt: float) -> void: # parried or worn down: its head lies there
	if s <= dt * 1.5:
		dragon.act("hurt")
		_jet.visible = false
		_mark.visible = false
		_low = 4.6
		_shake(_at + _look * 15.0)
	var way: Vector3 = (_look * Vector3(1, 0, 1)).normalized()
	var over: Vector3 = _at
	over.y = LAND + 5.0
	var off: Vector3 = (over - mid()) * Vector3(1, 0, 1)
	over = mid() + off.normalized() * clampf(off.length(), 15.0, 31.0) + Vector3.UP * (over.y + 0.25 * sin(s * 2.0))
	_seek(over, way + Vector3.DOWN * 0.10, 6.0, dt)
	if s > 4.6:
		var st: Dictionary = combat.target_stats[td]
		st["ai_state"] = combat.AIState.IDLE
		st["posture"] = 0.0
		_calm(0.5)

func _do_rage(dt: float) -> void: # at half its health
	_seek(mid() + _out(_theta) * 42.0 + Vector3.UP * 15.0, _chest() - _at, 2.4, dt)
	if s > 0.5 and not _done:
		_done = true
		dragon.anger = 1.0
		dragon.act("roar")
		dragon._said = 1
	if s > 1.6 and _wave_r < 0.0 and _again == 0:
		_again = 1
		_wave = mid() + _out(_theta) * 40.0
		_wave_r = 14.0
		_shake(_at)
	if s > 4.4:
		_again = 0
		_calm(0.1)

func _calm(pause: float) -> void:
	_pause = pause
	_mark.visible = false
	_jet.visible = false
	_go("watch")

func _do_leave(dt: float) -> void: # nobody left to fight: it goes under
	gaze = 0.0
	_arch_goal = 0.0
	if _run >= 0.0:
		_run += 60.0 * dt
		if _run > _line.get_baked_length() + dragon.Mesh_of.LONG:
			_run = -1.0
			moves = false
			_go("sleep")
		return
	_seek(mid() + _out(_theta) * 47.0 + Vector3.DOWN * 45.0 * smoothstep(0.3, 1.8, s) + Vector3.UP * 12.0 * (1.0 - smoothstep(0.0, 1.0, s)), _out(_theta) * 0.7 + Vector3.DOWN * smoothstep(0.2, 1.3, s) * 1.5, 2.2, dt)
	if s > 6.0:
		moves = false
		dragon.t = -_rng.randf_range(40.0, 80.0)
		_go("sleep")

func _do_sleep(_dt: float) -> void:
	moves = false

func _do_yield(dt: float) -> void: # beaten: it lays its head on the stone before you, and the ring breaks
	gaze = 0.0
	_arch_goal = 0.7
	var you: Vector3 = (player.global_position - mid()) * Vector3(1, 0, 1)
	var from: Vector3 = _out(_theta) * 60.0 - you
	var lie: Vector3 = mid() + you + from.normalized() * clampf(from.length() - 14.0, 37.0, 46.0) + Vector3.UP * (LAND + 5.2) # its snout stays nine metres before you, wherever you stand
	var to: Vector3 = (you + mid() - lie) * Vector3(1, 0, 1)
	_seek(lie + Vector3.UP * 9.0 * (1.0 - smoothstep(0.6, 3.0, s)), to.normalized() + Vector3.DOWN * 0.06, 2.2, dt)
	if s > 1.0 and not _done:
		_done = true
		_tell("THE CHAIN WAS THE KEEPER", 4.0)
	if s > 5.0 and dragon.bound: # the ring breaks
		dragon.bound = false
		var neck: Vector3 = dragon._way[4]
		world.sound.one("stone", neck, 4.0, 40.0, 0.7)
		world.sound.one("bell", neck, 0.0, 50.0, 1.5)
		for i in range(26):
			world.chip(neck + Vector3(_rng.randf_range(-5, 5), _rng.randf_range(-4, 4), _rng.randf_range(-5, 5)), Vector3.UP, 1.0, Vector3(_rng.randf_range(-6, 6), 4, _rng.randf_range(-6, 6)))
		world.spray.burst(Vector3(neck.x, 0, neck.z), 2.6)
	if s > 9.5:
		_go("leave")

# --- blows ------------------------------------------------------------------------------------------------------------------------------------------------

func _read_blows() -> void:
	if td == null or not is_instance_valid(td) or not combat.target_stats.has(td):
		_finish(false)
		return
	var st: Dictionary = combat.target_stats[td]
	if str(st.get("boss_name", "")) != NAME or absf(float(st["max_hp"]) - HEALTH) > 1.0: # the game has seated its rival anew under it: that is no blow
		_dress()
		_write()
	var now: float = float(st["hp"])
	if now < hp - 0.01:
		var hurt: float = hp - now
		var calm: bool = not _angry()
		hp = now if now > 1.01 else 0.0
		if hp <= 0.0:
			hp = 1.0
			_write()
			_finish(true)
			return
		_write()
		if hurt > 60.0 and dragon.doing == "":
			dragon.act("hurt")
		if calm and _angry() and state != "leap":
			_jet.visible = false
			_mark.visible = false
			_again = 0
			_go("rage")
	if int(st["ai_state"]) == combat.AIState.STAGGERED:
		if state in ["watch", "bite", "sweep", "jet", "come"]:
			_go("stuck")
	elif int(st["ai_state"]) != combat.AIState.IDLE:
		st["ai_state"] = combat.AIState.IDLE

# It strikes at you. True = you parried it.
func _strike(hurt: float, away: Vector3, parry: bool) -> bool:
	if _hurt_s > 0.0 or player.is_defeated or not on:
		return false
	var st: Dictionary = combat.target_stats[td]
	if parry and combat.parry_window_timer > 0.0 and player.state != player.MoveState.HITSTUN:
		combat._perform_deflect_parry(td, st, true)
		_hurt_s = 1.2
		log_of.append("parried")
		return true
	if player.dash_evades():
		_hurt_s = 0.35
		log_of.append("dodged")
		return false
	var guard: bool = combat.sonic_sway_holding or player.state == player.MoveState.GUARD
	_hurt_s = 0.9
	var all: float = hurt * damage
	log_of.append("hit you")
	if guard:
		combat._trigger_sonic_sway(true)
		player.guard_struck(-away)
		all *= 0.35
		if player.hp > all:
			player.take_damage(all, "light_hit")
			player.velocity += away * 9.0
			return false
	combat.hurt_by_throw(all, away * (17.0 if parry else 10.0) + Vector3.UP * (8.0 if parry else 5.0))
	return false

# The one thing the game can hit sits in the skin of its head that is nearest to you.
func _push_td() -> void:
	if td == null or not is_instance_valid(td):
		return
	var p: Vector3 = player.global_position
	var a: Vector3 = _at + _look * 3.0
	var b: Vector3 = _at + _look * 25.0
	var skin: Vector3 = Geometry3D.get_closest_point_to_segment(p, a, b)
	var to: Vector3 = p - skin
	skin += to.normalized() * minf(_wide(skin) - 0.2, maxf(to.length() - 0.9, 0.0))
	if state == "leap":
		skin = dragon.head.global_position + (p - dragon.head.global_position).limit_length(4.0)
	td.global_position = Vector3(skin.x, maxf(skin.y - 1.0, 1.0), skin.z)
	td.reset_physics_interpolation()
	var st: Dictionary = combat.target_stats[td]
	st["vel"] = Vector3.ZERO
	st["home_pos"] = td.global_position
	for key in ["drop_s", "lie_down", "rise_s", "slam_hold"]:
		st.erase(key)

# Half its width at a place on the axis of its head.
func _wide(on_axis: Vector3) -> float:
	return dragon.Mesh_of._track(clampf(on_axis.distance_to(_at) / dragon.Mesh_of.HEAD, 0.0, 1.0), dragon.Mesh_of.WIDE)

# How deep a point is inside it (> 0), with a hand's breadth round it: head, then neck and rings.
func _inside(p: Vector3) -> float:
	var axis: Vector3 = Geometry3D.get_closest_point_to_segment(p, _at, _at + _look * 26.0)
	var deep: float = _wide(axis) + 0.7 - p.distance_to(axis)
	for i in _near:
		var at: Vector3 = Geometry3D.get_closest_point_to_segment(p, dragon._way[i], dragon._way[i + 1])
		deep = maxf(deep, dragon.Mesh_of.thick(float(i) / 63.0) + 0.7 - p.distance_to(at))
	return deep

# The game's lens knows walls, but not this body. Before it would stand in it, or behind it, it comes nearer to him; if he himself is in its mouth, it goes up out of it.
func clear_lens(lens: Vector3) -> Vector3:
	if not moves:
		return lens
	var him: Vector3 = player.get_global_transform_interpolated().origin + Vector3.UP * 0.55
	var way: Vector3 = lens - him
	var long: float = way.length()
	if long < 0.2:
		return lens
	_near.clear()
	for i in range(dragon._way.size() - 1):
		if dragon._way[i].distance_to(him) < long + 14.0:
			_near.append(i)
	var steps: int = 14
	var free: float = long
	for i in range(1, steps + 1):
		var d: float = long * float(i) / float(steps)
		if d > 0.8 and _inside(him + way / long * d) > 0.0:
			free = maxf(long * float(i - 1) / float(steps), 0.0)
			break
	if free >= NEAR_LENS:
		return him + way / long * free
	var best: Vector3 = lens # so close there is no room on this side: another one, round him and from above
	var least: float = INF
	for tilt in [0.25, 0.8]:
		for k in range(12):
			var a: float = atan2(way.z, way.x) + TAU * float(k) / 12.0
			var at: Vector3 = him + Vector3(cos(a) * cos(tilt), sin(tilt), sin(a) * cos(tilt)) * maxf(long, NEAR_LENS)
			var bad: float = maxf(_inside(at), 0.0) * 4.0 + maxf(_inside(him.lerp(at, 0.55)), 0.0) * 2.0 + absf(wrapf(float(k), -6.0, 6.0)) * 0.08 + tilt * 0.3
			if bad < least:
				least = bad
				best = at
	return best

func _solid() -> void: # nobody stands inside its head
	if _at.y > 12.0 or state == "leap" or _run >= 0.0:
		return
	var p: Vector3 = player.global_position
	var skin: Vector3 = Geometry3D.get_closest_point_to_segment(p, _at, _at + _look * 25.0)
	var off: Vector3 = (p - skin) * Vector3(1, 0, 1)
	var need: float = _wide(skin) + 0.5
	if off.length() < need and p.y < skin.y + 3.6 and player.state != player.MoveState.DASH:
		var way: Vector3 = off.normalized() if off.length() > 0.1 else _look.cross(Vector3.UP).normalized()
		player.global_position += way * minf(need - off.length(), 0.22)

func _shake(at: Vector3) -> void:
	world.sound.one("stone", at, 5.0, 46.0, 0.6)
	if player.global_position.distance_to(at) < 60.0 and player.fight_director != null:
		player.fight_director.impacts.hit(at, Vector3.ZERO, true, false)

func _tell(what: String, for_s: float) -> void:
	player.shortcut_banner = what
	player.shortcut_banner_timer = for_s

# --- what one sees ------------------------------------------------------------------------------------------------------------------------------------------

func _show_mark(at: Vector3, r: float, k: float) -> void:
	_mark.visible = k < 1.0
	_mark.transform = Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), Vector3(at.x, maxf(world.field.at(at.x, at.z), 0.0) + 0.09, at.z))
	_mark_mat.set_shader_parameter("k", clampf(k, 0.0, 1.0))

func _show_jet(from: Vector3, to: Vector3, power: float) -> void:
	_jet.visible = power > 0.02
	_jet.global_transform = Transform3D(Basis.looking_at(from - to, Vector3.UP), from)
	_jet_mat.set_shader_parameter("long_m", from.distance_to(to))
	_jet_mat.set_shader_parameter("power", power)

# Its body for this picture (beast.gd asks): the neck from the head down into the water, then rings round the stone, some of them over the water.
func lay(way: PackedVector3Array, _dt: float) -> void:
	_jet_mat.set_shader_parameter("clock", world.clock)
	var x: float = Engine.get_physics_interpolation_fraction()
	if _run >= 0.0:
		dragon.along(_line, lerpf(_run_was, _run, x))
		head_way = Vector3.ZERO
		return
	var h: Vector3 = _at_was.lerp(_at, x)
	head_way = _look_was.slerp(_look, x).normalized() if _look_was.dot(_look) < 0.9999 else _look
	var theta: float = lerp_angle(_theta_was, _theta, x)
	var foot: Vector3 = mid() + _out(theta) * RING + Vector3.DOWN * 9.0
	var c1: Vector3 = h - head_way * (9.0 + 0.28 * h.distance_to(foot))
	var c2: Vector3 = foot + Vector3.UP * (maxf(h.y, 0.0) * 0.62 + 11.0) + _out(theta) * 9.0
	var i: int = 0
	var gone: float = 0.0
	var last: Vector3 = h
	var want: float = 0.0
	var steps: int = 40
	for k in range(1, steps + 1): # along the neck, one point every STEP metres
		var p: Vector3 = h.bezier_interpolate(c1, c2, foot, float(k) / float(steps))
		var l: float = p.distance_to(last)
		while i < way.size() and want <= gone + l:
			way[i] = last.lerp(p, (want - gone) / maxf(l, 0.001))
			i += 1
			want += dragon.STEP
		gone += l
		last = p
	var u: float = want - gone # and round the stone
	while i < way.size():
		var a: float = theta + _side * u / RING
		var hump: float = pow(maxf(sin(PI * clampf((u - 24.0) / 58.0, 0.0, 1.0)), 0.0), 1.4) * 1.0 + pow(maxf(sin(PI * clampf((u - 96.0) / 44.0, 0.0, 1.0)), 0.0), 1.4) * 0.72
		var y: float = lerpf(-9.0, -14.0, smoothstep(0.0, 14.0, u)) + hump * 27.0 * _arch
		way[i] = mid() + _out(a) * (RING + 3.0 * sin(u * 0.05)) + Vector3.UP * y
		i += 1
		u += dragon.STEP * (0.86 if hump > 0.05 and _arch > 0.3 else 1.0)

# --- the bell -----------------------------------------------------------------------------------------------------------------------------------------------

const BELL_R: float = 3.2
const LINKS: int = 30

func _hang_bell() -> void:
	_bell = Node3D.new()
	world.add_child(_bell)
	var b: Node3D = world.bell(BELL_R, Transform3D.IDENTITY, true)
	b.reparent(_bell, false)
	var y: Dictionary = world.yard.kinds["yoke"]["near"]
	for e in [["faces", world.iron], ["lines", world.line]]:
		if y[e[0]] == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = y[e[0]]
		mi.material_override = e[1]
		mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * BELL_R / 4.2), Vector3.ZERO)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bell.add_child(mi)
	var link: Dictionary = world.kit.link(2.0, 1.15, 0.30).commit()
	for what in ["faces", "lines"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = link[what]
		mm.instance_count = LINKS
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = world.iron if what == "faces" else world.line
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-4, -30, -4), Vector3(8, 70, 8))
		mi.position = _crane() * Vector3(1, 0, 1)
		world.add_child(mi)
		_bell_links.append(mm)
	_place_bell(0.0)

func _crane() -> Vector3:
	return mid() + Vector3(0, world.Places.CRANE_UP + 1.2, -world.Places.CRANE_OUT)

func _place_bell(swing: float) -> void:
	var k: float = smoothstep(0.0, 1.0, _bell_up)
	var eye: Vector3 = _crane()
	var y: float = lerpf(-15.5, 6.4, k)
	_bell.transform = Transform3D(Basis(Vector3.RIGHT, swing), Vector3(eye.x, y, eye.z))
	var top: float = y + BELL_R * 2.28
	for i in range(LINKS):
		var at: float = top + 0.6 + 1.36 * float(i)
		var lies := Transform3D(Basis(Vector3.UP, PI * 0.5 * float(i % 2)), Vector3(0, at, 0))
		if at > eye.y + 0.4:
			lies = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -30, 0))
		for mm in _bell_links:
			mm.set_instance_transform(i, lies)

func _tend_bell(dt: float) -> void:
	if not beaten or (_bell_up >= 1.0 and _bell_rung >= 3 and _ring_s > 9.0):
		return
	if state in ["yield", "leave"] and s < 6.5 and _bell_up <= 0.0:
		return
	if _bell_up < 1.0:
		_bell_up = minf(1.0, _bell_up + dt / 8.0)
		var eye: Vector3 = _crane()
		var y: float = _bell.position.y
		if y > -9.0 and y < 7.0:
			world.waves[1].drop(Vector2(eye.x, eye.z), Vector2(eye.x, eye.z), 4.0, -14.0 if y < -2.0 else 9.0, 1.4)
			_drip -= dt
			if _drip <= 0.0:
				_drip = 0.07
				var a: float = _rng.randf() * TAU
				world.spray.drop(Vector3(eye.x + cos(a) * BELL_R, maxf(y, 0.2), eye.z + sin(a) * BELL_R), Vector3(cos(a), 0.4, sin(a)) * 0.8, 0.16, 1.6)
				if y > -6.4 and y < 0.4:
					world.spray.crown(Vector3(eye.x, 0, eye.z), BELL_R * 1.1, 1.6, 0.7, 0.4)
		_place_bell(0.0)
		if _bell_up >= 1.0:
			_ring_s = 0.0
			_bell_rung = 0
		return
	_ring_s += dt
	_place_bell(0.16 * sin(_ring_s * 1.45) * exp(-_ring_s * 0.10))
	if _ring_s > 1.1 + 4.2 * float(_bell_rung) and _bell_rung < 3: # three strokes go over the whole country
		_bell_rung += 1
		world.sound.one("bell", _bell.position, 8.0, 120.0, 0.82, 0.0)
		world.flock.scare(world.flock.spot, 1.0)
		var eye: Vector3 = _crane()
		world.dash(eye * Vector3(1, 0, 1), eye * Vector3(1, 0, 1), 1.0)
		world.waves[1].drop(Vector2(eye.x, eye.z), Vector2(eye.x, eye.z), 6.0, 160.0, 2.0)
		if _bell_rung == 1:
			_tell("THE DROWNED BELL SPEAKS AGAIN", 4.0)

var _ring_s: float = 0.0
var _drip: float = 0.0
