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

var _quiet: bool = false           # true while something is thought out that must not stand there (_strewn)

func box(t: Transform3D, size: Vector3) -> void:
	if _quiet:
		return
	world.bodies.append({"t": t.orthonormalized(), "box": size * t.basis.get_scale()})

func stone(t: Transform3D, m: Ink, key: String) -> void: # a body with the very shape of the picture; the same key shares one shape
	world.bodies.append({"t": t.orthonormalized(), "mesh": m, "key": key, "scale": t.basis.get_scale().x, "box": Vector3.ONE * 9.0 * t.basis.get_scale().x})

func pillar(key: String, p: Vector2, high: float, r: float, turn: float, swap: String = "") -> int:
	if _quiet:
		return -1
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
	_belfry()
	_wheel()
	_towers()
	_rim()
	_strewn()
	_bones()
	_swords()
	_stair()
	_round()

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
	var burning: ShaderMaterial = world.mat("stone")
	for kv in [["lit_tone", 4.9], ["dark_tone", 4.4], ["moss", 0.0], ["courses", 0.0], ["back_light", 0.0]]:
		burning.set_shader_parameter(kv[0], kv[1])
	yard.define("glow", cube, cube, "big", burning, false)
	_figure = kit.figure(26.0, false, 48)[0]
	yard.define("guard", _figure, kit.figure(26.0, false, 18)[0], "big", world.carved)
	yard.define("guard_worn", kit.figure(26.0, true, 48)[0], kit.figure(26.0, true, 18)[0], "big", world.carved)
	var hood: Ink = kit.figure(26.0, true, 48)[1]
	yard.define("hood", hood, hood, "big", world.void_mat, false)
	yard.define("link_big", kit.link(13.0, 7.4, 2.0), kit.far_link(13.0, 7.4, 2.0), "big", world.iron)
	yard.define("yoke", kit.yoke(4.2), kit.yoke(4.2), "big", world.iron)
	for i in range(3):
		yard.define("tree%d" % i, kit.tree(9.0 + 4.0 * float(i)), kit.tree(9.0 + 4.0 * float(i), 2), "small", world.void_mat)
	for i in range(4):
		yard.define("grave%d" % i, kit.grave(i), null, "tiny", world.carved)
	for i in range(3):
		yard.define("rock%d" % i, kit.rock(Vector3(1.0, 0.7, 0.8)), null, "tiny", world.carved)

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
		for s: float in [-1.0, 1.0]:
			var p: Vector2 = Map.AVENUE + go * (float(i) * 44.0 + 6.0) + side * s * (25.0 + 1.0 * float(i))
			var big: float = 0.78 + 0.10 * float(i) + rng.randf_range(-0.03, 0.03)
			var fell: bool = (i == 2 and s > 0.0) or (i == 5 and s < 0.0)
			var t := Transform3D(Basis(Vector3.UP, facing(-side * s) - 0.5 * s * 0.6 + rng.randf_range(-0.06, 0.06)).scaled_local(Vector3.ONE * big), y(p, 0.7))
			if fell: # one lies on its back in the water, one leans
				t = Transform3D(Basis(Vector3.UP, facing(side * s) + 0.4) * Basis(Vector3.RIGHT, -1.36) * Basis(Vector3.UP, 1.2), y(p + side * s * 15.0, 0.7) + Vector3(0, 4.4, 0)) # on his side, a wing in the air if i == 2 else t * Transform3D(Basis(Vector3.RIGHT, -0.13), Vector3.ZERO)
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
		for s: float in [-1.0, 1.0]:
			box(t * Transform3D(Basis.IDENTITY, Vector3(s * 5.85, 12.0, 0)), Vector3(2.3, 24.0, 4.4))
		if not (i in [5, 8, 16, 18, n - 1]):
			for k in range(3):
				yard.put("arch_top", t * Transform3D(Basis.IDENTITY, Vector3((float(k) - 1.0) * 4.667, 25.0, 0)))

func _put(key: String, t: Transform3D) -> void:
	if not _quiet:
		yard.put(key, t)

func _rubble(p: Vector2, s: float) -> void:
	_put("rock%d" % (rng.randi() % 3), Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.7, rng.randf() * TAU, rng.randf() * 0.7)).scaled_local(Vector3.ONE * s), on(p, -0.18 * s)))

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
	for s: float in [-1.0, 1.0]:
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
		for s: float in [-1.0, 1.0]:
			var t := Transform3D(Basis(Vector3.UP, facing(side) + (PI if s > 0.0 else 0.0)) * Basis(Vector3.UP, -PI * 0.5), y(p + side * s * 8.6, 0.5) + Vector3.UP * 17.0)
			yard.put("vault", t.scaled_local(Vector3(1.43, 1.25, 1.6)))

