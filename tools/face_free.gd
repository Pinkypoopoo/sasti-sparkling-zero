extends "res://tools/target_clips.gd"

# Do his shoulder plates cover his face? In the running game, for every picture of a move: from each side a line from the near eye and from the near corner
# of the mouth to an onlooker; what stands in it? Also used by moves_test.gd (Free).
#   godot --headless --path . --fixed-fps 60 -s res://tools/face_free.gd -- <dir> [moves=idle,guard,light] [tell=1]
const HEAD: String = "res://models/roster/target/varkhen_b_head.json"

class Free:
	const WAYS: Array = [[90.0, 0.0], [90.0, 8.0], [72.0, 4.0]] # degrees away from where he looks, degrees above
	var skel: Skeleton3D
	var points: Dictionary = {}   # name -> [place in the rest pose for his left side]
	var tris: Dictionary = {}     # bone -> PackedVector3Array in that bone's own frame
	var head: int = -1

	func setup(model: Node3D, info: Dictionary) -> void:
		skel = model.find_children("*", "Skeleton3D", true, false)[0]
		head = skel.find_bone("Head")
		var eye: Array = info["eye"]
		var mouth: Array = info["mouth"]
		points = {"eye": Vector3(float(eye[0]) + 0.012, float(eye[1]), float(eye[2]) + 0.004), "mouth": Vector3(0.022, float(mouth[1]), float(mouth[2]) + 0.002)}
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var m := node as MeshInstance3D
			if m.skin == null or str(m.name).contains("Weapon") or str(m.name).contains("Blade"):
				continue
			var bone_of: PackedInt32Array = PackedInt32Array()
			for b in range(m.skin.get_bind_count()):
				bone_of.append(skel.find_bone(m.skin.get_bind_name(b)))
			for s in range(m.mesh.get_surface_count()):
				var a: Array = m.mesh.surface_get_arrays(s)
				var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var ids: PackedInt32Array = a[Mesh.ARRAY_BONES]
				var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				@warning_ignore("integer_division")
				var per: int = ids.size() / maxi(at.size(), 1)
				var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for t in range(0, index.size(), 3):
					var v: int = index[t]
					var best: int = 0
					for k in range(per):
						if ws[v * per + k] > ws[v * per + best]:
							best = k
					var bind: int = ids[v * per + best]
					var bone: int = bone_of[bind]
					if not is_arm(bone):
						continue
					if not tris.has(bone):
						tris[bone] = PackedVector3Array()
					for k in range(3):
						tris[bone].append(m.skin.get_bind_pose(bind) * at[index[t + k]])

	func is_arm(bone: int) -> bool:
		return skel.get_bone_name(bone) in ["Arm_L", "Arm_R", "Shoulder_L", "Shoulder_R", "Elbow_L", "Elbow_R"]

	# [what of his face, side, which bone's part covers it] for the pose the skeleton stands in; empty = all of it is free.
	func covered() -> Array:
		var out: Array = []
		var turn: Transform3D = skel.get_bone_global_pose(head) * skel.get_bone_global_rest(head).affine_inverse()
		var ahead: Vector3 = turn.basis * Vector3.BACK
		ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
		for side in [1.0, -1.0]:
			for what in points:
				var p: Vector3 = points[what]
				var from: Vector3 = turn * Vector3(p.x * side, p.y, p.z)
				for w in WAYS:
					var way: Vector3 = (ahead.rotated(Vector3.UP, deg_to_rad(float(w[0]) * side)) + Vector3.UP * tan(deg_to_rad(float(w[1])))).normalized()
					var by: int = _hit(from + way * 0.01, way)
					if by >= 0:
						out.append([what, "+x" if side > 0.0 else "-x", skel.get_bone_name(by), w[0]])
						break
		return out

	func _hit(from: Vector3, way: Vector3) -> int:
		for bone in tris:
			var back: Transform3D = skel.get_bone_global_pose(bone).affine_inverse()
			var o: Vector3 = back * from
			var d: Vector3 = back.basis * way
			var list: PackedVector3Array = tris[bone]
			for t in range(0, list.size(), 3):
				if Geometry3D.ray_intersects_triangle(o, d, list[t], list[t + 1], list[t + 2]) != null:
					return bone
		return -1

func _main() -> void:
	await _ready_scene()
	var free_of := Free.new()
	free_of.setup(player.custom_model_root, JSON.parse_string(FileAccess.get_file_as_string(HEAD)))
	for move in str(opt.get("moves", "idle,guard,light")).split(","):
		combat.set_pc_guard(false)
		await _marks(2.2)
		var count: Dictionary = {}
		var n: int = 0
		var length: int = 150 if move != "guard" else 70
		if move == "guard":
			combat.set_pc_guard(true)
			await _frames(14)
		for i in range(length):
			if move == "light" and i % 9 == 0 and i < 60:
				combat.tap_combo_last_ms = Time.get_ticks_msec()
				combat.trigger_tap_attack()
			await _frames(1)
			await player.active_skeleton.skeleton_updated
			n += 1
			for c in free_of.covered():
				var key: String = "%s %s %s by %s" % [player.current_anim_clip, c[0], c[1], c[2]]
				count[key] = int(count.get(key, 0)) + 1
				if opt.get("tell", "0") == "1":
					print("  @%d %s @%.2f" % [i, key, player.active_anim_player.current_animation_position])
		print("FREE %s %d pictures, covered in: %s" % [move, n, count])
	quit()
