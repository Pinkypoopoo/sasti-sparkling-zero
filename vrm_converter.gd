extends RefCounted

const VrmMap = preload("res://vrm_map.gd")
const RosterShape = preload("res://roster_shape.gd")

# Turns an imported .vrm (godot-vrm addon) into OUR fighter scene:
#   models/vrm/<name>.fighter.scn   skeleton with our bone names, one mesh per body region
#   models/vrm/<name>.face.png      the small texture atlas for eyes, brows and mouth
# The scene keeps the VRM's own root (licence metadata, spring-bone data) and carries the
# palette, the atlas path and the LOW-tier meshes as metadata ("vrm_fighter").
# Colours become palette indices per vertex (the fighter shader's merged path), the face
# gets a baked sphere normal so its shadow edge stays clean from every angle, and each
# region mesh is decimated to the tri budget with meshoptimizer LODs.
# Run: godot --headless --path . -s res://tools/vrm_convert.gd -- <name>

const OUT_DIR: String = "res://models/vrm/"
const MAX_PALETTE: int = 48
const BUDGET_HIGH: int = 20000
const BUDGET_LOW: int = 6000
const ATLAS_SIZE: int = 1024
# The albedo atlas: HIGH/MID/ULTRA use ALBEDO_SIZE, LOW uses the half-size twin (same layout).
const ALBEDO_SIZE: int = 2048
const ALBEDO_PAD: int = 4
# Surfaces smaller than this (bounding box diagonal, metres) are accessories: no ink pass.
const ACCESSORY_SIZE: float = 0.12
const HAIR_STRAND_SIZE: float = 0.06
# A hair triangle is on the outer shell when it reaches this share of the farthest hair in its direction.
const OUTER_SHELL: float = 0.8
# The face skin keeps more of its resolution than clothes or hair (the face is what you look at).
const FACE_BOOST: float = 1.6
const ROLE_NAMES: Array[String] = ["skin", "hair", "cloth", "faceskin", "detail"]
const SKIN_MIN_LUM: float = 0.3
const PALETTE_GROUPS: Dictionary = {"skin": 3, "hair": 5, "cloth": 16}
const SAMPLE_CAP: int = 3000
# A3 Strive method: custom normals from proxy shapes, crevice mask, outline weights.
const PROXY_BLEND: float = 0.85       # limbs / torso capsules
const PROXY_CLOTH_BLEND: float = 0.45 # coats and skirts keep their own flow
const PROXY_HAIR_BLEND: float = 0.6   # hair clumps toward one smooth head-sized volume
const AO_RAYS: int = 12
const AO_LENGTH: float = 0.07
const AO_CELL: float = 0.02
const AO_STRENGTH: float = 0.42       # how far a fully occluded vertex pulls COLOR.r below 0.5
const EYE_CLEAR: float = 0.03         # outline weight is 0 this close to an eye or the mouth, 1 at 2.2x

var errors: PackedStringArray = PackedStringArray()
var report: Dictionary = {}

# ---- source model, flattened ------------------------------------------------
var _skel: Skeleton3D = null
var _pos: PackedVector3Array = PackedVector3Array()
var _nor: PackedVector3Array = PackedVector3Array()
var _uv: PackedVector2Array = PackedVector2Array()
var _bones: PackedInt32Array = PackedInt32Array()    # 4 skeleton bone ids per vertex
var _weights: PackedFloat32Array = PackedFloat32Array() # 4 per vertex
var _vertex_group: PackedInt32Array = PackedInt32Array() # 0 skin 1 hair 2 cloth 3 faceskin 4 detail
var _vertex_color: PackedColorArray = PackedColorArray()
var _vertex_palette: PackedInt32Array = PackedInt32Array()
var _vertex_region: PackedInt32Array = PackedInt32Array()
var _tris: Array = []   # of Dictionary {i: Vector3i, detail: bool, rank: int, tex: int}
var _bind_pose: Dictionary = {} # skeleton bone id -> Transform3D
var _detail_tex: Array = []     # Image per unique face-detail texture
var _detail_tex_ids: Dictionary = {}
var _vertex_tex: PackedInt32Array = PackedInt32Array()
var _vertex_btex: PackedInt32Array = PackedInt32Array()   # albedo tile per vertex (-1 on detail)
var _vertex_hand: PackedFloat32Array = PackedFloat32Array()
var _vertex_suit: PackedByteArray = PackedByteArray() # 1 = base skin painted as the roster suit (a gloved hand is still the hand)
var _vertex_gloss: PackedFloat32Array = PackedFloat32Array() # COLOR.b: MatCap / stepped highlight mask (armour, metal, shoes)
var _vertex_push: PackedFloat32Array = PackedFloat32Array()  # 0..1 share of the ink-hull pushback, in UV2.y's fraction
var _face_box: AABB = AABB()
var _vertex_bias: PackedFloat32Array = PackedFloat32Array()  # COLOR.r: 0.5 neutral, lower = crevice (A3 item 3)
var _vertex_width: PackedFloat32Array = PackedFloat32Array() # COLOR.g: outline weight (A3 item 6)
var proxy_blend: float = PROXY_BLEND
var face_flat_tilt: float = -1.0 # >= 0: paste one forward-tilted normal on the face skin (degrees of up tilt), -1 = off
var masks_on: bool = true # false = the pre-A3 file (COLOR.r 0.5, COLOR.g 1), for before/after stills
var proxy_stats: Dictionary = {}
var _vertex_feat: PackedInt32Array = PackedInt32Array() # face detail: 1 eye, 2 brow, 3 mouth
var _vertex_dy: PackedFloat32Array = PackedFloat32Array() # detail: height above its feature's centre
var _tiles: Array = []              # {img: Image or null, tint: Color}
var _tile_ids: Dictionary = {}
var _surf_size: Array[float] = []
var albedo_mode: String = "texture"
var albedo_size: int = ALBEDO_SIZE
var tint_notes: PackedStringArray = PackedStringArray()
# Block H roster fighter (data/roster/<id>.json): parts grafted onto the base VRM before it is flattened.
var roster: Dictionary = {}
var _props: PackedStringArray = PackedStringArray()
var _shape: Dictionary = {}                                    # roster_shape.gd plan (empty = the base build)
var _vertex_thick: PackedFloat32Array = PackedFloat32Array()  # props: -1 / 0 / +1 = which slab face (rest -Z / none / +Z)
var _skin_count: int = 0 # palette entries of the skin group (set by _quantise)
var _eyes: Dictionary = {} # drawn eyes (roster_shape.gd EYE_DEFAULTS), empty = the base model's
var _mouth: Dictionary = {} # drawn mouth (roster_shape.gd MOUTH_DEFAULTS), empty = the base model's
var _mouth_at := Vector2.ZERO
var _eye_at: Array = []     # their centres, [left, right] (Vector2, rest XY)
var _face_paint_tile: int = -1 # Block H 1c: albedo tile of the painted face skin (roster "face" -> "paint"), -1 = none
const FACE_PAINT_PX: int = 1024 # painted at the base face texture's size; the atlas scales it with the other tiles

func convert(vrm_name: String, face_blend: float = 1.0, budget_high: int = BUDGET_HIGH, budget_low: int = BUDGET_LOW, mode: String = "texture", atlas_px: int = ALBEDO_SIZE) -> bool:
	albedo_mode = mode
	albedo_size = atlas_px
	var src: String = "%s%s.vrm" % [OUT_DIR, vrm_name]
	var packed: PackedScene = load(src) as PackedScene
	if packed == null:
		errors.append("cannot load %s (is it imported? run godot --headless --path . --import)" % src)
		return false
	var root: Node3D = packed.instantiate() as Node3D
	var skels: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		errors.append("no Skeleton3D in %s" % src)
		root.free()
		return false
	_skel = skels[0] as Skeleton3D
	if not roster.is_empty():
		_reshape_base(root)
		if not _graft(root):
			root.free()
			return false
		vrm_name = str(roster.get("out", vrm_name))
	if not _collect(root):
		root.free()
		return false
	_shape_face()
	_paint_face_skin()
	_draw_eyes()
	_rename_bones(root)
	for need in VrmMap.REQUIRED_BONES:
		if _skel.find_bone(need) < 0:
			errors.append("the model has no humanoid bone that maps to %s" % need)
	if not errors.is_empty():
		root.free()
		return false
	_classify_regions()
	var palette: PackedColorArray = _quantise()
	_face_normals(face_blend)
	_bake_expression_centres()
	var atlas_path: String = "%s%s.face.png" % [OUT_DIR, vrm_name]
	var rects: Array = _build_atlas(atlas_path)
	_classify_hands()
	_bake_strive_masks()
	_classify_outline()
	var tile_rects: Array = _build_albedo_atlas(vrm_name)
	if not errors.is_empty():
		root.free()
		return false
	var built: Dictionary = _build_meshes(rects, tile_rects)
	var picked_high: Dictionary = _pick_lods(built, budget_high)
	var picked_low: Dictionary = _pick_lods(built, budget_low)
	if picked_high.is_empty() or picked_low.is_empty():
		root.free()
		return false
	_assemble(root, vrm_name, palette, built, picked_high, picked_low, atlas_path)
	root.free()
	return errors.is_empty()

# ---- 1. flatten every surface into one vertex pool ----------------------------
func _collect(root: Node3D) -> bool:
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	var tex_cache: Dictionary = {}
	for node in meshes:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null:
			continue
		var skin: Skin = mi.skin
		var bind_bone: PackedInt32Array = PackedInt32Array()
		if skin != null:
			for i in range(skin.get_bind_count()):
				var b: int = skin.get_bind_bone(i)
				if b < 0:
					b = _skel.find_bone(skin.get_bind_name(i))
				bind_bone.append(b)
				if b >= 0 and not _bind_pose.has(b):
					_bind_pose[b] = skin.get_bind_pose(i)
		var to_skel: Transform3D = _relative_to_skeleton(mi)
		for s in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if verts.is_empty() or idx.is_empty():
				continue
			var mat: Material = mi.get_active_material(s)
			var mat_name: String = mat.resource_name if mat != null else ""
			if not mi.has_meta("roster_part") and _roster_hides(mat_name): # hides base meshes only, never the grafted parts
				continue
			var role: String = VrmMap.material_role(mat_name)
			var group: int = {"skin": 0, "hair": 1, "cloth": 2, "faceskin": 3, "detail": 4}[role]
			var tint: Color = Color.WHITE
			var tex: Texture2D = null
			if mat is ShaderMaterial:
				var sm: ShaderMaterial = mat as ShaderMaterial
				var c: Variant = sm.get_shader_parameter("_Color")
				if c is Color:
					tint = c
				var t: Variant = sm.get_shader_parameter("_MainTex")
				if t is Texture2D:
					tex = t
			elif mat is BaseMaterial3D:
				tint = (mat as BaseMaterial3D).albedo_color
				tex = (mat as BaseMaterial3D).albedo_texture
			var img: Image = null
			if tex != null:
				if not tex_cache.has(tex):
					tex_cache[tex] = _image_of(tex)
				img = tex_cache[tex]
			var tex_id: int = -1
			if group == 4 and img != null:
				if not _detail_tex_ids.has(tex):
					_detail_tex_ids[tex] = _detail_tex.size()
					_detail_tex.append(_roster_detail(img, mat_name))
				tex_id = _detail_tex_ids[tex]
			var tile_id: int = -1
			if group != 4:
				var tile_key: String = "%d|%s" % [tex.get_instance_id() if tex != null else 0, tint.to_html()]
				if not _tile_ids.has(tile_key):
					_tile_ids[tile_key] = _tiles.size()
					_tiles.append({"img": img, "tint": tint, "boost": FACE_BOOST if group == 3 else 1.0})
					if tint.get_luminance() < 0.97 or absf(tint.r - tint.b) > 0.03:
						tint_notes.append("%s tint %s" % [mat_name, tint.to_html(false)])
				tile_id = _tile_ids[tile_key]
			var surf_box: AABB = AABB(to_skel * verts[0], Vector3.ZERO)
			for pv in verts:
				surf_box = surf_box.expand(to_skel * pv)
			_surf_size.append(surf_box.size.length())
			var surf_id: int = _surf_size.size() - 1
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var bones_in: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights_in: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var per: int = _idiv(bones_in.size(), verts.size()) if verts.size() > 0 and not bones_in.is_empty() else 0
			var base: int = _pos.size()
			# Roster undersuit: body skin below the neck and above the wrists becomes one flat cloth colour.
			var suit_on: bool = group == 0 and roster.has("suit") and mat_name.contains("Body")
			var suit_tile: int = _flat_tile(Color(str((roster.get("suit", {}) as Dictionary).get("color", "#16141b")))) if suit_on else -1
			var is_part: bool = mi.has_meta("roster_part")
			# Roster skin: one flat tone on face and hands (the sample's texture carries painted blush and eye shadow).
			var skin_on: bool = not is_part and roster.has("skin") and (group == 0 or group == 3)
			var skin_col: Color = Color(str(roster.get("skin", "#ffffff")))
			var skin_tile: int = _flat_tile(skin_col) if skin_on else -1
			# Block H 1c: face skin keeps its own UVs on a tile painted later (_paint_face_skin), after the face is reshaped.
			if skin_on and group == 3 and ((roster.get("face", {}) as Dictionary).has("paint")):
				if _face_paint_tile < 0:
					_face_paint_tile = _tiles.size()
					_tiles.append({"img": Image.create(FACE_PAINT_PX, FACE_PAINT_PX, false, Image.FORMAT_RGBA8), "tint": Color.WHITE, "boost": FACE_BOOST})
				skin_tile = _face_paint_tile
			# Prop slab faces, painted by the Blender build: red = the +Z face, green = the -Z face (thickness slider).
			var slab: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if mi.has_meta("roster_prop") and arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			var raw_x: PackedFloat32Array = PackedFloat32Array()
			for v in range(verts.size()):
				_pos.append(to_skel * verts[v])
				raw_x.append(absf(_pos[_pos.size() - 1].x))
				_nor.append((to_skel.basis * norms[v]).normalized() if v < norms.size() else Vector3.UP)
				var side: float = 0.0
				if v < slab.size():
					side = 1.0 if (slab[v].r > 0.5 and slab[v].g < 0.5) else (-1.0 if (slab[v].g > 0.5 and slab[v].r < 0.5) else 0.0)
				_vertex_thick.append(side)
				var uv: Vector2 = uvs[v] if v < uvs.size() else Vector2.ZERO
				_uv.append(uv)
				var v_group: int = group
				if suit_on and not _keeps_skin(_strongest_bone(bones_in, weights_in, bind_bone, v, per)):
					v_group = 2
				_vertex_group.append(v_group)
				_vertex_suit.append(1 if v_group != group else 0)
				_vertex_feat.append(VrmMap.detail_feature(mat_name) if group == 4 else 0)
				_vertex_gloss.append(1.0 if (group == 2 and VrmMap.is_gloss_material(mat_name)) else 0.0)
				_vertex_tex.append(tex_id)
				_vertex_btex.append(suit_tile if v_group != group else (skin_tile if skin_on else tile_id))
				var col: Color = Color.WHITE
				if v_group != group:
					col = Color(str((roster["suit"] as Dictionary).get("color", "#16141b")))
				elif skin_on:
					col = skin_col
				elif group != 4:
					col = (_sample(img, uv) if img != null else Color.WHITE) * tint
					col.a = 1.0
				_vertex_color.append(col)
				# Four strongest influences, mapped to skeleton bone ids.
				var best_b: Array[int] = [0, 0, 0, 0]
				var best_w: Array[float] = [0.0, 0.0, 0.0, 0.0]
				for k in range(per):
					var w: float = weights_in[v * per + k] if (v * per + k) < weights_in.size() else 0.0
					if w <= 0.0:
						continue
					var bi: int = bones_in[v * per + k]
					var sb: int = bind_bone[bi] if bi < bind_bone.size() else 0
					var slot: int = 0
					for j in range(1, 4):
						if best_w[j] < best_w[slot]:
							slot = j
					if w > best_w[slot]:
						best_w[slot] = w
						best_b[slot] = maxi(sb, 0)
				var total: float = best_w[0] + best_w[1] + best_w[2] + best_w[3]
				for j in range(4):
					_bones.append(best_b[j])
					_weights.append(best_w[j] / total if total > 0.0 else (1.0 if j == 0 else 0.0))
				# Roster build (roster_shape.gd): the base body takes the fighter's shape; his own parts were built on it.
				if not _shape.is_empty() and not is_part and total > 0.0:
					var at: int = _pos.size() - 1
					var ids := PackedInt32Array(best_b)
					var ws := PackedFloat32Array(best_w)
					_pos[at] = RosterShape.move(_shape, _pos[at], ids, ws)
					_nor[at] = RosterShape.move_normal(_shape, _nor[at], ids, ws)
			var rank: int = VrmMap.detail_rank(mat_name)
			var trim: float = _roster_trim(mat_name)
			var prop: String = str(mi.get_meta("roster_prop", ""))
			for t in range(0, idx.size() - 2, 3):
				var tri := Vector3i(idx[t] + base, idx[t + 1] + base, idx[t + 2] + base)
				if trim > 0.0 and (raw_x[tri.x - base] > trim or raw_x[tri.y - base] > trim or raw_x[tri.z - base] > trim):
					continue
				var entry: Dictionary = {"i": tri, "detail": group == 4, "rank": rank, "surf": surf_id, "group": _vertex_group[tri.x]}
				if not prop.is_empty():
					entry["prop"] = prop
				if is_part:
					entry["roster"] = mat_name.contains("Scar") # true = an inkless painted decal
				_tris.append(entry)
	if _pos.is_empty():
		errors.append("the model has no geometry")
		return false
	return true

