extends Node3D

# The drowned nave: one arena drawn by hand, alive, and hurt by the fight. Everything is built here from numbers; nothing of the game is touched.
# The fight talks to it through four calls: hit(), dash(), stand() and heal(). It is only picture and sound: in a match each device draws its own from the
# same blows, nothing has to be sent. All heavy parts have a slider in `look`.
const Kit := preload("res://world_lab/kit.gd")
const Ink := preload("res://world_lab/ink_mesh.gd")
const Field := preload("res://world_lab/field.gd")
const Meadow := preload("res://world_lab/leaf_mesh.gd")
const Plants := preload("res://world_lab/plants.gd")
const Life := preload("res://world_lab/life.gd")
const Broken := preload("res://world_lab/broken.gd")
const Sound := preload("res://world_lab/sound.gd")
const WATER_Y: float = -0.03
const EDGE: float = 38.4         # where the fallen chain lies: the fight ends just inside it (guest.gd, RADIUS)

signal ground_torn # a crater, or a new round: the height of the land is another one

# Seven colours are the whole arena. (Another hour of the story = another row, nothing else.)
const PALETTES: Dictionary = {
	"moonlit": {"pal": ["#05090c", "#0c2429", "#1b4a4e", "#4f8f88", "#a9cfbd", "#f3f0dc"], "accent": "#d2321c"}}

# name -> [now, least, most, what it costs]
var look: Dictionary = {
	"grass": 1.0,        # 0..1.5 share of the tufts
	"grass_high": 1.0,   # 0.3..1.6
	"plants": 1.0,       # 0..1 share of reeds, ferns, flowers, thistles, brambles
	"wind": 1.0,         # 0..2
	"wind_fps": 0.0,     # 0 = smooth, a new drawing in every picture; 24 = held drawings, like film
	"water_mirror": 1.0, # 0 = flat tone, 1 = full
	"ripples": 1.0,
	"clouds": 1.0,
	"mist": 1.0,
	"lines": 1.0,        # 0.5..2 strength of the pen
	"shadows": 2.0,      # 0 none, 1 small map, 2 large map
	"animals": 1.0,      # 0..1
	"debris": 1.0,       # 0..1 how many stones a blow may leave
	"craters": 1.0,      # 0 = no holes
	"dust": 1.0,
	"page": 1.0,         # 1 = the first giant spell of a round turns the arena into an inked page for a moment
	"sound": 1.0}

var field := Field.new()
var kit := Kit.new()
var life: Life = null
var broken: Broken = null
var sound: Sound = null
var sun: DirectionalLight3D = null
var clock: float = 0.0
var moon_way := Vector3(-0.250, 0.292, -0.923).normalized()
var light_way := Vector3(-0.50, 0.62, -0.60).normalized()
var stone: ShaderMaterial
var line: ShaderMaterial
var iron: ShaderMaterial
var void_mat: ShaderMaterial
var ground: MeshInstance3D = null
var solids: Array[Dictionary] = []   # what can be struck or run into: {"at", "r", "high", "body", "swap"}
var _mats: Array[ShaderMaterial] = []
var _meadow: Array[ShaderMaterial] = []  # those that read the wind and the blows
var _meadow_clock: Array[ShaderMaterial] = [] # sky and city: only the time
var _cells: Array[Array] = [[], [], []]
var _fields: Array[MultiMesh] = []
var _full: PackedInt32Array = []
var _growth: Array[MultiMeshInstance3D] = []
var _lines := PackedVector4Array()
var _hows := PackedVector4Array()
var _next: int = 0
var _feet := PackedVector4Array()
var _holes := PackedVector4Array()
var _pools: Array[Dictionary] = []       # craters whose water still rises: {"slot", "from", "to", "t"}
var sheet_node: Node3D = null # the water
var drawn_over: bool = false:      # a drawing of a heavy hit stands: nothing that is drawn after the solid things may show
	set(on):
		drawn_over = on
		sheet_node.visible = not on
		life.small["fish"].visible = not on and float(look["animals"]) > 0.02
var sheet_mat: ShaderMaterial
var sky_mat: ShaderMaterial
var _lamp := PackedVector4Array()
var _lamp_core := PackedColorArray()
var _lamp_edge := PackedColorArray()
var _lamps_on: int = 0
var _lamp_mats: Array[ShaderMaterial] = []

