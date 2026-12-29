extends RefCounted

# How raw a fight looks: one slider, "gore", from clean to full.
#   0 .. 0.05   CLEAN  no blood at all, nothing breaks
#   .. 0.5      INK    black drops and pools, as the game always had them (0.35 = exactly those)
#   .. 0.85     BLOOD  red and more of it, and it stays on the two: nose, mouth and brow, stains where the blows landed (TARGET look)
#   .. 1        FULL   the most of it, and bones: a slam or a last heavy blow breaks an arm or a leg, he sets it himself when he gets up
# Only the picture: damage and timing never ask for it. fight_director.gd owns it, impact_fx.gd throws the drops, target_flinch.gd bends the bone.

const CLEAN: float = 0.05
const RED: float = 0.5
const BONES: float = 0.85
const TODAY: float = 0.35
const WOUNDS: int = 6
const NAMES: Array[String] = ["CLEAN", "INK", "BLOOD", "FULL"]
const STEPS: Array[float] = [0.0, TODAY, 0.65, 1.0]
const BLOOD: Color = Color(0.40, 0.006, 0.022)
const LIMBS: Array[String] = ["Elbow_R", "Knee_L", "Elbow_L", "Knee_R"]

var player: Node3D = null
var broken: String = ""           # the bone that broke last (tests, the word on the screen)
var _of: Dictionary = {}          # body -> {"face": Vector4 (nose, mouth, his left brow, his right one), "at": PackedVector4Array, "n": int}
var _was: float = -1.0
var _rng := RandomNumberGenerator.new()

func setup(p_player: Node3D) -> void:
	player = p_player
	_rng.seed = 21

func much() -> float:
	return clampf(player.data_store.tuning_get("gore", TODAY), 0.0, 1.0) if player != null and player.data_store != null else TODAY

static func step_of(value: float) -> int:
	return 0 if value < CLEAN else (1 if value < RED else (2 if value < BONES else 3))

func red() -> bool:
	return much() >= RED

func bones() -> bool:
	return much() >= BONES

# How many drops and how wide the pools, 1 = as always.
func amount() -> float:
	var g: float = much()
	return 0.0 if g < CLEAN else (g / TODAY if g < TODAY else 1.0 + (g - TODAY) * 1.8)

# The slider was moved in the middle of a fight: what no longer belongs there is gone at once.
func tick() -> void:
	var g: float = much()
	if g == _was:
		return
	if _was >= 0.0 and step_of(g) < step_of(_was):
		wipe()
		player.fight_director.impacts.clear()
	_was = g

func wipe() -> void:
	broken = ""
	for body: Variant in _of:
		if is_instance_valid(body):
			_of[body] = _fresh()
			_paint(body)
	_of.clear()

static func _fresh() -> Dictionary:
	var at := PackedVector4Array()
	at.resize(WOUNDS)
	return {"face": Vector4.ZERO, "at": at, "n": 0}

# A blow landed on `body` (the model with the skeleton) at `point`. face: +1 his own left cheek, -1 the right one, 0 the chin, 9 = not on the face.
func struck(body: Node3D, point: Vector3, heavy: bool, face: int = 9) -> void:
	if much() < CLEAN or not player.target_on or body == null or (not heavy and _rng.randf() > 0.4):
		return
	if face != 9 and not red():
		return
	if not _of.has(body):
		_of[body] = _fresh()
	var have: Dictionary = _of[body]
	var add: float = (0.45 if heavy else 0.2) * lerpf(0.8, 1.3, much())
	if face != 9:
		var f: Vector4 = have["face"]
		f.x = minf(1.0, f.x + add * 0.8)
		if face == 0 or heavy:
			f.y = minf(1.0, f.y + add)
		if face > 0:
			f.z = minf(1.0, f.z + add * 0.7)
		elif face < 0:
			f.w = minf(1.0, f.w + add * 0.7)
		have["face"] = f
	else:
		var place: Vector3 = _in_rest(body, point)
		if place.is_finite():
			var at: PackedVector4Array = have["at"]
			var wide: float = (_rng.randf_range(0.10, 0.15) if heavy else _rng.randf_range(0.045, 0.07)) * lerpf(0.8, 1.25, much())
			at[int(have["n"]) % WOUNDS] = Vector4(place.x, place.y, place.z, wide)
			have["at"] = at
			have["n"] = int(have["n"]) + 1
	_paint(body)

# Where that spot of him lies when he stands in his rest pose: the stain sticks to the plate or the cloth and moves with it.
static func _in_rest(body: Node3D, point: Vector3) -> Vector3:
	var skel: Skeleton3D = _skeleton(body)
	if skel == null:
		return Vector3.INF
	var here: Vector3 = skel.global_transform.affine_inverse() * point
	var best: int = -1
	var near: float = INF
	for bone in ["Hips", "Spine", "Chest", "Arm_L", "Arm_R", "Elbow_L", "Elbow_R", "Hip_L", "Hip_R"]:
		var b: int = skel.find_bone(bone)
		if b >= 0:
			var d: float = skel.get_bone_global_pose(b).origin.distance_squared_to(here)
			if d < near:
				near = d
				best = b
	if best < 0:
		return Vector3.INF
	var off: Vector3 = skel.get_bone_global_pose(best).affine_inverse() * here
	return skel.get_bone_global_rest(best) * off.limit_length(0.26)

static func _skeleton(body: Node) -> Skeleton3D:
	for s in body.find_children("*", "Skeleton3D", true, false):
		if (s as Skeleton3D).find_bone("Hips") >= 0:
			return s
	return null

func _paint(body: Node3D) -> void:
	var skel: Skeleton3D = _skeleton(body)
	var face: Node = skel.get_node_or_null("TargetFace") if skel != null else null
	if face == null or face.get("material") == null:
		return
	var have: Dictionary = _of[body]
	var skin: ShaderMaterial = face.material
	skin.set_shader_parameter("bleed", have["face"])
	skin.set_shader_parameter("blood", BLOOD)
	if skin.has_meta("body"):
		var cloth: ShaderMaterial = skin.get_meta("body")
		cloth.set_shader_parameter("tg_wound", have["at"])
		cloth.set_shader_parameter("tg_blood", blood_of(body))

# Where blows have opened him, in his rest pose, w = how wide. In INK his clothes are cut (the DRAWN look shows it), only the blood is missing.
func cuts_of(body: Node3D) -> PackedVector4Array:
	return _of[body]["at"] if _of.has(body) else PackedVector4Array()

func blood_of(body: Node3D) -> Color:
	return Color(BLOOD, 1.0 if red() and _of.has(body) and int(_of[body]["n"]) > 0 else 0.0)

# --- Bones ---------------------------------------------------------------------------------------------------------------------------

# A bone of the rival gives. It hangs the wrong way for so long (0 = for good), then he sets it himself.
func break_bone(rival: Node3D, seconds: float, which: String = "") -> void:
	if not bones() or not player.target_on:
		return
	broken = which if which != "" else LIMBS[_rng.randi() % LIMBS.size()]
	for ki in player.get_tree().get_nodes_in_group("target_ki"):
		ki.snapped(rival, broken, seconds)
	if player.dash_vfx != null:
		player.dash_vfx.play_sfx("bone_break")
