extends RefCounted

# What happens to his body in a fight, drawn (flesh.gdshaderinc, sheet.gdshader): muscles swell when an elbow or a knee closes and spring back a little too
# far, his clothes give way in three steps as his health goes, and a cut closes with time and stays as a scar. Picture only.
const HARD: Array[String] = ["heavy", "slam", "cast_", "ki_", "seize", "has_him", "throw", "awaken", "guard", "clash", "charge", "uppercut", "hook"] # clips in which all of him works
const LOOSE: Array[String] = ["idle", "walk", "stand", "tired", "taunt"]
const RIPS: Array = [[0.72, 0.45], [0.45, 0.75], [0.20, 1.0]] # health left -> how torn
const CLOSES: float = 35.0           # seconds until a cut is a scar
const SPRING: float = 420.0
const DAMP: float = 21.0
var amount: float = 1.0              # slider look4_flex
var tear: float = 1.0                # slider look4_tear
var flex := Vector4.ZERO
var strain: float = 0.0
var torn: float = 0.0
var _speed := Vector4.ZERO
var _skel: Skeleton3D = null
var _gear: RefCounted = null
var _bones: Array[PackedInt32Array] = []  # biceps left, right, thigh left, right: [root, joint, end]
var _sent: Array = []
var _told: bool = false
var _cuts := PackedVector4Array()
var _age := PackedFloat32Array()

# The old cut on his face, in the copy of the face's shader he wears (gear.gd taught): a ridge that has its own shadow and three creases where the stitches were.
# They stand in the list of all strokes (target_face.gdshader pens).
const FACE_END: int = 41
const FACE: String = """// the old cut, healed: the ridge, its shadow (deep), the line under it, the creases
			case 30: at = p; a = vec2(-2.50, 4.15); c = vec2(-3.30, 2.60); b = vec2(-4.05, 1.20); w = 0.50; ends = vec2(0.35); into = vec4(0.0, 1.0, 0.0, 0.0); break;
			case 31: at = p; a = vec2(-4.75, -0.70); c = vec2(-4.85, -2.4); b = vec2(-3.45, -4.55); w = 0.56; ends = vec2(0.30, 0.15); into = vec4(0.0, 1.0, 0.0, 0.0); break;
			case 32: at = p; a = vec2(-2.50 + off, 4.05); c = vec2(-3.30 + off, 2.55); b = vec2(-4.05 + off, 1.20); w = 0.46; ends = vec2(0.35); into = vec4(0.0); deep = 1.0; break;
			case 33: at = p; a = vec2(-4.75 + off, -0.75); c = vec2(-4.85 + off, -2.45); b = vec2(-3.45 + off, -4.60); w = 0.52; ends = vec2(0.30, 0.15); into = vec4(0.0); deep = 1.0; break;
			case 34: at = p; a = vec2(-4.77 + off * 0.86, -1.15); c = vec2(-4.86 + off * 0.86, -2.5); b = vec2(-3.62 + off * 0.86, -4.25); w = 0.10 * lines; ends = vec2(0.4, 0.2); seed = 5.0; break;
			case 35:
			case 36:
			case 37: {
				vec2 e = k == 35 ? vec2(-4.72, -1.55) : (k == 36 ? vec2(-4.55, -2.55) : vec2(-4.10, -3.55));
				at = p; a = e + vec2(-0.62, 0.10); c = e + vec2(-0.40, 0.05); b = e + vec2(-0.20, 0.0); w = 0.085 * ln; ends = vec2(0.3, 0.9);
				break;
			}
			case 38:
			case 39:
			case 40: {
				vec2 e = k == 38 ? vec2(-4.72, -1.55) : (k == 39 ? vec2(-4.55, -2.55) : vec2(-4.10, -3.55));
				at = p; a = e + vec2(0.22, -0.04); c = e + vec2(0.42, -0.08); b = e + vec2(0.62, -0.16); w = 0.085 * ln; ends = vec2(0.9, 0.3);
				break;
			}
			"""

static func teach_face(text: String) -> String:
	var a: int = text.find("// the old cut:")
	var b: int = text.find("// Blood runs", a)
	return text if a < 0 or b < 0 else (text.substr(0, a) + FACE + text.substr(b)).replace("const int SCAR_END = 34;", "const int SCAR_END = %d;" % FACE_END)

