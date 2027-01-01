extends Node

# Look 4 in the running game: the switch "look4" (off by default; "look4_land" = always in the living drawn map, on) dresses both fighters the drawn way (gear.gd), lets the face follow the lens (angles.gd),
# takes the frozen drawings out of the clips (timing.gd, slider "look4_timing") and lets big moves stretch (rubber.gd). Off = the game exactly as it was.
# Picture only: no reach, no damage and nothing that goes over the wire is changed by it. Only on TARGET. Varkhen gets all of it; the other fighters, who have
# no TARGET model yet, get the drawn light on the body they have.
const Gear := preload("res://sprite_lab/gear.gd")
const Angles := preload("res://sprite_lab/angles.gd")
const Timing := preload("res://sprite_lab/timing.gd")
const Rubber := preload("res://sprite_lab/rubber.gd")
const Card := preload("res://sprite_lab/card.gd")
const Hair := preload("res://sprite_lab/hair.gd")
const Shapes := preload("res://sprite_lab/shapes.gd")
const Fit := preload("res://sprite_lab/fit.gd")
const Flesh := preload("res://sprite_lab/flesh.gd")
const Warm := preload("res://sprite_lab/warm.gd")
const TIER: int = 4
const EDGE: float = 0.0              # the pale line the arena puts round everybody: he has his own black one now
const CALM: Array[String] = ["idle", "walk", "run", "guard", "tired", "stand", "taunt", "strafe", "back"] # clips in which one drawing may stand while the lens moves
const GRADE: float = 0.28            # the arena's one colour lies thinner over him: his own colours are chosen already
var player: Node3D = null
var worn: Dictionary = {}            # model's id -> {model, gear, bend, rubber, own_eyes}
var _bodies: Dictionary = {}         # model's id -> flesh.gd
var timing: RefCounted = Timing.new()
var _timed: Array = []               # [libraries, how much]
var _studio: Node = null
var _dashed: bool = false
var _clip: String = ""

func _ready() -> void:
	process_priority = 1100 # after the light rig: his light is his own
	if player == null:
		player = get_parent() as Node3D
	add_to_group("made_late")

# For the warm-up behind the curtain (shader_warmup.gd): all that is worn, grown and drawn later in the fight, in both views.
func warm_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if not on():
		return out
	for model in _models():
		var id: int = model.get_instance_id()
		if model == player.custom_model_root and not worn.has(id) and player.WeaponMode.offered(player):
			player.WeaponMode.of(model, true) # as in _keep()
		out.append_array(Warm.samples(model, player, worn[id]["gear"] if worn.has(id) else null))
	out.append_array([Hair.sample(), Shapes.sample()])
	return out

func on() -> bool:
	var ds: Node = player.data_store
	return ds != null and (ds.tuning_bool("look4", false) or ds.tuning_bool("look4_land", true) and _land() != null) and ds.quality_tier_index() == TIER

func _land() -> Node: # the living drawn country (world_lab/guest.gd)
	return player.get_parent().get_node_or_null("DrownedNave") if player.get_parent() != null else null

func _process(delta: float) -> void:
	if not on():
		if not worn.is_empty():
			clear()
		return
	var models: Array[Node3D] = _models()
	for id in worn.keys():
		if not is_instance_valid(worn[id]["model"]) or not models.has(worn[id]["model"]):
			_off(id)
	for m in models:
		_keep(m)
	var eye: Camera3D = get_viewport().get_camera_3d()
	if eye == null:
		return
	_stand(eye)
	for id in worn:
		worn[id]["gear"].light(eye, worn[id]["model"], worn[id]["card"].step > 0.0)
		worn[id]["rubber"].tick(delta)
		if worn[id]["shapes"] != null:
			worn[id]["shapes"].amount = player.tune_f("look4_shapes", 1.0)
			worn[id]["shapes"].bare = worn[id]["model"] != player.custom_model_root or not _armed()
		if worn[id]["hair"] != null:
			worn[id]["hair"].amount = player.tune_f("look4_hair", 1.0)
			worn[id]["hair"].drawn = player.tune_f("look4_tufts", 1.0) > 0.5
			if worn[id]["shapes"] == null:
				_grow(delta, id)
		_wear(delta, id)
	_fit()
	_time()
	_stretch()
	var look: Node = _studio.get("target_tier") if _studio != null else null
	if look != null and look.get("_finish") is ShaderMaterial:
		(look.get("_finish") as ShaderMaterial).set_shader_parameter("grade", minf(GRADE, player.tune_f("target_grade", 0.6)))
	if look != null and look.get("_scene") is ShaderMaterial and not worn.is_empty():
		var line: Variant = (look.get("_scene") as ShaderMaterial).get_shader_parameter("edge_col")
		if line is Color:
			(look.get("_scene") as ShaderMaterial).set_shader_parameter("edge_col", Color(line, minf(line.a, EDGE)))

