extends Node

# Puts the running game into the drowned nave: hides the arena it brought along, stands real walls where the pillars are, and tells the arena what the
# fight does. Nothing in the game's own files is changed; take this node away and the old arena is back after the next region change.
const World := preload("res://world_lab/world.gd")
const Bridge := preload("res://world_lab/bridge.gd")
const Map := preload("res://world_lab/map.gd")
const Boss := preload("res://world_lab/boss.gd")
const RADIUS: float = Map.RADIUS
# The game's pictures that belong to its own arenas. Bodies under them lose their collision too.
const OLD_STAGE: Array[String] = ["AbyssalSpire", "SpireSummitPlatform", "RuinedGreatArchLeft", "RuinedGreatArchRight", "SkySanctumLow", "SkySanctumHigh", "RegionLandmarks"]
const OLD_PICTURES: Array[String] = ["ArenaBatch", "ArenaUserBatch", "ArenaBounds", "TwinMoonPivot", "LightShafts", "A5Fx", "Skyline", "TargetLife", "EastGate", "CuratedProps"]
# What the TARGET finish does to a picture that is already drawn in seven colours: nothing that repaints or blurs it.
const TUNING: Dictionary = {"target_grade": 0.0, "target_haze": 0.0, "target_shafts": 0.0, "target_mirror": 0.0, "target_life": 0.0, "target_beams": 0.0, "target_glow": 0.0, "target_halo": 0.0, "target_grain": 0.0,
	"target_vignette": 0.0, "target_part_0": 0.0, "target_part_1": 0.0, "target_part_2": 0.0, "target_pool": 0.0, "vfx_pillar_debris": false, "target_rush": 0.0, "target_edge": 0.0, "ic2_rim_break": 0.0, "target_dust": 0.0, "cam_show_fpp_ring": false, "a5_motes": 0.0, "a5_sky_paint": 0.0, "fx_blob_shadow_enabled": false, "lut_grading_enabled": false, "tonemap_linear": true, "ic2_skyline": false, "light_cam_follow": 0.45}
const CORNERS: float = 0.22     # how dark the corners of the picture are
const LIGHT_BLOWS: float = 0.30
const FLOOR_M: int = 32          # m, one piece of the floor one can stand on; nine of them lie round him
const LENS_OVER: float = 0.34   # m, the lens stays so far over water and ground
const VOID: float = -60.0      # m, the floor beyond the edge of the country
const DEEPEST: float = -0.85   # m, how far one can wade in
const BLAST: Array[float] = [0.35, 0.62, 0.95, 1.55] # what a missed blast does where it ends, by how long it was held

var phone: bool = OS.has_feature("mobile") # the light way of drawing; play.gd phone=1 asks for it on any machine
var samples: int = -1         # how finely edges are smoothed: -1 as the game has it (4 looks a pixel), 1 = two looks, 0 = none (play.gd samples=1, to measure)
var world: World = null       # the one he is in now
var worlds: Dictionary = {}   # "middle", "light", "dark" -> World
var more: bool = true         # with the two other worlds (play.gd worlds=0: only the living country, it is up sooner)
var crossing: bool = false    # on the way through a gate
var boss: Boss = null         # the dragon, once somebody steps on what it keeps
var fierce: bool = true       # the dragon fights whoever steps on what it keeps (play.gd dragon=0: it only shows itself, as before)
var _lies: float = 0.0        # m his picture is over his body while he lies on a hill
var alone: bool = false       # the usual rival is away: the dragon has you to itself
var studio: Control = null
var player: Node3D = null
var combat: Node = null
var main: Node3D = null
var walls: Node3D = null
var _all_walls: Array[Node3D] = [] # of all worlds; those of the sleeping ones hang on nothing
var place: int = 0            # where the duel is held (map.gd STARTS)
var _due: float = 0.0
var _was: Dictionary = {}     # who -> place at the last picture
var _bridge: Node3D = null
var _casters: Array = []
var _rush: MeshInstance3D = null
var _rush_mat := ShaderMaterial.new()
var _corners := ShaderMaterial.new()
var _warm: int = 30           # pictures in which everything is shown once
var _look: Node = null
var _flying: Dictionary = {}  # number in the game's pool -> {"at", "stage", "wake"}
var _floor: Dictionary = {}   # Vector2i -> CollisionShape3D
var _ground: StaticBody3D = null
var _far_s: float = 0.0       # s, how long the rival has been left behind
var _drops: bool = false
var _run_s: float = 0.0
var _run_at := Vector3.ZERO
var _stuck_s: float = 0.0
var _over: bool = false
var lifted: int = 0           # how often somebody had to be put back on the land
var fallen: int = 0        # how often he went over the edge of the country
var _away: bool = false
var _sunk: float = 0.0        # m, how far the rival's picture stands above or below the height of his body

