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
const Flock := preload("res://world_lab/flock.gd")
const Spray := preload("res://world_lab/spray.gd")
const Sound := preload("res://world_lab/sound.gd")
const Map := preload("res://world_lab/map.gd")
const Tops := preload("res://world_lab/city_tops.gd")
const Ripples := preload("res://world_lab/ripples.gd")
const Yard := preload("res://world_lab/yard.gd")
const Places := preload("res://world_lab/places.gd")
const Planets := preload("res://world_lab/planets.gd")
const Gate := preload("res://world_lab/gate.gd")
const WATER_Y: float = -0.03

signal ground_torn # a crater, or a new round: the height of the land is another one

# Seven colours are the whole arena. (Another hour of the story = another row, nothing else.)
const PALETTES: Dictionary = {
	"moonlit": {"pal": ["#05090c", "#0c2429", "#1b4a4e", "#4f8f88", "#a9cfbd", "#f3f0dc"], "accent": "#d2321c"},
	"light": {"pal": ["#22100c", "#5c3420", "#ad8052", "#dcbf8e", "#f4e7cb", "#fffdf4"], "accent": "#a80f22"},
	"dark": {"pal": ["#050409", "#191231", "#322656", "#574884", "#8f80c0", "#ffe0a0"], "accent": "#e08a2a"},
	"storm": {"pal": ["#070708", "#1b1b1d", "#3a3a3c", "#706f6e", "#aeaba6", "#e6e2da"], "accent": "#8e1d18"},
	"ember": {"pal": ["#050405", "#110e0f", "#282323", "#4d4542", "#8a7d75", "#f0b98c"], "accent": "#ff7426"}} # ink and charcoal under a blue sky: brought along by a studio fighter (mood)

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
	"soft": 1.0,         # 1 = the softer world (Pumpkin chose it, 12-30), 0 = the heavy ink of before
	"shadows": 2.0,      # 0 none, 1 small map, 2 large map
	"animals": 1.0,      # 0..1
	"debris": 1.0,       # 0..1 how many stones a blow may leave
	"craters": 1.0,      # 0 = no holes
	"dust": 1.0,
	"page": 1.0,         # 1 = the first giant spell of a round turns the arena into an inked page for a moment
	"sound": 1.0}

var plan: String = "middle"           # which of the three worlds this is (map.gd GATES); set before it goes into the tree
var field: Field = null
var gates: Array[Node3D] = []
var kit := Kit.new()
var life: Life = null
var broken: Broken = null
var sound: Sound = null
var flock: Flock = null
var spray: Spray = null
var sun: DirectionalLight3D = null
var clock: float = 0.0
var moon_way := Vector3(-0.250, 0.292, -0.923).normalized()
var light_way := Vector3(-0.50, 0.62, -0.60).normalized()
var stone: ShaderMaterial
var line: ShaderMaterial
var iron: ShaderMaterial
var void_mat: ShaderMaterial
var carved: ShaderMaterial           # figures, rock, bones: one piece, no joints
var ground: MeshInstance3D = null
var solids: Array[Dictionary] = []   # what can be brought down: {"at", "r", "high", "id" (yard.gd), "swap" (what is left), "kind"}
var bodies: Array[Dictionary] = []   # walls one runs into or along: {"t": middle and turn, "box": size}; with "of" and "of_at" the body is what is drawn there, piece by piece (yard kinds), and the box only says where nobody is set down
var perch: Array[Vector3] = []       # high places for the crows
var bells: Array[Vector3] = [Vector3(-1.5, 3.0, -56.0)]
var yard: Yard = null
var phone: bool = false              # the light drawing: shaders without the finest strokes, fewer blades, shorter reach
var _by_place: Dictionary = {}       # 16 m squares -> numbers of solids
var _mats: Array[ShaderMaterial] = []
var _meadow: Array[ShaderMaterial] = []  # those that read the wind and the blows
var _meadow_clock: Array[ShaderMaterial] = [] # sky and city: only the time
var _fields: Array[MultiMesh] = []
var _full: PackedInt32Array = []
var plant_mat: ShaderMaterial = null
var _lines := PackedVector4Array()
var _hows := PackedVector4Array()
var _next: int = 0
var _feet := PackedVector4Array()
var called: bool = false          # somebody called with hand signs is here and has the third pair of feet
var _holes := PackedVector4Array()
var _pool_nodes: Array[MeshInstance3D] = []
var _pools: Array[Dictionary] = []       # craters whose water still rises: {"slot", "from", "to", "t"}
var sheet_node: Node3D = null # the water
var drawn_over: bool = false:      # a drawing of a heavy hit stands: nothing that is drawn after the solid things may show
	set(on):
		drawn_over = on
		sheet_node.visible = not on
		for i in range(_pool_nodes.size()):
			_pool_nodes[i].visible = not on and _holes[i].z > 0.0
		life.small["fish"].visible = not on and float(look["animals"]) > 0.02
var sheet_mat: ShaderMaterial
var sky_mat: ShaderMaterial
var _lamp := PackedVector4Array()
var _lamp_core := PackedColorArray()
var _lamp_edge := PackedColorArray()
var _lamps_on: int = 0
var _lamp_mats: Array[ShaderMaterial] = []
var _wounds := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var _wound_next: int = 0
var _shade_all: Image = null
var _shade_now: Image = null

# On a phone what hides much is drawn first, and what is mostly hidden (the ground under the grass, the city, the sky) last.
const PHONE_ORDER: Dictionary = {"stone": -2, "bell": -2, "grass": -1, "ground": 1, "water": 2, "city": 3, "sky": 6}
var shade: ImageTexture = null          # the moonlight worked out beforehand (bake_shade.gd)

var _seas: Array[ShaderMaterial] = []   # whatever has to know how high the water stands