# Muscles, torn clothes, cuts and scars (flesh.gd): out of his pose, his health and the places where blows have opened him.
func _wear(delta: float, id: int) -> void:
	var one: Dictionary = worn[id]
	var gore: RefCounted = player.fight_director.gore if player.fight_director != null else null
	if gore != null:
		one["gear"].opened(gore.cuts_of(one["model"]), gore.blood_of(one["model"]))
	one["flesh"].amount = player.tune_f("look4_flex", 1.0)
	one["flesh"].tear = player.tune_f("look4_tear", 1.0)
	one["flesh"].tick(delta, _clip_of(one["model"]), one["shapes"].push if one["shapes"] != null else 0.0, _health(one["model"]), gore.much() if gore != null else 0.0)

func _health(model: Node3D) -> float:
	if model == player.custom_model_root:
		return player.hp / maxf(1.0, player.max_hp)
	var combat: Node = _studio.get("combat") if _studio != null else null
	var stats: Dictionary = combat.target_stats.get(model.get_parent(), {}) if combat != null else {}
	return float(stats.get("hp", 1.0)) / maxf(1.0, float(stats.get("max_hp", 1.0)))

# In an arena that is printed in a few colours (world_lab) he takes his colours from there.
func _fit() -> void:
	var land: Node = _land()
	var much: float = player.tune_f("look4_fit", 1.0)
	var six: Array = [] # each of the three worlds is printed in its own
	if land != null:
		six = Array(land.colours() if land.has_method("colours") else land.PALETTES["moonlit"]["pal"])
	var want: Array = [six, much]
	for id in worn:
		if worn[id].get("fit", []) == want or land == null and not worn[id].has("fit"):
			continue
		worn[id]["fit"] = want
		var steps: Array = Fit.ramp(six) if land != null and much > 0.0 else []
		worn[id]["gear"].paint(steps, much)
		for part in ["hair", "tails"]:
			if worn[id][part] != null:
				worn[id][part].fit(steps, much)

# Hair, at the end of the skeleton's own work in a picture (shapes.gd "after").
func _grow(delta: float, id: int) -> void:
	if worn.has(id) and is_instance_valid(worn[id]["hair"]):
		var model: Node3D = worn[id]["model"]
		var dash: bool = model == player.custom_model_root and player.state == player.MoveState.DASH
		worn[id]["hair"].follow(_clip_of(model), dash, delta)
		worn[id]["tails"].amount = player.tune_f("look4_shapes", 1.0)
		worn[id]["tails"].follow(_clip_of(model), dash, delta)