func mat(path: String, meadow: bool = false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world_lab/%s.gdshader" % path)
	m.set_shader_parameter("noise_tex", preload("res://world_lab/noise.png"))
	_mats.append(m)
	if path in ["stone", "grass", "plant", "ground"]:
		_lamp_mats.append(m)
	if meadow:
		m.set_shader_parameter("field_tex", field.tex)
		m.set_shader_parameter("scar_tex", field.scar_tex)
		m.set_shader_parameter("field_m", Field.SPAN)
		_meadow.append(m)
	return m

func _ready() -> void:
	var t0: int = Time.get_ticks_msec()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	kit.rng.seed = 77
	_lines.resize(10)
	_hows.resize(10)
	_feet.resize(4)
	_holes.resize(6)
	_lamp.resize(4)
	_lamp_core.resize(4)
	_lamp_edge.resize(4)
	field.build()
	stone = mat("stone")
	stone.set_shader_parameter("wet_y", 0.10)
	line = mat("line")
	iron = mat("stone")
	iron.set_shader_parameter("lit_tone", 3.3)
	iron.set_shader_parameter("moss", 0.35)
	iron.set_shader_parameter("wet_y", 0.6)
	void_mat = mat("stone")
	for key in ["lit_tone", "dark_tone", "moss"]:
		void_mat.set_shader_parameter(key, 0.0)
	_sky()
	_light()
	_land()
	_grass()
	_ruin()
	_grow()
	broken = Broken.new()
	broken.world = self
	broken.hangs = hangs
	add_child(broken)
	life = Life.new()
	life.world = self
	add_child(life)
	sound = Sound.new()
	sound.world = self
	add_child(sound)
	paint("moonlit")
	_apply()
	print("WORLD built in %d ms" % (Time.get_ticks_msec() - t0))

func paint(what: String) -> void:
	var p: Dictionary = PALETTES[what]
	var six := PackedColorArray()
	for c in p["pal"]:
		six.append(Color(c))
	for m in _mats:
		m.set_shader_parameter("pal", six)
		m.set_shader_parameter("accent", Color(p["accent"]))

# Once in a round, on a giant spell: the arena is an inked page, black and paper, for a moment. Then the colours come back, the dark ones first.
const PAGE: Array[String] = ["#05090c", "#05090c", "#05090c", "#c9cbbf", "#f3f0dc", "#f3f0dc"]
const PAGE_S: float = 0.30
var _page: float = -1.0   # s since it began, -1 = the usual colours
var _page_at: int = -1    # how many colours are back
var _page_used: bool = false

func page() -> void:
	_page = 0.0
	_page_at = -1

func _turn_page(delta: float) -> void:
	if _page < 0.0:
		return
	var back: int = clampi(int((_page - PAGE_S) * 12.0) + 1, 0, 4) if _page > PAGE_S else 0
	_page = _page + delta if back < 4 else -1.0
	if back == _page_at:
		return
	_page_at = back
	var usual: Array = PALETTES["moonlit"]["pal"]
	var six := PackedColorArray()
	for i in range(6):
		six.append(Color(usual[i] if i <= [-1, 1, 2, 3, 5][back] else PAGE[i]))
	for m in _mats:
		m.set_shader_parameter("pal", six)

func tune(key: String, to: float) -> void:
	look[key] = to
	_apply()

func _apply() -> void:
	for m in _mats:
		m.set_shader_parameter("mist", look["mist"])
	for m in _meadow:
		m.set_shader_parameter("wind", look["wind"])
		m.set_shader_parameter("step_fps", look["wind_fps"] if look["wind_fps"] > 0.5 else 1000.0)
	sheet_mat.set_shader_parameter("mirror", look["water_mirror"])
	sheet_mat.set_shader_parameter("ripples", look["ripples"])
	sky_mat.set_shader_parameter("clouds", look["clouds"])
	line.set_shader_parameter("line_gain", look["lines"])
	for i in range(3):
		_fields[i].visible_instance_count = clampi(int(float(_full[i]) * look["grass"]), 0, _full[i])
		(_cells[i][0].material_override as ShaderMaterial).set_shader_parameter("height", 0.74 * look["grass_high"])
	for g in _growth:
		g.multimesh.visible_instance_count = int(float(g.multimesh.instance_count) * clampf(look["plants"], 0.0, 1.0))
	sun.shadow_enabled = look["shadows"] > 0.5
	RenderingServer.directional_shadow_atlas_set_size(4096 if look["shadows"] > 1.5 else 2048, true)

# --- what the fight tells the arena --------------------------------------------------------------------------------------------------------------

# A blow, a slam, a blast. push = the way it goes (length does not matter), strength 0..1 (0.3 a jab, 1 the heaviest, up to 2 for a giant spell),
# radius = metres it is felt. From 0.8 the ground breaks, from 1.2 it leaves a crater.
func hit(at: Vector3, push: Vector3, strength: float, radius: float = 0.0) -> void:
	var r: float = radius if radius > 0.0 else 4.0 + 12.0 * strength
	var low: float = at.y - field.at(at.x, at.z)
	var ground_k: float = clampf(1.0 - (low - 1.2) / 5.0, 0.15, 1.0)
	_blow(Vector2(at.x, at.z), Vector2(at.x, at.z), r, clampf(strength, 0.0, 1.6) * ground_k, 0.0)
	if strength >= 1.5 and not _page_used and look["page"] > 0.5:
		_page_used = true
		page()
	broken.struck(at, push, strength, r, low)
	life.scare(at, strength, r)
	sound.struck(at, strength)

# A dash or anything fast: the grass opens along the way.
func dash(from: Vector3, to: Vector3, strength: float = 1.0) -> void:
	_blow(Vector2(from.x, from.z), Vector2(to.x, to.z), 2.6, strength, 1.0)
	broken.swept(from, to)
	life.scare(to, 0.35 * strength, 7.0)
	sound.rushed(to, strength)

# Who stands where, every picture: up to four, y = height of his soles.
func stand(who: int, soles: Vector3, reach: float = 1.0) -> void:
	_feet[who] = Vector4(soles.x, soles.y, soles.z, reach)

# A blast in the hand or in the air throws its light on everything near it. Up to four, set again in every picture; reach 0 = out.
func lamp(slot: int, at: Vector3, reach: float, core: Color = Color.WHITE, edge: Color = Color.ORANGE) -> void:
	_lamp[slot] = Vector4(at.x, at.y, at.z, reach)
	_lamp_core[slot] = core
	_lamp_edge[slot] = edge

func _light_lamps() -> void:
	var on: int = 0
	for i in range(4):
		if _lamp[i].w > 0.05:
			on = i + 1
	if on == 0 and _lamps_on == 0:
		return
	_lamps_on = on
	for m in _lamp_mats:
		m.set_shader_parameter("lamps", on)
		m.set_shader_parameter("lamp", _lamp)
		m.set_shader_parameter("lamp_core", _lamp_core)
		m.set_shader_parameter("lamp_edge", _lamp_edge)

func heal() -> void: # a new round
	_page_used = false
	field.build()
	for m in _meadow:
		m.set_shader_parameter("field_tex", field.tex)
		m.set_shader_parameter("scar_tex", field.scar_tex)
	broken.clear()
	for i in range(10):
		_hows[i] = Vector4.ZERO
	ground_torn.emit()
	_pools.clear()
	_holes.fill(Vector4.ZERO)
	sheet_mat.set_shader_parameter("holes", _holes)
	sound.clear()

# broken.gd: a crater was torn open. The ground is full of water here: it seeps in from the deepest place.
func seep(at: Vector3, r: float) -> void:
	var deep: float = field.at(at.x, at.z)
	if deep > WATER_Y:
		return
	var slot: int = _pools.size() % 6
	_pools.append({"slot": slot, "from": deep, "t": 0.0})
	_holes[slot] = Vector4(at.x, at.z, r * 1.3, deep)
	sheet_mat.set_shader_parameter("holes", _holes)

func _blow(a: Vector2, b: Vector2, r: float, strength: float, kind: float) -> void:
	_lines[_next] = Vector4(a.x, a.y, b.x, b.y)
	_hows[_next] = Vector4(0.0, r, strength, kind)
	_next = (_next + 1) % 10

func step(delta: float) -> void:
	clock += delta
	for i in range(10):
		if _hows[i].z > 0.0:
			_hows[i].x += delta
	for m in _meadow:
		m.set_shader_parameter("clock", clock)
		m.set_shader_parameter("blow_line", _lines)
		m.set_shader_parameter("blow_how", _hows)
		m.set_shader_parameter("feet", _feet)
	_turn_page(delta)
	_light_lamps()
	_seep(delta)
	for m in _meadow_clock:
		m.set_shader_parameter("clock", clock)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		_near_cells(cam.global_position)
	broken.step(delta)
	life.step(delta)
	sound.step(delta)

func _seep(delta: float) -> void:
	var moved: bool = false
	for p in _pools:
		if p["t"] < 9.0:
			p["t"] += delta
			moved = true
			var k: float = clampf((float(p["t"]) - 0.8) / 8.0, 0.0, 1.0)
			_holes[p["slot"]].w = lerpf(p["from"], WATER_Y, 1.0 - (1.0 - k) * (1.0 - k))
			if p["t"] >= 9.0:
				_holes[p["slot"]] = Vector4.ZERO
	if moved:
		sheet_mat.set_shader_parameter("holes", _holes)

func _process(delta: float) -> void:
	step(delta)

# --- building ------------------------------------------------------------------------------------------------------------------------------------

func _plain(mesh: Mesh, m: Material, at: Transform3D = Transform3D.IDENTITY, casts: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

# One solid: its faces and its pen lines.
func inked(m: Ink, at: Transform3D, with: ShaderMaterial = null, parent: Node3D = null) -> Node3D:
	return dressed(m.commit(), at, with, parent)

func dressed(d: Dictionary, at: Transform3D, with: ShaderMaterial = null, parent: Node3D = null) -> Node3D:
	var n := Node3D.new()
	n.transform = at
	(parent if parent != null else self).add_child(n)
	for k in ["faces", "lines"]:
		var mi := MeshInstance3D.new()
		mi.mesh = d[k]
		mi.material_override = (with if with != null else stone) if k == "faces" else line
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k == "faces" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n

func many(d: Dictionary, places: Array, with: ShaderMaterial = null) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for k in ["faces", "lines"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = d[k]
		mm.instance_count = places.size()
		for i in range(places.size()):
			mm.set_instance_transform(i, places[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = (with if with != null else stone) if k == "faces" else line
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k == "faces" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		out.append(mi)
	return out

func _sky() -> void:
	var m: ShaderMaterial = mat("sky")
	m.set_shader_parameter("moon_a", moon_way)
	sky_mat = m
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 48
	ball.rings = 24
	var dome: MeshInstance3D = _plain(ball, m)
	dome.extra_cull_margin = 16384.0
	dome.name = "Night"
	_meadow_clock.append(m)
	for r in [["far", 900.0, 0.68, 2.85, 0.13], ["mid", 460.0, 0.50, 2.55, 0.11], ["near", 210.0, 0.28, 2.15, 0.055]]:
		var c: ShaderMaterial = mat("city")
		c.set_shader_parameter("city", load("res://world_lab/art/city_%s.png" % r[0]))
		c.set_shader_parameter("haze", r[2])
		c.set_shader_parameter("haze_tone", r[3])
		c.set_shader_parameter("foot", r[4])
		_meadow_clock.append(c)
		var ring: MeshInstance3D = _plain(_ring_mesh(), c, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(r[1])), Vector3(0, 2.0, 0)))
		ring.name = "City_%s" % r[0]
		ring.extra_cull_margin = 2000.0

func _ring_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in range(97):
		var a: float = TAU * float(i) / 96.0 + PI
		for y in [-0.045, 0.76]:
			v.append(Vector3(sin(a), y, -cos(a)))
		if i > 0:
			var k: int = i * 2
			idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _light() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "MoonLight"
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 95.0
	sun.directional_shadow_split_1 = 0.22
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 0.4
	add_child(sun)
	sun.look_at_from_position(light_way * 50.0, Vector3.ZERO)

func _land() -> void:
	# fine where the fight is (it can be torn open), coarse outside; the height comes from the field picture in the shader
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs: Array[float] = []
	var x: float = -95.0
	while x < 95.01:
		xs.append(x)
		x += 0.5 if x >= -30.0 and x < 30.0 else 2.5
	var n: int = xs.size()
	for z in xs:
		for q in xs:
			st.add_vertex(Vector3(q, 0.0, z))
	for j in range(n - 1):
		for i in range(n - 1):
			var k: int = j * n + i
			for t in [k, k + 1, k + n, k + 1, k + n + 1, k + n]:
				st.add_index(t)
	ground = _plain(st.commit(), mat("ground", true))
	ground.name = "Ground"
	ground.custom_aabb = AABB(Vector3(-96, -6, -96), Vector3(192, 40, 192))
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(2400, 2400)
	var w: ShaderMaterial = mat("water", true)
	w.set_shader_parameter("moon_way", moon_way)
	sheet_mat = w
	var water: MeshInstance3D = _plain(sheet, w, Transform3D(Basis.IDENTITY, Vector3(0, WATER_Y, 0)))
	water.name = "Water"
	sheet_node = water

func _grass() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for r in range(3):
		var spec: Dictionary = Meadow.RINGS[r]
		_fields.append(Meadow.field(r, rng))
		_full.append(_fields[r].instance_count)
		var m: ShaderMaterial = mat("grass", true)
		for kv in [["far_from", "from"], ["far_to", "to"], ["near_from", "in0"], ["near_to", "in1"], ["blade_w", "w"]]:
			m.set_shader_parameter(kv[0], spec[kv[1]])
		if r > 0:
			m.set_shader_parameter("edge_ink", 0.0 if r == 2 else 0.8)
		for j in range(-Meadow.HALF, Meadow.HALF + 1):
			for i in range(-Meadow.HALF, Meadow.HALF + 1):
				var c := Vector3(float(i) * Meadow.CELL, 0.0, float(j) * Meadow.CELL)
				if c.length() > 92.0 or c.z < Field.shore(c.x) - 8.0:
					continue
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = _fields[r]
				mi.material_override = m
				mi.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 * float(absi(i * 7 + j * 3) % 4)), c)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.custom_aabb = AABB(Vector3(-5, -4, -5), Vector3(10, 26, 10))
				add_child(mi)
				_cells[r].append(mi)

func _near_cells(lens: Vector3) -> void: # only the cells of the ring that can hold a blade
	for r in range(3):
		var spec: Dictionary = Meadow.RINGS[r]
		var most: float = float(spec["to"]) + 5.7
		var least: float = float(spec["in0"]) - 5.7
		for c in _cells[r]:
			var d: float = Vector2(c.position.x - lens.x, c.position.z - lens.z).length()
			c.visible = d < most and d > least

# The nave: two rows of pillars that run into the water, ribs between them, some whole, some broken off in the air; the side walls with their windows;
# the bell that fell; the guard on the hill; graves.
func _ruin() -> void:
	const X: float = 13.0
	var high: float = 17.0
	var whole: Dictionary = kit.pier(high, 1.05, false).commit()
	var stumps: Array[Dictionary] = []
	for h in [3.2, 6.5, 10.5]:
		stumps.append(kit.pier(h, 1.05, true).commit())
	var plan: Array = [[-1, 30, 9], [1, 30, 1], [-1, 20, 9], [1, 20, 9], [-1, 10, 9], [1, 10, 2], [-1, 0, 9], [1, 0, 9], [-1, -10, 9], [1, -10, 9], [-1, -20, 0], [1, -20, 9], [-1, -30, 1], [1, -30, 9], [-1, -40, 1], [1, -40, 1], [-1, -50, 2], [1, -50, 9]]
	for p in plan:
		var at := Vector3(float(p[0]) * X, 0.0, float(p[1]))
		at.y = minf(0.0, field.at(at.x, at.z)) - 0.1
		var t := Transform3D(Basis(Vector3.UP, kit.rng.randf() * 0.4), at)
		var stands: bool = p[2] == 9
		var body: Node3D = dressed(whole if stands else stumps[p[2]], t)
		solids.append({"at": at, "r": 1.6, "high": high if stands else [3.2, 6.5, 10.5][p[2]], "body": body, "swap": stumps[kit.rng.randi() % 2] if stands else {}, "kind": "pier"})
	# across the nave and along the arcades
	var across: Dictionary = kit.rib(X * 2.0, 17.0, 1.0, 1.25).commit()
	var torn: Array[Dictionary] = [kit.rib(X * 2.0, 17.0, 0.55, 1.25).commit(), kit.rib(X * 2.0, 17.0, 0.30, 1.25).commit(), kit.rib(X * 2.0, 17.0, 0.78, 1.25).commit()]
	var arcade: Dictionary = kit.rib(10.0, 6.5, 1.0, 1.0).commit()
	for a in [[-10, -1, 9], [-10, 1, 9], [-30, 1, 1], [0, -1, 1], [0, 1, 2], [20, -1, 0], [20, 1, 1], [-20, 1, 0], [-50, 1, 1], [30, -1, 1]]:
		var s: float = float(a[1])
		var b := Basis.IDENTITY if s < 0.0 else Basis(Vector3.UP, PI)
		var rb: Node3D = dressed(across if a[2] == 9 else torn[a[2]], Transform3D(b, Vector3(s * X, high - 0.1, float(a[0]))))
		_hang(rb, Kit.rib_way(X * 2.0, 17.0, 1.0 if a[2] == 9 else [0.55, 0.30, 0.78][a[2]], 9), [Vector3(s * X, 0, float(a[0])), Vector3((-s if a[2] == 9 else s) * X, 0, float(a[0]))])
	for a in [[-1, 20], [-1, 10], [1, 0], [-1, 0], [1, -10], [1, -20]]: # from this pillar to the next one back
		var z0: float = float(a[1])
		for s in [1.0, -1.0]:
			var from: float = z0 if s > 0.0 else z0 - 10.0
			var rb: Node3D = dressed(arcade, Transform3D(Basis(Vector3.UP, PI * 0.5 * s), Vector3(float(a[0]) * X, high - 0.1, from)))
			_hang(rb, Kit.rib_way(10.0, 6.5, 1.0, 4), [Vector3(float(a[0]) * X, 0, z0), Vector3(float(a[0]) * X, 0, z0 - 10.0)])
	# side walls
	var window: Dictionary = kit.bay(10.0, 19.0, 1.5, 4.6, 2.6, 7.0, 5.2, 3).commit()
	var low: Dictionary = kit.bay(10.0, 13.0, 1.5, 4.6, 2.6, 5.4, 3.6, 1).commit()
	for a in [[-1, 25, 0], [-1, 15, 1], [-1, -5, 1], [-1, -15, 0], [-1, -35, 0], [1, 15, 1], [1, 5, 0], [1, -25, 1], [1, -45, 0], [1, -15, 0]]:
		var at := Vector3(float(a[0]) * 25.5, 0.0, float(a[1]))
		at.y = minf(field.at(at.x, at.z), 0.0) - 0.4
		dressed(window if a[2] == 0 else low, Transform3D(Basis(Vector3.UP, PI * 0.5), at))
		bays.append({"at": at, "high": 19.0 if a[2] == 0 else 13.0})
	var pins: Dictionary = kit.pinnacle(9.0, 1.7).commit()
	var butt: Dictionary = _buttress().commit()
	for a in [[-1, 30], [-1, 20], [-1, 10], [-1, 0], [-1, -10], [-1, -20], [-1, -30], [-1, -40], [1, 20], [1, 10], [1, 0], [1, -10], [1, -20], [1, -30], [1, -40], [1, -50]]:
		var at := Vector3(float(a[0]) * 26.6, 0.0, float(a[1]))
		at.y = minf(field.at(at.x, at.z), 0.0) - 0.4
		var tall: float = kit.rng.randf_range(0.7, 1.05)
		dressed(butt, Transform3D(Basis(Vector3.UP, 0.0 if a[0] > 0 else PI).scaled_local(Vector3(1, tall, 1)), at))
		if tall > 0.86:
			dressed(pins, Transform3D(Basis.IDENTITY, at + Vector3(0, 18.6 * tall, 0)))
	# the bell
	var bell_at := Transform3D(Basis(Vector3.UP, 0.42) * Basis(Vector3(0, 0, 1), 0.10) * Basis(Vector3.RIGHT, -1.08) * Basis(Vector3.UP, 1.1), Vector3(-1.5, 2.2, -56.0)) # its mouth toward the fight
	for i in range(5):
		var a: float = PI * (0.34 + 0.08 * float(i))
		var lip: Vector3 = Basis(Vector3.UP, 0.42) * Basis(Vector3(0, 0, 1), 0.10) * Basis(Vector3.RIGHT, -1.08) * Vector3(cos(a) * 9.15, 0.6, sin(a) * -9.15)
		var other: Vector3 = Basis(Vector3.UP, 0.42) * Basis(Vector3(0, 0, 1), 0.10) * Basis(Vector3.RIGHT, -1.08) * Vector3(cos(a) * 9.15, 0.6, sin(a) * 9.15)
		bell_top.append(bell_at.origin + (lip if lip.y > other.y else other) + Vector3.UP * 0.1)
	inked(kit.bell(9.0), bell_at, iron).name = "Bell"
	var worn: ShaderMaterial = mat("stone") # its lip and its tongue, rubbed pale: that is what makes the black mouth a bell from afar
	for kv in [["lit_tone", 4.6], ["dark_tone", 2.5], ["moss", 0.0], ["wet_y", 0.25]]:
		worn.set_shader_parameter(kv[0], kv[1])
	inked(kit.bell_mouth(9.0, bell_at.basis.inverse() * Vector3.DOWN), bell_at, worn).name = "BellMouth"
	var loop: Dictionary = kit.link(3.4, 1.9, 0.52).commit()
	var links: Array = []
	for c in [[bell_at * Vector3(0, 13.2, 0), Vector3(-60, 120, -150), 24.0], [bell_top[0] + Vector3(0.6, -0.6, -0.8), Vector3(16, 0.4, -34), 1.2]]:
		_chain(links, c[0], c[1], c[2])
	many(loop, links, iron)
	# the rest of the bell's chain came down in a ring round the meadow, half sunk: this far and no farther
	var ring: Array = []
	var dice := RandomNumberGenerator.new() # its own, so the stones after it lie where they lay
	dice.seed = 5
	var count: int = 2 * int(PI * EDGE / 2.36)
	for i in range(count):
		var a: float = TAU * float(i) / float(count)
		var r: float = EDGE + 0.55 * sin(a * 5.0 + 1.0) + 0.35 * sin(a * 13.0)
		var at := Vector3(sin(a) * r, 0.0, cos(a) * r)
		var into: bool = false
		for s in solids:
			into = into or Vector2(s["at"].x - at.x, s["at"].z - at.z).length() < 3.4
		for b in bays:
			into = into or (absf(b["at"].x - at.x) < 2.2 and absf(b["at"].z - at.z) < 6.4)
		if into:
			continue
		var along := Vector3(cos(a), 0.0, -sin(a))
		along = (along + Vector3.UP * (field.at(at.x + along.x, at.z + along.z) - field.at(at.x - along.x, at.z - along.z)) * 0.5 + Vector3(dice.randf_range(-0.06, 0.06), dice.randf_range(-0.05, 0.05), dice.randf_range(-0.06, 0.06))).normalized()
		var flat: Vector3 = along.cross(Vector3.UP).normalized().rotated(along, (0.0 if i % 2 == 0 else 1.25) + dice.randf_range(-0.22, 0.22))
		at.y = field.at(at.x, at.z) + (0.40 if i % 2 == 0 else 0.46) + dice.randf_range(-0.10, 0.06)
		ring.append(Transform3D(Basis(flat, along, flat.cross(along)), at))
	for n in many(loop, ring, iron):
		n.name = "Ring"
	# the guard on the hill behind the fighters, and two smaller ones at the shore
	var guard: Array = kit.figure(24.0, true)
	var g: Dictionary = guard[0].commit()
	var gd: Dictionary = guard[1].commit()
	for f in [[Vector3(-7.0, 0, 62.0), PI + 0.1, 1.0], [Vector3(34.0, 0, -31.0), -0.75, 0.36], [Vector3(-36.0, 0, -22.0), 0.8, 0.36]]:
		var at: Vector3 = f[0]
		at.y = field.at(at.x, at.z) - 0.5
		var t := Transform3D(Basis(Vector3.UP, f[1]).scaled_local(Vector3.ONE * float(f[2])), at)
		dressed(g, t)
		_plain(gd["faces"], void_mat, t)
	# graves on both sides and up the hill, leaning
	var kinds: Array[Array] = [[], [], [], []]
	for i in range(74):
		var a: float = kit.rng.randf() * TAU
		var r: float = kit.rng.randf_range(16.0, 58.0)
		var at := Vector3(cos(a) * r, 0.0, sin(a) * r)
		if at.z < Field.shore(at.x) + 3.0 or absf(at.x) < 6.0 or (absf(absf(at.x) - 13.0) < 2.6) or (absf(absf(at.x) - 26.0) < 2.5):
			continue
		at.y = field.at(at.x, at.z) - 0.1
		var t := Transform3D(Basis.from_euler(Vector3(kit.rng.randf_range(-0.16, 0.16), PI + kit.rng.randf_range(-0.5, 0.5), kit.rng.randf_range(-0.22, 0.22))).scaled_local(Vector3.ONE * kit.rng.randf_range(0.85, 1.35)), at)
		kinds[[0, 0, 1, 1, 2, 3][kit.rng.randi() % 6]].append(t)
	for k in range(4):
		var d: Dictionary = kit.grave(k).commit()
		for t in kinds[k]:
			if (t as Transform3D).origin.length() < 34.0: # near the fight each is its own, so it can be broken
				solids.append({"at": t.origin, "r": 0.8, "high": 2.4, "body": dressed(d, t), "swap": {}, "kind": "grave"})
		many(d, (kinds[k] as Array).filter(func(t: Transform3D) -> bool: return t.origin.length() >= 34.0))
	# fallen blocks that were there before
	for k in range(4):
		var d: Dictionary = kit.rock(Vector3(1.0, 0.7, 0.8)).commit()
		var spots: Array = []
		for i in range(26):
			var side: float = -1.0 if kit.rng.randf() < 0.5 else 1.0
			var at := Vector3(side * (kit.rng.randf_range(9.0, 30.0)), 0.0, kit.rng.randf_range(-46.0, 40.0))
			at.y = field.at(at.x, at.z)
			var s: float = pow(kit.rng.randf(), 2.0) * 2.0 + 0.35
			spots.append(Transform3D(Basis.from_euler(Vector3(kit.rng.randf() * 0.7, kit.rng.randf() * TAU, kit.rng.randf() * 0.7)).scaled_local(Vector3.ONE * s), at + Vector3.UP * 0.18 * s))
		many(d, spots)
	# dead trees, black against the mist
	for dead in [[Vector3(-19.5, 0, 4.5), 11.0], [Vector3(31.0, 0, -8.0), 15.0], [Vector3(19.0, 0, 27.0), 13.0], [Vector3(-33.0, 0, 33.0), 16.0], [Vector3(-41.0, 0, -12.0), 14.0]]:
		var at: Vector3 = dead[0]
		at.y = field.at(at.x, at.z)
		inked(kit.tree(dead[1]), Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU), at), void_mat)
		trees.append(at + Vector3.UP * float(dead[1]) * 0.55)