func move_in(p_studio: Control) -> void:
	studio = p_studio
	player = studio.player
	combat = studio.combat
	main = player.get_parent()
	process_priority = 2000 # after the game has written its light and its sky for this picture
	for plan in (["middle", "light", "dark"] if more else ["middle"]):
		world = World.new()
		world.plan = plan
		world.name = {"middle": "DrownedNave", "light": "PlanetOfLight", "dark": "PlanetOfDark"}[plan]
		world.phone = phone
		world.set_meta("own_colours", true) # fight_director.gd: nothing in it is graded, so it need not be searched
		main.add_child(world)
		worlds[plan] = world
		_stand_walls()
		world.ground_torn.connect(_shape_floor)
		if plan != "middle":
			main.remove_child(walls)
			world.wake(false)
	world = worlds["middle"]
	walls = world.get_meta("walls")
	studio.set("guest_place", Map.CALLED["middle"])
	_lay_floor()
	boss = Boss.new(self)
	main.add_child(boss)
	combat.blow_landed.connect(_on_blow)
	player.heavy_taken.connect(func(at: Vector3) -> void: world.hit(at, player.global_position - _rival_at(), 0.75))
	_strip()

# Two sheets of the TARGET look read the finished picture back in every frame, although almost nothing of what they do is left here (TUNING). On a phone that
# copying costs more than the whole meadow. So they are only there when they have something to say: the picture of a heavy hit and the flash of a great blast.
# The dark corners, the heartbeat and the ink lines of a blow are drawn here without a copy. For the first moments everything is shown once, so that both ways of
# putting the picture together are ready before the fight begins.
func _full_screen() -> void:
	if _look == null or not is_instance_valid(_look) or not _look.on or _look.sheet == null:
		return
	if _rush == null:
		_rush = MeshInstance3D.new()
		_rush.mesh = _look.sheet.mesh
		_rush.extra_cull_margin = 16384.0
		_rush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rush_mat.shader = preload("res://world_lab/rush.gdshader")
		_rush_mat.render_priority = 119
		_rush.material_override = _rush_mat
		add_child(_rush)
		var over := CanvasLayer.new()
		over.layer = -1
		add_child(over)
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_corners.shader = preload("res://world_lab/corners.gdshader")
		rect.material = _corners
		over.add_child(rect)
	var hit: Node = _look.impact
	var finish: ShaderMaterial = _look._finish
	var lines: float = float(hit.lines)
	_warm -= 1
	var warm: bool = _warm > 12
	_look.sheet.visible = warm or int(hit.drawing) > 0
	(_look.layer.get_child(0) as Control).visible = warm or float(finish.get_shader_parameter("flash")) > 0.0
	_look.layer.visible = true
	_rush.visible = _warm > 0 or (lines > 0.0 and int(hit.drawing) == 0)
	if _rush.visible:
		_rush_mat.set_shader_parameter("ink_rush", lines)
		for key in ["impact_at", "impact_col", "impact_seed", "who"]:
			_rush_mat.set_shader_parameter(key, _look._scene.get_shader_parameter(key))
		_rush_mat.set_shader_parameter("floor_y", player.global_position.y - 1.0)
	_corners.set_shader_parameter("vignette", 0.0 if int(hit.drawing) > 0 else CORNERS)
	_corners.set_shader_parameter("beat", finish.get_shader_parameter("beat"))
	if samples >= 0 and get_viewport().msaa_3d != samples:
		get_viewport().msaa_3d = samples as Viewport.MSAA

# Every pipeline belongs to one way of putting the picture together, and the light drawing has two: with a copy of the screen (heavy hit, flash) and without. The
# game's own warm-up draws everything once, but one single thing that reads the screen forces the first way on the whole picture. So the first blow, rings, blood,
# cracks and spell were each built in the middle of the fight. Here the warm-up runs behind its curtain once for each way. (Found and first written by the iQOO thread.)
func warm_both() -> void:
	var warmup: Control = studio.shader_warmup
	var ds: Node = player.data_store
	var sharp: float = ds.tuning_get("render_scale", 1.0)
	ds.borrow({"render_scale": 1.0}) # only a picture at full sharpness has the second way; a smaller one is always put together like the first
	player.apply_render_scale()
	for left in ([30, 12] if world.phone else [30]): # above 12 with the copy, below without (_full_screen); the full drawing's water always reads the screen
		_warm = left
		for i in range(2):
			await get_tree().process_frame
		warmup._seen.clear()
		warmup.request()
		while warmup.busy():
			if left == 12:
				for proxy: GeometryInstance3D in warmup._proxies:
					proxy.visible = not _reads_screen(proxy)
			await get_tree().process_frame
	ds.borrow({"render_scale": sharp})
	player.apply_render_scale()

