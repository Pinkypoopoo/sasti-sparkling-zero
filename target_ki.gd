extends Node3D

# TARGET tier: how a ki blast looks, from the hand to the smoke (target_ki.gdshader draws, this moves). The blast itself stays what it is: the
# held element of elemental_magic.gd with its three thresholds, its flight and its damage; here its old pictures are switched off and new ones follow
# it. In a match nothing here touches the fight.

const KI_SHADER: Shader = preload("res://target_ki.gdshader")
const Flinch := preload("res://target_flinch.gd")
const DRAW_S: float = 1.0 / 24.0
const BALL_M: Array[float] = [0.38, 0.52, 0.68, 0.88]    # the ball's quad per stage
const GLOW_M: Array[float] = [1.0, 1.9, 2.9, 4.2]
const STONES: Array[int] = [0, 5, 11, 18]
const HEAD_M: Array[float] = [0.34, 0.46, 0.62, 0.86]    # half width of the flying blast
const TAIL_M: Array[float] = [2.6, 3.8, 5.2, 7.2]

class Shape extends RefCounted:
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var life: float = 0.0     # 0 = until it is let go
	var t: float = 0.0
	var vel := Vector3.ZERO
	var fall: float = 0.0
	var grow: float = 0.0
	var long_m: float = 0.0
	var shrink: bool = false   # a comet that has arrived: the tail runs up to the head
	var from := Vector3.ZERO
	var head := Vector3.ZERO
	var wide: float = 1.0
	var at := Vector3.ZERO

var player: Node3D = null
var combat: Node = null
var debris: Node3D = null
var flash: float = 0.0        # seconds the black-and-white picture still stands (target_look.gd shows it)
var last_hit: Dictionary = {} # for the tests
var shapes: Array[Shape] = []
var _ball: Shape = null
var _glow: Shape = null
var _stage: int = -1
var _flying: Dictionary = {}  # slot number -> {"comet", "glow", "stage", "look", "at"}
var _stones: Array = []       # [{"node", "home", "rise", "turn"}]
var _arcs: MeshInstance3D = null
var _arc_mesh := ImmediateMesh.new()
var _arc_jobs: Array = []     # [from, to, width, bends] for this drawing
var _clock: float = 0.0
var _dark: Array = []         # [mesh, seconds left]: the one who is hit stands as an ink figure before the burst
var _slides: Dictionary = {}  # rival -> seconds of dust at his feet
var _rng := RandomNumberGenerator.new()

func setup(p_player: Node3D, p_combat: Node, p_debris: Node3D) -> void:
	add_to_group("target_ki")
	add_to_group("made_late")
	name = "TargetKi"
	top_level = true
	process_priority = 200 # after the hit flash of fx_rig.gd
	player = p_player
	combat = p_combat
	debris = p_debris
	_rng.seed = 90909
	_arcs = MeshInstance3D.new()
	_arcs.mesh = _arc_mesh
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arcs.extra_cull_margin = 16384.0
	var mat := ShaderMaterial.new()
	mat.shader = KI_SHADER
	mat.set_shader_parameter("kind", 7)
	mat.render_priority = 40
	_arcs.material_override = mat
	add_child(_arcs)
	_old_pictures(false)

# The spell's older drawings: not switched off (their owners go on with them), only taken out of every camera's sight.
func _old_pictures(shown: bool) -> void:
	var layer: int = 1 if shown else 0
	if combat == null or combat.magic == null:
		return
	combat.magic._orb.layers = layer
	combat.magic.own_pictures = not shown
	for p in combat.projectiles:
		(p["mesh"] as MeshInstance3D).layers = layer
	for s in combat.spell_strokes:
		(s["node"] as MeshInstance3D).layers = layer

