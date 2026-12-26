extends Node3D

# TARGET tier: life in the Gothic Eclipse. Clouds drift behind the towers, crows circle and scatter, lanterns swing on their chains, banners wave on the
# piers, hooded figures wander in the lit arches, and a heavy blow stirs all of it and throws up dust. Everything is moved by target_life.gdshader; this
# only places it and tells it about blows. Six draw calls.
const SHADER: Shader = preload("res://target_life.gdshader")
const REGIONS: Array[int] = [2] # the others when the user has seen this one
const CLOUD: int = 0
const BIRD: int = 1
const CHAIN: int = 2
const BANNER: int = 3
const FIGURE: int = 4
const DUST: int = 5

var stir: float = 0.0
var parts: Dictionary = {}
var _seed: String = ""
var _blow := Vector4(0.0, 0.0, 0.0, 9.0)
var _rng := RandomNumberGenerator.new()

# amount 0 = off. skyline = the drawn horizon whose arches and piers it hangs on.
func follow(delta: float, region: int, skyline: Node, look: Dictionary, amount: float, wind: float) -> void:
	var shown: bool = amount > 0.0 and region in REGIONS and skyline != null and not (skyline.arches as Array).is_empty()
	visible = shown
	if not shown:
		return
	var now: String = "%d %s %.2f" % [region, str(skyline.ring), amount] + str(look.get("sk_open", ""))
	if now != _seed:
		_seed = now
		_build(skyline, look, amount)
	stir = maxf(0.0, stir - delta * (0.9 if stir > 0.3 else 0.35))
	_blow.w = minf(9.0, _blow.w + delta)
	for kind in parts:
		var mat: ShaderMaterial = (parts[kind] as MultiMeshInstance3D).material_override
		mat.set_shader_parameter("stir", stir)
		mat.set_shader_parameter("wind", wind)
		if kind == DUST:
			mat.set_shader_parameter("blow", _blow)
			(parts[kind] as MultiMeshInstance3D).visible = _blow.w < 1.3

func shock(at: Vector3, power: float) -> void:
	stir = maxf(stir, clampf(power, 0.0, 1.0))
	if at.y < 2.2: # near the floor it throws dust
		_blow = Vector4(at.x, 0.0, at.z, 0.0)

func triangles() -> int:
	var sum: int = 0
	for kind in parts:
		var mm: MultiMesh = (parts[kind] as MultiMeshInstance3D).multimesh
		sum += mm.instance_count * floori(mm.mesh.get_faces().size() / 3.0)
	return sum

func _build(skyline: Node, look: Dictionary, amount: float) -> void:
	for c in get_children():
		c.queue_free()
	parts.clear()
	_rng.seed = 90210
	var ink := Color.from_string(str(look.get("sk_ink", "#0b090c")), Color.BLACK)
	var far := Color.from_string(str(look.get("sk_far", "#74202a")), Color.DARK_RED)
	var mid := Color.from_string(str(look.get("sk_mid", "#48161f")), Color.DARK_RED)
	var fire := Color.from_string(str(look.get("sk_open", look.get("sk_glow", "#c23a2e"))), Color.ORANGE_RED)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(1.0, 1.0)
	_lay(CLOUD, sheet, _many(int(9.0 * amount), func(_i: int) -> Transform3D: return Transform3D.IDENTITY), far.lerp(mid, 0.55), mid.darkened(0.15), fire)
	_lay(BIRD, _bird(), _many(int(42.0 * amount), func(_i: int) -> Transform3D: return Transform3D.IDENTITY), ink, ink, fire)
	var lamps: Array[Transform3D] = []
	var flags: Array[Transform3D] = []
	var folk: Array[Transform3D] = []
	var ring: float = float(skyline.ring) - 0.95
	for i in range((skyline.arches as Array).size()):
		var bay: Vector4 = skyline.arches[i] # middle along the ring, tip of its arch, width, 1 = a ruin
		if i % 3 != 1 and bay.w < 0.5:
			lamps.append(_on_ring(bay.x + (0.9 if i % 2 == 0 else -0.7), bay.y * 0.86, ring, skyline.bay_r))
		if i % 2 == 0:
			flags.append(_on_ring(bay.x + bay.z * 0.5 - 0.35, minf(bay.y * 0.92, 15.5), ring + 0.1, skyline.bay_r))
		if i % 5 == 2 or i % 7 == 4:
			folk.append(_on_ring(bay.x, 1.35, ring + 0.25, skyline.bay_r))
	_lay(CHAIN, _flat(0.62, 1.0, 1, 10), _some(lamps, amount), mid, ink, fire)
	_lay(BANNER, _flat(3.2, 9.5, 3, 12), _some(flags, amount), Color(0.80, 0.11, 0.09), ink, fire)
	_lay(FIGURE, _flat(1.25, 2.5, 1, 1, true), _some(folk, amount), ink, ink.darkened(0.4), fire)
	_lay(DUST, sheet, _many(26, func(_i: int) -> Transform3D: return Transform3D.IDENTITY), mid.lerp(far, 0.4), mid.darkened(0.3), fire)