func _reads_screen(node: GeometryInstance3D) -> bool:
	var mats: Array[Material] = [node.material_override, node.material_overlay]
	if node is MeshInstance3D:
		for i in range((node as MeshInstance3D).get_surface_override_material_count()):
			mats.append((node as MeshInstance3D).get_active_material(i))
	elif node is MultiMeshInstance3D:
		var mesh: Mesh = (node as MultiMeshInstance3D).multimesh.mesh
		for i in range(mesh.get_surface_count()):
			mats.append(mesh.surface_get_material(i))
	for first in mats:
		var m: Material = first
		while m != null:
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
				var code: String = (m as ShaderMaterial).shader.code
				if code.contains("hint_screen_texture") or code.contains("hint_depth_texture"):
					return true
			m = m.next_pass
	return false

# Only lent: written into the tuning itself it landed in the save, and every later fight stood in an arena of 480 m without glow and shadows (Redmi, 12-29).
func _set_tuning() -> void:
	var t: Dictionary = TUNING.duplicate()
	t["ai_leash_radius"] = 2000.0
	for r in range(3):
		t["world_arena_radius_%d" % r] = RADIUS
	player.data_store.borrow(t)

func _rival() -> Node3D:
	return combat.primary_rival() as Node3D

func _rival_at() -> Vector3:
	var r: Node3D = _rival()
	return r.global_position if r != null and is_instance_valid(r) else player.global_position - player.global_basis.z

# Pillars and walls one can run into, run along or be thrown against. A pillar that falls takes its body with it (broken.gd). Every pillar has its own
# body, so that one falling does not make the physics rebuild all of them.
func _stand_walls() -> void:
	walls = Node3D.new()
	walls.name = "NaveWalls_" + world.plan
	main.add_child(walls)
	world.set_meta("walls", walls)
	_all_walls.append(walls)
	for s in world.solids:
		if s["kind"] != "pier":
			continue
		var tube := CylinderShape3D.new()
		tube.radius = float(s["r"]) - 0.35 if float(s["r"]) > 1.0 else float(s["r"])
		tube.height = float(s["high"])
		s["wall"] = _body(tube, Transform3D(Basis.IDENTITY, s["at"] + Vector3.UP * tube.height * 0.5))
	var shapes: Dictionary = {}
	for b in world.bodies:
		if b.has("of"): # he meets the very thing that is drawn, so he can go through every window he sees through
			for k in range(b["of"].size()):
				_body(_as_drawn(shapes, b["of"][k], null), b["of_at"][k])
			continue
		if b.has("mesh"):
			var t: Transform3D = b["t"]
			var shape: ConcavePolygonShape3D = _as_drawn(shapes, b["key"], b["mesh"])
			if t.basis.determinant() < 0.0: # drawn as in a mirror (the skull); a body can't be mirrored, so its shape is
				t = t * Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
				var turned: PackedVector3Array = shape.get_faces()
				turned = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) * turned
				turned.reverse()
				shape = ConcavePolygonShape3D.new()
				shape.set_faces(turned)
			var c: CollisionShape3D = _body(shape, t)
			c.transform = Transform3D(Basis.from_scale(Vector3.ONE * absf(float(b["scale"]))), Vector3.ZERO)
			continue
		var box := BoxShape3D.new()
		box.size = b["box"]
		_body(box, b["t"])

func _as_drawn(shapes: Dictionary, key: String, else_as: Variant) -> Shape3D: # a phone draws some things with fewer faces; then they are met like that too
	if not shapes.has(key):
		var hull := ConcavePolygonShape3D.new()
		var kind: Dictionary = world.yard.kinds.get(key, {})
		hull.set_faces(((kind["near"]["faces"] if not kind.is_empty() else else_as.commit()["faces"]) as Mesh).get_faces())
		shapes[key] = hull
	return shapes[key]

func _body(shape: Shape3D, t: Transform3D) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.add_to_group("arena_boundary")
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	body.transform = t
	walls.add_child(body)
	return c

# The game's floor is a flat box. Here it is the land itself, so one steps down into a crater, stands on its lip and wades into the water. Pieces of it lie
# only round him and go along; the box stays far below as a net.
func _lay_floor() -> void:
	var box := main.get_node_or_null("Floor/CollisionShape3D") as CollisionShape3D
	if box != null:
		box.position.y -= 6.0
	_ground = StaticBody3D.new()
	_ground.name = "NaveFloor"
	main.add_child(_ground)
	_keep_floor()

func _keep_floor() -> void:
	var mid := Vector2i(floori(player.global_position.x / FLOOR_M), floori(player.global_position.z / FLOOR_M))
	for k in _floor.keys():
		if maxi(absi(k.x - mid.x), absi(k.y - mid.y)) > 2:
			(_floor[k] as Node).queue_free()
			_floor.erase(k)
	for j in range(-1, 2):
		for i in range(-1, 2):
			var k: Vector2i = mid + Vector2i(i, j)
			if not _floor.has(k):
				var c := CollisionShape3D.new()
				_ground.add_child(c)
				_floor[k] = c
				_shape_piece(k)

