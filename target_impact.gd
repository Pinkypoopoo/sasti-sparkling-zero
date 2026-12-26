extends Node3D

# TARGET tier: a heavy hit as a drawing. One or two pictures in black, white and the arena's colour (target_scene.gdshader draws them, "impact"), then
# ink lines that rush out of the point of the blow while the freeze holds, dust that rolls over the floor and a stain of it that stays until the round
# ends. Light blows get none of this. Only the picture: damage, reach and timing belong to the fight.
const PAUSE_S: float = 0.45          # never more than two of these a second, however fast somebody strikes
const STAINS: int = 12
const COLOUR: Array[Color] = [Color("#f0591c"), Color("#ffb612"), Color("#e8150c")] # by arena: ember, brass, blood
const DUST_SHADER: String = """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
#include "res://grade.gdshaderinc"
uniform vec3 pale : source_color = vec3(0.55, 0.45, 0.42);
uniform float seed = 0.0;
uniform float grown = 1.0;
uniform float amount = 0.6;
float h1(float n) { return fract(sin(n * 91.345 + seed) * 47453.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	// Dust thrown outward: tongues of uneven length, torn at the end, crumbs beyond them, a swept middle.
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p) / max(grown, 0.05);
	float a = atan(p.y, p.x) / 6.28318 + 0.5;
	float cell = a * 23.0;
	float id = floor(cell);
	float tongue = 0.46 + 0.48 * h1(mod(id, 23.0)) * (1.0 - 1.6 * pow(abs(fract(cell) - 0.5), 1.5));
	float torn = n2(p * 9.0) * 0.6 + n2(p * 23.0) * 0.4;
	float body = step(r, tongue) * step(0.20 + 0.22 * torn, r) * step(torn, 1.12 - r);
	float crumbs = step(0.86, n2(p * 30.0)) * step(r, 0.98) * step(0.3, r);
	float on = max(body * (0.45 + 0.55 * step(0.5, torn)), crumbs);
	ALBEDO = GRADE_VIEW(mix(pale, vec3(0.02, 0.012, 0.016), step(0.80, n2(p * 16.0 + 4.0))));
	ALPHA = on * amount;
}
"""
var player: Node3D = null
var ki: Node3D = null
var debris: Node3D = null
var drawing: int = 0             # which of the drawings stands now (0 = none)
var lines: float = 0.0           # 0..1 ink lines
var shown: int = 0               # full drawings since the start, for the tests
var stains: Array[Dictionary] = []
var _at := Vector3.ZERO
var _left: float = 0.0
var _wait: float = 0.0
var _lines_left: float = 0.0
var _seed: float = 0.0
var _count: int = 0
var _one: float = 0.05
var _mat_shader: Shader = null
var _next: int = 0
var _rng := RandomNumberGenerator.new()

func setup(p_player: Node3D, p_ki: Node3D, p_debris: Node3D) -> void:
	name = "TargetImpact"
	top_level = true
	add_to_group("made_late")
	player = p_player
	ki = p_ki
	debris = p_debris
	_rng.seed = 31337
	_mat_shader = Shader.new()
	_mat_shader.code = DUST_SHADER

func warm_meshes() -> Array[MeshInstance3D]:
	return [_stain_node()]

func _tune(key: String, fallback: float) -> float:
	return player.data_store.tuning_get(key, fallback)

static func calm(ds: Node) -> bool: # the switch REDUCE FLASHING
	return ds != null and ds.tuning_bool("reduce_flash", false)

# power: 1 = a heavy, a slam, a full blast; less = a finisher or a riposte: lines and dust, no full drawing.
func strike(at: Vector3, power: float) -> void:
	_at = at
	_seed = _rng.randf() * 90.0
	_lines_left = _tune("target_impact_lines_s", 0.32) * clampf(power, 0.4, 1.0)
	_dust(at, power)
	if power < 0.95 or _wait > 0.0 or calm(player.data_store):
		return
	_count = int(roundf(_tune("target_impact_frames", 2.0)))
	_one = _tune("target_impact_s", 0.05)
	_left = _one * float(_count)
	_wait = PAUSE_S
	shown += 1 if _count > 0 else 0

func tick(delta: float, scene: ShaderMaterial, finish: ShaderMaterial, region: int) -> void:
	_wait = maxf(0.0, _wait - delta)
	drawing = 0
	if _left > 0.0:
		drawing = clampi(_count - ceili(_left / maxf(_one, 0.001)) + 1, 1, 2) if _count > 1 else 1
		_left -= delta
	var whole: float = maxf(0.05, _tune("target_impact_lines_s", 0.32))
	lines = clampf(_lines_left / whole, 0.0, 1.0) * _tune("target_impact_lines", 1.0) * (0.5 if calm(player.data_store) else 1.0)
	_lines_left = maxf(0.0, _lines_left - delta)
	var cam: Camera3D = get_viewport().get_camera_3d()
	var at := Vector2(0.5, 0.5)
	if cam != null:
		if cam.is_position_behind(_at):
			lines = 0.0
		else:
			at = cam.unproject_position(_at) / get_viewport().get_visible_rect().size
	scene.set_shader_parameter("impact", drawing)
	scene.set_shader_parameter("ink_rush", lines)
	scene.set_shader_parameter("impact_at", at)
	scene.set_shader_parameter("impact_col", COLOUR[clampi(region, 0, 2)])
	scene.set_shader_parameter("impact_seed", _seed + floorf(_lines_left * 24.0) * 7.0 if drawing == 0 else _seed + float(drawing) * 11.0)
	scene.set_shader_parameter("impact_eyes", 1.0 if player.fpp_lens_active() else 0.0)
	finish.set_shader_parameter("impact", drawing)
	for s in stains:
		if float(s["t"]) < 1.0:
			s["t"] = minf(1.0, float(s["t"]) + delta * 3.2)
			(s["mat"] as ShaderMaterial).set_shader_parameter("grown", 0.25 + 0.75 * (1.0 - pow(1.0 - float(s["t"]), 3.0)))

func _stain_node() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mi.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = _mat_shader
	mat.render_priority = -100
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return mi

func _dust(at: Vector3, power: float) -> void:
	var much: float = _tune("target_dust", 1.0) * power
	if much <= 0.0 or at.y > 2.6:
		return
	var ground := Vector3(at.x, 0.0, at.z)
	if stains.size() < STAINS:
		var mi: MeshInstance3D = _stain_node()
		add_child(mi)
		stains.append({"mi": mi, "mat": mi.material_override, "t": 0.0})
	var s: Dictionary = stains[_next % stains.size()]
	_next += 1
	s["t"] = 0.0
	var node: MeshInstance3D = s["mi"]
	node.visible = true
	node.global_position = ground + Vector3.UP * (0.012 + 0.0015 * float(_next % STAINS))
	node.rotation.y = _rng.randf() * TAU
	node.scale = Vector3.ONE * (3.0 + 3.4 * minf(much, 1.6))
	var mat: ShaderMaterial = s["mat"]
	mat.set_shader_parameter("seed", _rng.randf() * 40.0)
	mat.set_shader_parameter("amount", 0.50 + 0.25 * minf(much, 1.0))
	mat.set_shader_parameter("grown", 0.25)
	if ki != null:
		ki.roll_dust(ground, much)

func clear() -> void:
	for s in stains:
		(s["mi"] as MeshInstance3D).visible = false
	_left = 0.0
	_lines_left = 0.0
