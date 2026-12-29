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
const TargetFace = preload("res://target_face.gd")
const MODEL_DIR: String = "res://models/vrm"
const CLIP_SOURCES: Array[String] = ["res://models/demo_fighter.glb", "res://models/hero.glb"]
const PALETTE_SIZE: int = 48
# A VRM faces +Z in its own frame; our fighters face -Z (the hero GLB has a turned armature).
const FACING_TURN: float = PI
const FRAME_TURN: Quaternion = Quaternion(0.0, 1.0, 0.0, 0.0) # 180 degrees about Y

const FACE_GLSL: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
// Eyes, brows and mouth of a VRM fighter: one small atlas, never lit, no ink pass.
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
instance uniform vec4 hit_flash : instance_index(3);
instance uniform float fpp_near : instance_index(8) = 0.0;
// Stepped expression: x eye opening (1 open .. 0 shut), y brow shift (m, + up), z mouth opening (1 = as drawn), w win grin (drawn mouths only).
instance uniform vec4 expr : instance_index(10) = vec4(1.0, 0.0, 1.0, 0.0);
// Look target: xy = direction in the face mesh's axes (-1..1), z = how far the iris may travel (m).
instance uniform vec4 look : instance_index(13) = vec4(0.0);
// A5: how far the eye highlight stays put (0 = follows the iris half as far, 1 = pinned), lash/brow outline width in uv.
uniform float hl_pin = 0.0;
uniform float lash_w = 0.0;
varying float v_feat;
// Roster eye pass: drawn eyes on a card (features 6 left / 7 right, UV = 0.5 + (outward, up) m / 0.1) and a brow strip (8).
uniform vec4 eye_open = vec4(0.02, 0.006, 0.004, 0.12);  // half width, opening above / below the corner line, slant
uniform vec4 eye_line = vec4(0.0026, 0.0008, 0.18, 3.0); // upper / lower line width, wing (share of half width), lid power
uniform vec4 eye_iris = vec4(0.0046, 0.0016, 0.0, 0.0005); // iris / pupil radius, iris centre x, y
uniform vec2 eye_move = vec2(0.45, 0.4);                 // share of the look travel, share of the brow travel
uniform vec4 eye_iris_col : source_color = vec4(1.0);
uniform vec4 eye_iris_dark : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 eye_white : source_color = vec4(1.0);
uniform vec4 eye_lid : source_color = vec4(0.5, 0.4, 0.35, 1.0);
uniform vec4 eye_ink : source_color = vec4(0.05, 0.04, 0.04, 1.0);

// The drawn mouth (feature 9, same card units): half width, frown, line width, opening at value 2; lip stroke half width + distance.
uniform vec4 mouth_shape = vec4(0.024, 0.004, 0.0022, 0.007);
uniform vec2 mouth_lip = vec2(0.008, 0.008);
uniform vec4 mouth_teeth : source_color = vec4(0.8, 0.76, 0.7, 1.0);
uniform vec4 mouth_inside : source_color = vec4(0.15, 0.06, 0.07, 1.0);

// 1 where d > 0, with a one-pixel soft edge.
float ink_edge(float d, float px) {
	return clamp(d / px + 0.5, 0.0, 1.0);
}

// A hard mouth line, corners down. value: 1 closed as drawn, below 1 pressed tighter, above 1 open with clenched teeth.
// grin 1 turns the corners up (the win grin).
vec4 drawn_mouth(vec2 p, float value, float grin) {
	float u = p.x / mouth_shape.x;
	float au = abs(u);
	float px = max(fwidth(p.y), 0.00002);
	float bend = mix(-mouth_shape.y, mouth_shape.y * 0.9, grin);
	float line = bend * u * u;
	float gap = max(value - 1.0, 0.0) * mouth_shape.w * max(1.0 - u * u, 0.0);
	float up = line + gap * 0.35;
	float lo = line - gap * 0.65;
	float w = mouth_shape.z * mix(1.0, 0.45, smoothstep(0.2, 1.0, au)) * step(au, 1.0) * mix(1.15, 1.0, step(1.0, value));
	float ink = max(ink_edge(w * 0.5 - abs(p.y - up), px), ink_edge(w * 0.5 - abs(p.y - lo), px)) * step(au, 1.0);
	float hole = ink_edge(up - p.y, px) * ink_edge(p.y - lo, px) * step(0.0002, gap) * step(au, 1.0);
	// The short stroke under the lower lip goes down with the jaw.
	float ly = -mouth_lip.y - max(value - 1.0, 0.0) * mouth_shape.w * 0.65;
	float lu = abs(p.x) / max(mouth_lip.x, 0.0001);
	ink = max(ink, ink_edge(mouth_shape.z * 0.32 * (1.0 - lu * lu) - abs(p.y - ly), px) * step(lu, 1.0) * step(0.0002, mouth_lip.x));
	if (max(ink, hole) < 0.5) {
		return vec4(0.0);
	}
	// Teeth: the upper part of the opening, one gap line between the rows.
	float teeth = step(lo + (up - lo) * 0.28, p.y);
	vec3 c = mix(mouth_inside.rgb, mouth_teeth.rgb, teeth);
	return vec4(mix(c, eye_ink.rgb, ink), 1.0);
}