func _shape_floor() -> void: # after a crater, or when the land is whole again
	for k in world.field.changed:
		if _floor.has(k):
			_shape_piece(k)
	world.field.changed.clear()

func _shape_piece(k: Vector2i) -> void:
	var shape := HeightMapShape3D.new()
	var h: PackedFloat32Array
	var c: CollisionShape3D = _floor[k]
	@warning_ignore("integer_division")
	var from: Vector2i = k * FLOOR_M + Vector2i.ONE * (Map.N / 2)
	if world.field.hurt_at.has(k) or from.x < 1 or from.y < 1 or from.x + 34 > Map.N or from.y + 34 > Map.N: # every half metre
		h = world.field.fine(k, DEEPEST)
		shape.map_width = 66
		shape.map_depth = 66
		c.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.5), Vector3(float(k.x * FLOOR_M) + 16.5, 0.0, float(k.y * FLOOR_M) + 16.5))
	else:
		h = world.field.heights.get_region(Rect2i(from, Vector2i(33, 33))).get_data().to_float32_array()
		for i in range(h.size()):
			h[i] = maxf(h[i], DEEPEST)
		shape.map_width = 33
		shape.map_depth = 33
		c.transform = Transform3D(Basis.IDENTITY, Vector3(float(k.x * FLOOR_M) + 16.5, 0.0, float(k.y * FLOOR_M) + 16.5))
	if (Vector2(k).abs() + Vector2.ONE * 0.5).length() * FLOOR_M > RADIUS - 24.0: # beyond the edge of the country there is no ground
		var wide: int = shape.map_width
		var each: float = 1.0 if wide == 33 else 0.5
		for i in range(h.size()):
			@warning_ignore("integer_division")
			var p := Vector2(k * FLOOR_M) + Vector2.ONE * each * 0.5 + Vector2(i % wide, i / wide) * each
			if p.length() > RADIUS:
				h[i] = VOID / each
	shape.map_data = h
	c.shape = shape

# The duel moves to another place of the country: both stand facing each other there, and every new round begins there again.
func go_to(n: int) -> void:
	place = posmod(n, Map.STARTS.size())
	if not worlds.has(Map.world_of(place)):
		place = 0
	_change_to(Map.world_of(place))
	_seat_both()

# --- from one world into another -------------------------------------------------------------------------------------------------------------------------

func _change_to(plan: String) -> void:
	if world.plan == plan:
		return
	world.wake(false)
	main.remove_child(walls)
	world.name = "Asleep_" + world.plan
	world = worlds[plan]
	world.name = "DrownedNave" # whoever looks for the arena by this name (sprite_lab/look4.gd) finds the world he is in
	walls = world.get_meta("walls")
	main.add_child(walls)
	world.wake(true)
	studio.set("guest_place", Map.CALLED[plan])
	if _bridge != null and is_instance_valid(_bridge):
		_bridge.world = world
	for k in _floor.keys(): # the ground is another one
		(_floor[k] as Node).queue_free()
	_floor.clear()
	world.field.changed.clear()
	_flying.clear()

func _gates(delta: float) -> void:
	if crossing or alone:
		return
	var at: Vector3 = player.global_position
	var was: Vector3 = _gate_at if _gate_at.distance_to(at) < 12.0 else at
	_gate_at = at
	for g in world.gates:
		var d: float = at.distance_to(g.global_position)
		if d < 26.0 and _named != g:
			_named = g
			player.shortcut_banner = "THROUGH THE RING: " + str(Map.CALLED[g.to])
			player.shortcut_banner_timer = 2.6
		elif d > 60.0 and _named == g:
			_named = null
		if worlds.has(g.to) and g.passed(was, at):
			_cross(Map.start(g.goal))
			return
	_veil_k = move_toward(_veil_k, 0.0, delta * 2.4)
	_show_veil()

var _gate_at := Vector3.INF
var _named: Node3D = null
var _veil: ColorRect = null
var _veil_mat: ShaderMaterial = null
var _veil_k: float = 0.0          # 0 = open, 1 = all ink

func _show_veil() -> void:
	if _veil == null:
		var over := CanvasLayer.new()
		over.layer = 0
		add_child(over)
		_veil = ColorRect.new()
		_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_veil_mat = ShaderMaterial.new()
		_veil_mat.shader = preload("res://world_lab/veil.gdshader")
		_veil_mat.set_shader_parameter("noise_tex", preload("res://world_lab/noise.png"))
		_veil.material = _veil_mat
		over.add_child(_veil)
	_veil.visible = _veil_k > 0.0 or _warm > 0 # once while everything is warmed up
	_veil_mat.set_shader_parameter("k", _veil_k)

