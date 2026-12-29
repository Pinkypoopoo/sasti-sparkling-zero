extends Node3D

# The dragon of the deep. It comes up by itself now and then, far out beyond the great chain or in the deep of the north lake, where it raises its head over
# whoever walks at the shore and looks at him. A giant spell near the water calls it. Its head goes along a way through air and water, and every part of the
# body goes exactly where the head went.
const Mesh_of := preload("res://world_lab/beast_mesh.gd")
const Ink := preload("res://world_lab/ink_mesh.gd")
const Map := preload("res://world_lab/map.gd")
const N: int = 64
const STEP: float = Mesh_of.LONG / float(N - 1)
const FAR: Array = [[-250, -34, 6], [-190, -28, 0], [-140, -12, 0], [-104, 14, 0], [-62, 44, 4], [0, 60, 8], [62, 44, 4], [104, 12, 0], [140, -14, -4], [180, -14, -4], [222, 14, 0], [262, 22, 4], [302, 2, 6], [340, -24, 6], [420, -36, 0], [640, -40, 0]]
const DEEP: Array = [[-120, -40, -70], [-104, -18, -62], [-84, 12, -54], [-62, 21, -46], [-40, 8, -40], [-20, -15, -36], [2, -14, -34], [18, 12, -34], [38, 27, -30], [58, 12, -22], [66, -14, -8], [52, -20, 6], [34, -10, 10], [22, 14, 4], [17, 33, -4], [11, 45, 3], [4, 49, 16], [1, 46, 31], [-4, 36, 44], [-12, 16, 52], [-22, -8, 57], [-38, -26, 52], [-70, -36, 30], [-130, -42, 0], [-330, -48, -40]]
const DEEP_HOLD: int = 17         # at this point it stops and looks
var world: Node3D = null
var body: MeshInstance3D
var head: Node3D
var skin: ShaderMaterial           # of the body
var face: ShaderMaterial           # of the head
var collar: Node3D
var t: float = -18.0               # s, below 0 = it is still down
var lasts: float = 34.0
var deep: bool = false
var anger: float = 0.0
var _line := Curve3D.new()
var _hold: float = 0.0             # m along the way where it stops
var _way := PackedVector3Array()
var _lift := PackedVector3Array()
var _rng := RandomNumberGenerator.new()
var _foam: MultiMesh
var _fall: MultiMesh
var _foam_node: MultiMeshInstance3D
var _fall_node: MultiMeshInstance3D
var _foam_mat: ShaderMaterial
var _links: Array[MultiMesh] = []
var _links_node: Array[MultiMeshInstance3D] = []
var _chain: Array = []             # three chains of points: [now, before]
var _under: bool = true
var _look := Vector3.FORWARD
var _said: int = 0
var watched := Vector3.INF          # whom it looks at; INF = the one with the lens
const LINKS: int = 9
const LINK_M: float = 3.3