# ---- Block H roster: graft a fighter's parts onto the base VRM ------------------------------------------------
func _roster_hides(mat_name: String) -> bool:
	for word in (roster.get("hide_materials", []) as Array):
		if mat_name.contains(str(word)):
			return true
	return false

# Triangles of this material farther than this from the centre line (|x|, metres) are dropped (0 = keep all).
func _roster_trim(mat_name: String) -> float:
	var trim: Dictionary = roster.get("trim", {})
	if trim.is_empty() or str(trim.get("material", "")).is_empty():
		return 0.0
	return float(trim.get("max_abs_x", 0.0)) if mat_name.contains(str(trim["material"])) else 0.0

func _roster_iris(img: Image) -> Image:
	if not roster.has("iris_tint"):
		return img
	var tint := Color(str(roster["iris_tint"]))
	var out: Image = img.duplicate()
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	for y in range(out.get_height()):
		for x in range(out.get_width()):
			var p: Color = out.get_pixel(x, y)
			var l: float = clampf(p.get_luminance() * 1.7, 0.0, 1.0)
			out.set_pixel(x, y, Color(minf(tint.r * l + l * l * 0.25, 1.0), minf(tint.g * l + l * l * 0.25, 1.0), minf(tint.b * l + l * l * 0.25, 1.0), p.a))
	return out

# Roster face textures (data/roster/<id>.json "face"): red iris, thick dark brows, a plain dark eye line.
func _roster_detail(img: Image, mat_name: String) -> Image:
	if roster.is_empty():
		return img
	if mat_name.contains("Iris"):
		return _roster_iris(img)
	var face: Dictionary = roster.get("face", {})
	if mat_name.contains("Brow") and face.has("brow_px"):
		var px: Array = face["brow_px"] # [across, up/down] texels of growth at 256 px texture height
		return _roster_ink(img, Color(str(face.get("brow_color", "#141217"))), int(px[0]), int(px[1]), 0)
	if mat_name.contains("Eyeline") and face.has("line_color"):
		return _roster_ink(img, Color(str(face["line_color"])), 0, 0, int(face.get("line_open_px", 0)))
	return img

# Recolours every opaque texel to one ink colour; grow_x/grow_y thicken the stroke (texel radius), open_r removes
# strokes thinner than 2 * open_r (lash flicks) and keeps the thick lid line. Radii are in texels at 256 px height.
func _roster_ink(img: Image, ink: Color, grow_x: int, grow_y: int, open_r: int) -> Image:
	var out: Image = img.duplicate()
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	var w: int = out.get_width()
	var h: int = out.get_height()
	var k: float = float(h) / 256.0
	var data: PackedByteArray = out.get_data()
	var alpha := PackedByteArray()
	alpha.resize(w * h)
	for i in range(w * h):
		alpha[i] = 255 if data[i * 4 + 3] > 127 else 0
	if open_r > 0:
		var r: int = maxi(int(round(float(open_r) * k)), 1)
		alpha = _morph(_morph(alpha, w, h, r, r, false), w, h, r, r, true)
	if grow_x > 0 or grow_y > 0:
		alpha = _morph(alpha, w, h, int(round(float(grow_x) * k)), int(round(float(grow_y) * k)), true)
	var c: PackedByteArray = PackedByteArray([int(ink.r8), int(ink.g8), int(ink.b8)])
	for i in range(w * h):
		data[i * 4] = c[0]
		data[i * 4 + 1] = c[1]
		data[i * 4 + 2] = c[2]
		data[i * 4 + 3] = alpha[i]
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)

# Separable square dilation (grow) or erosion of a 0/255 mask.
static func _morph(src: PackedByteArray, w: int, h: int, rx: int, ry: int, grow: bool) -> PackedByteArray:
	var mid := PackedByteArray()
	mid.resize(w * h)
	var keep: int = 255 if grow else 0
	for y in range(h):
		for x in range(w):
			var v: int = 255 - keep
			for dx in range(-rx, rx + 1):
				var xx: int = clampi(x + dx, 0, w - 1)
				if src[y * w + xx] == keep:
					v = keep
					break
			mid[y * w + x] = v
	var out := PackedByteArray()
	out.resize(w * h)
	for y in range(h):
		for x in range(w):
			var v: int = 255 - keep
			for dy in range(-ry, ry + 1):
				var yy: int = clampi(y + dy, 0, h - 1)
				if mid[yy * w + x] == keep:
					v = keep
					break
			out[y * w + x] = v
	return out

# Block H 1b: the roster's own build (roster_shape.gd). Bone heads move, rest rotations stay, every base skin's bind
# poses follow, so the base vertices (moved in _collect) and the grafted parts (built on the dumped new rig) agree.
func _reshape_base(root: Node3D) -> void:
	_shape = RosterShape.plan(_skel, roster)
	if not bool(_shape["on"]):
		_shape = {}
		return
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	for node in meshes:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.skin != null:
			mi.skin = mi.skin.duplicate() as Skin # never edit the cached import
	RosterShape.apply_rests(_skel, _shape)
	for node in meshes:
		var skin: Skin = (node as MeshInstance3D).skin
		if skin == null:
			continue
		for i in range(skin.get_bind_count()):
			var b: int = skin.get_bind_bone(i)
			if b < 0:
				b = _skel.find_bone(skin.get_bind_name(i))
			skin.set_bind_pose(i, RosterShape.bind_after(_shape, _skel, b, skin.get_bind_pose(i)))

# Block H 1b: the roster's face. A smooth field (jaw, chin, brow ridge, narrower eyes) over every vertex the head
# carries, the fighter's own head parts included, then a smaller iris and lower, angled brows on the detail quads.
func _shape_face() -> void:
	var f: Dictionary = roster.get("face", {})
	var head: int = _skel.find_bone("Head")
	if f.is_empty() or head < 0:
		return
	var on_head: Dictionary = {head: true}
	for b in range(_skel.get_bone_count()):
		if RosterShape._descends(_skel, b, head):
			on_head[b] = true
	var boxes: Dictionary = _feature_boxes()
	if not (boxes.has("1L") and boxes.has("1R") and boxes.has("4L") and boxes.has("4R")):
		errors.append("roster face: the base model has no eye whites / irises to measure")
		return
	var eyes: Array = []
	var half := Vector2.ZERO
	for s in ["L", "R"]:
		var white: AABB = boxes["1" + s]
		var iris_box: AABB = boxes["4" + s]
		eyes.append(Vector3(white.get_center().x, iris_box.get_center().y, iris_box.get_center().z))
		half = Vector2(maxf(half.x, white.size.x * 0.5), maxf(half.y, iris_box.size.y * 0.5))
	var lm: Dictionary = {"head": _skel.get_bone_global_rest(head).origin, "eye_y": ((eyes[0] as Vector3).y + (eyes[1] as Vector3).y) * 0.5, "eyes": eyes, "eye_half": half}
	for v in range(_pos.size()):
		var w_head: float = 0.0
		for j in range(4):
			if on_head.has(_bones[v * 4 + j]):
				w_head += _weights[v * 4 + j]
		if w_head > 0.0:
			_pos[v] = _pos[v].lerp(RosterShape.face_field(f, lm, _pos[v]), minf(w_head, 1.0))
	_eyes = RosterShape.eye_spec(f)
	_mouth = RosterShape.mouth_spec(f)
	if not _eyes.is_empty():
		_close_sockets(head, on_head)
		return
	# Iris + highlight shrink round the iris centre; brows drop and angle down toward the nose.
	boxes = _feature_boxes()
	var iris: float = float(f.get("iris", 1.0))
	var tilt: float = float(f.get("brow_tilt", 0.0))
	var drop: float = float(f.get("brow_drop", 0.0))
	for v in range(_pos.size()):
		var feat: int = _vertex_feat[v]
		var s: String = "L" if _pos[v].x > 0.0 else "R"
		if (feat == 4 or feat == 5) and iris != 1.0:
			var c: Vector3 = (boxes["4" + s] as AABB).get_center()
			_pos[v] = Vector3(c.x + (_pos[v].x - c.x) * iris, c.y + (_pos[v].y - c.y) * iris, _pos[v].z)
		elif feat == 2 and boxes.has("2" + s):
			var bc: Vector3 = (boxes["2" + s] as AABB).get_center()
			var dy: float = -drop + tilt * (absf(_pos[v].x) - absf(bc.x))
			# Moving down the brow ridge: come forward with the skin so the brow never sinks under it.
			_pos[v] += Vector3(0.0, dy, maxf(-dy, 0.0) * 0.5)

# Eye pass: measures the socket holes in the face skin (open mesh edges round each iris) and closes them round the drawn eye.
func _close_sockets(head: int, on_head: Dictionary) -> void:
	var boxes: Dictionary = _feature_boxes()
	var welded: Dictionary = {}
	var edges: Dictionary = {}
	for t in _face_skin_tris():
		var ids: Array[int] = []
		for i in [t.x, t.y, t.z]:
			var key := Vector3i((_pos[i] * 50000.0).round())
			if not welded.has(key):
				welded[key] = i
			ids.append(int(welded[key]))
		for e in [[ids[0], ids[1]], [ids[1], ids[2]], [ids[2], ids[0]]]:
			var ek := Vector2i(mini(e[0], e[1]), maxi(e[0], e[1]))
			edges[ek] = int(edges.get(ek, 0)) + 1
	var holes: Array = []
	var sizes: Array = []
	for s in ["L", "R"]:
		var iris_box: AABB = boxes["4" + s]
		var c3: Vector3 = iris_box.get_center()
		var hole := Rect2()
		var n: int = 0
		for ek in edges:
			if int(edges[ek]) != 1:
				continue
			var m: Vector3 = (_pos[ek.x] + _pos[ek.y]) * 0.5
			if absf(m.x - c3.x) > iris_box.size.x * 1.4 or absf(m.y - c3.y) > iris_box.size.y * 1.4 or m.z < c3.z - 0.03:
				continue
			for i in [ek.x, ek.y]:
				var p := Vector2(_pos[i].x, _pos[i].y)
				hole = Rect2(p, Vector2.ZERO) if n == 0 else hole.expand(p)
				n += 1
		if n < 12:
			errors.append("roster eyes: no socket found in the face skin (%s, %d edges)" % [s, n])
			return
		var side: float = 1.0 if s == "L" else -1.0
		var at := Vector2(hole.get_center().x + side * float(_eyes["dx"]) * 0.001, hole.get_center().y + float(_eyes["dy"]) * 0.001)
		_eye_at.append(at)
		# The hole ends inside the drawn opening, so only the card shows there.
		var th := Vector2(float(_eyes["w"]) * 0.5 * 0.8, (float(_eyes["top"]) + float(_eyes["bot"])) * 0.5 * 0.7) * 0.001
		var mid: float = (float(_eyes["top"]) - float(_eyes["bot"])) * 0.0005
		holes.append({"c": hole.get_center(), "h": hole.size * 0.5, "tc": at + Vector2(0.0, mid), "th": th})
		sizes.append([snappedf(hole.size.x * 1000.0, 0.1), snappedf(hole.size.y * 1000.0, 0.1), snappedf(th.x * 2000.0, 0.1), snappedf(th.y * 2000.0, 0.1)])
	if not _mouth.is_empty():
		var slit: Rect2 = _mouth_slit(boxes, edges)
		if slit.size.x <= 0.0:
			errors.append("roster mouth: no mouth slit found in the face skin")
			return
		_mouth_at = Vector2(slit.get_center().x, slit.get_center().y + float(_mouth["dy"]) * 0.001)
		# The lips close onto one line; the card draws everything the mouth does.
		holes.append({"c": slit.get_center(), "h": Vector2(slit.size.x * 0.5, maxf(slit.size.y * 0.5, 0.002)), "tc": slit.get_center(), "th": Vector2(slit.size.x * 0.5, 0.0001)})
		report["mouth_slit_mm"] = [snappedf(slit.size.x * 1000.0, 0.1), snappedf(slit.size.y * 1000.0, 0.1)]
	var head_z: float = _skel.get_bone_global_rest(head).origin.z
	for v in range(_pos.size()):
		if VrmMap.is_eye_feature(_vertex_feat[v]) or _vertex_feat[v] == 2 or _vertex_feat[v] == 3:
			continue
		var w_head: float = 0.0
		for j in range(4):
			if on_head.has(_bones[v * 4 + j]):
				w_head += _weights[v * 4 + j]
		if w_head > 0.0:
			_pos[v] = _pos[v].lerp(RosterShape.eye_field(holes, head_z, _pos[v]), minf(w_head, 1.0))
	report["eyes"] = {"socket_mm": sizes}

