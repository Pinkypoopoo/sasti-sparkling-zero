extends RefCounted

# Running on walls, second version (Varkhen first: character_body_3d.gd asks mine()). What the first one got wrong is listed in docs/MOVES.md.
#   in      running at a wall or flying past one with the stick held is enough; he does not have to touch it first
#   on      he is kept at arm's length by looking for the wall, not by pressing against it, so edges, seams and curved walls do not shake him off
#   along   the way he came; pushing the stick into the wall takes him straight up for a moment
#   pose    his soles are on the stone, his body leans out of it, his eyes stay with the rival
#   out     letting go, the end of the wall, or the time: he drops; a jump throws him off it (towards the rival when he is locked on); a blow leaps at him
const HOLD_M: float = 0.70      # from the wall to the middle of his body
const REACH_M: float = 1.05     # how far he feels for it
const LOST_S: float = 0.16      # without a wall for this long he is off
const STEEP: float = 0.35

var normal := Vector3.ZERO
var way := Vector3.ZERO
var climbing: bool = false
var lean: float = 0.0           # radians his body leans out, eased
var t: float = 0.0
var _lost: float = 0.0
var _at := Vector3.ZERO
var _press: float = 0.0
var _pace: float = 0.0          # his own speeds on the wall: the usual ones of running and falling go on underneath
var _rise: float = 0.0
var _throw_s: float = 0.0       # how long ago he was thrown off
var _then := Callable()         # the blow that waits for him to get there
var _fly_s: float = 0.0
const THROW_S: float = 0.55
const FLY_SPEED: float = 30.0
const LONG_M: float = 2.2       # a wall shorter than this ahead of him is only good for going up
var entered: int = 0
var why: String = ""            # what ended the last one, for tests and films

static func mine(p: Node) -> bool:
	return p.stat_slot() == 1 and p.tune_bool("wall_run_new", true)

func plane() -> Plane:
	return Plane(normal, _at)

# The nearest steep wall ahead of him, beside him or where he has just run: {} = none.
func _feel(p: CharacterBody3D, ways: Array, reach: float) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var best: Dictionary = {}
	for d in ways:
		var dir: Vector3 = d
		dir.y = 0.0
		if dir.length_squared() < 0.01:
			continue
		for h in [0.25, -0.45]:
			var from: Vector3 = p.global_position + Vector3.UP * float(h)
			var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * reach)
			q.exclude = [p.get_rid()]
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty() or absf((hit["normal"] as Vector3).y) > STEEP or not (hit["collider"] is StaticBody3D):
				continue
			var gap: float = from.distance_to(hit["position"])
			if best.is_empty() or gap < float(best["gap"]):
				best = {"gap": gap, "normal": (hit["normal"] as Vector3 * Vector3(1.0, 0.0, 1.0)).normalized(), "at": hit["position"]}
	return best

func _wish(p: Node, mv: Vector2) -> Vector3:
	var f: Vector3 = -p.camera.global_basis.z
	f.y = 0.0
	var r: Vector3 = p.camera.global_basis.x
	r.y = 0.0
	return (r.normalized() * mv.x - f.normalized() * mv.y).limit_length(1.0)

# How much the stick has to say in the air: nothing right after the kick, then more and more.
func grip() -> float:
	return 0.0 if _then.is_valid() else smoothstep(0.35, 1.0, 1.0 - _throw_s / THROW_S)