# For shader_warmup.gd: the ball and the sparks of the first spell built their pipelines in the middle of the fight (iQOO 131 ms, 12-29).
func warm_meshes() -> Array[MeshInstance3D]:
	var ball := MeshInstance3D.new()
	ball.mesh = QuadMesh.new()
	var arc := MeshInstance3D.new()
	var line := ImmediateMesh.new()
	line.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for at: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.UP]:
		line.surface_set_uv(Vector2(at.x, at.y))
		line.surface_add_vertex(at)
	line.surface_end()
	arc.mesh = line
	ball.material_override = _arcs.material_override
	arc.material_override = _arcs.material_override
	return [ball, arc]

func leave() -> void:
	_old_pictures(true)
	queue_free()

func _shape(kind: int, look: Dictionary, size: float, priority: int = 30) -> Shape:
	var s := Shape.new()
	s.node = MeshInstance3D.new()
	s.node.mesh = QuadMesh.new()
	s.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.node.extra_cull_margin = 16384.0
	s.mat = ShaderMaterial.new()
	s.mat.shader = KI_SHADER
	s.mat.render_priority = priority
	s.mat.set_shader_parameter("kind", kind)
	s.mat.set_shader_parameter("core", look.get("core", Color(1.0, 0.9, 0.7)))
	s.mat.set_shader_parameter("edge", look.get("edge", Color(0.9, 0.3, 0.1)))
	s.mat.set_shader_parameter("size", size)
	s.mat.set_shader_parameter("seed", _rng.randf() * 50.0)
	s.wide = size
	s.node.material_override = s.mat
	add_child(s.node)
	shapes.append(s)
	return s

func _place(s: Shape, at: Vector3, head: Vector3 = Vector3.ZERO) -> void:
	s.at = at
	s.from = at
	s.head = head
	s.mat.set_shader_parameter("a_w", at)
	s.mat.set_shader_parameter("b_w", head)

func _drop(s: Shape) -> void:
	if s != null:
		s.node.queue_free()
		shapes.erase(s)

func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, maxf(0.0, at.y - 1.0 if at.y > 2.4 else 0.0) + 0.03, at.z)

func _process(delta: float) -> void:
	if player == null or combat == null or combat.magic == null:
		return
	_clock += delta
	var fresh: bool = _clock >= DRAW_S
	if fresh:
		_clock = fmod(_clock, DRAW_S)
		_arc_jobs.clear()
	_charge(delta, fresh)
	_flight(fresh)
	_live(delta, fresh)
	if fresh:
		_draw_arcs()

