extends RefCounted

# The third-person camera (character_body_3d.gd asks it when `cam_fight` is on). One rule: whole bodies, feet to crown, inside the picture, his always,
# the locked rival's too, on the floor and in the air. It does not try and correct, it solves: for the way it looks there is exactly one nearest place from
# which both bodies fit, and there it goes. Springs only ease the way there.
#   close to the rival it looks across the two of them, so the rival is beside him and not behind his back; far away it looks over his shoulder
#   a wall behind the lens: another side, then a view from above; only what no side can help makes the lens come nearer and open
const Court := preload("res://arena_court.gd")
const WIDE_M: float = 0.42        # half the width of a body with its arms
const LOW_M: float = -0.98        # its soles, from the middle of the body
const HIGH_M: float = 1.12        # its crown, horns and blades
const HIS_HIGH_M: float = 1.02
const SKIN_M: float = 0.28        # the lens keeps this far out of a wall
const SIDES: Array = [[1.0, 0.0, 0.0], [-1.0, 0.0, 0.0], [1.0, 50.0, 0.0], [-1.0, 50.0, 0.0], [1.0, 82.0, -4.0], [-1.0, 82.0, -4.0], [1.0, 25.0, -30.0], [-1.0, 25.0, -30.0],
	[1.0, 120.0, -6.0], [-1.0, 120.0, -6.0], [1.0, 160.0, -12.0], [1.0, 82.0, -38.0], [-1.0, 82.0, -38.0]] # side, angle across the two (0 = the usual one), more tilt

var yaw: float = 0.0              # radians
var pitch: float = 0.0
var lens := Vector3.ZERO
var reach: float = 3.6            # metres from the lens to his plane
var bearing: float = 0.0          # radians: the way from him to the rival, for the stick
var open: float = 0.0             # degrees the lens opens because a wall holds it
var blocked_s: float = 0.0
var side: int = 0                 # which of SIDES
var turns: int = 0                # how often it changed sides (tests)
var _yaw_v: float = 0.0
var _pitch_v: float = 0.0
var _off := Vector3.ZERO          # the lens in its own axes, from him
var _off_v := Vector3.ZERO
var _live: bool = false
var _pushed: float = 0.0          # metres the ring of the arena keeps it from where it wants to be
var _rest_s: float = 0.0
var _blind_s: float = 0.0         # one of the two is hidden
var _turned := Vector2.ZERO        # yaw and pitch added at the end so that he stays in the picture; its own way does not know of it
var _lost_s: float = 0.0           # the rival is out of the picture
var _found: bool = false          # the last search had a side that shows both
var _cut: bool = false            # still hidden after a swing: the next picture is simply the new one
var _whip_s: float = 0.0          # just changed sides: round quickly, and no second thoughts on the way

# How far it looks past the line between the two, radians.
static func _across(row: Array, flat: float, v: Dictionary) -> float:
	var deg: float = float(row[1])
	if deg <= 0.0:
		deg = lerpf(float(v["across_near"]), float(v["across_far"]), smoothstep(1.4, 8.0, flat))
	return deg_to_rad(deg) * float(row[0])

func stop() -> void:
	_live = false

static func _spring(x: float, v: float, goal: float, quick: float, dt: float) -> Vector2:
	var fade: float = exp(-quick * dt)
	var off: float = x - goal
	var c: float = (v + quick * off) * dt
	return Vector2(goal + (off + c) * fade, (v - quick * c) * fade)

# The nearest lens, in the axes of `view`, that has all bodies in the picture. bodies: [middle, soles, crown]; nearest: least metres to the first body.
static func fit(view: Basis, bodies: Array, fov: float, aspect: float, v: Dictionary) -> Vector3:
	var r: Vector3 = view.x
	var u: Vector3 = view.y
	var f: Vector3 = -view.z
	var half: float = tan(deg_to_rad(fov) * 0.5)
	var kx: float = half * aspect * float(v["wide"])
	var ku: float = half * float(v["top"])
	var kd: float = half * float(v["low"])
	var ax: float = -INF
	var bx: float = INF
	var ay: float = -INF
	var by: float = INF
	for b in bodies:
		for h in [b[1], b[2]]:
			var p: Vector3 = (b[0] as Vector3) + Vector3.UP * float(h)
			var x: float = p.dot(r)
			var y: float = p.dot(u)
			var z: float = p.dot(f)
			ax = maxf(ax, x + WIDE_M - kx * z)
			bx = minf(bx, x - WIDE_M + kx * z)
			ay = maxf(ay, y - ku * z)
			by = minf(by, y + kd * z)
	var mine: float = (bodies[0][0] as Vector3).dot(f)
	var cz: float = minf(minf((bx - ax) / (2.0 * kx), (by - ay) / (ku + kd)), mine - float(v["near"]))
	cz = maxf(cz, mine - float(v["far"]))
	var cx: float = (ax + bx) * 0.5
	var cy: float = (ay + ku * cz + by - kd * cz) * 0.5
	# Too far apart for the longest arm: he himself stays in the picture, at its edge.
	var me: Vector3 = bodies[0][0]
	var low: Vector3 = me + Vector3.UP * float(bodies[0][1])
	var top: Vector3 = me + Vector3.UP * float(bodies[0][2])
	cx = clampf(cx, me.dot(r) + WIDE_M - kx * (mine - cz), maxf(me.dot(r) + WIDE_M - kx * (mine - cz), me.dot(r) - WIDE_M + kx * (mine - cz)))
	var under: float = top.dot(u) - ku * (top.dot(f) - cz)
	cy = clampf(cy, under, maxf(under, low.dot(u) + kd * (low.dot(f) - cz)))
	return Vector3(cx, cy, cz)

