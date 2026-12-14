extends SceneTree

const MODELS: Array[String] = ["res://models/hero.glb", "res://models/boss_veil.glb", "res://models/boss_oni.glb", "res://models/boss_apex.glb"]
const BONES: Array[String] = ["Root", "Hips", "Spine", "Chest", "Neck", "Head", "Arm_L", "Elbow_L", "Hand_L", "Arm_R", "Elbow_R", "Hand_R", "Veil_Back", "Veil_L", "Veil_R", "Hip_L", "Knee_L", "Foot_L", "Hip_R", "Knee_R", "Foot_R"]
const LOWER_BONES: Array[String] = ["Hips", "Hip_L", "Hip_R", "Knee_L", "Knee_R", "Foot_L", "Foot_R"]
# --- V10 Wave 4: the Hero-only 22nd 'Halo' bone -----------------------------
# The Hero carries one extra bone (index 21) under 'Head' so the accessory
# overlay can spin/droop the floating ring on its own axis. The three boss
# silhouettes must stay at exactly 21 bones.
const HERO_BONE_COUNT: int = 22
const BOSS_BONE_COUNT: int = 21
const BONE_BUDGET: int = 24
const HERO_EXTRA_BONE: String = "Halo"
const HERO_EXTRA_BONE_PARENT: String = "Head"
const CLIPS: Array[String] = ["idle", "slash_up", "slash_down", "slash_side", "guard_sway", "run_stride", "dash_lunge", "hit_recoil", "ko_collapse", "feint_snap", "cleave_arc", "air_slam", "awaken_roar"]
const SIGNATURE_CLIPS: Array[String] = ["feint_snap", "cleave_arc", "air_slam", "awaken_roar"]
const CLIP_LENGTHS: Dictionary = {"feint_snap": 0.36, "cleave_arc": 0.64, "air_slam": 0.56, "awaken_roar": 0.68}
const CLIP_LENGTH_TOL: float = 0.02
const WEAPON_EPS: float = 0.05
const SLOTS: Array[String] = ["Slot_HeadMask_", "Slot_VeilCloak_", "Slot_UpperGarb_", "Slot_LowerSkirt_", "Slot_Weapon_"]
const TRI_BUDGET: int = 6000
# Worst-case duel: the biggest hero loadout plus the biggest boss, as drawn.
const DUEL_TRI_BUDGET: int = 11300
const HERO_FILES: Array[String] = ["hero.glb", "demo_fighter.glb"]
const INK_PALETTE_PATH: String = "res://data/ink_palette.json"
const COLOR_SPREAD_MIN: float = 0.05
const COLOR_ALPHA_MAX: float = 0.01
const UPPER_BONES: Array[String] = ["Spine", "Chest", "Arm_R", "Elbow_R", "Hand_R", "Arm_L", "Elbow_L"]
const VEIL_BONES: Array[String] = ["Veil_Back", "Veil_L", "Veil_R"]
const LOWER_DRIVE_BONES: Array[String] = ["Hips", "Hip_L", "Hip_R", "Knee_L", "Knee_R", "Foot_L", "Foot_R"]
const MOTION_EPS: float = 1e-4
const LOWER_DRIVE_EPS_ROT: float = 0.02
const LOWER_DRIVE_EPS_POS: float = 0.01
const CLIP_TRACK_MIN: int = 14
var failures: Array[String] = []

func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   " + label)
	else:
		print("  FAIL " + label)
		failures.append(label)

func find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := find_skeleton(c)
		if r != null:
			return r
	return null

func find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := find_anim(c)
		if r != null:
			return r
	return null

func track_bone(track_path: String) -> String:
	var colon := track_path.rfind(":")
	if colon < 0:
		return track_path
	return track_path.substr(colon + 1)

func value_delta(a: Variant, b: Variant) -> float:
	var ta := typeof(a)
	var tb := typeof(b)
	if ta == TYPE_QUATERNION and tb == TYPE_QUATERNION:
		return absf((a as Quaternion).angle_to(b as Quaternion))
	if ta == TYPE_VECTOR3 and tb == TYPE_VECTOR3:
		return (a as Vector3).distance_to(b as Vector3)
	if (ta == TYPE_FLOAT or ta == TYPE_INT) and (tb == TYPE_FLOAT or tb == TYPE_INT):
		return absf(float(a) - float(b))
	return 0.0

