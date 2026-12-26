extends Node3D

# TARGET tier: what a heavy blow breaks stays broken. Floor slabs are cut beforehand into uneven pieces that fit together; a blow lifts them out of the
# floor, they fall, bounce once or twice, lie down flat and stay until the round ends. No bodies, no colliders: nothing here can block a fighter, and
# in a match each phone draws its own (only the picture, never the fight).

const SHADER: String = """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"
global uniform vec3 anime_key_dir;
// Broken stone: nearly black, rough with ink strokes, and light only along the broken edges (COLOR.r is 1 on an edge, 0 in the middle of a face).
uniform vec3 face : source_color = vec3(0.135, 0.086, 0.090);
uniform vec3 side : source_color = vec3(0.062, 0.038, 0.046);
uniform vec3 ink : source_color = vec3(0.008, 0.005, 0.008);
uniform vec3 rim : source_color = vec3(1.0, 0.36, 0.14);
varying flat vec3 v_n;
varying vec3 v_local;
varying float v_edge;
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	v_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_local = VERTEX;
	v_edge = COLOR.r;
}
void fragment() {
	float l = dot(v_n, normalize(anime_key_dir));
	vec3 c = l > 0.35 ? face : (l > -0.1 ? mix(face, side, 0.6) : side);
	vec2 q = abs(NORMAL.y) > 0.7 ? v_local.xz : vec2(v_local.x + v_local.z, v_local.y * 1.6);
	float pit = n2(q * 21.0) * 0.6 + n2(q * 47.0) * 0.4;
	c = mix(c, ink, step(0.60, pit) * 0.85);                                     // pits
	c = mix(c, face * 1.7, step(pit, 0.24) * step(0.1, l));                      // a few worn grains
	c = mix(c, ink, step(0.94, n2(vec2(q.x * 3.0 + q.y * 9.0, q.y * 1.5)))); // cracks
	// Light sits on the edge only, broken where the stone is chipped, and only on edges that look up or toward the light behind.
	vec3 vn = normalize((VIEW_MATRIX * vec4(v_n, 0.0)).xyz);
	float seen = max(step(0.25, dot(vn, normalize(vec3(-0.45, 0.62, -0.62)))), step(0.55, v_n.y));
	float line = step(0.935 + 0.05 * n2(q * 9.0), v_edge) * step(0.30, n2(q * 5.0 + 3.0));
	c = mix(c, rim * 1.5, line * seen);
	ALBEDO = GRADE_VIEW(c);
}
"""
const PATTERNS: int = 3
const PIECES: int = 15
const MAX_PIECES: int = 180 # the oldest slab goes first
const GRAVITY: float = 24.0

class Piece extends RefCounted:
	var node: MeshInstance3D
	var vel: Vector3
	var spin: Vector3
	var floor_y: float
	var rest_h: float
	var bounces: int = 0
	var lying: bool = false
	var settle: float = 0.0
	var flat_from: Quaternion
	var flat_to: Quaternion

var live: Array[Piece] = []
var _cuts: Array = []   # pattern -> [{"mesh", "at", "h"}]
var _mat: ShaderMaterial = null
var _next: int = 0
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	name = "TargetDebris"
	top_level = true
	add_to_group("made_late")
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = SHADER
	_rng.seed = 60606
	for _p in range(PATTERNS):
		_cuts.append(_cut_slab())

# For the warm-up behind the curtain: one stone.
func warm_meshes() -> Array[MeshInstance3D]:
	var n := MeshInstance3D.new()
	n.mesh = ((_cuts[0] as Array)[0] as Dictionary)["mesh"]
	n.material_override = _mat
	return [n]

# A round slab of 1.5 m cut by the bisectors between scattered points: uneven pieces, small near the blow, large outside.
func _cut_slab() -> Array:
	var seeds: Array[Vector2] = []
	for i in range(PIECES):
		var r: float = 1.45 * pow(float(i + 1) / float(PIECES), 0.7)
		seeds.append(Vector2.from_angle(float(i) * 2.39996 + _rng.randf_range(-0.4, 0.4)) * r)
	var out: Array = []
	for i in range(PIECES):
		var poly := PackedVector2Array()
		for k in range(14):
			poly.append(Vector2.from_angle(TAU * float(k) / 14.0) * _rng.randf_range(1.45, 1.75))
		for j in range(PIECES):
			if j != i and not poly.is_empty():
				poly = _half(poly, (seeds[i] + seeds[j]) * 0.5, (seeds[i] - seeds[j]).normalized())
		if poly.size() < 3:
			continue
		var mid := Vector2.ZERO
		for p in poly:
			mid += p
		mid /= float(poly.size())
		var thick: float = _rng.randf_range(0.20, 0.40)
		out.append({"mesh": _prism(poly, mid, thick), "at": Vector3(mid.x, 0.0, mid.y), "h": thick * 0.5})
	return out

