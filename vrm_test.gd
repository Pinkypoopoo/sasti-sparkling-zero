extends SceneTree

# Gate [18]: every converted VRM fighter (models/vrm/*.fighter.scn) fits the budgets and
# the rig/slot/palette contracts the game relies on. The raw .vrm files are git-ignored,
# so this checks the committed scenes only.
#   godot --headless --path . --script res://vrm_test.gd

const Converter = preload("res://vrm_converter.gd")
const VrmMap = preload("res://vrm_map.gd")
const MAX_DRAW_CALLS: int = 12

var failures: Array[String] = []

func check(cond: bool, label: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + label)
	if not cond:
		failures.append(label)

func _initialize() -> void:
	_main.call_deferred()

func _tris(mesh: Mesh) -> int:
	var total: int = 0
	for s in range(mesh.get_surface_count()):
		@warning_ignore("integer_division")
		total += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return total

func _main() -> void:
	var scenes: PackedStringArray = PackedStringArray()
	for f in DirAccess.get_files_at("res://models/vrm"):
		if f.ends_with(".fighter.scn"):
			scenes.append("res://models/vrm/" + f)
	check(not scenes.is_empty(), "at least one converted VRM fighter is committed")
	for path in scenes:
		await _check_scene(path)
	_check_tables()
	if failures.is_empty():
		print("VRM_TEST_PASS")
		quit(0)
	else:
		print("VRM_TEST_FAIL: %d" % failures.size())
		quit(1)

func _check_tables() -> void:
	check(VrmMap.region_of_bone(null, -1) == VrmMap.REGION_TORSO, "no bone falls back to the torso")
	check(VrmMap.material_role("F00_000_00_EyeIris_00_EYE") == "detail", "eye materials are face detail")
	check(VrmMap.material_role("F00_000_Hair_00_HAIR_01") == "hair", "hair materials are hair")
	check(VrmMap.material_role("F00_000_00_Face_00_SKIN") == "faceskin", "face skin is told from body skin")
	check(VrmMap.material_role("F00_002_01_Tops_01_CLOTH") == "cloth", "clothes are cloth")
	check(VrmMap.detail_rank("EyeWhite") < VrmMap.detail_rank("EyeIris") and VrmMap.detail_rank("EyeIris") < VrmMap.detail_rank("FaceBrow"), "face detail draws white, iris, then brow")
	check(Converter.BUDGET_HIGH == 20000 and Converter.BUDGET_LOW == 6000, "budgets are 20k (HIGH) and 6k (LOW)")