# He walks through the ring: ink closes from the rim of the picture, the worlds change behind it, and it opens again over there. His rival comes along.
func _cross(n: int) -> void:
	crossing = true
	var to: String = Map.world_of(n)
	var six := PackedColorArray()
	for c in World.PALETTES["moonlit" if to == "middle" else to]["pal"]:
		six.append(Color(c))
	_show_veil()
	_veil_mat.set_shader_parameter("pal2", six)
	world.sound.one("bell", player.global_position, -4.0, 30.0, 1.7)
	while _veil_k < 1.0:
		_veil_k = minf(1.0, _veil_k + get_process_delta_time() / 0.22)
		_show_veil()
		await get_tree().process_frame
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	go_to(n)
	var way: Vector2 = Map.STARTS[n][2]
	if world.plan == "middle": # back in the living country he comes out of the ring, not into it
		way = -way
	player.velocity = Vector3(way.x, 0, way.y) * minf(speed, 9.0)
	player.is_locked_on = false
	player.cam_rot_y = rad_to_deg(atan2(-way.x, -way.y))
	for i in range(3):
		await get_tree().process_frame
	_gate_at = player.global_position
	player.shortcut_banner = str(Map.CALLED[to])
	player.shortcut_banner_timer = 3.4
	crossing = false

func _seat_both(gap: float = 5.0) -> void:
	var at: Vector2 = Map.STARTS[place][1]
	var way: Vector2 = Map.STARTS[place][2]
	var his: Vector2 = at - way * gap * 0.5
	var other: Vector2 = at + way * gap * 0.5
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(his.x, maxf(world.field.at(his.x, his.y), DEEPEST) + 1.0, his.y)
	player.reset_physics_interpolation()
	_keep_floor()
	var r: Node3D = _rival()
	if r != null and is_instance_valid(r):
		r.global_position = Vector3(other.x, 1.0, other.y)
		r.reset_physics_interpolation()
		if combat.target_stats.has(r):
			combat.target_stats[r]["home_pos"] = r.global_position
			combat.target_stats[r]["vel"] = Vector3.ZERO
		player.is_locked_on = true
		player.lock_target = r
	_was.clear()
	world.travel(player.global_position + Vector3(-way.x, 1.0, -way.y) * 4.0, true)

# A crater can throw up its lip under somebody's feet, and then he is below the land: a height map stops nobody from there. He is put on top of it.
func _physics_process(delta: float) -> void:
	if player == null or world == null:
		return
	var at: Vector3 = player.global_position
	_gates(delta)
	if place != 0 and Vector2(at.x, at.z).length() < 6.0 and _was.has(player) and (_was[player] as Vector3).distance_to(at) > 40.0:
		_seat_both() # a new round: the game puts him back to its own middle
		at = player.global_position
	_keep_floor()
	_wall_dust(delta)
	_edge(at)
	var land: float = _land(at)
	if at.y < land + 0.45:
		lifted += 1
		player.global_position.y = land + 0.96
		player.velocity.y = maxf(player.velocity.y, 0.0)

func _land(at: Vector3) -> float: # what he can stand on here; beyond the edge of the country nothing
	return maxf(world.field.at(at.x, at.z), DEEPEST) if Vector2(at.x, at.z).length() < RADIUS + 0.5 else VOID

# No wall keeps him in. Where the country ends the sea falls into the abyss, and he may go over with it: ink closes, and he stands in the shallows before the edge.
func _edge(at: Vector3) -> void:
	if crossing or at.y > -1.7 or Vector2(at.x, at.z).length() < RADIUS:
		return
	crossing = true
	while _veil_k < 1.0:
		_veil_k = minf(1.0, _veil_k + get_process_delta_time() / 0.22)
		_show_veil()
		await get_tree().process_frame
	var way := Vector2(player.global_position.x, player.global_position.z).normalized()
	var back := Vector3(way.x, 0.0, way.y) * (RADIUS - 12.0)
	while world.built_on(back, 1.2) and back.length() > RADIUS - 60.0:
		back -= Vector3(way.x, 0.0, way.y) * 3.0
	player.velocity = Vector3.ZERO
	player.global_position = back + Vector3.UP * (_land(back) + 1.0)
	player.reset_physics_interpolation()
	player.cam_rot_y = rad_to_deg(atan2(way.x, way.y))
	_keep_floor()
	for i in range(3):
		await get_tree().process_frame
	_gate_at = player.global_position
	fallen += 1
	crossing = false