func track_peak_delta(anim: Animation, track: int) -> float:
	var keys := anim.track_get_key_count(track)
	if keys < 2:
		return 0.0
	var first: Variant = anim.track_get_key_value(track, 0)
	var type := typeof(first)
	var peak := 0.0
	if type == TYPE_QUATERNION:
		var q0: Quaternion = first as Quaternion
		var k0: int = 0
		while k0 < keys:
			var qk: Quaternion = anim.track_get_key_value(track, k0) as Quaternion
			peak = maxf(peak, q0.angle_to(qk))
			k0 += 1
	elif type == TYPE_VECTOR3:
		var v0: Vector3 = first as Vector3
		var k1: int = 1
		while k1 < keys:
			var vk: Vector3 = anim.track_get_key_value(track, k1) as Vector3
			peak = maxf(peak, v0.distance_to(vk))
			k1 += 1
	else:
		var k2: int = 1
		while k2 < keys:
			peak = maxf(peak, value_delta(first, anim.track_get_key_value(track, k2)))
			k2 += 1
	return peak

func check_clip_contract(path: String, ap: AnimationPlayer, clip: String) -> void:
	if not ap.has_animation(clip):
		return
	var anim: Animation = ap.get_animation(clip)
	var tracks := anim.get_track_count()
	check(anim.length > 0.0, path + " clip '" + clip + "' length > 0 (%.2fs)" % anim.length)
	check(tracks >= CLIP_TRACK_MIN, path + " clip '" + clip + "' track_count >= " + str(CLIP_TRACK_MIN) + " (%d)" % tracks)
	var clip_peak := 0.0
	var ti0: int = 0
	while ti0 < tracks:
		clip_peak = maxf(clip_peak, track_peak_delta(anim, ti0))
		ti0 += 1
	check(clip_peak > MOTION_EPS, path + " clip '" + clip + "' really moves (peak %.4f)" % clip_peak)
	var bones: Dictionary = {}
	var ti1: int = 0
	while ti1 < tracks:
		var bone := track_bone(anim.track_get_path(ti1))
		bones[bone] = true
		ti1 += 1
	var upper_count: int = 0
	var iub: int = 0
	while iub < UPPER_BONES.size():
		if bones.has(UPPER_BONES[iub]):
			upper_count += 1
		iub += 1
	check(upper_count > 0, path + " clip '" + clip + "' drives upper body/arms (" + str(upper_count) + " bones)")
	var lower_count: int = 0
	var lower_peak_rot := 0.0
	var lower_peak_pos := 0.0
	var ilb: int = 0
	while ilb < LOWER_DRIVE_BONES.size():
		if bones.has(LOWER_DRIVE_BONES[ilb]):
			lower_count += 1
			var found_ti := -1
			var ilbt: int = 0
			while ilbt < tracks:
				if track_bone(anim.track_get_path(ilbt)) == LOWER_DRIVE_BONES[ilb]:
					found_ti = ilbt
					break
				ilbt += 1
			if found_ti >= 0:
				lower_peak_rot = maxf(lower_peak_rot, track_peak_delta(anim, found_ti))
				lower_peak_pos = maxf(lower_peak_pos, track_peak_delta(anim, found_ti))
		ilb += 1
	check(lower_count >= 4, path + " clip '" + clip + "' drives >= 4 lower-body bones (" + str(lower_count) + ")")
	check(lower_peak_rot > LOWER_DRIVE_EPS_ROT or lower_peak_pos > LOWER_DRIVE_EPS_POS,
		path + " clip '" + clip + "' moves lower body (rot %.4f pos %.4f)" % [lower_peak_rot, lower_peak_pos])
	if SIGNATURE_CLIPS.has(clip):
		var target_len: float = float(CLIP_LENGTHS[clip])
		check(absf(anim.length - target_len) <= CLIP_LENGTH_TOL,
			path + " clip '" + clip + "' length %.2fs matches %.2fs" % [anim.length, target_len])
		check(upper_count >= 4, path + " clip '" + clip + "' drives the full upper body (" + str(upper_count) + " bones)")
		var weapon_peak := 0.0
		var iw: int = 0
		while iw < tracks:
			var weapon_bone := track_bone(anim.track_get_path(iw))
			if weapon_bone == "Arm_R" or weapon_bone == "Hand_R":
				weapon_peak = maxf(weapon_peak, track_peak_delta(anim, iw))
			iw += 1
		check(weapon_peak > WEAPON_EPS, path + " clip '" + clip + "' swings the weapon arm (%.4f)" % weapon_peak)
	if clip.begins_with("slash") or SIGNATURE_CLIPS.has(clip):
		var veil_count: int = 0
		var veil_peak := 0.0
		var ive: int = 0
		while ive < VEIL_BONES.size():
			if bones.has(VEIL_BONES[ive]):
				veil_count += 1
				var tive: int = 0
				while tive < tracks:
					if track_bone(anim.track_get_path(tive)) == VEIL_BONES[ive]:
						veil_peak = maxf(veil_peak, track_peak_delta(anim, tive))
						break
					tive += 1
			ive += 1
		check(veil_count >= 1, path + " clip '" + clip + "' drives veil bones (" + str(veil_count) + ")")
		check(veil_peak > MOTION_EPS, path + " clip '" + clip + "' whips the veil (%.4f)" % veil_peak)
	if clip == "run_stride":
		var cyclic_ok := true
		var first_cycle_fail: String = ""
		var ti5: int = 0
		while ti5 < tracks:
			var path_str := anim.track_get_path(ti5)
			var keys := anim.track_get_key_count(ti5)
			if keys >= 2:
				var first_val: Variant = anim.track_get_key_value(ti5, 0)
				var last_val: Variant = anim.track_get_key_value(ti5, keys - 1)
				if value_delta(first_val, last_val) > 1e-3:
					cyclic_ok = false
					if first_cycle_fail == "":
						first_cycle_fail = path_str
			ti5 += 1
		var cyclic_msg := path + " clip 'run_stride' is cyclic (first == last within 1e-3 on " + str(tracks) + " tracks)"
		if not cyclic_ok:
			cyclic_msg += " — first break on " + first_cycle_fail
		check(cyclic_ok, cyclic_msg)