func _ready() -> void:
	_rng.seed = 71
	_way.resize(N)
	_lift.resize(N)
	var all: bool = not world.phone
	var m := Mesh_of.new(all)
	m.body()
	skin = world.mat("beast")
	skin.set_shader_parameter("bends", 1.0)
	body = world._plain(m.mesh(), skin)
	body.reparent(self, false)
	body.custom_aabb = AABB(Vector3(-700, -60, -700), Vector3(1400, 180, 1400))
	m = Mesh_of.new(all)
	m.head()
	face = world.mat("beast")
	head = world._plain(m.mesh(), face)
	head.reparent(self, false)
	head.custom_aabb = AABB(Vector3(-34, -24, -34), Vector3(68, 58, 78))
	for s in [skin, face]:
		s.set_shader_parameter("moon_way", world.light_way)
	# somebody bound it once: a ring round the neck, three torn chains on it
	var ring := Ink.new()
	ring.lathe(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), [Vector2(5.0, -1.5), Vector2(6.2, -1.5), Vector2(6.6, -0.9), Vector2(6.6, 0.9), Vector2(6.2, 1.5), Vector2(5.0, 1.5)], 18, false)
	for i in range(9):
		var a: float = TAU * float(i) / 9.0
		ring.box(Transform3D(Basis(Vector3(0, 0, 1), a), Vector3(cos(a), sin(a), 0) * 6.7), Vector3(1.0, 0.9, 0.9), 0.7)
	collar = world.inked(ring, Transform3D.IDENTITY, world.iron, self)
	var link: Dictionary = world.kit.link(4.8, 2.7, 0.74).commit()
	for what in ["faces", "lines"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = link[what]
		mm.instance_count = 3 * LINKS
		_links.append(mm)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = world.iron if what == "faces" else world.line
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = body.custom_aabb
		_links_node.append(mi)
		add_child(mi)
	_foam_mat = world.mat("beast_foam")
	var lie := PlaneMesh.new()
	lie.size = Vector2.ONE
	var stand := QuadMesh.new()
	stand.size = Vector2.ONE
	stand.center_offset = Vector3(0, -0.5, 0)
	for e in [[lie, 10], [stand, 26]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = e[0]
		mm.instance_count = e[1]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _foam_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = body.custom_aabb
		add_child(mi)
		if e[1] == 10:
			_foam = mm
			_foam_node = mi
		else:
			_fall = mm
			_fall_node = mi
	visible = false

# Far out, on the way round the country: it only goes by.
func pass_by(from_deg: float) -> void:
	var a: float = deg_to_rad(from_deg)
	var mid := Vector3(sin(a), 0, -cos(a)) * 535.0
	var side: float = 1.0 if _rng.randf() < 0.5 else -1.0
	_lay(FAR, mid, Vector3(cos(a), 0, sin(a)) * side, Vector3(sin(a), 0, -cos(a)), 1.0)
	deep = false
	lasts = 36.0
	_hold = 1.0e9
	t = 0.0
	anger = 0.0

# In the deep of the north lake: two arches of it come up, then the head, and it looks at the walker.
func rise(angry: float = 0.0) -> void:
	var to: Vector3 = world.life.lens - Vector3(Map.DEEP.x, 0, Map.DEEP.y)
	to.y = 0.0
	to = to.normalized() if to.length() > 1.0 else Vector3(0, 0, 1)
	var side: float = 1.0 if _rng.randf() < 0.5 else -1.0
	_lay(DEEP, Vector3(Map.DEEP.x, 0, Map.DEEP.y) - to * 14.0, to.cross(Vector3.UP) * side, to, 0.92)
	deep = true
	_hold = _line.get_closest_offset(Vector3(Map.DEEP.x, 0, Map.DEEP.y) - to * 14.0 + (to.cross(Vector3.UP) * side * float(DEEP[DEEP_HOLD][0]) + to * float(DEEP[DEEP_HOLD][2]) + Vector3.UP * float(DEEP[DEEP_HOLD][1])) * 0.92)
	lasts = 52.0
	t = 0.0
	anger = angry

func _lay(plan: Array, mid: Vector3, along: Vector3, out: Vector3, big: float) -> void:
	_line.clear_points()
	var p: Array[Vector3] = []
	for q in plan:
		p.append(mid + (along * float(q[0]) + out * float(q[2]) + Vector3.UP * float(q[1])) * big)
	for i in range(p.size()):
		var go: Vector3 = (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]) * 0.5
		_line.add_point(p[i], -go / 3.0, go / 3.0)
	_line.bake_interval = 2.0
	_chain.clear()
	_under = true
	_said = 0
	_look = Vector3.ZERO

func _gone(at: float) -> float: # how far the head has come after so many seconds
	if not deep:
		return 40.0 + at * 26.0
	var a: float = 24.0 * at
	if a < _hold - 40.0:
		return a
	var t0: float = (_hold - 40.0) / 24.0 # it slows down over the last 40 m, waits, and goes on
	var u: float = at - t0
	if u < 3.33:
		return _hold - 40.0 + 24.0 * u - 24.0 * u * u / 6.66
	if u < 3.33 + _WAIT:
		return _hold
	u -= 3.33 + _WAIT
	return _hold + (13.0 * u * u / 4.0 if u < 2.0 else 13.0 + 26.0 * (u - 2.0) * 0.75)

const _WAIT: float = 9.0

func waits() -> float: # 0..1 through the time it stands and looks, else outside
	var t0: float = (_hold - 40.0) / 24.0 + 3.33
	return (t - t0) / _WAIT

func step(dt: float) -> void:
	t += dt
	if t >= lasts:
		t = -_rng.randf_range(35.0, 90.0)
	if t >= 0.0 and t - dt < 0.0:
		var near: float = Vector2(world.life.lens.x, world.life.lens.z).distance_to(Map.DEEP)
		if near < 460.0 and near > 70.0 and (_rng.randf() < 0.7 or anger > 0.0):
			rise(anger)
		else:
			pass_by(_rng.randf_range(-60.0, 45.0))
	visible = t >= 0.0 and float(world.look["animals"]) > 0.02 and not world.drawn_over
	if visible:
		_pose(dt)

func call_out() -> void: # a giant spell over the water
	if t < -3.0:
		t = -2.5
		anger = 1.0

func _pose(dt: float) -> void:
	var s: float = _gone(t)
	var clock: float = world.clock
	var w: float = waits() if deep else -1.0
	var gaze: float = smoothstep(-0.30, 0.06, w) * (1.0 - smoothstep(0.96, 1.16, w)) if deep else 0.0
	var ends: float = _line.get_baked_length()
	for i in range(N):
		var o: float = s - 7.0 - float(i) * STEP
		var p: Vector3 = _line.sample_baked(maxf(o, 0.0), true)
		if o < 0.0:
			p += Vector3.DOWN * -o * 0.6
		elif o > ends: # and on down, or the whole body would lie on one point
			p += Vector3.DOWN * (o - ends) * 0.6
		var free: float = clampf(p.y / 20.0, 0.0, 1.0) # it is never quite still
		p += Vector3(sin(clock * 0.9 - float(i) * 0.33), 0.55 * sin(clock * 0.7 - float(i) * 0.27), cos(clock * 0.8 - float(i) * 0.33)) * 1.7 * free
		_way[i] = p
	for i in range(N):
		var go: Vector3 = (_way[mini(i + 1, N - 1)] - _way[maxi(i - 1, 0)]).normalized()
		var up: Vector3 = Vector3.UP if absf(go.y) < 0.55 else (Vector3.UP.lerp(_lift[i - 1] if i > 0 else Vector3.UP, smoothstep(0.55, 0.9, absf(go.y))))
		up = (up - go * up.dot(go))
		_lift[i] = up.normalized() if up.length() > 0.02 else (_lift[i - 1] if i > 0 else Vector3.RIGHT)
	for m in [skin, face, _foam_mat]:
		m.set_shader_parameter("clock", clock)
	skin.set_shader_parameter("way", _way)
	skin.set_shader_parameter("lift", _lift)
	# the head: along the way, but it turns to whoever stands there
	var ahead: Vector3 = (_way[0] - _way[2]).normalized()
	var to: Vector3 = ((world.life.lens if watched == Vector3.INF else watched) - _way[0]).normalized()
	var angle: float = ahead.angle_to(to)
	var want: Vector3 = ahead.slerp(to, gaze * minf(1.0, 1.35 / maxf(angle, 0.01)) ) if angle > 0.01 and angle < 3.1 else ahead
	want = (want + Vector3(0.05 * sin(clock * 0.6), 0.04 * sin(clock * 0.83), 0.0) * gaze).normalized()
	var up_h: Vector3 = Vector3.UP if absf(want.y) < 0.9 else _lift[0]
	var b := Basis.looking_at(want, up_h)
	b = b * Basis(Vector3(0, 0, 1), 0.16 * sin(clock * 0.45) * gaze)
	head.transform = Transform3D(b, _way[0] + want * 0.6)
	var roar: float = smoothstep(0.30, 0.40, w) * (1.0 - smoothstep(0.66, 0.80, w)) if deep else 0.0
	face.set_shader_parameter("gape", 0.10 + 0.05 * sin(clock * 1.1) + roar * (0.62 + 0.04 * sin(clock * 23.0)))
	face.set_shader_parameter("anger", clampf(maxf(anger, roar), 0.0, 1.0))
	if deep and w > 0.32 and _said == 0:
		_said = 1
		world.sound.one("stag", head.position, 4.0, 90.0, 0.34)
		if head.position.distance_to(world.life.lens) < 260.0:
			world.flock.scare(world.flock.spot, 1.0)
	# its ring and its chains
	var c: int = 4
	var go_c: Vector3 = (_way[c - 1] - _way[c + 1]).normalized()
	var bc := Basis.looking_at(go_c, _lift[c])
	collar.transform = Transform3D(bc.scaled_local(Vector3.ONE * Mesh_of.thick(float(c) / 63.0) / 5.0), _way[c])
	collar.visible = _way[c].y > -4.0
	_swing(dt, collar.transform)
	_water(dt)

func _swing(dt: float, on: Transform3D) -> void:
	var foot: Array[Vector3] = []
	for k in range(3):
		var a: float = [-2.5, -1.57, -0.5][k]
		foot.append(on * Vector3(cos(a) * 6.9, sin(a) * 6.9, 0.0))
	if _chain.is_empty():
		for k in range(3):
			var p := PackedVector3Array()
			for i in range(LINKS + 1):
				p.append(foot[k] + Vector3.DOWN * LINK_M * float(i))
			_chain.append([p, p.duplicate()])
	var h: float = clampf(dt, 0.001, 0.033)
	for k in range(3):
		var p: PackedVector3Array = _chain[k][0]
		var old: PackedVector3Array = _chain[k][1]
		if p[0].distance_to(foot[k]) > 30.0:
			for i in range(LINKS + 1):
				p[i] = foot[k] + Vector3.DOWN * LINK_M * float(i)
				old[i] = p[i]
		for i in range(1, LINKS + 1):
			var v: Vector3 = (p[i] - old[i]) * 0.985
			old[i] = p[i]
			p[i] += v + Vector3.DOWN * 14.0 * h * h
		p[0] = foot[k]
		old[0] = foot[k]
		for again in range(5):
			for i in range(LINKS):
				var gap: Vector3 = p[i + 1] - p[i]
				var l: float = maxf(gap.length(), 0.01)
				var fix: Vector3 = gap * ((l - LINK_M) / l)
				if i == 0:
					p[i + 1] -= fix
				else:
					p[i] += fix * 0.5
					p[i + 1] -= fix * 0.5
		_chain[k][0] = p
		_chain[k][1] = old
		for i in range(LINKS):
			var go: Vector3 = (p[i + 1] - p[i]).normalized()
			var side: Vector3 = go.cross(Vector3(0.3, 0.2, 1.0)).normalized()
			var bb := Basis(side, go, side.cross(go))
			if i % 2 == 1:
				bb = bb * Basis(Vector3.UP, PI * 0.5)
			var torn: int = [LINKS, LINKS - 4, LINKS - 2][k]
			var lies := Transform3D(bb if i < torn else Basis.from_scale(Vector3.ONE * 0.001), (p[i] + p[i + 1]) * 0.5)
			for mm in _links:
				mm.set_instance_transform(k * LINKS + i, lies)

func _water(_dt: float) -> void:
	var slot: int = 0
	var drop: int = 0
	var hidden := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0))
	for i in range(N - 1):
		var a: Vector3 = _way[i]
		var b: Vector3 = _way[i + 1]
		var r: float = Mesh_of.thick(float(i) / 63.0)
		if (a.y > 0.0) != (b.y > 0.0) and slot < _foam.instance_count:
			var p: Vector3 = a.lerp(b, a.y / (a.y - b.y))
			var flat: Vector3 = ((b - a) * Vector3(1, 0, 1)).normalized()
			_foam.set_instance_transform(slot, Transform3D(Basis(flat * r * 9.5, Vector3.UP, flat.cross(Vector3.UP) * -r * 7.0), Vector3(p.x, 0.02 + 0.01 * float(slot), p.z)))
			_foam.set_instance_custom_data(slot, Color(1.0, fposmod(float(slot) * 0.37, 1.0), 0.0, 0.0))
			slot += 1
		if a.y > r * 0.6 and a.y < 30.0 and drop < _fall.instance_count: # it streams most right above the water, and where it comes up more than where it goes in
			var up_now: bool = a.y > b.y
			var k: float = (1.0 - a.y / 30.0) * (1.0 if up_now else 0.45)
			var face_to: Vector3 = ((world.life.lens - a) * Vector3(1, 0, 1)).normalized()
			var right: Vector3 = Vector3.UP.cross(face_to)
			var from: float = a.y - r * 0.55
			if from > 1.0:
				_fall.set_instance_transform(drop, Transform3D(Basis(right * r * 1.7, Vector3.UP * from, face_to), Vector3(a.x, from, a.z) + face_to * r * 0.5))
				_fall.set_instance_custom_data(drop, Color(k, fposmod(float(i) * 0.618, 1.0), 1.0, from))
				drop += 1
	var up_head: bool = _way[0].y > 0.0
	if up_head == _under:
		_under = not up_head
		world.sound.one("splash", _way[0], 2.0, 60.0, 0.45)
	for i in range(slot, _foam.instance_count):
		_foam.set_instance_transform(i, hidden)
	for i in range(drop, _fall.instance_count):
		_fall.set_instance_transform(i, hidden)
