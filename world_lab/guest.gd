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
	"target_vignette": 0.22, "target_part_0": 0.0, "target_part_1": 0.0, "target_part_2": 0.0, "target_pool": 0.0, "target_rush": 0.45, "target_dust": 0.0, "cam_show_fpp_ring": false, "a5_motes": 0.0, "a5_sky_paint": 0.0, "fx_blob_shadow_enabled": false, "lut_grading_enabled": false, "tonemap_linear": true, "ic2_skyline": false, "light_cam_follow": 0.45}
const LIGHT_BLOWS: float = 0.30

var world: World = null
var studio: Control = null
var player: Node3D = null
var combat: Node = null
var main: Node3D = null
var walls: StaticBody3D = null
var _due: float = 0.0
var _was: Dictionary = {}     # who -> place at the last picture
var _bridge: Node3D = null
var _shadowed: Dictionary = {}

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

func _strip() -> void:
	_set_tuning()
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
	var all: Array = [player, _rival()]
	for i in range(2):
		var who: Node3D = all[i]
		if who == null or not is_instance_valid(who) or not who.visible:
			world.stand(i, Vector3.ZERO, 0.0)
			continue
		var at: Vector3 = who.get_global_transform_interpolated().origin
		world.stand(i, at + Vector3.DOWN * 1.0, 1.0)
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