# ---- the hand -------------------------------------------------------------------------------------------------------------
func _charge(delta: float, fresh: bool) -> void:
	var magic: Node3D = combat.magic
	if not magic._orb.visible:
		_lift_cloth(0.0)
		if _ball != null:
			_drop(_ball)
			_drop(_glow)
			_ball = null
			_glow = null
			_let_stones_go()
			_stage = -1
		return
	var i: float = float(combat.cast_charge) if combat.is_spell_weaving() else magic.held_intensity()
	var stage: int = magic.stage_for(i)
	var look: Dictionary = magic.LOOK.get(magic.element, {"core": Color(1.0, 0.86, 0.62), "edge": Color(0.95, 0.30, 0.08)})
	var at: Vector3 = magic.palm_world()
	if _ball == null:
		_ball = _shape(0, look, BALL_M[0], 34)
		_glow = _shape(2, look, GLOW_M[0], -90)
	if stage != _stage:
		if stage > _stage and stage > 0: # each step up is a small blow of its own: a ring on the floor, a flash on him, more stones
			var ring: Shape = _shape(3, look, 1.6 + 1.1 * float(stage), 20)
			ring.life = 0.34
			_place(ring, _ground(player.global_position))
			player.fx_light_pulse(at, look["edge"], 1.6 + 0.5 * float(stage), 0.12)
			_lift_stones(STONES[stage])
			if player.is_on_floor():
				player.fight_director.impacts.ground_crack(player.global_position)
			player.vibrate("heavy" if stage >= 3 else "light")
			if player.dash_vfx != null:
				player.dash_vfx.play_sfx("dual_cast_hum")
		_stage = stage
	_lift_cloth(i)
	var full: float = BALL_M[stage] + 0.10 * i
	if player.has_own_library(): # it lies between two hands that are forced apart
		full = lerpf(0.26, 0.74, i)
	if player.fpp_view_active:
		full *= 0.62
	var swell: float = lerpf(_ball.wide, full, 1.0 - exp(-delta * 14.0))
	_ball.wide = swell
	_place(_ball, at)
	_place(_glow, _ground(player.global_position) + Vector3.UP * 0.01)
	_glow.wide = lerpf(_glow.wide, GLOW_M[stage], 1.0 - exp(-delta * 9.0))
	for s in [_ball, _glow]:
		s.mat.set_shader_parameter("size", s.wide)
		s.mat.set_shader_parameter("power", i)
		s.mat.set_shader_parameter("core", look["core"])
		s.mat.set_shader_parameter("edge", look["edge"])
		if fresh:
			s.mat.set_shader_parameter("seed", _rng.randf() * 50.0)
	if fresh:
		if stage > 0 or i > 0.1:
			player.fx_light_pulse(at, look["edge"], 0.5 + 0.5 * i + 0.2 * _rng.randf(), 0.09)
		for _k in range([0, 1, 3, 5][stage]):
			var out: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.9, 0.9), _rng.randf_range(-1.0, 1.0)).normalized()
			_arc_jobs.append([at + out * swell * 0.28, at + out * swell * _rng.randf_range(0.7, 1.25), 0.020 + 0.006 * float(stage), 5])
		if stage >= 2 and _rng.randf() < 0.6: # it reaches for the floor
			var foot: Vector3 = _ground(player.global_position) + Vector3(_rng.randf_range(-1.6, 1.6), 0.0, _rng.randf_range(-1.6, 1.6))
			_arc_jobs.append([at, foot, 0.03, 9])
	for stone in _stones:
		stone["t"] = float(stone["t"]) + delta
		var up: float = 1.0 - exp(-float(stone["t"]) * 2.2)
		var n: MeshInstance3D = stone["node"]
		n.global_position = (stone["home"] as Vector3) + Vector3.UP * (float(stone["rise"]) * up + 0.05 * sin(float(stone["t"]) * 3.0 + float(stone["rise"]) * 9.0))
		n.quaternion = Quaternion(stone["turn"], delta * 0.8) * n.quaternion

func _lift_cloth(i: float) -> void:
	for cloth in get_tree().get_nodes_in_group("target_cloth"):
		if player.active_skeleton != null and player.active_skeleton.is_ancestor_of(cloth):
			cloth.updraft = i * player.data_store.tuning_get("target_updraft", 34.0)

func _lift_stones(want: int) -> void:
	if debris == null:
		return
	while _stones.size() < want:
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
		var home: Vector3 = _ground(player.global_position) + way * _rng.randf_range(0.7, 2.3)
		_stones.append({"node": debris.chip(home, _rng.randf_range(0.16, 0.42)), "home": home, "rise": _rng.randf_range(0.25, 1.7), "t": 0.0,
			"turn": Vector3(_rng.randf_range(-1.0, 1.0), 1.0, _rng.randf_range(-1.0, 1.0)).normalized()})

func _let_stones_go() -> void:
	for stone in _stones:
		debris.let_fall(stone["node"], 0.0)
	_stones.clear()