# The lips' open edge: open mesh edges inside the front view of the base mouth.
func _mouth_slit(boxes: Dictionary, edges: Dictionary) -> Rect2:
	var box := AABB()
	for key in ["3L", "3R"]:
		if boxes.has(key):
			box = boxes[key] if box.size == Vector3.ZERO else box.merge(boxes[key])
	var out := Rect2()
	var n: int = 0
	for ek in edges:
		if int(edges[ek]) != 1:
			continue
		for i in [ek.x, ek.y]:
			var p: Vector3 = _pos[i]
			if absf(p.x) > maxf(box.size.x * 0.5, 0.03) or absf(p.y - box.get_center().y) > 0.03 or _nor[i].z < -0.2 or p.z < box.position.z:
				continue
			out = Rect2(Vector2(p.x, p.y), Vector2.ZERO) if n == 0 else out.expand(Vector2(p.x, p.y))
			n += 1
	return out

func _face_skin_tris() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for t in _tris:
		if not bool(t["detail"]) and int(t["group"]) == 3 and not t.has("roster"):
			out.append(t["i"])
	return out

# Eye pass: the base eyes and brows go, one card per eye (features 6 left / 7 right) and one strip per brow (feature 8)
# lie on the face skin instead. UV = 0.5 + (outward, up) / EYE_UV_M from the eye's centre: the face shader draws from it.
const EYE_UV_M: float = 0.1
const EYE_LIFT: float = 0.0014
func _draw_eyes() -> void:
	if _eyes.is_empty() or not errors.is_empty():
		return
	var skin := PackedVector3Array()
	for tri in _face_skin_tris():
		skin.append_array([_pos[tri.x], _pos[tri.y], _pos[tri.z]])
	var bvh := TriangleMesh.new()
	bvh.create_from_faces(skin)
	var kept: Array = []
	for t in _tris:
		var feat: int = _vertex_feat[(t["i"] as Vector3i).x]
		if not (VrmMap.is_eye_feature(feat) or feat == 2 or (feat == 3 and not _mouth.is_empty())):
			kept.append(t)
	_tris = kept
	var half_w: float = float(_eyes["w"]) * 0.0005
	var out_x: float = half_w * (1.02 + float(_eyes["wing"]))
	var rise: float = absf(float(_eyes["slant"])) * out_x
	var y_hi: float = float(_eyes["top"]) * 0.001 + float(_eyes["lid_w"]) * 0.0012 + rise
	var y_lo: float = -float(_eyes["bot"]) * 0.001 - float(_eyes["low_w"]) * 0.0015 - rise
	for s in range(2):
		var side: float = 1.0 if s == 0 else -1.0
		var pts := PackedVector2Array()
		for r in range(6):
			for c in range(9):
				pts.append(Vector2(lerpf(-out_x, out_x, float(c) / 8.0), lerpf(y_lo, y_hi, float(r) / 5.0)))
		_add_face_card(bvh, pts, 9, side, 6 + s, EYE_LIFT, 0)
		var ctl: Array = _eyes["brow"]
		var strip := PackedVector2Array()
		for r in range(3):
			for c in range(13):
				var q: Vector3 = _brow_at(ctl, float(c) / 12.0)
				strip.append(Vector2(q.x, q.y + q.z * float(r - 1)) * 0.001)
		_add_face_card(bvh, strip, 13, side, 8, EYE_LIFT * 1.6, 1)

	if not _mouth.is_empty():
		# One card over the lips and the chin's upper part: room for the widest shout and for the stroke under the lip.
		var mw: float = float(_mouth["w"]) * 0.00055
		var low: float = -(float(_mouth["frown"]) + float(_mouth["open"]) * 1.7 + float(_mouth["lip_y"]) + 3.0) * 0.001
		var high: float = (float(_mouth["frown"]) + float(_mouth["open"]) * 0.6 + float(_mouth["line_w"]) + 1.0) * 0.001
		var mpts := PackedVector2Array()
		for r in range(7):
			for c in range(9):
				mpts.append(Vector2(lerpf(-mw, mw, float(c) / 8.0), lerpf(low, high, float(r) / 6.0)))
		_add_face_card(bvh, mpts, 9, 1.0, 9, EYE_LIFT * 1.4, 0)

# Brow centre and half thickness at t (0 inner end .. 1 outer end): a quadratic through the three control points.
static func _brow_at(ctl: Array, t: float) -> Vector3:
	var a := Vector3(ctl[0][0], ctl[0][1], ctl[0][2])
	var m := Vector3(ctl[1][0], ctl[1][1], ctl[1][2])
	var b := Vector3(ctl[2][0], ctl[2][1], ctl[2][2])
	var bend: Vector3 = m * 2.0 - (a + b) * 0.5
	return a.lerp(bend, t).lerp(bend.lerp(b, t), t)

func _add_face_card(bvh: TriangleMesh, pts: PackedVector2Array, cols: int, side: float, feat: int, lift: float, rank: int) -> void:
	var at: Vector2 = _mouth_at if feat == 9 else (_eye_at[0] if side > 0.0 else _eye_at[1])
	var head: int = _skel.find_bone("Head")
	var z := PackedFloat32Array()
	z.resize(pts.size())
	z.fill(-1.0e9)
	var known: Array[int] = []
	for i in range(pts.size()):
		var hit: Dictionary = bvh.intersect_ray(Vector3(at.x + side * pts[i].x, at.y + pts[i].y, 10.0), Vector3(0.0, 0.0, -1.0))
		if not hit.is_empty():
			z[i] = (hit["position"] as Vector3).z
			known.append(i)
	if known.is_empty():
		errors.append("roster eyes: a card misses the face skin")
		return
	# Over the closed socket there is no skin: take the depth of the skin around it (inverse distance).
	for i in range(pts.size()):
		if z[i] > -1.0e8:
			continue
		var sum: float = 0.0
		var total: float = 0.0
		for k in known:
			var w: float = 1.0 / maxf(pts[i].distance_squared_to(pts[k]), 1e-8)
			sum += z[k] * w
			total += w
		z[i] = sum / total
	if feat == 9:
		# Lips bulge between the card's points: every point takes the highest skin of its neighbourhood.
		var raw: PackedFloat32Array = z.duplicate()
		for i in range(pts.size()):
			for j in range(pts.size()):
				if absi(i % cols - j % cols) <= 1 and absi(_idiv(i, cols) - _idiv(j, cols)) <= 1:
					z[i] = maxf(z[i], raw[j] - 0.0012 * float(absi(i % cols - j % cols)))
	var base: int = _pos.size()
	for i in range(pts.size()):
		_pos.append(Vector3(at.x + side * pts[i].x, at.y + pts[i].y, z[i] + lift))
		_nor.append(Vector3(0.0, 0.0, 1.0))
		_uv.append(Vector2(0.5, 0.5) + pts[i] / EYE_UV_M)
		_vertex_thick.append(0.0)
		_vertex_group.append(4)
		_vertex_suit.append(0)
		_vertex_feat.append(feat)
		_vertex_gloss.append(0.0)
		_vertex_tex.append(-1)
		_vertex_btex.append(-1)
		_vertex_color.append(Color.WHITE)
		for j in range(4):
			_bones.append(head)
			_weights.append(1.0 if j == 0 else 0.0)
	_surf_size.append(0.05)
	for i in range(pts.size() - cols):
		if i % cols == cols - 1:
			continue
		for tri in [Vector3i(i, i + cols, i + 1), Vector3i(i + 1, i + cols, i + cols + 1)]:
			_tris.append({"i": Vector3i(tri.x + base, tri.y + base, tri.z + base), "detail": true, "rank": 20 + rank, "surf": _surf_size.size() - 1, "group": 4})

# Uniforms of the drawn eye for the face shader (metres), kept in the scene's "vrm_fighter" meta.
func _eye_uniforms() -> Dictionary:
	if _eyes.is_empty():
		return {}
	var mm := func(key: String) -> float: return float(_eyes[key]) * 0.001
	var iris := Color(str(roster.get("iris_tint", "#6A5A48")))
	var dark: Color = Color(str(_eyes["iris_dark"])) if not str(_eyes["iris_dark"]).is_empty() else Color(iris.r * 0.35, iris.g * 0.35, iris.b * 0.35)
	var ink := Color(str(((roster["face"] as Dictionary).get("paint", {}) as Dictionary).get("ink", "#17120F")))
	var out: Dictionary = {}
	if not _mouth.is_empty():
		out = {
			"mouth_shape": Vector4(float(_mouth["w"]) * 0.0005, float(_mouth["frown"]) * 0.001, float(_mouth["line_w"]) * 0.001, float(_mouth["open"]) * 0.001),
			"mouth_lip": Vector2(float(_mouth["lip_w"]) * 0.0005, float(_mouth["lip_y"]) * 0.001),
			"mouth_teeth": Color(str(_mouth["teeth"])), "mouth_inside": Color(str(_mouth["inside"])),
		}
	out.merge({
		"eye_open": Vector4(mm.call("w") * 0.5, mm.call("top"), mm.call("bot"), float(_eyes["slant"])),
		"eye_line": Vector4(mm.call("lid_w"), mm.call("low_w"), float(_eyes["wing"]), float(_eyes["lid_pow"])),
		"eye_iris": Vector4(mm.call("iris_r"), mm.call("pupil_r"), mm.call("iris_x"), mm.call("iris_y")),
		"eye_move": Vector2(float(_eyes["look"]), float(_eyes["brow_move"])),
		"eye_iris_col": iris, "eye_iris_dark": dark, "eye_white": Color(str(_eyes["white"])), "eye_lid": Color(str(_eyes["lid"])), "eye_ink": ink,
	})
	return out

# Box of each detail feature per side ("1L" = eye line/white on the model's left, "4R" = right iris...).
func _feature_boxes() -> Dictionary:
	var boxes: Dictionary = {}
	for v in range(_pos.size()):
		var feat: int = _vertex_feat[v]
		if feat == 0:
			continue
		var key: String = "%d%s" % [feat, "L" if _pos[v].x > 0.0 else "R"]
		boxes[key] = (boxes[key] as AABB).expand(_pos[v]) if boxes.has(key) else AABB(_pos[v], Vector3.ZERO)
	return boxes

