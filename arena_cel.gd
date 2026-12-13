extends RefCounted

# F1.5: ONE shared cel ShaderMaterial per region, and the static batcher that lets
# a whole arena draw in a handful of calls. Same key light, shadow tint, hatching
# and fake VFX lights as the fighters; an inverted-hull ink outline as next_pass;
# reads fx_ink_invert. Unshaded, so arenas neither cast nor receive sun shadows.

const FxRigScript := preload("res://fx_rig.gd")

const CEL_CODE: String = """
shader_type spatial;
render_mode unshaded;

global uniform vec3 anime_key_dir;
global uniform vec4 anime_key_color;
global uniform vec4 anime_shadow_tint;
global uniform float fx_ink_invert;
//FX_LIGHT_GLSL

// Per-mesh colour for pieces that are not batched; batched pieces bake it into COLOR.
instance uniform vec4 arena_tint : instance_index(0) = vec4(1.0);

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_base;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_base = COLOR.rgb * arena_tint.rgb;
}

void fragment() {
	vec3 n = normalize(v_wnrm);
	vec3 base = v_base;
	vec3 hue = anime_shadow_tint.rgb / max(max(anime_shadow_tint.r, anime_shadow_tint.g), max(anime_shadow_tint.b, 0.001));
	vec3 shade = max(base * mix(vec3(1.0), hue, 0.8) * 0.34, hue * 0.012);
	vec3 lit = base * anime_key_color.rgb;
	float ndl = dot(n, normalize(anime_key_dir));
	// Two hard bands, with screen-space ink hatching on the half-lit one.
	float hatch = step(0.0, sin((FRAGCOORD.x + FRAGCOORD.y) * 0.8));
	vec3 color = mix(shade, mix(shade, lit, hatch * 0.55), step(0.08, ndl));
	color = mix(color, lit, step(0.34, ndl));
	// Arenas take only a faint tint: at full strength the two light bands paint
	// a disc over half the screen.
	color += fx_lights_total(v_wpos, n) * 0.18 * (base + 0.1);
	float ink = step(dot(color, vec3(0.299, 0.587, 0.114)), 0.12);
	ALBEDO = mix(color, vec3(ink), fx_ink_invert);
}
"""

const OUTLINE_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_front;

global uniform float fx_ink_invert;
uniform float width_px = 3.0; // at 1080p

void vertex() {
	// Batched pieces carry the direction from their own centre, so hard-edged
	// boxes get a closed hull; single meshes fall back to the object centre.
	vec3 dir = UV2.y > 0.5 ? vec3(UV, UV2.x) : normalize(VERTEX);
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 view_dir = normalize(mat3(MODELVIEW_MATRIX) * dir);
	float per_px = max(-view_pos.z, 0.1) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * 1080.0);
	view_pos.xyz += view_dir * per_px * width_px;
	POSITION = PROJECTION_MATRIX * view_pos;
}

void fragment() {
	ALBEDO = mix(vec3(0.012, 0.01, 0.018), vec3(1.0), fx_ink_invert);
}
"""

static var _cel: Shader = null
static var _outline: Shader = null
static var _materials: Dictionary = {}

# The one shared material of a region.
static func material(region: int) -> ShaderMaterial:
	if not _materials.has(region):
		if _cel == null:
			_cel = Shader.new()
			_cel.code = CEL_CODE.replace("//FX_LIGHT_GLSL", FxRigScript.LIGHT_GLSL)
			_outline = Shader.new()
			_outline.code = OUTLINE_CODE
		var mat := ShaderMaterial.new()
		mat.shader = _cel
		mat.resource_name = "ArenaCel_%d" % region
		var ink := ShaderMaterial.new()
		ink.shader = _outline
		mat.next_pass = ink
		_materials[region] = mat
	return _materials[region]

# Colour a source mesh had before it moved onto the shared material, linear.
static func tint_of(mi: MeshInstance3D) -> Color:
	if mi.has_meta("arena_tint"):
		return mi.get_meta("arena_tint")
	var mat: Material = mi.material_override
	if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mat = mi.get_active_material(0)
	if mat is BaseMaterial3D:
		var base := mat as BaseMaterial3D
		var c: Color = base.emission if base.emission_enabled else base.albedo_color
		return c.srgb_to_linear()
	return Color(0.62, 0.6, 0.57).srgb_to_linear()

# Merges `sources` into one world-space mesh. The sources keep existing (physics,
# destruction and tests read them); the caller hides them.
static func merge(sources: Array[MeshInstance3D]) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	for mi in sources:
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.global_transform
		var nrm_basis: Basis = xf.basis.inverse().transposed()
		var tint: Color = tint_of(mi)
		var centre: Vector3 = xf * mi.mesh.get_aabb().get_center()
		for s in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var i: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var first: int = verts.size()
			for k in range(v.size()):
				var p: Vector3 = xf * v[k]
				var out: Vector3 = (p - centre).normalized()
				verts.append(p)
				norms.append((nrm_basis * n[k]).normalized() if k < n.size() else out)
				# Painted contact shading: stone darkens toward the ground.
				var ao: float = 1.0 if mi.has_meta("arena_no_ao") else lerpf(0.68, 1.0, clampf(p.y / 4.0, 0.0, 1.0))
				cols.append(Color(tint.r * ao, tint.g * ao, tint.b * ao, 1.0))
				uvs.append(Vector2(out.x, out.y))
				uv2s.append(Vector2(out.z, 1.0))
			if i.is_empty():
				for k in range(v.size()):
					idx.append(first + k)
			else:
				for k in i:
					idx.append(first + k)
	if verts.is_empty():
		return null
	var data: Array = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_NORMAL] = norms
	data[Mesh.ARRAY_COLOR] = cols
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_TEX_UV2] = uv2s
	data[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh

static func make_batch_node(node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.top_level = true
	return mi