func _check_scene(path: String) -> void:
	print("-- ", path)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var packed: PackedScene = load(path) as PackedScene
	check(packed != null, "the scene loads")
	if packed == null:
		return
	var fighter: Node3D = packed.instantiate() as Node3D
	get_root().add_child(fighter)
	var skel: Skeleton3D = fighter.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var meta: Dictionary = fighter.get_meta("vrm_fighter", {})
	check(not meta.is_empty() and int(meta.get("version", 0)) == 1, "carries the vrm_fighter metadata")
	check(int(meta.get("source_hash", 0)) == Converter.source_hash(), "the committed scene matches the converter sources (else: run bash tools/reconvert_vrm.sh and commit the scene)")
	# Rig: our bone names, no duplicates.
	var seen: Dictionary = {}
	var dup: bool = false
	for i in range(skel.get_bone_count()):
		if seen.has(skel.get_bone_name(i)):
			dup = true
		seen[skel.get_bone_name(i)] = true
	check(not dup, "bone names are unique (%d bones)" % skel.get_bone_count())
	var missing: Array[String] = []
	for need in VrmMap.REQUIRED_BONES:
		if skel.find_bone(need) < 0:
			missing.append(need)
	check(missing.is_empty(), "every bone the game looks up exists " + str(missing))
	check(skel.find_bone("LeftUpperArm") < 0 and skel.find_bone("RightFoot") < 0, "VRM humanoid names were renamed away")
	# Meshes: slots, budgets, draw calls.
	var tris_high: int = 0
	var tris_low: int = 0
	var draw_calls: int = 0
	var slot_nodes: int = 0
	var face_feats: Dictionary = {}
	var bad_skin: bool = false
	var bad_weights: bool = false
	var bad_palette: bool = false
	var bad_normals: bool = false
	var crevice_verts: int = 0
	var bias_over: int = 0
	var thin_ink_verts: int = 0
	var bad_width: bool = false
	var cel_surfaces: int = 0
	var flat_surfaces: int = 0
	var face_surfaces: int = 0
	var bad_uv: bool = false
	var hand_verts: int = 0
	var cuff_verts: int = 0
	var flat_hand: bool = false
	var low_meshes: Dictionary = meta.get("low_meshes", {})
	var palette: PackedColorArray = meta.get("palette", PackedColorArray())
	var kinds: PackedFloat32Array = meta.get("kinds", PackedFloat32Array())
	var low_ok: bool = true
	for node in fighter.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if String(mi.name).begins_with("Slot_"):
			slot_nodes += 1
		check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow (cel bands stay clean)" % mi.name)
		tris_high += _tris(mi.mesh)
		if not low_meshes.has(String(mi.name)):
			low_ok = false
		else:
			var low: Mesh = low_meshes[String(mi.name)]
			tris_low += _tris(low)
			if low.get_surface_count() != mi.mesh.get_surface_count():
				low_ok = false
		for s in range(mi.mesh.get_surface_count()):
			var sname: String = mi.mesh.surface_get_name(s)
			if sname == VrmMap.SURFACE_CEL:
				cel_surfaces += 1
				draw_calls += 2
			elif sname == VrmMap.SURFACE_FLAT:
				flat_surfaces += 1
				draw_calls += 1
			elif sname == VrmMap.SURFACE_FACE:
				face_surfaces += 1
				draw_calls += 1
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			for b in bones:
				if b < 0 or b >= mi.skin.get_bind_count():
					bad_skin = true
			for v in range(0, weights.size() - 3, 4):
				if absf(weights[v] + weights[v + 1] + weights[v + 2] + weights[v + 3] - 1.0) > 0.01:
					bad_weights = true
			for n in normals:
				if not is_finite(n.x) or absf(n.length() - 1.0) > 0.05:
					bad_normals = true
			if sname == VrmMap.SURFACE_FACE:
				for p in uv2:
					face_feats[int(p.x + 0.5)] = true
			if sname == VrmMap.SURFACE_CEL or sname == VrmMap.SURFACE_FLAT:
				var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
				for c in colors:
					if c.a < 0.5 and c.r < 0.45:
						crevice_verts += 1
					if c.a < 0.5 and c.r > 0.501:
						bias_over += 1
					if c.g < 0.9:
						thin_ink_verts += 1
					if c.g < 0.0 or c.g > 1.0:
						bad_width = true
				for p in uv2:
					if int(p.x) < 0 or int(p.x) >= palette.size():
						bad_palette = true
					if p.y > 0.5 and p.y < 1.5:
						hand_verts += 1
						if sname == VrmMap.SURFACE_FLAT:
							flat_hand = true
					if p.y > 1.5:
						cuff_verts += 1
				for uv in (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array):
					if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
						bad_uv = true
	check(slot_nodes >= 2, "region meshes are named for the slot swapper (%d Slot_* nodes)" % slot_nodes)
	check(fighter.find_children("VRM_Arms", "MeshInstance3D", true, false).size() == 1, "the arms are a separate, always-visible mesh (hands show in first person)")
	check(not bad_skin, "every vertex bone index resolves to a skin bind")
	check(not bad_weights, "skin weights sum to 1")
	check(crevice_verts > 20 and bias_over == 0, "crevice mask baked into COLOR.r (%d vertices below 0.45, none above neutral)" % crevice_verts)
	check(thin_ink_verts > 20 and not bad_width, "outline weight baked into COLOR.g (%d thinner-than-silhouette vertices)" % thin_ink_verts)
	check(not bad_normals, "normals are finite and unit length (face sphere trick included)")
	check(tris_high > 0 and tris_high <= Converter.BUDGET_HIGH, "%d tris on HIGH/ULTRA <= %d" % [tris_high, Converter.BUDGET_HIGH])
	check(tris_low > 0 and tris_low <= Converter.BUDGET_LOW, "%d tris on LOW <= %d" % [tris_low, Converter.BUDGET_LOW])
	check(low_ok, "every slot mesh has a LOW twin with the same surfaces")
	check(tris_low < tris_high, "LOW is lighter than HIGH")
	check(draw_calls > 0 and draw_calls <= MAX_DRAW_CALLS, "%d draw calls (cel + ink pass, face detail) <= %d" % [draw_calls, MAX_DRAW_CALLS])
	# A roster fighter inks every part on purpose (the accessories that would go flat on the sample are hidden), so
	# it may have no outline-free surface; the sample must still have both.
	var roster_id: String = str(meta.get("roster", ""))
	check(cel_surfaces >= 1 and (flat_surfaces >= 1 or roster_id != ""), "outline surfaces and outline-free surfaces both exist (%d ink, %d flat, roster '%s')" % [cel_surfaces, flat_surfaces, roster_id])
	check(not bad_uv, "atlas UVs stay inside 0..1")
	print("  info cuff vertices hidden in first person: %d" % cuff_verts)
	check(hand_verts > 0 and not flat_hand, "hand vertices are flagged (%d) and always on an outlined surface" % hand_verts)
	check(cel_surfaces >= 1 and face_surfaces <= 1, "one face-detail surface at most (%d cel, %d face)" % [cel_surfaces, face_surfaces])
	# Eye pass: a roster fighter with "eyes" in his face json wears drawn eyes (6 / 7) and brows (8) and none of the base ones.
	var eyes: Dictionary = meta.get("eyes", {})
	if eyes.is_empty():
		check(face_feats.has(1) and face_feats.has(4) and not face_feats.has(6), "the base model keeps its own eyes")
	else:
		check(face_feats.has(6) and face_feats.has(7) and face_feats.has(8) and (face_feats.has(3) != face_feats.has(9)), "drawn eyes, brows and the mouth are on the face surface")
		check(face_feats.has(9) == eyes.has("mouth_shape") and not (face_feats.has(1) or face_feats.has(2) or face_feats.has(4) or face_feats.has(5)), "the base eyes, lashes and brows are gone")
		var eye_open: Vector4 = eyes["eye_open"]
		var eye_iris: Vector4 = eyes["eye_iris"]
		check(eye_iris.x >= 0.0035 and eye_iris.x < eye_open.x * 0.5 and eye_open.y + eye_open.z >= eye_iris.x * 1.5, "the iris stays visible (radius %.1f mm in a %.1f mm opening)" % [eye_iris.x * 1000.0, (eye_open.y + eye_open.z) * 1000.0])
	check(palette.size() >= 1 and palette.size() <= Converter.MAX_PALETTE and kinds.size() == palette.size(), "palette: %d colours, kinds match" % palette.size())
	check(not bad_palette, "every vertex palette index is inside the palette")
	check(kinds.has(VrmMap.KIND_HAIR), "hair colours carry the hair kind (stronger rim)")
	check(ResourceLoader.exists(str(meta.get("face_atlas", ""))), "the face atlas image exists")
	for key in ["face_atlas", "face_atlas_low", "albedo_atlas", "albedo_atlas_low"]:
		var apath: String = str(meta.get(key, ""))
		check(ResourceLoader.exists(apath), "%s exists (%s)" % [key, apath])
		if ResourceLoader.exists(apath):
			var tex: Texture2D = load(apath)
			# Exists but does not load = the atlas was rewritten after the last import (the eyes then draw white).
			check(tex != null, "%s loads (re-run the import after converting)" % key)
			if tex == null:
				continue
			var img: Image = tex.get_image()
			check(img != null and img.is_compressed() and img.has_mipmaps(), "%s is VRAM compressed with mipmaps" % key)
			check(maxi(tex.get_width(), tex.get_height()) <= 2048, "%s <= 2048 (%dx%d)" % [key, tex.get_width(), tex.get_height()])
	check(str(meta.get("albedo_mode", "")) in ["texture", "palette"], "albedo mode recorded: " + str(meta.get("albedo_mode", "")))
	if roster_id == "":
		check(not bool(meta.get("skin_painted", false)) and not bool(meta.get("ink_comic_own_skin", false)), "the sample keeps palette skin (no painted face, global Ink Comic skin)")
	check(VrmMap.is_hand_bone("Hand_L") and VrmMap.is_hand_bone("RightIndexProximal") and not VrmMap.is_hand_bone("Head"), "hand bone names")
	var fingers: int = 0
	for side in ["Left", "Right"]:
		for chain in VrmMap.finger_chains(skel, side):
			fingers += (chain["bones"] as Array).size()
	check(fingers >= 20, "the model has finger bones to curl (%d joints)" % fingers)
	# Spring bones: every named joint still exists after the renames.
	var secondary: Node = fighter.get_node_or_null("secondary")
	var joints: int = 0
	var lost: int = 0
	if secondary != null:
		for chain in (secondary.get("spring_bones") as Array):
			for j in (chain.joint_nodes as PackedStringArray):
				joints += 1
				if j != "" and skel.find_bone(j) < 0:
					lost += 1
	check(lost == 0, "spring-bone joints all resolve (%d joints)" % joints)
	if roster_id != "":
		_check_roster(fighter, meta, secondary, roster_id)
	var licence: Variant = fighter.get("vrm_meta")
	check(licence != null and str(licence.get("license_name")) != "", "the VRM licence metadata travels with the model (%s)" % (str(licence.get("license_name")) if licence != null else "none"))
	check(fighter.get_node_or_null("AnimationPlayer") != null, "an AnimationPlayer slot is ready for the retargeted clips")
	fighter.queue_free()
	await process_frame
	await process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans_after <= orphans_before, "no orphan nodes left (%d -> %d)" % [orphans_before, orphans_after])