func _many(n: int, make: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in range(n):
		out.append(make.call(i))
	return out

func _some(all: Array[Transform3D], amount: float) -> Array[Transform3D]:
	return all.slice(0, ceili(float(all.size()) * clampf(amount, 0.0, 1.0)))

# u metres along the arcade (skyline.gd), facing the middle.
func _on_ring(u: float, y: float, r: float, bay_r: float) -> Transform3D:
	var turn: float = u / bay_r
	return Transform3D(Basis(Vector3.UP, -turn), Vector3(sin(turn) * r, y, -cos(turn) * r))

# A sheet with its top edge at 0 (or its foot, standing), cut into strips that can bend.
func _flat(wide: float, tall: float, across: int, down: int, stands: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in range(down):
		for c in range(across):
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var u: float = float(c + int(q[0])) / float(across)
				var v: float = float(r + int(q[1])) / float(down)
				# UV.y: hanging things count from the bottom (1 = the hook), standing ones from the head
				st.set_uv(Vector2(u, v if stands else 1.0 - v))
				st.add_vertex(Vector3((u - 0.5) * wide, (1.0 - v) * tall if stands else -v * tall, 0.0))
	return st.commit()

# Two wings and a body: x across, z ahead.
func _bird() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(0.0, 0.0, 0.30), Vector3(-0.95, 0.0, -0.10), Vector3(0.0, 0.0, -0.16), Vector3(0.0, 0.0, 0.30), Vector3(0.95, 0.0, -0.10), Vector3(0.0, 0.0, -0.16),
			Vector3(0.0, 0.0, 0.52), Vector3(-0.09, 0.0, 0.0), Vector3(0.09, 0.0, 0.0), Vector3(-0.09, 0.0, 0.0), Vector3(0.0, 0.0, -0.46), Vector3(0.09, 0.0, 0.0)]:
		st.add_vertex(v)
	return st.commit()

func _lay(kind: int, mesh: Mesh, places: Array[Transform3D], tone: Color, deep: Color, fire: Color) -> void:
	if places.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = places.size()
	for i in range(places.size()):
		mm.set_instance_transform(i, places[i])
		mm.set_instance_custom_data(i, Color((float(i) + 0.5) / float(places.size()) if kind in [CLOUD, DUST] else _rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.name = ["Clouds", "Birds", "Lanterns", "Banners", "Figures", "Dust"][kind]
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-260.0, -5.0, -260.0), Vector3(520.0, 180.0, 520.0)) # the shader moves them; none of it is ever culled piece by piece
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("kind", kind)
	mat.set_shader_parameter("tone", tone)
	mat.set_shader_parameter("deep", deep)
	mat.set_shader_parameter("glow", fire)
	mi.material_override = mat
	add_child(mi)
	parts[kind] = mi