# ---- the flight -------------------------------------------------------------------------------------------------------------
func _flight(fresh: bool) -> void:
	var magic: Node3D = combat.magic
	for n in range(combat.projectiles.size()):
		var p: Dictionary = combat.projectiles[n]
		var flies: bool = p["timer"] > 0.0
		var at: Vector3 = (p["mesh"] as MeshInstance3D).global_position
		if flies and not _flying.has(n):
			var stage: int = clampi(int(p.get("stage", 1)), 0, 3)
			var look: Dictionary = magic.LOOK.get(str(p.get("element", "")), {"core": Color(1.0, 0.8, 0.7), "edge": Color(0.95, 0.15, 0.2)})
			var comet: Shape = _shape(1, look, HEAD_M[stage], 32)
			_flying[n] = {"comet": comet, "glow": _shape(2, look, 1.2 + 0.7 * float(stage), -90), "stage": stage, "look": look, "from": at, "way": (p["vel"] as Vector3).normalized()}
			var ring: Shape = _shape(4, look, 0.42 + 0.20 * float(stage), 31) # the mouth of the shot
			ring.life = 0.12
			_place(ring, at)
			_sparks(at, (p["vel"] as Vector3).normalized(), look, 5 + 4 * stage, 7.0)
		elif not flies and _flying.has(n):
			var f: Dictionary = _flying[n]
			_drop(f["glow"])
			var tail: Shape = f["comet"] # its way stays in the air for a moment and runs into the hit
			tail.life = 0.22
			tail.shrink = true
			tail.head = at # his chest on a hit
			tail.mat.set_shader_parameter("b_w", at)
			_flying.erase(n)
			if p.get("hit", null) != null and is_instance_valid(p["hit"]):
				_impact(p["hit"], f["way"], int(f["stage"]), f["look"])
				p["hit"] = null
			else:
				var puff: Shape = _shape(4, f["look"], 0.8, 33)
				puff.life = 0.2
				_place(puff, at)
		if not flies or not _flying.has(n):
			continue
		var fl: Dictionary = _flying[n]
		var way: Vector3 = fl["way"]
		var length: float = minf(TAIL_M[fl["stage"]], at.distance_to(fl["from"]) + 0.3)
		_place(fl["comet"], at - way * length, at)
		_place(fl["glow"], _ground(at))
		(fl["glow"] as Shape).mat.set_shader_parameter("power", 1.0)
		if fresh:
			(fl["comet"] as Shape).mat.set_shader_parameter("seed", _rng.randf() * 50.0)
			for _k in range(1 + int(fl["stage"])):
				var wide: float = HEAD_M[fl["stage"]]
				var a: Vector3 = at - way * _rng.randf_range(0.0, length * 0.6) + _any() * wide * 0.7
				_arc_jobs.append([a, a - way * _rng.randf_range(0.5, 1.6) + _any() * wide * 1.6, 0.022, 6])
			if _rng.randf() < 0.5:
				_arc_jobs.append([at, _ground(at) + _any() * 0.5, 0.024, 8])

func _any() -> Vector3:
	return Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))

