extends RefCounted

# What stands in the open country round the nave, all from the plan (map.gd) and the parts (kit.gd). Every pillar out here can be brought down and every
# wall can be run along: beside each stone its body is noted in `bodies` (guest.gd makes them real).
const Map := preload("res://world_lab/map.gd")
const Ink := preload("res://world_lab/ink_mesh.gd")
var world: Node3D
var yard: Node3D
var kit: RefCounted
var _figure: Ink
var rng := RandomNumberGenerator.new()

func _init(w: Node3D) -> void:
	world = w
	yard = w.yard
	kit = w.kit
	rng.seed = 2026

func y(p: Vector2, sink: float = 0.15) -> Vector3:
	return Vector3(p.x, minf(world.field.at(p.x, p.y), 0.4) - sink, p.y)

func on(p: Vector2, sink: float = 0.15) -> Vector3: # on hills as well
	return Vector3(p.x, world.field.at(p.x, p.y) - sink, p.y)

static func facing(way: Vector2) -> float: # turns +z to this way
	return atan2(way.x, way.y)

func box(t: Transform3D, size: Vector3) -> void:
	world.bodies.append({"t": t.orthonormalized(), "box": size * t.basis.get_scale()})

func stone(t: Transform3D, m: Ink, key: String) -> void: # a body with the very shape of the picture; the same key shares one shape
	world.bodies.append({"t": t.orthonormalized(), "mesh": m, "key": key, "scale": t.basis.get_scale().x, "box": Vector3.ONE * 9.0 * t.basis.get_scale().x})

func pillar(key: String, p: Vector2, high: float, r: float, turn: float, swap: String = "") -> int:
	var at: Vector3 = y(p)
	var id: int = yard.put(key, Transform3D(Basis(Vector3.UP, turn), at))
	world.solid({"at": at, "r": r + 0.55, "high": high, "id": id, "swap": swap, "kind": "pier"})
	return id

func build() -> void:
	_parts()
	_guards()
	_aqueduct()
	_forest()
	_street()
	_giant()
	_gate()
	_bells()
	_wheel()
	_towers()
	_rim()
	_strewn()

func _parts() -> void:
	for h in [15.0, 22.0]:
		yard.define("pier%d" % h, kit.pier(h, 1.25, false), kit.far_pier(h, 1.25), "small")
	for h in [4.0, 8.0, 12.0]:
		yard.define("stump%d" % h, kit.pier(h, 1.25, true), kit.far_stump(h, 1.25), "small")
	yard.define("vault", kit.rib(12.0, 8.0, 1.0, 1.1), kit.far_rib(12.0, 8.0, 1.0, 1.1), "small")
	yard.define("arch", kit.bay(14.0, 25.0, 4.4, 9.4, 0.12, 13.0, 8.2, 1), kit.far_bay(14.0, 25.0, 4.4, 9.4, 0.12, 13.0, 8.2), "big")
	yard.define("arch_top", kit.bay(4.667, 8.4, 2.8, 2.9, 0.5, 4.2, 2.6, 1), kit.far_bay(4.667, 8.4, 2.8, 2.9, 0.5, 4.2, 2.6), "big")
	yard.define("front", kit.bay(12.0, 27.0, 2.2, 6.0, 5.5, 9.5, 6.6, 3), kit.far_bay(12.0, 27.0, 2.2, 6.0, 5.5, 9.5, 6.6, 3), "big")
	yard.define("front_low", kit.bay(12.0, 17.0, 2.2, 5.0, 0.3, 7.6, 5.0, 1), kit.far_bay(12.0, 17.0, 2.2, 5.0, 0.3, 7.6, 5.0), "big")
	yard.define("slit", kit.bay(6.0, 18.0, 1.8, 2.0, 3.0, 9.0, 3.4, 1), kit.far_bay(6.0, 18.0, 1.8, 2.0, 3.0, 9.0, 3.4), "big")
	yard.define("portal", kit.bay(34.0, 66.0, 7.0, 15.0, 0.2, 27.0, 17.0, 1), kit.far_bay(34.0, 66.0, 7.0, 15.0, 0.2, 27.0, 17.0), "big")
	yard.define("rose", _rose(true), _rose(false), "big")
	yard.define("pin_big", kit.pinnacle(12.0, 2.2), kit.far_pinnacle(12.0, 2.2), "big")
	yard.define("spire", kit.spire(true), kit.spire(false), "big")
	var cube := Ink.new()
	cube.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), Vector3.ONE)
	yard.define("cube", cube, cube, "big")
	yard.define("hollow", cube, cube, "big", world.void_mat)
	_figure = kit.figure(26.0, false, 48)[0]
	yard.define("guard", _figure, kit.figure(26.0, false, 18)[0], "big")
	yard.define("guard_worn", kit.figure(26.0, true, 48)[0], kit.figure(26.0, true, 18)[0], "big")
	var hood: Ink = kit.figure(26.0, true, 48)[1]
	yard.define("hood", hood, hood, "big", world.void_mat, false)
	yard.define("link_big", kit.link(13.0, 7.4, 2.0), kit.far_link(13.0, 7.4, 2.0), "big", world.iron)
	yard.define("bell_small", kit.bell(4.2), kit.far_bell(4.2), "big", world.iron)
	for i in range(3):
		yard.define("tree%d" % i, kit.tree(9.0 + 4.0 * float(i)), kit.tree(9.0 + 4.0 * float(i), 2), "small", world.void_mat)
	for i in range(4):
		yard.define("grave%d" % i, kit.grave(i), null, "tiny")
	for i in range(3):
		yard.define("rock%d" % i, kit.rock(Vector3(1.0, 0.7, 0.8)), null, "tiny")

