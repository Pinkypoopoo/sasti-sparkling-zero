extends Node3D

# What the hand signs look like in the world (hand_signs.gd): the sign between his hands, the wave, the pool, the black fang, the flames on his weapon, the ring that
# warns, and the Tollkeeper. Everything is made once when the fight begins and only shown and hidden.
const INK: Shader = preload("res://sign_ink.gdshader")
const Tollkeeper := preload("res://tollkeeper.gd")
const ORDER: Array[String] = ["RISE", "ROOT", "OPEN", "CLOSE", "TURN"]
const FLAMES: int = 2

var keeper: Node3D = null
var edge: float = 0.0           # seconds his weapon still burns (hand_signs.gd sets it)
var glyphs: int = 0             # drawn so far, for the gate
var _c: Node = null
var _flat: Dictionary = {}      # name -> [node, material, life, age (-1 = asleep)]
var _fang: MeshInstance3D = null
var _fang_mat: ShaderMaterial = null
var _fang_t: float = -1.0
var _fang_at := Vector3.ZERO
var _flames: Array = []         # [node, material]
var _clock: float = 0.0

func setup(c: Node, signs: RefCounted) -> void:
	name = "SignFx"
	top_level = true
	process_priority = 210
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("made_late")
	_c = c
	for row: Array in [["wave", 0, 0.45, 2], ["glyph", 1, 0.62, 45], ["pool", 2, 1.0, 1], ["ring", 4, 1.0, 3], ["spill", 2, 1.6, 1], ["splash", 0, 0.4, 2]]:
		var mat := _ink(row[1], row[3])
		_flat[row[0]] = [_quad(mat), mat, float(row[2]), -1.0]
	for _i in range(FLAMES):
		var mat := _ink(3, 30)
		mat.set_shader_parameter("age", 1.0)
		_flames.append([_quad(mat), mat])
	_fang = MeshInstance3D.new()
	_fang.mesh = _fang_mesh()
	_fang_mat = ShaderMaterial.new()
	_fang_mat.shader = Tollkeeper.SHADER
	_fang_mat.set_shader_parameter("part", 3)
	_fang.material_override = _fang_mat
	_fang.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fang.visible = false
	add_child(_fang)
	keeper = Tollkeeper.new()
	keeper.signs = signs
	keeper.fx = self
	keeper.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	add_child(keeper)