func collect_names(n: Node, out: Dictionary) -> void:
	out[str(n.name)] = true
	for c in n.get_children():
		collect_names(c, out)

func collect_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		collect_meshes(c, out)

func check_mesh_contract(path: String, scene: Node) -> void:
	var meshes: Array = []
	collect_meshes(scene, meshes)
	check(not meshes.is_empty(), path + " has MeshInstance3D nodes")
	var surface_total := 0
	var color_surfaces := 0
	var colorless_surfaces := 0
	var varying_surfaces := 0
	var color_verts := 0
	var tri_total := 0
	var lo := Color(1.0, 1.0, 1.0, 1.0)
	var hi := Color(0.0, 0.0, 0.0, 0.0)
	var imesh: int = 0
	while imesh < meshes.size():
		var mi := meshes[imesh] as MeshInstance3D
		var am := mi.mesh as ArrayMesh
		if am == null:
			check(false, path + " [" + str(mi.name) + "] mesh is an ArrayMesh")
		else:
			var nsi := am.get_surface_count()
			var isi: int = 0
			while isi < nsi:
				surface_total += 1
				if (am.surface_get_format(isi) & Mesh.ARRAY_FORMAT_COLOR) == 0:
					colorless_surfaces += 1
				var idx_len := am.surface_get_array_index_len(isi)
				var vtx_len := am.surface_get_array_len(isi)
				tri_total += int(float(idx_len if idx_len > 0 else vtx_len) / 3.0)
				var arrays := am.surface_get_arrays(isi)
				var colors: Variant = arrays[Mesh.ARRAY_COLOR]
				var s_lo := Color(1.0, 1.0, 1.0, 1.0)
				if colors is PackedColorArray:
					var packed := colors as PackedColorArray
					if packed.size() > 0:
						color_surfaces += 1
						var pc: Color
						var ip: int = 0
						while ip < packed.size():
							pc = packed[ip]
							ip += 1
							color_verts += 1
							lo.r = min(lo.r, pc.r)
							lo.g = min(lo.g, pc.g)
							lo.b = min(lo.b, pc.b)
							lo.a = min(lo.a, pc.a)
							hi.r = max(hi.r, pc.r)
							hi.g = max(hi.g, pc.g)
							hi.b = max(hi.b, pc.b)
							hi.a = max(hi.a, pc.a)
							s_lo.r = min(s_lo.r, pc.r)
							s_lo.g = min(s_lo.g, pc.g)
							s_lo.b = min(s_lo.b, pc.b)
							var s_hi := Color(0.0, 0.0, 0.0, 0.0)
							s_hi.r = max(s_hi.r, pc.r)
							s_hi.g = max(s_hi.g, pc.g)
							s_hi.b = max(s_hi.b, pc.b)
							if max(s_hi.r - s_lo.r, max(s_hi.g - s_lo.g, s_hi.b - s_lo.b)) > COLOR_SPREAD_MIN:
								varying_surfaces += 1
				isi += 1
		imesh += 1
	check(surface_total > 0, path + " has mesh surfaces")
	check(colorless_surfaces == 0, path + " every surface declares ARRAY_FORMAT_COLOR (%d/%d)" % [surface_total - colorless_surfaces, surface_total])
	check(color_surfaces == surface_total, path + " every surface has a non-empty ARRAY_COLOR (%d/%d)" % [color_surfaces, surface_total])
	check(color_verts > 0, path + " vertex colour array is non-empty (%d verts)" % color_verts)
	var spread_r := hi.r - lo.r
	var spread_g := hi.g - lo.g
	var spread_b := hi.b - lo.b
	check(spread_r > COLOR_SPREAD_MIN and spread_g > COLOR_SPREAD_MIN and spread_b > COLOR_SPREAD_MIN,
		path + " per-vertex NPR R/G/B varies (R %.3f G %.3f B %.3f)" % [spread_r, spread_g, spread_b])
	check(varying_surfaces * 2 > surface_total,
		path + " most surfaces are painted per vertex (%d/%d vary)" % [varying_surfaces, surface_total])
	check(hi.a <= COLOR_ALPHA_MAX, path + " alpha keeps SDF face off (max A %.3f)" % hi.a)
	check(tri_total > 0 and tri_total <= TRI_BUDGET, path + " triangles %d <= %d" % [tri_total, TRI_BUDGET])