# One picture. him = null: nobody is locked, free_yaw / free_pitch (radians) come from the finger.
func step(p: CharacterBody3D, him: Node3D, dt: float, fov: float, aspect: float, free_yaw: float, free_pitch: float, v: Dictionary) -> void:
	var me: Vector3 = p.global_position
	free_yaw = wrapf(free_yaw - _turned.x, -PI, PI)
	free_pitch -= _turned.y
	pitch -= _turned.y
	var goal_yaw: float = free_yaw
	var goal_pitch: float = free_pitch
	if _live: # the menu turns the picture without asking
		yaw = wrapf(p.camera_pivot.global_rotation.y - _turned.x, -PI, PI)
	_turned = Vector2.ZERO
	if _live and him != null and absf(wrapf(free_yaw - yaw, -PI, PI)) > 0.02: # somebody else turned the view (a jump behind the rival, the end of the menu)
		yaw = free_yaw
		_yaw_v = 0.0
	var bodies: Array = [[me, LOW_M, HIGH_M]]
	var parts: Array[Vector3] = p.own_moves.lying(p)
	if not parts.is_empty(): # on the floor he is long, not tall, and his head (nearest the lens) comes first
		bodies.clear()
		for at_part in parts:
			bodies.append([at_part, -0.42, 0.42])
	_whip_s = maxf(0.0, _whip_s - dt)
	var quick: float = float(v["quick"]) * (3.0 if _whip_s > 0.0 else 1.0 + 2.0 * smoothstep(0.05, 0.2, _lost_s))
	if him != null:
		var to: Vector3 = him.global_position - me
		var flat: float = Vector2(to.x, to.z).length()
		if flat > 0.6:
			bearing = atan2(-to.x, -to.z)
		var row: Array = SIDES[side]
		goal_yaw = bearing + _across(row, flat, v) if flat > 0.6 else yaw # right over him there is no way to him: it holds still
		var up: float = maxf(absf(to.y), absf((p as CharacterBody3D).velocity.y) * 0.3)
		quick *= 1.0 + 0.8 * smoothstep(1.5, 6.0, up) # one of them flies
		goal_pitch = clampf(deg_to_rad(float(v["pitch"]) + float(row[2])) + atan2(to.y, maxf(flat, 4.0)) * 0.55, deg_to_rad(-float(v["down"])) + deg_to_rad(float(row[2])), deg_to_rad(float(v["up"])))
		bodies.append([him.global_position, LOW_M, HIS_HIGH_M])
	else:
		bearing = free_yaw
	if not _live: # from where the picture stands
		yaw = p.camera_pivot.global_rotation.y
		pitch = p.camera_pivot.global_rotation.x
		_yaw_v = 0.0
		_pitch_v = 0.0
	if him == null: # the finger leads, nothing eases it but one picture of weight
		yaw = wrapf(p.camera_yaw_step(yaw, goal_yaw, 26.0 * dt), -PI, PI)
		pitch = lerpf(pitch, goal_pitch, minf(1.0, 26.0 * dt))
		_yaw_v = 0.0
	else:
		var gone: float = wrapf(goal_yaw - yaw, -PI, PI)
		var q: float = quick * (1.0 + smoothstep(0.7, 2.0, absf(gone))) # a rival who jumped behind him is found sooner
		var a: Vector2 = _spring(0.0, _yaw_v, gone, q, dt)
		yaw = wrapf(yaw + (gone if _cut else a.x), -PI, PI)
		_yaw_v = 0.0 if _cut else a.y
		var b: Vector2 = _spring(pitch, _pitch_v, goal_pitch, quick, dt)
		pitch = goal_pitch if _cut else b.x
		_pitch_v = 0.0 if _cut else b.y
	var view: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var at: Vector3 = fit(view, bodies, fov, aspect, v)
	var mine := Vector3(me.dot(view.x), me.dot(view.y), me.dot(-view.z))
	if him == null:
		at.x = mine.x + float(v["shoulder"])
	var want: Vector3 = at - mine
	want.z *= 1.0 + float(v["back"])
	if not _live or _cut:
		_off = want
		_off_v = Vector3.ZERO
		_live = true
		_cut = false
	for k in range(3):
		var s: Vector2 = _spring(_off[k], _off_v[k], want[k], quick * (1.5 if k == 2 and want.z < _off.z else 1.0), dt) # back quicker than in
		_off[k] = s.x
		_off_v[k] = s.y
	lens = view.x * (_off.x + mine.x) + view.y * (_off.y + mine.y) - view.z * (_off.z + mine.z)
	lens.y = maxf(lens.y, float(v["floor"]) + 0.35)
	var kept: Vector3 = _ring(lens, v)
	_pushed = lens.distance_to(kept)
	lens = kept
	_walls(p, him, me, dt, v)
	if him != null:
		view = _hold(me, view, fov, aspect, v)
		var his: Vector3 = view.inverse() * (him.global_position - lens)
		var wide: float = tan(deg_to_rad(fov) * 0.5) * aspect
		_lost_s = _lost_s + dt if his.z > -0.2 or absf(his.x) > -his.z * wide else 0.0
		if _lost_s > 0.34:
			_cut = true
			_lost_s = 0.0
	else:
		_lost_s = 0.0
	reach = maxf(0.25, (me - lens).dot(-view.z))

