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
var _fall: MultiMesh
var _foam_mat: ShaderMaterial
var _links: Array[MultiMesh] = []
var _links_node: Array[MultiMeshInstance3D] = []
var _chain: Array = []             # three chains of points: [now, before]
var _under: bool = true
var _soak: float = 1.0              # how much water still runs off it
var _still: bool = true
var _look := Vector3.FORWARD
var _said: int = 0
var watched := Vector3.INF          # whom it looks at; INF = the one with the lens
# What its face can do: rows of [s, jaw (rad), lip up, brow down, lids shut, tongue up, head drawn back (m), chin up (rad)]. In between it runs softly; a short step is a snap.
const ACTS: Dictionary = {
	"roar": [[0.0, 0.05, 0.3, 0.4, 0.15, 0.0, 0.0, 0.0], [0.75, 0.10, 0.6, 0.8, 0.30, 0.0, 4.6, 0.20], [0.98, 0.04, 0.9, 1.0, 0.45, 0.1, 5.4, 0.24], [1.10, 0.47, 1.0, 1.0, 0.10, 0.9, -3.8, 0.10], [1.22, 0.41, 1.0, 1.0, 0.20, 1.0, -3.2, 0.02],
		[2.60, 0.38, 1.0, 1.0, 0.25, 0.8, -2.4, -0.06], [3.30, 0.20, 0.8, 0.8, 0.10, 0.3, -0.8, -0.04], [3.62, 0.24, 0.7, 0.7, 0.10, 0.2, -0.4, 0.0], [3.74, 0.02, 0.6, 0.6, 0.0, 0.0, 0.0, 0.0], [4.6, 0.06, 0.2, 0.4, 0.0, 0.0, 0.0, 0.0]],
	"bite": [[0.0, 0.05, 0.6, 1.0, 0.0, 0.0, 0.0, 0.0], [0.70, 0.16, 1.0, 1.0, 0.0, 0.1, 7.0, 0.18], [0.92, 0.50, 1.0, 1.0, 0.1, 0.6, 3.0, 0.10], [1.06, 0.50, 1.0, 1.0, 0.5, 0.6, -5.0, -0.10], [1.12, 0.0, 1.0, 1.0, 0.7, 0.0, -6.0, -0.14], [1.60, 0.03, 0.9, 1.0, 0.2, 0.0, -4.0, -0.05], [2.4, 0.06, 0.3, 0.6, 0.0, 0.0, 0.0, 0.0]],
	"spit": [[0.0, 0.05, 0.4, 0.8, 0.0, 0.0, 0.0, 0.0], [1.00, 0.12, 0.8, 1.0, 0.3, 0.2, 5.0, 0.26], [1.18, 0.34, 1.0, 1.0, 0.2, 0.2, -1.5, 0.0], [3.10, 0.30, 1.0, 1.0, 0.3, 0.2, -1.0, -0.02], [3.50, 0.08, 0.5, 0.7, 0.0, 0.0, 0.0, 0.0], [4.2, 0.06, 0.2, 0.5, 0.0, 0.0, 0.0, 0.0]],
	"hiss": [[0.0, 0.05, 0.4, 0.8, 0.0, 0.0, 0.0, 0.0], [0.6, 0.16, 1.0, 1.0, 0.0, 0.4, 0.0, 0.05], [0.95, 0.20, 1.0, 1.0, 0.2, 0.5, 0.0, 0.0], [1.9, 0.14, 1.0, 1.0, 0.1, 0.3, 0.0, 0.0], [2.9, 0.06, 0.3, 0.6, 0.0, 0.0, 0.0, 0.0]],
	"hurt": [[0.0, 0.10, 0.6, 0.2, 0.2, 0.0, 0.0, 0.0], [0.09, 0.26, 1.0, 0.6, 1.0, 0.5, 4.5, 0.34], [0.55, 0.16, 0.9, 0.9, 0.8, 0.2, 3.0, 0.16], [1.1, 0.05, 0.6, 1.0, 0.1, 0.0, 0.0, 0.0]],
	"yield": [[0.0, 0.10, 0.4, 0.2, 0.2, 0.0, 0.0, 0.0], [0.6, 0.30, 0.6, 0.0, 0.6, 0.3, 2.0, 0.30], [2.2, 0.12, 0.1, 0.0, 0.7, 0.0, 1.0, -0.20], [4.0, 0.03, 0.0, 0.0, 0.55, 0.0, 0.0, -0.42], [7.0, 0.02, 0.0, 0.0, 0.85, 0.0, 0.0, -0.46]],
}
var doing: String = ""             # what its face does now, and for how long already
var doing_t: float = 0.0
var _mood := PackedFloat32Array([0.06, 0.1, 0.3, 0.0, 0.0, 0.0, 0.0])
var _under_mat: Array[ShaderMaterial] = []
var lead: Node = null              # who moves it instead of its own ways (boss.gd): lay(way, dt), head_way, gaze
var bound: bool = true             # the ring round its neck, until somebody takes it off
var _through: Dictionary = {}      # where its body went through the water a moment ago: which piece -> s until the next spray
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
	if world.phone: # a phone can't look through the water by itself: what is under it is laid over the finished water
		for on in [skin, face]:
			var u: ShaderMaterial = world.mat("beast_under")
			u.render_priority = 4
			on.next_pass = u
			_under_mat.append(u)
		_under_mat[0].set_shader_parameter("bends", 1.0)
	for s in _skins():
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
	var stand := QuadMesh.new()
	stand.size = Vector2.ONE
	stand.center_offset = Vector3(0, -0.5, 0)
	for e in [[stand, 26]]:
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
		_fall = mm
	visible = false