# The one that fell: he lies where he came down, half in the earth; his sword stands beside him and the red field grew round both.
func _giant() -> void:
	var c: Vector2 = Map.GIANT
	yard.define("giant", kit.figure(118.0, true, 80)[0], kit.figure(118.0, true, 26)[0], "big", world.carved)
	var dark: Ink = kit.figure(118.0, true, 80)[1]
	yard.define("giant_hood", dark, dark, "big", world.void_mat, false)
	var lie := Transform3D(Basis(Vector3.UP, 0.62) * Basis(Vector3.RIGHT, -PI * 0.5 + 0.10) * Basis(Vector3.UP, 0.42), on(c + Vector2(46.0, 60.0), 0.0) + Vector3(0, 7.5, 0))
	yard.put("giant", lie)
	yard.put("giant_hood", lie)
	stone(lie, yard.kinds["giant"]["ink"] if yard.kinds["giant"].has("ink") else kit.figure(118.0, true, 80)[0], "giant")
	yard.define("sword", kit.sword(74.0, true), kit.sword(74.0, false), "big", world.iron)
	var st := Transform3D(Basis(Vector3.UP, -0.55) * Basis(Vector3(0, 0, 1), 0.075) * Basis(Vector3.RIGHT, 0.05), on(c + Vector2(-60.0, 6.0), 7.0))
	yard.put("sword", st)
	world.bodies.append({"t": (st * Transform3D(Basis.IDENTITY, Vector3(0, 28.0, 0))).orthonormalized(), "box": Vector3(6.4, 56.0, 1.6), "of": ["sword"], "of_at": [st]})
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
	for s: float in [-1.0, 1.0]:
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
			box(Transform3D(q, foot + q * corner + Vector3.UP * (up + h * 0.51)), Vector3(k, h * 1.02, k))
		box(Transform3D(b, foot + Vector3.UP * (up + h * 0.5)), Vector3(wide * 0.92, h, wide * 0.92)) # as deep as its windows
		up += h
		box(Transform3D(b, foot + Vector3.UP * up), Vector3(wide * 1.12, 1.2, wide * 1.12))
		yard.put("cube", Transform3D(b.scaled_local(Vector3(wide * 1.12, 1.2, wide * 1.12)), foot + Vector3.UP * (up - 0.6)))
		wide *= 0.84
	if torn:
		for f in range(6):
			var a: float = TAU * float(f) / 6.0
			yard.put("cube", Transform3D(Basis(Vector3.UP, -a).scaled_local(Vector3(wide * 0.14, (high - up) * rng.randf_range(0.25, 0.9), wide * 0.44)), foot + Vector3(cos(a) * wide * 0.44, up - 1.0, sin(a) * wide * 0.44)))
	else:
		yard.put("spire", Transform3D(b.scaled_local(Vector3(wide * 1.15, high - up, wide * 1.15)), foot + Vector3.UP * up))
	world.perch.append(foot + Vector3(0, up + 1.0, wide * 0.5))

func _towers() -> void:
	for t in Map.TOWERS:
		_tower(t[0], t[1], t[2], rng.randf() * PI, rng.randf() < 0.4)

# An island with a bell that still hangs, between two pillars and an arch.
func _bells() -> void:
	var c: Vector2 = Map.BELL_ISLE
	for s: float in [-1.0, 1.0]:
		pillar("pier22", c + Vector2(s * 9.0, 0), 22.0, 1.25, 0.2)
	for s: float in [-1.0, 1.0]:
		var t := Transform3D(Basis(Vector3.UP, 0.0 if s < 0.0 else PI).scaled_local(Vector3(1.5, 1.2, 1.6)), y(c + Vector2(s * 9.0, 0)) + Vector3.UP * 21.9)
		yard.put("vault", t)
	# it hangs by its beam from a block set into the crown of the arch, and two more chains hold the beam from the capitals
	var at := Transform3D(Basis(Vector3.UP, 0.12) * Basis(Vector3.RIGHT, 0.03), y(c) + Vector3.UP * 18.4)
	world.bell(4.2, at, true)
	yard.put("yoke", at)
	var crown: Vector3 = y(c) + Vector3.UP * 30.6
	yard.put("cube", Transform3D(Basis.IDENTITY.scaled(Vector3(2.6, 2.4, 2.8)), crown - Vector3.UP * 0.4))
	hang_chain(at * Vector3(0, 4.2 * 2.30, 0), crown + Vector3.UP * 0.6, 0.0, 0.46)
	for s: float in [-1.0, 1.0]:
		hang_chain(at * Vector3(s * 4.2 * 1.18, 4.2 * 1.74, 0), y(c + Vector2(s * 8.2, 0)) + Vector3.UP * 22.6, 0.25, 0.40)
	world.bells.append(y(c) + Vector3.UP * 20.0)

