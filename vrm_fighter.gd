extends RefCounted

# Runtime side of VRM fighters (the converted models/vrm/*.fighter.scn). Static helpers, called by
# character_body_3d.gd (player) and gesture_combat.gd (rivals) right after a model is instantiated
# and BEFORE it enters the tree:
#   materials   palette cel material (the shared fighter shader, so looks, grades, hit flash,
#               near-cut and fake lights all work) + one unlit face-detail material
#   LOD         the 6k-tri meshes on the LOW tier, the 20k ones otherwise
#   clips       the procedural fighter's clips retargeted onto the VRM skeleton, once, cached
#   springs     hair and cloth spring chains, capped, fixed timestep, off on LOW, reset on teleports

const VrmMap = preload("res://vrm_map.gd")
const MODEL_DIR: String = "res://models/vrm"
const CLIP_SOURCES: Array[String] = ["res://models/demo_fighter.glb", "res://models/hero.glb"]
const PALETTE_SIZE: int = 48
# A VRM faces +Z in its own frame; our fighters face -Z (the hero GLB has a turned armature).
const FACING_TURN: float = PI

const FACE_GLSL: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
// Eyes, brows and mouth of a VRM fighter: one small atlas, never lit, no ink pass.
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
instance uniform vec4 hit_flash : instance_index(3);
instance uniform float fpp_near : instance_index(8) = 0.0;
void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) {
		discard;
	}
	vec3 c = t.rgb;
	if (hit_flash.a > 0.001) {
		c = mix(c, hit_flash.rgb, hit_flash.a);
	}
	ALBEDO = GRADE_VIEW(c);
}
"""

static var _libraries: Dictionary = {}
static var _face_shader: Shader = null
static var _face_materials: Dictionary = {}

# Drops the cached libraries and shared materials (tests call this before quitting).
static func clear_caches() -> void:
	_libraries.clear()
	_face_materials.clear()
	_face_shader = null

static func is_fighter(root: Node) -> bool:
	return root != null and is_instance_valid(root) and root.has_meta("vrm_fighter")

static func is_fighter_path(path: String) -> bool:
	return path.ends_with(".fighter.scn")

# The converted fighters that ship, sorted by name.
static func available() -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for f in DirAccess.get_files_at(MODEL_DIR):
		var plain: String = f.trim_suffix(".remap")
		if plain.ends_with(".fighter.scn"):
			found.append("%s/%s" % [MODEL_DIR, plain])
	found.sort()
	return found

# Tab 8 "Fighter model": while it is on, the procedural fighter models resolve to the first
# converted VRM (a model that is already a VRM, or a user file, is left alone).
static func override_path(path: String, data_store: Object) -> String:
	if data_store == null or data_store.tuning_get("fighter_model", 0.0) < 0.5:
		return path
	if is_fighter_path(path) or not path.begins_with("res://models/"):
		return path
	var list: PackedStringArray = available()
	return list[0] if not list.is_empty() else path

static func _skeleton(root: Node) -> Skeleton3D:
	var found: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null

static func _tier(player: Node) -> int:
	return int(player.data_store.quality_tier_index()) if player.data_store != null else 2

# ---- entry points -------------------------------------------------------------------
# Returns the uniform scale that makes this model as tall as the procedural fighter.
static func prepare(player: Node, root: Node3D) -> float:
	var skel: Skeleton3D = _skeleton(root)
	if skel == null:
		return 1.0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if not (mi as MeshInstance3D).has_meta("vrm_high_mesh"):
			(mi as MeshInstance3D).set_meta("vrm_high_mesh", (mi as MeshInstance3D).mesh)
	apply_lod(player, root)
	_setup_springs(player, root, skel)
	var fit: float = retarget(player, root, skel)
	root.set_meta("vrm_fit", fit)
	return fit

# Called when the tier or a slider changed.
static func refresh(player: Node) -> void:
	var root: Node3D = player.custom_model_root
	if not is_fighter(root):
		return
	apply_lod(player, root)
	_setup_springs(player, root, _skeleton(root))

static func apply_lod(player: Node, root: Node3D) -> void:
	var meta: Dictionary = root.get_meta("vrm_fighter")
	var low_meshes: Dictionary = meta.get("low_meshes", {})
	var low: bool = _tier(player) == 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		var want: Mesh = low_meshes[String(mi.name)] if low and low_meshes.has(String(mi.name)) else mi.get_meta("vrm_high_mesh", mi.mesh)
		if mi.mesh != want:
			mi.mesh = want
		_apply_materials(player, mi, meta)

static func _apply_materials(player: Node, mi: MeshInstance3D, meta: Dictionary) -> void:
	var cel: ShaderMaterial = _cel_material(player, meta)
	for s in range(mi.mesh.get_surface_count()):
		var sname: String = mi.mesh.surface_get_name(s)
		if sname == VrmMap.SURFACE_CEL:
			mi.set_surface_override_material(s, cel)
		elif sname == VrmMap.SURFACE_FACE:
			mi.set_surface_override_material(s, _face_material(meta))

# One palette material per model, registered with the player's cel-material cache so every
# Tab 8 slider and tier change reaches it (character_body_3d.gd: _sync_cel_materials).
static func _cel_material(player: Node, meta: Dictionary) -> ShaderMaterial:
	var key: String = "vrm:" + str(meta.get("name", ""))
	var cache: Dictionary = player._cel_mat_cache
	var mat: ShaderMaterial = cache.get(key, null)
	if mat == null or not is_instance_valid(mat):
		var colors: PackedColorArray = PackedColorArray()
		var kinds: PackedFloat32Array = PackedFloat32Array()
		colors.resize(PALETTE_SIZE)
		kinds.resize(PALETTE_SIZE)
		var palette: PackedColorArray = meta["palette"]
		var palette_kinds: PackedFloat32Array = meta["kinds"]
		for i in range(mini(palette.size(), PALETTE_SIZE)):
			colors[i] = palette[i]
			kinds[i] = palette_kinds[i]
		mat = player.anime_mat.duplicate() as ShaderMaterial
		mat.set_shader_parameter("use_palette", 1.0)
		mat.set_shader_parameter("ink_palette", colors)
		mat.set_shader_parameter("ink_kind", kinds)
		cache[key] = mat
		player._sync_cel_materials()
	mat.next_pass = player.anime_mat.next_pass
	if player.data_store != null:
		mat.set_shader_parameter("hair_rim_boost", player.data_store.tuning_get("vrm_hair_rim", 1.8))
	return mat

static func _face_material(meta: Dictionary) -> ShaderMaterial:
	var path: String = str(meta.get("face_atlas", ""))
	if _face_materials.has(path):
		return _face_materials[path]
	if _face_shader == null:
		_face_shader = Shader.new()
		_face_shader.code = FACE_GLSL
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _face_shader
	if ResourceLoader.exists(path):
		mat.set_shader_parameter("atlas", load(path))
	_face_materials[path] = mat
	return mat

# ---- clips ------------------------------------------------------------------------------
static func _clip_source(player: Node) -> String:
	# The clips of whichever procedural fighter the player would wear with the toggle off.
	var resolved: String = player._resolve_model_path(player.HERO_MODEL_PATH)
	if ResourceLoader.exists(resolved):
		return resolved
	for path in CLIP_SOURCES:
		if ResourceLoader.exists(path):
			return path
	return ""

# Copies every clip of the procedural fighter onto the VRM skeleton. Each bone's pose delta is
# taken in its own rest frame, moved to the rest-pose world frame, and applied in the VRM
# bone's rest frame, so a pose reads the same on a different rig. Hips travel is scaled by
# the height ratio. Bones the VRM does not have (Veil_*) are dropped; extra bones hold rest.
static func retarget(player: Node, root: Node3D, skel: Skeleton3D) -> float:
	var source_path: String = _clip_source(player)
	var ap: AnimationPlayer = root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if source_path == "" or ap == null:
		return 1.0
	var meta: Dictionary = root.get_meta("vrm_fighter")
	var key: String = "%s|%s" % [source_path, str(meta.get("name", ""))]
	if not _libraries.has(key):
		_libraries[key] = _build_library(source_path, ap.get_node(ap.root_node), skel)
	var built: Dictionary = _libraries[key]
	if ap.has_animation_library(""):
		ap.remove_animation_library("")
	ap.add_animation_library("", built["library"])
	return float(built["fit"])

static func _build_library(source_path: String, anchor: Node, skel: Skeleton3D) -> Dictionary:
	var packed: PackedScene = load(source_path) as PackedScene
	var src_root: Node = packed.instantiate()
	var src_skel: Skeleton3D = _skeleton(src_root)
	var src_ap: AnimationPlayer = src_root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var lib: AnimationLibrary = AnimationLibrary.new()
	var head_s: int = src_skel.find_bone("Head")
	var head_t: int = skel.find_bone("Head")
	var fit: float = 1.0
	if head_s >= 0 and head_t >= 0:
		var h_t: float = skel.get_bone_global_rest(head_t).origin.y
		if h_t > 0.01:
			fit = src_skel.get_bone_global_rest(head_s).origin.y / h_t
	var skel_path: String = str(anchor.get_path_to(skel))
	for clip_name in src_ap.get_animation_list():
		lib.add_animation(clip_name, _retarget_clip(src_ap.get_animation(clip_name), src_skel, skel, skel_path, fit))
	src_root.free()
	return {"library": lib, "fit": fit}

static func _retarget_clip(src: Animation, src_skel: Skeleton3D, dst_skel: Skeleton3D, skel_path: String, fit: float) -> Animation:
	var out: Animation = Animation.new()
	out.length = src.length
	out.loop_mode = src.loop_mode
	out.step = src.step
	for t in range(src.get_track_count()):
		var type: int = src.track_get_type(t)
		if type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D:
			continue
		var bone: String = (src.track_get_path(t) as NodePath).get_subname(0)
		var bs: int = src_skel.find_bone(bone)
		var bt: int = dst_skel.find_bone(bone)
		if bs < 0 or bt < 0:
			continue
		var track: int = out.add_track(type)
		out.track_set_path(track, NodePath("%s:%s" % [skel_path, bone]))
		out.track_set_interpolation_type(track, src.track_get_interpolation_type(t))
		var g_s: Quaternion = src_skel.get_bone_global_rest(bs).basis.get_rotation_quaternion()
		var g_t: Quaternion = dst_skel.get_bone_global_rest(bt).basis.get_rotation_quaternion()
		var r_s: Quaternion = src_skel.get_bone_rest(bs).basis.get_rotation_quaternion()
		var r_t: Quaternion = dst_skel.get_bone_rest(bt).basis.get_rotation_quaternion()
		var parent_s: int = src_skel.get_bone_parent(bs)
		var parent_t: int = dst_skel.get_bone_parent(bt)
		var p_s: Quaternion = src_skel.get_bone_global_rest(parent_s).basis.get_rotation_quaternion() if parent_s >= 0 else Quaternion.IDENTITY
		var p_t: Quaternion = dst_skel.get_bone_global_rest(parent_t).basis.get_rotation_quaternion() if parent_t >= 0 else Quaternion.IDENTITY
		var rest_origin_s: Vector3 = src_skel.get_bone_rest(bs).origin
		var rest_origin_t: Vector3 = dst_skel.get_bone_rest(bt).origin
		for k in range(src.track_get_key_count(t)):
			var time: float = src.track_get_key_time(t, k)
			if type == Animation.TYPE_ROTATION_3D:
				var q: Quaternion = src.track_get_key_value(t, k)
				var delta: Quaternion = r_s.inverse() * q
				var world: Quaternion = g_s * delta * g_s.inverse()
				var mapped: Quaternion = g_t.inverse() * world * g_t
				out.rotation_track_insert_key(track, time, (r_t * mapped).normalized())
			else:
				var pos: Vector3 = src.track_get_key_value(t, k)
				var moved: Vector3 = p_t.inverse() * (p_s * (pos - rest_origin_s)) / fit
				out.position_track_insert_key(track, time, rest_origin_t + moved)
	return out

# ---- springs --------------------------------------------------------------------------------
# The addon updates spring chains through a skeleton modifier every frame; a fixed physics step
# keeps a long frame from stretching the hair. Chains beyond the joint cap are left out, and
# LOW (or a cap of 0) leaves the hair rigid.
static func _setup_springs(player: Node, root: Node3D, skel: Skeleton3D) -> void:
	var secondary: Node = root.get_node_or_null("secondary")
	if secondary == null or skel == null:
		return
	skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	if not secondary.has_meta("vrm_all_chains"):
		secondary.set_meta("vrm_all_chains", (secondary.get("spring_bones") as Array).duplicate())
	var all_chains: Array = secondary.get_meta("vrm_all_chains")
	var cap: int = int(player.data_store.tuning_get("vrm_spring_joints", 24.0)) if player.data_store != null else 24
	if _tier(player) == 0:
		cap = 0
	var chains: Array = secondary.get("spring_bones")
	var wanted: Array = []
	var used: int = 0
	for chain in all_chains:
		var joints: int = (chain.joint_nodes as PackedStringArray).size()
		if used + joints <= cap:
			wanted.append(chain)
			used += joints
	if wanted.size() == chains.size() and wanted == Array(chains):
		return
	chains.clear()
	for chain in wanted:
		chains.append(chain)
	# The addon rebuilds its runtime chains on the next tick when this is set.
	secondary.set("colliders_changed", true)
	secondary.set_meta("vrm_spring_joints", used)

static func spring_joints(root: Node) -> int:
	var secondary: Node = root.get_node_or_null("secondary") if root != null else null
	return int(secondary.get_meta("vrm_spring_joints", 0)) if secondary != null else 0

# A teleport or respawn must not whip the hair: put every tail back on its bone.
static func reset_springs(root: Node) -> void:
	if not is_fighter(root):
		return
	var secondary: Node = root.get_node_or_null("secondary")
	var skel: Skeleton3D = _skeleton(root)
	if secondary == null or skel == null:
		return
	var states: Array = secondary.get("spring_bones_internal")
	var centers: PackedInt32Array = secondary.get("springs_centers")
	var inverses: Array = secondary.get("center_transforms_inv")
	for i in range(states.size()):
		var center_inv: Transform3D = inverses[centers[i]] if i < centers.size() and centers[i] < inverses.size() else Transform3D.IDENTITY
		for verlet in states[i].verlets:
			var world_tail: Vector3 = verlet.get_global_pose(skel) * (verlet.bone_axis * verlet.length)
			verlet.current_tail = center_inv * world_tail
			verlet.prev_tail = verlet.current_tail