// One drawn eye. The upper lid comes down onto the lower one as expr.x falls, so shut = one closed lid line, no hole.
vec4 drawn_eye(vec2 p, float side, float opening, vec2 look_m) {
	float hw = eye_open.x;
	float u = p.x / hw;
	float au = abs(u);
	float y = p.y - eye_open.w * p.x;
	float px = max(fwidth(p.y), 0.00002);
	float o = clamp((opening - 0.08) / 0.92, 0.0, 1.0);
	float inside = step(au, 1.0);
	float lo = -eye_open.z * (1.0 - min(au * au, 1.0));
	float up_full = eye_open.y * (1.0 - pow(min(au, 1.0), eye_line.w));
	float up = mix(lo, up_full, o);
	float taper = clamp((1.0 + eye_line.z - au) / max(eye_line.z, 0.01), 0.0, 1.0);
	float lid_w = eye_line.x * mix(0.65, 1.0, smoothstep(-1.0, 0.6, u)) * taper;
	float low_w = eye_line.y * smoothstep(-0.7, 0.5, u) * inside;
	float cover = ink_edge(y - (lo - low_w), px) * ink_edge(up_full + lid_w - y, px) * step(au, 1.0 + eye_line.z);
	if (cover < 0.5) {
		return vec4(0.0);
	}
	vec3 c = eye_lid.rgb;
	float open_here = inside * ink_edge(y - lo, px) * ink_edge(up - y, px);
	// White, darker under the lid.
	vec3 ball = mix(eye_white.rgb, eye_white.rgb * vec3(0.5, 0.48, 0.52), ink_edge(y - (up - eye_open.y * 0.35), px));
	vec2 centre = vec2(eye_iris.z + clamp(look_m.x * side, eye_iris.x - hw * 0.8, hw * 0.8 - eye_iris.x), eye_iris.w + look_m.y);
	centre.y = mix((lo + up) * 0.5, centre.y, o);
	float r = length(vec2(p.x, y) - centre);
	float rp = px * 1.2;
	float iris = ink_edge(eye_iris.x - r, rp);
	vec3 ic = mix(eye_iris_col.rgb, eye_iris_dark.rgb, max(ink_edge(r - eye_iris.x * 0.8, rp), ink_edge(y - centre.y - eye_iris.x * 0.3, rp) * 0.6));
	ic = mix(ic, eye_iris_dark.rgb * 0.35, ink_edge(eye_iris.y - r, rp));
	c = mix(c, mix(ball, ic, iris), open_here);
	c = mix(c, eye_ink.rgb, ink_edge(y - (lo - low_w), px) * ink_edge(lo - y, px) * step(0.00001, low_w));
	c = mix(c, eye_ink.rgb, ink_edge(y - (up - lid_w * 0.25), px) * ink_edge(up + lid_w - y, px));
	return vec4(c, 1.0);
}
void vertex() {
	int feat = int(UV2.x + 0.5);
	v_feat = float(feat);
	if (feat == 1 || feat == 4 || feat == 5) {
		VERTEX.y -= UV2.y * (1.0 - expr.x);
		if (feat >= 4) {
			// The iris slides inside the white; the highlight follows it half as far and sits above it (no alpha tricks).
			float follow = feat == 4 ? 1.0 : 0.5 * (1.0 - hl_pin);
			VERTEX.xy += look.xy * look.z * follow * expr.x;
			VERTEX += NORMAL * (feat == 4 ? 0.0004 : 0.0008);
		}
	} else if (feat == 2) {
		VERTEX.y += expr.y;
	} else if (feat == 3) {
		VERTEX.y -= UV2.y * (1.0 - expr.z);
	} else if (feat == 8) {
		VERTEX.y += expr.y * eye_move.y;
		VERTEX += NORMAL * (max(expr.y, 0.0) * 0.7 + 0.0004); // up the slope of the forehead, never under the skin
	}
}
void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 c = t.rgb;
	if (v_feat > 8.5) {
		vec4 m = drawn_mouth((UV - vec2(0.5)) * 0.1, expr.z, expr.w);
		if (m.a < 0.5) {
			discard;
		}
		c = m.rgb;
	} else if (v_feat > 7.5) {
		c = eye_ink.rgb;
	} else if (v_feat > 5.5) {
		vec4 e = drawn_eye((UV - vec2(0.5)) * 0.1, v_feat < 6.5 ? 1.0 : -1.0, expr.x, look.xy * look.z * eye_move.x);
		if (e.a < 0.5) {
			discard;
		}
		c = e.rgb;
	} else if (t.a < 0.5) {
		// Thicker lash / brow line: a transparent texel next to a dark one is painted ink (eye whites and iris excluded).
		float near = 0.0;
		if (lash_w > 0.0 && v_feat < 1.5) {
			vec2 d = vec2(lash_w);
			vec4 a = texture(atlas, UV + vec2(d.x, 0.0));
			vec4 b = texture(atlas, UV - vec2(d.x, 0.0));
			vec4 e = texture(atlas, UV + vec2(0.0, d.y));
			vec4 f = texture(atlas, UV - vec2(0.0, d.y));
			near = max(max(a.a * step(dot(a.rgb, vec3(0.333)), 0.25), b.a * step(dot(b.rgb, vec3(0.333)), 0.25)), max(e.a * step(dot(e.rgb, vec3(0.333)), 0.25), f.a * step(dot(f.rgb, vec3(0.333)), 0.25)));
		}
		if (near < 0.5) {
			discard;
		}
		c = vec3(0.03, 0.02, 0.04);
	}
	if (hit_flash.a > 0.001) {
		c = mix(c, hit_flash.rgb, hit_flash.a);
	}
	ALBEDO = GRADE_VIEW(c);
}
"""

static var _libraries: Dictionary = {}
static var _face_shader: Shader = null
static var _target_face_shader: Shader = null
static var _face_materials: Dictionary = {}
static var _thick_cache: Dictionary = {} # "<source mesh id>:<extra>" -> thickened prop mesh (see _thickened)

# Drops the cached libraries and shared materials (tests call this before quitting).
static func clear_caches() -> void:
	_libraries.clear()
	_face_materials.clear()
	_thick_cache.clear()
	_face_shader = null
	_target_face_shader = null
	_moves.clear()
	_library_moves.clear()

static func is_fighter(root: Node) -> bool:
	return root != null and is_instance_valid(root) and root.has_meta("vrm_fighter")

static func is_fighter_path(path: String) -> bool:
	return path.ends_with(".fighter.scn")

# The converted fighters that ship: base models by name, then the roster by its "slot" (data/roster/<id>.json).
static func available() -> PackedStringArray:
	var keys: PackedStringArray = PackedStringArray()
	for f in DirAccess.get_files_at(MODEL_DIR):
		var plain: String = f.trim_suffix(".remap")
		if plain.ends_with(".fighter.scn"):
			keys.append("%03d|%s/%s" % [_roster_slot(plain.trim_suffix(".fighter.scn")), MODEL_DIR, plain])
	keys.sort()
	var found: PackedStringArray = PackedStringArray()
	for k in keys:
		found.append(k.get_slice("|", 1))
	return found

static var _slots: Dictionary = {} # model name -> roster slot, read once

static func _roster_slot(model_name: String) -> int:
	if not _slots.has(model_name):
		var data_path: String = "res://data/roster/%s.json" % model_name.to_lower()
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(data_path)) if FileAccess.file_exists(data_path) else null
		_slots[model_name] = int((parsed as Dictionary).get("slot", 0)) if parsed is Dictionary else 0
	return int(_slots[model_name])

# The vrm_model slider value of a fighter scene: its roster slot (0 = the base model). Not a list index, so a fighter
# added later never changes who a saved value points at.
static func slider_value(path: String) -> int:
	return _roster_slot(path.get_file().trim_suffix(".remap").trim_suffix(".fighter.scn"))

# The game's original fighters (Void Wanderer, Gilded Veil, Ink-Vein Oni, Eclipse Sovereign) have slots of their own; their
# json names the Blender model they always had. "" = not such a slot.
static var _originals: Dictionary = {} # slot -> model path, read once
static var _outfits: Dictionary = {}   # model path -> the style of its Slot_* pieces (json "outfit")

static func original_path(slot: int) -> String:
	if _originals.is_empty():
		for f in DirAccess.get_files_at("res://data/roster"):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/roster/%s" % f)) if f.ends_with(".json") else null
			if parsed is Dictionary and str((parsed as Dictionary).get("model", "")) != "":
				_originals[int((parsed as Dictionary)["slot"])] = str((parsed as Dictionary)["model"])
				_outfits[str((parsed as Dictionary)["model"])] = str((parsed as Dictionary).get("outfit", "HERO"))
	return str(_originals.get(slot, ""))

# What an original wears when he was picked by slot; "" = the profile's own clothing choice stands.
static func outfit_for(path: String, data_store: Object, slider: String = "vrm_model", forced_slot: int = -1) -> String:
	if data_store == null or data_store.tuning_get("fighter_model", 0.0) < 0.5:
		return ""
	var slot: int = forced_slot if forced_slot >= 0 else int(round(data_store.tuning_get(slider, 0.0)))
	return str(_outfits.get(path, "")) if original_path(slot) == path and path != "" else ""

# Tab 8 "Fighter model": while it is on, the procedural fighter models resolve to a converted VRM, picked by
# the "vrm_model" slider (the rival passes "vrm_rival_model") = roster slot; an empty slot gives the base. A model that is
# already a VRM, or a user file, is left alone.
# forced_slot >= 0 beats the slider (a PvP challenger's own pick).
static func override_path(path: String, data_store: Object, slider: String = "vrm_model", forced_slot: int = -1) -> String:
	if data_store == null or data_store.tuning_get("fighter_model", 0.0) < 0.5:
		return path
	if is_fighter_path(path) or not path.begins_with("res://models/"):
		return path
	var list: PackedStringArray = available()
	if list.is_empty():
		return path
	var slot: int = forced_slot if forced_slot >= 0 else int(round(data_store.tuning_get(slider, 0.0)))
	if original_path(slot) != "" and ResourceLoader.exists(original_path(slot)):
		return original_path(slot)
	for candidate in list:
		if slot > 0 and slider_value(candidate) == slot:
			return _target_model(candidate, data_store)
	return list[0]

# The TARGET tier has a model of its own for Varkhen (tools/roster/build_target.sh).
static func _target_model(path: String, data_store: Object) -> String:
	if data_store.quality_tier_index() != data_store.TARGET_TIER:
		return path
	var own: String = "%s/target/%s_B.fighter.scn" % [MODEL_DIR, path.get_file().get_slice(".", 0)]
	return own if ResourceLoader.exists(own) else path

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
	_borrowed_body(player, root, skel)
	root.set_meta("vrm_fit", fit)
	return fit

# Called when the tier or a slider changed.
static func refresh(player: Node) -> void:
	var root: Node3D = player.custom_model_root
	if not is_fighter(root):
		return
	apply_lod(player, root)
	_setup_springs(player, root, _skeleton(root))
	retarget(player, root, _skeleton(root))
	_borrowed_body(player, root, _skeleton(root))

static func apply_lod(player: Node, root: Node3D) -> void:
	var meta: Dictionary = root.get_meta("vrm_fighter")
	var low_meshes: Dictionary = meta.get("low_meshes", {})
	# The 6k LOD breaks the hair into shards; LOW wears the full mesh unless Tab 8 turns vrm_low_full_mesh off.
	var low: bool = _tier(player) == 0 and not (player.data_store != null and player.data_store.tuning_bool("vrm_low_full_mesh", true))
	var owner: String = str(root.get_meta("vrm_owner", "hero"))
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh is ImmediateMesh:
			continue # the stroke of a fist (target_smear.gd), not a piece of him
		var want: Mesh = low_meshes[String(mi.name)] if low and low_meshes.has(String(mi.name)) else mi.get_meta("vrm_high_mesh", mi.mesh)
		if mi.has_meta("vrm_thick"):
			want = _thickened(player, mi, meta, want, low and low_meshes.has(String(mi.name)))
		if mi.mesh != want:
			mi.mesh = want
		if (meta.get("props", {}) as Dictionary).has(String(mi.name)): # only props: slot / FPP visibility is not ours
			mi.visible = prop_shown(player, meta, String(mi.name))
		_apply_materials(player, mi, meta, owner)

# Roster props with slab sides (vrm_converter.gd meta "vrm_thick": +1 / -1 / 0 per vertex): the prop's "thick_slider"
# (Tab 8, cm) is its minimum total thickness. Past the built "thick_base_cm" the two faces move apart along rest Z,
# rebuilt on the CPU only when the value changes (cached per source mesh and value): nothing per frame, no shader change,
# and the ink hull follows because it is drawn from the same mesh.
static func _thickened(player: Node, mi: MeshInstance3D, meta: Dictionary, src: Mesh, low: bool) -> Mesh:
	var spec: Dictionary = (meta.get("props", {}) as Dictionary).get(String(mi.name), {})
	var ds: Object = player.data_store
	if ds == null or not spec.has("thick_slider") or not (src is ArrayMesh) or src.get_surface_count() != 1:
		return src
	var base_cm: float = float(spec.get("thick_base_cm", 0.0))
	var extra: float = maxf(ds.tuning_get(str(spec["thick_slider"]), base_cm) - base_cm, 0.0) * 0.005 # total cm -> m per face
	if extra <= 0.0:
		return src
	var key: String = "%d:%d" % [src.get_instance_id(), int(round(extra * 100000.0))]
	if _thick_cache.has(key):
		return _thick_cache[key]
	var sides: PackedFloat32Array = (mi.get_meta("vrm_thick") as Dictionary).get("low" if low else "high", PackedFloat32Array())
	var arrays: Array = src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if sides.size() != verts.size():
		return src
	for i in range(verts.size()):
		var p: Vector3 = verts[i]
		p.z += sides[i] * extra
		verts[i] = p
	arrays[Mesh.ARRAY_VERTEX] = verts
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if arrays[Mesh.ARRAY_CUSTOM0] != null else 0)
	out.surface_set_material(0, src.surface_get_material(0))
	out.surface_set_name(0, src.surface_get_name(0))
	_thick_cache[key] = out
	return out

# Roster props (data/roster/<id>.json "props"): each has a Tab 8 show slider and a LOW-tier keep slider.
static func prop_shown(player: Node, meta: Dictionary, node_name: String) -> bool:
	var props: Dictionary = meta.get("props", {})
	if not props.has(node_name):
		return true
	var ds: Object = player.data_store
	if ds == null:
		return true
	var spec: Dictionary = props[node_name]
	if not ds.tuning_bool(str(spec.get("slider", "")), true):
		return false
	return _tier(player) != 0 or ds.tuning_bool(str(spec.get("low_slider", "")), false)

static func _apply_materials(player: Node, mi: MeshInstance3D, meta: Dictionary, owner: String = "hero") -> void:
	var cel: ShaderMaterial = _cel_material(player, meta, true, owner)
	var flat: ShaderMaterial = _cel_material(player, meta, false, owner)
	for s in range(mi.mesh.get_surface_count()):
		var sname: String = mi.mesh.surface_get_name(s)
		if sname == VrmMap.SURFACE_CEL:
			mi.set_surface_override_material(s, cel)
		elif sname == VrmMap.SURFACE_FLAT:
			mi.set_surface_override_material(s, flat)
		elif sname == VrmMap.SURFACE_FACE:
			mi.set_surface_override_material(s, _face_material(meta, player, owner))
	apply_a5(player, _face_material(meta, player, owner), [cel, flat], meta)

# Texture mode needs the atlas; Tab 8 "vrm_albedo" can force palette (1) or texture (2) over the model's own default.
static func texture_mode(player: Node, meta: Dictionary) -> bool:
	var forced: int = int(player.data_store.tuning_get("vrm_albedo", 0.0)) if player.data_store != null else 0
	var wanted: bool = forced == 2 or (forced == 0 and str(meta.get("albedo_mode", "palette")) == "texture")
	return wanted and ResourceLoader.exists(str(meta.get("albedo_atlas", "")))

static func albedo_path(player: Node, meta: Dictionary) -> String:
	var low: String = str(meta.get("albedo_atlas_low", ""))
	if _tier(player) == 0 and ResourceLoader.exists(low):
		return low
	return str(meta.get("albedo_atlas", ""))

# One palette material per model AND owner (hero / rival never share one, even on the same model), registered with
# the player's cel-material cache so every Tab 8 slider and tier change reaches it (character_body_3d.gd: _sync_cel_materials).
static func _cel_material(player: Node, meta: Dictionary, outline: bool, owner: String = "hero") -> ShaderMaterial:
	var key: String = "vrm:%s:%s:%s" % [owner, str(meta.get("name", "")), "ink" if outline else "flat"]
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
		mat.set_shader_parameter("face_vrm", 1.0)
		mat.set_shader_parameter("ink_palette", colors)
		mat.set_shader_parameter("ink_kind", kinds)
		if not outline:
			mat.set_meta("no_outline", true)
		cache[key] = mat
		player._sync_cel_materials()
	var proxy_face: bool = player.data_store.tuning_get("vrm_face_mode", 0.0) > 0.5 or (meta.get("eyes", {}) as Dictionary).has("own_head") # a modelled face is lit by its own shape
	mat.set_shader_parameter("face_vrm", 0.0 if proxy_face else 1.0)
	mat.set_shader_parameter("face_proxy", 1.0 if proxy_face else 0.0)
	mat.set_shader_parameter("ic_own_accent", 1.0 if bool(meta.get("ink_comic_own_accent", false)) else 0.0)
	if str(meta.get("roster", "")).begins_with("target/"): # his plates carry marks of their own (tools/roster/mark_metal.gd)
		mat.set_shader_parameter("tg_marked", 1.0)
		mat.set_shader_parameter("tg_wear", load("res://models/vrm/target/metal_wear.png"))
	# Block H 1c: a painted roster face (skin read from the atlas, own skin in Ink Comic); the sample keeps palette skin.
	var painted: bool = bool(meta.get("skin_painted", false))
	mat.set_shader_parameter("skin_tex", 1.0 if painted else 0.0)
	mat.set_shader_parameter("ic_own_skin", 1.0 if bool(meta.get("ink_comic_own_skin", false)) else 0.0)
	mat.set_shader_parameter("ic_skin_tint", Color.html(str(meta.get("ic_skin_tint", "#FFFFFF"))))
	mat.set_shader_parameter("face_rim", player.data_store.tuning_get("roster_face_rim", 0.15) if painted and player.data_store != null else 1.0)
	mat.next_pass = player.vrm_ink_pass() if outline else null
	if player.data_store != null:
		mat.set_shader_parameter("hair_rim_boost", player.data_store.tuning_get("vrm_hair_rim", 1.8))
		mat.set_shader_parameter("albedo_floor", player.data_store.tuning_get("vrm_black_floor", 0.07))
		var hands: float = player.data_store.tuning_get("vrm_hand_outline", 1.4)
		player.outline_mat.set_shader_parameter("hand_boost", hands)
		player.vrm_outline_mat.set_shader_parameter("hand_boost", hands)
		player.vrm_outline_mat.set_shader_parameter("hull_cull", player.data_store.tuning_get("vrm_hull_cull", 0.4))
	# A texture that fails to load must never reach the shader as a null sampler: the surface drops to its palette colours.
	var atlas: Texture2D = null
	if texture_mode(player, meta):
		var atlas_path: String = albedo_path(player, meta)
		if ResourceLoader.exists(atlas_path):
			atlas = load(atlas_path) as Texture2D
		if atlas == null:
			push_warning("VRM albedo atlas failed to load, using palette colours: " + atlas_path)
	if atlas != null:
		mat.set_shader_parameter("use_albedo_tex", 1.0)
		mat.set_shader_parameter("albedo_tex", atlas)
	else:
		mat.set_shader_parameter("use_albedo_tex", 0.0)
		mat.set_shader_parameter("albedo_tex", null)
	return mat

static func _face_material(meta: Dictionary, player: Node, owner: String = "hero") -> ShaderMaterial:
	var path: String = str(meta.get("face_atlas", ""))
	var low: String = str(meta.get("face_atlas_low", ""))
	if _tier(player) == 0 and ResourceLoader.exists(low):
		path = low
	var drawn: bool = path.contains("/target/") # every wearer of a drawn face has expressions of his own
	var key_now: String = path + (":" + owner if drawn else "")
	if _face_materials.has(key_now):
		return _face_materials[key_now]
	if _face_shader == null:
		_face_shader = Shader.new()
		_face_shader.code = FACE_GLSL
	if drawn and _target_face_shader == null:
		_target_face_shader = Shader.new()
		_target_face_shader.code = (load("res://target_face.gdshader") as Shader).code.replace("//FX_LIGHT_GLSL", (load("res://fx_rig.gd") as GDScript).get("LIGHT_GLSL"))
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _target_face_shader if drawn else _face_shader
	if drawn:
		mat.set_meta("body", _cel_material(player, meta, true, owner))
		mat.set_shader_parameter("v", TargetFace.pack(TargetFace.face("calm")))
	if ResourceLoader.exists(path):
		mat.set_shader_parameter("atlas", load(path))
	var eyes: Dictionary = meta.get("eyes", {}) # drawn roster eyes (vrm_converter.gd _eye_uniforms)
	for key in eyes:
		mat.set_shader_parameter(key, eyes[key])
	_face_materials[key_now] = mat
	return mat

# Gate helper: every texture a fighter surface samples is a real picture. A missing or failed texture shows up as
# a null sampler, a 1 px stub or one flat colour; the list names each surface that falls back to one.
static func audit_materials(root: Node) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat: ShaderMaterial = mi.get_surface_override_material(s) as ShaderMaterial
			if mat == null or mat.shader == null:
				continue
			var needed: PackedStringArray = PackedStringArray()
			var declared: Dictionary = {}
			for u in mat.shader.get_shader_uniform_list():
				declared[str(u["name"])] = true
			if declared.has("atlas"):
				needed.append("atlas")
			if declared.has("albedo_tex") and float(mat.get_shader_parameter("use_albedo_tex")) > 0.5:
				needed.append("albedo_tex")
			if declared.has("sdf_face_tex") and float(mat.get_shader_parameter("face_vrm")) > 0.5:
				needed.append("sdf_face_tex")
			for uname in needed:
				var where: String = "%s surface %d %s" % [mi.name, s, uname]
				var tex: Texture2D = mat.get_shader_parameter(uname) as Texture2D
				if tex == null:
					problems.append(where + ": no texture")
				elif tex.get_width() < 8 or tex.get_height() < 8:
					problems.append(where + ": %dx%d stub" % [tex.get_width(), tex.get_height()])
				elif _flat_texture(tex):
					problems.append(where + ": one flat colour")
	return problems

static func _flat_texture(tex: Texture2D) -> bool:
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return false
	if img.is_compressed():
		if img.decompress() != OK:
			return false
	var first: Color = img.get_pixel(0, 0)
	for i in range(1, 24):
		var c: Color = img.get_pixel(int(img.get_width() * float(i) / 24.0) % img.get_width(), int(img.get_height() * fposmod(float(i) * 0.37, 1.0)) % img.get_height())
		if absf(c.r - first.r) + absf(c.g - first.g) + absf(c.b - first.b) > 0.06:
			return false
	return true

# A5 sliders into the face + cel materials of a VRM fighter (cheap: a handful of uniforms). A roster fighter scales
# them with its own "a5_scale" (Varkhen: no blush, a thin lash line), so the Tab 8 sliders still move every fighter.
static func apply_a5(player: Node, face_mat: ShaderMaterial, cel_mats: Array, meta: Dictionary = {}) -> void:
	var ds: Object = player.data_store
	if ds == null:
		return
	var own: Dictionary = meta.get("a5", {})
	if face_mat != null:
		face_mat.set_shader_parameter("hl_pin", ds.tuning_get("a5_eye_pin", 1.0))
		face_mat.set_shader_parameter("lash_w", ds.tuning_get("a5_lash_w", 0.004) * float(own.get("lash_w", 1.0)))
	for m in cel_mats:
		var mat: ShaderMaterial = m
		mat.set_shader_parameter("a5_face", Vector4(ds.tuning_get("a5_blush", 0.9) * float(own.get("blush", 1.0)), ds.tuning_get("a5_under_eye", 0.7) * float(own.get("under_eye", 1.0)), ds.tuning_get("a5_forehead_shadow", 0.9), 0.0))
		mat.set_shader_parameter("a5_look", Vector4(ds.tuning_get("a5_core_shadow", 0.5), ds.tuning_get("a5_rim_shadow", 1.0), 0.0, 0.0))

# ---- clips ------------------------------------------------------------------------------
# Clips that go on until something else plays. The GLBs carry no loop flag: without this a fighter froze after one breath
# and one stride (found in Block M2).
const LOOPS: Array[String] = ["idle", "fist_idle", "fist_idle_fpp", "guard_sway", "run_stride", "walk_prowl"]

static func set_loops(ap: AnimationPlayer) -> void:
	for clip in LOOPS:
		if ap != null and ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR

# Block M2: a roster fighter's own movement, data/roster/<id>.json "moves":
#   "file"   the baked clips (tools/roster/build_moves.py), same skeleton as the shared ones
#   "tap"    the clip of each tap of the three-hit string; "heavy" the clips heavy blows alternate
#   "clips"  {game clip name: {"clip": name in the file, "speed", "hold" (drawings held N frames at 24/s), "lean" (deg, + = forward),
#            "trail" (deg the scarf bones lift back: LOW has no spring bones), "limb" (the bone that strikes), "shared": another
#            shared clip to stand in}}
# A name that is not listed keeps the shared clip, so a fighter can start with two clips of his own.
static var _moves: Dictionary = {} # roster id -> the "moves" block

# A movement library of his own, solved on his own skeleton (tools/bake_moves.gd): the names the game asks for -> his clips. Each clip carries hold,
# contact, limb and so on as metadata, which becomes the same table the json "clips" block gives the others.
const Borrowed := preload("res://borrowed_moves.gd")
const LIBRARY_NAMES: Dictionary = {"fist_idle": "idle", "guard_sway": "guard", "walk_prowl": "walk", "run_stride": "run", "dash_lunge": "dash_f", "hit_recoil": "hurt", "ko_collapse": "lose",
	"jab_l": "light_1", "cross_r": "light_2", "hook_heavy": "heavy", "uppercut_launch": "launch", "slash_side": "light_1", "slash_up": "light_2", "slash_down": "heavy",
	"cleave_arc": "cleave", "awaken_roar": "awaken", "air_slam": "slam", "feint_snap": "feint", "win_pose": "win", "parry_deflect_left": "parry", "parry_deflect_right": "parry", "parry_riposte": "riposte", "dual_cast_charge": "cast_hold_1", "dual_cast_release": "cast_fire"}
static var _library_moves: Dictionary = {} # library path -> the "moves" table made of it

static func library_path(meta: Dictionary) -> String:
	var id: String = str(meta.get("roster", ""))
	if not id.begins_with("target/"):
		return ""
	if not _moves.has(id):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/roster/%s.json" % id))
		_moves[id] = (parsed as Dictionary).get("moves", {}) if parsed is Dictionary else {}
	return str((_moves[id] as Dictionary).get("library", ""))

static func has_library(root: Node) -> bool:
	return is_fighter(root) and bool(root.get_meta("vrm_own_moves", false)) and (library_path(root.get_meta("vrm_fighter")) != "" or borrows(root))

# He wears the drawn movement of another one (borrowed_moves.gd).
static func borrows(root: Node) -> bool:
	return bool(root.get_meta("vrm_borrows", false))

static func _library_table(path: String) -> Dictionary:
	if not _library_moves.has(path):
		var lib: AnimationLibrary = load(path) as AnimationLibrary
		var clips: Dictionary = {}
		var names: Dictionary = {}
		for own_name in lib.get_animation_list():
			names[str(own_name)] = str(own_name)
		for game_name in LIBRARY_NAMES:
			names[game_name] = LIBRARY_NAMES[game_name]
			names[game_name + "_fpp"] = str(LIBRARY_NAMES[game_name]) + "_fpp"
		for name in names:
			var anim: Animation = lib.get_animation(names[name])
			var e: Dictionary = {"hold": anim.get_meta("hold", 2), "overlay": 0.0, "authored": true}
			if anim.has_meta("contact"):
				e["contact"] = float(anim.get_meta("contact")) / 24.0
				e["limb"] = anim.get_meta("limb")
			clips[name] = e
		_library_moves[path] = {"tap": ["jab_l", "launch", "light_3"], "heavy": ["hook_heavy"], "clips": clips}
	return _library_moves[path]

# Armed (weapon_mode.gd): "w_" + the usual name, where he has one.
static var _armed_moves: Dictionary = {}

static func _armed_table(table: Dictionary) -> Dictionary:
	if not _armed_moves.has(table):
		var out: Dictionary = table.duplicate()
		for list in ["tap", "heavy"]:
			out[list] = (table[list] as Array).map(func(clip: String) -> String: return "w_" + clip if (table["clips"] as Dictionary).has("w_" + clip) else clip)
		_armed_moves[table] = out
	return _armed_moves[table]

static func moves_of(root: Node) -> Dictionary:
	if not is_fighter(root):
		return {}
	var id: String = str((root.get_meta("vrm_fighter") as Dictionary).get("roster", ""))
	if id == "":
		return {}
	if borrows(root):
		return Borrowed.table(id, _json_moves(id), _library_table(Borrowed.LIB))
	if has_library(root):
		var table: Dictionary = _library_table(library_path(root.get_meta("vrm_fighter")))
		return _armed_table(table) if bool(root.get_meta("armed", false)) else table
	return _json_moves(id) if bool(root.get_meta("vrm_own_moves", false)) else {}

static func _json_moves(id: String) -> Dictionary:
	if id == "":
		return {}
	if not _moves.has(id):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/roster/%s.json" % id))
		_moves[id] = (parsed as Dictionary).get("moves", {}) if parsed is Dictionary else {}
	return _moves[id]

# The entry of one game clip, {} when the fighter wears the shared one.
static func move_of(root: Node, clip: String) -> Dictionary:
	return (moves_of(root).get("clips", {}) as Dictionary).get(clip, {})

# Lays the fighter's own clips over the retargeted shared library.
static func _own_clips(lib: AnimationLibrary, moves: Dictionary, skel: Skeleton3D, skel_path: String) -> void:
	var packed: PackedScene = load(str(moves.get("file", ""))) as PackedScene
	if packed == null:
		push_warning("roster moves: cannot load %s, the shared clips stay" % str(moves.get("file", "")))
		return
	var src_root: Node = packed.instantiate()
	var src_skel: Skeleton3D = _skeleton(src_root)
	var src_ap: AnimationPlayer = src_root.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var fit: float = src_skel.get_bone_global_rest(src_skel.find_bone("Head")).origin.y / maxf(0.01, skel.get_bone_global_rest(skel.find_bone("Head")).origin.y)
	var clips: Dictionary = moves.get("clips", {})
	for game_name in clips:
		var e: Dictionary = clips[game_name]
		if e.has("shared"):
			if lib.has_animation(str(e["shared"])) and not lib.has_animation(game_name):
				lib.add_animation(game_name, lib.get_animation(str(e["shared"])))
			continue
		var from: String = str(e.get("clip", game_name))
		if not src_ap.has_animation(from):
			push_warning("roster moves: no clip %s in %s, the shared one stays" % [from, str(moves["file"])])
			continue
		var anim: Animation = _retarget_clip(src_ap.get_animation(from), src_skel, skel, skel_path, fit, {})
		_shape_clip(anim, skel, skel_path, maxf(0.05, float(e.get("speed", 1.0))), float(e.get("lean", 0.0)), float(e.get("trail", 0.0)))
		if lib.has_animation(game_name):
			lib.remove_animation(game_name)
		lib.add_animation(game_name, anim)
	src_root.free()

# speed: baked into the key times. lean: the whole trunk pitches forward from the spine, the head keeps its level. trail: the
# scarf chains lift back with a ripple down their joints (springs, where they run, take over from here).
static func _shape_clip(anim: Animation, skel: Skeleton3D, skel_path: String, speed: float, lean: float, trail: float) -> void:
	for t in range(anim.get_track_count()):
		var bone: String = anim.track_get_path(t).get_subname(0)
		if lean != 0.0 and anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and (bone == "Spine" or bone == "Neck"):
			var b: int = skel.find_bone(bone)
			var parent_rest: Quaternion = skel.get_bone_global_rest(skel.get_bone_parent(b)).basis.get_rotation_quaternion()
			var pitch := Quaternion(Vector3.RIGHT, deg_to_rad(lean if bone == "Spine" else -lean * 0.8))
			var local: Quaternion = parent_rest.inverse() * pitch * parent_rest
			for k in range(anim.track_get_key_count(t)):
				anim.track_set_key_value(t, k, (local * (anim.track_get_key_value(t, k) as Quaternion)).normalized())
		if speed != 1.0:
			var n: int = anim.track_get_key_count(t)
			for i in range(n):
				var k2: int = i if speed > 1.0 else n - 1 - i # keys never cross each other on the way
				anim.track_set_key_time(t, k2, anim.track_get_key_time(t, k2) / speed)
	anim.length /= speed
	if trail == 0.0:
		return
	for b in range(skel.get_bone_count()):
		var name: String = skel.get_bone_name(b)
		if not name.begins_with("ScarfTail"):
			continue
		var joint: int = int(name.get_slice("_", name.get_slice_count("_") - 1))
		var rest: Quaternion = skel.get_bone_rest(b).basis.get_rotation_quaternion()
		var up: Quaternion = skel.get_bone_global_rest(skel.get_bone_parent(b)).basis.get_rotation_quaternion()
		var track: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("%s:%s" % [skel_path, name]))
		var side: float = 0.0 if name.contains("_L") else 0.9
		for i in range(9):
			var u: float = float(i) / 8.0
			var lift: float = trail * (0.55 if joint == 0 else 0.22) + trail * 0.16 * sin(TAU * u - float(joint) * 0.9 + side)
			anim.rotation_track_insert_key(track, u * anim.length, (up.inverse() * Quaternion(Vector3.RIGHT, deg_to_rad(lift)) * up * rest).normalized())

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
	# First-person clips put the fists where the procedural gauntlets are: drop and spread the arms.
	var drop: float = player.data_store.tuning_get("vrm_fpp_arm_drop", 28.0) if player.data_store != null else 28.0
	var spread: float = player.data_store.tuning_get("vrm_fpp_arm_spread", 14.0) if player.data_store != null else 14.0
	var own: bool = player.data_store == null or player.data_store.tuning_bool("own_moves", true)
	var borrowed: bool = own and Borrowed.wanted(player, meta)
	root.set_meta("vrm_own_moves", own)
	root.set_meta("vrm_borrows", borrowed)
	var key: String = "%s|%s|%d|%d|%s%s" % [source_path, str(meta.get("name", "")), int(round(drop)), int(round(spread)), str(own), "|borrowed" if borrowed else ""]
	if root.get_meta("vrm_clip_key", "") == key and ap.has_animation_library(""):
		return float(root.get_meta("vrm_fit", 1.0))
	root.set_meta("vrm_clip_key", key)
	if not _libraries.has(key):
		_libraries[key] = _build_library(source_path, ap.get_node(ap.root_node), skel, {"drop": drop, "spread": spread}, {} if not own or (has_library(root) and not borrowed) else _json_moves(str(meta.get("roster", ""))))
		if borrowed:
			Borrowed.lay(_libraries[key]["library"], skel, str(ap.get_node(ap.root_node).get_path_to(skel)), _json_moves(str(meta["roster"])), LIBRARY_NAMES)
		elif has_library(root):
			_lay_library(_libraries[key]["library"], library_path(meta))
	var built: Dictionary = _libraries[key]
	if ap.has_animation_library(""):
		ap.remove_animation_library("")
	ap.add_animation_library("", built["library"])
	return float(built["fit"])

static func _build_library(source_path: String, anchor: Node, skel: Skeleton3D, fpp: Dictionary, moves: Dictionary = {}) -> Dictionary:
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
		lib.add_animation(clip_name, _retarget_clip(src_ap.get_animation(clip_name), src_skel, skel, skel_path, fit, fpp if String(clip_name).ends_with("_fpp") else {}))
	src_root.free()
	if not moves.is_empty():
		_own_clips(lib, moves, skel, skel_path)
	for clip in LOOPS:
		if lib.has_animation(clip):
			lib.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	return {"library": lib, "fit": fit}

# His own library over the shared clips, under its own names and under the names the game asks for.
static func _lay_library(lib: AnimationLibrary, path: String) -> void:
	var own: AnimationLibrary = load(path) as AnimationLibrary
	var clips: Dictionary = _library_table(path)["clips"]
	for name in clips:
		var plain: String = str(name).trim_suffix("_fpp")
		var from: String = str(LIBRARY_NAMES.get(plain, plain)) + ("_fpp" if str(name).ends_with("_fpp") else "")
		if lib.has_animation(name):
			lib.remove_animation(name)
		lib.add_animation(name, own.get_animation(from))

static func _retarget_clip(src: Animation, src_skel: Skeleton3D, dst_skel: Skeleton3D, skel_path: String, fit: float, fpp: Dictionary) -> Animation:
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
		# Whole-arm offset for the first-person clips, in the VRM's frame (+Z forward, Arm_L on -X).
		var arm_extra: Quaternion = Quaternion.IDENTITY
		if not fpp.is_empty() and (bone == "Arm_L" or bone == "Arm_R"):
			var side_sign: float = -1.0 if bone == "Arm_L" else 1.0
			arm_extra = Quaternion(Vector3.UP, deg_to_rad(float(fpp["spread"])) * side_sign) * Quaternion(Vector3.RIGHT, deg_to_rad(float(fpp["drop"])))
		var rest_origin_s: Vector3 = src_skel.get_bone_rest(bs).origin
		var rest_origin_t: Vector3 = dst_skel.get_bone_rest(bt).origin
		for k in range(src.track_get_key_count(t)):
			var time: float = src.track_get_key_time(t, k)
			if type == Animation.TYPE_ROTATION_3D:
				var q: Quaternion = src.track_get_key_value(t, k)
				var delta: Quaternion = r_s.inverse() * q
				var world: Quaternion = g_s * delta * g_s.inverse()
				# The VRM faces +Z in its own frame, the procedural rig -Z: turn the pose half way round.
				var turned: Quaternion = arm_extra * (FRAME_TURN * world * FRAME_TURN.inverse())
				var mapped: Quaternion = g_t.inverse() * turned * g_t
				out.rotation_track_insert_key(track, time, (r_t * mapped).normalized())
			else:
				var pos: Vector3 = src.track_get_key_value(t, k)
				var moved: Vector3 = p_t.inverse() * (FRAME_TURN * (p_s * (pos - rest_origin_s))) / fit
				out.position_track_insert_key(track, time, rest_origin_t + moved)
	return out

# ---- springs --------------------------------------------------------------------------------
# The addon updates spring chains through a skeleton modifier every frame; a fixed physics step
# keeps a long frame from stretching the hair. Chains beyond the joint cap are left out, and
# LOW (or a cap of 0) leaves the hair rigid.
static func _setup_springs(player: Node, root: Node3D, skel: Skeleton3D) -> void:
	var secondary: Node = root.get_node_or_null("secondary")
	if skel != null and _target_cloth(player, root, skel):
		return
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

# The TARGET tier's own fighter brings its own cloth and hair (target_cloth.gd); the add-on's springs stand still on him.
static func _target_cloth(player: Node, root: Node3D, skel: Skeleton3D) -> bool:
	if not str((root.get_meta("vrm_fighter") as Dictionary).get("roster", "")).begins_with("target/"):
		return false
	if skel.get_node_or_null("TargetCloth") == null:
		skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
		var body: SkeletonModifier3D = (load("res://target_body.gd") as GDScript).new()
		body.setup(skel, player.data_store, root.get_node("AnimationPlayer"), _hand_rig(skel))
		body.accent = player.own_accent()
		skel.add_child(body)
		var face: SkeletonModifier3D = TargetFace.new()
		face.setup(skel, player.data_store)
		skel.add_child(face)
		var cloth: SkeletonModifier3D = (load("res://target_cloth.gd") as GDScript).new()
		cloth.setup(skel, player.data_store)
		skel.add_child(cloth)
	return true

# Who borrows the drawn movement needs the body that melts one drawing into the next; hair, cloth and face stay his own.
static func _borrowed_body(player: Node, root: Node3D, skel: Skeleton3D) -> void:
	var there: Node = skel.get_node_or_null("TargetBody")
	if str((root.get_meta("vrm_fighter") as Dictionary).get("roster", "")).begins_with("target/"):
		return
	if borrows(root) and there == null:
		var body: SkeletonModifier3D = (load("res://target_body.gd") as GDScript).new()
		body.setup(skel, player.data_store, root.get_node("AnimationPlayer"), _hand_rig(skel))
		body.accent = player.own_accent()
		body.springs = root.get_node_or_null("secondary")
		skel.add_child(body)
		skel.move_child(body, 0) # before the springs
	elif not borrows(root) and there != null:
		skel.remove_child(there)
		there.free()

static func spring_joints(root: Node) -> int:
	var secondary: Node = root.get_node_or_null("secondary") if root != null else null
	return int(secondary.get_meta("vrm_spring_joints", 0)) if secondary != null else 0

# A teleport or respawn must not whip the hair: put every tail back on its bone.
static func reset_springs(root: Node) -> void:
	if not is_fighter(root):
		return
	var secondary: Node = root.get_node_or_null("secondary")
	var skel: Skeleton3D = _skeleton(root)
	if skel != null and skel.has_node("TargetCloth"):
		skel.get_node("TargetBody").rest()
		skel.get_node("TargetCloth").rest()
		return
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

# ---- hands ------------------------------------------------------------------------------------
# Our clips move the 21 body bones only; the fingers are posed here. A hand is a fist unless the
# fighter is casting (open hand). The pose is written once per change, not per frame.
const FIST_DEG: Dictionary = {"Metacarpal": 8.0, "Proximal": 78.0, "Intermediate": 88.0, "Distal": 58.0}
const THUMB_DEG: Dictionary = {"Metacarpal": 12.0, "Proximal": 30.0, "Intermediate": 38.0, "Distal": 36.0}
const OPEN_CURL: float = 0.1
const HAND_BLEND_RATE: float = 12.0

# One entry per finger joint: {bone, rest (local rotation), axis (in the bone's own frame), deg}.
static func _hand_rig(skel: Skeleton3D) -> Array:
	var rig: Array = []
	var palm: Vector3 = Vector3.DOWN
	for our_side in ["L", "R"]:
		var hand: int = skel.find_bone("Hand_" + our_side)
		if hand < 0:
			continue
		var chains: Array = VrmMap.finger_chains(skel, VrmMap.finger_side_of(our_side))
		var middle_base: Vector3 = skel.get_bone_global_rest(hand).origin
		for chain in chains:
			if chain["finger"] == "Middle" and not (chain["bones"] as Array).is_empty():
				middle_base = skel.get_bone_global_rest((chain["bones"] as Array)[0]).origin
		for chain in chains:
			var bones: Array = chain["bones"]
			var thumb: bool = chain["finger"] == "Thumb"
			for i in range(bones.size()):
				var b: int = bones[i]
				var here: Vector3 = skel.get_bone_global_rest(b).origin
				var along: Vector3
				if i + 1 < bones.size():
					along = skel.get_bone_global_rest(bones[i + 1]).origin - here
				else:
					along = here - skel.get_bone_global_rest(skel.get_bone_parent(b)).origin
				if along.length() < 0.0001:
					continue
				along = along.normalized()
				var toward: Vector3 = palm
				if thumb:
					# The thumb folds across the palm toward the middle finger.
					toward = (palm * 0.45 + (middle_base - here).normalized() * 0.9).normalized()
				var axis_world: Vector3 = along.cross(toward)
				if axis_world.length() < 0.0001:
					continue
				var joint_name: String = skel.get_bone_name(b)
				var deg: float = 0.0
				var table: Dictionary = THUMB_DEG if thumb else FIST_DEG
				for key in table.keys():
					if joint_name.ends_with(key):
						deg = table[key]
				rig.append({
					"bone": b,
					"rest": skel.get_bone_rest(b).basis.get_rotation_quaternion(),
					"axis": (skel.get_bone_global_rest(b).basis.inverse() * axis_world.normalized()).normalized(),
					"deg": deg,
				})
	return rig

static func _pose_hands(skel: Skeleton3D, rig: Array, curl: float) -> void:
	for joint in rig:
		var delta: Quaternion = Quaternion(joint["axis"], deg_to_rad(float(joint["deg"])) * curl)
		skel.set_bone_pose_rotation(int(joint["bone"]), (joint["rest"] as Quaternion) * delta)

# Fixed fists for a model that has no player logic (rivals).
static func set_fists(root: Node, curl: float = 1.0) -> void:
	var skel: Skeleton3D = _skeleton(root)
	if skel == null or skel.has_node("TargetBody"):
		return
	if not root.has_meta("vrm_hand_rig"):
		root.set_meta("vrm_hand_rig", _hand_rig(skel))
	_pose_hands(skel, root.get_meta("vrm_hand_rig"), curl)

# First person: anime hands are small and sit at the far end of the sleeves, so the hand bones are
# scaled up (fingers and palm follow) to read like the procedural gauntlets.
static func _scale_hands(player: Node, root: Node, skel: Skeleton3D) -> void:
	var want: float = 1.0
	if player.fpp_view_active and player.data_store != null:
		want = player.data_store.tuning_get("vrm_fpp_hand_scale", 2.2)
	if is_equal_approx(float(root.get_meta("vrm_hand_scale", 1.0)), want):
		return
	root.set_meta("vrm_hand_scale", want)
	for our_side in ["L", "R"]:
		var hand: int = skel.find_bone("Hand_" + our_side)
		if hand >= 0:
			skel.set_bone_pose_scale(hand, Vector3.ONE * want)

static func tick_hands(player: Node, root: Node, dt: float) -> void:
	var skel: Skeleton3D = _skeleton(root)
	if skel == null:
		return
	_scale_hands(player, root, skel)
	if skel.has_node("TargetBody"): # his fingers follow his clips (target_body.gd)
		return
	if not root.has_meta("vrm_hand_rig"):
		root.set_meta("vrm_hand_rig", _hand_rig(skel))
		root.set_meta("vrm_hand_blend", -1.0)
	var casting: bool = player._cast_active or player._cast_blend > 0.05
	var strength: float = player.data_store.tuning_get("vrm_fist_curl", 1.0) if player.data_store != null else 1.0
	var target: float = OPEN_CURL if casting else 1.0
	var blend: float = root.get_meta("vrm_hand_blend", -1.0)
	var next: float = target if blend < 0.0 else move_toward(blend, target, dt * HAND_BLEND_RATE)
	var shown: float = next * strength
	if next == blend and absf(shown - float(root.get_meta("vrm_hand_shown", -1.0))) < 0.0001:
		return
	root.set_meta("vrm_hand_blend", next)
	root.set_meta("vrm_hand_shown", shown)
	_pose_hands(skel, root.get_meta("vrm_hand_rig"), shown)


# ---- expressions ----------------------------------------------------------------------------
# Eleven stepped keys (12 Hz, no tweening): neutral, half blink, shut blink, focus, fierce, guard, pain, KO, joy, scream, surprised.
# Each is {eye opening, brow shift in metres, mouth opening}; Tab 8 "vrm_expr_strength" scales the departure from neutral.
const EXPRESSIONS: Array[Vector3] = [
	Vector3(1.0, 0.0, 1.0),     # 0 neutral
	Vector3(0.5, 0.0, 1.0),     # 1 blink, half
	Vector3(0.06, 0.0, 1.0),    # 2 blink, shut
	Vector3(0.8, -0.004, 0.85), # 3 focus (dash, sprint)
	Vector3(0.7, -0.008, 1.8),  # 4 fierce (attack, shout)
	Vector3(0.55, -0.005, 0.6), # 5 guard
	Vector3(0.2, 0.008, 2.2),   # 6 pain (hit)
	Vector3(0.04, 0.004, 1.3),  # 7 KO
	Vector3(0.45, 0.010, 1.7),  # 8 joy (win grin: eyes squint up, wide mouth)
	Vector3(0.6, -0.010, 2.6),  # 9 scream (charge: brows down, mouth wide)
	Vector3(1.0, 0.012, 1.9),   # 10 surprised (eyes wide, brows up)
]
const EXPR_STEP: float = 1.0 / 12.0

static func expression_for(player: Node) -> int:
	if player.is_defeated:
		return 7
	var combat: Object = player.get("combat")
	if combat != null and not (combat.get("last_victory_summary") as Dictionary).is_empty():
		return 8
	if player.hitstun_timer > 0.0 or player.state == player.MoveState.HITSTUN:
		return 6
	if player.state == player.MoveState.WINDUP:
		return 4
	if player.state == player.MoveState.GUARD:
		return 5
	if is_charging(player):
		return 9
	if player.state == player.MoveState.DASH or player.state == player.MoveState.SPRINT:
		return 3
	return 0

# True while the left thumb holds a spell charge (single or dual cast).
static func is_charging(player: Node) -> bool:
	var combat: Object = player.get("combat")
	if combat == null or combat.get("magic") == null:
		return false
	var magic: Object = combat.get("magic")
	if not magic.call("active"):
		return false
	return int(combat.get("left_weave_touch_id")) != -1 or bool(combat.call("is_spell_weaving"))

# forced_key >= 0: the caller (a rival's AI state) chose the key; -1 reads the player's own state.
static func tick_expression(player: Node, root: Node, dt: float, forced_key: int = -1, look_target: Variant = null) -> void:
	var drawn: SkeletonModifier3D = _drawn_face(root)
	if drawn != null: # the drawn face of the TARGET tier chooses for itself (target_face.gd)
		drawn.aim = look_target
		drawn.host = player if forced_key < 0 else null
		drawn.told_event = ["stand", "stand", "stand", "move", "heavy_wind", "guard", "hurt", "lose", "win", "charge_3", "hurt_heavy"][maxi(forced_key, 0)]
		drawn.material = _face_material(root.get_meta("vrm_fighter"), player, str(root.get_meta("vrm_owner", "hero")))
		return
	var timer: float = float(root.get_meta("vrm_expr_timer", 0.0)) - dt
	if timer > 0.0:
		return
	root.set_meta("vrm_expr_timer", EXPR_STEP)
	_tick_look(player, root, look_target)
	var key: int = expression_for(player) if forced_key < 0 else forced_key
	if key == 0:
		# Idle blink: shut for two steps, half for one either side, every vrm_blink_s seconds.
		var every: float = player.data_store.tuning_get("vrm_blink_s", 3.4) if player.data_store != null else 3.4
		# Each fighter blinks on its own beat.
		var phase: float = fposmod(float(Time.get_ticks_msec()) / 1000.0 + float(root.get_instance_id() % 997) * 0.011, maxf(every, 0.5))
		if phase < EXPR_STEP:
			key = 1
		elif phase < EXPR_STEP * 3.0:
			key = 2
		elif phase < EXPR_STEP * 4.0:
			key = 1
	if key == int(root.get_meta("vrm_expr_key", -1)):
		return
	root.set_meta("vrm_expr_key", key)
	var strength: float = player.data_store.tuning_get("vrm_expr_strength", 1.0) if player.data_store != null else 1.0
	var e: Vector3 = EXPRESSIONS[key]
	var neutral: Vector3 = EXPRESSIONS[0]
	var shown: Vector3 = neutral.lerp(e, strength)
	var head: Node = root.find_child("Slot_HeadMask_HERO", true, false)
	if head is MeshInstance3D:
		(head as MeshInstance3D).set_instance_shader_parameter("expr", Vector4(shown.x, shown.y, shown.z, strength if key == 8 else 0.0))

static func _drawn_face(root: Node) -> SkeletonModifier3D:
	if not root.has_meta("vrm_drawn_face"):
		var skel: Skeleton3D = _skeleton(root)
		root.set_meta("vrm_drawn_face", skel.get_node_or_null("TargetFace") if skel != null else null)
	return root.get_meta("vrm_drawn_face") as SkeletonModifier3D

# Rival AI state -> expression key (indices of EXPRESSIONS). 0 lets the idle blink run.
static func rival_expression(ai_state: int) -> int:
	match ai_state:
		1: return 3 # PURSUIT: focus
		2, 3, 7: return 4 # TELEGRAPH, STRIKE_ACTIVE, Z_VANISH_COUNTER: fierce
		4, 6: return 6 # STAGGERED, LAUNCHED: pain
		5: return 10 # BAITED_WHIFF: surprised
		8, 9: return 7 # RAGDOLL_KO, DEAD: KO
	return 0

# Where the eyes point: the iris travels toward a world point (the rival for the hero, the hero for a rival).
# Stepped like everything else (12 Hz, quarter steps), and written only when it changes.
const LOOK_RANGE_M: float = 0.0045
static func _tick_look(player: Node, root: Node, target: Variant) -> void:
	var head: Node = root.find_child("Slot_HeadMask_HERO", true, false)
	if not (head is MeshInstance3D):
		return
	var strength: float = player.data_store.tuning_get("vrm_look_strength", 1.0) if player.data_store != null else 1.0
	var dir2: Vector2 = Vector2.ZERO
	if target is Vector3 and strength > 0.0:
		var mi: MeshInstance3D = head as MeshInstance3D
		var local: Vector3 = mi.global_transform.affine_inverse() * (target as Vector3)
		var eye_local: Vector3 = Vector3(0.0, mi.get_aabb().get_center().y + mi.get_aabb().size.y * 0.15, 0.0)
		var d: Vector3 = (local - eye_local).normalized()
		dir2 = Vector2(d.x * 3.0, d.y * 2.5).limit_length(1.0)
		dir2 = Vector2(snappedf(dir2.x, 0.25), snappedf(dir2.y, 0.25)) * strength
	var shown: Vector4 = Vector4(dir2.x, dir2.y, LOOK_RANGE_M, 0.0)
	if shown.is_equal_approx(root.get_meta("vrm_look", Vector4.ZERO)):
		return
	root.set_meta("vrm_look", shown)
	(head as MeshInstance3D).set_instance_shader_parameter("look", shown)