# Block H 1c: the roster face painted into its own albedo tile (data/roster/<id>.json face.paint): two hard tones and
# ink. Every face-skin triangle is drawn in its own UV space with the reshaped positions; shadow shapes in the paint's
# tinted shadow colour (under the brow, temple, below the cheekbone, jaw, under the chin, one side of the nose) and ink
# on the nose side and along the jaw. The shapes are placed from measured landmarks (eyes, brows, mouth, nose tip, chin,
# face width), never from texel positions, so the same rules fit the next roster face.
func _paint_face_skin() -> void:
	if _face_paint_tile < 0:
		return
	var t0: int = Time.get_ticks_msec()
	var paint: Dictionary = (roster.get("face", {}) as Dictionary).get("paint", {})
	var light := Color(str(roster.get("skin", "#ffffff")))
	var shadow := Color(str(paint.get("shadow", "#af8a76")))
	var ink := Color(str(paint.get("ink", "#1e120e")))
	var nose_side: float = float(paint.get("nose_side", -1.0)) # the nose shadow and line sit on this side (+1 = model's left)
	var line_w: float = float(paint.get("line_m", 0.0011))
	var boxes: Dictionary = _feature_boxes()
	var lm: Dictionary = _face_landmarks(boxes)
	if lm.is_empty():
		errors.append("face paint: the base face has no eyes / brows / mouth to measure")
		return
	var ex: float = lm["ex"]
	var ey: float = lm["ey"]
	var hx: float = lm["hx"]
	var hy: float = lm["hy"]
	var fw: float = lm["fw"]
	var mx: float = lm["mx"]
	var my: float = lm["my"]
	var ny: float = lm["ny"]
	var cy: float = lm["cy"]
	var ba: float = lm["brow_a"]
	var bb: float = lm["brow_b"]
	var by := func(x: float) -> float: return ba + bb * x
	var under_brow := PackedVector2Array([Vector2(ex - hx * 1.12, by.call(ex - hx * 1.12) - 0.003), Vector2(ex + hx * 1.0, by.call(ex + hx) - 0.003), Vector2(ex + hx * 1.0, ey + hy * 0.5), Vector2(ex - hx * 1.12, ey + hy * 0.05)])
	var bag := PackedVector2Array()
	if not _eyes.is_empty():
		# Drawn eyes: the shadow fills everything between the brow and the lid line, and runs down beside the nose.
		var ctl: Array = _eyes["brow"]
		var hw: float = float(_eyes["w"]) * 0.0005
		var sl: float = float(_eyes["slant"])
		under_brow = PackedVector2Array()
		for i in range(7):
			var q: Vector3 = _brow_at(ctl, float(i) / 6.0) * 0.001
			under_brow.append(Vector2(ex + q.x, ey + q.y))
		under_brow.append(Vector2(ex + hw * 1.15, ey + sl * hw + 0.001))
		under_brow.append(Vector2(ex, ey))
		under_brow.append(Vector2(ex - hw * 0.95, ey - sl * hw - 0.0015))
		under_brow.append(Vector2(maxf(ex + float(ctl[0][0]) * 0.001, 0.009), ey - hw * 0.35))
		var bag_h: float = float(_eyes["bag"]) * 0.001
		if bag_h > 0.0:
			var low: float = -float(_eyes["bot"]) * 0.001
			bag = PackedVector2Array([Vector2(ex - hw * 1.1, ey - sl * hw), Vector2(ex, ey), Vector2(ex + hw * 0.9, ey + sl * hw), Vector2(ex + hw * 0.55, ey + low - bag_h * 0.7), Vector2(ex - hw * 0.1, ey + low - bag_h), Vector2(ex - hw * 0.8, ey + low - bag_h * 0.8)])
	var under_lip := PackedVector2Array()
	var lips := Rect2()
	if not _mouth.is_empty():
		var lw: float = float(_mouth["lip_w"]) * 0.0005
		var ly: float = _mouth_at.y - float(_mouth["lip_y"]) * 0.001
		if float(_mouth["shade"]) > 0.0 and lw > 0.0:
			under_lip = PackedVector2Array([Vector2(-0.001, ly), Vector2(lw * 1.1, ly), Vector2(lw * 0.6, ly - 0.0045), Vector2(-0.001, ly - 0.0055)])
		# The lips' own undersides are not the chin's: no "under the chin" tone on them.
		lips = Rect2(-0.04, _mouth_at.y - 0.022, 0.08, 0.05)
	# Shadow shapes on one side, in (|x|, y): convex-or-not polygons, tested by crossings.
	var shapes: Array[PackedVector2Array] = [
		# under the brow: a band from the brow down to the top of the eye, a little wider at the inner end
		under_brow,
		bag,
		# temple: beside the eye, up to the hair
		PackedVector2Array([Vector2(ex + hx * 1.22, by.call(ex + hx * 1.22) + 0.008), Vector2(fw + 0.03, by.call(fw) + 0.03), Vector2(fw + 0.03, ey - hy * 1.1), Vector2(ex + hx * 1.28, ey - hy * 0.55)]),
		# below the cheekbone: a wedge from high on the face side down to the mouth corner (the cheekbone above stays lit)
		PackedVector2Array([Vector2(fw + 0.03, ey - hy * 1.2), Vector2(fw + 0.03, my - 0.006), Vector2(mx + 0.008, my - 0.001), Vector2(ex + hx * 0.25, ny - 0.003)]),
		# jaw: the lower side of the face, the chin's centre stays lit
		PackedVector2Array([Vector2(mx + 0.006, my + 0.001), Vector2(fw + 0.03, my - 0.003), Vector2(fw + 0.03, cy - 0.05), Vector2(0.02, cy - 0.012), Vector2(0.024, cy + 0.005)]),
		under_lip,
		# under the nose tip (both sides)
		PackedVector2Array([Vector2(-0.001, ny - 0.0008), Vector2(0.0065, ny - 0.0008), Vector2(0.004, ny - 0.0055), Vector2(-0.001, ny - 0.0055)]),
	]
	# One side of the nose bridge, in (x * nose_side, y).
	var nose: PackedVector2Array = PackedVector2Array([Vector2(0.0012, ey - hy * 0.3), Vector2(0.0065, ey - hy * 0.3), Vector2(0.0085, ny + 0.0015), Vector2(0.0012, ny - 0.001)])
	# Ink on the nose: [a, b] segments in (x * nose_side, y). The jaw line is traced from the face's own front contour.
	var nose_ink: Array = [[Vector2(0.0058, ny + 0.015), Vector2(0.0078, ny + 0.0016)], [Vector2(0.0078, ny + 0.0016), Vector2(0.003, ny - 0.0022)]]
	var jaw_w: float = float(paint.get("jaw_line_m", 0.0024))
	# The jaw contour is traced where the face turns this far from forward (normal z): 0.5 = 60 deg, inside the
	# silhouette, so it reads from the front instead of hiding under the outline and the cowl.
	var jaw_facing: float = float(paint.get("jaw_facing", 0.5))
	var img: Image = (_tiles[_face_paint_tile] as Dictionary)["img"]
	var px: int = img.get_width()
	var data := PackedByteArray()
	data.resize(px * px * 4)
	var cover := PackedByteArray()
	cover.resize(px * px)
	var sides := PackedByteArray()
	sides.resize(px * px)
	var tex_p := PackedVector3Array()
	tex_p.resize(px * px)
	var tex_n := PackedVector3Array()
	tex_n.resize(px * px)
	var cols: Array[Color] = [light, shadow, ink]
	var tri_n: int = 0
	for t in _tris:
		if bool(t["detail"]) or int(t["group"]) != 3 or t.has("roster"):
			continue
		var tri: Vector3i = t["i"]
		var ids: Array[int] = [tri.x, tri.y, tri.z]
		var uv: Array[Vector2] = []
		for i in ids:
			uv.append(_uv[i] * float(px))
		var area: float = (uv[1] - uv[0]).cross(uv[2] - uv[0])
		if absf(area) < 1e-6:
			continue
		tri_n += 1
		var side_bit: int = 1 if (_pos[tri.x].x + _pos[tri.y].x + _pos[tri.z].x) > 0.0 else 2
		# Edge length in texels, so a texel up to 1.5 px outside an edge is still drawn (no seams at island borders).
		var elen: Array[float] = [(uv[2] - uv[1]).length(), (uv[0] - uv[2]).length(), (uv[1] - uv[0]).length()]
		var lo: Vector2i = Vector2i(clampi(int(floor(minf(uv[0].x, minf(uv[1].x, uv[2].x)) - 2.0)), 0, px - 1), clampi(int(floor(minf(uv[0].y, minf(uv[1].y, uv[2].y)) - 2.0)), 0, px - 1))
		var hi: Vector2i = Vector2i(clampi(int(ceil(maxf(uv[0].x, maxf(uv[1].x, uv[2].x)) + 2.0)), 0, px - 1), clampi(int(ceil(maxf(uv[0].y, maxf(uv[1].y, uv[2].y)) + 2.0)), 0, px - 1))
		for yy in range(lo.y, hi.y + 1):
			for xx in range(lo.x, hi.x + 1):
				var q := Vector2(float(xx) + 0.5, float(yy) + 0.5)
				var w0: float = (uv[2] - uv[1]).cross(q - uv[1]) / area
				var w1: float = (uv[0] - uv[2]).cross(q - uv[2]) / area
				var w2: float = 1.0 - w0 - w1
				var d_min: float = minf(w0 * absf(area) / elen[0], minf(w1 * absf(area) / elen[1], w2 * absf(area) / elen[2]))
				if d_min < -1.5:
					continue
				var at: int = yy * px + xx
				var inside: bool = d_min >= 0.0
				if not inside and cover[at] != 0:
					continue
				cover[at] = 2 if inside else 1
				if inside:
					sides[at] |= side_bit
				tex_p[at] = _pos[ids[0]] * w0 + _pos[ids[1]] * w1 + _pos[ids[2]] * w2
				tex_n[at] = (_nor[ids[0]] * w0 + _nor[ids[1]] * w1 + _nor[ids[2]] * w2).normalized()
	# Front contour of the lower face, in 1 mm bins: the outermost forward-facing |x| per height (the jaw's side edge)
	# and the lowest forward-facing y per |x| (the chin's edge). The jaw ink runs just inside both.
	var bin: float = 0.001
	var y_lo: float = cy - 0.02
	var nb_y: int = int((my + 0.02 - y_lo) / bin) + 1
	var nb_x: int = int((fw + 0.01) / bin) + 1
	var edge_x := PackedFloat32Array()
	edge_x.resize(nb_y)
	var edge_y := PackedFloat32Array()
	edge_y.resize(nb_x)
	edge_y.fill(1.0e9)
	for at in range(px * px):
		if cover[at] != 2 or tex_n[at].z < jaw_facing:
			continue
		var p: Vector3 = tex_p[at]
		var by_i: int = int((p.y - y_lo) / bin)
		if by_i >= 0 and by_i < nb_y:
			edge_x[by_i] = maxf(edge_x[by_i], absf(p.x))
		var bx_i: int = int(absf(p.x) / bin)
		if bx_i < nb_x:
			edge_y[bx_i] = minf(edge_y[bx_i], p.y)
	var covered: int = 0
	var overlap: int = 0
	var inked: int = 0
	var ink_box := AABB()
	for at in range(px * px):
		var c: Color = light
		if cover[at] != 0:
			var p: Vector3 = tex_p[at]
			var n: Vector3 = tex_n[at]
			var tone: int = _face_tone(p, n, shapes, nose, nose_ink, nose_side, line_w, my, lips)
			if tone != 2 and n.z > jaw_facing - 0.25 and p.y < my + 0.012:
				# Jaw line: inside the side edge, tapering to nothing at mouth height; and along the chin's lower edge.
				var by_i: int = int((p.y - y_lo) / bin)
				var bx_i: int = int(absf(p.x) / bin)
				var taper: float = clampf((my + 0.012 - p.y) / 0.03, 0.0, 1.0)
				if by_i >= 0 and by_i < nb_y and edge_x[by_i] > 0.0 and absf(p.x) > edge_x[by_i] - jaw_w * taper:
					tone = 2
				elif bx_i < nb_x and edge_y[bx_i] < 1.0e8 and p.y < edge_y[bx_i] + jaw_w:
					tone = 2
				if tone == 2:
					ink_box = AABB(p, Vector3.ZERO) if ink_box.size == Vector3.ZERO and ink_box.position == Vector3.ZERO else ink_box.expand(p)
			inked += 1 if tone == 2 else 0
			c = cols[tone]
			covered += 1
			overlap += 1 if sides[at] == 3 else 0
		data[at * 4] = c.r8
		data[at * 4 + 1] = c.g8
		data[at * 4 + 2] = c.b8
		data[at * 4 + 3] = 255
	img.set_data(px, px, false, Image.FORMAT_RGBA8, data)
	report["face_paint"] = {"tris": tri_n, "texels": covered, "inked": inked, "both_sides": overlap, "ms": Time.get_ticks_msec() - t0,
		"jaw_ink_y": [snappedf(ink_box.position.y, 0.0001), snappedf(ink_box.end.y, 0.0001)], "jaw_ink_z": [snappedf(ink_box.position.z, 0.0001), snappedf(ink_box.end.z, 0.0001)],
		"landmarks": {"eye": [snappedf(ex, 0.0001), snappedf(ey, 0.0001), snappedf(hx, 0.0001), snappedf(hy, 0.0001)], "face_w": snappedf(fw, 0.0001),
		"mouth": [snappedf(mx, 0.0001), snappedf(my, 0.0001)], "nose_y": snappedf(ny, 0.0001), "chin_y": snappedf(cy, 0.0001), "brow": [snappedf(ba, 0.0001), snappedf(bb, 0.001)]}}

# 0 light, 1 shadow, 2 ink for one face point (rest space: +Z forward, model's left on +X).
static func _face_tone(p: Vector3, n: Vector3, shapes: Array[PackedVector2Array], nose: PackedVector2Array, nose_ink: Array, nose_side: float, line_w: float, my: float, lips: Rect2) -> int:
	if n.z < -0.05:
		return 0 # sides and back of the head: hair covers them, the lighting shades them
	var q := Vector2(absf(p.x), p.y)
	var qs := Vector2(p.x * nose_side, p.y)
	for seg in nose_ink:
		if _seg_dist(seg[0], seg[1], qs) < line_w:
			return 2
	if n.y < -0.45 and p.y < my and not lips.has_point(Vector2(p.x, p.y)):
		return 1 # under the chin and jaw
	if _in_poly(nose, qs):
		return 1
	for poly in shapes:
		if _in_poly(poly, q):
			return 1
	return 0

static func _in_poly(poly: PackedVector2Array, q: Vector2) -> bool:
	var inside: bool = false
	var j: int = poly.size() - 1
	for i in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if (a.y > q.y) != (b.y > q.y) and q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return inside

static func _seg_dist(a: Vector2, b: Vector2, q: Vector2) -> float:
	var ab: Vector2 = b - a
	var t: float = clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)
	return (a + ab * t).distance_to(q)

# Face landmarks for the paint, from the reshaped detail boxes and the face-skin vertices (rest space, metres).
func _face_landmarks(boxes: Dictionary) -> Dictionary:
	for key in ["1L", "1R", "2L", "2R", "4L", "4R"]:
		if not boxes.has(key):
			return {}
	if not (boxes.has("3L") or boxes.has("3R")):
		return {}
	# The iris boxes place the eye (the eyeline quad spans the whole face, so feature 1 cannot); an anime eye is about
	# twice the iris wide.
	var i_l: AABB = boxes["4L"]
	var i_r: AABB = boxes["4R"]
	var lm: Dictionary = {}
	lm["ex"] = (absf(i_l.get_center().x) + absf(i_r.get_center().x)) * 0.5
	lm["ey"] = (i_l.get_center().y + i_r.get_center().y) * 0.5
	lm["hx"] = maxf(i_l.size.x, i_r.size.x) * 1.0
	lm["hy"] = maxf(i_l.size.y, i_r.size.y) * 0.5
	if not _eyes.is_empty():
		# The base irises are only a ruler here (drawn eyes replace them): the same share of them 1b's narrowed eyes had.
		lm["ex"] = (absf((_eye_at[0] as Vector2).x) + absf((_eye_at[1] as Vector2).x)) * 0.5
		lm["ey"] = ((_eye_at[0] as Vector2).y + (_eye_at[1] as Vector2).y) * 0.5
		lm["hx"] = float(lm["hx"]) * 0.8
		lm["hy"] = float(lm["hy"]) * 0.55
	var mouth: AABB = boxes["3L"] if boxes.has("3L") else boxes["3R"]
	if boxes.has("3L") and boxes.has("3R"):
		mouth = (boxes["3L"] as AABB).merge(boxes["3R"])
	lm["my"] = mouth.get_center().y
	lm["mx"] = mouth.size.x * 0.25 # the mouth quad holds every expression; the closed mouth is about half its width
	# Brow centre line y = a + b * |x| (least squares over both brows' vertices).
	var sx: float = 0.0
	var sy: float = 0.0
	var sxx: float = 0.0
	var sxy: float = 0.0
	var nb: int = 0
	var fw: float = 0.0
	var ny: float = -1.0
	var nz: float = -1.0e9
	var cy: float = 1.0e9
	var ey: float = lm["ey"]
	# Face skin = vertices of the kept face triangles (the trimmed ears' vertices stay in the pool, far out at the sides).
	var face_v: Dictionary = {}
	for t in _tris:
		if not bool(t["detail"]) and int(t["group"]) == 3 and not t.has("roster"):
			var tri: Vector3i = t["i"]
			face_v[tri.x] = true
			face_v[tri.y] = true
			face_v[tri.z] = true
	for v in range(_pos.size()):
		if _vertex_feat[v] == 2:
			var x: float = absf(_pos[v].x)
			sx += x
			sy += _pos[v].y
			sxx += x * x
			sxy += x * _pos[v].y
			nb += 1
		elif face_v.has(v):
			var p: Vector3 = _pos[v]
			if absf(p.y - ey) < 0.012 and _nor[v].z > 0.3:
				fw = maxf(fw, absf(p.x))
			if absf(p.x) < 0.006 and p.y < ey - float(lm["hy"]) and p.y > float(lm["my"]) and p.z > nz:
				nz = p.z
				ny = p.y
			if absf(p.x) < 0.01 and _nor[v].z > 0.35:
				cy = minf(cy, p.y)
	if nb < 4 or ny < 0.0 or cy > 1.0e8:
		return {}
	var den: float = float(nb) * sxx - sx * sx
	lm["brow_b"] = (float(nb) * sxy - sx * sy) / den if absf(den) > 1e-12 else 0.0
	lm["brow_a"] = (sy - float(lm["brow_b"]) * sx) / float(nb)
	if not _eyes.is_empty():
		var ctl: Array = _eyes["brow"]
		lm["brow_b"] = (float(ctl[2][1]) - float(ctl[0][1])) / (float(ctl[2][0]) - float(ctl[0][0]))
		lm["brow_a"] = float(lm["ey"]) + float(ctl[0][1]) * 0.001 - float(lm["brow_b"]) * (float(lm["ex"]) + float(ctl[0][0]) * 0.001)
	lm["fw"] = fw
	lm["ny"] = ny
	lm["cy"] = cy
	return lm