var bell_top: Array[Vector3] = []        # its upper lip, where crows sit
var trees: Array[Vector3] = []
var bays: Array[Dictionary] = []         # the pieces of the side walls
var hangs: Array[Dictionary] = []

func _hang(rb: Node3D, way: Array, on: Array) -> void:
	var pts: Array = []
	for p in way:
		pts.append(rb.transform * (p as Vector3))
	var who: Array = []
	for i in range(solids.size()):
		for o in on:
			if Vector2(solids[i]["at"].x - o.x, solids[i]["at"].z - o.z).length() < 1.0:
				who.append(i)
	hangs.append({"body": rb, "on": who, "way": pts})

func _chain(out: Array, a: Vector3, b: Vector3, sag: float) -> void:
	var n: int = int(a.distance_to(b) * 1.03 / 2.36)
	for i in range(n):
		var t: float = (float(i) + 0.5) / float(n)
		var p: Vector3 = a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		var go: Vector3 = ((b - a) - Vector3.UP * sag * 4.0 * (1.0 - 2.0 * t)).normalized()
		var side: Vector3 = go.cross(Vector3.UP).normalized()
		var basis_now := Basis(side, go, side.cross(go))
		if i % 2 == 1:
			basis_now = basis_now * Basis(Vector3.UP, PI * 0.5)
		out.append(Transform3D(basis_now, p))