# He is never outside the picture, however fast he runs past: the lens turns after him by what is missing.
func _hold(me: Vector3, view: Basis, fov: float, aspect: float, v: Dictionary) -> Basis:
	var to: Vector3 = view.inverse() * (me - lens)
	var half: float = tan(deg_to_rad(fov) * 0.5)
	var far: float = maxf(to.length(), 0.6)
	var side_most: float = maxf(0.05, atan(half * aspect * float(v["wide"])) - atan(WIDE_M / far))
	var up_most: float = maxf(0.05, atan(half * float(v["top"])) - atan(HIGH_M / far))
	var down_most: float = maxf(0.05, atan(half * float(v["low"])) - atan(-LOW_M / far))
	if float(v.get("mid", 1.0)) < 1.0: # on a wall he stays near the middle, whatever is beside him
		side_most = minf(side_most, atan(half * aspect * float(v["mid"]) * 0.94))
	var flat: float = Vector2(to.x, to.z).length()
	if flat > 0.4:
		var off: float = atan2(to.x, -to.z)
		_turned.x = clampf(off, -side_most, side_most) - off
	var lift: float = atan2(to.y, maxf(flat, 0.4))
	_turned.y = clampf(pitch + lift - clampf(lift, -down_most, up_most), -1.35, 1.35) - pitch
	yaw = wrapf(yaw + _turned.x, -PI, PI)
	pitch += _turned.y
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)

# The drawn wall of an arena stands up to a metre before the solid one (columns, candles): the lens stays before that.
static func _ring(at: Vector3, v: Dictionary) -> Vector3:
	if float(v.get("court", 0.0)) > 0.0:
		return Court.inside(at, float(v["court"]), 1.3)
	var flat := Vector2(at.x, at.z).limit_length(float(v["ring"]))
	return Vector3(flat.x, at.y, flat.y)

