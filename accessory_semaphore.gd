class_name AccessorySemaphore
extends RefCounted

## V10 Wave 4 — living-accessory overlay state machine.
##
## Three accessories (Hero Halo, Veil ribbons, Sovereign visor) are driven off
## ONE mood enum so the read is never ambiguous: when the actor is winning, the
## whole silhouette says so; when it is staggered, the whole silhouette droops.
##
## Deliberately type-hint free on gameplay classes. This must attach to a PvP
## body, a story rival, or a Dev Studio preview mesh, none of which share a
## script. Every probe is name-based, null-safe and failure-tolerant: a missing
## bone or a missing property is a no-op, never an error.
##
## Contract: data/wave4_contract.md (accessory overlay states).

enum SemaphoreMood { NEUTRAL, ADVANTAGE_RAGE, VULNERABLE_STAGGER }

const MOOD_NAMES: Array[String] = ["NEUTRAL", "ADVANTAGE_RAGE", "VULNERABLE_STAGGER"]

# --- Hero Halo ---------------------------------------------------------------
# Thumbnail-Readable 6-Inch Contrast lock: the three moods must separate at
# arm's length on a 6" phone, so they differ on THREE axes at once - spin
# rate, pitch and size. A single-axis read dies in a thumbnail.
const HALO_BONE: String = "Halo"
const HALO_REV_NEUTRAL: float = 0.6
const HALO_REV_RAGE: float = 2.6
const HALO_TILT_RAGE_DEG: float = 28.0
const HALO_DROOP_DEG: float = 35.0
const HALO_SCALE_NEUTRAL: float = 1.0
const HALO_SCALE_STAGGER: float = 0.82
const HALO_PULSE_HZ: float = 9.0
const HALO_PULSE_HIGH: float = 1.18
const HALO_PULSE_LOW: float = 1.00

# --- Veil ribbons ------------------------------------------------------------
const VEIL_BONES: Array[String] = ["Veil_Back", "Veil_L", "Veil_R"]
const VEIL_HZ_BY_MOOD: Array[float] = [1.2, 3.0, 0.1]
const VEIL_AMP_BY_MOOD: Array[float] = [0.4, 0.15, 0.06]
const VEIL_DROOP_STAGGER: float = 0.32
# Crimson boost: an overlay-only tint, so the ribbon keeps its authored
# shader and still reads at 6" without flattening into a white smear.
const VEIL_NODE_HINT: String = "Veil"
const VEIL_TINT_NEUTRAL: Color = Color(0.55, 0.35, 0.95)
const VEIL_TINT_RAGE: Color = Color(1.0, 0.10, 0.14)
const VEIL_TINT_STAGGER: Color = Color(0.34, 0.33, 0.36)
const VEIL_TINT_BY_MOOD: Array[Color] = [VEIL_TINT_NEUTRAL, VEIL_TINT_RAGE, VEIL_TINT_STAGGER]
const VEIL_EMISSION_BY_MOOD: Array[float] = [0.45, 1.60, 0.12]

# --- Sovereign visor ---------------------------------------------------------
const VISOR_NODE_HINTS: Array[String] = [
	"Slot_HeadMask_APEX_Visor", "Slot_HeadMask_APEX_HaloInner", "Slot_HeadMask_APEX",
]
const VISOR_COLOR_NEUTRAL: Color = Color(0.25, 0.95, 1.0)
const VISOR_COLOR_RAGE: Color = Color(1.0, 0.12, 0.16)
const VISOR_COLOR_STAGGER: Color = Color(0.62, 0.62, 0.60)
const VISOR_ENERGY_BY_MOOD: Array[float] = [0.6, 1.4, 0.3]
const VISOR_FLICKER_HZ_STAGGER: float = 8.0
const VISOR_FLICKER_LOW: float = 0.25

# --- Mood triggers -----------------------------------------------------------
const RAGE_COMBO_MIN: float = 3.0
const LOW_HP_FRAC: float = 0.30

## Set by the owner once, at spawn. A rival's positive tempo is the Hero's
## negative tempo, so tempo may only ever rage the actor that owns it.
var rival_side: bool = false