# ---- the hit ----------------------------------------------------------------------------------------------------------------
func _impact(rival: Node3D, way: Vector3, stage: int, look: Dictionary) -> void:
	var chest: Vector3 = rival.global_position + Vector3(0.0, 0.35, 0.0)
	var cam: Camera3D = get_viewport().get_camera_3d()
	# Everything big stands behind him, seen from the lens: his pose stays readable.
	var back: Vector3 = way
	if cam != null:
		back = (chest - cam.global_position).normalized()
	var big: float = 1.6 + 0.75 * float(stage)
	flash = 0.05 if stage > 0 else 0.0
	var star: Shape = _shape(4, look, big, 6)
	star.life = 0.30 + 0.05 * float(stage)
	_place(star, chest + back * 0.9 + way * 0.3)
	var ring: Shape = _shape(3, look, 2.4 + 1.5 * float(stage), 5)
	ring.life = 0.42 + 0.06 * float(stage)
	_place(ring, _ground(rival.global_position))
	var glow: Shape = _shape(2, look, 2.0 + 1.0 * float(stage), -90)
	glow.life = 0.6
	glow.mat.set_shader_parameter("power", 1.0)
	_place(glow, _ground(rival.global_position))
	_sparks(chest, way, look, 12 + 9 * stage, 9.0 + 2.5 * float(stage))
	for k in range(4 + 5 * stage): # embers: slow, rising, long
		var e: Shape = _shape(6, look, 0.03 + 0.02 * _rng.randf(), 28)
		e.life = _rng.randf_range(0.8, 1.7)
		e.vel = way * _rng.randf_range(0.5, 3.0) + _any() * 1.4 + Vector3.UP * _rng.randf_range(0.8, 2.6)
		e.fall = -0.6
		e.long_m = 0.05
		_place(e, chest + _any() * 0.5, chest)
	for k in range(3 + 2 * stage):
		var s: Shape = _shape(5, look, 0.5 + 0.16 * float(stage) + 0.3 * _rng.randf(), 4)
		s.life = _rng.randf_range(0.7, 1.25)
		s.grow = 0.9
		s.vel = back * _rng.randf_range(0.2, 0.9) + Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.3, 1.2), _rng.randf_range(-1.0, 1.0))
		_place(s, _ground(rival.global_position) + back * 1.5 + _any() * 0.7 + Vector3.UP * 0.5)
	for _k in range(2 + 2 * stage):
		_arc_jobs.append([chest + _any() * 0.3, chest + _any() * (0.9 + 0.4 * float(stage)), 0.03, 7])
	if debris != null and stage >= 2 and rival.global_position.y < 1.8:
		debris.burst(Vector3(rival.global_position.x, 0.0, rival.global_position.z), way, 0.6 + 0.2 * float(stage))
	var root: Node3D = combat._rival_model_root(rival)
	if root != null and stage > 0:
		for mi in root.find_children("*", "GeometryInstance3D", true, false):
			_dark.append([mi, 0.20 + 0.04 * float(stage)])
	if stage >= 3:
		_slides[rival] = 0.55
	last_hit = {"stage": stage, "kind": _flinch(rival, way, stage)}
	if stage >= 3 and not player.pvp_rules and combat.target_stats.has(rival): # alone against the machine he slides further; a match keeps its numbers
		var s2: Dictionary = combat.target_stats[rival]
		s2["vel"] = Vector3(way.x, 0.0, way.z).normalized() * 19.0

# Light: the head snaps back. Middle: he staggers. Full: he is thrown and slides.
# A fist (gesture_combat.gd): the part it struck gives way in the same picture.
func struck(rival: Node3D, clip: String, way: Vector3, from_right: bool) -> void:
	var stage: int = int(Flinch.BY_CLIP.get(clip.trim_prefix("w_"), 3)) + 1
	if clip.trim_prefix("w_") == "hook_heavy" and not player.pvp_rules and rival.global_position.y < 1.6:
		stage = 3 # thrown: he slides away bent backward (target_look.gd gives him the speed)
	_flinch(rival, way, stage)
	for sk in rival.find_children("TargetFlinch", "SkeletonModifier3D", true, false):
		sk.turn = 1.0 if from_right else -1.0

# On the face (face_hits.gd): `way` is where the head is driven; side +1 = his own left cheek, he looks away from the fist.
func face_struck(rival: Node3D, way: Vector3, side: int, strong: bool) -> void:
	_flinch(rival, way, (Flinch.FACE if strong else Flinch.FACE_LIGHT) + 1)
	for sk in rival.find_children("TargetFlinch", "SkeletonModifier3D", true, false):
		sk.turn = -float(side)
		sk.whip = player.data_store.tuning_get("face_whip", 1.0)

# Parried: the arm that struck flies wide open and stays there a moment.
func flung_open(rival: Node3D, way: Vector3) -> void:
	_flinch(rival, way, Flinch.OPEN + 1)

# Parried in one movement: his arm (or the leg that kicked) is pushed across him and he turns after it. from_right: it was his right one.
func swept(rival: Node3D, way: Vector3, from_right: bool, leg: bool = false) -> void:
	_flinch(rival, way, (Flinch.LEG if leg else Flinch.SWEPT) + 1)
	for sk in rival.find_children("TargetFlinch", "SkeletonModifier3D", true, false):
		sk.turn = 1.0 if from_right else -1.0