# The tower the great bell fell from, drowned to its first windows. Its chain still runs from the beam up there down to the bell in front of the nave.
const BELFRY_W: float = 25.0
const BELFRY_UP: float = 60.0      # floor of the open storey

static func belfry_eye(w: Node3D) -> Vector3: # where the chain is made fast: the beam
	return Vector3(Map.BELFRY.x, minf(w.field.at(Map.BELFRY.x, Map.BELFRY.y), 0.4) + BELFRY_UP + 21.0, Map.BELFRY.y)

func _belfry() -> void:
	var foot: Vector3 = y(Map.BELFRY, 0.6)
	var turn: float = facing(Vector2(-1.5, -56.0) - Map.BELFRY)
	var b := Basis(Vector3.UP, turn)
	var w: float = BELFRY_W
	for t in range(2): # two closed storeys
		var up: float = 30.0 * float(t)
		var wide: float = w + 2.4 * (1.0 - float(t))
		yard.put("hollow", Transform3D(b.scaled_local(Vector3(wide * 0.9, 30.0, wide * 0.9)), foot + Vector3.UP * up))
		for f in range(4):
			var q := Basis(Vector3.UP, turn + PI * 0.5 * float(f))
			for i in range(2):
				yard.put("front", Transform3D(q.scaled_local(Vector3(wide / 24.0, 30.0 / 27.0, 1.0)), foot + q * Vector3((float(i) - 0.5) * wide * 0.5, up, wide * 0.5)))
			yard.put("cube", Transform3D(q.scaled_local(Vector3(4.4, 30.6, 4.4)), foot + q * Vector3(wide * 0.5, up, wide * 0.5)))
			for k in range(2):
				yard.put("cube", Transform3D(q.scaled_local(Vector3(3.0, 21.0 - 5.0 * float(k), 3.0 + 2.6 * float(1 - k))), foot + q * Vector3(wide * 0.5 - 0.8, up, wide * 0.5 + 2.6 + 1.6 * float(k))))
				box(Transform3D(q, foot + q * Vector3(wide * 0.5 - 0.8, up + 10.5 - 2.5 * float(k), wide * 0.5 + 2.6 + 1.6 * float(k))), Vector3(3.0, 21.0 - 5.0 * float(k), 3.0 + 2.6 * float(1 - k)))
			box(Transform3D(q, foot + q * Vector3(wide * 0.5, up + 15.3, wide * 0.5)), Vector3(4.4, 30.6, 4.4))
		yard.put("cube", Transform3D(b.scaled_local(Vector3(wide * 1.12, 1.6, wide * 1.12)), foot + Vector3.UP * (up + 29.4)))
		box(Transform3D(b, foot + Vector3.UP * (up + 15.0)), Vector3(wide * 0.94, 30.0, wide * 0.94))
		box(Transform3D(b, foot + Vector3.UP * (up + 30.2)), Vector3(wide * 1.12, 1.6, wide * 1.12))
	var floor_at: Vector3 = foot + Vector3.UP * BELFRY_UP
	for f in range(4): # the open storey: four corners, an arch on every side, one corner has gone
		var q := Basis(Vector3.UP, turn + PI * 0.5 * float(f))
		var gone: bool = f == 2
		yard.put("cube", Transform3D(q.scaled_local(Vector3(5.0, 13.0 if gone else 34.0, 5.0)), floor_at + q * Vector3(w * 0.5 - 1.6, 0, w * 0.5 - 1.6)))
		box(Transform3D(q, floor_at + q * Vector3(w * 0.5 - 1.6, 6.5 if gone else 17.0, w * 0.5 - 1.6)), Vector3(5.0, 13.0 if gone else 34.0, 5.0))
		if not gone:
			yard.put("pin_big", Transform3D(q.scaled_local(Vector3(1.5, 1.6, 1.5)), floor_at + q * Vector3(w * 0.5 - 1.6, 34.0, w * 0.5 - 1.6)))
			yard.put("spire", Transform3D(q.scaled_local(Vector3(4.6, 20.0, 4.6)), floor_at + q * Vector3(w * 0.5 - 1.6, 34.0, w * 0.5 - 1.6)))
		if f in [0, 3]:
			for s: float in [-1.0, 1.0]:
				yard.put("vault", Transform3D((q * Basis(Vector3.UP, 0.0 if s < 0.0 else PI)).scaled_local(Vector3(w * 0.80 / 12.0, 1.35, 1.9)), floor_at + q * Vector3(s * w * 0.40, 21.0, w * 0.5 - 1.6)))
			yard.put("cube", Transform3D(q.scaled_local(Vector3(w * 0.98, 2.2, 5.4)), floor_at + q * Vector3(0, 32.6, w * 0.5 - 1.6)))
	for e in [[0, 0.25, 9.0], [3, -0.25, 39.0]]: # somebody keeps a light in there
		var q := Basis(Vector3.UP, turn + PI * 0.5 * float(e[0]))
		yard.put("glow", Transform3D(q.scaled_local(Vector3(5.6, 13.0, 0.4)), foot + q * Vector3(float(e[1]) * w, e[2], w * 0.5 - 0.7)))
	# the beam across it, propped, with the ring the chain goes through
	var eye: Vector3 = belfry_eye(world)
	yard.put("cube", Transform3D(b.scaled_local(Vector3(w * 1.02, 3.0, 3.4)), eye + Vector3.UP * 0.6))
	yard.put("cube", Transform3D((b * Basis(Vector3.UP, PI * 0.5)).scaled_local(Vector3(w * 0.98, 2.4, 2.8)), eye + Vector3.UP * 3.4))
	for s: float in [-1.0, 1.0]:
		yard.put("cube", Transform3D((b * Basis(Vector3(0, 0, 1), s * 0.62)).scaled_local(Vector3(1.5, 15.0, 1.5)), floor_at + b * Vector3(s * (w * 0.5 - 2.4), 8.6, 0)))
	hang_chain(eye + b * Vector3(0, 4.4, -2.6), eye + b * Vector3(0, -0.4, 1.0), 0.0, 1.0)
	hang_chain(eye + b * Vector3(-5.0, 2.0, 1.4), floor_at + b * Vector3(-5.4, 0.6, 1.8), 0.0, 0.7) # a loose end
	world.perch.append(eye + Vector3.UP * 5.9)
	world.perch.append(eye + b * Vector3(6.0, 3.7, 0))