func _rose(fine: bool) -> Ink: # the round window over the great door
	var m := Ink.new()
	var n: int = 36 if fine else 14
	for big in ([8.0, 5.2, 2.2] if fine else [8.0]):
		var way: Array = []
		for i in range(n + 1):
			var a: float = TAU * float(i) / float(n)
			way.append(Vector3(cos(a), sin(a), 0) * big)
		var w: float = 0.55 if big > 7.0 else 0.28
		m.sweep([Vector2(-w, -w), Vector2(-w, w), Vector2(w, w), Vector2(w, -w)], way, Vector3(0, 0, 1))
	for i in range(12 if fine else 6):
		var a: float = TAU * float(i) / (12.0 if fine else 6.0)
		m.box(Transform3D(Basis(Vector3(0, 0, 1), a), Vector3(cos(a), sin(a), 0) * 5.0), Vector3(5.8, 0.34, 0.4))
	return m

# The way of the guards: hooded ones on both sides, feet in the mirror, larger and larger toward the great moon.
func _guards() -> void:
	var go: Vector2 = Map.MOON_WAY
	var side := Vector2(-go.y, go.x)
	for i in range(8):
		for s in [-1.0, 1.0]:
			var p: Vector2 = Map.AVENUE + go * (float(i) * 44.0 + 6.0) + side * s * (25.0 + 1.0 * float(i))
			var big: float = 0.78 + 0.10 * float(i) + rng.randf_range(-0.03, 0.03)
			var fell: bool = (i == 2 and s > 0.0) or (i == 5 and s < 0.0)
			var t := Transform3D(Basis(Vector3.UP, facing(-side * s) - 0.5 * s * 0.6 + rng.randf_range(-0.06, 0.06)).scaled_local(Vector3.ONE * big), y(p, 0.7))
			if fell: # one lies on its back in the water, one leans
				t = Transform3D(Basis(Vector3.UP, facing(side * s) + 0.4) * Basis(Vector3.RIGHT, -1.42), y(p, 0.7) + Vector3(0, 3.0, 0)) if i == 2 else t * Transform3D(Basis(Vector3.RIGHT, -0.13), Vector3.ZERO)
			yard.put("guard" if rng.randf() < 0.6 else "guard_worn", t)
			yard.put("hood", t)
			stone(t, _figure, "guard")

# Thirty arches wade out of the lake over the reeds; some have fallen.
func _aqueduct() -> void:
	var a: Vector2 = Map.AQUEDUCT[0]
	var way: Vector2 = Map.AQUEDUCT[1] - a
	var n: int = int(way.length() / 14.0)
	var turn: float = atan2(-way.y, way.x)
	for i in range(n):
		var p: Vector2 = a + way.normalized() * (float(i) + 0.5) * 14.0
		var foot: Vector3 = y(p, 0.9)
		var t := Transform3D(Basis(Vector3.UP, turn), foot)
		if i in [6, 7, 17]: # broken: only the stumps between
			if i != 7:
				var e: Vector2 = p + way.normalized() * (-6.0 if i == 6 else 5.0)
				var st := Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(4.2, 9.0 if i == 6 else 14.0, 4.2)), y(e, 0.9))
				yard.put("cube", st)
				box(Transform3D(Basis(Vector3.UP, turn), st.origin + Vector3.UP * 6.0), Vector3(4.2, 16.0, 4.2))
			for k in range(9):
				_rubble(p + Vector2(rng.randfn(), rng.randfn()) * 5.0, rng.randf_range(1.6, 3.6))
			continue
		yard.put("arch", t)
		for s in [-1.0, 1.0]:
			box(t * Transform3D(Basis.IDENTITY, Vector3(s * 5.85, 12.0, 0)), Vector3(2.3, 24.0, 4.4))
		if not (i in [5, 8, 16, 18, n - 1]):
			for k in range(3):
				yard.put("arch_top", t * Transform3D(Basis.IDENTITY, Vector3((float(k) - 1.0) * 4.667, 25.0, 0)))