var _mood: int = SemaphoreMood.NEUTRAL
var _clock: float = 0.0
var _halo_angle: float = 0.0
var _last_state: Dictionary = {}
var _actor_ref: Node = null
var _skel_ref: Skeleton3D = null
var _visor_ref: MeshInstance3D = null
var _visor_mat: StandardMaterial3D = null
var _visor_bound: bool = false
var _veil_actor: Node = null
var _veil_mats: Array[StandardMaterial3D] = []


func tick(dt: float, actor: Node3D, combat: Object) -> void:
	_clock += clampf(dt, 0.0, 0.1)
	if actor == null or not is_instance_valid(actor):
		_mood = SemaphoreMood.NEUTRAL
		_last_state = _compose_state(0)
		return
	var skel := _refresh_skeleton(actor)
	if skel == null:
		_mood = SemaphoreMood.NEUTRAL
		_last_state = _compose_state(0)
		return
	_mood = resolve_mood(actor, combat, rival_side)
	_drive_halo(skel, clampf(dt, 0.0, 0.1))
	_drive_veils(skel)
	_drive_veil_tint(actor)
	_drive_visor(actor)
	_last_state = _compose_state(skel.get_bone_count())


## Priority is intentionally one-way: stagger beats rage. An actor that is being
## hit never reads as "winning", even mid-combo — the player must be able to
## trust the silhouette during the exact frames it matters.
func resolve_mood(actor: Object, combat: Object, is_rival: bool) -> int:
	var hp_now: float = _probe_num(actor, ["hp", "current_hp"], -1.0)
	var hp_top: float = _probe_num(actor, ["max_hp"], -1.0)
	if hp_now < 0.0:
		hp_now = _probe_num(combat, ["rival_hp", "hp", "current_hp"], -1.0)
	if hp_top < 0.0:
		hp_top = _probe_num(combat, ["rival_max_hp", "max_hp"], -1.0)
	var hitstun: float = _probe_num(actor, ["hitstun_timer"], 0.0)
	if hitstun <= 0.0:
		hitstun = _probe_num(combat, ["hitstun_timer"], 0.0)
	var staggering: bool = hitstun > 0.0
	if hp_now >= 0.0 and hp_top > 0.0 and (hp_now / hp_top) <= LOW_HP_FRAC:
		staggering = true
	if staggering:
		return SemaphoreMood.VULNERABLE_STAGGER
	var rage: bool = false
	if _probe_bool(actor, ["is_flame_awakened", "awakened", "eclipse_awakening"]):
		rage = true
	if _probe_bool(combat, ["is_flame_awakened", "awakened", "eclipse_awakening"]):
		rage = true
	if _probe_num(combat, ["combo_hits"], 0.0) >= RAGE_COMBO_MIN:
		rage = true
	if _probe_num(actor, ["combo_hits"], 0.0) >= RAGE_COMBO_MIN:
		rage = true
	# Positive tempo rages the Hero; the rival only rages on a NEGATIVE lead,
	# because a rival owning the tempo means the Hero is losing it.
	var tempo: float = _probe_num(combat, ["tempo", "tempo_value", "tempo_lead"], 0.0)
	if is_rival:
		if tempo < 0.0:
			rage = true
	elif tempo > 0.0:
		rage = true
	if rage:
		return SemaphoreMood.ADVANTAGE_RAGE
	return SemaphoreMood.NEUTRAL


## Last resolved overlay state. Always a fresh duplicate, so a caller cannot
## mutate the semaphore by holding onto the dictionary.
func get_last_state() -> Dictionary:
	if _last_state.is_empty():
		return _compose_state(0)
	return _last_state.duplicate(true)


func get_mood() -> int:
	return _mood


func reset() -> void:
	_mood = SemaphoreMood.NEUTRAL
	_clock = 0.0
	_halo_angle = 0.0
	_last_state = {}
	_actor_ref = null
	_skel_ref = null
	_visor_ref = null
	_visor_bound = false
	_veil_mats.clear()
	_veil_actor = null