static func _half(poly: PackedVector2Array, on: Vector2, keep: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var da: float = (a - on).dot(keep)
		var db: float = (b - on).dot(keep)
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out

# Broken stone: a rough upper face, sides that bulge and break back twice, a smaller lower face shifted aside, so nothing is upright or flat.
func _prism(poly: PackedVector2Array, mid: Vector2, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# Long straight cuts are broken once more, a little out of line.
	var rim: Array[Vector2] = []
	for i in range(poly.size()):
		var a: Vector2 = poly[i] - mid
		var b: Vector2 = poly[(i + 1) % poly.size()] - mid
		rim.append(a)
		if a.distance_to(b) > 0.22:
			rim.append(a.lerp(b, _rng.randf_range(0.35, 0.65)) * _rng.randf_range(0.86, 0.99))
	var n: int = rim.size()
	var rings: Array = [[], [], [], []]
	var slip := Vector2(_rng.randf_range(-0.06, 0.06), _rng.randf_range(-0.06, 0.06))
	for q in rim:
		var r: float = q.length()
		(rings[0] as Array).append(Vector3(q.x * 0.93, thick * 0.5 + _rng.randf_range(-0.10, 0.03) * thick, q.y * 0.93))
		(rings[1] as Array).append(Vector3(q.x, thick * _rng.randf_range(0.18, 0.34), q.y))
		var m: Vector2 = q * _rng.randf_range(0.80, 0.98) + slip * 0.5
		(rings[2] as Array).append(Vector3(m.x, -thick * _rng.randf_range(0.02, 0.22), m.y))
		var s: Vector2 = q * _rng.randf_range(0.42, 0.74) + slip * minf(1.0, r * 3.0)
		(rings[3] as Array).append(Vector3(s.x, -thick * 0.5 + _rng.randf_range(0.0, thick * 0.22), s.y))
	var top := Vector3(0.0, thick * _rng.randf_range(0.40, 0.56), 0.0)
	var low := Vector3(slip.x, -thick * 0.5, slip.y)
	for i in range(n):
		var j: int = (i + 1) % n
		for v in [[top, 0.0], [rings[0][i], 1.0], [rings[0][j], 1.0], [low, 0.0], [rings[3][j], 0.6], [rings[3][i], 0.6]]:
			st.set_color(Color(v[1], 0.0, 0.0))
			st.add_vertex(v[0])
		for k in range(3):
			var hi: float = [1.0, 1.0, 0.0][k]
			var lo: float = [0.55, 0.0, 0.0][k]
			for v in [[rings[k][i], hi], [rings[k + 1][i], lo], [rings[k][j], hi], [rings[k][j], hi], [rings[k + 1][i], lo], [rings[k + 1][j], lo]]:
				st.set_color(Color(v[1], 0.0, 0.0))
				st.add_vertex(v[0])
	st.generate_normals()
	return st.commit()

# size < 1: a blow that is no heavy one breaks fewer and smaller pieces. What lies between the lens and the fighters stays low: stone never hides them.
func burst(at: Vector3, away: Vector3, power: float, size: float = 1.0) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var to_lens: Vector3 = ((cam.global_position - at) * Vector3(1.0, 0.0, 1.0)).normalized() if cam != null else Vector3.ZERO
	var cut: Array = _cuts[_next % PATTERNS]
	_next += 1
	var turn := Basis(Vector3.UP, _rng.randf() * TAU)
	for k in range(cut.size()):
		if size < 0.95 and k % 2 == 1:
			continue
		var c: Dictionary = cut[k]
		while live.size() >= MAX_PIECES:
			(live.pop_front() as Piece).node.queue_free()
		var p := Piece.new()
		p.node = MeshInstance3D.new()
		p.node.mesh = c["mesh"]
		p.node.material_override = _mat
		p.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p.node)
		var off: Vector3 = turn * (c["at"] as Vector3)
		var before: float = maxf(0.0, off.normalized().dot(to_lens)) # 1 = right before the lens
		var small: float = lerpf(0.55, 1.0, clampf(size, 0.0, 1.0)) * (1.0 - 0.35 * before)
		p.node.global_transform = Transform3D(turn.scaled(Vector3.ONE * small), at + off + Vector3.UP * 0.02)
		p.floor_y = at.y
		p.rest_h = float(c["h"]) * 0.45 * small # half sunk into the floor they came from, so nobody seems to wade
		var near: float = 1.0 - clampf(off.length() / 1.6, 0.0, 1.0)
		p.vel = (off.normalized() * _rng.randf_range(0.8, 2.6) + away * _rng.randf_range(0.6, 3.2) * near) * power + Vector3.UP * (_rng.randf_range(1.6, 3.4) + near * _rng.randf_range(2.0, 5.5)) * power * (1.0 - 0.72 * before) * lerpf(0.7, 1.0, size)
		p.spin = Vector3(_rng.randf_range(-7.0, 7.0), _rng.randf_range(-3.0, 3.0), _rng.randf_range(-7.0, 7.0)) * (0.35 + near)
		live.append(p)

# One loose stone for others to move (a charging ki blast lifts them); let_fall gives it back to gravity and it stays like the rest.
func chip(at: Vector3, size: float) -> MeshInstance3D:
	var cut: Array = _cuts[_rng.randi() % PATTERNS]
	var n := MeshInstance3D.new()
	n.mesh = (cut[_rng.randi() % cut.size()] as Dictionary)["mesh"]
	n.material_override = _mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	n.scale = Vector3.ONE * size
	n.global_position = at
	n.quaternion = Quaternion(Vector3(_rng.randf_range(-1.0, 1.0), 1.0, _rng.randf_range(-1.0, 1.0)).normalized(), _rng.randf() * TAU)
	return n

func let_fall(n: MeshInstance3D, floor_y: float) -> void:
	var p := Piece.new()
	p.node = n
	p.floor_y = floor_y
	p.rest_h = 0.02
	p.vel = Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(0.0, 1.4), _rng.randf_range(-1.2, 1.2))
	p.spin = Vector3(_rng.randf_range(-5.0, 5.0), 0.0, _rng.randf_range(-5.0, 5.0))
	live.append(p)
	while live.size() > MAX_PIECES:
		(live.pop_front() as Piece).node.queue_free()