func _skins() -> Array[ShaderMaterial]:
	var all: Array[ShaderMaterial] = [skin, face]
	all.append_array(_under_mat)
	return all

func act(what: String) -> void:
	doing = what
	doing_t = 0.0

func _play_face(dt: float, gaze: float) -> void:
	var clock: float = world.clock
	var breath: float = sin(clock * 1.05)
	var blink: float = fposmod(clock, 4.7) # it blinks slowly, sometimes twice
	var shut: float = maxf(1.0 - absf(blink - 0.14) / 0.14, 1.0 - absf(blink - 0.52) / 0.12 if fposmod(clock, 14.1) < 4.7 else 0.0)
	var rest := PackedFloat32Array([0.022 + 0.014 * breath, 0.12 + 0.20 * anger, 0.25 + 0.30 * gaze + 0.4 * anger, clampf(shut, 0.0, 1.0), 0.05, 0.5 * breath, 0.02 * breath])
	if _way[0].y < 7.0: # water runs over its face: it keeps its eyes and its mouth shut
		var k: float = smoothstep(7.0, 2.0, _way[0].y)
		rest[0] = lerpf(rest[0], 0.02, k)
		rest[3] = lerpf(rest[3], 0.92, k)
	if doing != "":
		doing_t += dt
		var rows: Array = ACTS[doing]
		if doing_t >= float(rows[-1][0]):
			doing = ""
		else:
			var i: int = 0
			while doing_t > float(rows[i + 1][0]):
				i += 1
			var k: float = smoothstep(0.0, 1.0, (doing_t - float(rows[i][0])) / (float(rows[i + 1][0]) - float(rows[i][0])))
			for q in range(7):
				rest[q] = lerpf(rows[i][q + 1], rows[i + 1][q + 1], k)
			if doing == "roar" or doing == "spit": # the breath shakes all of it
				var shake: float = smoothstep(1.02, 1.12, doing_t) * (1.0 - smoothstep(2.5, 3.1, doing_t))
				rest[0] += shake * (0.018 * sin(clock * 41.0) + 0.012 * sin(clock * 67.0))
				rest[4] += shake * 0.25 * sin(clock * 33.0)
				rest[6] += shake * 0.010 * sin(clock * 37.0)
	var soft: float = 1.0 - exp(-dt * (26.0 if doing != "" else 7.0))
	for q in range(7):
		_mood[q] = lerpf(_mood[q], rest[q], soft)
	for m in ([face] if _under_mat.is_empty() else [face, _under_mat[1]]):
		m.set_shader_parameter("gape", _mood[0])
		m.set_shader_parameter("snarl", _mood[1])
		m.set_shader_parameter("frown", _mood[2])
		m.set_shader_parameter("lids", _mood[3])
		m.set_shader_parameter("lick", _mood[4])
		m.set_shader_parameter("slit", clampf(0.45 + 0.5 * gaze - 0.5 * _mood[4], 0.0, 1.0))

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
	var flat: Vector2 = (Map.ROUND - Map.DEEP).normalized() # its arches never go through the stone round beside the deep
	var to := Vector3(flat.x, 0, flat.y)
	if to.dot(world.life.lens - Vector3(Map.DEEP.x, 0, Map.DEEP.y)) < 0.0:
		to = -to
	var side: float = 1.0 if _rng.randf() < 0.5 else -1.0
	_lay(DEEP, Vector3(Map.DEEP.x, 0, Map.DEEP.y) - to * 14.0, to.cross(Vector3.UP) * side, to, 0.92)
	deep = true
	_hold = _line.get_closest_offset(Vector3(Map.DEEP.x, 0, Map.DEEP.y) - to * 14.0 + (to.cross(Vector3.UP) * side * float(DEEP[DEEP_HOLD][0]) + to * float(DEEP[DEEP_HOLD][2]) + Vector3.UP * float(DEEP[DEEP_HOLD][1])) * 0.92)
	lasts = 52.0
	t = 0.0
	anger = angry