# Each of them as a drawing that faces the lens (card.gd). Two who are close together share one distance, so a fist meets the face it was aimed at.
func _stand(eye: Camera3D) -> void:
	var where: Dictionary = {}
	for id in worn:
		var card: RefCounted = worn[id]["card"]
		var at: Transform3D = (worn[id]["model"] as Node3D).get_global_transform_interpolated()
		var clip: String = _clip_of(worn[id]["model"])
		card.step = player.tune_f("look4_hold", 0.0)
		card.flat = Vector2(0.85, 0.45) * player.tune_f("look4_flat", 1.0) * (0.0 if worn[id]["own_eyes"] else 1.0)
		card.aim(eye, at.origin, atan2(at.basis.z.x, at.basis.z.z), worn[id]["own_eyes"] or not _calm(clip))
		where[id] = at.origin
	for id in worn:
		var card: RefCounted = worn[id]["card"]
		var true_at: float = card.depth
		for other in worn:
			if other != id and worn[other]["card"].depth > 0.3:
				var close: float = 1.0 - smoothstep(1.6, 3.2, (where[id] as Vector3).distance_to(where[other]))
				true_at = lerpf(true_at, (card.depth + worn[other]["card"].depth) * 0.5, close)
		card.write(worn[id]["mats"], eye, where[id], true_at)
		if worn[id]["bend"] != null:
			worn[id]["bend"].turned = card.turned
			worn[id]["bend"].favour = 0.0 if worn[id]["own_eyes"] else player.tune_f("look4_favour", 1.0)
			worn[id]["bend"].push = worn[id]["shapes"].push if worn[id]["shapes"] != null else 0.0

func _armed() -> bool:
	var weapon: Node = player.WeaponMode.of(player.custom_model_root)
	return weapon != null and weapon.armed

func _clip_of(model: Node3D) -> String:
	if model == player.custom_model_root:
		return str(player.current_anim_clip)
	var ap := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	return str(ap.current_animation) if ap != null else ""

static func _calm(clip: String) -> bool:
	for c in CALM:
		if clip.begins_with(c):
			return true
	return false

# Everybody on the stage who has a drawn face: him, his rivals.
func _models() -> Array[Node3D]:
	if _studio == null or not is_instance_valid(_studio):
		_studio = get_tree().root.find_child("DevStudio", true, false)
	var out: Array[Node3D] = []
	var ask: Array = [player.custom_model_root]
	var combat: Node = _studio.get("combat") if _studio != null else null
	if combat != null:
		for t in combat.target_stats:
			if is_instance_valid(t):
				ask.append((t as Node).get_node_or_null("BossVeilModel"))
	for m in ask:
		if m != null and is_instance_valid(m) and (m as Node).is_inside_tree() and not (m as Node).is_queued_for_deletion() and not m.has_meta("studio") \
				and (m.get_meta("vrm_fighter", {}) as Dictionary).has("albedo_atlas"):
			out.append(m)
	return out

func _keep(model: Node3D) -> void:
	var id: int = model.get_instance_id()
	var own_eyes: bool = model == player.custom_model_root and player.fpp_lens_active()
	if worn.has(id):
		var one: Dictionary = worn[id]
		if one["own_eyes"] == own_eyes and one["gear"].worn_by(model):
			return
		_off(id)
	if model == player.custom_model_root and player.WeaponMode.offered(player):
		player.WeaponMode.of(model, true) # his blades are cut out of the mesh on his back the first time; that has to be the game's own mesh, not ours
	# The hero build is made to be seen from outside; through his own eyes he has the plain one. Both are made ready beside the game.
	if not Gear.prepare(model, 1.0) or model == player.custom_model_root and not Gear.prepare(model, 0.0):
		return
	if model == player.custom_model_root:
		player.set_near_cut(model, own_eyes) # the game's own ink for this view first, the new clothes over it
	var gear: RefCounted = Gear.new()
	gear.hero = 0.0 if own_eyes else 1.0
	gear.eyes = own_eyes
	gear.dress(model)
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var bend: SkeletonModifier3D = null
	if skel.get_node_or_null("TargetFace") != null:
		bend = Angles.new()
		bend.setup(skel, skel.get_node("TargetFace"), gear.head_mats)
		skel.add_child(bend)
	var rubber: RefCounted = Rubber.new()
	rubber.model = model # no setup(): what he wears knows how to bend already
	var hair: MeshInstance3D = null
	var worn_mats: Array = gear.mats()
	if bend != null and not own_eyes:
		hair = Hair.new()
		hair.setup(skel, gear.head_mats)
		skel.add_child(hair)
		worn_mats.append(hair.mat)
	var tails: MeshInstance3D = null
	if hair != null:
		tails = Hair.new()
		tails.coat = true
		tails.setup(skel)
		skel.add_child(tails)
		worn_mats.append(tails.mat)
	var shapes: SkeletonModifier3D = null
	if model.get_node_or_null("AnimationPlayer") is AnimationPlayer and not own_eyes:
		shapes = Shapes.new()
		shapes.setup(skel, model.get_node("AnimationPlayer"))
		if hair != null:
			shapes.after = _grow.bind(id)
		skel.add_child(shapes)
		worn_mats.append(shapes.mat)
	for old in _bodies.keys():
		if not is_instance_id_valid(old):
			_bodies.erase(old)
	if not _bodies.has(id):
		_bodies[id] = Flesh.new()
	var flesh: RefCounted = _bodies[id] # stays his when he changes clothes or view: his cuts are as old as they are
	flesh.setup(skel, gear)
	worn[id] = {"model": model, "flesh": flesh, "hair": hair, "tails": tails, "shapes": shapes, "gear": gear, "bend": bend, "rubber": rubber, "own_eyes": own_eyes, "card": Card.new(), "mats": worn_mats}