func mat(path: String, meadow: bool = false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var light: String = "res://world_lab/%s_light.gdshader" % path
	m.shader = load(light if phone and ResourceLoader.exists(light) else "res://world_lab/%s.gdshader" % path)
	m.set_shader_parameter("noise_tex", preload("res://world_lab/noise.png"))
	m.set_shader_parameter("hush", _hush())
	m.set_shader_parameter("keep_lit", 1.0 if plan == "dark" else 0.0)
	_mats.append(m)
	if path in ["water", "ground", "beast", "beast_under", "splash"]:
		_seas.append(m)
	if path in ["stone", "grass", "plant", "ground", "bell"]:
		_lamp_mats.append(m)
	if phone:
		m.set_shader_parameter("shade_tex", shade)
		m.set_shader_parameter("light_way", light_way)
		m.render_priority = PHONE_ORDER.get(path, 0)
	if meadow:
		m.set_shader_parameter("field_tex", field.tex)
		m.set_shader_parameter("scar_tex", field.scar_tex)
		m.set_shader_parameter("field_m", Field.SPAN)
		m.set_shader_parameter("scar_m", Field.WIN_M)
		m.set_shader_parameter("scar_at", field.scar_mid)
		_meadow.append(m)
	return m

func _ready() -> void:
	var t0: int = Time.get_ticks_msec()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	field = Field.new(plan)
	if plan != "middle":
		moon_way = (Planets.LOOKS[plan]["moon"] as Vector3).normalized()
		light_way = (Planets.LOOKS[plan]["light"] as Vector3).normalized()
		look["mist"] = Planets.LOOKS[plan]["mist"]
		look["animals"] = 0.0 # nothing lives there (Light), nobody shows himself (Dark)
		bells.clear()
	kit.rng.seed = 77
	_lines.resize(10)
	_hows.resize(10)
	_feet.resize(4)
	_holes.resize(6)
	_lamp.resize(4)
	_lamp_core.resize(4)
	_lamp_edge.resize(4)
	field.follow(Vector3.ZERO)
	if phone:
		_shade_all = (load(_shade_pic()) if ResourceLoader.exists(_shade_pic()) else Image.create_empty(2048, 2048, false, Image.FORMAT_RG8)) as Image
		shade = ImageTexture.create_from_image(_shade_all)
	stone = mat("stone")
	stone.set_shader_parameter("wet_y", 0.10)
	line = mat("line")
	iron = mat("stone")
	iron.set_shader_parameter("lit_tone", 3.3)
	iron.set_shader_parameter("moss", 0.35)
	iron.set_shader_parameter("wet_y", 0.6)
	iron.set_shader_parameter("courses", 0.0)
	carved = mat("stone")
	carved.set_shader_parameter("wet_y", 0.10)
	carved.set_shader_parameter("courses", 0.0)
	void_mat = mat("stone")
	for key in ["lit_tone", "dark_tone", "moss", "courses", "back_light"]:
		void_mat.set_shader_parameter(key, 0.0)
	_sky()
	_light()
	_land()
	_grass()
	yard = Yard.new()
	yard.world = self
	if phone:
		yard.reach = 0.62
		yard.detail = 0.36
	add_child(yard)
	if plan == "middle":
		_ruin()
		Places.new(self).build()
		_ivy()
		_gates()
	else:
		Planets.new(self).build()
	yard.build()
	_grow()
	broken = Broken.new()
	broken.world = self
	broken.hangs = hangs
	add_child(broken)
	life = Life.new()
	life.world = self
	add_child(life)
	spray = Spray.new()
	spray.world = self
	add_child(spray)
	flock = Flock.new()
	flock.world = self
	add_child(flock)
	sound = Sound.new()
	sound.world = self
	add_child(sound)
	paint("moonlit" if plan == "middle" else plan)
	_apply()
	print("WORLD built in %d ms" % (Time.get_ticks_msec() - t0))

func _shade_pic() -> String:
	return Field.pic("shade", plan)

func _gates() -> void: # the rings that lead to the other worlds
	Gate.define(self)
	for row in Map.GATES[plan]:
		var there: String = row[2]
		var six := PackedColorArray()
		for c in PALETTES["moonlit" if there == "middle" else there]["pal"]:
			six.append(Color(c))
		var seen: Dictionary = {"pal2": six}
		if there == "middle":
			seen.merge({"disc_way": Vector3(-0.250, 0.292, -0.923).normalized(), "disc": 0.150, "kind": 0, "city": load("res://world_lab/art/city_mid.png"), "city_back": load("res://world_lab/art/city_far.png")})
		else:
			var l: Dictionary = Planets.LOOKS[there]
			seen.merge({"disc_way": (l["moon"] as Vector3).normalized(), "disc": l["size"], "kind": l["kind"], "air_way": l["air"], "city": load("res://world_lab/art/city_%s.png" % l["rings"][1][0]), "city_back": load("res://world_lab/art/city_%s.png" % l["rings"][0][0])})
		var g: Node3D = Gate.new(self, row, seen)
		add_child(g)
		gates.append(g)

# Only one of the worlds is awake. The others are neither drawn nor worked out.
func wake(on: bool) -> void:
	visible = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	for w in waves:
		w.still()

var _painted: String = "moonlit"

func colours() -> Array: # the six colours it is printed in now, ink to paper
	return PALETTES[_painted]["pal"]


# A studio fighter brings his own weather: other colours for the same country, and a sky of his own ("" = as it always is).
const SKIES: Dictionary = {"storm": {}, "ember": {"high": Color("#060506"), "low": Color("#1a1312"), "shade": Color("#0f0c0c"), "cloud": Color("#241d1c"), "bright": Color("#5a4238")}}
var _usual: String = ""
var _dome: MeshInstance3D = null
var _storm: ShaderMaterial = null
func mood(what: String) -> void:
	if plan != "middle" or what == "" and _usual == "":
		return
	if what == "":
		_dome.material_override = sky_mat
		paint(_usual)
		_usual = ""
		return
	if _storm == null:
		_storm = ShaderMaterial.new()
		_storm.shader = load("res://studio/sky_storm.gdshader")
		_storm.set_shader_parameter("noise_tex", load("res://world_lab/noise.png"))
		_storm.set_shader_parameter("clouds", load("res://studio/art/clouds.png"))
		_meadow_clock.append(_storm)
	for k in ["high", "low", "shade", "cloud", "bright"]:
		_storm.set_shader_parameter(k, SKIES[what].get(k)) # null = as the shader has it
	if _usual == "":
		_usual = _painted
	_dome.material_override = _storm
	paint(what)


func repaint() -> void: # something new has come in
	paint(_painted)
	_apply()

func paint(what: String) -> void:
	_painted = what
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
	var usual: Array = PALETTES[_painted]["pal"]
	var six := PackedColorArray()
	for i in range(6):
		six.append(Color(usual[i] if i <= [-1, 1, 2, 3, 5][back] else PAGE[i]))
	for m in _mats:
		m.set_shader_parameter("pal", six)
		m.set_shader_parameter("hush", _hush() * float(back) / 4.0) # the page itself stays hard black on paper

func tune(key: String, to: float) -> void:
	look[key] = to
	_apply()

func _hush() -> float: # the Planet of Dark has little between its tones as it is, so it is softened less
	return look["soft"] * (0.6 if plan == "dark" else 1.0)

func _apply() -> void:
	for m in _mats:
		m.set_shader_parameter("mist", look["mist"])
		m.set_shader_parameter("hush", _hush())
	for m in _meadow:
		m.set_shader_parameter("wind", look["wind"])
		m.set_shader_parameter("step_fps", look["wind_fps"] if look["wind_fps"] > 0.5 else 1000.0)
	for g in gates:
		g.glass.set_shader_parameter("hush", look["soft"])
	sheet_mat.set_shader_parameter("mirror", look["water_mirror"])
	sheet_mat.set_shader_parameter("ripples", look["ripples"])
	sky_mat.set_shader_parameter("clouds", look["clouds"])
	line.set_shader_parameter("line_gain", look["lines"])
	for i in range(3):
		_fields[i].visible_instance_count = clampi(int(float(_full[i]) * look["grass"]), 0, _full[i])
		_grass_mats[i].set_shader_parameter("height", 0.74 * look["grass_high"])
	for m in [plant_mat, _plant_far]:
		m.set_shader_parameter("share", look["plants"])
	_line_far_gain()
	sun.shadow_enabled = look["shadows"] > 0.5 and not phone
	sun.visible = not phone
	RenderingServer.directional_shadow_atlas_set_size(4096 if look["shadows"] > 1.5 else (1024 if phone else 2048), true)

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

# Something meets a wall: grains and stones fall out of it, and what was hard enough leaves a wound of cracks there.
func chip(at: Vector3, normal: Vector3, strength: float, way: Vector3 = Vector3.ZERO) -> void:
	broken.chipped(at, normal, strength, way)
	if strength < 0.45:
		return
	sound.crumble(at, 0.35 * strength)
	_wounds[_wound_next] = Vector4(at.x, at.y, at.z, 0.9 + 2.2 * strength)
	_wound_next = (_wound_next + 1) % _wounds.size()
	_tell_wounds()

func _tell_wounds() -> void:
	var on: int = 0
	for i in range(_wounds.size()):
		if _wounds[i].w > 0.0:
			on = i + 1
	for m in _lamp_mats:
		if m.shader.resource_path.ends_with("stone.gdshader"):
			m.set_shader_parameter("wounds_on", on)
			m.set_shader_parameter("wounds", _wounds)

# A pillar that fell throws no shade any more (only where it is worked out beforehand); null = all of them stand again.
func unshade(s: Dictionary) -> void:
	if shade == null:
		return
	if s.is_empty():
		if _shade_now != null:
			_shade_now = null
			shade.update(_shade_all)
		return
	if _shade_now == null:
		_shade_now = _shade_all.duplicate()
	var foot: Vector3 = s["at"]
	var away: Vector2 = -Vector2(light_way.x, light_way.z) / light_way.y
	var steps: int = int(float(s["high"]) * 2.0)
	for k in range(4, steps + 5): # from the stump on, along its shadow
		var p: Vector2 = (Vector2(foot.x, foot.z) + away * 0.5 * float(k) + Vector2(512.0, 512.0)) * 2.0
		var r: int = int(ceilf(float(s["r"]) * 2.0)) + 1
		_shade_now.fill_rect(Rect2i(int(p.x) - r, int(p.y) - r, r * 2 + 1, r * 2 + 1).intersection(Rect2i(0, 0, 2048, 2048)), Color(0, 1, 0))
	shade.update(_shade_now)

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
	_wounds.fill(Vector4.ZERO)
	_tell_wounds()
	field.heal()
	broken.clear()
	for i in range(10):
		_hows[i] = Vector4.ZERO
	ground_torn.emit()
	_pools.clear()
	_holes.fill(Vector4.ZERO)
	for n in _pool_nodes:
		n.visible = false
	sheet_mat.set_shader_parameter("holes", _holes)
	sound.clear()

func solid(d: Dictionary) -> void:
	solids.append(d)
	var k := Vector2i(floori(d["at"].x / 16.0), floori(d["at"].z / 16.0))
	if not _by_place.has(k):
		_by_place[k] = PackedInt32Array()
	_by_place[k].append(solids.size() - 1)

# The numbers of the pillars and graves within r of this spot (and a few more).
func solids_near(p: Vector3, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for j in range(floori((p.z - r) / 16.0), floori((p.z + r) / 16.0) + 1):
		for i in range(floori((p.x - r) / 16.0), floori((p.x + r) / 16.0) + 1):
			if _by_place.has(Vector2i(i, j)):
				out.append_array(_by_place[Vector2i(i, j)])
	return out

# Does a wall, a statue or a pillar stand on this spot?
func built_on(p: Vector3, room: float = 0.5) -> bool:
	for b in bodies:
		var t: Transform3D = b["t"]
		if absf(t.origin.x - p.x) + absf(t.origin.z - p.z) < 90.0:
			var at: Vector3 = t.orthonormalized().affine_inverse() * (Vector3(p.x, t.origin.y, p.z))
			var half: Vector3 = b["box"] * 0.5 + Vector3.ONE * room
			if absf(at.x) < half.x and absf(at.z) < half.z:
				return true
	for i in solids_near(p, 3.0 + room):
		if not solids[i].get("gone", false) and Vector2(solids[i]["at"].x - p.x, solids[i]["at"].z - p.z).length() < float(solids[i]["r"]) + room:
			return true
	return false

# A free, dry spot in high grass: from here on in steps (for films and tests).
func meadow_spot(from: Vector3, way: Vector3, room: float) -> Vector3:
	var at: Vector3 = from
	for i in range(80):
		if field.at(at.x, at.z, 1) > 0.75 and field.at(at.x, at.z) > 0.03 and field.at(at.x, at.z, 2) < 0.1 and not built_on(at, room):
			break
		at += way
	at.y = field.at(at.x, at.z)
	return at

func hang(id: int, t: Transform3D, way: Array, on: Array) -> void: # a rib that rests on these solids
	var pts: Array = []
	for p in way:
		pts.append(t * (p as Vector3))
	hangs.append({"id": id, "on": on, "way": pts})

# broken.gd: a crater was torn open. The ground is full of water here: it seeps in from the deepest place.
func seep(at: Vector3, r: float) -> void:
	var deep: float = field.at(at.x, at.z)
	if deep > WATER_Y:
		return
	var slot: int = _pools.size() % 6
	_pools.append({"slot": slot, "from": deep, "t": 0.0})
	_holes[slot] = Vector4(at.x, at.z, r * 1.3, deep)
	sheet_mat.set_shader_parameter("holes", _holes)
	(_pool_nodes[slot].mesh as PlaneMesh).size = Vector2.ONE * r * 2.6
	_pool_nodes[slot].position = Vector3(at.x, deep, at.z)
	_pool_nodes[slot].visible = sheet_node.visible

func _blow(a: Vector2, b: Vector2, r: float, strength: float, kind: float) -> void:
	_lines[_next] = Vector4(a.x, a.y, b.x, b.y)
	if waves.size() > 0 and (wet(a) or wet(b)):
		_splashes.append([a, b, clampf(r * 0.16, 0.5, 6.0) if kind < 0.5 else 0.7, clampf(strength, 0.2, 1.6), 0.0])
		if kind < 0.5 and strength > 0.3 and spray != null:
			spray.burst(Vector3(a.x, 0.0, a.y), clampf(strength * (0.6 + r * 0.06), 0.3, 3.0))
	_hows[_next] = Vector4(0.0, r, strength, kind)
	_next = (_next + 1) % 10

func step(delta: float) -> void:
	clock += delta
	for i in range(10):
		if _hows[i].z > 0.0:
			_hows[i].x += delta
	var felt: int = 0
	var walk: int = 0
	for i in range(10):
		if _hows[i].z > 0.0 and _hows[i].x < 2.6:
			felt = i + 1
	for i in range(4):
		if _feet[i].w > 0.0:
			walk = i + 1
	for m in _meadow:
		m.set_shader_parameter("clock", clock)
		m.set_shader_parameter("blows", felt)
		m.set_shader_parameter("walkers", walk)
		if felt > 0:
			m.set_shader_parameter("blow_line", _lines)
			m.set_shader_parameter("blow_how", _hows)
		if walk > 0:
			m.set_shader_parameter("feet", _feet)
	for g in gates:
		g.step(delta)
	_turn_page(delta)
	_light_lamps()
	_seep(delta)
	for m in _meadow_clock:
		m.set_shader_parameter("clock", clock)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		travel(cam.global_position)
	broken.step(delta)
	_wade(delta)
	life.step(delta)
	flock.step(delta)
	spray.step(delta)
	sound.step(delta)

# --- the water -----------------------------------------------------------------------------------------------------------------------------------------

# How high the water stands here at most (m); far below everything where there is none.
func water_at(p: Vector3) -> float:
	return WATER_Y + 0.05 if field.at(p.x, p.z) < WATER_Y else -99.0

func wet(p: Vector2) -> bool:
	return field.at(p.x, p.y) < WATER_Y - 0.04

# Something falls into the water or comes out of it: reach in metres, strength 1 = a heavy blow.
func splash(at: Vector3, reach: float, strength: float) -> void:
	var p := Vector2(at.x, at.z)
	if wet(p):
		_splashes.append([p, p, reach, strength, 0.0])

var waves: Array = []                    # the fine water round the lens and the wide one (ripples.gd)
var _splashes: Array[Array] = []         # from, to, reach, strength, age
var _waded: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]

func _wade(delta: float) -> void:
	for i in range(4):
		var f: Vector4 = _feet[i]
		var at := Vector3(f.x, f.y, f.z)
		if f.w <= 0.0 or f.y > 0.05 or not wet(Vector2(f.x, f.z)):
			_waded[i] = at if f.w > 0.0 else Vector3.INF
			continue
		var last: Vector3 = _waded[i]
		_waded[i] = at
		if last == Vector3.INF or last.distance_to(at) > 6.0:
			continue
		if last.y > 0.05 and at.y <= 0.05: # he came down into it
			_splashes.append([Vector2(at.x, at.z), Vector2(at.x, at.z), 0.55, 0.55, 0.0])
			spray.burst(at, 0.4)
		var fast: float = minf(last.distance_to(at) / maxf(delta, 0.001), 26.0)
		if fast > 0.25:
			waves[0].drop(Vector2(last.x, last.z), Vector2(at.x, at.z), 0.40, 16.0 + 7.0 * fast, 0.35 * maxf(fast - 1.5, 0.0))
		else: # he breathes: a ring now and then
			waves[0].drop(Vector2(at.x, at.z), Vector2(at.x, at.z), 0.36, 14.0 * maxf(sin(clock * 2.6 + float(i)) - 0.4, 0.0), 0.0)
	for k in range(_splashes.size() - 1, -1, -1):
		var s: Array = _splashes[k]
		var push: float = 130.0 * float(s[3]) * (1.0 - float(s[4]) / 0.12)
		waves[0].drop(s[0], s[1], s[2], push, 5.5 * float(s[3]))
		if float(s[2]) > 2.0:
			waves[1].drop(s[0], s[1], float(s[2]) * 1.6, push * 0.35, 6.0 * float(s[3]))
		s[4] = float(s[4]) + delta
		if s[4] >= 0.12:
			_splashes.remove_at(k)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		waves[0].step(delta, cam.global_position - cam.global_basis.z * Vector3(12, 0, 12))
		waves[1].step(delta, cam.global_position)
	_tell_waves()

func _tell_waves() -> void:
	for m in _seas:
		m.set_shader_parameter("rip_tex", waves[0].texture())
		m.set_shader_parameter("rip_at", waves[0].window())
		m.set_shader_parameter("tide_tex", waves[1].texture())
		m.set_shader_parameter("tide_at", waves[1].window())

func _seep(delta: float) -> void:
	var moved: bool = false
	for p in _pools:
		if p["t"] < 9.0:
			p["t"] += delta
			moved = true
			var k: float = clampf((float(p["t"]) - 0.8) / 8.0, 0.0, 1.0)
			_holes[p["slot"]].w = lerpf(p["from"], WATER_Y - 0.002, 1.0 - (1.0 - k) * (1.0 - k))
			_pool_nodes[p["slot"]].position.y = _holes[p["slot"]].w
			if p["t"] >= 9.0:
				_holes[p["slot"]] = Vector4.ZERO
				_pool_nodes[p["slot"]].visible = false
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
	_dome = dome
	_meadow_clock.append(m)
	# The three pictures were taken from the nave. Hung three to five times as far out as they were drawn they look the same from there, and are three to five
	# times as large: what was a cathedral is a mountain, and it hardly moves when one walks a kilometre.
	var rings: Array = [["far", 3000.0, 0.68, 2.85, 0.13], ["mid", 1650.0, 0.50, 2.55, 0.11], ["near", 1010.0, 0.38, 2.35, 0.055]]
	if plan != "middle":
		var l: Dictionary = Planets.LOOKS[plan]
		rings = l["rings"]
		m.set_shader_parameter("moon_b", (l["home"] as Vector3).normalized())
		m.set_shader_parameter("size_a", l["size"])
		m.set_shader_parameter("size_b", 0.085)
		m.set_shader_parameter("kind", l["kind"])
		m.set_shader_parameter("air_way", l["air"])
		m.set_shader_parameter("home", PackedColorArray([Color("#0c2429"), Color("#4f8f88"), Color("#a9cfbd")]))
		look["clouds"] = l["clouds"]
	for r in rings:
		var sort: String = (r[0] as String).get_slice("_", (r[0] as String).get_slice_count("_") - 1)
		var c: ShaderMaterial = mat("city")
		c.set_shader_parameter("city", load("res://world_lab/art/city_%s.png" % r[0]))
		c.set_shader_parameter("haze", r[2])
		c.set_shader_parameter("haze_tone", r[3])
		c.set_shader_parameter("foot", r[4])
		if phone:
			c.render_priority = {"far": 5, "mid": 4, "near": 3}[sort]
		c.set_shader_parameter("order", {"far": 1.0, "mid": 2.0, "near": 3.0}[sort])
		_meadow_clock.append(c)
		var ring: MeshInstance3D = _plain(_ring_mesh(Tops.TOPS[r[0]]), c, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(r[1])), Vector3(0, 2.0, 0)))
		ring.name = "City_%s" % r[0]
		ring.extra_cull_margin = 9000.0