# --- Halo --------------------------------------------------------------------
func _drive_halo(skel: Skeleton3D, step: float) -> void:
	var idx: int = skel.find_bone(HALO_BONE)
	if idx < 0:
		return
	var rev: float = HALO_REV_NEUTRAL
	var tilt_deg: float = 0.0
	var scale_mul: float = HALO_SCALE_NEUTRAL
	match _mood:
		SemaphoreMood.ADVANTAGE_RAGE:
			rev = HALO_REV_RAGE
			tilt_deg = HALO_TILT_RAGE_DEG
			# Jagged (square) scale pulse: reads as strain, not as breathing.
			var phase: float = fposmod(_clock * HALO_PULSE_HZ, 1.0)
			scale_mul = HALO_PULSE_HIGH if phase < 0.5 else HALO_PULSE_LOW
		SemaphoreMood.VULNERABLE_STAGGER:
			rev = 0.0
			tilt_deg = -HALO_DROOP_DEG
			scale_mul = HALO_SCALE_STAGGER
		_:
			pass
	_halo_angle = fposmod(_halo_angle + rev * TAU * step, TAU)
	var spin: Quaternion = Quaternion(Vector3.UP, _halo_angle)
	var tilt: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(tilt_deg))
	skel.set_bone_pose_rotation(idx, (tilt * spin).normalized())
	skel.set_bone_pose_scale(idx, Vector3(scale_mul, scale_mul, scale_mul))


# --- Veil ribbons ------------------------------------------------------------
func _drive_veils(skel: Skeleton3D) -> void:
	var mi: int = clampi(_mood, 0, VEIL_HZ_BY_MOOD.size() - 1)
	var hz: float = VEIL_HZ_BY_MOOD[mi]
	var amp: float = VEIL_AMP_BY_MOOD[mi]
	var droop: float = 0.0
	if mi == SemaphoreMood.VULNERABLE_STAGGER:
		droop = VEIL_DROOP_STAGGER
	var i: int = 0
	while i < VEIL_BONES.size():
		var idx: int = skel.find_bone(VEIL_BONES[i])
		if idx >= 0:
			var phase: float = TAU * hz * _clock + float(i) * 0.45
			var sway: float = amp * sin(phase) + droop
			var roll: float = amp * 0.55 * cos(phase * 0.5)
			var rot: Quaternion = Quaternion(Vector3.RIGHT, sway) * Quaternion(Vector3.BACK, roll)
			skel.set_bone_pose_rotation(idx, rot.normalized())
		i += 1


# --- Sovereign visor ---------------------------------------------------------
func _drive_visor(actor: Node3D) -> void:
	if _visor_ref == null or not is_instance_valid(_visor_ref):
		_visor_ref = _find_visor_mesh(actor)
		_visor_bound = false
	if _visor_ref == null:
		return
	if _visor_mat == null:
		_visor_mat = StandardMaterial3D.new()
		_visor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_visor_mat.albedo_color = Color(0.02, 0.02, 0.03, 1.0)
		_visor_mat.emission_enabled = true
		_visor_bound = false
	var tone: Color = VISOR_COLOR_NEUTRAL
	var energy: float = VISOR_ENERGY_BY_MOOD[clampi(_mood, 0, VISOR_ENERGY_BY_MOOD.size() - 1)]
	match _mood:
		SemaphoreMood.ADVANTAGE_RAGE:
			tone = VISOR_COLOR_RAGE
		SemaphoreMood.VULNERABLE_STAGGER:
			tone = VISOR_COLOR_STAGGER
			# 8 Hz ash-grey flicker while staggered.
			var phase: float = fposmod(_clock * VISOR_FLICKER_HZ_STAGGER, 1.0)
			energy = energy if phase < 0.5 else energy * VISOR_FLICKER_LOW
		_:
			pass
	_visor_mat.emission = tone
	_visor_mat.emission_energy_multiplier = energy
	if not _visor_bound:
		_visor_ref.material_override = _visor_mat
		_visor_bound = true