func hang_chain(a: Vector3, b: Vector3, sag: float, size: float) -> void:
	var links: Array = []
	world._chain(links, a, b, sag, size)
	for t in links:
		yard.put("link", t)

func _wheel() -> void:
	yard.define("wheel", kit.wheel(19.0, true), kit.wheel(19.0, false), "big", world.iron)
	var t := Transform3D(Basis(Vector3.UP, 0.5), on(Map.WHEEL, 0.0) + Vector3.UP * 7.5)
	yard.put("wheel", t)
	stone(t, kit.wheel(19.0, false), "wheel")
	world.perch.append(t.origin + Vector3.UP * 19.6)

# The great chain hangs round the whole country, just outside the edge, where the sea falls into the abyss. It holds nobody back: solid, one got caught in its links.
func _rim() -> void:
	var r: float = Map.RADIUS + 7.0
	var n: int = 2 * int(PI * r / 9.4)
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		var at := Vector3(sin(a), 0.0, cos(a)) * (Map.RADIUS + 4.2)
		if sin(a * 7.0 + 0.6) > 0.86: # here and there it has sunk altogether
			continue
		var along := Vector3(cos(a), rng.randf_range(-0.07, 0.07), -sin(a)).normalized()
		var flat: Vector3 = along.cross(Vector3.UP).normalized().rotated(along, (0.1 if i % 2 == 0 else 1.2) + rng.randf_range(-0.2, 0.2))
		at.y = -0.7 + 1.1 * sin(a * 19.0) + rng.randf_range(-0.3, 0.3)
		var t := Transform3D(Basis(flat, along, flat.cross(along)), at)
		yard.put("link_big", t)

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
			_quiet = Map.later(p) < 5.0
			var h: float = world.field.at(p.x, p.y)
			var z: float = zone.get_noise_2dv(p)
			var k: float = rng.randf()
			if h < -0.10: # out in the water: seldom a stump, a stone, a dead tree
				if k < 0.045:
					pillar(["stump4", "stump8", "stump12"][rng.randi() % 3], p, 6.0, 1.25, rng.randf())
				elif k < 0.10:
					_rubble(p, rng.randf_range(1.0, 2.6))
				elif k < 0.13:
					_put("tree%d" % (rng.randi() % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), on(p, 0.3)))
				continue
			if z > 0.26 and k < 0.62: # a grove
				for q in range(rng.randi_range(1, 2)):
					var at: Vector2 = p + Vector2(rng.randfn(), rng.randfn()) * 5.0
					_put("tree%d" % (rng.randi() % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3.ONE * rng.randf_range(0.8, 1.35)), on(at, 0.2)))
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
					_put("front_low", t)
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
				_put("tree%d" % (rng.randi() % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), on(p, 0.2)))
			elif k < 0.26:
				for q in range(rng.randi_range(1, 3)):
					_grave(p + Vector2(rng.randfn(), rng.randfn()) * 2.5)

	_quiet = false