func _ring_mesh(tops: String) -> ArrayMesh: # only as high as something is drawn there
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	@warning_ignore("integer_division")
	var tall: int = tops.length() / 2
	for i in range(tall + 1):
		var a: float = TAU * float(i) / float(tall)
		var high: int = maxi(tops.substr(i % tall * 2, 2).hex_to_int(), tops.substr((i + tall - 1) % tall * 2, 2).hex_to_int())
		for y in [-0.045, -0.045 + 0.805 * float(high) / 255.0]:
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
	ground = _plain(_net(), mat("ground", true))
	ground.name = "Ground"
	ground.custom_aabb = AABB(Vector3(-1100, -320, -1100), Vector3(2200, 388, 2200))
	var w: ShaderMaterial = mat("water", true)
	w.set_shader_parameter("moon_way", moon_way)
	if phone:
		for near in ["near", "mid"]:
			w.set_shader_parameter("city_" + near, load("res://world_lab/art/city_%s.png" % (near if plan == "middle" else plan + "_mid")))
	sheet_mat = w
	var water: MeshInstance3D = _plain(_net(true), w, Transform3D(Basis.IDENTITY, Vector3(0, WATER_Y, 0)))
	water.name = "Water"
	water.custom_aabb = AABB(Vector3(-4600, -320, -4600), Vector3(9200, 328, 9200))
	for i in range(2):
		var r := Ripples.new([48.0, 384.0][i], [3.2, 10.0][i], [0.50, 0.22][i], [2.6, 7.0][i])
		r.name = ["Ripples", "Tide"][i]
		add_child(r)
		r.land(field.tex, Field.SPAN, shade if shade != null else ImageTexture.create_from_image(load(_shade_pic()) as Image) if ResourceLoader.exists(_shade_pic()) else null)
		waves.append(r)
	_tell_waves()
	sheet_node = water
	for i in range(6): # the water of a fresh crater lies lower than all the other water until the hole is full
		var pool: MeshInstance3D = _plain(PlaneMesh.new(), w)
		pool.visible = false
		_pool_nodes.append(pool)