func mesh_tris(am: Mesh) -> int:
	var total := 0
	for s_idx in range(am.get_surface_count()):
		var arrays := am.surface_get_arrays(s_idx)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array and not (indices as PackedInt32Array).is_empty():
			total += int((indices as PackedInt32Array).size() / 3.0)
		else:
			total += int((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3.0)
	return total

# Every shipped GLB, including the demo hero the MODELS list does not cover:
# triangle budget, one merged surface per mesh, and palette indices that resolve.
func check_all_models() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INK_PALETTE_PATH))
	var palette_size: int = (parsed["materials"] as Array).size() if parsed is Dictionary else 0
	check(palette_size > 0 and palette_size <= 48, "ink palette holds %d materials (max 48)" % palette_size)
	var worst_hero := 0
	var worst_boss := 0
	for file_name in DirAccess.get_files_at("res://models"):
		var glb: String = file_name.trim_suffix(".import")
		if not file_name.ends_with(".glb.import"):
			continue
		var scene: Node = (load("res://models/" + glb) as PackedScene).instantiate()
		var meshes: Array = []
		collect_meshes(scene, meshes)
		var total := 0
		var always := 0
		var per_slot: Dictionary = {}
		var multi := 0
		var bad_index := 0
		for node in meshes:
			var mi := node as MeshInstance3D
			var tris := mesh_tris(mi.mesh)
			total += tris
			var bits: PackedStringArray = str(mi.name).split("_")
			if bits[0] != "Slot":
				always += tris
			elif bits.size() == 3:
				# A ..._Detail mesh never matches a slot name, so it is not drawn.
				per_slot[bits[1]] = maxi(int(per_slot.get(bits[1], 0)), tris)
			if mi.mesh.get_surface_count() != 1:
				multi += 1
			var uv2: Variant = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
			if not (uv2 is PackedVector2Array) or (uv2 as PackedVector2Array).is_empty():
				bad_index += 1
				continue
			for uv in (uv2 as PackedVector2Array):
				if absf(uv.x - roundf(uv.x)) > 0.01 or uv.x < -0.01 or roundf(uv.x) >= palette_size:
					bad_index += 1
					break
		var drawn := always
		for slot in per_slot:
			drawn += int(per_slot[slot])
		if glb in HERO_FILES:
			worst_hero = maxi(worst_hero, drawn)
		else:
			worst_boss = maxi(worst_boss, drawn)
		check(total > 0 and total <= TRI_BUDGET, "%s: %d tris in file (%d drawn) <= %d" % [glb, total, drawn, TRI_BUDGET])
		check(multi == 0, "%s: one surface per mesh (%d meshes)" % [glb, meshes.size()])
		check(bad_index == 0, "%s: every vertex has a valid palette index" % glb)
		scene.free()
	var duel := worst_hero + worst_boss
	check(worst_hero > 0 and worst_boss > 0 and duel <= DUEL_TRI_BUDGET, "worst-case duel: hero %d + boss %d = %d tris <= %d" % [worst_hero, worst_boss, duel, DUEL_TRI_BUDGET])