func _ink(kind: int, priority: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = INK
	mat.render_priority = priority
	mat.set_shader_parameter("kind", kind)
	return mat

func _quad(mat: ShaderMaterial) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = QuadMesh.new()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 16384.0
	n.material_override = mat
	n.visible = false
	add_child(n)
	return n

# For shader_warmup.gd: one flat drawing and one solid shape, the rest is the same two pipelines.
func warm_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for from: MeshInstance3D in [(_flat["wave"] as Array)[0], _fang, keeper.parts()[0]]:
		var n := MeshInstance3D.new()
		n.mesh = from.mesh
		n.material_override = from.material_override
		out.append(n)
	return out

func floor_at(at: Vector3) -> Vector3:
	var y: float = 0.0
	if _c.player.get("fight_director") != null:
		y = _c.player.fight_director.impacts._floor_under(at + Vector3.UP * 1.5)
	return Vector3(at.x, y, at.z)

func crack(at: Vector3) -> void:
	if _c.player.get("fight_director") != null:
		_c.player.fight_director.impacts.ground_crack(at + Vector3.UP * 0.4)

func _show(what: String, at: Vector3, size: float) -> void:
	var f: Array = _flat[what]
	f[3] = 0.0
	var mat: ShaderMaterial = f[1]
	mat.set_shader_parameter("a_w", at)
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("age", 0.0)
	(f[0] as MeshInstance3D).visible = true

func glyph(made: String) -> void:
	glyphs += 1
	(((_flat["glyph"] as Array)[1]) as ShaderMaterial).set_shader_parameter("pick", ORDER.find(made))
	_show("glyph", _between(), 0.29)

func burst(at: Vector3) -> void:
	_show("wave", floor_at(at) + Vector3.UP * 0.06, _c.tune("sign_burst_m", 5.0) * 1.05)

func splash(at: Vector3) -> void:
	_show("splash", at + Vector3.UP * 0.07, 2.2)

func fang(at: Vector3) -> void:
	_fang_t = 0.0
	_fang_at = at
	_fang.rotation.y = fmod(at.x * 7.3 + at.z * 3.1, TAU)
	_fang_mat.set_shader_parameter("floor_y", at.y)
	_fang.visible = true
	_show("splash", at + Vector3.UP * 0.07, 2.4)
	_show("spill", at + Vector3.UP * 0.04, 1.7)

# age: 0 = the hand goes up, 1 = it is there.
func warn(at: Vector3, age: float) -> void:
	var f: Array = _flat["ring"]
	(f[0] as MeshInstance3D).visible = true
	var mat: ShaderMaterial = f[1]
	mat.set_shader_parameter("a_w", at + Vector3.UP * 0.08)
	mat.set_shader_parameter("size", 2.1)
	mat.set_shader_parameter("age", clampf(age, 0.0, 1.0))

func warn_off() -> void:
	((_flat["ring"] as Array)[0] as MeshInstance3D).visible = false

func clear() -> void:
	for f: Array in _flat.values():
		(f[0] as MeshInstance3D).visible = false
		f[3] = -1.0
	for f: Array in _flames:
		(f[0] as MeshInstance3D).visible = false
	_fang.visible = false
	_fang_t = -1.0
	keeper.vanish()

# Between his hands; in first person never nearer to the lens than an arm.
func _between() -> Vector3:
	var p: Node = _c.player
	var at: Vector3 = _c.magic.palm_world() if _c.magic != null else p.global_position + Vector3.UP * 0.3
	if _c.magic != null and _c.magic._ensure_palms():
		at = (_c.magic._palm_l as Node3D).global_position.lerp((_c.magic._palm_r as Node3D).global_position, 0.5) + _c.magic._between()
	if p.fpp_view_active and p.camera != null:
		at = p.camera.global_position - p.camera.global_basis.z * 0.85 - p.camera.global_basis.y * 0.10
	return at + Vector3.UP * (0.0 if p.fpp_view_active else 0.12)

func _process(delta: float) -> void:
	if _c == null or _c.player == null:
		return
	var still: bool = _c.player.hitstop_timer > 0.0
	if not still:
		_clock += delta
	var beat: float = floorf(_clock * 12.0)
	for what: String in _flat:
		var f: Array = _flat[what]
		if not (f[0] as MeshInstance3D).visible:
			continue
		var mat: ShaderMaterial = f[1]
		mat.set_shader_parameter("beat", beat)
		if what == "ring" or what == "pool":
			continue
		if not still:
			f[3] = float(f[3]) + delta / float(f[2])
		var age: float = f[3]
		if age >= 1.0:
			(f[0] as MeshInstance3D).visible = false
			f[3] = -1.0
		mat.set_shader_parameter("age", minf(1.0, age * 5.0) * (1.0 - smoothstep(0.7, 1.0, age)) if what == "spill" else age)
		if what == "glyph":
			mat.set_shader_parameter("a_w", _between())
	_tick_pool(beat)
	_tick_fang(0.0 if still else delta, beat)
	_tick_flames(beat)

# The black it stands in: as wide as it has come out.
func _tick_pool(_beat: float) -> void:
	var f: Array = _flat["pool"]
	var node: MeshInstance3D = f[0]
	node.visible = keeper.here()
	if node.visible:
		var mat: ShaderMaterial = f[1]
		var at: Vector3 = keeper.global_position
		mat.set_shader_parameter("a_w", Vector3(at.x, keeper._floor + 0.05, at.z))
		mat.set_shader_parameter("size", 1.9)
		var out: float = smoothstep(0.0, 0.25, keeper.t / maxf(0.1, keeper._rise_s)) if keeper.stage == keeper.RISING else 1.0
		mat.set_shader_parameter("age", out if keeper.stage != keeper.SINKS else 1.0 - smoothstep(0.75, 1.0, keeper._deep))

func _tick_fang(delta: float, beat: float) -> void:
	if _fang_t < 0.0:
		return
	_fang_t += delta
	var up: float = minf(1.0, _fang_t / 0.07) if _fang_t < 0.45 else 1.0 - smoothstep(0.45, 0.75, _fang_t)
	_fang.global_position = _fang_at + Vector3.DOWN * 3.1 * (1.0 - up)
	_fang_mat.set_shader_parameter("beat", beat)
	if _fang_t >= 0.75:
		_fang_t = -1.0
		_fang.visible = false

func _tick_flames(beat: float) -> void:
	var lines: Array = _edges() if edge > 0.0 else []
	for i in range(FLAMES):
		var node: MeshInstance3D = (_flames[i] as Array)[0]
		node.visible = i < lines.size()
		if node.visible:
			var mat: ShaderMaterial = (_flames[i] as Array)[1]
			mat.set_shader_parameter("a_w", (lines[i] as Array)[0])
			mat.set_shader_parameter("b_w", (lines[i] as Array)[1])
			mat.set_shader_parameter("size", (lines[i] as Array)[2])
			mat.set_shader_parameter("beat", beat + float(i) * 7.0)
			mat.set_shader_parameter("age", clampf(edge, 0.0, 1.0)) # the last second it dies down

# What burns: his blades in his hands, else his forearms and fists.
func _edges() -> Array:
	var p: Node = _c.player
	var out: Array = []
	if p.weapon_armed() and is_instance_valid(p.weapon):
		for b: Dictionary in p.weapon.blades:
			var spine: Array = b["spine"]
			var frame: Transform3D = (b["mi"] as Node3D).global_transform
			out.append([frame * (spine[1] as Vector3), frame * (spine[-1] as Vector3), 0.27])
	if out.is_empty() and p.active_skeleton != null and is_instance_valid(p.active_skeleton) and _c.magic != null and _c.magic._ensure_palms():
		for palm: Node3D in [_c.magic._palm_l, _c.magic._palm_r]:
			var side: String = palm.name.right(1)
			var elbow: int = p.active_skeleton.find_bone("Elbow_" + side)
			var from: Vector3 = p.active_skeleton.global_transform * p.active_skeleton.get_bone_global_pose(elbow).origin if elbow >= 0 else palm.global_position + Vector3.UP * 0.2
			out.append([from, palm.global_position + (palm.global_position - from) * 0.45, 0.24])
	return out.slice(0, FLAMES)

# Five crooked teeth out of one root.
static func _fang_mesh() -> ArrayMesh:
	var into: Array = [PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
	for row: Array in [[Vector3(0, 0, 0), 3.0, Vector3(0.25, 0, 0.1), 0.36], [Vector3(0.35, 0, 0.2), 1.9, Vector3(0.55, 0, 0.25), 0.22], [Vector3(-0.4, 0, 0.1), 2.2, Vector3(-0.45, 0, -0.2), 0.24], [Vector3(0.1, 0, -0.4), 1.5, Vector3(0.1, 0, -0.65), 0.2], [Vector3(-0.15, 0, 0.42), 1.3, Vector3(-0.3, 0, 0.6), 0.18]]:
		var root: Vector3 = row[0]
		var tall: float = row[1]
		var bend: Vector3 = row[2]
		var thick: float = row[3]
		Tollkeeper._tube([root + Vector3.DOWN * 0.3, root + Vector3.UP * tall * 0.3 - bend * 0.12, root + Vector3.UP * tall * 0.62 + bend * 0.2, root + Vector3.UP * tall * 0.86 + bend * 0.6, root + Vector3.UP * tall + bend], [thick, thick * 0.85, thick * 0.55, thick * 0.24, 0.004], 6, into)
	return Tollkeeper._mesh(into[0], into[1], Tollkeeper._black((into[0] as PackedVector3Array).size()), into[2])