# The game keeps the rival's body at one height (gesture_combat.gd holds it at 1.0). His picture is seated on the land instead, so he too stands in a hole.
func _seat_rival(delta: float) -> void:
	_lies = 0.0
	var r: Node3D = _rival()
	_bring(r, delta)
	var model: Node3D = r.get_node_or_null("BossVeilModel") as Node3D if r != null and is_instance_valid(r) else null
	if model == null or not combat.target_stats.has(r):
		return
	if alone:
		model.visible = false
		_away = true
		return
	if _away:
		_away = false
		model.visible = true
	if not model.has_meta("nave_rest"):
		model.set_meta("nave_rest", model.position)
	var land: float = maxf(world.field.at(r.global_position.x, r.global_position.z), DEEPEST)
	if land > 0.12: # on a hill his body goes up with the land; only a hole is left to the picture
		var st: Dictionary = combat.target_stats[r]
		if st.has("drop_s"): # knocked down he falls to the game's own floor, or it would wait for ever for him to land; his picture stays on the hill
			if r.global_position.y < 1.15 + land:
				r.global_position.y = 1.0
				st["vel"] = (st.get("vel", Vector3.ZERO) as Vector3) * Vector3(1, 0, 1)
			_lies = maxf(1.0 + land - r.global_position.y, 0.0)
		elif r.global_position.y < 1.0 + land:
			r.global_position.y = 1.0 + land
			var v: Vector3 = st.get("vel", Vector3.ZERO)
			st["vel"] = Vector3(v.x, maxf(v.y, 0.0), v.z)
		land = 0.0
	_sunk = lerpf(_sunk, land * (1.0 - smoothstep(0.3, 2.5, r.global_position.y - 1.0)), 1.0 - exp(-14.0 * delta))
	var seat: Vector3 = (model.get_meta("nave_rest") as Vector3) + Vector3.UP * (_sunk + _lies)
	var s: Dictionary = combat.target_stats[r]
	if s.has("model_at"): # he lies or gets up: the game moves the picture itself, from here
		s["model_at"] = seat
	else:
		model.position = seat

# The country is wide and he is fast: a rival who is left far behind comes after him, out of the sky.
func _bring(r: Node3D, delta: float) -> void:
	if alone or r == null or not is_instance_valid(r) or not combat.target_stats.has(r) or player.pvp_rules or combat.ai_mode == combat.AIMode.STATIC_BAG:
		return
	var gap: Vector3 = r.global_position - player.global_position
	if _drops and r.global_position.y < 1.6 + maxf(world.field.at(r.global_position.x, r.global_position.z), 0.0):
		_drops = false
		world.hit(r.global_position + Vector3.DOWN * 0.8, Vector3.UP, 0.95)
	_far_s = _far_s + delta if Vector2(gap.x, gap.z).length() > 62.0 and str(combat.result_state).is_empty() else 0.0
	if _far_s < 1.2:
		return
	_far_s = 0.0
	var ahead: Vector3 = player.velocity * Vector3(1, 0, 1)
	ahead = ahead.normalized() if ahead.length() > 2.0 else (gap * Vector3(1, 0, 1)).normalized()
	for i in range(12): # the first free spot before him
		@warning_ignore("integer_division")
		var p: Vector3 = player.global_position + ahead.rotated(Vector3.UP, 0.35 * float((i + 1) / 2) * (1.0 if i % 2 == 0 else -1.0)) * 17.0
		if Vector2(p.x, p.z).length() < RADIUS - 4.0 and not world.built_on(p, 1.2):
			r.global_position = Vector3(p.x, 15.0, p.z)
			r.reset_physics_interpolation()
			combat.target_stats[r]["vel"] = Vector3(0, -26.0, 0)
			_was.erase(r)
			_drops = true
			return

func _wall_dust(delta: float) -> void: # his soles break grains out of the wall he runs on
	if not player.is_wall_running:
		_run_s = 0.05
		return
	var flat: float = Vector2(player.velocity.x, player.velocity.z).length()
	var gone: float = player.global_position.distance_to(_run_at) / maxf(delta, 0.001)
	_run_at = player.global_position
	_stuck_s = _stuck_s + delta if gone < 1.5 and flat > 3.0 else 0.0
	if _stuck_s > 0.12: # a corner: nobody runs on the spot
		_stuck_s = 0.0
		player.wall.end(player, "a corner", 0.3)
		return
	_run_s -= delta
	if _run_s <= 0.0:
		_run_s = 0.1
		var n: Vector3 = player.wall_run_normal
		world.chip(player.global_position - n * 0.68 + Vector3.DOWN * 0.7, n, 0.10, player.velocity)