# The net the ground is drawn on: rings of squares, each ring twice as coarse as the one inside it. It travels with the lens in steps of 8 m. UV = the way to
# the two neighbours a seam point lies between, UV2 = half the size of its squares.
static var _nets: Dictionary = {}

func _net(wide: bool = false) -> ArrayMesh: # wide = with one great square round it, to the horizon
	var key := Vector2i(int(wide), int(phone))
	if not _nets.has(key):
		_nets[key] = _weave(wide)
	return _nets[key]

func _weave(wide: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var half: int = 32 if phone else 64           # squares from the middle to the rim of a ring
	var size: float = 1.0 if phone else 0.5
	for ring in range(6 if phone else 6):
		var row: int = half * 2 + 1
		var from: int = v.size()
		for j in range(-half, half + 1):
			for i in range(-half, half + 1):
				v.append(Vector3(float(i), 0.0, float(j)) * size)
				var seam := Vector2.ZERO
				if absi(i) == half and posmod(j, 2) == 1:
					seam = Vector2(0.0, size)
				elif absi(j) == half and posmod(i, 2) == 1:
					seam = Vector2(size, 0.0)
				uv.append(seam)
				uv2.append(Vector2(size * 0.5, 0.0))
		for j in range(row - 1):
			for i in range(row - 1):
				@warning_ignore("integer_division")
				if ring > 0 and i >= half / 2 and i < half / 2 * 3 and j >= half / 2 and j < half / 2 * 3:
					continue
				var k: int = from + j * row + i
				idx.append_array([k, k + 1, k + row, k + 1, k + row + 1, k + row])
		size *= 2.0
	if wide:
		var from: int = v.size()
		var rim: float = float(half) * size * 0.5
		for r in [rim, 4500.0]:
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				v.append(Vector3(c.x * r, 0.0, c.y * r))
				uv.append(Vector2.ZERO)
				uv2.append(Vector2(size, 0.0))
		for i in range(4):
			var k: int = (i + 1) % 4
			idx.append_array([from + i, from + 4 + i, from + k, from + k, from + 4 + i, from + 4 + k])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# --- what travels with the lens -------------------------------------------------------------------------------------------------------------------------
# Grass and plants are not planted all over the country: a few hundred squares go along with whoever looks and are laid down again in front of him. What
# grows in a square is read from the land by the shaders, so the same spot always carries the same meadow.
class Carpet extends RefCounted:
	var nodes: Array[MultiMeshInstance3D] = []
	var plain: Array[MeshInstance3D] = []
	var side: float
	var half: int          # squares to each side
	var spec: Dictionary
	var at := Vector2i(99999, 0)
	var held: Dictionary = {}

var _carpets: Array[Carpet] = []
var _mixes: Array[Array] = []     # plants: [meadow, water, red] near, the same far

func _grass() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var rings: Array = Meadow.LIGHT_RINGS if phone else Meadow.RINGS
	for r in range(3):
		var spec: Dictionary = rings[r]
		_fields.append(Meadow.field(spec, rng))
		_full.append(_fields[r].instance_count)
		var m: ShaderMaterial = mat("grass", true)
		for kv in [["far_from", "from"], ["far_to", "to"], ["near_from", "in0"], ["near_to", "in1"], ["blade_w", "w"]]:
			m.set_shader_parameter(kv[0], spec[kv[1]])
		if r > 0:
			m.set_shader_parameter("edge_ink", 0.0 if r == 2 else 0.8)
		if r == 2:
			ground.material_override.set_shader_parameter("grass_from", float(spec["from"]) - 14.0)
			ground.material_override.set_shader_parameter("grass_to", float(spec["to"]) - 6.0)
		_grass_mats.append(m)
		var c := Carpet.new()
		c.side = spec["cell"]
		c.spec = spec
		c.half = ceili((float(spec["to"]) + c.side * 0.5) / c.side)
		for i in range((c.half * 2 + 1) * (c.half * 2 + 1)):
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = _fields[r]
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			c.nodes.append(mi)
		_carpets.append(c)

var _grass_mats: Array[ShaderMaterial] = []

func travel(lens: Vector3, all: bool = false) -> void:
	if field.follow(lens):
		for m in _meadow:
			m.set_shader_parameter("scar_at", field.scar_mid)
	ground.position = Vector3(roundf(lens.x / 8.0) * 8.0, 0.0, roundf(lens.z / 8.0) * 8.0)
	sheet_node.position = Vector3(ground.position.x, WATER_Y, ground.position.z)
	for c in _carpets:
		_lay(c, lens)
	yard.follow(lens, all)

func _lay(c: Carpet, lens: Vector3) -> void:
	var mid := Vector2i(floori(lens.x / c.side + 0.5), floori(lens.z / c.side + 0.5))
	if mid == c.at:
		return
	c.at = mid
	var n: int = c.half * 2 + 1
	var most: float = float(c.spec["to"]) + c.side * 1.42
	var least: float = float(c.spec["in0"]) - c.side * 1.42
	for j in range(mid.y - c.half, mid.y + c.half + 1):
		for i in range(mid.x - c.half, mid.x + c.half + 1):
			var slot: int = posmod(j, n) * n + posmod(i, n)
			@warning_ignore("incompatible_ternary")
			var node: GeometryInstance3D = c.nodes[slot] if c.plain.is_empty() else c.plain[slot]
			var key := Vector2i(i, j)
			if c.held.get(slot) != key:
				c.held[slot] = key
				_dress(c, node, key)
			var d: float = Vector2(float(i - mid.x), float(j - mid.y)).length() * c.side
			node.visible = node.get_meta("grows", false) and d < most and d > least

func _dress(c: Carpet, node: GeometryInstance3D, key: Vector2i) -> void: # a square is laid on new ground
	var low: float = 99.0
	var high: float = -99.0
	var grass: float = 0.0
	var red: float = 0.0
	var parts: int = int(c.side / Map.CELL)
	for q in range(parts + 1 if parts > 1 else 1):
		for p in range(parts + 1 if parts > 1 else 1):
			var s: Vector4 = field.cell(floori((float(key.x) - 0.5) * c.side / Map.CELL + float(p)), floori((float(key.y) - 0.5) * c.side / Map.CELL + float(q)))
			if parts == 1: # a square of 8 m round a whole number of eights lies on four of the summary's
				for o in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var s2: Vector4 = field.cell(key.x - 1 + o.x, key.y - 1 + o.y)
					s = Vector4(minf(s.x, s2.x), maxf(s.y, s2.y), maxf(s.z, s2.z), maxf(s.w, s2.w))
			low = minf(low, s.x)
			high = maxf(high, s.y)
			grass = maxf(grass, s.z)
			red = maxf(red, s.w)
	node.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 * float(posmod(key.x * 7 + key.y * 3, 4))), Vector3(float(key.x), 0.0, float(key.y)) * c.side)
	node.custom_aabb = AABB(Vector3(-c.side * 0.5 - 1.0, low - 1.5, -c.side * 0.5 - 1.0), Vector3(c.side + 2.0, high - low + 4.5, c.side + 2.0))
	if c.plain.is_empty():
		node.set_meta("grows", grass > 0.06)
	else:
		var mix: int = 2 if red > 0.3 else (1 if low < -0.08 and high < 0.25 else 0)
		node.set_meta("grows", high > -0.38 and (grass > 0.06 or low > -0.6))
		(node as MeshInstance3D).mesh = _mixes[int(c.spec["far"])][mix]

