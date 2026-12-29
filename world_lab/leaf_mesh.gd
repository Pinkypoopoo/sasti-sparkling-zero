extends RefCounted

# The meadow itself: tufts of blades (grass.gdshader) in squares that all share the same few buffers and go along with the lens (world.gd, travel),
# so a square kilometre of grass costs less than a megabyte. Three rings round the lens: every blade, half of them, wide far ones.
const RINGS: Array[Dictionary] = [
	{"cell": 8.0, "tufts": 1700, "blades": 10, "bits": 5, "from": 9.0, "to": 17.0, "in0": 0.0, "in1": 0.0, "w": 0.0165, "reach": 0.15},
	{"cell": 8.0, "tufts": 760, "blades": 7, "bits": 2, "from": 30.0, "to": 48.0, "in0": 7.0, "in1": 13.0, "w": 0.030, "reach": 0.20},
	{"cell": 16.0, "tufts": 840, "blades": 7, "bits": 1, "from": 88.0, "to": 118.0, "in0": 26.0, "in1": 42.0, "w": 0.085, "reach": 0.50}]
# For a phone: a twentieth of the triangles. The blades are wider, so the meadow is as full.
const LIGHT_RINGS: Array[Dictionary] = [
	{"cell": 8.0, "tufts": 420, "blades": 7, "bits": 2, "from": 5.0, "to": 11.0, "in0": 0.0, "in1": 0.0, "w": 0.026, "reach": 0.20},
	{"cell": 8.0, "tufts": 190, "blades": 6, "bits": 1, "from": 17.0, "to": 28.0, "in0": 4.5, "in1": 9.0, "w": 0.062, "reach": 0.32},
	{"cell": 16.0, "tufts": 200, "blades": 6, "bits": 1, "from": 48.0, "to": 66.0, "in0": 16.0, "in1": 25.0, "w": 0.150, "reach": 0.70}]

static func tuft(blades: int, bits: int, reach: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for b in range(blades):
		var a: float = rng.randf() * TAU
		var foot := Vector3(cos(a), 0, sin(a)) * reach * sqrt(rng.randf())
		var turn: float = rng.randf() * PI
		var side := Vector3(cos(turn), 0, sin(turn))
		var id: float = (float(b) + rng.randf()) / float(blades)
		var at: int = v.size()
		for k in range(bits + 1):
			var s: float = float(k) / float(bits)
			for q in ([-1.0, 1.0] if k < bits else [0.0]):
				v.append(foot)
				n.append(side)
				uv.append(Vector2(q, s))
				uv2.append(Vector2(id, a))
			if k > 0:
				var p: int = at + k * 2 - 2
				idx.append_array([p, p + 1, p + 2])
				if k < bits:
					idx.append_array([p + 1, p + 3, p + 2])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

static func field(r: Dictionary, rng: RandomNumberGenerator) -> MultiMesh:
	var side: float = r["cell"]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft(r["blades"], r["bits"], r["reach"], rng)
	mm.instance_count = r["tufts"]
	for i in range(mm.instance_count):
		# an even scatter without a pattern
		var p := Vector2(fposmod(float(i) * 0.7548776662, 1.0), fposmod(float(i) * 0.5698402910, 1.0))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3((p.x - 0.5) * side, 0.0, (p.y - 0.5) * side)))
	return mm