func _grave(p: Vector2) -> void:
	var kind: int = [0, 0, 1, 1, 2, 3][rng.randi() % 6]
	var t := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.16, 0.16), PI + rng.randf_range(-0.5, 0.5), rng.randf_range(-0.22, 0.22))).scaled_local(Vector3.ONE * rng.randf_range(0.85, 1.35)), on(p, 0.1))
	if _quiet or Map.later(p) < 0.0:
		return
	world.solid({"at": t.origin, "r": 0.8, "high": 2.4 + maxf(t.origin.y, 0.0), "id": yard.put("grave%d" % kind, t), "swap": "", "kind": "grave"})

# An older one of the dragon's kind died here long before the nave was built. One goes in between its ribs.
func _bones() -> void:
	var pale: ShaderMaterial = world.mat("stone")
	for kv in [["lit_tone", 4.75], ["dark_tone", 0.95], ["moss", 0.25], ["courses", 0.0], ["wet_y", 0.02]]:
		pale.set_shader_parameter(kv[0], kv[1])
	var go := Vector3(Map.BONES_WAY.x, 0, Map.BONES_WAY.y).normalized()
	var right: Vector3 = go.cross(Vector3.UP).normalized()
	var b := Basis(right, Vector3.UP, -go) # looks from the tail to the skull along +z
	for k in range(3):
		var whole: float = [1.0, 0.62, 0.30][k]
		yard.define("bone_rib%d" % k, kit.bone_rib(whole, 18), kit.bone_rib(whole, 7), "small", pale)
	yard.define("bone_back", kit.bone_back(true), kit.bone_back(false), "small", pale)
	var head: Array = kit.skull(true)
	yard.define("skull", head[0], kit.skull(false)[0], "big", pale)
	yard.define("skull_dark", head[1], head[1], "big", world.void_mat, false)
	var shape: Ink = kit.bone_rib(1.0, 8)
	var torn: Ink = kit.bone_rib(0.62, 6)
	for i in range(14):
		var d: float = (float(i) - 6.5) * 5.4
		var high: float = lerpf(0.52, 1.0, pow(sin(PI * (float(i) + 1.6) / 16.0), 0.8))
		var foot: Vector3 = on(Map.BONES + Map.BONES_WAY * d, 0.25)
		for s: float in [-1.0, 1.0]:
			var kind: int = 0
			if (i == 4 and s > 0.0) or (i == 11 and s < 0.0):
				kind = 1
			elif i == 9 and s > 0.0:
				kind = 2
			var t := Transform3D(b * Basis(Vector3.UP, (0.0 if s > 0.0 else PI) + rng.randf_range(-0.09, 0.09)) * Basis(Vector3.RIGHT, rng.randf_range(-0.07, 0.07)), foot).scaled_local(Vector3.ONE * high)
			yard.put("bone_rib%d" % kind, t)
			if kind == 0:
				stone(t, shape, "bone_rib")
			elif kind == 1:
				stone(t, torn, "bone_rib_torn")
				var lie := Transform3D(b * Basis(Vector3(0, 0, 1), -s * 1.9) * Basis(Vector3.UP, 0.5), foot + right * s * 13.0 + Vector3.UP * 9.0)
				yard.put("bone_rib1", lie.scaled_local(Vector3.ONE * 0.8))
		var up: Vector3 = foot + Vector3.UP * 15.2 * high
		yard.put("bone_back", Transform3D(b * Basis(Vector3.RIGHT, 0.05 * float(i - 7)), up).scaled_local(Vector3.ONE * lerpf(1.0, 1.55, high)))
		if i in [2, 6, 10]:
			world.perch.append(up + Vector3.UP * 7.0 * high)
	# the neck comes down to the skull, the tail runs out into the grass
	var way := Curve3D.new()
	var first: Vector3 = on(Map.BONES - Map.BONES_WAY * 37.5, 0.0)
	way.add_point(first + Vector3.UP * 8.6, Vector3.ZERO, -go * 9.0 + Vector3.UP * 1.0)
	way.add_point(on(Map.BONES - Map.BONES_WAY * 58.0, 0.0) + Vector3.UP * 3.2 + right * 3.0, go * 8.0 + Vector3.UP * 3.0, -go * 6.0 - Vector3.UP * 1.0)
	way.add_point(on(Map.BONES - Map.BONES_WAY * 70.0, 0.0) + Vector3.UP * 2.6 + right * 5.0, go * 4.0, Vector3.ZERO)
	_spine(way, 3.9, 1.05, 0.85)
	way = Curve3D.new()
	way.add_point(on(Map.BONES + Map.BONES_WAY * 37.5, 0.0) + Vector3.UP * 9.4, Vector3.ZERO, go * 12.0)
	way.add_point(on(Map.BONES + Map.BONES_WAY * 60.0, 0.0) + Vector3.UP * 0.9 - right * 4.0, -go * 9.0 + Vector3.UP * 4.0, go * 9.0)
	way.add_point(on(Map.BONES + Map.BONES_WAY * 82.0, 0.0) + Vector3.UP * 0.3 - right * 17.0, -go * 9.0 + right * 5.0, go * 6.0 - right * 6.0)
	way.add_point(on(Map.BONES + Map.BONES_WAY * 84.0, 0.0) - Vector3.UP * 0.2 - right * 36.0, right * 8.0, Vector3.ZERO)
	_spine(way, 3.7, 1.0, 0.22)
	var at := Transform3D(b * Basis(Vector3.UP, PI + 0.16) * Basis(Vector3(0, 0, 1), 0.10) * Basis(Vector3.RIGHT, 0.02), on(Map.BONES - Map.BONES_WAY * 72.0, 0.0) + right * 5.4 + Vector3.UP * 4.6)
	at.basis = Basis(right, Vector3.UP, go) * Basis(Vector3.UP, -0.16) * Basis(Vector3(0, 0, 1), 0.10)
	yard.put("skull", at)
	yard.put("skull_dark", at)
	stone(at, kit.skull(false)[0], "skull")
	for k in range(4):
		world.perch.append(at * Vector3([-1.5, 1.0, -6.6, 0.4][k], [5.6, 4.2, 14.6, 3.2][k], [-9.0, -12.0, 10.0, -19.0][k]))