# The nave: two rows of pillars that run into the water, ribs between them, some whole, some broken off in the air; the side walls with their windows;
# the bell that fell; the guard on the hill; graves.
func _ruin() -> void:
	const X: float = 13.0
	var high: float = 17.0
	yard.define("nave_pier", kit.pier(high, 1.05, false), kit.far_pier(high, 1.05), "small")
	for i in range(3):
		var h: float = [3.2, 6.5, 10.5][i]
		yard.define("nave_stump%d" % i, kit.pier(h, 1.05, true), kit.far_stump(h, 1.05), "small")
	var row: Array = [[-1, 30, 9], [1, 30, 1], [-1, 20, 9], [1, 20, 9], [-1, 10, 9], [1, 10, 2], [-1, 0, 9], [1, 0, 9], [-1, -10, 9], [1, -10, 9], [-1, -20, 0], [1, -20, 9], [-1, -30, 1], [1, -30, 9], [-1, -40, 1], [1, -40, 1], [-1, -50, 2], [1, -50, 9]]
	for p in row:
		var at := Vector3(float(p[0]) * X, 0.0, float(p[1]))
		at.y = minf(0.0, field.at(at.x, at.z)) - 0.1
		var t := Transform3D(Basis(Vector3.UP, kit.rng.randf() * 0.4), at)
		var stands: bool = p[2] == 9
		solid({"at": at, "r": 1.6, "high": high if stands else [3.2, 6.5, 10.5][p[2]], "id": yard.put("nave_pier" if stands else "nave_stump%d" % p[2], t), "swap": "nave_stump%d" % (kit.rng.randi() % 2) if stands else "", "kind": "pier"})
	# across the nave and along the arcades
	for i in range(4):
		var until: float = [0.55, 0.30, 0.78, 1.0][i]
		yard.define("nave_rib%d" % i, kit.rib(X * 2.0, 17.0, until, 1.25), kit.far_rib(X * 2.0, 17.0, until, 1.25), "small")
	yard.define("nave_arch", kit.rib(10.0, 6.5, 1.0, 1.0), kit.far_rib(10.0, 6.5, 1.0, 1.0), "small")
	for a in [[-10, -1, 9], [-10, 1, 9], [-30, 1, 1], [0, -1, 1], [0, 1, 2], [20, -1, 0], [20, 1, 1], [-20, 1, 0], [-50, 1, 1], [30, -1, 1]]:
		var s: float = float(a[1])
		var b := Basis.IDENTITY if s < 0.0 else Basis(Vector3.UP, PI)
		var rt := Transform3D(b, Vector3(s * X, high - 0.1, float(a[0])))
		_hang(yard.put("nave_rib%d" % (3 if a[2] == 9 else a[2]), rt), rt, Kit.rib_way(X * 2.0, 17.0, 1.0 if a[2] == 9 else [0.55, 0.30, 0.78][a[2]], 9), [Vector3(s * X, 0, float(a[0])), Vector3((-s if a[2] == 9 else s) * X, 0, float(a[0]))])
	for a in [[-1, 20], [-1, 10], [1, 0], [-1, 0], [1, -10], [1, -20]]: # from this pillar to the next one back
		var z0: float = float(a[1])
		for s in [1.0, -1.0]:
			var from: float = z0 if s > 0.0 else z0 - 10.0
			var rt := Transform3D(Basis(Vector3.UP, PI * 0.5 * s), Vector3(float(a[0]) * X, high - 0.1, from))
			_hang(yard.put("nave_arch", rt), rt, Kit.rib_way(10.0, 6.5, 1.0, 4), [Vector3(float(a[0]) * X, 0, z0), Vector3(float(a[0]) * X, 0, z0 - 10.0)])
	# side walls
	yard.define("nave_window", kit.bay(10.0, 19.0, 1.5, 4.6, 2.6, 7.0, 5.2, 3), kit.far_bay(10.0, 19.0, 1.5, 4.6, 2.6, 7.0, 5.2, 3), "small")
	yard.define("nave_low", kit.bay(10.0, 13.0, 1.5, 4.6, 2.6, 5.4, 3.6, 1), kit.far_bay(10.0, 13.0, 1.5, 4.6, 2.6, 5.4, 3.6), "small")
	for a in [[-1, 25, 0], [-1, 15, 1], [-1, -5, 1], [-1, -15, 0], [-1, -35, 0], [1, 15, 1], [1, 5, 0], [1, -25, 1], [1, -45, 0], [1, -15, 0]]:
		var at := Vector3(float(a[0]) * 25.5, 0.0, float(a[1]))
		at.y = minf(field.at(at.x, at.z), 0.0) - 0.4
		yard.put("nave_window" if a[2] == 0 else "nave_low", Transform3D(Basis(Vector3.UP, PI * 0.5), at))
		var tall_wall: float = 19.0 if a[2] == 0 else 13.0
		bodies.append({"t": Transform3D(Basis.IDENTITY, at + Vector3.UP * tall_wall * 0.5), "box": Vector3(1.6, tall_wall, 10.0), "of": ["nave_window" if a[2] == 0 else "nave_low"], "of_at": [Transform3D(Basis(Vector3.UP, PI * 0.5), at)]})
	yard.define("nave_pin", kit.pinnacle(9.0, 1.7), kit.far_pinnacle(9.0, 1.7), "small")
	yard.define("nave_butt", _buttress(), _far_buttress(), "small")
	for a in [[-1, 30], [-1, 20], [-1, 10], [-1, 0], [-1, -10], [-1, -20], [-1, -30], [-1, -40], [1, 20], [1, 10], [1, 0], [1, -10], [1, -20], [1, -30], [1, -40], [1, -50]]:
		var at := Vector3(float(a[0]) * 26.6, 0.0, float(a[1]))
		at.y = minf(field.at(at.x, at.z), 0.0) - 0.4
		var tall: float = kit.rng.randf_range(0.7, 1.05)
		yard.put("nave_butt", Transform3D(Basis(Vector3.UP, 0.0 if a[0] > 0 else PI).scaled_local(Vector3(1, tall, 1)), at))
		if tall > 0.86:
			yard.put("nave_pin", Transform3D(Basis.IDENTITY, at + Vector3(0, 18.6 * tall, 0)))
	# the bell
	var bell_at := Transform3D(Basis(Vector3.UP, 0.42) * Basis(Vector3(0, 0, 1), 0.10) * Basis(Vector3.RIGHT, -1.08) * Basis(Vector3.UP, 1.1), Vector3(-1.5, 2.2, -56.0)) # its mouth toward the fight
	for i in range(5):
		var a: float = PI * (0.34 + 0.08 * float(i))
		var lip: Vector3 = Basis(Vector3.UP, 0.42) * Basis(Vector3(0, 0, 1), 0.10) * Basis(Vector3.RIGHT, -1.08) * Vector3(cos(a) * 9.15, 0.6, sin(a) * -9.15)
		var other: Vector3 = Basis(Vector3.UP, 0.42) * Basis(Vector3(0, 0, 1), 0.10) * Basis(Vector3.RIGHT, -1.08) * Vector3(cos(a) * 9.15, 0.6, sin(a) * 9.15)
		bell_top.append(bell_at.origin + (lip if lip.y > other.y else other) + Vector3.UP * 0.1)
	bell(9.0, bell_at)
	var worn: ShaderMaterial = mat("stone") # its lip and its tongue, rubbed pale: that is what makes the black mouth a bell from afar
	for kv in [["lit_tone", 4.6], ["dark_tone", 2.5], ["moss", 0.0], ["wet_y", 0.25], ["courses", 0.0], ["back_light", 0.0]]:
		worn.set_shader_parameter(kv[0], kv[1])
	var mouth: Ink = kit.bell_mouth(9.0, bell_at.basis.inverse() * Vector3.DOWN)
	yard.define("bell_mouth", mouth, mouth, "big", worn)
	yard.put("bell_mouth", bell_at)
	yard.define("link", kit.link(3.4, 1.9, 0.52), kit.far_link(3.4, 1.9, 0.52), "small", iron)
	var links: Array = []
	for c in [[bell_at * Vector3(0, 13.4, 0), Places.belfry_eye(self), 9.0], [bell_top[0] + Vector3(0.6, -0.6, -0.8), Vector3(16, 0.4, -34), 1.2]]:
		_chain(links, c[0], c[1], c[2])
	for t in links:
		yard.put("link", t)
	# the rest of the bell's chain came down in the grass: two long pieces of it, half sunk. (The chain that ends the country lies far out: places.gd)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for run in [[Vector2(30.0, -20.0), Vector2(40.0, 26.0), 7.0], [Vector2(-34.0, 28.0), Vector2(-12.0, 44.0), -4.0]]:
		var from: Vector2 = run[0]
		var to: Vector2 = run[1]
		var many_n: int = int(from.distance_to(to) * 1.12 / 2.36)
		var last := from
		for i in range(1, many_n + 1):
			var k: float = float(i) / float(many_n)
			var p: Vector2 = from.lerp(to, k) + (to - from).normalized().orthogonal() * sin(k * PI * 1.6) * float(run[2])
			var way := Vector3(p.x - last.x, field.at(p.x, p.y) - field.at(last.x, last.y), p.y - last.y)
			var along: Vector3 = (way.normalized() + Vector3(dice.randf_range(-0.06, 0.06), dice.randf_range(-0.05, 0.05), dice.randf_range(-0.06, 0.06))).normalized()
			var flat: Vector3 = along.cross(Vector3.UP).normalized().rotated(along, (0.0 if i % 2 == 0 else 1.25) + dice.randf_range(-0.22, 0.22))
			var mid: Vector2 = (p + last) * 0.5
			yard.put("link", Transform3D(Basis(flat, along, flat.cross(along)), Vector3(mid.x, field.at(mid.x, mid.y) + (0.40 if i % 2 == 0 else 0.46) + dice.randf_range(-0.10, 0.06), mid.y)))
			last = p
	# the guard on the hill behind the fighters, and two smaller ones at the shore
	var guard: Array = kit.figure(24.0, true)
	yard.define("nave_guard", guard[0], kit.figure(24.0, true, 18)[0], "big", carved)
	yard.define("nave_hood", guard[1], guard[1], "big", void_mat, false)
	for f in [[Vector3(-7.0, 0, 62.0), PI + 0.1, 1.0], [Vector3(34.0, 0, -31.0), -0.75, 0.36], [Vector3(-36.0, 0, -22.0), 0.8, 0.36]]:
		var at: Vector3 = f[0]
		at.y = field.at(at.x, at.z) - 0.5
		var t := Transform3D(Basis(Vector3.UP, f[1]).scaled_local(Vector3.ONE * float(f[2])), at)
		yard.put("nave_guard", t)
		yard.put("nave_hood", t)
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
		yard.define("nave_grave%d" % k, kit.grave(k), null, "tiny", carved)
		for t in kinds[k]:
			solid({"at": t.origin, "r": 0.8, "high": 2.4 + maxf(t.origin.y, 0.0), "id": yard.put("nave_grave%d" % k, t), "swap": "", "kind": "grave"})
	# fallen blocks that were there before
	for k in range(4):
		yard.define("nave_rock%d" % k, kit.rock(Vector3(1.0, 0.7, 0.8)), null, "tiny", carved)
		for i in range(26):
			var side: float = -1.0 if kit.rng.randf() < 0.5 else 1.0
			var at := Vector3(side * (kit.rng.randf_range(9.0, 30.0)), 0.0, kit.rng.randf_range(-46.0, 40.0))
			at.y = field.at(at.x, at.z)
			var s: float = pow(kit.rng.randf(), 2.0) * 2.0 + 0.35
			yard.put("nave_rock%d" % k, Transform3D(Basis.from_euler(Vector3(kit.rng.randf() * 0.7, kit.rng.randf() * TAU, kit.rng.randf() * 0.7)).scaled_local(Vector3.ONE * s), at + Vector3.UP * 0.18 * s))
	# dead trees, black against the mist
	for dead in [[Vector3(-19.5, 0, 4.5), 11.0], [Vector3(31.0, 0, -8.0), 15.0], [Vector3(19.0, 0, 27.0), 13.0], [Vector3(-33.0, 0, 33.0), 16.0], [Vector3(-41.0, 0, -12.0), 14.0]]:
		var at: Vector3 = dead[0]
		at.y = field.at(at.x, at.z)
		yard.define("nave_tree%d" % int(dead[1]), kit.tree(dead[1]), kit.tree(dead[1], 2), "small", void_mat)
		yard.put("nave_tree%d" % int(dead[1]), Transform3D(Basis(Vector3.UP, kit.rng.randf() * TAU), at))
		trees.append(at + Vector3.UP * float(dead[1]) * 0.55)

