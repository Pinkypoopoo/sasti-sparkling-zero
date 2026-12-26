extends MeshInstance3D

# The east gate of the Gothic Eclipse (arena_court.gd): iron bars that go up when the fighter comes near and stay up while he is behind them. Shut in a
# linked match and on every other tier. Whoever he fights comes after him, through smoke, and the duel goes on there.
const Court := preload("res://arena_court.gd")
const NEAR_M: float = 20.0
const LIFT_S: float = 0.9
const FOLLOW_S: float = 0.7
var lift: float = 0.0           # 0 shut .. 1 up
var _apart_s: float = 0.0       # the two stand in different places
var _ring: float = 0.0

func tick(delta: float, p: Node, combat: Node, bounds: Node, look: Dictionary) -> void:
	var ring: float = p.arena_radius()
	visible = p.court_open()
	if bounds == null or not is_instance_valid(bounds):
		return
	if bounds.region == Court.REGION and bounds.with_gate != visible:
		bounds.with_gate = visible
		bounds.build(bounds.region, bounds.radius)
	if not visible:
		lift = 0.0
		bounds.open_gate(false)
		_out_of_there(p, combat, ring)
		return
	if mesh == null or not is_equal_approx(ring, _ring):
		_ring = ring
		_build(look)
	var flat := Vector3(p.global_position.x, 0.0, p.global_position.z)
	var near: bool = flat.distance_to(Court.OUT * ring) < NEAR_M or Court.beyond(p.global_position, ring)
	var was: float = lift
	lift = move_toward(lift, 1.0 if near else 0.0, delta / LIFT_S)
	if was <= 0.0 and lift > 0.0 and p.dash_vfx != null:
		p.dash_vfx.play_sfx("wall_kick")
	rotation.y = atan2(Court.OUT.x, Court.OUT.z)
	position = Court.OUT * (ring + 0.5) + Vector3.UP * (Court.HIGH - 0.5) * smoothstep(0.0, 1.0, lift)
	bounds.open_gate(lift > 0.55)
	_follow(delta, p, combat, ring)

func _follow(delta: float, p: Node, combat: Node, ring: float) -> void:
	var him: Node3D = combat.primary_rival()
	if him == null or p.is_defeated:
		return
	var here: Vector3 = p.duel_middle()
	_apart_s = _apart_s + delta if Court.home(him.global_position, ring, true) != here else 0.0
	if _apart_s < FOLLOW_S:
		return
	_apart_s = 0.0
	var to: Vector3 = (here - p.global_position) * Vector3(1.0, 0.0, 1.0)
	var at: Vector3 = p.keep_inside_arena(p.global_position + to.normalized() * minf(9.0, maxf(4.0, to.length())), 2.0)
	if p.dash_vfx != null:
		p.dash_vfx.spawn_cel_smoke(him.global_position, 6, Vector3.UP, 1.1)
		p.dash_vfx.spawn_cel_smoke(Vector3(at.x, 1.0, at.z), 8, Vector3.UP, 1.3)
	him.global_position = Vector3(at.x, 1.0, at.z)

# The gate is shut for good (another tier, a linked match): nobody stays behind it.
func _out_of_there(p: Node, combat: Node, ring: float) -> void:
	if Court.beyond(p.global_position, ring) and p.dash_vfx != null and p.dash_vfx.curated_region_idx == Court.REGION:
		p.global_position = Court.OUT * (ring - 5.0) + Vector3.UP
		p.velocity = Vector3.ZERO
	var him: Node3D = combat.primary_rival() if combat != null else null
	if him != null and Court.beyond(him.global_position, ring):
		him.global_position = Court.OUT * (ring - 10.0) + Vector3.UP

func _build(look: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.from_string(str(look.get("sk_ink", "#0b090c")), Color.BLACK).srgb_to_linear())
	var bar: Callable = func(x0: float, x1: float, y0: float, y1: float) -> void:
		for v in [[x0, y0], [x1, y0], [x1, y1], [x0, y0], [x1, y1], [x0, y1]]:
			st.add_vertex(Vector3(float(v[0]), float(v[1]), 0.0))
	for i in range(9):
		var x: float = lerpf(-Court.HALF + 0.25, Court.HALF - 0.25, float(i) / 8.0)
		bar.call(x - 0.13, x + 0.13, 0.5, Court.HIGH)
		for v in [Vector3(x - 0.22, 0.52, 0.0), Vector3(x + 0.22, 0.52, 0.0), Vector3(x, 0.02, 0.0)]:
			st.add_vertex(v) # a spike below
	for y in [1.4, 3.6, 5.8, 8.0]:
		bar.call(-Court.HALF, Court.HALF, float(y) - 0.12, float(y) + 0.12)
	mesh = st.commit()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 12.0
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = (load("res://skyline.gd") as GDScript).get_script_constant_map()["SHADER_CODE"]
	material_override = mat
