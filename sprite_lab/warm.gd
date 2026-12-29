extends RefCounted

# Everything the drawn look will put on the stage later, as throwaway meshes for shader_warmup.gd, which draws them once behind the loading curtain. Without
# it the first change of view and the first blow built their pipelines in the middle of the fight (up to 341 ms on the iQOO 12).
# A pipeline belongs to a shader and to the way a mesh is stored, not to the mesh: one triangle stored the same way is enough, so nothing waits for the sewing.
const Gear := preload("res://sprite_lab/gear.gd")
static var _mats: Dictionary = {}    # what it is made of -> material; kept, so that the next arena does not draw them all again
static var _bits: Dictionary = {}    # mesh -> [one triangle of each of its surfaces, the mesh]

# gear = what he wears at this moment, or null. Both views for the player's own fighter, for the others only from outside.
static func samples(model: Node3D, player: Node3D, gear: RefCounted) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for eyes in ([false, true] if model == player.custom_model_root else [false]):
		for n in model.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not Gear.dresses(mi):
				continue
			var one := MeshInstance3D.new()
			one.mesh = _bit(mi.mesh as ArrayMesh)
			for s in range(mi.mesh.get_surface_count()):
				one.set_surface_override_material(s, _cloth(mi, s, player, gear, eyes))
			out.append(one)
	return out

static func close() -> void:
	_mats.clear()
	_bits.clear()

static func _bit(src: ArrayMesh) -> ArrayMesh:
	if not _bits.has(src.get_instance_id()):
		_bits[src.get_instance_id()] = [Gear.first_triangles(src), src]
	return _bits[src.get_instance_id()][0]

# The same choice as Gear.dress() makes.
static func _cloth(mi: MeshInstance3D, s: int, player: Node3D, gear: RefCounted, eyes: bool) -> Material:
	var is_head: bool = Gear._part(mi.name) == "head"
	var face: bool = (mi.mesh as ArrayMesh).surface_get_name(s) == "VrmFace"
	var worn := mi.get_surface_override_material(s) as ShaderMaterial
	if worn == null and face:
		return null
	var shader: Shader = load("res://sprite_lab/sheet.gdshader")
	var ink: Material = Gear.pens()
	if face:
		var plain: Array = gear.face_before(worn) if gear != null else [worn.shader, worn.next_pass]
		shader = plain[0]
		ink = plain[1] if eyes else ink
	elif eyes:
		if worn != null and worn.has_meta("instead_of"):
			worn = worn.get_meta("instead_of") as ShaderMaterial
		if worn != null and worn.has_meta("cut_of"):
			worn = worn.get_meta("cut_of")
		if worn != null and player.anime_mat != null and worn.shader == player.anime_mat.shader:
			worn = player._cut_material(worn)
		ink = worn.next_pass if worn != null else null
	var passes: Array[Shader] = [Gear.taught(shader, is_head or face)]
	while ink is ShaderMaterial:
		passes.append(Gear.taught((ink as ShaderMaterial).shader, is_head or face))
		ink = ink.next_pass
	var key: Array = [_bit(mi.mesh as ArrayMesh).surface_get_format(s)]
	for p in passes:
		key.append(p.get_instance_id())
	if not _mats.has(key):
		var last: ShaderMaterial = null
		for p in passes:
			var mat := ShaderMaterial.new()
			mat.shader = p
			if last == null:
				_mats[key] = mat
			else:
				last.next_pass = mat
			last = mat
	return _mats[key]