var bell_top: Array[Vector3] = []        # its upper lip, where crows sit
var trees: Array[Vector3] = []
var hangs: Array[Dictionary] = []

func _hang(id: int, t: Transform3D, way: Array, on: Array) -> void:
	var who: Array = []
	for i in range(solids.size()):
		for o in on:
			if Vector2(solids[i]["at"].x - o.x, solids[i]["at"].z - o.z).length() < 1.0:
				who.append(i)
	hang(id, t, way, who)

# A bell of its own, with everything cast on it and the tongue in it. It is never joined with the stones, because its drawing lies in its own space.
var _bell_mats: Dictionary = {}

func bell(r: float, at: Transform3D, tongue: bool = false) -> Node3D:
	var key: float = snappedf(r, 0.01)
	if not _bell_mats.has(key):
		var m: ShaderMaterial = mat("bell")
		m.set_shader_parameter("r", r)
		_bell_mats[key] = [m, kit.bell(r).commit(), kit.bell_mouth(r, Vector3.ZERO).commit()]
	var set_of: Array = _bell_mats[key]
	var n: Node3D = dressed(set_of[1], at, set_of[0])
	(n.get_child(1) as MeshInstance3D).visibility_range_end = r * (14.0 if phone else 34.0)
	if tongue:
		var t: Node3D = dressed(set_of[2], Transform3D.IDENTITY, iron, n)
		(t.get_child(1) as MeshInstance3D).visibility_range_end = r * 24.0
	return n