func setup(skel: Skeleton3D, gear: RefCounted) -> void:
	_skel = skel
	_gear = gear
	_sent = []
	_told = false
	_bones.clear()
	for row in [["Arm_L", "Elbow_L", "Hand_L"], ["Arm_R", "Elbow_R", "Hand_R"], ["Hip_L", "Knee_L", "Foot_L"], ["Hip_R", "Knee_R", "Foot_R"]]:
		_bones.append(PackedInt32Array([skel.find_bone(row[0]), skel.find_bone(row[1]), skel.find_bone(row[2])]))

# How far the joint is closed: 0 straight .. PI folded.
func _bend(k: int) -> float:
	var b: PackedInt32Array = _bones[k]
	if b[0] < 0 or b[1] < 0 or b[2] < 0:
		return 0.0
	var mid: Vector3 = _skel.get_bone_global_pose(b[1]).origin
	return (mid - _skel.get_bone_global_pose(b[0]).origin).angle_to(_skel.get_bone_global_pose(b[2]).origin - mid)

static func _is(clip: String, list: Array[String]) -> bool:
	for c in list:
		if clip.begins_with(c):
			return true
	return false

# push: how much a blow is overdrawn now (shapes.gd). health: 0 .. 1. raw: the gore slider; CLEAN = nothing tears.
func tick(delta: float, clip: String, push: float, health: float, raw: float, at_once: bool = false) -> void:
	var works: float = 1.0 if _is(clip, HARD) else (0.15 if _is(clip, LOOSE) else 0.5)
	works = clampf(maxf(works, push * 2.0), 0.0, 1.0)
	strain = works if at_once else lerpf(strain, works, 1.0 - exp(-delta * 14.0))
	var want := Vector4.ZERO
	for k in range(4):
		var bend: float = _bend(k)
		want[k] = (smoothstep(0.45, 1.75, bend) if k < 2 else smoothstep(0.30, 1.40, bend)) * lerpf(0.55, 1.0, strain) * amount
	var dt: float = minf(delta, 0.033) * 0.5
	for _i in range(2):
		_speed += ((want - flex) * SPRING - _speed * DAMP) * dt
		flex += _speed * dt
	if at_once:
		flex = want
		_speed = Vector4.ZERO
	flex = flex.clamp(Vector4.ZERO, Vector4.ONE * 1.25)
	var rips: float = 0.0
	if raw >= 0.05 and tear > 0.0:
		for row in RIPS:
			if health <= float(row[0]):
				rips = float(row[1]) * tear
	torn = rips if rips > torn or health > 0.95 or raw < 0.05 or tear <= 0.0 else torn # it does not grow together again while he fights
	_heal(delta)
	var now: Array = [flex, strain * amount, torn]
	if not _sent.is_empty() and (flex - (_sent[0] as Vector4)).length() < 0.01 and absf(now[1] - _sent[1]) < 0.02 and _sent[2] == torn:
		return
	_sent = now
	for m: ShaderMaterial in _gear.flesh():
		m.set_shader_parameter("flex", flex)
		m.set_shader_parameter("strain", now[1])
		m.set_shader_parameter("torn", torn)

func _heal(delta: float) -> void:
	var cuts: PackedVector4Array = _gear.cuts
	if not _told:
		_told = true
		_tell()
	if cuts != _cuts:
		_age.resize(cuts.size())
		for i in range(cuts.size()):
			if i >= _cuts.size() or cuts[i] != _cuts[i]:
				_age[i] = 0.0
		_cuts = cuts.duplicate()
		_tell()
	var step: bool = false
	for i in range(_cuts.size()):
		if _cuts[i].w > 0.0 and _age[i] < 1.0:
			var was: int = int(_age[i] * 40.0)
			_age[i] = minf(1.0, _age[i] + delta / CLOSES)
			step = step or int(_age[i] * 40.0) != was
	if step:
		_tell()

func _tell() -> void:
	var count: int = 0
	for i in range(_cuts.size()):
		if _cuts[i].w > 0.0:
			count = i + 1
	_gear.tune("wounds", count)
	_gear.tune("closed", _age)

# For pictures: every cut as old as this (0 fresh .. 1 a scar).
func aged(much: float) -> void:
	_heal(0.0)
	_age.fill(much)
	_tell()