func _flat_tile(c: Color) -> int:
	var key: String = "0|%s" % c.to_html()
	if not _tile_ids.has(key):
		_tile_ids[key] = _tiles.size()
		_tiles.append({"img": null, "tint": c, "boost": 1.0})
	return _tile_ids[key]

func _strongest_bone(bones_in: PackedInt32Array, weights_in: PackedFloat32Array, bind_bone: PackedInt32Array, v: int, per: int) -> String:
	var best: int = -1
	var best_w: float = -1.0
	for k in range(per):
		var w: float = weights_in[v * per + k] if (v * per + k) < weights_in.size() else 0.0
		if w > best_w:
			best_w = w
			var bi: int = bones_in[v * per + k]
			best = bind_bone[bi] if bi < bind_bone.size() else -1
	return _skel.get_bone_name(best) if best >= 0 else ""

func _keeps_skin(bone_name: String) -> bool:
	for word in ((roster.get("suit", {}) as Dictionary).get("keep_bones", []) as Array):
		if bone_name.contains(str(word)):
			return true
	return false

# Loads the parts scene (tools/roster/build_<id>.py), adds its new bones to the base skeleton and puts every part
# under the base skeleton with a skin bound by bone NAME. Parts are authored in the base rest space, so they bind
# with the base meshes' own bind poses and deform exactly like the body under them.
func _graft(root: Node3D) -> bool:
	var parts_path: String = str(roster.get("parts", ""))
	var packed: PackedScene = load(parts_path) as PackedScene
	if packed == null:
		errors.append("roster parts %s do not load (build them: %s)" % [parts_path, roster.get("build", "")])
		return false
	var parts: Node = packed.instantiate()
	var found: Array[Node] = parts.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		errors.append("roster parts have no skeleton")
		parts.free()
		return false
	var pskel: Skeleton3D = found[0] as Skeleton3D
	# Same rest space? The head must sit where the base head is.
	var head_p: int = pskel.find_bone("Head")
	var head_b: int = _skel.find_bone("Head")
	var offset := Vector3.ZERO
	if head_p >= 0 and head_b >= 0:
		offset = _skel.get_bone_global_rest(head_b).origin - pskel.get_bone_global_rest(head_p).origin
	if offset.length() > 0.05:
		errors.append("roster parts are %.3f m away from the base rig (wrong rig.json?)" % offset.length())
		parts.free()
		return false
	# Base bind poses by bone name (the parts bind with the same ones).
	var base_bind: Dictionary = {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var bskin: Skin = (node as MeshInstance3D).skin
		if bskin == null:
			continue
		for i in range(bskin.get_bind_count()):
			var bname: String = bskin.get_bind_name(i)
			if bname.is_empty() and bskin.get_bind_bone(i) >= 0:
				bname = _skel.get_bone_name(bskin.get_bind_bone(i))
			if not base_bind.has(bname):
				base_bind[bname] = bskin.get_bind_pose(i)
	# New bones (coat-tail chains), parented by name, rest = translation only.
	for b in range(pskel.get_bone_count()):
		var bname: String = pskel.get_bone_name(b)
		if _skel.find_bone(bname) >= 0:
			continue
		var parent_name: String = pskel.get_bone_name(pskel.get_bone_parent(b)) if pskel.get_bone_parent(b) >= 0 else "Hips"
		var parent: int = _skel.find_bone(parent_name)
		if parent < 0:
			errors.append("roster bone %s hangs from %s, which the base rig does not have" % [bname, parent_name])
			parts.free()
			return false
		var idx: int = _skel.get_bone_count()
		_skel.add_bone(bname)
		_skel.set_bone_parent(idx, parent)
		var global_rest := Transform3D(Basis.IDENTITY, pskel.get_bone_global_rest(b).origin + offset)
		_skel.set_bone_rest(idx, _skel.get_bone_global_rest(parent).affine_inverse() * global_rest)
		_skel.reset_bone_pose(idx)
	var grafted: int = 0
	for node in parts.find_children("*", "MeshInstance3D", true, false):
		var pm: MeshInstance3D = node as MeshInstance3D
		if pm.mesh == null or pm.skin == null:
			continue
		var to_p: Transform3D = Transform3D.IDENTITY
		var cur: Node = pm
		while cur != null and cur != pskel:
			if cur is Node3D:
				to_p = (cur as Node3D).transform * to_p
			cur = cur.get_parent()
		var mesh := ArrayMesh.new()
		for s in range(pm.mesh.get_surface_count()):
			var arrays: Array = pm.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for v in range(verts.size()):
				verts[v] = to_p * verts[v] + offset
				if v < norms.size():
					norms[v] = (to_p.basis * norms[v]).normalized()
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(s, pm.mesh.surface_get_material(s))
		var skin := Skin.new()
		for i in range(pm.skin.get_bind_count()):
			var bname: String = pm.skin.get_bind_name(i)
			if bname.is_empty():
				bname = pskel.get_bone_name(pm.skin.get_bind_bone(i))
			var bone: int = _skel.find_bone(bname)
			skin.add_named_bind(bname, base_bind.get(bname, _skel.get_bone_global_rest(maxi(bone, 0)).affine_inverse()))
		var mi := MeshInstance3D.new()
		mi.name = "Roster_" + String(pm.name)
		mi.mesh = mesh
		mi.skin = skin
		mi.set_meta("roster_part", true)
		if String(pm.name).begins_with("Prop_"):
			mi.set_meta("roster_prop", String(pm.name))
			if not _props.has(String(pm.name)):
				_props.append(String(pm.name))
		_skel.add_child(mi)
		mi.skeleton = NodePath("..")
		grafted += 1
	parts.free()
	_graft_springs(root)
	report["roster_parts"] = grafted
	return grafted > 0

# Spring chains: the ones that only moved hidden hair / skirt / sleeves go; the roster's own chains are added,
# copied from a skirt chain so they keep its leg colliders.
func _graft_springs(root: Node3D) -> void:
	var secondary: Node = root.get_node_or_null("secondary")
	if secondary == null:
		return
	var chains: Array = secondary.get("spring_bones")
	var template: Resource = null
	var kept: Array = chains.duplicate()
	kept.clear()
	for chain in chains:
		var joints: PackedStringArray = chain.joint_nodes
		if template == null and str(joints[0]).contains("Skirt"):
			template = chain
		var drop: bool = false
		for word in (roster.get("drop_springs", []) as Array):
			if str(joints[0]).contains(str(word)):
				drop = true
		if not drop:
			kept.append(chain)
	var settings: Dictionary = roster.get("spring_settings", {})
	for spec in (roster.get("springs", []) as Array):
		if template == null:
			break
		var chain: Resource = template.duplicate(true)
		chain.resource_name = str(spec["name"])
		var joints := PackedStringArray(spec["joints"] as Array)
		var tail_blank: bool = (template.joint_nodes as PackedStringArray)[-1] == ""
		if tail_blank:
			joints.append("")
		chain.joint_nodes = joints
		for key in ["stiffness_force", "gravity_power", "gravity_dir", "drag_force", "hit_radius"]:
			var arr: Variant = chain.get(key)
			if not (arr is Array or arr is PackedFloat32Array or arr is PackedFloat64Array or arr is PackedVector3Array):
				continue
			var first: Variant = arr[0] if arr.size() > 0 else null
			if first == null:
				continue
			var grown: Variant = arr.duplicate()
			grown.resize(joints.size())
			for j in range(joints.size()):
				var val: Variant = first
				if key == "stiffness_force" and settings.has("stiffness"):
					val = float(settings["stiffness"])
				elif key == "drag_force" and settings.has("drag"):
					val = float(settings["drag"])
				elif key == "gravity_power" and settings.has("gravity"):
					val = float(settings["gravity"])
				grown[j] = val
			chain.set(key, grown)
		kept.append(chain)
	secondary.set("spring_bones", kept)

# The scene is not in a tree here, so chain the local transforms by hand.
func _relative_to_skeleton(node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != _skel:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _image_of(tex: Texture2D) -> Image:
	var img: Image = tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img

func _sample(img: Image, uv: Vector2) -> Color:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var x: float = fposmod(uv.x, 1.0) * float(w) - 0.5
	var y: float = fposmod(uv.y, 1.0) * float(h) - 0.5
	var x0: int = floori(x)
	var y0: int = floori(y)
	var fx: float = x - float(x0)
	var fy: float = y - float(y0)
	var c00: Color = img.get_pixel(posmod(x0, w), posmod(y0, h))
	var c10: Color = img.get_pixel(posmod(x0 + 1, w), posmod(y0, h))
	var c01: Color = img.get_pixel(posmod(x0, w), posmod(y0 + 1, h))
	var c11: Color = img.get_pixel(posmod(x0 + 1, w), posmod(y0 + 1, h))
	return c00.lerp(c10, fx).lerp(c01.lerp(c11, fx), fy)

# ---- 2. our bone names ---------------------------------------------------------
func _rename_bones(root: Node3D) -> void:
	var renames: Dictionary = {}
	var has_upper: bool = _skel.find_bone("UpperChest") >= 0
	for i in range(_skel.get_bone_count()):
		var n: String = _skel.get_bone_name(i)
		if VrmMap.TO_OURS.has(n):
			renames[n] = VrmMap.TO_OURS[n]
	if has_upper:
		renames["Chest"] = VrmMap.CHEST_LOW
		renames["UpperChest"] = "Chest"
	for old in renames.keys():
		var idx: int = _skel.find_bone(old)
		if idx >= 0:
			_skel.set_bone_name(idx, renames[old])
	# Spring chains name their joints, so they follow the renames.
	var renamed: Dictionary = {}
	var secondary: Node = root.get_node_or_null("secondary")
	if secondary != null:
		var chains: Array = secondary.get("spring_bones")
		for chain in chains:
			var joints: PackedStringArray = chain.joint_nodes
			for j in range(joints.size()):
				if renames.has(joints[j]):
					joints[j] = renames[joints[j]]
			chain.joint_nodes = joints
			if renames.has(chain.center_bone):
				chain.center_bone = renames[chain.center_bone]
			for group in chain.collider_groups:
				_rename_colliders(group, renames, renamed)
		for group in (secondary.get("collider_groups") as Array):
			_rename_colliders(group, renames, renamed)
		for collider in (secondary.get("collider_library") as Array):
			_rename_collider(collider, renames, renamed)
	# The humanoid map (profile bone -> skeleton bone) follows too.
	var vrm_meta: Variant = root.get("vrm_meta")
	if vrm_meta is Resource and (vrm_meta as Resource).get("humanoid_bone_mapping") is BoneMap:
		var bone_map: BoneMap = (vrm_meta as Resource).get("humanoid_bone_mapping")
		if bone_map.profile != null:
			for i in range(bone_map.profile.bone_size):
				var profile_bone: StringName = bone_map.profile.get_bone_name(i)
				var current: String = bone_map.get_skeleton_bone_name(profile_bone)
				if renames.has(current):
					bone_map.set_skeleton_bone_name(profile_bone, renames[current])

func _rename_colliders(group: Resource, renames: Dictionary, renamed: Dictionary) -> void:
	if group == null:
		return
	for collider in (group.get("colliders") as Array):
		_rename_collider(collider, renames, renamed)

func _rename_collider(collider: Resource, renames: Dictionary, renamed: Dictionary) -> void:
	# Chest and UpperChest swap names, so each collider is renamed exactly once.
	if collider == null or renamed.has(collider):
		return
	renamed[collider] = true
	var current: String = collider.get("bone")
	if renames.has(current):
		collider.set("bone", renames[current])

# ---- 3. regions ------------------------------------------------------------------
func _classify_regions() -> void:
	var bone_region: PackedInt32Array = PackedInt32Array()
	for b in range(_skel.get_bone_count()):
		bone_region.append(VrmMap.region_of_bone(_skel, b))
	for v in range(_pos.size()):
		var sums: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
		for j in range(4):
			sums[bone_region[_bones[v * 4 + j]]] += _weights[v * 4 + j]
		var best: int = 0
		for r in range(1, VrmMap.REGION_COUNT):
			if sums[r] > sums[best]:
				best = r
		_vertex_region.append(best)
	for t in _tris:
		var tri: Vector3i = t["i"]
		var votes: Array[int] = [0, 0, 0, 0, 0]
		votes[_vertex_region[tri.x]] += 1
		votes[_vertex_region[tri.y]] += 1
		votes[_vertex_region[tri.z]] += 1
		var winner: int = _vertex_region[tri.x]
		for r in range(VrmMap.REGION_COUNT):
			if votes[r] >= 2:
				winner = r
		t["region"] = VrmMap.REGION_HEAD if t["detail"] else winner

# A vertex belongs to the hand when its strongest influence is a hand or finger bone (skin = 1, cloth = 2).
# Cloth within reach of a wrist and not behind it (a sleeve's bell cuff), whatever bone it is weighted to.
const CUFF_BEHIND: float = 0.08
const CUFF_RADIUS: float = 0.2

func _is_cuff(v: int, wrists: Array) -> bool:
	for w in wrists:
		var rel: Vector3 = _pos[v] - (w["origin"] as Vector3)
		if rel.length() < CUFF_RADIUS and rel.dot(w["forward"] as Vector3) > -CUFF_BEHIND:
			return true
	return false

func _classify_hands() -> void:
	var wrists: Array = []
	for side in ["L", "R"]:
		var hand: int = _skel.find_bone("Hand_" + side)
		var elbow: int = _skel.find_bone("Elbow_" + side)
		if hand >= 0 and elbow >= 0:
			var origin: Vector3 = _skel.get_bone_global_rest(hand).origin
			wrists.append({"origin": origin, "forward": (origin - _skel.get_bone_global_rest(elbow).origin).normalized()})
	var hand_bone: PackedByteArray = PackedByteArray()
	for b in range(_skel.get_bone_count()):
		hand_bone.append(1 if VrmMap.is_hand_bone(_skel.get_bone_name(b)) else 0)
	_vertex_hand.resize(_pos.size())
	for v in range(_pos.size()):
		var best: int = 0
		for j in range(1, 4):
			if _weights[v * 4 + j] > _weights[v * 4 + best]:
				best = j
		# Skin only: a sleeve cuff weighted to the hand is cloth and is cut with the forearm.
		var on_hand: bool = hand_bone[_bones[v * 4 + best]] == 1
		# 1 = bare hand (spared by the near-cut, thicker ink), 2 = cloth worn on the hand (a cuff: hidden in first person).
		_vertex_hand[v] = 0.0
		if on_hand and (_vertex_group[v] == 0 or _vertex_suit[v] == 1):
			_vertex_hand[v] = 1.0
		elif _vertex_group[v] == 2 and _is_cuff(v, wrists):
			_vertex_hand[v] = 2.0

func _face_centre() -> Vector3:
	var centre: Vector3 = Vector3.ZERO
	var n: int = 0
	for v in range(_pos.size()):
		if _vertex_group[v] == 3:
			centre += _pos[v]
			n += 1
	return centre / float(n) if n > 0 else Vector3.ZERO

# Which triangles get the ink pass: the silhouette (body, face, outer hair shell, outfit) yes,
# inner hair strands, eyes and small accessories no.
func _classify_outline() -> void:
	var centre: Vector3 = _face_centre()
	var az_bins: int = 16
	var el_bins: int = 8
	var rmax: PackedFloat32Array = PackedFloat32Array()
	rmax.resize(az_bins * el_bins)
	var tri_bin: PackedInt32Array = PackedInt32Array()
	var tri_r: PackedFloat32Array = PackedFloat32Array()
	for t in _tris:
		var bin: int = -1
		var r: float = 0.0
		if int(t["group"]) == 1:
			var tri: Vector3i = t["i"]
			var c: Vector3 = (_pos[tri.x] + _pos[tri.y] + _pos[tri.z]) / 3.0 - centre
			r = c.length()
			if r > 0.0001:
				var d: Vector3 = c / r
				var az: int = clampi(int((atan2(d.x, d.z) / TAU + 0.5) * float(az_bins)), 0, az_bins - 1)
				var el: int = clampi(int((asin(clampf(d.y, -1.0, 1.0)) / PI + 0.5) * float(el_bins)), 0, el_bins - 1)
				bin = az * el_bins + el
				rmax[bin] = maxf(rmax[bin], r)
		tri_bin.append(bin)
		tri_r.append(r)
	for i in range(_tris.size()):
		var t: Dictionary = _tris[i]
		var surf_diag: float = _surf_size[int(t["surf"])]
		var outline: bool = true
		if bool(t["detail"]):
			outline = false
		elif t.has("roster"):
			# Roster parts are drawn as silhouette pieces: always on the ink surface (no extra flat draw call).
			# A painted decal (the scar) rides that surface with zero ink width.
			outline = true
			if bool(t["roster"]):
				var tri_s: Vector3i = t["i"]
				for vi in [tri_s.x, tri_s.y, tri_s.z]:
					_vertex_width[vi] = 0.0
		elif int(t["group"]) == 1:
			outline = surf_diag >= HAIR_STRAND_SIZE and (tri_bin[i] < 0 or tri_r[i] >= rmax[tri_bin[i]] * OUTER_SHELL)
		else:
			outline = surf_diag >= ACCESSORY_SIZE
		t["outline"] = outline

# ---- 4. palette -------------------------------------------------------------------
func _quantise() -> PackedColorArray:
	var palette: PackedColorArray = PackedColorArray()
	var group_range: Dictionary = {}
	for key in ["skin", "hair", "cloth"]:
		var group: int = {"skin": 0, "hair": 1, "cloth": 2}[key]
		var samples: PackedColorArray = PackedColorArray()
		var stride: int = 1
		var count: int = 0
		for v in range(_pos.size()):
			if _vertex_group[v] == group or (group == 0 and _vertex_group[v] == 3):
				count += 1
		stride = maxi(1, _idiv(count, SAMPLE_CAP))
		var n: int = 0
		for v in range(_pos.size()):
			if _vertex_group[v] == group or (group == 0 and _vertex_group[v] == 3):
				# Skin textures paint the parts a garment covers black; those texels must not become a skin tone.
				if n % stride == 0 and (group != 0 or _vertex_color[v].get_luminance() > SKIN_MIN_LUM):
					samples.append(_vertex_color[v])
				n += 1
		var start: int = palette.size()
		if not samples.is_empty():
			palette.append_array(_median_cut(samples, int(PALETTE_GROUPS[key])))
		group_range[group] = Vector2i(start, palette.size())
	group_range[3] = group_range[0]
	# The skin group can hold fewer than its share (a roster's single flat tone): the next groups start right after it.
	_skin_count = (group_range[0] as Vector2i).y - (group_range[0] as Vector2i).x
	for v in range(_pos.size()):
		if _vertex_group[v] == 4:
			_vertex_palette.append(0)
			continue
		var span: Vector2i = group_range[_vertex_group[v]]
		var best: int = span.x
		var best_d: float = 1.0e9
		var c: Color = _vertex_color[v]
		if (_vertex_group[v] == 0 or _vertex_group[v] == 3) and c.get_luminance() <= SKIN_MIN_LUM and span.y > span.x:
			var bright: int = span.x
			for p in range(span.x, span.y):
				if palette[p].get_luminance() > palette[bright].get_luminance():
					bright = p
			_vertex_palette.append(bright)
			continue
		for p in range(span.x, span.y):
			var q: Color = palette[p]
			var d: float = (c.r - q.r) * (c.r - q.r) * 0.3 + (c.g - q.g) * (c.g - q.g) * 0.59 + (c.b - q.b) * (c.b - q.b) * 0.11
			if d < best_d:
				best_d = d
				best = p
		_vertex_palette.append(best)
	if palette.size() > MAX_PALETTE:
		errors.append("palette has %d colours, the shader holds %d" % [palette.size(), MAX_PALETTE])
	return palette

func _median_cut(samples: PackedColorArray, k: int) -> PackedColorArray:
	# Flat-coloured parts (the roster): no more colours than slots = keep them exactly. The cut below splits by vertex
	# count, so it would double the large colours and average the small ones away (an accent stripe).
	var distinct: Dictionary = {}
	for c in samples:
		distinct[c] = true
		if distinct.size() > k:
			break
	if distinct.size() <= k:
		return PackedColorArray(distinct.keys())
	var boxes: Array = [Array(samples)]
	while boxes.size() < k:
		var pick: int = -1
		var pick_score: float = 0.0
		var pick_axis: int = 0
		for bi in range(boxes.size()):
			var box: Array = boxes[bi]
			if box.size() < 2:
				continue
			var lo: Vector3 = Vector3(9.0, 9.0, 9.0)
			var hi: Vector3 = Vector3(-9.0, -9.0, -9.0)
			for c in box:
				var col: Color = c
				lo = lo.min(Vector3(col.r, col.g, col.b))
				hi = hi.max(Vector3(col.r, col.g, col.b))
			var spread: Vector3 = hi - lo
			var axis: int = 0
			if spread.y > spread[axis]:
				axis = 1
			if spread.z > spread[axis]:
				axis = 2
			var score: float = spread[axis] * sqrt(float(box.size()))
			if score > pick_score:
				pick_score = score
				pick = bi
				pick_axis = axis
		if pick < 0 or pick_score < 0.004:
			break
		var chosen: Array = boxes[pick]
		chosen.sort_custom(func(a: Color, b: Color) -> bool: return a[pick_axis] < b[pick_axis])
		var mid: int = _idiv(chosen.size(), 2)
		boxes[pick] = chosen.slice(0, mid)
		boxes.append(chosen.slice(mid))
	var out: PackedColorArray = PackedColorArray()
	for box in boxes:
		var sum: Vector3 = Vector3.ZERO
		for c in box:
			var col: Color = c
			sum += Vector3(col.r, col.g, col.b)
		sum /= float(maxi(box.size(), 1))
		out.append(Color(sum.x, sum.y, sum.z))
	return out

# ---- 5. the anime-face normal trick ---------------------------------------------------
# Face-skin normals follow a sphere around the head, so the two-band shadow edge is a
# clean curve from every light angle instead of following the nose and brow topology.
# Each eye and the mouth get their own centre height, so the runtime can squash them (blink, shout) around it.
func _bake_expression_centres() -> void:
	_vertex_dy.resize(_pos.size())
	_vertex_dy.fill(0.0)
	var eye_x: float = 0.0
	var eye_n: int = 0
	for v in range(_pos.size()):
		if VrmMap.is_eye_feature(_vertex_feat[v]):
			eye_x += _pos[v].x
			eye_n += 1
	if eye_n > 0:
		eye_x /= float(eye_n)
	# Centre y per (feature, side): mean of that feature's vertices.
	var sums: Dictionary = {}
	var counts: Dictionary = {}
	for v in range(_pos.size()):
		var f: int = _vertex_feat[v]
		if VrmMap.is_eye_feature(f) or f == 3:
			var key: int = 2 + (1 if _pos[v].x > eye_x else 0) if VrmMap.is_eye_feature(f) else f * 2
			sums[key] = float(sums.get(key, 0.0)) + _pos[v].y
			counts[key] = int(counts.get(key, 0)) + 1
	for v in range(_pos.size()):
		var f: int = _vertex_feat[v]
		if VrmMap.is_eye_feature(f) or f == 3:
			var key: int = 2 + (1 if _pos[v].x > eye_x else 0) if VrmMap.is_eye_feature(f) else f * 2
			_vertex_dy[v] = _pos[v].y - float(sums[key]) / float(counts[key])

func _face_normals(blend: float) -> void:
	var centre: Vector3 = Vector3.ZERO
	var n: int = 0
	for v in range(_pos.size()):
		if _vertex_group[v] == 3:
			centre += _pos[v]
			n += 1
	if n == 0:
		return
	centre /= float(n)
	var first: bool = true
	for v in range(_pos.size()):
		if _vertex_group[v] == 3:
			if first:
				_face_box = AABB(_pos[v], Vector3.ZERO)
				first = false
			else:
				_face_box = _face_box.expand(_pos[v])
	if face_flat_tilt >= 0.0:
		# A3 part 2 item 10: one flat plane for the whole face. Forward = the face's average modelled normal, level, tilted up.
		var fwd: Vector3 = Vector3.ZERO
		for v in range(_pos.size()):
			if _vertex_group[v] == 3:
				fwd += _nor[v]
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.0001 else Vector3.BACK
		var tilt: float = deg_to_rad(face_flat_tilt)
		var flat_n: Vector3 = (fwd * cos(tilt) + Vector3.UP * sin(tilt)).normalized()
		for v in range(_pos.size()):
			if _vertex_group[v] == 3:
				_nor[v] = flat_n
		return
	if blend <= 0.0:
		return
	for v in range(_pos.size()):
		if _vertex_group[v] == 3:
			var sphere: Vector3 = (_pos[v] - centre).normalized()
			_nor[v] = _nor[v].lerp(sphere, clampf(blend, 0.0, 1.0)).normalized()

# ---- 5b. the albedo atlas ---------------------------------------------------------------
# One atlas for every body texture (face skin, body skin, clothes, hair), shelf packed with a common
# scale so it fits albedo_size. Saves <name>.albedo.png and the half-size <name>.albedo_low.png, and
# writes their import files so Godot compresses them (ETC2/ASTC on Android) and makes mipmaps.
# Returns one normalised Rect2 per tile.
func _build_albedo_atlas(vrm_name: String) -> Array:
	var rects: Array = []
	if _tiles.is_empty():
		return rects
	var scale_f: float = 1.0
	var placed: Array = []
	while scale_f > 0.05:
		placed.clear()
		var cursor_x: int = 0
		var cursor_y: int = 0
		var row_h: int = 0
		var fits: bool = true
		for tile in _tiles:
			var img: Image = tile["img"]
			var sw: int = img.get_width() if img != null else 8
			var sh: int = img.get_height() if img != null else 8
			var tile_scale: float = minf(1.0, scale_f * float(tile["boost"]))
			var w: int = maxi(8, int(sw * tile_scale) & ~3) if img != null else 8
			var h: int = maxi(8, int(sh * tile_scale) & ~3) if img != null else 8
			var cell_w: int = w + ALBEDO_PAD * 2
			var cell_h: int = h + ALBEDO_PAD * 2
			if cursor_x + cell_w > albedo_size:
				cursor_x = 0
				cursor_y += row_h
				row_h = 0
			if cell_w > albedo_size or cursor_y + cell_h > albedo_size:
				fits = false
				break
			placed.append(Rect2i(cursor_x + ALBEDO_PAD, cursor_y + ALBEDO_PAD, w, h))
			cursor_x += cell_w
			row_h = maxi(row_h, cell_h)
		if fits:
			break
		scale_f *= 0.9
	if placed.size() != _tiles.size():
		errors.append("the body textures do not fit a %d atlas" % albedo_size)
		return rects
	var atlas: Image = Image.create(albedo_size, albedo_size, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0.5, 0.5, 0.5, 1.0))
	for i in range(_tiles.size()):
		var tile: Dictionary = _tiles[i]
		var r: Rect2i = placed[i]
		var piece: Image
		if tile["img"] != null:
			piece = (tile["img"] as Image).duplicate()
			if piece.is_compressed():
				piece.decompress()
			piece.convert(Image.FORMAT_RGBA8)
			piece.resize(r.size.x, r.size.y, Image.INTERPOLATE_LANCZOS)
		else:
			piece = Image.create(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
			piece.fill(Color.WHITE)
		var tint: Color = tile["tint"]
		if absf(tint.r - 1.0) + absf(tint.g - 1.0) + absf(tint.b - 1.0) > 0.03:
			for y in range(r.size.y):
				for x in range(r.size.x):
					var p: Color = piece.get_pixel(x, y)
					piece.set_pixel(x, y, Color(p.r * tint.r, p.g * tint.g, p.b * tint.b, 1.0))
		atlas.blit_rect(piece, Rect2i(0, 0, r.size.x, r.size.y), r.position)
		# Edge padding, so mipmaps and filtering never pull in a neighbour tile.
		for k in range(1, ALBEDO_PAD + 1):
			atlas.blit_rect(piece, Rect2i(0, 0, 1, r.size.y), r.position + Vector2i(-k, 0))
			atlas.blit_rect(piece, Rect2i(r.size.x - 1, 0, 1, r.size.y), r.position + Vector2i(r.size.x - 1 + k, 0))
		for k in range(1, ALBEDO_PAD + 1):
			atlas.blit_rect(atlas, Rect2i(r.position.x - ALBEDO_PAD, r.position.y, r.size.x + ALBEDO_PAD * 2, 1), Vector2i(r.position.x - ALBEDO_PAD, r.position.y - k))
			atlas.blit_rect(atlas, Rect2i(r.position.x - ALBEDO_PAD, r.position.y + r.size.y - 1, r.size.x + ALBEDO_PAD * 2, 1), Vector2i(r.position.x - ALBEDO_PAD, r.position.y + r.size.y - 1 + k))
		rects.append(Rect2(Vector2(r.position) / float(albedo_size), Vector2(r.size) / float(albedo_size)))
	atlas.convert(Image.FORMAT_RGB8)
	var full_path: String = "%s%s.albedo.png" % [OUT_DIR, vrm_name]
	var low_path: String = "%s%s.albedo_low.png" % [OUT_DIR, vrm_name]
	atlas.save_png(ProjectSettings.globalize_path(full_path))
	var low: Image = atlas.duplicate()
	low.resize(maxi(256, _idiv(albedo_size, 2)), maxi(256, _idiv(albedo_size, 2)), Image.INTERPOLATE_LANCZOS)
	low.save_png(ProjectSettings.globalize_path(low_path))
	_write_compressed_import(full_path)
	_write_compressed_import(low_path)
	report["albedo_scale"] = snappedf(scale_f, 0.01)
	return rects

# Godot imports a PNG as lossless unless told otherwise, and only an editor session would flip it
# to VRAM compression. A .import file we write first makes the headless import do it: VRAM
# compressed (ETC2/ASTC for phones, BC on desktop) with mipmaps. An existing file is left alone.
func _write_compressed_import(res_path: String, overwrite: bool = false, has_alpha: bool = false) -> void:
	var import_path: String = ProjectSettings.globalize_path(res_path) + ".import"
	if FileAccess.file_exists(import_path) and not overwrite:
		return
	var f: FileAccess = FileAccess.open(import_path, FileAccess.WRITE)
	f.store_string('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="%s"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/lossy_quality=0.8\ncompress/hdr_compression=1\ncompress/normal_map=0\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nprocess/fix_alpha_border=%s\nprocess/premult_alpha=false\ndetect_3d/compress_to=0\n' % [res_path, "true" if has_alpha else "false"])
	f.close()

# ---- 6. the face-detail atlas ----------------------------------------------------------
func _build_atlas(path: String) -> Array:
	var rects: Array = []
	if _detail_tex.is_empty():
		return rects
	var divisor: int = 1
	while divisor <= 16:
		var placed: Array = []
		var cursor_x: int = 0
		var cursor_y: int = 0
		var row_h: int = 0
		var fits: bool = true
		for img in _detail_tex:
			var tex_img: Image = img
			var w: int = maxi(16, _idiv(tex_img.get_width(), divisor))
			var h: int = maxi(16, _idiv(tex_img.get_height(), divisor))
			if cursor_x + w + 2 > ATLAS_SIZE:
				cursor_x = 0
				cursor_y += row_h + 2
				row_h = 0
			if w > ATLAS_SIZE or cursor_y + h > ATLAS_SIZE:
				fits = false
				break
			placed.append(Rect2i(cursor_x, cursor_y, w, h))
			cursor_x += w + 2
			row_h = maxi(row_h, h)
		if fits:
			rects = placed
			break
		divisor *= 2
	if rects.is_empty():
		errors.append("the face textures do not fit a %d atlas" % ATLAS_SIZE)
		return rects
	var atlas: Image = Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	for i in range(_detail_tex.size()):
		var piece: Image = (_detail_tex[i] as Image).duplicate()
		var r: Rect2i = rects[i]
		piece.resize(r.size.x, r.size.y, Image.INTERPOLATE_BILINEAR)
		atlas.blit_rect(piece, Rect2i(0, 0, r.size.x, r.size.y), r.position)
	var absolute: String = ProjectSettings.globalize_path(path)
	atlas.save_png(absolute)
	# Half-size twin for the LOW tier, and both VRAM compressed with mipmaps like the albedo atlases.
	var low_path: String = path.replace(".face.png", ".face_low.png")
	var low_face: Image = atlas.duplicate()
	low_face.resize(_idiv(ATLAS_SIZE, 2), _idiv(ATLAS_SIZE, 2), Image.INTERPOLATE_LANCZOS)
	low_face.save_png(ProjectSettings.globalize_path(low_path))
	_write_compressed_import(path, true, true)
	_write_compressed_import(low_path, true, true)
	return rects

# ---- 7. per-region meshes ---------------------------------------------------------------
# Returns {units: Array of {region, detail, arrays(full), lods: Array of PackedInt32Array, skin: Skin}}.
func _build_meshes(rects: Array, tile_rects: Array) -> Dictionary:
	var units: Array = []
	for region in range(VrmMap.REGION_COUNT):
		for kind in [[false, true], [false, false], [true, false]]:
			var detail: bool = kind[0]
			var outline: bool = kind[1]
			var tris: Array = []
			for t in _tris:
				if not t.has("prop") and int(t["region"]) == region and bool(t["detail"]) == detail and (detail or bool(t["outline"]) == outline):
					tris.append(t)
			if tris.is_empty():
				continue
			if detail:
				tris.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["rank"]) < int(b["rank"]))
			units.append(_make_unit(region, detail, outline, tris, rects, tile_rects))
	# Roster props (back blades...): one node each, so the game can hide them (Tab 8, LOW).
	for prop in _props:
		var ptris: Array = []
		for t in _tris:
			if str(t.get("prop", "")) == prop:
				ptris.append(t)
		if ptris.is_empty():
			continue
		var unit: Dictionary = _make_unit(VrmMap.REGION_TORSO, false, true, ptris, rects, tile_rects)
		unit["node"] = prop
		units.append(unit)
	return {"units": units}

