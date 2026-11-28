extends SceneTree

# Contract test for the generated character GLBs (tools/build_character.py).
#
# character_body_3d.gd depends on things that a clean headless boot will NOT
# report if they go missing: bone names for the hitbox, the cloak spring and the
# ragdoll list; Slot_* node names for the modular outfit switcher; and the five
# animation clips. A silent regression there looks like "the sword stopped
# following the arm", so it gets its own gate.
#
# It also guards the V8 art pipeline: every surface must declare ARRAY_FORMAT_COLOR
# and carry a non-empty, per-vertex 4-channel NPR paint (R shadow bias, G outline
# weight, B spec mask, A SDF face switch). Flat/unpainted meshes silently fall
# back to plain cel shading, which is the exact regression this catches.
#
# Run: godot --headless --path . --script res://character_test.gd

const MODELS: Array[String] = ["res://models/hero.glb", "res://models/boss_veil.glb"]
const BONES: Array[String] = ["Root", "Spine", "Head", "Arm_L", "Arm_R", "Veil_Back"]
const CLIPS: Array[String] = ["idle", "slash_up", "slash_down", "slash_side", "guard_sway"]
const SLOTS: Array[String] = ["Slot_HeadMask_", "Slot_VeilCloak_", "Slot_UpperGarb_", "Slot_LowerSkirt_", "Slot_Weapon_"]

# Mobile budget from art/MODELING_CONTRACT.md section 4.
const TRI_BUDGET: int = 6000
# Per-vertex R/G/B spread that proves the paint is painted, not one flat colour.
const COLOR_SPREAD_MIN: float = 0.05
# A is the SDF anime-face switch; masked/veiled characters must stay at 0.0.
const COLOR_ALPHA_MAX: float = 0.01

# V8 Art Pass 2 motion gate. A clip that imports with the right name but holds
# one pose is the regression that makes a slash read as a frozen model, so every
# clip must actually move, and every slash must drive the arm chain AND trail at
# least one veil panel.
const UPPER_BONES: Array[String] = ["Spine", "Chest", "Arm_R", "Elbow_R", "Hand_R", "Arm_L", "Elbow_L"]
const VEIL_BONES: Array[String] = ["Veil_Back", "Veil_L", "Veil_R"]
const MOTION_EPS: float = 1e-4

var failures: Array[String] = []

func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   " + label)
	else:
		print("  FAIL " + label)
		failures.append(label)

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null

func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_anim(c)
		if r != null:
			return r
	return null

func _track_bone(track_path: String) -> String:
	var colon := track_path.rfind(":")
	if colon < 0:
		return track_path
	return track_path.substr(colon + 1)

func _value_delta(a: Variant, b: Variant) -> float:
	var ta := typeof(a)
	var tb := typeof(b)
	if ta == TYPE_QUATERNION and tb == TYPE_QUATERNION:
		return absf((a as Quaternion).angle_to(b as Quaternion))
	if ta == TYPE_VECTOR3 and tb == TYPE_VECTOR3:
		return (a as Vector3).distance_to(b as Vector3)
	if (ta == TYPE_FLOAT or ta == TYPE_INT) and (tb == TYPE_FLOAT or tb == TYPE_INT):
		return absf(float(a) - float(b))
	return 0.0

# Peak departure from a track's first key: proves the clip animates instead of
# repeating a single pose across its whole length.
func _track_peak_delta(anim: Animation, track: int) -> float:
	var keys := anim.track_get_key_count(track)
	if keys < 2:
		return 0.0
	var first: Variant = anim.track_get_key_value(track, 0)
	var peak := 0.0
	for k in range(1, keys):
		peak = maxf(peak, _value_delta(first, anim.track_get_key_value(track, k)))
	return peak

func _check_clip_motion(path: String, ap: AnimationPlayer, clip: String) -> void:
	if not ap.has_animation(clip):
		return
	var anim: Animation = ap.get_animation(clip)
	var tracks := anim.get_track_count()
	check(anim.length > 0.0, path + " clip '" + clip + "' length > 0 (%.2fs)" % anim.length)
	check(tracks > 0, path + " clip '" + clip + "' animates %d tracks" % tracks)
	var peak := 0.0
	for ti in range(tracks):
		peak = maxf(peak, _track_peak_delta(anim, ti))
	check(peak > MOTION_EPS, path + " clip '" + clip + "' really moves (peak %.4f)" % peak)
	if not clip.begins_with("slash"):
		return
	var upper := 0
	var veil := 0
	var veil_peak := 0.0
	var bones: Dictionary = {}
	for ti in range(tracks):
		var bone := _track_bone(str(anim.track_get_path(ti)))
		bones[bone] = true
		if VEIL_BONES.has(bone):
			veil += 1
			veil_peak = maxf(veil_peak, _track_peak_delta(anim, ti))
	for b in UPPER_BONES:
		if bones.has(b):
			upper += 1
	check(upper >= 3, path + " clip '" + clip + "' drives the upper body/arms (%d bones)" % upper)
	check(veil >= 1, path + " clip '" + clip + "' drives veil bones (%d)" % veil)
	check(veil_peak > MOTION_EPS, path + " clip '" + clip + "' whips the veil (%.4f)" % veil_peak)