func _rubble(p: Vector2, s: float) -> void:
	yard.put("rock%d" % (rng.randi() % 3), Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.7, rng.randf() * TAU, rng.randf() * 0.7)).scaled_local(Vector3.ONE * s), on(p, -0.18 * s)))

# A hall without a roof: rows of pillars, twelve metres apart, a few arches still between them.
func _forest() -> void:
	var up: Dictionary = {}
	for j in range(8):
		for i in range(10):
			var p: Vector2 = Map.FOREST + Vector2((float(i) - 4.5) * 12.0, (float(j) - 3.5) * 12.0)
			if (j in [3, 4]) and i in [4, 5, 6]: # a free place in the middle
				continue
			var k: float = rng.randf()
			if k < 0.07:
				for q in range(5):
					_rubble(p + Vector2(rng.randfn(), rng.randfn()) * 3.0, rng.randf_range(0.9, 2.0))
				continue
			var high: bool = absf(float(i) - 4.5) > 3.0 or j < 2
			var key: String = ("pier22" if high else "pier15") if k > 0.30 else ["stump4", "stump8", "stump12"][rng.randi() % 3]
			var tall: float = {"pier22": 22.0, "pier15": 15.0, "stump4": 4.0, "stump8": 8.0, "stump12": 12.0}[key]
			pillar(key, p, tall, 1.25, rng.randf() * 0.4, "stump4" if tall > 10.0 else "")
			if tall > 14.0:
				up[Vector2i(i, j)] = world.solids.size() - 1
	for c in up:
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var other: Vector2i = c + d
			if not up.has(other) or rng.randf() > 0.42:
				continue
			var a: Dictionary = world.solids[up[c]]
			var b: Dictionary = world.solids[up[other]]
			if a["high"] != b["high"]:
				continue
			for e in [[a, b], [b, a]]:
				var from: Vector3 = e[0]["at"] + Vector3.UP * (float(a["high"]) - 0.1)
				var flat: Vector3 = (e[1]["at"] - e[0]["at"]) * Vector3(1, 0, 1)
				var t := Transform3D(Basis(Vector3.UP, atan2(-flat.z, flat.x)), from)
				world.hang(yard.put("vault", t), t, kit.rib_way(12.0, 8.0, 1.0, 5), [up[c], up[other]])

# Two fronts of houses that lost their houses: a street to run along the walls.
func _street() -> void:
	var go: Vector2 = Map.STREET_WAY
	var side := Vector2(-go.y, go.x)
	for s in [-1.0, 1.0]:
		var turn: float = facing(side * -s)
		for i in range(15):
			var p: Vector2 = Map.STREET + go * (float(i) - 7.0) * 12.0 + side * s * 9.5
			var gap: bool = (i == 5 and s > 0.0) or (i == 10 and s < 0.0)
			var low: bool = i in [2, 3, 12] if s > 0.0 else i in [0, 7, 8, 14]
			var t := Transform3D(Basis(Vector3.UP, turn), y(p, 0.5))
			if gap:
				for q in range(8):
					_rubble(p + Vector2(rng.randfn(), rng.randfn()) * 3.5, rng.randf_range(1.2, 2.8))
				continue
			yard.put("front_low" if low else "front", t)
			if low:
				for e in [-1.0, 1.0]:
					box(t * Transform3D(Basis.IDENTITY, Vector3(e * 4.25, 8.5, 0)), Vector3(3.5, 17.0, 2.2))
			else:
				box(t * Transform3D(Basis.IDENTITY, Vector3(0, 13.5, 0)), Vector3(12.0, 27.0, 2.2))
			if i % 2 == 0: # a pier on the outer side, a little spire on it
				var b: Vector2 = p + side * s * 2.6 - go * 6.0
				var high: float = 17.0 if low else 27.0
				yard.put("cube", Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(2.4, high * 0.95, 3.4)), y(b, 0.5)))
				yard.put("pin_big", Transform3D(Basis(Vector3.UP, turn), y(b, 0.5) + Vector3.UP * high * 0.95))
	for i in range(5): # gables across, high over the street
		var p: Vector2 = Map.STREET + go * (float(i) - 2.0) * 36.0
		for s in [-1.0, 1.0]:
			var t := Transform3D(Basis(Vector3.UP, facing(side) + (PI if s > 0.0 else 0.0)) * Basis(Vector3.UP, -PI * 0.5), y(p + side * s * 8.6, 0.5) + Vector3.UP * 17.0)
			yard.put("vault", t.scaled_local(Vector3(1.43, 1.25, 1.6)))