# Block 1: the Void Wanderer's accents must actually be DRAWN. A ..._Detail node is
# never shown by the slot swapper, so hero.glb folds the star, halo, clasp and
# wraps into each slot mesh and carries them as palette indices.
func check_void_wanderer() -> void:
	var rows: Array = (JSON.parse_string(FileAccess.get_file_as_string(INK_PALETTE_PATH)) as Dictionary)["materials"]
	var index_of: Dictionary = {}
	for i in range(rows.size()):
		index_of[str(rows[i]["name"])] = i
	var scene: Node = (load("res://models/hero.glb") as PackedScene).instantiate()
	var meshes: Array = []
	collect_meshes(scene, meshes)
	var detail := 0
	var counts: Dictionary = {}
	var total_verts := 0
	var head_has: Dictionary = {}
	for node in meshes:
		var mi := node as MeshInstance3D
		if str(mi.name).ends_with("_Detail"):
			detail += 1
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		for uv in uv2:
			var idx: int = int(roundf(uv.x))
			counts[idx] = int(counts.get(idx, 0)) + 1
			total_verts += 1
			if str(mi.name) == "Slot_HeadMask_HERO":
				head_has[idx] = true
	check(detail == 0, "hero.glb has no hidden ..._Detail meshes (%d)" % detail)
	for name in ["StarlightCore", "HaloGold", "WandererGlass"]:
		check(head_has.has(int(index_of.get(name, -1))), "hero head mesh carries palette entry %s" % name)
	for name in ["GildedFiligree", "AshVestment"]:
		check(int(counts.get(int(index_of.get(name, -1)), 0)) > 0, "hero.glb carries palette entry %s" % name)
	var dark := 0
	for name in ["ObsidianCloak", "WandererGlass", "VoidFace", "TarnishedIron"]:
		dark += int(counts.get(int(index_of.get(name, -1)), 0))
	var bone: int = int(counts.get(int(index_of["AshVestment"]), 0))
	var gold: int = int(counts.get(int(index_of["GildedFiligree"]), 0)) + int(counts.get(int(index_of["HaloGold"]), 0)) + int(counts.get(int(index_of["StarlightCore"]), 0))
	check(float(dark) / float(maxi(1, total_verts)) >= 0.60, "hero is mostly obsidian by vertex share (%.0f%%)" % (100.0 * dark / maxi(1, total_verts)))
	check(bone > 0 and float(bone) / float(maxi(1, total_verts)) <= 0.25, "bone-white wraps stay an accent (%.0f%%)" % (100.0 * bone / maxi(1, total_verts)))
	check(gold > 0 and float(gold) / float(maxi(1, total_verts)) <= 0.15, "gold stays an accent (%.0f%%)" % (100.0 * gold / maxi(1, total_verts)))
	scene.free()

