extends Node

# Puts the running game into the drowned nave: hides the arena it brought along, stands real walls where the pillars are, and tells the arena what the
# fight does. Nothing in the game's own files is changed; take this node away and the old arena is back after the next region change.
const World := preload("res://world_lab/world.gd")
const Bridge := preload("res://world_lab/bridge.gd")
const RADIUS: float = 37.0
# The game's pictures that belong to its own arenas. Bodies under them lose their collision too.
const OLD_STAGE: Array[String] = ["AbyssalSpire", "SpireSummitPlatform", "RuinedGreatArchLeft", "RuinedGreatArchRight", "SkySanctumLow", "SkySanctumHigh", "RegionLandmarks"]
const OLD_PICTURES: Array[String] = ["ArenaBatch", "ArenaUserBatch", "ArenaBounds", "TwinMoonPivot", "LightShafts", "A5Fx", "Skyline", "TargetLife", "EastGate", "CuratedProps"]
# What the TARGET finish does to a picture that is already drawn in seven colours: nothing that repaints or blurs it.
const TUNING: Dictionary = {"target_grade": 0.0, "target_haze": 0.0, "target_shafts": 0.0, "target_mirror": 0.0, "target_life": 0.0, "target_beams": 0.0, "target_glow": 0.0, "target_halo": 0.0, "target_grain": 0.0,
	"target_vignette": 0.22, "target_part_0": 0.0, "target_part_1": 0.0, "target_part_2": 0.0, "target_pool": 0.0, "vfx_pillar_debris": false, "target_rush": 0.0, "target_edge": 0.0, "ic2_rim_break": 0.0, "target_dust": 0.0, "cam_show_fpp_ring": false, "a5_motes": 0.0, "a5_sky_paint": 0.0, "fx_blob_shadow_enabled": false, "lut_grading_enabled": false, "tonemap_linear": true, "ic2_skyline": false, "light_cam_follow": 0.45}
const LIGHT_BLOWS: float = 0.30
const FLOOR_N: int = 129       # points along one side of the floor one can stand on
const FLOOR_CELL: float = 0.6  # m between two of them
const DEEPEST: float = -0.85   # m, how far one can wade in
const BLAST: Array[float] = [0.35, 0.62, 0.95, 1.55] # what a missed blast does where it ends, by how long it was held

var world: World = null
var studio: Control = null
var player: Node3D = null
var combat: Node = null
var main: Node3D = null
var walls: StaticBody3D = null
var _due: float = 0.0
var _was: Dictionary = {}     # who -> place at the last picture
var _bridge: Node3D = null
var _look: Node = null
var _flying: Dictionary = {}  # number in the game's pool -> {"at", "stage", "wake"}
var _floor := HeightMapShape3D.new()
var _over: bool = false
var lifted: int = 0           # how often somebody had to be put back on the land
var _sunk: float = 0.0        # m, how far the rival's picture stands above or below the height of his body

func move_in(p_studio: Control) -> void:
	studio = p_studio
	player = studio.player
	combat = studio.combat
	main = player.get_parent()
	process_priority = 2000 # after the game has written its light and its sky for this picture
	world = World.new()
	world.name = "DrownedNave"
	main.add_child(world)
	_stand_walls()
	_lay_floor()
	world.ground_torn.connect(_shape_floor)
	combat.blow_landed.connect(_on_blow)
	player.heavy_taken.connect(func(at: Vector3) -> void: world.hit(at, player.global_position - _rival_at(), 0.75))
	_strip()

func _set_tuning() -> void:
	var t: Dictionary = player.data_store.tuning
	for k in TUNING:
		t[k] = TUNING[k]
	for r in range(3):
		t["world_arena_radius_%d" % r] = RADIUS

func _rival() -> Node3D:
	return combat.primary_rival() as Node3D

func _rival_at() -> Vector3:
	var r: Node3D = _rival()
	return r.global_position if r != null and is_instance_valid(r) else player.global_position - player.global_basis.z

# Pillars, graves and side walls one can run into, run along or be thrown against. A pillar that falls takes its body with it (broken.gd).
func _stand_walls() -> void:
	walls = StaticBody3D.new()
	walls.name = "NaveWalls"
	walls.add_to_group("arena_boundary")
	main.add_child(walls)
	for s in world.solids:
		if s["kind"] != "pier":
			continue
		var c := CollisionShape3D.new()
		var tube := CylinderShape3D.new()
		tube.radius = 1.25
		tube.height = float(s["high"])
		c.shape = tube
		c.position = s["at"] + Vector3.UP * tube.height * 0.5
		walls.add_child(c)
		s["wall"] = c
	for b in world.bays:
		var c := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.6, b["high"], 10.0)
		c.shape = box
		c.position = b["at"] + Vector3.UP * float(b["high"]) * 0.5
		walls.add_child(c)