# Block H roster fighters (data/roster/<id>.json): the grafted parts, props, coat springs and accent made it in.
func _check_roster(fighter: Node3D, meta: Dictionary, secondary: Node, roster_id: String) -> void:
	var data_path: String = "res://data/roster/%s.json" % roster_id
	check(FileAccess.file_exists(data_path), "roster entry exists (%s)" % data_path)
	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(data_path)) if FileAccess.file_exists(data_path) else null
	if not (entry is Dictionary):
		check(false, "roster entry parses")
		return
	var props: Dictionary = meta.get("props", {})
	for prop_name in (entry.get("props", {}) as Dictionary):
		var node: Node = fighter.find_child(str(prop_name), true, false)
		check(node is MeshInstance3D and props.has(prop_name), "prop %s is its own mesh node (hideable)" % prop_name)
		var spec: Dictionary = props.get(prop_name, {})
		check(CombatData.TUNING_BOOLS.has(str(spec.get("slider", ""))) and CombatData.TUNING_BOOLS.has(str(spec.get("low_slider", ""))), "prop %s sliders are registered in Tab 8" % prop_name)
	var chains: Dictionary = {}
	if secondary != null:
		for chain in (secondary.get("spring_bones") as Array):
			var nodes: PackedStringArray = chain.joint_nodes
			if not nodes.is_empty():
				chains[nodes[0]] = true
	for spring in (entry.get("springs", []) as Array):
		var first: String = str((spring["joints"] as Array)[0])
		check(chains.has(first), "spring chain %s is live" % str(spring["name"]))
	var accent: Color = Color.html(str(entry.get("accent", "#000000")))
	var found: bool = false
	for c in (meta.get("palette", PackedColorArray()) as PackedColorArray):
		if absf(c.r - accent.r) + absf(c.g - accent.g) + absf(c.b - accent.b) < 0.06:
			found = true
	check(found, "the accent %s is in the palette" % str(entry.get("accent", "")))
	check(str(meta.get("accent", "")) == str(entry.get("accent", "")), "accent travels with the model meta")
	# Block H 1c: a "paint" entry in the face gives a painted 2-tone face in the atlas; the shader then reads skin from it.
	var paint_wanted: bool = (entry.get("face", {}) as Dictionary).has("paint")
	check(bool(meta.get("skin_painted", false)) == paint_wanted, "painted face skin: %s (json face.paint %s)" % [str(meta.get("skin_painted", false)), str(paint_wanted)])
	check(bool(meta.get("ink_comic_own_skin", false)) == bool(entry.get("ink_comic_own_skin", false)), "Ink Comic own-skin flag travels with the model meta")
	print("  info roster %s: palette %d, props %d, spring chains %d" % [roster_id, (meta.get("palette", PackedColorArray()) as PackedColorArray).size(), props.size(), chains.size()])
	for prop_name in (entry.get("props", {}) as Dictionary):
		var spec2: Dictionary = (entry["props"] as Dictionary)[prop_name]
		if not spec2.has("thick_slider"):
			continue
		check(CombatData.TUNING_SPEC.has(str(spec2["thick_slider"])), "prop %s thickness slider is registered in Tab 8" % prop_name)
		var node2: Node = fighter.find_child(str(prop_name), true, false)
		var sides: PackedFloat32Array = ((node2.get_meta("vrm_thick", {}) as Dictionary).get("high", PackedFloat32Array())) if node2 != null else PackedFloat32Array()
		var up: int = 0
		var down: int = 0
		for s in sides:
			up += 1 if s > 0.5 else 0
			down += 1 if s < -0.5 else 0
		check(up > 0 and down > 0, "prop %s knows its slab faces (+%d / -%d vertices)" % [prop_name, up, down])
	if (entry as Dictionary).has("body"):
		_check_build(fighter, entry)