# The one that fell: he lies where he came down, half in the earth; his sword stands beside him and the red field grew round both.
func _giant() -> void:
	var c: Vector2 = Map.GIANT
	yard.define("giant", kit.figure(118.0, true, 80)[0], kit.figure(118.0, true, 26)[0], "big")
	var dark: Ink = kit.figure(118.0, true, 80)[1]
	yard.define("giant_hood", dark, dark, "big", world.void_mat, false)
	var lie := Transform3D(Basis(Vector3.UP, 0.62) * Basis(Vector3.RIGHT, -PI * 0.5 + 0.10) * Basis(Vector3.UP, 0.42), on(c + Vector2(46.0, 60.0), 0.0) + Vector3(0, 7.5, 0))
	yard.put("giant", lie)
	yard.put("giant_hood", lie)
	stone(lie, yard.kinds["giant"]["ink"] if yard.kinds["giant"].has("ink") else kit.figure(118.0, true, 80)[0], "giant")
	yard.define("sword", kit.sword(74.0, true), kit.sword(74.0, false), "big", world.iron)
	var st := Transform3D(Basis(Vector3.UP, -0.55) * Basis(Vector3(0, 0, 1), 0.075) * Basis(Vector3.RIGHT, 0.05), on(c + Vector2(-60.0, 6.0), 7.0))
	yard.put("sword", st)
	box(st * Transform3D(Basis.IDENTITY, Vector3(0, 28.0, 0)), Vector3(6.4, 56.0, 1.6))
	world.perch.append(st * Vector3(9.0, 60.5, 0))
	world.perch.append(st * Vector3(-9.0, 60.5, 0))
	for i in range(26): # what he threw up when he hit the ground
		var a: float = rng.randf() * TAU
		_rubble(c + Vector2(cos(a), sin(a)) * rng.randf_range(24.0, 60.0), rng.randf_range(0.8, 3.4))

# The great door in the south: through it one sees the nave, the lake and the moon in one line.
func _gate() -> void:
	var c: Vector2 = Map.GATE
	var turn: float = PI # it looks north, at the nave
	var b := Basis(Vector3.UP, turn)
	var mid: Vector3 = on(c, 0.6)
	yard.put("portal", Transform3D(b, mid))
	yard.put("rose", Transform3D(b, mid + Vector3(0, 53.0, 0) + b * Vector3(0, 0, 3.4)))
	for s in [-1.0, 1.0]:
		box(Transform3D(b, mid + b * Vector3(s * 12.25, 20.0, 0)), Vector3(9.5, 40.0, 7.0))
		for k in range(2):
			var t := Transform3D(b.scaled_local(Vector3(1.0, 1.35 - 0.35 * float(k), 1.6)), mid + b * Vector3(s * (23.0 + 12.0 * float(k)), 0, 0.8))
			yard.put("front", t)
			box(Transform3D(b, t.origin + Vector3.UP * 14.0), Vector3(12.0, 28.0, 3.4))
			yard.put("pin_big", Transform3D(b, t.origin + Vector3(0, 27.0 * (1.35 - 0.35 * float(k)), 0) + b * Vector3(s * 5.0, 0, 0)))
		_tower(c + Vector2(s * 50.0, 3.0), 15.0, 104.0 if s > 0.0 else 78.0, turn, s < 0.0)
	for k in range(3):
		yard.put("cube", Transform3D(b.scaled_local(Vector3(34.0 - 6.0 * float(k), 3.0, 7.4 - 1.4 * float(k))), mid + Vector3.UP * (66.0 + 3.0 * float(k))))
	yard.put("spire", Transform3D(b.scaled_local(Vector3(9.0, 34.0, 6.0)), mid + Vector3.UP * 75.0))