func _make_unit(region: int, detail: bool, outline: bool, tris: Array, rects: Array, tile_rects: Array) -> Dictionary:
	var reindex: Dictionary = {}
	var order: PackedInt32Array = PackedInt32Array()
	var index: PackedInt32Array = PackedInt32Array()
	for t in tris:
		var tri: Vector3i = t["i"]
		for old in [tri.x, tri.y, tri.z]:
			if not reindex.has(old):
				reindex[old] = order.size()
				order.append(old)
			index.append(reindex[old])
	var skin: Skin = Skin.new()
	var bind_of: Dictionary = {}
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2: PackedVector2Array = PackedVector2Array()
	var bone_ids: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	for old in order:
		vertices.append(_pos[old])
		normals.append(_nor[old])
		var uv: Vector2 = _uv[old]
		if detail and _vertex_tex[old] >= 0:
			var r: Rect2i = rects[_vertex_tex[old]]
			uv = Vector2((float(r.position.x) + clampf(uv.x, 0.002, 0.998) * float(r.size.x)) / float(ATLAS_SIZE), (float(r.position.y) + clampf(uv.y, 0.002, 0.998) * float(r.size.y)) / float(ATLAS_SIZE))
		elif not detail and _vertex_btex[old] >= 0 and _vertex_btex[old] < tile_rects.size():
			# Body vertex: its texture's tile in the albedo atlas (UVs past 1.0 clamp: no wrap in an atlas).
			var tile_rect: Rect2 = tile_rects[_vertex_btex[old]]
			uv = tile_rect.position + Vector2(clampf(uv.x, 0.002, 0.998), clampf(uv.y, 0.002, 0.998)) * tile_rect.size
		uvs.append(uv)
		if not detail and _vertex_group[old] == 3 and _face_box.size.x > 0.0:
			# Face skin: head-local planar coordinates in R (across, toward the fighter's right) and B (down),
			# A = 1 switches the SDF face shadow on (the shader reads R/B as the SDF UV for these vertices).
			var fu: float = clampf(0.5 - 0.5 * (_pos[old].x - _face_box.get_center().x) / (_face_box.size.x * 0.5), 0.0, 1.0)
			var fv: float = clampf(0.5 - 0.5 * (_pos[old].y - _face_box.get_center().y) / (_face_box.size.y * 0.5), 0.0, 1.0)
			colors.append(Color(fu, _vertex_width[old], fv, 1.0))
		else:
			colors.append(Color(_vertex_bias[old], _vertex_width[old] if not detail else 0.0, _vertex_gloss[old] if not detail else 0.0, 0.0))
		if detail:
			uv2.append(Vector2(float(_vertex_feat[old]), _vertex_dy[old]))
		else:
			uv2.append(Vector2(float(_vertex_palette[old]), _vertex_hand[old] + 0.4 * _vertex_push[old]))
		for j in range(4):
			var sb: int = _bones[old * 4 + j]
			var w: float = _weights[old * 4 + j]
			if not bind_of.has(sb):
				bind_of[sb] = bind_of.size()
				var pose: Transform3D = _bind_pose.get(sb, _skel.get_bone_global_rest(sb).affine_inverse())
				skin.add_named_bind(_skel.get_bone_name(sb), pose)
			bone_ids.append(bind_of[sb] if w > 0.0 else 0)
			weights.append(w)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_BONES] = bone_ids
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = index
	# meshoptimizer LODs: halving steps per unit. Detail is never decimated (it is tiny).
	var lods: Array = [index]
	if not detail:
		var im: ImporterMesh = ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "u")
		var bone_xf: Array = []
		for i in range(skin.get_bind_count()):
			bone_xf.append(_skel.get_bone_global_rest(_skel.find_bone(skin.get_bind_name(i))))
		im.generate_lods(25.0, 60.0, bone_xf)
		for l in range(im.get_surface_lod_count(0)):
			lods.append(im.get_surface_lod_indices(0, l))
	var unit: Dictionary = {"region": region, "detail": detail, "outline": outline, "arrays": arrays, "lods": lods, "skin": skin}
	# Prop slab sides, per unit vertex (the game thickens the prop along rest Z when Tab 8 asks for it).
	var thick := PackedFloat32Array()
	var any_thick: bool = false
	for old in order:
		thick.append(_vertex_thick[old] if old < _vertex_thick.size() else 0.0)
		any_thick = any_thick or thick[thick.size() - 1] != 0.0
	if any_thick:
		unit["thick"] = thick
	return unit