func _collect_names(n: Node, out: Dictionary) -> void:
	out[str(n.name)] = true
	for c in n.get_children():
		_collect_names(c, out)

func _collect_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)

func _check_mesh_contract(path: String, scene: Node) -> void:
	var meshes: Array = []
	_collect_meshes(scene, meshes)
	check(not meshes.is_empty(), path + " has MeshInstance3D nodes")

	var surface_total := 0
	var color_surfaces := 0
	var colorless_surfaces := 0
	var varying_surfaces := 0
	var color_verts := 0
	var tri_total := 0
	var lo := Color(1.0, 1.0, 1.0, 1.0)
	var hi := Color(0.0, 0.0, 0.0, 0.0)

	for entry in meshes:
		var mi := entry as MeshInstance3D
		var am := mi.mesh as ArrayMesh
		if am == null:
			check(false, path + " [" + str(mi.name) + "] mesh is an ArrayMesh")
			continue
		for si in range(am.get_surface_count()):
			surface_total += 1
			if (am.surface_get_format(si) & Mesh.ARRAY_FORMAT_COLOR) == 0:
				colorless_surfaces += 1
			var idx_len := am.surface_get_array_index_len(si)
			var vtx_len := am.surface_get_array_len(si)
			tri_total += int(float(idx_len if idx_len > 0 else vtx_len) / 3.0)
			var arrays := am.surface_get_arrays(si)
			var colors: Variant = arrays[Mesh.ARRAY_COLOR]
			var s_lo := Color(1.0, 1.0, 1.0, 1.0)
			var s_hi := Color(0.0, 0.0, 0.0, 0.0)
			if colors is PackedColorArray:
				var packed := colors as PackedColorArray
				if packed.size() > 0:
					color_surfaces += 1
				for c in packed:
					color_verts += 1
					lo.r = min(lo.r, c.r)
					lo.g = min(lo.g, c.g)
					lo.b = min(lo.b, c.b)
					lo.a = min(lo.a, c.a)
					hi.r = max(hi.r, c.r)
					hi.g = max(hi.g, c.g)
					hi.b = max(hi.b, c.b)
					hi.a = max(hi.a, c.a)
					s_lo.r = min(s_lo.r, c.r)
					s_lo.g = min(s_lo.g, c.g)
					s_lo.b = min(s_lo.b, c.b)
					s_hi.r = max(s_hi.r, c.r)
					s_hi.g = max(s_hi.g, c.g)
					s_hi.b = max(s_hi.b, c.b)
			# Uniform surfaces are the authored masks (VoidFace, CrimsonEye): R is
			# pinned at 0.0/1.0 and G/B at 0.0 by design. Everything else must be
			# painted per vertex, not filled with one flat colour.
			if max(s_hi.r - s_lo.r, max(s_hi.g - s_lo.g, s_hi.b - s_lo.b)) > COLOR_SPREAD_MIN:
				varying_surfaces += 1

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

func _initialize() -> void:
	# Baseline first: the headless SceneTree itself owns nodes, so the gate is a
	# delta of zero growth, not an absolute count.
	var orphan_baseline := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for path in MODELS:
		var res = load(path)
		check(res is PackedScene, path + " imports as a PackedScene")
		if not (res is PackedScene):
			continue
		var scene: Node = (res as PackedScene).instantiate()
		root.add_child(scene)

		var skel := _find_skeleton(scene)
		check(skel != null, path + " has a Skeleton3D")
		if skel != null:
			for b in BONES:
				check(skel.find_bone(b) != -1, path + " bone '" + b + "'")

		var ap := _find_anim(scene)
		check(ap != null, path + " has an AnimationPlayer")
		if ap != null:
			for clip in CLIPS:
				check(ap.has_animation(clip), path + " clip '" + clip + "'")
			for clip in CLIPS:
				_check_clip_motion(path, ap, clip)

		var names: Dictionary = {}
		_collect_names(scene, names)
		for slot in SLOTS:
			check(names.has(slot + "HERO") or names.has(slot + "VEIL"), path + " node '" + slot + "*'")

		_check_mesh_contract(path, scene)

		root.remove_child(scene)
		scene.free()

	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans <= orphan_baseline, "no orphan nodes leaked by model teardown (%d -> %d)" % [orphan_baseline, orphans])

func _process(_delta: float) -> bool:
	if failures.is_empty():
		print("CHARACTER_TEST_PASS")
		quit(0)
	else:
		print("CHARACTER_TEST_FAIL: %d check(s) failed" % failures.size())
		quit(1)
	return true