func clear() -> void:
	for p in live:
		p.node.queue_free()
	live.clear()

func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	for p in live:
		if p.settle >= 1.0:
			continue
		var n: MeshInstance3D = p.node
		if p.lying:
			p.settle = minf(1.0, p.settle + dt * 6.0)
			n.quaternion = p.flat_from.slerp(p.flat_to, smoothstep(0.0, 1.0, p.settle))
			n.global_position.y = move_toward(n.global_position.y, p.floor_y + p.rest_h, dt * 1.2)
			continue
		p.vel.y -= GRAVITY * dt
		n.global_position += p.vel * dt
		if p.spin.length_squared() > 0.0001:
			n.quaternion = (Quaternion(p.spin.normalized(), p.spin.length() * dt) * n.quaternion).normalized()
		if n.global_position.y <= p.floor_y + p.rest_h and p.vel.y < 0.0:
			n.global_position.y = p.floor_y + p.rest_h
			p.bounces += 1
			p.vel = Vector3(p.vel.x * 0.5, -p.vel.y * 0.28, p.vel.z * 0.5)
			p.spin *= 0.5
			if p.bounces >= 3 or p.vel.length() < 1.1:
				p.lying = true
				# Down on the side that is nearest anyway: upright or upside down, a little crooked.
				var up: Vector3 = n.basis.orthonormalized().y
				var goal: Vector3 = (Vector3.UP if up.y >= 0.0 else Vector3.DOWN) + Vector3(_rng.randf_range(-0.12, 0.12), 0.0, _rng.randf_range(-0.12, 0.12))
				p.flat_from = n.quaternion
				p.flat_to = (Quaternion(up, goal.normalized()) * n.quaternion).normalized()