func _chain(out: Array, a: Vector3, b: Vector3, sag: float, size: float = 1.0) -> void:
	var n: int = maxi(1, int(a.distance_to(b) * 1.03 / (2.36 * size)))
	for i in range(n):
		var t: float = (float(i) + 0.5) / float(n)
		var p: Vector3 = a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		var go: Vector3 = ((b - a) - Vector3.UP * sag * 4.0 * (1.0 - 2.0 * t)).normalized()
		var side: Vector3 = go.cross(Vector3.UP).normalized()
		var basis_now := Basis(side, go, side.cross(go))
		if i % 2 == 1:
			basis_now = basis_now * Basis(Vector3.UP, PI * 0.5)
		out.append(Transform3D(basis_now.scaled_local(Vector3.ONE * size), p))

func _buttress() -> Ink:
	var m := Ink.new()
	m.slab(Transform3D.IDENTITY, PackedVector2Array([Vector2(3.6, 0), Vector2(3.6, 4.5), Vector2(2.7, 6.0), Vector2(2.7, 10.5), Vector2(1.6, 12.4), Vector2(1.6, 17.2), Vector2(0.9, 18.4), Vector2(-0.7, 18.4), Vector2(-0.7, 0)]), 1.5)
	for s in [[3.75, 4.5, 2.6, 6.2], [2.85, 10.5, 1.5, 12.6]]:
		m.slab(Transform3D.IDENTITY, PackedVector2Array([Vector2(s[0], s[1]), Vector2(s[0], s[1] + 0.35), Vector2(s[2], s[3] + 0.2), Vector2(s[2], s[3] - 0.25)]), 1.75)
	return m

