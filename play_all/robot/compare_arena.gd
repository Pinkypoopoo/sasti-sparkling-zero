# Compares two merged arenas vertex by vertex: the one a phone made itself (files/baked_arena_*.res) with the committed one.
#   godot --headless --path <any project> -s compare_arena.gd -- <phone.res> <data/baked/arena_N.res>
extends SceneTree
func _initialize():
	var a := OS.get_cmdline_user_args()
	var p: ArrayMesh = load(a[0]); var f: ArrayMesh = load(a[1])
	print("PHONE ", a[0].get_file(), " key ", p.get_meta("bake_key"), " shadows ", p.get_meta("shadow_count"), " box ", p.get_aabb())
	print("FILE  ", a[1].get_file(), " key ", f.get_meta("bake_key"), " shadows ", f.get_meta("shadow_count"), " box ", f.get_aabb(), " nums ", f.get_meta("bake_nums", PackedInt64Array()).size())
	print("surfaces ", p.get_surface_count(), " ", f.get_surface_count())
	for s in mini(p.get_surface_count(), f.get_surface_count()):
		var A: Array = p.surface_get_arrays(s); var B: Array = f.surface_get_arrays(s)
		var va: PackedVector3Array = A[0]; var vb: PackedVector3Array = B[0]
		print("vertices ", va.size(), " ", vb.size())
		var n := 0; var worst := 0.0
		for i in mini(va.size(), vb.size()):
			var d := va[i].distance_to(vb[i]); worst = maxf(worst, d)
			if d > 0.002:
				n += 1
				if n <= 12: print("  vertex %d phone %s file %s" % [i, va[i], vb[i]])
		print("moved more than 2 mm: %d, most %.4f m" % [n, worst])
		if A[3] != null and B[3] != null:
			var c := 0; var w := 0.0
			for i in mini(A[3].size(), B[3].size()):
				var x: Color = A[3][i]; var y: Color = B[3][i]
				var e := maxf(maxf(absf(x.r - y.r), absf(x.g - y.g)), absf(x.b - y.b)); w = maxf(w, e)
				if e > 0.003:
					c += 1
					if c <= 6: print("  colour %d phone %s file %s at %s" % [i, x, y, va[i]])
			print("colours off: %d, most %.4f" % [c, w])
		var ga := {}; var gb := {}
		for v in va: ga[Vector3i((v * 100.0).round())] = true
		for v in vb: gb[Vector3i((v * 100.0).round())] = true
		for t in [["only on phone", ga, gb], ["only in file", gb, ga]]:
			var miss := []
			for k in t[1]:
				var near := false
				for o in [Vector3i.ZERO, Vector3i(1,0,0), Vector3i(-1,0,0), Vector3i(0,1,0), Vector3i(0,-1,0), Vector3i(0,0,1), Vector3i(0,0,-1)]: near = near or t[2].has(k + o)
				if not near: miss.append(Vector3(k) / 100.0)
			print(t[0], " ", miss.size(), " ", miss.slice(0, 40))
	quit()