# The same vertex subset and order as _compact, for a per-vertex float list.
static func _compact_floats(src: PackedFloat32Array, indices: PackedInt32Array) -> PackedFloat32Array:
	var seen: Dictionary = {}
	var out := PackedFloat32Array()
	for old in indices:
		if not seen.has(old):
			seen[old] = true
			out.append(src[old])
	return out

static func _idiv(a: int, b: int) -> int:
	@warning_ignore("integer_division")
	return a / b

static func _tri_count(indices: PackedInt32Array) -> int:
	return _idiv(indices.size(), 3)

# Step the least-protected unit down one LOD at a time until the total fits.
func _pick_lods(built: Dictionary, budget: int) -> Dictionary:
	var units: Array = built["units"]
	var level: Array[int] = []
	for u in units:
		level.append(0)
	while true:
		var total: int = 0
		for i in range(units.size()):
			total += _tri_count((units[i]["lods"] as Array)[level[i]])
		if total <= budget:
			return {"level": level, "tris": total}
		var pick: int = -1
		var pick_score: float = 0.0
		for i in range(units.size()):
			var lods: Array = units[i]["lods"]
			if level[i] + 1 >= lods.size() or bool(units[i]["detail"]):
				continue
			var weight: float = VrmMap.REGION_LOD_WEIGHT[int(units[i]["region"])]
			var score: float = float(_tri_count(lods[level[i]])) / weight
			if score > pick_score:
				pick_score = score
				pick = i
		if pick < 0:
			errors.append("cannot reach %d tris: the smallest LODs still total %d" % [budget, total])
			return {}
		level[pick] += 1
	return {}

# Only the vertices a LOD still uses, so a decimated mesh does not drag the full buffer.
func _compact(arrays: Array, indices: PackedInt32Array) -> Array:
	var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var map: PackedInt32Array = PackedInt32Array()
	map.resize(count)
	map.fill(-1)
	var used: PackedInt32Array = PackedInt32Array()
	var out_index: PackedInt32Array = PackedInt32Array()
	for old in indices:
		if map[old] < 0:
			map[old] = used.size()
			used.append(old)
		out_index.append(map[old])
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		var src: Variant = arrays[slot]
		if src is PackedVector3Array:
			var a3: PackedVector3Array = PackedVector3Array()
			for old in used:
				a3.append((src as PackedVector3Array)[old])
			out[slot] = a3
		elif src is PackedColorArray:
			var ac: PackedColorArray = PackedColorArray()
			for old in used:
				ac.append((src as PackedColorArray)[old])
			out[slot] = ac
		elif src is PackedVector2Array:
			var a2: PackedVector2Array = PackedVector2Array()
			for old in used:
				a2.append((src as PackedVector2Array)[old])
			out[slot] = a2
	var bone_src: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weight_src: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bone_out: PackedInt32Array = PackedInt32Array()
	var weight_out: PackedFloat32Array = PackedFloat32Array()
	for old in used:
		for j in range(4):
			bone_out.append(bone_src[old * 4 + j])
			weight_out.append(weight_src[old * 4 + j])
	out[Mesh.ARRAY_BONES] = bone_out
	out[Mesh.ARRAY_WEIGHTS] = weight_out
	out[Mesh.ARRAY_INDEX] = out_index
	return out