# A tower of four walls that get narrower, dark inside, little spires at the corners.
func _tower(p: Vector2, w: float, high: float, turn: float, torn: bool) -> void:
	var foot: Vector3 = on(p, 1.2)
	var b := Basis(Vector3.UP, turn)
	var up: float = 0.0
	var wide: float = w
	for t in range(3):
		var h: float = high * [0.32, 0.26, 0.16][t]
		yard.put("hollow", Transform3D(b.scaled_local(Vector3(wide * 0.88, h, wide * 0.88)), foot + Vector3.UP * up))
		for f in range(4):
			var q := Basis(Vector3.UP, turn + PI * 0.5 * float(f))
			var n: int = 2 if wide > 9.0 else 1
			for i in range(n):
				var s: float = wide / float(n)
				var kind: String = "front" if t < 2 else "slit"
				var size := Vector2(12.0, 27.0) if t < 2 else Vector2(6.0, 18.0)
				yard.put(kind, Transform3D(q.scaled_local(Vector3(s / size.x, h / size.y, 0.8)), foot + q * Vector3((float(i) + 0.5) * s - wide * 0.5, up, wide * 0.5)))
			var corner := Vector3(wide * 0.5, 0, wide * 0.5)
			var k: float = minf(wide * 0.16, 2.2)
			yard.put("cube", Transform3D(q.scaled_local(Vector3(k, h * 1.02, k)), foot + q * corner + Vector3.UP * up))
			yard.put("pin_big", Transform3D(q.scaled_local(Vector3.ONE * k * 0.42), foot + q * corner + Vector3.UP * (up + h * 1.02)))
		up += h
		yard.put("cube", Transform3D(b.scaled_local(Vector3(wide * 1.12, 1.2, wide * 1.12)), foot + Vector3.UP * (up - 0.6)))
		wide *= 0.84
	if torn:
		for f in range(6):
			var a: float = TAU * float(f) / 6.0
			yard.put("cube", Transform3D(Basis(Vector3.UP, -a).scaled_local(Vector3(wide * 0.14, (high - up) * rng.randf_range(0.25, 0.9), wide * 0.44)), foot + Vector3(cos(a) * wide * 0.44, up - 1.0, sin(a) * wide * 0.44)))
	else:
		yard.put("spire", Transform3D(b.scaled_local(Vector3(wide * 1.15, high - up, wide * 1.15)), foot + Vector3.UP * up))
	box(Transform3D(b, foot + Vector3.UP * 20.0), Vector3(w + 2.1, 40.0, w + 2.1))
	world.perch.append(foot + Vector3(0, up + 1.0, wide * 0.5))

func _towers() -> void:
	for t in Map.TOWERS:
		_tower(t[0], t[1], t[2], rng.randf() * PI, rng.randf() < 0.4)

# An island with a bell that still hangs, between two pillars and an arch.
func _bells() -> void:
	var c: Vector2 = Map.BELL_ISLE
	for s in [-1.0, 1.0]:
		pillar("pier22", c + Vector2(s * 9.0, 0), 22.0, 1.25, 0.2)
	for s in [-1.0, 1.0]:
		var t := Transform3D(Basis(Vector3.UP, 0.0 if s < 0.0 else PI).scaled_local(Vector3(1.5, 1.2, 1.6)), y(c + Vector2(s * 9.0, 0)) + Vector3.UP * 21.9)
		yard.put("vault", t)
	yard.put("bell_small", Transform3D(Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, 0.05), y(c) + Vector3.UP * 19.0))
	world.bells.append(y(c) + Vector3.UP * 20.0)

func _wheel() -> void:
	yard.define("wheel", kit.wheel(19.0, true), kit.wheel(19.0, false), "big", world.iron)
	var t := Transform3D(Basis(Vector3.UP, 0.5), on(Map.WHEEL, 0.0) + Vector3.UP * 7.5)
	yard.put("wheel", t)
	stone(t, kit.wheel(19.0, false), "wheel")
	world.perch.append(t.origin + Vector3.UP * 19.6)