# Block H 1b: a roster build reshapes the base skeleton without new bones and without turning a rest (so every
# retargeted clip still fits); the json's "expect" numbers say how far the shoulders and the head moved.
func _check_build(fighter: Node3D, entry: Dictionary) -> void:
	var base_path: String = "res://models/vrm/%s.fighter.scn" % str(entry.get("base_vrm", ""))
	var base_scene: PackedScene = load(base_path) as PackedScene
	check(base_scene != null, "the base fighter %s loads" % base_path)
	if base_scene == null:
		return
	var base: Node = base_scene.instantiate()
	var bs: Skeleton3D = base.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var fs: Skeleton3D = fighter.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var own: Dictionary = {}
	for spring in (entry.get("springs", []) as Array):
		for joint in (spring["joints"] as Array):
			own[str(joint)] = true
	var extra: int = 0
	var turned: int = 0
	for b in range(fs.get_bone_count()):
		var ob: int = bs.find_bone(fs.get_bone_name(b))
		if ob < 0:
			extra += 0 if own.has(fs.get_bone_name(b)) else 1
		elif not fs.get_bone_global_rest(b).basis.is_equal_approx(bs.get_bone_global_rest(ob).basis):
			turned += 1
	check(extra == 0, "the build adds no bones but the roster's own chains (%d extra)" % extra)
	check(turned == 0, "every rest rotation is the base's (%d turned)" % turned)
	var expect: Dictionary = (entry["body"] as Dictionary).get("expect", {})
	var span_b: float = bs.get_bone_global_rest(bs.find_bone("Arm_L")).origin.x - bs.get_bone_global_rest(bs.find_bone("Arm_R")).origin.x
	var span_f: float = fs.get_bone_global_rest(fs.find_bone("Arm_L")).origin.x - fs.get_bone_global_rest(fs.find_bone("Arm_R")).origin.x
	var rise: float = fs.get_bone_global_rest(fs.find_bone("Head")).origin.y - bs.get_bone_global_rest(bs.find_bone("Head")).origin.y
	check(absf(span_f / span_b - float(expect.get("shoulder_span_ratio", 1.0))) < 0.03, "shoulder span x%.3f (expect x%.2f)" % [span_f / span_b, float(expect.get("shoulder_span_ratio", 1.0))])
	check(absf(rise - float(expect.get("head_bone_rise_m", 0.0))) < 0.01, "head bone %.3f m higher (expect %.3f: longer legs and spine)" % [rise, float(expect.get("head_bone_rise_m", 0.0))])
	base.free()