# In somebody's hands, until they open.
func held(rival: Node3D, way: Vector3, now: bool) -> void:
	if now:
		_flinch(rival, way, Flinch.HELD + 1)
	for sk in rival.find_children("TargetFlinch", "SkeletonModifier3D", true, false):
		sk.held = now

func kneed(rival: Node3D) -> void:
	for sk in rival.find_children("TargetFlinch", "SkeletonModifier3D", true, false):
		sk.kneed = 0.0

# A heavy blow: dust rolls away over the floor on all sides, low, and thins out.
func roll_dust(ground: Vector3, much: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var to_lens: Vector3 = ((cam.global_position - ground) * Vector3(1.0, 0.0, 1.0)).normalized() if cam != null else Vector3.ZERO
	var count: int = int(roundf(18.0 * minf(much, 1.8)))
	for k in range(count):
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * (float(k) + _rng.randf() * 0.7) / float(maxi(count, 1)))
		var before: float = maxf(0.0, way.dot(to_lens))
		if before > 0.55:
			continue # nothing rolls up between the lens and the two who fight
		var s: Shape = _shape(5, {}, _rng.randf_range(0.10, 0.20) * lerpf(0.7, 1.0, minf(much, 1.0)), 3)
		s.life = _rng.randf_range(0.35, 0.75)
		s.grow = 1.1
		s.vel = way * _rng.randf_range(3.4, 7.0) * lerpf(0.7, 1.0, minf(much, 1.0)) + Vector3.UP * _rng.randf_range(0.0, 0.35)
		_place(s, ground + way * _rng.randf_range(0.5, 1.0) + Vector3.UP * 0.06)

# Getting up off the floor: folded over both knees first, then straight.
func rises(rival: Node3D, way: Vector3) -> void:
	_flinch(rival, way, Flinch.RISE + 1)

# Dust at the feet of somebody who is driven over the floor.
func plough(who: Node3D, seconds: float) -> void:
	_slides[who] = maxf(float(_slides.get(who, 0.0)), seconds)

func _flinch(rival: Node3D, way: Vector3, stage: int) -> int:
	var f: SkeletonModifier3D = _flinch_of(rival)
	if f == null:
		return -1
	var kind: int = clampi(stage - 1, 0, Flinch.BEND.size() - 1)
	f.stand = func() -> float: return player.data_store.tuning_get("stop_tremble_cm", 2.0) * 0.005 if player.hitstop_timer > 0.0 and combat.FaceHits.on(player) else 0.0
	f.start(kind, way)
	return kind

func _flinch_of(rival: Node3D) -> SkeletonModifier3D:
	var root: Node = combat._rival_model_root(rival)
	if root == null:
		return null
	var found: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return null
	var skel := found[0] as Skeleton3D
	var f: SkeletonModifier3D = skel.get_node_or_null("TargetFlinch")
	if f == null:
		f = Flinch.new()
		f.name = "TargetFlinch"
		skel.add_child(f)
	return f

# A bone breaks (gore.gd). When he sets it again it cracks once more, quieter.
func snapped(rival: Node3D, bone: String, seconds: float) -> void:
	var f: SkeletonModifier3D = _flinch_of(rival)
	if f == null:
		return
	f.snap(bone, seconds)
	if not f.set_again.is_connected(_set_again):
		f.set_again.connect(_set_again)

func _set_again() -> void:
	if player != null and player.dash_vfx != null:
		player.dash_vfx.play_sfx("bone_set")

func _sparks(at: Vector3, way: Vector3, look: Dictionary, count: int, speed: float) -> void:
	for _k in range(roundi(float(count) * clampf(player.sparkle(), 0.0, 1.5))):
		var s: Shape = _shape(6, look, _rng.randf_range(0.02, 0.05), 29)
		s.life = _rng.randf_range(0.18, 0.5)
		s.vel = (way * 0.8 + _any()).normalized() * speed * _rng.randf_range(0.4, 1.3)
		s.fall = 16.0
		s.long_m = 0.055
		_place(s, at, at)