func _far_buttress() -> Ink:
	var m := Ink.new()
	m.slab(Transform3D.IDENTITY, PackedVector2Array([Vector2(3.6, 0), Vector2(3.6, 4.5), Vector2(2.7, 6.0), Vector2(2.7, 10.5), Vector2(1.6, 12.4), Vector2(1.6, 17.2), Vector2(0.9, 18.4), Vector2(-0.7, 18.4), Vector2(-0.7, 0)]), 1.5)
	return m

func _line_far_gain() -> void:
	yard._line_far.set_shader_parameter("line_gain", look["lines"])

func _grow() -> void:
	var p := Plants.new()
	p.rng.seed = 12
	plant_mat = mat("plant", true)
	var thin: float = 0.5 if phone else 1.0
	for far in range(2):
		var pre: String = "far_" if far == 1 or phone else ""
		_mixes.append([
			p.square([[pre + "fern", 2, int(14 * thin)], [pre + "bellflower", 3, int(20 * thin)], [pre + "thistle", 4, int(9 * thin)], [pre + "bramble", 5, int(6 * thin)]], 16.0),
			p.square([[pre + "reed", 1, int(56 * thin)], [pre + "bellflower", 3, int(6 * thin)]], 16.0),
			p.square([[pre + "bellflower", 3, int(64 * thin)], [pre + "fern", 2, int(5 * thin)]], 16.0)])
	for far in range(2):
		var c := Carpet.new()
		c.side = 16.0
		c.spec = {"to": 26.0, "in0": 0.0, "far": 0} if far == 0 else {"to": 45.0 if phone else 84.0, "in0": 26.0, "far": 1}
		c.half = ceili((float(c.spec["to"]) + 8.0) / 16.0)
		var m: ShaderMaterial = plant_mat
		if far == 1:
			m = mat("plant", true)
			_plant_far = m
		m.set_shader_parameter("see_from", c.spec["in0"])
		m.set_shader_parameter("see_to", c.spec["to"])
		for i in range((c.half * 2 + 1) * (c.half * 2 + 1)):
			var mi := MeshInstance3D.new()
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			c.plain.append(mi)
		_carpets.append(c)

var _plant_far: ShaderMaterial = null

func _ivy() -> void: # on three pillars of four
	var p := Plants.new()
	p.rng.seed = 12
	var still: ShaderMaterial = mat("plant", true)
	still.set_shader_parameter("still", 1.0)
	still.set_shader_parameter("see_to", 60.0)
	var dice := RandomNumberGenerator.new()
	dice.seed = 40
	for r in [1.05, 1.25]:
		for i in range(3):
			yard.define_mesh("ivy%d_%d" % [int(r * 100.0), i], p.ivy(r, [3.0, 7.0, 12.0][i]), still, "small")
	for s in solids:
		if s["kind"] == "pier" and dice.randf() < 0.6 and (s["at"] as Vector3).y > -0.3:
			var tall: int = 0 if phone else 2 if float(s["high"]) > 11.0 else (1 if float(s["high"]) > 7.0 else 0)
			s["ivy"] = yard.put("ivy%d_%d" % [105 if Vector2(s["at"].x, s["at"].z).length() < 60.0 else 125, tall], Transform3D(Basis(Vector3.UP, dice.randf() * TAU), s["at"] + Vector3.UP * 1.2))