# --- Veil tint (crimson boost) -----------------------------------------------
func _drive_veil_tint(actor: Node3D) -> void:
	if actor != _veil_actor:
		_veil_actor = actor
		_veil_mats.clear()
		_collect_veil_meshes(actor, _veil_mats)
	if _veil_mats.is_empty():
		return
	var mi: int = clampi(_mood, 0, VEIL_TINT_BY_MOOD.size() - 1)
	var tone: Color = VEIL_TINT_BY_MOOD[mi]
	var energy: float = VEIL_EMISSION_BY_MOOD[mi]
	var i: int = 0
	while i < _veil_mats.size():
		var mat: StandardMaterial3D = _veil_mats[i]
		mat.albedo_color = Color(tone.r, tone.g, tone.b, 0.35)
		mat.emission = tone
		mat.emission_energy_multiplier = energy
		i += 1


func _collect_veil_meshes(root: Node, out: Array[StandardMaterial3D]) -> void:
	if root is MeshInstance3D:
		var mesh_node := root as MeshInstance3D
		if String(mesh_node.name).findn(VEIL_NODE_HINT) >= 0:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.albedo_color = Color(0.55, 0.35, 0.95, 0.35)
			mat.emission_enabled = true
			mesh_node.material_overlay = mat
			out.append(mat)
	for child in root.get_children():
		_collect_veil_meshes(child, out)


# --- Safe lookup helpers (no gameplay class is ever named) -------------------
func _refresh_skeleton(actor: Node3D) -> Skeleton3D:
	if _skel_ref != null and is_instance_valid(_skel_ref) and _actor_ref == actor:
		return _skel_ref
	_actor_ref = actor
	_skel_ref = _find_skeleton(actor)
	_visor_ref = null
	_visor_bound = false
	return _skel_ref


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var hit := _find_skeleton(child)
		if hit != null:
			return hit
	return null


func _find_visor_mesh(root: Node) -> MeshInstance3D:
	if root is MeshInstance3D:
		var mesh_node := root as MeshInstance3D
		var node_name: String = String(mesh_node.name)
		for hint in VISOR_NODE_HINTS:
			if node_name.begins_with(hint):
				return mesh_node
	for child in root.get_children():
		var found := _find_visor_mesh(child)
		if found != null:
			return found
	return null


func _probe_num(src: Object, names: Array, fallback: float) -> float:
	if src == null or not is_instance_valid(src):
		return fallback
	for raw in names:
		var val: Variant = src.get(str(raw))
		if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
			return float(val)
		if typeof(val) == TYPE_BOOL:
			return 1.0 if bool(val) else 0.0
	return fallback


func _probe_bool(src: Object, names: Array) -> bool:
	if src == null or not is_instance_valid(src):
		return false
	for raw in names:
		var val: Variant = src.get(str(raw))
		if typeof(val) == TYPE_BOOL:
			return bool(val)
		if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
			return float(val) > 0.5
	return false


func _compose_state(bones: int) -> Dictionary:
	var mi: int = clampi(_mood, 0, MOOD_NAMES.size() - 1)
	return {
		"mood": mi,
		"mood_name": MOOD_NAMES[mi],
		"halo_rev_per_sec": HALO_REV_NEUTRAL if mi == SemaphoreMood.NEUTRAL else (HALO_REV_RAGE if mi == SemaphoreMood.ADVANTAGE_RAGE else 0.0),
		"halo_tilt_deg": 0.0 if mi == SemaphoreMood.NEUTRAL else (HALO_TILT_RAGE_DEG if mi == SemaphoreMood.ADVANTAGE_RAGE else -HALO_DROOP_DEG),
		"halo_scale": HALO_SCALE_NEUTRAL if mi != SemaphoreMood.VULNERABLE_STAGGER else HALO_SCALE_STAGGER,
		"veil_hz": VEIL_HZ_BY_MOOD[mi],
		"veil_amp": VEIL_AMP_BY_MOOD[mi],
		"visor_energy": VISOR_ENERGY_BY_MOOD[mi],
		"is_rival": rival_side,
		"bone_count": bones,
		"clock": _clock,
	}