# A blast that is still under way: it mows a lane where it flies low, breaks on the first pillar, and if it hits nobody it ends in the ground.
func _blasts() -> void:
	for n in range(combat.projectiles.size()):
		var p: Dictionary = combat.projectiles[n]
		var mesh: MeshInstance3D = p["mesh"]
		var at: Vector3 = mesh.global_position
		if p["timer"] <= 0.0:
			if _flying.has(n):
				var ended: Dictionary = _flying[n]
				_flying.erase(n)
				if not ended["met"]:
					world.hit(at, p["vel"], BLAST[ended["stage"]])
			continue
		if not _flying.has(n):
			_flying[n] = {"at": at, "stage": clampi(int(p.get("stage", 0)), 0, 3), "wake": at, "met": false}
		var f: Dictionary = _flying[n]
		var from: Vector3 = f["at"]
		var stage: int = f["stage"]
		var way: Vector3 = (p["vel"] as Vector3).normalized()
		f["at"] = at
		var rival: Node3D = _rival()
		if rival != null and at.distance_to(rival.global_position + Vector3.UP) < float(p.get("radius", 2.4)) + 0.1:
			f["met"] = true # the hit itself comes through the bridge
			continue
		var ground: float = world.field.at(at.x, at.z)
		if at.y - ground < 2.2 and stage > 0:
			world.field.hurt(at.lerp(from, 0.5), 0.55 + 0.38 * float(stage) + at.distance_to(from) * 0.5, 1.0, 0.25 * float(stage - 1))
			if at.distance_to(f["wake"]) > 3.0:
				world.dash(f["wake"], at, 0.5 + 0.25 * float(stage))
				f["wake"] = at
		var stop: bool = at.y < ground + 0.2 or Vector2(at.x, at.z).length() > RADIUS + 160.0
		var q := PhysicsRayQueryParameters3D.create(from, at + way * 0.5) # a wall or a pillar in its way
		var met: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q) if from.distance_to(at) > 0.01 else {}
		if not met.is_empty() and (met["collider"] as Node).is_in_group("arena_boundary"):
			at = met["position"]
			stop = true
			world.chip(at, met["normal"], 0.5 + 0.4 * float(stage), -way * 4.0)
		if stop:
			mesh.global_position = at
			mesh.visible = false
			p["timer"] = 0.0
			_flying.erase(n)
			world.hit(at, way, BLAST[stage])

# The game lays a flat disc of light under a blast. In high grass a disc is cut to pieces: here the grass, the stones and the pillars take the light.
func _lamps() -> void:
	var slot: int = 0
	if _look != null and is_instance_valid(_look) and _look.get("ki") != null:
		for s in _look.ki.shapes:
			if int(s.mat.get_shader_parameter("kind")) != 2:
				continue
			s.node.visible = false
			if slot < 4:
				var power: float = float(s.mat.get_shader_parameter("power")) if s.mat.get_shader_parameter("power") != null else 0.0
				var left: float = 1.0 - (s.t / s.life if s.life > 0.0 else 0.0)
				world.lamp(slot, s.at + Vector3.UP * 1.1, float(s.wide) * (1.9 + 0.9 * power) * left, s.mat.get_shader_parameter("core"), s.mat.get_shader_parameter("edge"))
				slot += 1
	for i in range(slot, 4):
		world.lamp(i, Vector3.ZERO, 0.0)

# The game may put its old stage up again at any time (another region, a story scene), so this looks for it again and again. It does not go through the menus, the
# fighters and the new country: those are 9000 of the 9400 nodes, and searching them too was a hitch of 20 ms, two and a half times a second.
func _clear_stage(under: Node) -> void:
	for n in under.get_children():
		if (n is Control and n != studio) or n in worlds.values() or n == walls or n == player or n == self:
			continue
		var called: String = str(n.name)
		if n is Node3D and called in OLD_STAGE:
			(n as Node3D).visible = false
			for b in ([n] as Array) + n.find_children("*", "CollisionObject3D", true, false):
				if b is CollisionObject3D:
					(b as CollisionObject3D).collision_layer = 0
					(b as CollisionObject3D).collision_mask = 0
		elif n is Node3D and called in OLD_PICTURES:
			(n as Node3D).visible = false
			if called == "ArenaBounds": # its ring stood out here as a wall nobody could see
				for b in n.find_children("*", "CollisionObject3D", true, false):
					(b as CollisionObject3D).collision_layer = 0
					(b as CollisionObject3D).collision_mask = 0
		else:
			_clear_stage(n)

func _strip() -> void:
	_set_tuning()
	if player.data_store.tuning_bool("reduce_flash", false):
		world.look["page"] = 0.0
	_clear_stage(main)
	if studio.look_director.skyline != null and is_instance_valid(studio.look_director.skyline):
		studio.look_director.skyline.visible = false
	var floor_picture := main.get_node_or_null("Floor/MeshInstance3D") as Node3D
	if floor_picture != null:
		floor_picture.visible = false
	if player.dash_vfx != null and not (player.dash_vfx.curated_region_props as Array).is_empty():
		player.dash_vfx.clear_curated_region()
	if _look == null or not is_instance_valid(_look):
		_look = studio.find_child("TargetLook", true, false)
	var look: Node = _look
	if look != null and look.get("debris") != null and look.debris != _bridge:
		_bridge = Bridge.new()
		_bridge.world = world
		look.add_child(_bridge)
		look.debris.queue_free()
		look.debris = _bridge
		if look.ki != null:
			look.ki.debris = _bridge
		if look.impact != null:
			look.impact.debris = _bridge
	_casters.clear()
	for who in [player, _rival()]: # the moon throws their real shadow
		if who == null or not is_instance_valid(who):
			continue
		for m in who.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.is_visible_in_tree() and mi.mesh != null and mi.skin != null and not world.phone:
				_casters.append(mi)