# ---- 8. the scene -----------------------------------------------------------------------
func _assemble(root: Node3D, vrm_name: String, palette: PackedColorArray, built: Dictionary, high: Dictionary, low: Dictionary, atlas_path: String) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		node.get_parent().remove_child(node)
		node.free()
	var units: Array = built["units"]
	var nodes: Dictionary = {}   # node name -> MeshInstance3D
	var low_meshes: Dictionary = {}
	var tris_high: int = 0
	var tris_low: int = 0
	var surfaces: int = 0
	var draw_calls: int = 0
	for i in range(units.size()):
		var unit: Dictionary = units[i]
		var node_name: String = str(unit.get("node", VrmMap.SLOT_NODES[int(unit["region"])]))
		var mi: MeshInstance3D = nodes.get(node_name, null)
		var high_mesh: ArrayMesh = null
		var low_mesh: ArrayMesh = null
		if mi == null:
			mi = MeshInstance3D.new()
			mi.name = node_name
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Slot nodes of a VRM are visible unless their slot is NONE (the HERO/VEIL names do not apply).
			if node_name.begins_with("Slot_"):
				mi.set_meta("vrm_slot", true)
			_skel.add_child(mi)
			mi.owner = root
			mi.skeleton = NodePath("..")
			mi.skin = unit["skin"]
			high_mesh = ArrayMesh.new()
			low_mesh = ArrayMesh.new()
			mi.mesh = high_mesh
			nodes[node_name] = mi
			low_meshes[node_name] = low_mesh
		else:
			high_mesh = mi.mesh as ArrayMesh
			low_mesh = low_meshes[node_name]
			# One Skin per node: bind the extra unit's bones into it.
			mi.skin = _merge_skin(mi.skin, unit)
		var lods: Array = unit["lods"]
		if unit.has("thick"):
			# One unit per prop node: its slab sides for the high and the low mesh (vrm_fighter.gd thickens on demand).
			mi.set_meta("vrm_thick", {
				"high": _compact_floats(unit["thick"], lods[int((high["level"] as Array)[i])]),
				"low": _compact_floats(unit["thick"], lods[int((low["level"] as Array)[i])]),
			})
		var surface_name: String = VrmMap.SURFACE_FACE if bool(unit["detail"]) else (VrmMap.SURFACE_CEL if bool(unit["outline"]) else VrmMap.SURFACE_FLAT)
		for pair in [[high_mesh, int((high["level"] as Array)[i])], [low_mesh, int((low["level"] as Array)[i])]]:
			var target: ArrayMesh = pair[0]
			var arrays: Array = _compact(unit["arrays"], lods[pair[1]])
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var placeholder: StandardMaterial3D = StandardMaterial3D.new()
			placeholder.resource_name = surface_name
			target.surface_set_material(target.get_surface_count() - 1, placeholder)
			target.surface_set_name(target.get_surface_count() - 1, surface_name)
			if target == high_mesh:
				tris_high += _tri_count(idx)
			else:
				tris_low += _tri_count(idx)
		surfaces += 1
		draw_calls += 2 if (not bool(unit["detail"]) and bool(unit["outline"])) else 1
	var kinds: PackedFloat32Array = PackedFloat32Array()
	kinds.resize(palette.size())
	for p in range(palette.size()):
		kinds[p] = VrmMap.KIND_CEL
	# Hair colours are the second palette group (skin first), see _quantise.
	var skin_n: int = mini(_skin_count, palette.size())
	var hair_n: int = 0
	for v in range(_pos.size()):
		if _vertex_group[v] == 1:
			hair_n += 1
	if hair_n > 0:
		var hair_set: Dictionary = {}
		for v in range(_pos.size()):
			if _vertex_group[v] == 1:
				hair_set[_vertex_palette[v]] = true
		for p in hair_set.keys():
			kinds[p] = VrmMap.KIND_HAIR
	# Skin is painted flat from its palette (kind 8) even in texture mode: the model's skin texture has covered parts painted black.
	for p in range(skin_n):
		kinds[p] = VrmMap.KIND_SKIN
	var skin_hint: int = skin_n
	var ap: AnimationPlayer = root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		root.add_child(ap)
		ap.owner = root
	var spring_joints: int = 0
	var secondary: Node = root.get_node_or_null("secondary")
	if secondary != null:
		for chain in (secondary.get("spring_bones") as Array):
			spring_joints += (chain.joint_nodes as PackedStringArray).size()
	root.set_meta("vrm_fighter", {
		"version": 1,
		"source_hash": source_hash(),
		"name": vrm_name,
		"palette": palette,
		"kinds": kinds,
		"face_atlas": atlas_path,
		"face_atlas_low": atlas_path.replace(".face.png", ".face_low.png"),
		"albedo_mode": albedo_mode,
		"albedo_atlas": "%s%s.albedo.png" % [OUT_DIR, vrm_name],
		"albedo_atlas_low": "%s%s.albedo_low.png" % [OUT_DIR, vrm_name],
		"low_meshes": low_meshes,
		"palette_skin_count": skin_hint,
		"roster": str(roster.get("id", "")),
		"props": roster.get("props", {}),
		"accent": str(roster.get("accent", "")),
		"ink_comic_own_accent": bool(roster.get("ink_comic_own_accent", false)),
		"ink_comic_own_skin": bool(roster.get("ink_comic_own_skin", false)),
		"skin_painted": _face_paint_tile >= 0, # Block H 1c: face skin painted into the atlas (_paint_face_skin)
		# Ink Comic draws the painted skin without the arena key the albedo was compensated for: this tint brings it back to the sheet.
		"ic_skin_tint": str(((roster.get("face", {}) as Dictionary).get("paint", {}) as Dictionary).get("ic_tint", "#FFFFFF")),
		"eyes": _eye_uniforms(), # drawn eyes (roster_shape.gd EYE_DEFAULTS): face-shader uniforms, {} = the base model's eyes
		"a5": (roster.get("face", {}) as Dictionary).get("a5_scale", {}), # per-fighter A5 multipliers (blush, lash width...)
	})
	# The VRM's licence data stays; its thumbnail picture does not ship.
	var vrm_meta: Variant = root.get("vrm_meta")
	if vrm_meta is Resource:
		for prop in (vrm_meta as Resource).get_property_list():
			if (vrm_meta as Resource).get(prop["name"]) is Texture2D:
				(vrm_meta as Resource).set(prop["name"], null)
	_embed_resources(root)
	var out_path: String = "%s%s.fighter.scn" % [OUT_DIR, vrm_name]
	var packed: PackedScene = PackedScene.new()
	var pack_err: int = packed.pack(root)
	if pack_err != OK:
		errors.append("PackedScene.pack failed (%d)" % pack_err)
		return
	var save_err: int = ResourceSaver.save(packed, out_path)
	if save_err != OK:
		errors.append("saving %s failed (%d)" % [out_path, save_err])
		return
	var outline_tris: int = 0
	var flat_tris: int = 0
	for i2 in range(units.size()):
		if bool(units[i2]["detail"]):
			continue
		var n2: int = _tri_count(_compact(units[i2]["arrays"], (units[i2]["lods"] as Array)[int((high["level"] as Array)[i2])])[Mesh.ARRAY_INDEX])
		if bool(units[i2]["outline"]):
			outline_tris += n2
		else:
			flat_tris += n2
	var atlas_scale: Variant = report.get("albedo_scale", 1.0)
	var face_paint: Variant = report.get("face_paint", null)
	var eyes_report: Variant = report.get("eyes", null)
	report = {
		"albedo_scale": atlas_scale,
		"tiles": _tiles.size(),
		"tints": ", ".join(tint_notes),
		"outline_tris": outline_tris,
		"flat_tris": flat_tris,
		"scene": out_path,
		"bones": _skel.get_bone_count(),
		"surfaces": surfaces,
		"draw_calls": draw_calls,
		"tris_source": _tris.size(),
		"tris_high": tris_high,
		"tris_low": tris_low,
		"palette": palette.size(),
		"spring_joints": spring_joints,
		"atlas": atlas_path,
	}
	if face_paint != null:
		report["face_paint"] = face_paint
	if eyes_report != null:
		report["eyes"] = eyes_report

func _merge_skin(existing: Skin, unit: Dictionary) -> Skin:
	var extra: Skin = unit["skin"]
	var have: Dictionary = {}
	for i in range(existing.get_bind_count()):
		have[existing.get_bind_name(i)] = true
	for i in range(extra.get_bind_count()):
		if not have.has(extra.get_bind_name(i)):
			existing.add_named_bind(extra.get_bind_name(i), extra.get_bind_pose(i))
	return existing

# Imported sub-resources carry paths like "res://x.vrm::Resource_1" that cannot be
# referenced from a saved scene; give them to the scene instead.
func _embed_resources(node: Node) -> void:
	var seen: Dictionary = {}
	_embed_value(node, seen)
	for child in node.get_children():
		_embed_resources(child)

func _embed_value(holder: Object, seen: Dictionary) -> void:
	for prop in holder.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_STORAGE):
			continue
		var value: Variant = holder.get(prop["name"])
		_embed_variant(value, seen)
	for key in holder.get_meta_list():
		_embed_variant(holder.get_meta(key), seen)

func _embed_variant(value: Variant, seen: Dictionary) -> void:
	if value is Resource:
		var res: Resource = value
		if seen.has(res):
			return
		seen[res] = true
		if res.resource_path.contains("::") or res.resource_path.ends_with(".vrm"):
			res.resource_path = ""
		if not (res is ArrayMesh or res is Skin or res is Texture2D):
			_embed_value(res, seen)
	elif value is Array:
		for item in (value as Array):
			_embed_variant(item, seen)
	elif value is Dictionary:
		for key in (value as Dictionary).keys():
			_embed_variant((value as Dictionary)[key], seen)

# ---- A3: proxy normals, crevice mask (COLOR.r), outline weight (COLOR.g) --------------------------
# The segment a vertex's dominant bone stands for: from the bone to its first real child (a capsule axis).
func _bone_segment(b: int) -> Array:
	var a: Vector3 = _skel.get_bone_global_rest(b).origin
	for c in _skel.get_bone_children(b):
		var o: Vector3 = _skel.get_bone_global_rest(c).origin
		if a.distance_to(o) > 0.02:
			return [a, o]
	var parent: int = _skel.get_bone_parent(b)
	if parent >= 0:
		var dir: Vector3 = (a - _skel.get_bone_global_rest(parent).origin).normalized()
		return [a, a + dir * 0.1]
	return [a, a + Vector3.UP * 0.1]

static func _closest_on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var len2: float = ab.length_squared()
	if len2 < 0.000001:
		return a
	return a + ab * clampf((p - a).dot(ab) / len2, 0.0, 1.0)

func _bake_strive_masks() -> void:
	var count: int = _pos.size()
	_vertex_bias.resize(count)
	_vertex_bias.fill(0.5)
	_vertex_width.resize(count)
	_vertex_width.fill(1.0)
	_vertex_push.resize(count)
	for v in range(count):
		# Hands and cuffs sit closest to the lens in first person, the head next, the rest a little.
		_vertex_push[v] = 1.0 if _vertex_hand[v] > 0.5 else (0.6 if _vertex_group[v] == 3 or _vertex_group[v] == 1 else 0.3)
	var geom_nor: PackedVector3Array = _nor.duplicate()
	# 1. crevice occlusion on the geometry as modelled (before the proxy normals change anything).
	var faces: PackedVector3Array = PackedVector3Array()
	for t in _tris:
		if bool(t["detail"]):
			continue
		var tri: Vector3i = t["i"]
		faces.append(_pos[tri.x])
		faces.append(_pos[tri.y])
		faces.append(_pos[tri.z])
	var occ: PackedFloat32Array = PackedFloat32Array()
	occ.resize(count)
	if faces.size() >= 3:
		var bvh: TriangleMesh = TriangleMesh.new()
		bvh.create_from_faces(faces)
		var golden: float = PI * (3.0 - sqrt(5.0))
		var dirs: Array[Vector3] = []
		for k in range(AO_RAYS):
			var y: float = (float(k) + 0.5) / float(AO_RAYS)
			var r: float = sqrt(1.0 - y * y)
			dirs.append(Vector3(cos(golden * float(k)) * r, y, sin(golden * float(k)) * r))
		for v in range(count):
			if _vertex_group[v] == 4:
				continue
			var n: Vector3 = geom_nor[v]
			var helper: Vector3 = Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
			var tx: Vector3 = n.cross(helper).normalized()
			var bz: Vector3 = n.cross(tx)
			var hits: int = 0
			for d in dirs:
				var world: Vector3 = tx * d.x + n * d.y + bz * d.z
				var from: Vector3 = _pos[v] + n * 0.004
				var hit: Dictionary = bvh.intersect_ray(from, world.normalized())
				if not hit.is_empty() and from.distance_to(hit["position"]) < AO_LENGTH and from.distance_to(hit["position"]) > 0.002:
					hits += 1
			occ[v] = float(hits) / float(AO_RAYS)
	# Smooth the occlusion over 2 cm cells so it paints shapes, not speckle (and welds UV seams).
	var cell_sum: Dictionary = {}
	var cell_n: Dictionary = {}
	for v in range(count):
		if _vertex_group[v] == 4:
			continue
		var cell: Vector3i = Vector3i(floori(_pos[v].x / AO_CELL), floori(_pos[v].y / AO_CELL), floori(_pos[v].z / AO_CELL))
		cell_sum[cell] = float(cell_sum.get(cell, 0.0)) + occ[v]
		cell_n[cell] = int(cell_n.get(cell, 0)) + 1
	for v in range(count):
		if _vertex_group[v] == 4:
			continue
		var cell: Vector3i = Vector3i(floori(_pos[v].x / AO_CELL), floori(_pos[v].y / AO_CELL), floori(_pos[v].z / AO_CELL))
		occ[v] = lerpf(occ[v], float(cell_sum[cell]) / float(cell_n[cell]), 0.75) * (0.25 if _vertex_group[v] == 2 else 1.0)
	var crevice: int = 0
	# 2. proxy normals: capsule per dominant bone for skin and cloth, one smooth volume for hair.
	var head: int = _skel.find_bone("Head")
	var head_c: Vector3 = _skel.get_bone_global_rest(head).origin + Vector3.UP * 0.06 if head >= 0 else Vector3.ZERO
	var segs: Dictionary = {}
	var proxied: int = 0
	for v in range(count):
		var g: int = _vertex_group[v]
		if g == 3 or g == 4:
			continue
		var proxy: Vector3 = Vector3.ZERO
		var w: float = 0.0
		if g == 1:
			var o: Vector3 = _pos[v] - head_c
			o.y *= 0.5
			if o.length() > 0.0001:
				proxy = o.normalized()
				w = proxy_blend * PROXY_HAIR_BLEND / PROXY_BLEND
		else:
			var best: int = 0
			var best_w: float = -1.0
			for j in range(4):
				if _weights[v * 4 + j] > best_w:
					best_w = _weights[v * 4 + j]
					best = _bones[v * 4 + j]
			if not segs.has(best):
				segs[best] = _bone_segment(best)
			var seg: Array = segs[best]
			var d: Vector3 = _pos[v] - _closest_on_segment(_pos[v], seg[0], seg[1])
			if d.length() > 0.0001:
				proxy = d.normalized()
				w = proxy_blend if g == 0 else proxy_blend * PROXY_CLOTH_BLEND / PROXY_BLEND
		if w > 0.0:
			var blended: Vector3 = geom_nor[v].lerp(proxy, clampf(w, 0.0, 1.0))
			if blended.length() > 0.0001:
				_nor[v] = blended.normalized()
				proxied += 1
	# 3. COLOR.r / COLOR.g from the occlusion. Face skin keeps R for its SDF coordinates (the shader ignores bias there).
	var detail_pts: Array[Vector3] = []
	for v in range(count):
		if _vertex_group[v] == 4 and (VrmMap.is_eye_feature(_vertex_feat[v]) or _vertex_feat[v] == 3):
			detail_pts.append(_pos[v])
	var near_eye: int = 0
	for v in range(count):
		if _vertex_group[v] == 4 or not masks_on:
			continue
		if _vertex_group[v] != 3:
			_vertex_bias[v] = clampf(0.5 - AO_STRENGTH * occ[v], 0.05, 0.5)
			if occ[v] > 0.25:
				crevice += 1
		var width: float = 1.0 - 0.55 * occ[v]
		if _vertex_group[v] == 3 and not detail_pts.is_empty():
			var dmin: float = 1.0
			for q in detail_pts:
				dmin = minf(dmin, _pos[v].distance_to(q))
			var k: float = smoothstep(EYE_CLEAR, EYE_CLEAR * 2.2, dmin)
			if k < 0.99:
				near_eye += 1
			width *= k
		_vertex_width[v] = clampf(width, 0.0, 1.0)
	proxy_stats = {"vertices": count, "proxied": proxied, "crevice": crevice, "eye_mouth_clear": near_eye}
	report["strive"] = proxy_stats

# Stamp of the converter sources. vrm_test compares it with the committed scene, so a converter edit without a reconvert
# fails verify.sh and the APK can never ship a stale fighter scene (no manual step on the phone).
static func source_hash() -> int:
	return (FileAccess.get_file_as_string("res://vrm_converter.gd") + FileAccess.get_file_as_string("res://vrm_map.gd") + FileAccess.get_file_as_string("res://roster_shape.gd")).hash()