func _lay(plan: Array, mid: Vector3, down: Vector3, out: Vector3, big: float) -> void:
	_line.clear_points()
	var p: Array[Vector3] = []
	for q in plan:
		p.append(mid + (down * float(q[0]) + out * float(q[2]) + Vector3.UP * float(q[1])) * big)
	for i in range(p.size()):
		var go: Vector3 = (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]) * 0.5
		_line.add_point(p[i], -go / 3.0, go / 3.0)
	_line.bake_interval = 2.0
	_chain.clear()
	_under = true
	_said = 0
	doing = ""
	_through.clear()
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

func led() -> bool:
	return lead != null and lead.moves

func step(dt: float) -> void:
	if led():
		t = -20.0
		visible = not world.drawn_over
		_pose(dt)
		_still = false
		return
	if lead != null and lead.calls(): # it keeps still while somebody is near what it keeps
		t = minf(t, -3.0) if t < 0.0 else t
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
	elif not _still:
		world.sheet_mat.set_shader_parameter("neck", 0)
	_still = not visible

func call_out() -> void: # a giant spell over the water
	if t < -3.0:
		t = -2.5
		anger = 1.0

# Every part of the body where the head was: its head has come so many metres along this way.
func along(line: Curve3D, s: float) -> void:
	var ends: float = line.get_baked_length()
	for i in range(N):
		var o: float = s - 7.0 - float(i) * STEP
		var p: Vector3 = line.sample_baked(clampf(o, 0.0, ends), true)
		if o < 0.0:
			p += Vector3.DOWN * -o * 0.6
		elif o > ends: # and on down, or the whole body would lie on one point
			p += Vector3.DOWN * (o - ends) * 0.6
		_way[i] = p