func _hit(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, skip: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = skip
	for _i in range(4): # only what stands still is in the way
		var h: Dictionary = space.intersect_ray(q)
		if h.is_empty() or h["collider"] is StaticBody3D:
			return h
		skip = skip.duplicate()
		skip.append(h["rid"])
		q.exclude = skip
	return {}

func _walls(p: CharacterBody3D, him: Node3D, me: Vector3, dt: float, v: Dictionary) -> void:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var skip: Array[RID] = [p.get_rid()]
	var core: Vector3 = me + Vector3.UP * 0.55
	var way: Vector3 = lens - core
	var asked: float = maxf(0.0, _pushed)
	var h: Dictionary = _hit(space, core, lens + way.normalized() * SKIN_M, skip)
	var free: float = 1.0
	if not h.is_empty():
		free = maxf(0.0, core.distance_to(h["position"]) - SKIN_M) / maxf(way.length(), 0.01)
		lens = core + way * free
	# A thin or hollow block the ray slipped past: nearer, until the lens is outside.
	var point := PhysicsPointQueryParameters3D.new()
	point.exclude = skip
	for _i in range(5):
		point.position = lens
		var inside: bool = false
		for o in space.intersect_point(point, 4):
			inside = inside or o["collider"] is StaticBody3D
		if not inside:
			break
		free *= 0.6
		lens = core + way * free
	var hidden: bool = him != null and not _hit(space, lens, him.global_position + Vector3.UP * 0.4, skip).is_empty()
	open = lerpf(open, clampf((1.0 - free) * 40.0, 0.0, float(v["open"])), minf(1.0, 9.0 * dt))
	var bad: bool = free < 0.78 or hidden or asked > 1.2
	blocked_s = blocked_s + dt if bad else 0.0
	_blind_s = _blind_s + dt if hidden or free < 0.45 or asked > 1.6 else 0.0
	if him != null and _blind_s > 0.28 and _found:
		_cut = true
		_blind_s = 0.0
	_rest_s += dt
	if him == null or not bad or blocked_s < 0.05 or _rest_s < 0.06 or _whip_s > 0.0:
		return
	# Another side: the first one with a free way to both.
	var fov: float = float(v["fov"])
	var best: int = side
	var most: float = free - (0.8 if hidden else 0.0) - 0.12 * asked + 0.12
	var to: Vector3 = him.global_position - me
	var flat: float = Vector2(to.x, to.z).length()
	for k in range(SIDES.size()):
		if k == side:
			continue
		var row: Array = SIDES[k]
		var other: Basis = Basis(Vector3.UP, bearing + _across(row, flat, v)) * Basis(Vector3.RIGHT, deg_to_rad(float(v["pitch"]) + float(row[2])))
		var at: Vector3 = fit(other, [[me, LOW_M, HIGH_M], [him.global_position, LOW_M, HIS_HIGH_M]], fov, float(v["aspect"]), v)
		var there: Vector3 = other.x * at.x + other.y * at.y - other.z * at.z
		there.y = maxf(there.y, float(v["floor"]) + 0.35)
		var kept: Vector3 = _ring(there, v)
		var out: float = there.distance_to(kept) # so far the wall would push it: not the picture that was asked for
		there = kept
		var w: Vector3 = there - core
		var hh: Dictionary = _hit(space, core, there + w.normalized() * SKIN_M, skip)
		var share: float = 1.0 if hh.is_empty() else maxf(0.0, core.distance_to(hh["position"]) - SKIN_M) / maxf(w.length(), 0.01)
		if not _hit(space, core + w * share, him.global_position + Vector3.UP * 0.4, skip).is_empty():
			share -= 0.8
		share -= 0.015 * float(k) + 0.12 * out
		if absf(float(row[1])) > 80.0: # from the side both stand at the edges and the wall fills the picture: only if nothing else shows them
			share -= 0.22 * smoothstep(4.0, 8.0, flat)
		if share > most:
			most = share
			best = k
	# Behind cover from every side: he himself comes first, the lens stays where it shows him.
	_found = most > 0.55
	if best != side and (_found or free < 0.6):
		side = best
		turns += 1
		_whip_s = 0.24
		_rest_s = 0.0
		blocked_s = 0.0
	elif side != 0:
		_rest_s = 0.15

# With a free view it goes back to the usual side by itself, unhurried (called now and then).
func home(p: CharacterBody3D, him: Node3D, v: Dictionary) -> void:
	if side < 2 or him == null or _rest_s < 1.5:
		return
	var keep: int = side
	var me: Vector3 = p.global_position
	var to: Vector3 = him.global_position - me
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var skip: Array[RID] = [p.get_rid()]
	for k in range(2):
		var other: Basis = Basis(Vector3.UP, bearing + _across(SIDES[k], Vector2(to.x, to.z).length(), v)) * Basis(Vector3.RIGHT, deg_to_rad(float(v["pitch"])))
		var at: Vector3 = fit(other, [[me, LOW_M, HIGH_M], [him.global_position, LOW_M, HIS_HIGH_M]], float(v["fov"]), float(v["aspect"]), v)
		var there: Vector3 = other.x * at.x + other.y * at.y - other.z * at.z
		var core: Vector3 = me + Vector3.UP * 0.55
		if _hit(space, core, there + (there - core).normalized() * 0.8, skip).is_empty() and _hit(space, there, him.global_position + Vector3.UP * 0.4, skip).is_empty():
			keep = k
			break
	_rest_s = 0.8
	if keep != side:
		side = keep
		turns += 1
