extends Node3D

# TARGET tier: what a heavy blow breaks stays broken. Floor slabs are cut beforehand into uneven pieces that fit together; a blow lifts them out of the
# floor, they fall, bounce once or twice, lie down flat and stay until the round ends. No bodies, no colliders: nothing here can block a fighter, and
# in a match each phone draws its own (only the picture, never the fight).

const SHADER: String = """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"
global uniform vec3 anime_key_dir;
uniform vec3 lit : source_color = vec3(0.25, 0.165, 0.155);
uniform vec3 top : source_color = vec3(0.17, 0.11, 0.115);
uniform vec3 dark : source_color = vec3(0.045, 0.026, 0.034);
uniform vec3 rim : source_color = vec3(1.0, 0.34, 0.16);
varying flat vec3 v_n;
varying vec3 v_local;
void vertex() {
	v_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_local = VERTEX;
}
void fragment() {
	float l = dot(v_n, normalize(anime_key_dir));
	vec3 c = l > 0.45 ? lit : (l > 0.05 ? top : dark);
	// Hot light from behind on the faces that look away from the lens.
	vec3 vn = normalize((VIEW_MATRIX * vec4(v_n, 0.0)).xyz);
	c += rim * 1.3 * step(0.62, dot(vn, normalize(vec3(-0.45, 0.62, -0.62))));
	float grit = step(0.93, fract(sin(dot(floor(v_local.xz * 34.0), vec2(12.9898, 78.233))) * 43758.5453));
	c = mix(c, dark, grit * 0.5);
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
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = SHADER
	_rng.seed = 60606
	for _p in range(PATTERNS):
		_cuts.append(_cut_slab())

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
		var thick: float = _rng.randf_range(0.09, 0.22)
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

# Broken stone: the lower face is smaller and shifted, so no side is upright.
func _prism(poly: PackedVector2Array, mid: Vector2, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var n: int = poly.size()
	var up: Array[Vector3] = []
	var low: Array[Vector3] = []
	var slip := Vector2(_rng.randf_range(-0.05, 0.05), _rng.randf_range(-0.05, 0.05))
	for p in poly:
		var q: Vector2 = p - mid
		up.append(Vector3(q.x, thick * 0.5, q.y))
		var s: Vector2 = q * _rng.randf_range(0.55, 0.85) + slip
		low.append(Vector3(s.x, -thick * 0.5 + _rng.randf_range(0.0, thick * 0.25), s.y))
	for i in range(1, n - 1):
		for v in [up[0], up[i], up[i + 1], low[0], low[i + 1], low[i]]:
			st.add_vertex(v)
	for i in range(n):
		var j: int = (i + 1) % n
		for v in [up[i], low[i], up[j], up[j], low[i], low[j]]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func burst(at: Vector3, away: Vector3, power: float) -> void:
	var cut: Array = _cuts[_next % PATTERNS]
	_next += 1
	var turn := Basis(Vector3.UP, _rng.randf() * TAU)
	for c in cut:
		while live.size() >= MAX_PIECES:
			(live.pop_front() as Piece).node.queue_free()
		var p := Piece.new()
		p.node = MeshInstance3D.new()
		p.node.mesh = c["mesh"]
		p.node.material_override = _mat
		p.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p.node)
		var off: Vector3 = turn * (c["at"] as Vector3)
		p.node.global_transform = Transform3D(turn, at + off + Vector3.UP * 0.02)
		p.floor_y = at.y
		p.rest_h = float(c["h"]) * 0.35 # sunk into the floor they came from, so nobody seems to wade
		var near: float = 1.0 - clampf(off.length() / 1.6, 0.0, 1.0)
		p.vel = (off.normalized() * _rng.randf_range(0.8, 2.6) + away * _rng.randf_range(0.6, 3.2) * near) * power + Vector3.UP * (_rng.randf_range(1.6, 3.4) + near * _rng.randf_range(2.0, 5.5)) * power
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