func tick(p: Node, delta: float, mv: Vector2) -> void:
	p.wall_run_latch = maxf(0.0, p.wall_run_latch - delta)
	_throw_s = 0.0 if p.is_on_floor() and not p.is_wall_running else maxf(0.0, _throw_s - delta)
	if _then.is_valid():
		_fly(p, delta)
		return
	var busy: bool = p.is_defeated or p.state in [p.MoveState.HITSTUN, p.MoveState.DASH, p.MoveState.GUARD] or p.air_slam_active or (p.combat != null and p.combat.strike_pending())
	var wish: Vector3 = _wish(p, mv)
	if p.is_wall_running:
		var found: Dictionary = _feel(p, [-normal, -normal + way * 0.8, -normal - way * 0.6], REACH_M + 0.25)
		if not found.is_empty() and (found["normal"] as Vector3).dot(normal) > 0.2:
			normal = normal.slerp(found["normal"], minf(1.0, 16.0 * delta)).normalized()
			_at = found["at"]
			_lost = 0.0
		else:
			_lost += delta
		t += delta
		if busy:
			end(p, "busy", 0.25)
		elif _lost > LOST_S:
			if climbing and p.velocity.y > 0.5 and _ledge(p):
				p.wall_run_forward = -normal
				p._vault_onto_ledge()
				why = "over the top"
			else:
				end(p, "end of the wall", 0.15)
		elif t > p.tune_f("wall_time_s", 2.2):
			end(p, "time", 0.45)
		elif mv.length() < 0.15 and t > 0.12:
			end(p, "let go", 0.25)
		elif wish.dot(normal) > 0.75:
			end(p, "steered away", 0.25)
		elif t > 0.3 and p.is_on_floor():
			end(p, "floor", 0.1)
		elif p.global_position.y > p.ArenaBounds.CLIMB_CEILING:
			end(p, "ceiling", 0.4)
		return
	if busy or p.wall_run_latch > 0.0 or not p._wall_run_enabled() or mv.length() < 0.5:
		_press = 0.0
		return
	var flat := Vector3(p.velocity.x, 0.0, p.velocity.z)
	var speed: float = flat.length()
	var near: Dictionary = _feel(p, [wish, flat, wish.rotated(Vector3.UP, 0.7), wish.rotated(Vector3.UP, -0.7)], REACH_M)
	if near.is_empty() or wish.dot(near["normal"]) > 0.25:
		_press = 0.0
		return
	# In the air it takes him at once; from the floor he must mean it: a run, or the stick held into the stone for a moment.
	_press += delta
	if p.is_on_floor() and (_press < p.tune_f("wall_press_s", 0.10) or (speed < 5.0 and _press < 0.22)):
		return
	var up_it: bool = -wish.dot(near["normal"]) > 0.80
	var along: Vector3 = (flat if speed > 4.0 else wish).slide(near["normal"]).normalized()
	if not up_it and _feel_at(p, p.global_position + along * LONG_M, near["normal"]).is_empty():
		return
	normal = near["normal"]
	_at = near["at"]
	_begin(p, wish, flat)