func _spine(way: Curve3D, gap: float, from: float, to: float) -> void:
	var long: float = way.get_baked_length()
	var s: float = 0.0
	while s < long:
		var k: float = s / long
		var big: float = lerpf(from, to, k)
		var p: Vector3 = way.sample_baked(s, true)
		var fore: Vector3 = (way.sample_baked(minf(s + 0.8, long), true) - way.sample_baked(maxf(s - 0.8, 0.0), true)).normalized()
		yard.put("bone_back", Transform3D(Basis.looking_at(fore, Vector3.UP) * Basis(Vector3(0, 0, 1), rng.randf_range(-0.12, 0.12)), p).scaled_local(Vector3.ONE * big))
		s += gap * big

# Where the last army laid down its arms: hundreds of blades in the slope, the largest beside whoever led them; he still kneels up there.
func _swords() -> void:
	yard.define("blade", kit.sword(12.0, true), kit.sword(12.0, false), "small", world.iron)
	var top := Vector2(-338.0, 330.0)
	var way: Vector2 = (top - Map.SWORDS).normalized()
	var out := Vector2(-way.y, way.x)
	for i in range(230):
		var k: float = pow(rng.randf(), 0.8)
		var p: Vector2 = Map.SWORDS + way * (k * 84.0 - 12.0) + out * rng.randfn() * (17.0 + 15.0 * k)
		if Map.off_line(p, Map.PATHS[1][1]) < 3.4:
			continue
		var big: float = (0.34 + 0.42 * rng.randf()) if rng.randf() < 0.88 else rng.randf_range(1.0, 2.1)
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(0, 0, 1), rng.randfn() * 0.16) * Basis(Vector3.RIGHT, rng.randfn() * 0.13), on(p, 1.9 * big)).scaled_local(Vector3.ONE * big)
		yard.put("blade", t)
		if big > 0.95:
			box(t * Transform3D(Basis.IDENTITY, Vector3(0, 4.6, 0)), Vector3(1.0, 9.2, 0.34))
			if big > 1.4:
				world.perch.append(t * Vector3(1.4, 9.8, 0))
	var lord := Transform3D(Basis(Vector3.UP, facing(-way)), on(top + way * 4.0, 2.0)).scaled_local(Vector3.ONE * 2.0)
	var black: ShaderMaterial = world.mat("stone") # against the sky he is only a shape
	for kv in [["lit_tone", 1.5], ["dark_tone", 0.45], ["moss", 0.0], ["courses", 0.0]]:
		black.set_shader_parameter(kv[0], kv[1])
	yard.define("lord", kit.figure(26.0, true, 48)[0], kit.figure(26.0, true, 18)[0], "big", black)
	yard.put("lord", lord)
	yard.put("hood", lord)
	stone(lord, _figure, "guard")