# The game's floor is a flat box. Here it is the land itself, so one steps down into a crater, stands on its lip and wades into the water. The box stays
# far below as a net.
func _lay_floor() -> void:
	var box := main.get_node_or_null("Floor/CollisionShape3D") as CollisionShape3D
	if box == null:
		return
	_floor.map_width = FLOOR_N
	_floor.map_depth = FLOOR_N
	_shape_floor()
	var c := CollisionShape3D.new()
	c.name = "NaveFloor"
	c.shape = _floor
	box.get_parent().add_child(c)
	c.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * FLOOR_CELL), Vector3.ZERO)
	box.position.y -= 6.0

func _shape_floor() -> void:
	var h := PackedFloat32Array()
	h.resize(FLOOR_N * FLOOR_N)
	var half: float = float(FLOOR_N - 1) * 0.5
	for j in range(FLOOR_N):
		for i in range(FLOOR_N):
			h[j * FLOOR_N + i] = maxf(world.field.at((float(i) - half) * FLOOR_CELL, (float(j) - half) * FLOOR_CELL), DEEPEST) / FLOOR_CELL
	_floor.map_data = h

# A crater can throw up its lip under somebody's feet, and then he is below the land: a height map stops nobody from there. He is put on top of it.
func _physics_process(_delta: float) -> void:
	if player == null or world == null:
		return
	var at: Vector3 = player.global_position
	var land: float = maxf(world.field.at(at.x, at.z), DEEPEST)
	if at.y < land + 0.45:
		lifted += 1
		player.global_position.y = land + 0.96
		player.velocity.y = maxf(player.velocity.y, 0.0)

# The game keeps the rival's body at one height (gesture_combat.gd holds it at 1.0). His picture is seated on the land instead, so he too stands in a hole.
func _seat_rival(delta: float) -> void:
	var r: Node3D = _rival()
	var model: Node3D = r.get_node_or_null("BossVeilModel") as Node3D if r != null and is_instance_valid(r) else null
	if model == null or not combat.target_stats.has(r):
		return
	if not model.has_meta("nave_rest"):
		model.set_meta("nave_rest", model.position)
	var land: float = maxf(world.field.at(r.global_position.x, r.global_position.z), DEEPEST)
	_sunk = lerpf(_sunk, land * (1.0 - smoothstep(0.3, 2.5, r.global_position.y - 1.0)), 1.0 - exp(-14.0 * delta))
	var seat: Vector3 = (model.get_meta("nave_rest") as Vector3) + Vector3.UP * _sunk
	var s: Dictionary = combat.target_stats[r]
	if s.has("model_at"): # he lies or gets up: the game moves the picture itself, from here
		s["model_at"] = seat
	else:
		model.position = seat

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
		var stop: bool = at.y < ground + 0.2 or Vector2(at.x, at.z).length() > RADIUS + 1.0
		for s in world.solids:
			var foot: Vector3 = s["at"]
			if s.get("gone", false) or at.y > float(s["high"]):
				continue
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2(foot.x, foot.z), Vector2(from.x, from.z), Vector2(at.x, at.z))
			if near.distance_to(Vector2(foot.x, foot.z)) < float(s["r"]) * 0.8 + 0.2 * float(stage):
				at = Vector3(near.x, at.y, near.y)
				stop = true
				break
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

func _strip() -> void:
	_set_tuning()
	if player.data_store.tuning_bool("reduce_flash", false):
		world.look["page"] = 0.0
	for n in main.find_children("*", "", true, false):
		var called: String = str(n.name)
		if called in OLD_STAGE:
			(n as Node3D).visible = false
			for b in ([n] as Array) + n.find_children("*", "CollisionObject3D", true, false):
				if b is CollisionObject3D:
					(b as CollisionObject3D).collision_layer = 0
					(b as CollisionObject3D).collision_mask = 0
		elif called in OLD_PICTURES and n is Node3D:
			(n as Node3D).visible = false
	if studio.look_director.skyline != null and is_instance_valid(studio.look_director.skyline):
		studio.look_director.skyline.visible = false
	var floor_picture := main.get_node_or_null("Floor/MeshInstance3D") as Node3D
	if floor_picture != null:
		floor_picture.visible = false
	if player.dash_vfx != null and not (player.dash_vfx.curated_region_props as Array).is_empty():
		player.dash_vfx.clear_curated_region()
	var look: Node = studio.find_child("TargetLook", true, false)
	_look = look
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
	for who in [player, _rival()]: # the moon throws their real shadow
		if who == null or not is_instance_valid(who):
			continue
		for m in who.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.is_visible_in_tree() and mi.mesh != null and mi.skin != null and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _on_blow(_move: int) -> void: # every blow that lands: the heavy ones come louder through the bridge
	if _rival_at().distance_to(player.global_position) > 5.0:
		return # drawing a weapon rings the same bell
	world.hit(_rival_at(), _rival_at() - player.global_position, LIGHT_BLOWS)

func _process(delta: float) -> void:
	if world == null or player == null:
		return
	_due -= delta
	if _due <= 0.0:
		_due = 0.4
		_strip()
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
	world.drawn_over = _look != null and is_instance_valid(_look) and _look.get("impact") != null and int(_look.impact.drawing) > 0
	var all: Array = [player, _rival()]
	for i in range(2):
		var who: Node3D = all[i]
		if who == null or not is_instance_valid(who) or not who.visible:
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