func _initialize() -> void:
	check_all_models()
	check_void_wanderer()
	var orphan_baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var i_path: int = 0
	while i_path < MODELS.size():
		var mdl_path := MODELS[i_path]
		var mdl_res = load(mdl_path)
		mdl_path = str(mdl_path)
		check(mdl_res is PackedScene, mdl_path + " imports as a PackedScene")
		if not (mdl_res is PackedScene):
			i_path += 1
			continue
		var scene: Node = (mdl_res as PackedScene).instantiate()
		root.add_child(scene)
		var skel := find_skeleton(scene)
		check(skel != null, mdl_path + " has a Skeleton3D")
		if skel != null:
			var ib: int = 0
			while ib < BONES.size():
				check(skel.find_bone(BONES[ib]) != -1, mdl_path + " bone '" + BONES[ib] + "'")
				ib += 1
			var ilb2: int = 0
			while ilb2 < LOWER_BONES.size():
				check(skel.find_bone(LOWER_BONES[ilb2]) != -1, mdl_path + " bone '" + LOWER_BONES[ilb2] + "'")
				ilb2 += 1
			check(skel.get_bone_count() <= BONE_BUDGET, mdl_path + " bone count <= " + str(BONE_BUDGET) + " (%d)" % skel.get_bone_count())
			var want_bones: int = HERO_BONE_COUNT if mdl_path.get_file() == "hero.glb" else BOSS_BONE_COUNT
			check(skel.get_bone_count() == want_bones, mdl_path + " has exactly " + str(want_bones) + " bones (%d)" % skel.get_bone_count())
			var halo_idx: int = skel.find_bone(HERO_EXTRA_BONE)
			if want_bones == HERO_BONE_COUNT:
				check(halo_idx != -1, mdl_path + " bone '" + HERO_EXTRA_BONE + "' exists (" + str(want_bones) + " bones)")
				if halo_idx != -1:
					check(skel.get_bone_parent(halo_idx) == skel.find_bone(HERO_EXTRA_BONE_PARENT), mdl_path + " bone '" + HERO_EXTRA_BONE + "' is parented to '" + HERO_EXTRA_BONE_PARENT + "'")
			else:
				check(halo_idx == -1, mdl_path + " stays at " + str(BOSS_BONE_COUNT) + " bones (no '" + HERO_EXTRA_BONE + "' bone)")
			var ap := find_anim(scene)
			check(ap != null, mdl_path + " has an AnimationPlayer")
			if ap != null:
				var ic: int = 0
				while ic < CLIPS.size():
					check(ap.has_animation(CLIPS[ic]), mdl_path + " clip '" + CLIPS[ic] + "'")
					ic += 1
				var jc: int = 0
				while jc < CLIPS.size():
					check_clip_contract(mdl_path, ap, CLIPS[jc])
					jc += 1
			var names: Dictionary = {}
			collect_names(scene, names)
			var islot: int = 0
			while islot < SLOTS.size():
				check(names.has(SLOTS[islot] + "HERO") or names.has(SLOTS[islot] + "VEIL") or names.has(SLOTS[islot] + "ONI") or names.has(SLOTS[islot] + "APEX"), mdl_path + " node '" + SLOTS[islot] + "*'")
				islot += 1
			check_mesh_contract(mdl_path, scene)
		root.remove_child(scene)
		scene.free()
		i_path += 1
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans <= orphan_baseline, "no orphan nodes leaked by model teardown (%d -> %d)" % [orphan_baseline, orphans])

func _process(_delta: float) -> bool:
	if failures.is_empty():
		print("CHARACTER_TEST_PASS")
		quit(0)
	else:
		print("CHARACTER_TEST_FAIL: %d check(s) failed" % failures.size())
		var f: String
		var if2: int = 0
		while if2 < failures.size():
			f = failures[if2]
			if2 += 1
			print("  FAIL " + f)
		quit(1)
	return true