# The great stair: three flights out of the lake toward the deep, a gate at the top, and behind it nothing. From up there one looks the dragon in the eye.
func _stair() -> void:
	const WIDE: float = 20.0
	yard.define("stair", kit.stair(WIDE, true), kit.stair(WIDE, false), "big")
	var flat: Vector2 = (Map.DEEP - Map.STAIR).normalized()
	var go := Vector3(flat.x, 0, flat.y)
	var right: Vector3 = go.cross(Vector3.UP).normalized()
	var b := Basis(right, Vector3.UP, -go)      # up the stair is -z, as kit.stair is built
	var at: Vector3 = y(Map.STAIR, 0.25)
	for f in range(3):
		yard.put("stair", Transform3D(b, at))
		var slope: float = atan2(10.0, 16.0)
		var long: float = Vector2(10.0, 16.0).length()
		var tilt: Basis = b * Basis(Vector3.RIGHT, slope)
		var mid: Vector3 = at + go * 8.0 + Vector3.UP * 5.0
		box(Transform3D(tilt, mid - tilt.y * 0.75), Vector3(WIDE, 1.5, long + 0.3))
		for s: float in [-1.0, 1.0]:
			box(Transform3D(tilt, mid + right * s * (WIDE * 0.5 + 0.6) + tilt.y * 0.2), Vector3(1.2, 3.0, long))
			for k in range(2): # what carries it: walls with a passage
				var p: Vector3 = at + go * (5.0 + 8.0 * float(k))
				var under: float = at.y + 10.0 * (5.0 + 8.0 * float(k)) / 16.0 - 1.6
				if under > 3.0:
					var foot: Vector3 = Vector3(p.x, y(Vector2(p.x, p.z), 0.6).y, p.z) + right * s * (WIDE * 0.5 - 1.4)
					yard.put("cube", Transform3D(b.scaled_local(Vector3(2.6, under - foot.y, 3.0)), foot))
		at += go * 16.0 + Vector3.UP * 10.0
		var deep: float = 8.0 if f < 2 else 17.0 # a landing
		yard.put("cube", Transform3D(b.scaled_local(Vector3(WIDE + 4.0, 1.8, deep)), at + go * deep * 0.5 - Vector3.UP * 1.8))
		box(Transform3D(b, at + go * deep * 0.5 - Vector3.UP * 0.9), Vector3(WIDE + 4.0, 1.8, deep))
		for s: float in [-1.0, 1.0]:
			for z: float in ([0.5] if f < 2 else [0.18, 0.80]):
				var p: Vector3 = at + go * deep * float(z) + right * s * (WIDE * 0.5 - 0.2)
				var foot := Vector3(p.x, y(Vector2(p.x, p.z), 0.6).y, p.z)
				yard.put("cube", Transform3D(b.scaled_local(Vector3(4.2, at.y - 1.8 - foot.y, 4.6)), foot))
				yard.put("cube", Transform3D(b.scaled_local(Vector3(5.2, 1.6, 5.6)), Vector3(foot.x, at.y - 4.4, foot.z)))
			if f < 2: # a hooded one on each side of the landing
				var t := Transform3D(b * Basis(Vector3.UP, -s * 0.9), at + go * deep * 0.5 + right * s * (WIDE * 0.5 + 0.2)).scaled_local(Vector3.ONE * 0.40)
				yard.put("guard" if s > 0.0 else "guard_worn", t)
				yard.put("hood", t)
				stone(t, _figure, "guard")
		for s: float in [-1.0, 1.0]: # arches between the piers of flight and landing
			var from: Vector3 = at - go * 11.0 + right * s * (WIDE * 0.5 - 0.2)
			from.y = at.y - 14.0
			if f > 0:
				for h in [0.0, 1.0]:
					yard.put("vault", Transform3D((Basis(go, Vector3.UP, go.cross(Vector3.UP)) * Basis(Vector3.UP, PI * h)).scaled_local(Vector3(1.0, 0.75, 2.0)), from + go * 12.0 * h))
		at += go * deep
	# the gate at the end, and a bell in it
	var gate: Vector3 = at - go * 4.0
	for s: float in [-1.0, 1.0]:
		var p: Vector3 = gate + right * s * 8.6
		yard.put("pier15", Transform3D(b, p - Vector3.UP * 0.1))
		box(Transform3D(b, p + Vector3.UP * 7.5), Vector3(2.6, 15.0, 2.6))
		yard.put("vault", Transform3D((b * Basis(Vector3.UP, 0.0 if s < 0.0 else PI)).scaled_local(Vector3(1.44, 1.1, 1.6)), p + Vector3.UP * 14.9))
		yard.put("pin_big", Transform3D(b.scaled_local(Vector3.ONE * 0.9), p + Vector3.UP * 14.9))
	yard.put("cube", Transform3D(b.scaled_local(Vector3(2.2, 2.0, 2.4)), gate + Vector3.UP * 22.4))
	var bell := Transform3D(b * Basis(Vector3.RIGHT, 0.04), gate + Vector3.UP * 13.6)
	world.bell(2.4, bell, true)
	yard.put("yoke", bell.scaled_local(Vector3.ONE * 2.4 / 4.2))
	hang_chain(bell * Vector3(0, 2.4 * 2.28, 0), gate + Vector3.UP * 23.2, 0.0, 0.34)
	world.bells.append(gate + Vector3.UP * 14.0)
	world.perch.append(gate + Vector3.UP * 24.4)