func _off(id: int) -> void:
	var one: Dictionary = worn[id]
	worn.erase(id)
	if one["bend"] != null and is_instance_valid(one["bend"]):
		one["bend"].off()
		one["bend"].free()
	one["card"].off(one["mats"])
	if one["hair"] != null and is_instance_valid(one["hair"]):
		one["hair"].off()
		one["hair"].free()
	if one["tails"] != null and is_instance_valid(one["tails"]):
		one["tails"].free()
	if one["shapes"] != null and is_instance_valid(one["shapes"]):
		one["shapes"].off()
		one["shapes"].free()
	if is_instance_valid(one["model"]):
		one["rubber"].stop()
	one["gear"].undress()

func clear() -> void:
	for id in worn.keys():
		_off(id)
	timing.undo()
	_timed = []
	if is_instance_valid(player.custom_model_root):
		player.set_near_cut(player.custom_model_root, player.fpp_lens_active())
	if player.light_rig != null and player.light_rig.get("_key_cache") is Dictionary:
		player.light_rig.get("_key_cache").clear() # the arena's light comes back

func _exit_tree() -> void:
	timing.undo() # the clips are shared
	Gear.close()
	Hair.close()
	Shapes.close()
	Warm.close()

func _time() -> void:
	var libs: Array = []
	for id in worn:
		var ap := (worn[id]["model"] as Node).get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap != null and ap.has_animation_library("") and not libs.has(ap.get_animation_library("")):
			libs.append(ap.get_animation_library(""))
	var want: Array = [libs, player.tune_f("look4_timing", 1.0)]
	if want == _timed:
		return
	_timed = want
	timing.undo()
	for lib in libs:
		timing.apply(lib, want[1])

# A dash and a heavy blow stretch him for a few drawings, seen from outside only.
func _stretch() -> void:
	var id: int = player.custom_model_root.get_instance_id() if is_instance_valid(player.custom_model_root) else 0
	var dash: bool = player.state == player.MoveState.DASH
	var clip: String = str(player.current_anim_clip)
	if worn.has(id) and not worn[id]["own_eyes"]:
		var middle := func() -> Vector3: return player.get_global_transform_interpolated().origin
		if dash and not _dashed and player.velocity.length() > 1.0:
			worn[id]["rubber"].play("dash", middle, player.velocity.normalized())
		elif clip != _clip and clip.begins_with("heavy") and player.is_locked_on and is_instance_valid(player.lock_target):
			var way: Vector3 = (player.lock_target.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)
			if way.length() > 0.1:
				worn[id]["rubber"].play("heavy", middle, way.normalized())
	_dashed = dash
	_clip = clip