func _live(delta: float, fresh: bool) -> void:
	flash = maxf(0.0, flash - delta)
	for d in _dark.duplicate():
		d[1] = float(d[1]) - delta
		if not is_instance_valid(d[0]) or float(d[1]) <= 0.0:
			if is_instance_valid(d[0]):
				(d[0] as GeometryInstance3D).set_instance_shader_parameter("hit_flash", Vector4.ZERO)
			_dark.erase(d)
			continue
		(d[0] as GeometryInstance3D).set_instance_shader_parameter("hit_flash", Vector4(0.012, 0.004, 0.008, 0.96))
	for r in _slides.keys():
		_slides[r] = float(_slides[r]) - delta
		if not is_instance_valid(r) or float(_slides[r]) <= 0.0:
			_slides.erase(r)
		elif fresh:
			var puff: Shape = _shape(5, {}, 0.22 + 0.2 * _rng.randf(), 4)
			puff.life = 0.5
			puff.grow = 1.2
			puff.vel = Vector3(_rng.randf_range(-0.6, 0.6), 0.7, _rng.randf_range(-0.6, 0.6))
			_place(puff, _ground((r as Node3D).global_position) + Vector3.UP * 0.12)
	for s in shapes.duplicate():
		if s.life <= 0.0:
			continue
		s.t += delta
		if s.t >= s.life:
			_drop(s)
			continue
		s.vel.y -= s.fall * delta
		if s.vel != Vector3.ZERO:
			s.at += s.vel * delta
			if s.fall > 0.0 and s.at.y < 0.05:
				s.at.y = 0.05
				s.vel = Vector3(s.vel.x * 0.6, absf(s.vel.y) * 0.4, s.vel.z * 0.6)
			s.mat.set_shader_parameter("a_w", s.at if s.long_m <= 0.0 else s.at - s.vel * s.long_m)
			s.mat.set_shader_parameter("b_w", s.at)
			s.vel *= exp(-delta * (1.6 if s.long_m > 0.0 else 2.4))
		if s.shrink:
			var x: float = s.t / s.life
			s.mat.set_shader_parameter("a_w", s.from.lerp(s.head, x * x))
			s.mat.set_shader_parameter("size", s.wide * (1.0 - 0.75 * x))
		if s.grow > 0.0:
			s.mat.set_shader_parameter("size", s.wide * (1.0 + s.grow * s.t / s.life))
		if fresh or s.t < 0.02:
			s.mat.set_shader_parameter("age", s.t / s.life)

# ---- crackling arcs: broken lines, redrawn with every picture ------------------------------------------------------------------
func _draw_arcs() -> void:
	_arc_mesh.clear_surfaces()
	var cam: Camera3D = get_viewport().get_camera_3d()
	if _arc_jobs.is_empty() or cam == null:
		return
	_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for job in _arc_jobs:
		var a: Vector3 = job[0]
		var b: Vector3 = job[1]
		var bends: int = job[3]
		var jump: float = a.distance_to(b) * 0.16
		var last: Vector3 = a
		for k in range(1, bends + 1):
			var t: float = float(k) / float(bends)
			var next: Vector3 = a.lerp(b, t) + (_any() * jump if k < bends else Vector3.ZERO)
			var side: Vector3 = (next - last).cross(cam.global_position - last).normalized() * float(job[2]) * (1.0 - 0.6 * t)
			var quad: Array = [[last + side, 0.0], [last - side, 1.0], [next + side, 0.0], [next + side, 0.0], [last - side, 1.0], [next - side, 1.0]]
			for v in quad:
				_arc_mesh.surface_set_uv(Vector2(t, v[1]))
				_arc_mesh.surface_add_vertex(v[0])
			last = next
	_arc_mesh.surface_end()