func _pose(dt: float) -> void:
	var s: float = 0.0 if led() else _gone(t)
	var clock: float = world.clock
	var w: float = waits() if deep else -1.0
	var gaze: float = smoothstep(-0.30, 0.06, w) * (1.0 - smoothstep(0.96, 1.16, w)) if deep else 0.0
	if led():
		lead.lay(_way, dt)
		gaze = lead.gaze
	else:
		along(_line, s)
	for i in range(N):
		var p: Vector3 = _way[i]
		var free: float = clampf(p.y / 20.0, 0.0, 1.0) # it is never quite still
		p += Vector3(sin(clock * 0.9 - float(i) * 0.33), 0.55 * sin(clock * 0.7 - float(i) * 0.27), cos(clock * 0.8 - float(i) * 0.33)) * 1.7 * free
		_way[i] = p if not led() or i > 3 else _way[i]
	for i in range(N):
		var go: Vector3 = (_way[mini(i + 1, N - 1)] - _way[maxi(i - 1, 0)]).normalized()
		var up: Vector3 = Vector3.UP if absf(go.y) < 0.55 else (Vector3.UP.lerp(_lift[i - 1] if i > 0 else Vector3.UP, smoothstep(0.55, 0.9, absf(go.y))))
		up = (up - go * up.dot(go))
		_lift[i] = up.normalized() if up.length() > 0.02 else (_lift[i - 1] if i > 0 else Vector3.RIGHT)
	_foam_mat.set_shader_parameter("clock", clock)
	_soak = 1.0 if _under else maxf(_soak - dt / 7.0, 0.12)
	for m in _skins():
		m.set_shader_parameter("clock", clock)
		m.set_shader_parameter("soak", _soak)
	for m in ([skin] if _under_mat.is_empty() else [skin, _under_mat[0]]):
		m.set_shader_parameter("way", _way)
		m.set_shader_parameter("lift", _lift)
	if deep and w > 0.20 and _said == 0:
		_said = 1
		act("roar")
	if doing == "roar" and _said == 1 and doing_t > 1.0:
		_said = 2
		world.sound.one("stag", _way[0], 4.0, 90.0, 0.34)
		if _way[0].distance_to(world.life.lens) < 260.0:
			world.flock.scare(world.flock.spot, 1.0)
	_play_face(dt, gaze)
	# the head: along the way, but it turns to whoever stands there
	var ahead: Vector3 = (_way[0] - _way[2]).normalized() if not led() or lead.head_way == Vector3.ZERO else lead.head_way
	var to: Vector3 = ((world.life.lens if watched == Vector3.INF else watched) - _way[0]).normalized()
	var angle: float = ahead.angle_to(to)
	var want: Vector3 = ahead.slerp(to, gaze * minf(1.0, 1.35 / maxf(angle, 0.01)) ) if angle > 0.01 and angle < 3.1 else ahead
	want = (want + Vector3(0.05 * sin(clock * 0.6), 0.04 * sin(clock * 0.83), 0.0) * gaze).normalized()
	var up_h: Vector3 = Vector3.UP if absf(want.y) < 0.9 else _lift[0]
	var b := Basis.looking_at(want, up_h)
	b = b * Basis(Vector3(0, 0, 1), 0.16 * sin(clock * 0.45) * gaze)
	b = b * Basis(Vector3.RIGHT, _mood[6] + _mood[0] * 0.42 - (lead.tuck if led() else 0.30 * gaze)) # the skull goes back as well when the jaw goes down
	head.transform = Transform3D(b, _way[0] + want * (0.6 - _mood[5] * 0.55))
	for m in ([face] if _under_mat.is_empty() else [face, _under_mat[1]]):
		m.set_shader_parameter("anger", clampf(maxf(anger, _mood[4]), 0.0, 1.0))
	# its ring and its chains
	var c: int = 4
	var go_c: Vector3 = (_way[c - 1] - _way[c + 1]).normalized()
	var bc := Basis.looking_at(go_c, _lift[c])
	collar.transform = Transform3D(bc.scaled_local(Vector3.ONE * Mesh_of.thick(float(c) / 63.0) / 5.0), _way[c])
	collar.visible = bound and _way[c].y > -4.0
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
			var torn: int = [LINKS, LINKS - 4, LINKS - 2][k] if bound else 0
			var lies := Transform3D(bb if i < torn else Basis.from_scale(Vector3.ONE * 0.001), (p[i] + p[i + 1]) * 0.5)
			for mm in _links:
				mm.set_instance_transform(k * LINKS + i, lies)