func _buttress() -> Ink:
	var m := Ink.new()
	m.slab(Transform3D.IDENTITY, PackedVector2Array([Vector2(3.6, 0), Vector2(3.6, 4.5), Vector2(2.7, 6.0), Vector2(2.7, 10.5), Vector2(1.6, 12.4), Vector2(1.6, 17.2), Vector2(0.9, 18.4), Vector2(-0.7, 18.4), Vector2(-0.7, 0)]), 1.5)
	for s in [[3.75, 4.5, 2.6, 6.2], [2.85, 10.5, 1.5, 12.6]]:
		m.slab(Transform3D.IDENTITY, PackedVector2Array([Vector2(s[0], s[1]), Vector2(s[0], s[1] + 0.35), Vector2(s[2], s[3] + 0.2), Vector2(s[2], s[3] - 0.25)]), 1.75)
	return m

func _grow() -> void:
	var p := Plants.new()
	p.rng.seed = 12
	var m: ShaderMaterial = mat("plant", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40
	var spec: Array = [
		["reed", 3, 420, func(x: float, z: float) -> bool: return absf(z - Field.shore(x) + 0.6) < 2.6 and absf(x) > 3.0],
		["fern", 2, 300, func(x: float, z: float) -> bool: return z > Field.shore(x) + 3.0 and (absf(absf(x) - 13.0) < 3.4 or absf(x) > 22.0)],
		["bellflower", 3, 520, func(x: float, z: float) -> bool: return z > Field.shore(x) + 2.0 and absf(x) > 4.0 and sin(x * 0.42 + 1.0) * sin(z * 0.37 + 2.0) > 0.42],
		["thistle", 2, 170, func(x: float, z: float) -> bool: return z > Field.shore(x) + 4.0 and absf(x) > 9.0 and sin(x * 0.23) * sin(z * 0.31 + 0.5) > 0.2],
		["bramble", 2, 130, func(x: float, z: float) -> bool: return z > Field.shore(x) + 3.0 and (absf(absf(x) - 25.5) < 2.6 or absf(absf(x) - 13.0) < 2.2)]]
	for s in spec:
		var spots: Array[Array] = []
		for k in range(s[1]):
			spots.append([])
		var tries: int = 0
		var put: int = 0
		while put < int(s[2]) and tries < 9000:
			tries += 1
			var x: float = rng.randf_range(-46.0, 46.0)
			var z: float = rng.randf_range(-40.0, 52.0)
			if x * x + z * z < 30.0 or not s[3].call(x, z):
				continue
			var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.3)), Vector3(x, field.at(x, z) - 0.02, z))
			(spots[put % int(s[1])] as Array).append(t)
			put += 1
		for k in range(s[1]):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = p.call(s[0])
			mm.instance_count = (spots[k] as Array).size()
			for i in range(mm.instance_count):
				mm.set_instance_transform(i, spots[k][i])
			var mi := MultiMeshInstance3D.new()
			mi.name = "%s_%d" % [s[0], k]
			mi.multimesh = mm
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_growth.append(mi)
	var still: ShaderMaterial = mat("plant", true)
	still.set_shader_parameter("still", 1.0)
	still.set_shader_parameter("see_to", 60.0)
	for s in solids:
		if s["kind"] == "pier" and rng.randf() < 0.75 and (s["at"] as Vector3).z > -28.0:
			var iv: MeshInstance3D = _plain(p.ivy(1.05, minf(float(s["high"]), 12.0)), still, Transform3D(Basis.IDENTITY, s["at"] + Vector3.UP * 1.2))
			iv.reparent(s["body"])