func _on_blow(_move: int) -> void: # every blow that lands: the heavy ones come louder through the bridge
	if _rival_at().distance_to(player.global_position) > 5.0:
		return # drawing a weapon rings the same bell
	world.hit(_rival_at(), _rival_at() - player.global_position, LIGHT_BLOWS)

# Whoever looks up from low down puts his lens under the water or into the ground, and then there is neither water nor meadow, only black. (OnePlus, 12-29: in the
# lake, looking up at the dragon.) It stays a hand above both.
func _keep_lens_dry() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var at: Vector3 = cam.global_position
	var low: float = maxf(world.field.at(at.x, at.z), world.water_at(at)) + LENS_OVER
	if at.y < low:
		cam.global_position.y = low

# In the fight with the dragon the lens never stands in it. When it has to swing to another side it still looks at him.
func _keep_lens_out() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or boss == null or not boss.moves or cam != player.camera or player.fpp_blend > 0.5:
		return
	var at: Vector3 = boss.clear_lens(cam.global_position)
	if at.distance_to(cam.global_position) < 0.01:
		return
	var him: Vector3 = player.get_global_transform_interpolated().origin + Vector3.UP * 0.55
	var turned: bool = (at - him).normalized().dot((cam.global_position - him).normalized()) < 0.98
	cam.global_position = at
	if turned:
		cam.look_at(him, Vector3.UP)

func _process(delta: float) -> void:
	if world == null or player == null:
		return
	_keep_lens_out()
	_keep_lens_dry()
	_due -= delta
	if _due <= 0.0:
		_due = 0.4
		_strip()
	for mi in _casters: # the game switches their shadow off again in every picture
		if is_instance_valid(mi):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var we := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		var env: Environment = we.environment
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
		env.fog_enabled = false
		env.adjustment_enabled = false
		env.glow_enabled = false
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var sun := main.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null: # it lights nothing any more, but the fighters' shader asks it where the light comes from
		sun.visible = false
		sun.global_basis = Basis.looking_at(-world.light_way, Vector3.UP)
		sun.light_color = Color("#e9f2e4")
		sun.light_energy = 1.0
	if _over and str(combat.result_state).is_empty():
		world.heal() # a new duel starts on whole ground
	_over = not str(combat.result_state).is_empty()
	_seat_rival(delta)
	_blasts()
	_lamps()
	# the picture of a heavy hit is drawn over everything solid; what is drawn after it (water, fish) would stay in the old colours
	_full_screen()
	world.drawn_over = _look != null and is_instance_valid(_look) and _look.get("impact") != null and int(_look.impact.drawing) > 0
	_called()
	var all: Array = [player, _rival()]
	for i in range(2):
		var who: Node3D = all[i]
		if who == null or not is_instance_valid(who) or not who.visible or (i == 1 and alone):
			world.stand(i, Vector3.ZERO, 0.0)
			continue
		var at: Vector3 = who.get_global_transform_interpolated().origin
		world.stand(i, at + Vector3.UP * (_sunk * float(i) - 1.0), 1.0)
		var last: Vector3 = _was.get(who, at)
		var gone: float = at.distance_to(last)
		if gone > 14.0: # a teleport to the marks, not a dash
			_was[who] = at
		elif gone > 2.2:
			world.dash(last + Vector3.DOWN, at + Vector3.DOWN, 1.0)
			_was[who] = at
		elif gone / maxf(delta, 0.001) < 0.1 or not _was.has(who):
			_was[who] = at
		else:
			_was[who] = last.lerp(at, clampf(delta * 6.0, 0.0, 1.0)) # who walks leaves no wake

# Whoever was called with hand signs (tollkeeper.gd) stands in this country like everybody else: the grass gives way, the water makes rings round it, and where its bell comes down the
# ground feels it.
func _called() -> void:
	var fx: Node = combat.signs.get("fx") as Node if combat.get("signs") != null else null
	var one: Node3D = fx.get("keeper") as Node3D if fx != null else null
	if one == null or not one.visible or float(one.get("_deep")) > 0.6:
		if world.called:
			world.stand(2, Vector3.ZERO, 0.0)
		world.called = false
		_landed = false
		return
	world.called = true
	world.stand(2, one.get_global_transform_interpolated().origin, 1.5)
	var down: bool = int(one.stage) == int(one.STAYS)
	if down and not _landed:
		world.hit(one.mark, Vector3.DOWN, 0.95)
	_landed = down

var _landed: bool = false

# The player leaves the map: the walls of the sleeping worlds stand outside the tree, so nobody else frees them.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for w in _all_walls:
			if is_instance_valid(w) and w.get_parent() == null:
				w.free()