# What it does to the water: every place where its body goes through throws rings and foam into the wide waves (ripples.gd), spray stands where it breaks out.
func _water(dt: float) -> void:
	var drop: int = 0
	var hidden := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0))
	var seen: Dictionary = {}
	var balls := PackedVector4Array()
	var waves: Object = world.waves[1] if world.waves.size() > 1 else null
	for i in range(N - 1):
		var a: Vector3 = _way[i]
		var b: Vector3 = _way[i + 1]
		var r: float = Mesh_of.thick(float(i) / 63.0)
		if (a.y > 0.0) != (b.y > 0.0):
			var p: Vector3 = a.lerp(b, a.y / (a.y - b.y))
			var up_now: bool = a.y > b.y # the body goes toward its head
			var key: int = 0
			while seen.has(key):
				key += 1
			seen[key] = true
			var steep: float = clampf(absf((a - b).normalized().y), 0.25, 1.0)
			var on := Vector2(p.x, p.z)
			if waves != null:
				waves.drop(on, on, r * 0.95, (-13.0 if up_now else 15.0) * (0.75 + 0.25 * sin(world.clock * 2.7 + float(key))), 1.0)
			var left: float = float(_through.get(key, 0.0)) - dt
			if left <= 0.0: # a skirt of spray that never stands still
				left = _rng.randf_range(0.20, 0.42)
				var turn: float = _rng.randf() * TAU
				var o := Vector3(cos(turn), 0, sin(turn)) * r * 0.75
				world.spray.crown(Vector3(p.x, 0, p.z) + o, r * _rng.randf_range(0.35, 0.6), r * _rng.randf_range(0.35, 0.75) * steep, _rng.randf_range(0.7, 1.1), 0.5)
				for k in range(3):
					world.spray.drop(Vector3(p.x, r * 0.3, p.z) + o * 1.2, o * _rng.randf_range(0.3, 1.1) + Vector3.UP * _rng.randf_range(4.0, 11.0), _rng.randf_range(0.12, 0.30), 2.0)
			_through[key] = left
		if (i % 4 == 0 or a.y < r * 2.0) and a.y > -r * 0.5 and balls.size() < 10:
			balls.append(Vector4(a.x, a.y, a.z, r * 0.95))
		if a.y > r * 0.6 and a.y < 30.0 and drop < _fall.instance_count: # it streams most right above the water, and where it comes up more than where it goes in
			var rises: bool = a.y > b.y
			var k: float = (1.0 - a.y / 30.0) * (1.0 if rises else 0.45)
			var face_to: Vector3 = ((world.life.lens - a) * Vector3(1, 0, 1)).normalized()
			var right: Vector3 = Vector3.UP.cross(face_to)
			var from: float = a.y - r * 0.55
			if from > 1.0:
				_fall.set_instance_transform(drop, Transform3D(Basis(right * r * 1.7, Vector3.UP * from, face_to), Vector3(a.x, from, a.z) + face_to * r * 0.5))
				_fall.set_instance_custom_data(drop, Color(k, fposmod(float(i) * 0.618, 1.0), 1.0, from))
				drop += 1
	for key in _through.keys():
		if not seen.has(key):
			_through.erase(key)
	var goes: float = _way[0].y - _way[2].y
	var nose: Vector3 = _way[0] + (_way[0] - _way[2]).normalized() * 22.0
	if waves != null and nose.y < 1.0 and nose.y > -16.0 and goes > 0.0: # the water heaves before it comes
		var far: Vector3 = nose + (_way[0] - _way[2]).normalized() * minf(-nose.y * 0.8 + 4.0, 14.0)
		waves.drop(Vector2(far.x, far.z), Vector2(far.x, far.z), 9.5, -30.0 * smoothstep(-16.0, -2.0, nose.y), 0.8 * smoothstep(-8.0, 0.0, nose.y))
	var up_head: bool = nose.y > -1.0
	if up_head == _under:
		_under = not up_head
		world.sound.one("splash", nose, 2.0, 60.0, 0.45)
		var at := Vector3(nose.x, 0.0, nose.z)
		world.spray.burst(at, 5.5 if up_head else 4.0, (_way[0] - _way[2]).normalized() * 12.0)
		world.spray.crown(at, 11.0, 9.0, 1.7, 0.7, 0.10)
		if waves != null:
			waves.drop(Vector2(at.x, at.z), Vector2(at.x, at.z), 12.0, 240.0, 13.0)
	for i in range(drop, _fall.instance_count):
		_fall.set_instance_transform(i, hidden)
	world.sheet_mat.set_shader_parameter("neck", balls.size())
	if not balls.is_empty():
		world.sheet_mat.set_shader_parameter("neck_at", balls)