# Is there still stone beside this place?
func _feel_at(p: CharacterBody3D, at: Vector3, n: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(at + n * 0.3, at - n * 2.4)
	q.exclude = [p.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(q)

func _begin(p: Node, wish: Vector3, flat: Vector3) -> void:
	climbing = -wish.dot(normal) > 0.80
	way = flat.slide(normal) if flat.length() > 4.0 else wish.slide(normal)
	if way.length() < 0.2:
		way = wish.slide(normal)
	if way.length() < 0.05:
		way = Vector3.UP.cross(normal)
	way = way.normalized()
	t = 0.0
	_lost = 0.0
	_press = 0.0
	entered += 1
	why = ""
	p.is_wall_running = true
	p.wall_run_normal = normal
	p.wall_run_forward = way
	p.wall_run_timer = 0.0
	p.state = p.MoveState.AIR
	p.jump_count = 1
	_pace = flat.slide(normal).length()
	_rise = maxf(minf(p.velocity.y, 8.0), p.tune_f("wall_hop", 5.5))
	_throw_s = 0.0
	if p.dash_vfx != null:
		p.dash_vfx.spawn_cel_smoke(_at - Vector3.UP * 0.6, 3, normal, 0.5)
		p.dash_vfx.play_sfx("vanish")

func drive(p: Node, delta: float, mv: Vector2) -> void:
	var wish: Vector3 = _wish(p, mv)
	var into: float = -wish.dot(normal)
	climbing = into > (0.62 if climbing else 0.86) and t < p.tune_f("wall_climb_s", 0.9)
	var side: Vector3 = wish.slide(normal)
	if side.length() > 0.35 and not climbing:
		way = way.slerp(side.normalized(), minf(1.0, 10.0 * delta)) if way.dot(side) > -0.5 else side.normalized()
	way = way.slide(normal).normalized()
	var top: float = p.tune_f("wall_speed", 18.0)
	_pace = move_toward(_pace, top * (0.12 if climbing else 1.0), 60.0 * delta)
	var gap: float = (p.global_position - _at).dot(normal) if _lost <= 0.0 else HOLD_M
	var pull: float = clampf((HOLD_M - gap) * 14.0, -7.0, 7.0)
	if climbing:
		_rise = lerpf(_rise, p.tune_f("wall_climb_speed", 9.0), minf(1.0, 12.0 * delta))
	else: # an arc: up, along, and slowly down again
		_rise = maxf(_rise - p.tune_f("wall_gravity", 7.5) * delta, -4.5)
	p.velocity = way * _pace + normal * pull + Vector3.UP * _rise
	p.wall_run_normal = normal
	p.wall_run_forward = way
	p.wall_run_timer = t
	p.wall_run_side = signf(p.camera.global_basis.x.dot(-normal))

# After the body has moved: he faces the way he runs, his crown leans out of the wall until his soles are on it.
func pose(p: Node, delta: float) -> void:
	var on: bool = p.is_wall_running
	lean = move_toward(lean, deg_to_rad(p.tune_f("wall_lean_deg", 50.0)) if on else 0.0, delta * (7.0 if on else 9.0))
	var root: Node3D = p.visual_root
	if on:
		var face: Vector3 = -normal if climbing else way
		root.rotation.y = lerp_angle(root.rotation.y, atan2(-face.x, -face.z), minf(1.0, 16.0 * delta))
	if p.tilt_pivot != null and (on or lean > 0.001):
		# The lean is about the direction he runs: turned into his own axes it is a roll beside the wall and a pitch facing it.
		var out: Vector3 = root.global_basis.orthonormalized().inverse() * normal
		p.tilt_pivot.rotation = Vector3(out.z * lean, 0.0, -out.x * lean)
	elif p.tilt_pivot != null and not on and p.state != p.MoveState.HITSTUN:
		p.tilt_pivot.rotation = Vector3.ZERO
	p.camera_roll_target = deg_to_rad(-p.tune_f("wall_cam_deg", 6.0) * p.wall_run_side) if on and not climbing else 0.0

func end(p: Node, reason: String, latch: float) -> void:
	why = reason
	p.is_wall_running = false
	p.wall_run_timer = 0.0
	p.wall_run_latch = latch
	p.wall_run_side = 0.0
	p.camera_roll_target = 0.0
	climbing = false
	if reason != "busy":
		p.velocity += normal * 2.0 # a hand's breadth free of the stone, so nothing scrapes

# A jump throws him off the wall; locked on, it throws him at the rival's side of the room.
func jump(p: Node) -> void:
	var off: Vector3 = normal
	if p.is_locked_on and is_instance_valid(p.lock_target):
		var to: Vector3 = ((p.lock_target as Node3D).global_position - p.global_position) * Vector3(1.0, 0.0, 1.0)
		if to.normalized().dot(normal) > 0.05:
			off = (normal * 0.6 + to.normalized() * 0.8).normalized()
	var on: Vector3 = way * (0.0 if climbing else 0.45)
	p.velocity = (off + on).normalized() * p.tune_f("wall_kick", 13.0) + Vector3.UP * p.tune_f("wall_kick_up", 9.5)
	end(p, "jump", 0.35)
	p.velocity -= normal * 2.0
	_throw_s = THROW_S
	p.state = p.MoveState.AIR
	p.jump_count = 1
	if p.has_own_library():
		p.play_combat_clip("wall_jump", "", 0.42)
	if p.dash_vfx != null:
		p.dash_vfx.play_sfx("wall_kick")
		p.dash_vfx.spawn_cel_smoke(_at, 5, normal, 0.8)

# A blow from the wall: he kicks off it, flies at the rival, and `blow` starts when he is there. False = nobody within reach of the leap: strike as usual.
func leap(p: Node, blow: Callable) -> bool:
	if _then.is_valid():
		return true # one is on its way
	if not p.is_wall_running:
		return false
	var him: Node3D = _whom(p)
	end(p, "blow", 0.4)
	p.state = p.MoveState.AIR
	_throw_s = THROW_S
	if him == null:
		p.velocity = normal * 9.0 + Vector3.UP * 4.0
		return false
	_then = blow
	_fly_s = 0.0
	if p.has_own_library():
		p.play_combat_clip("wall_jump", "", 0.3)
	if p.dash_vfx != null:
		p.dash_vfx.play_sfx("wall_kick")
		p.dash_vfx.spawn_cel_smoke(_at, 5, normal, 0.8)
	return true

func _whom(p: Node) -> Node3D:
	var him: Node3D = p.lock_target if p.is_locked_on and is_instance_valid(p.lock_target) else (p.combat.primary_rival() if p.combat != null else null)
	if him == null or not is_instance_valid(him) or him.global_position.distance_to(p.global_position) > p.tune_f("wall_strike_m", 12.0):
		return null
	return him if (him.global_position - p.global_position).dot(normal) > -0.5 else null

func _fly(p: Node, delta: float) -> void:
	_fly_s += delta
	var him: Node3D = _whom(p)
	var to: Vector3 = him.global_position - p.global_position if him != null else Vector3.ZERO
	var hurt: bool = p.is_defeated or p.state == p.MoveState.HITSTUN
	if hurt or him == null or to.length() < 1.9 or _fly_s > 0.6:
		var blow: Callable = _then
		_then = Callable()
		p.velocity *= 0.25
		if not hurt:
			blow.call()
		return
	p.velocity = to.normalized() * minf(FLY_SPEED, (to.length() - 1.5) / delta)
	p.visual_root.rotation.y = lerp_angle(p.visual_root.rotation.y, atan2(-to.x, -to.z), minf(1.0, 20.0 * delta))

func _ledge(p: Node) -> bool:
	return p._has_floor_below(p.global_position - normal * 0.9 + Vector3.UP * 1.1, 2.6)