# So far and no farther: the great chain lies round the whole country, half sunk.
func _rim() -> void:
	var r: float = Map.RADIUS + 7.0
	var n: int = 2 * int(PI * r / 9.4)
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		var at := Vector3(sin(a) * r, 0.0, cos(a) * r)
		if sin(a * 7.0 + 0.6) > 0.86: # here and there it has sunk altogether
			continue
		var along := Vector3(cos(a), rng.randf_range(-0.07, 0.07), -sin(a)).normalized()
		var flat: Vector3 = along.cross(Vector3.UP).normalized().rotated(along, (0.1 if i % 2 == 0 else 1.2) + rng.randf_range(-0.2, 0.2))
		at.y = 0.4 + 1.1 * sin(a * 19.0) + rng.randf_range(-0.3, 0.3)
		yard.put("link_big", Transform3D(Basis(flat, along, flat.cross(along)), at))

# Everything between: graves in families, single trees and groves, walls, stumps, stones. Never where something big stands, never on a road.
func _strewn() -> void:
	var zone := FastNoiseLite.new()
	zone.seed = 12
	zone.frequency = 0.012
	var step: float = 23.0
	var n: int = int(Map.RADIUS / step)
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var p := Vector2(float(i) + rng.randf_range(-0.42, 0.42), float(j) + rng.randf_range(-0.42, 0.42)) * step
			if p.length() > Map.RADIUS - 18.0:
				continue
			var room: float = Map.spare(p)
			if room < 5.0:
				continue
			var h: float = world.field.at(p.x, p.y)
			var z: float = zone.get_noise_2dv(p)
			var k: float = rng.randf()
			if h < -0.10: # out in the water: seldom a stump, a stone, a dead tree
				if k < 0.045:
					pillar(["stump4", "stump8", "stump12"][rng.randi() % 3], p, 6.0, 1.25, rng.randf())
				elif k < 0.10:
					_rubble(p, rng.randf_range(1.0, 2.6))
				elif k < 0.13:
					yard.put("tree%d" % (rng.randi() % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), on(p, 0.3)))
				continue
			if z > 0.26 and k < 0.62: # a grove
				for q in range(rng.randi_range(1, 2)):
					var at: Vector2 = p + Vector2(rng.randfn(), rng.randfn()) * 5.0
					yard.put("tree%d" % (rng.randi() % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3.ONE * rng.randf_range(0.8, 1.35)), on(at, 0.2)))
			elif z < -0.22 and k < 0.70: # a field of graves
				for q in range(rng.randi_range(4, 9)):
					var at: Vector2 = p + Vector2(rng.randf_range(-9, 9), rng.randf_range(-9, 9))
					if Map.spare(at) > 0.0 and world.field.at(at.x, at.y) > 0.0:
						_grave(at)
			elif k < 0.05: # what is left of a house
				var turn: float = rng.randf() * PI
				var go := Vector2(cos(turn), -sin(turn))
				for q in range(rng.randi_range(2, 3)):
					var t := Transform3D(Basis(Vector3.UP, turn), on(p + go * 12.0 * float(q), 0.6))
					if Map.spare(p + go * 12.0 * float(q)) < 7.0 or t.origin.y > 2.0:
						continue
					yard.put("front_low", t)
					for e in [-1.0, 1.0]:
						box(t * Transform3D(Basis.IDENTITY, Vector3(e * 4.25, 8.5, 0)), Vector3(3.5, 17.0, 2.2))
			elif k < 0.12:
				if h < 1.0:
					var key: String = ["stump4", "stump8", "stump12", "pier15"][rng.randi() % 4]
					pillar(key, p, {"stump4": 4.0, "stump8": 8.0, "stump12": 12.0, "pier15": 15.0}[key], 1.25, rng.randf(), "stump4" if key in ["stump12", "pier15"] else "")
			elif k < 0.17:
				for q in range(rng.randi_range(2, 5)):
					_rubble(p + Vector2(rng.randfn(), rng.randfn()) * 2.6, pow(rng.randf(), 2.0) * 2.4 + 0.5)
			elif k < 0.20:
				yard.put("tree%d" % (rng.randi() % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), on(p, 0.2)))
			elif k < 0.26:
				for q in range(rng.randi_range(1, 3)):
					_grave(p + Vector2(rng.randfn(), rng.randfn()) * 2.5)

func _grave(p: Vector2) -> void:
	var kind: int = [0, 0, 1, 1, 2, 3][rng.randi() % 6]
	var t := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.16, 0.16), PI + rng.randf_range(-0.5, 0.5), rng.randf_range(-0.22, 0.22))).scaled_local(Vector3.ONE * rng.randf_range(0.85, 1.35)), on(p, 0.1))
	world.solid({"at": t.origin, "r": 0.8, "high": 2.4 + maxf(t.origin.y, 0.0), "id": yard.put("grave%d" % kind, t), "swap": "", "kind": "grave"})