# The round in the deep (boss.gd): a floor of stone a hand over the water, a ring of blocks, pillars one can hide behind until they are broken, and at its north
# side a crane of two posts with arms far out over the water. What hangs from its chains lies in the deep.
const CRANE_OUT: float = 29.0      # m from the middle to the beam the chains run over
const CRANE_UP: float = 19.0

func _round() -> void:
	var c: Vector2 = Map.ROUND
	var dice := RandomNumberGenerator.new()
	dice.seed = 88
	var n: int = 38
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		var out := Vector2(cos(a), sin(a))
		if absf(angle_difference(a, PI * 0.5)) < 0.16: # the way in
			continue
		var worn: float = dice.randf()
		if worn < 0.10 and absf(angle_difference(a, -PI * 0.5)) > 0.5:
			continue
		var q: Vector2 = c + out * (Map.ROUND_R + 0.2 + 0.35 * dice.randf())
		var size := Vector3(TAU * Map.ROUND_R / float(n) * 0.97, 3.4 + 0.5 * worn, 1.9)
		var t := Transform3D(Basis(Vector3.UP, facing(out)) * Basis(Vector3(0, 0, 1), dice.randf_range(-0.03, 0.03)) * Basis(Vector3.RIGHT, dice.randf_range(0.0, 0.05)), Vector3(q.x, -2.55 - 0.25 * dice.randf(), q.y))
		yard.put("cube", t.scaled_local(size))
	for e in [[0.10, "pier15", 15.0], [0.62, "stump8", 8.0], [1.10, "pier15", 15.0], [2.04, "stump12", 12.0], [2.55, "pier15", 15.0], [3.05, "stump8", 8.0], [3.62, "stump12", 12.0], [5.80, "pier15", 15.0]]:
		var out := Vector2(cos(float(e[0])), sin(float(e[0])))
		pillar(e[1], c + out * 16.6, e[2], 1.25, float(e[0]), "stump4" if e[1] in ["pier15", "stump12"] else "")
	# the crane
	var foot := Vector3(c.x, 0.2, c.y)
	for s: float in [-1.0, 1.0]:
		var p: Vector3 = foot + Vector3(s * 6.2, 0, -18.6)
		yard.put("cube", Transform3D(Basis.IDENTITY.scaled(Vector3(4.2, 3.6, 4.2)), p - Vector3.UP * 0.6))
		yard.put("cube", Transform3D(Basis.IDENTITY.scaled(Vector3(2.8, CRANE_UP + 1.4, 2.8)), p))
		box(Transform3D(Basis.IDENTITY, p + Vector3.UP * 10.0), Vector3(3.4, 20.0, 3.4))
		yard.put("cube", Transform3D(Basis.IDENTITY.scaled(Vector3(2.2, 2.4, 20.0)), p + Vector3(0, CRANE_UP - 0.2, -4.6)))
		yard.put("cube", Transform3D((Basis(Vector3.RIGHT, -0.86)).scaled_local(Vector3(1.6, 13.0, 1.5)), p + Vector3(0, 9.6, -0.4)))
		yard.put("pin_big", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.8), p + Vector3(0, CRANE_UP + 2.1, 0)))
		hang_chain(p + Vector3(0, CRANE_UP + 1.6, 4.8), p + Vector3(-s * 1.4, 0.4, 5.6), 0.0, 0.42) # what holds the arms down
	yard.put("cube", Transform3D(Basis.IDENTITY.scaled(Vector3(16.0, 2.2, 2.4)), foot + Vector3(0, CRANE_UP + 2.0, -CRANE_OUT)))
	yard.put("cube", Transform3D(Basis.IDENTITY.scaled(Vector3(15.0, 1.8, 1.8)), foot + Vector3(0, CRANE_UP + 0.2, -18.6)))
	world.perch.append(foot + Vector3(3.0, CRANE_UP + 4.3, -CRANE_OUT))
