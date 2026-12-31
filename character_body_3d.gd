class_name PlayerController
extends CharacterBody3D

const Keys := preload("res://keys.gd")
const StallLog := preload("res://stall_log.gd")
const ShaderSwap := preload("res://shader_swap.gd")
const RosterInfo := preload("res://roster_info.gd")
const CombatDataScript = preload("res://combat_data.gd")
const DashVFXScript = preload("res://dash_vfx.gd")
const VrmFighter = preload("res://vrm_fighter.gd")
const ArenaCelScript = preload("res://arena_cel.gd")

enum MoveState { GROUND, SPRINT, AIR, STEP, DASH, WINDUP, GUARD, HITSTUN }
enum DashStyle { DBZ_VANISH_RUSH, BLEACH_SONIDO, SANDEVISTAN_ECHO, MACH_CONE_BURST, SHADOW_ABYSS_SINK, TOUKI_HORIZON_FLASH }

var active_race_name: String = "Profile_1"

@export var run_speed: float = 16.0
@export var sprint_speed: float = 28.0
@export var step_speed: float = 34.0
@export var jump_velocity: float = 13.5
@export var air_combo_gravity_scale: float = 0.15
@export var camera_distance: float = 4.8
@export var camera_offset_x: float = 0.85
@export var camera_offset_y: float = 2.65
@export var camera_pitch_bias: float = -16.0
@export var base_fov: float = 78.0
@export var dash_fov_kick: float = 100.0
@export var camera_whip_lag: float = 0.055
@export var vanish_strobe_hz: float = 18.0
@export var cel_cut_threshold: float = 0.45
@export var hatch_width: float = 0.08
@export var outline_width: float = 0.024
@export var rim_strength: float = 0.9
@export var anim_step_fps: float = 12.0
@export var camera_sensitivity: float = 0.22
@export var model_scale: float = 1.0
@export var model_rot_offset: float = 0.0
@export var afterimage_enabled: bool = false

# --- Character Customizer Proportions ---
@export var char_height: float = 1.0
@export var char_width: float = 1.0
@export var weapon_scale: float = 1.0
@export var eye_glow_strength: float = 1.8
# Flame Awakening multiplies eye emission (2.4x); base form resets it to 1.0.
var eye_awaken_boost: float = 1.0
@export var eye_shape: int = 0
@export var eye_hue: float = 0.98
@export var eye_pupil_scale: float = 1.0
@export var ragdoll_bouncy: float = 0.48

var eye_mat: ShaderMaterial = null
# Procedural ragdoll bone list: [{"idx": int, "m": float}]. No PhysicalBone3D bodies:
# Jolt rejects every bone under a non-uniformly scaled model root (12 engine errors
# per model swap) and they fought the procedural bone animation anyway.
var ragdoll_bones: Array = []
var ragdoll_timer: float = 0.0
var ragdoll_ang_vel: Vector3 = Vector3.ZERO
var is_defeated: bool = false
var _slots_dirty: bool = true

var jiggle_stiffness: float = 18.0
var jiggle_damping: float = 4.5
var jiggle_gravity: float = 0.6

# --- Modular Clothing Slot State ("HERO", "VEIL", "NONE") ---
var slot_head: String = "HERO"
var slot_veil: String = "HERO"
var slot_upper: String = "HERO"
var slot_lower: String = "HERO"
var slot_weapon: String = "HERO"

# --- Spring-Bone Veil/Cloak Jiggle Physics State ---
var veil_bone_idx: int = -1
var veil_spring_rot: Vector3 = Vector3.ZERO
var veil_spring_vel: Vector3 = Vector3.ZERO
var prev_player_vel: Vector3 = Vector3.ZERO

var hp: float = 1000.0
var max_hp: float = 1000.0
var mana: float = 100.0
var max_mana: float = 100.0
var mana_regen: float = 14.0
var hp_regen: float = 15.0
var physical_strength: float = 1.0
var base_power: float = 1.0
var step_mult: float = 1.15
var dash_style: DashStyle = DashStyle.DBZ_VANISH_RUSH

var state: MoveState = MoveState.GROUND
var cam_rot_x: float = -16.0
var cam_rot_y: float = 0.0
var dash_timer: float = 0.0
var dash_cd_timer: float = 0.0
var dash_dir: Vector3 = Vector3.FORWARD
const DashRules := preload("res://dash_rules.gd")
var dash := DashRules.new()
var _dash_wait: Vector3 = Vector3.ZERO # pressed a moment too early: it goes off when it may
var _dash_wait_s: float = 0.0
var dash_start_pos: Vector3 = Vector3.ZERO
var whip_lag_timer: float = 0.0
var air_hang_timer: float = 0.0
var hitstun_timer: float = 0.0
var sway_timer: float = 0.0
var swing_anim_timer: float = 0.0
var swing_target_rot: Vector3 = Vector3.ZERO

# --- Hitstop & Camera Trauma Shake ---
var hitstop_timer: float = 0.0
var p5_camera_override: bool = false
var cam_shake_trauma: float = 0.0
var _dshake_dir: Vector2 = Vector2.RIGHT
var _dshake_px: float = 0.0
var _dshake_t: float = 0.0
var _dshake_total: float = 0.1
var _dshake_frame: int = 0

# --- Parkour wall-run state (video_2.mp4) ---------------------------------
# The capsule always stays upright (up_direction = UP). Only VisualRoot and the
# camera roll tilt; physics is a velocity projection along the wall plane plus a
# light inward push so CharacterBody3D keeps the contact is_on_wall() reports.
const WALL_RUN_MAX_TIME: float = 2.4
const WALL_RUN_MIN_SPEED: float = 11.0
const WALL_RUN_STICK: float = 3.5
# How far below the forward ledge point a landing surface may be.
const LEDGE_FLOOR_DEPTH: float = 2.4

var is_wall_running: bool = false
var wall_run_normal: Vector3 = Vector3.ZERO
var wall_run_forward: Vector3 = Vector3.ZERO
var wall_run_timer: float = 0.0
var wall_run_latch: float = 0.0
var wall_run_side: float = 0.0
var camera_roll_target: float = 0.0

var jump_count: int = 0
var max_jumps: int = 2
var air_jumps_used: int = 0
var is_locked_on: bool = false
var lock_target: Node3D = null
# Art Pass 3 locomotion clips: the clip actually playing, plus a short lock that
# keeps a baked swing (slash_*) from being cut by the locomotion picker.
var current_anim_clip: String = ""
var slash_anim_lock: float = 0.0

var anim_step_accum: float = 0.0
var stepped_time: float = 0.0
# 12-FPS stepped anime pose accumulator (Tab 8 "anim_stepped_12fps").

var left_touch_id: int = -1
var right_look_touch_id: int = -1
var left_touch_start: Vector2 = Vector2.ZERO
var left_touch_current: Vector2 = Vector2.ZERO
var left_touch_start_time: float = 0.0
var is_left_dragging: bool = false

# --- V10 integrated left-movement dash -------------------------------------
# A quick directional flick on the left thumb (drag > 42 px released, or the
# travel peaked within 0.20 s) fires a kinetic directional dash. Airborne the
# same flick becomes an air-boost, so chaining across floating monoliths works
# the way it does in OurSpace. A rapid double-flick (< 0.30 s between flicks)
# spends 20 mana and fires the superdash pierce instead, smashing
# destructible_pillars on contact. Both paths keep the existing tuning knobs and
# never touch request_jump()/toggle_lock_on()/trigger_superdash_pierce() logic
# itself (that stays the single entry point the combat tests drive).
const LEFT_FLICK_MIN_PX: float = 42.0
const LEFT_FLICK_MAX_PX: float = 200.0
const LEFT_FLICK_PEAK_WINDOW: float = 0.20
const LEFT_DOUBLE_FLICK_GAP: float = 0.30
const STICK_DEAD_PX: float = 14.0
const STICK_FULL_PX: float = 64.0
const STICK_SPRINT_PX: float = 75.0
# A flick only fires when it is a real quick direction change, not a held drag.
var left_flick_times: Array[float] = []
var left_flick_peak_dist: float = 0.0
var left_flick_peak_time: float = 0.0
# Air-boost reuses the dash velocity so the aerial chain shares one code path;
# the move state stays DASH so the invulnerable-style travel is consistent.
var air_boost_active: bool = false
var air_boost_timer: float = 0.0

# --- V9 Wave 3: Air Meteor Dive Slam ----------------------------------------
# The hero's own physics tick owns the plunge and the landing; GestureCombat owns
# the shockwave payload, so the AoE never has to run on the render tick.
const AIR_SLAM_DIVE_SPEED: float = -28.0
const AIR_SLAM_HOMING_SPEED: float = 9.0
const AIR_SLAM_LAND_HEIGHT: float = 0.15
var air_slam_active: bool = false

@onready var visual_root: Node3D = $VisualRoot
@onready var body_mesh: MeshInstance3D = $VisualRoot/Body
@onready var visor_mesh: MeshInstance3D = $VisualRoot/Visor
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var combat: Node = get_node_or_null("../CombatManager")

var data_store = null
var dash_vfx = null
var anime_mat: ShaderMaterial = null
var outline_mat: ShaderMaterial = null
var vrm_outline_mat: ShaderMaterial = null
const LightRigScript := preload("res://light_rig.gd")
const RampLibrary := preload("res://ramp_library.gd")
const PendulumTiming := preload("res://pendulum_timing.gd")
var light_rig: Node = null
const FxRigScript := preload("res://fx_rig.gd")
var fx_rig: Node = null
const HapticPulse := preload("res://haptic_pulse.gd")
var haptics := HapticPulse.new()
var weapon_pivot: Node3D = null
var offhand_halo: MeshInstance3D = null
# Yaw lives on VisualRoot and nothing else; every bank/tumble rolls this child,
# so the two never combine into one Euler triple and spin the body.
var tilt_pivot: Node3D = null
var custom_model_root: Node3D = null
var active_anim_player: AnimationPlayer = null
var active_skeleton: Skeleton3D = null
var sword_bone_attachment: BoneAttachment3D = null
var sword_hitbox_area: Area3D = null

# --- Device quality tier + NPR face feed ---------------------------------
var sdf_face_tex: Texture2D = null
var face_sdf_active: bool = false
# Last head basis actually pushed to the shader: the Head bone only moves when it
# is animated, so an idle character stops dirty-marking two vec3 uniforms.
var _head_fwd_applied: Vector3 = Vector3(1e9, 1e9, 1e9)
var _head_right_applied: Vector3 = Vector3(1e9, 1e9, 1e9)
var afterimage_profile: bool = false
var _quality_afterimage_ok: bool = true
var _applied_tier: int = -99
# Set by perf_governor.gd while it runs: the render scale it wants (0 = none)
# and whether sky and floor use their cheap shading.
var scale_override: float = 0.0
# fight_director.gd, set by the studio; moment() is safe without it.
var fight_director: Control = null
const FaceHits := preload("res://face_hits.gd")
var tricks := preload("res://trick_director.gd").new(self) # which big trick a moment gets
var lod_override: bool = false
# What the floor and sky were last told (the shader global cannot be read back).
var perf_cheap_on: bool = false

# --- V6 Task 2B: physical shortcut gates -------------------------------------
# A gate only opens travel after 0.85 s of standing inside it, and every arrival
# starts a 2 s cooldown so the return gate you just landed next to cannot fire
# straight back. All of it runs on the 60 Hz physics tick, never _process.
const SHORTCUT_GATE_RADIUS: float = 3.2
const SHORTCUT_GATE_HOLD: float = 0.85
const SHORTCUT_ARRIVAL_CD: float = 2.0
const SHORTCUT_ARRIVAL_INSET: float = 6.0
const SHORTCUT_RIVAL_SEPARATION: float = 7.0
const SHORTCUT_SEALED_SFX_CD: float = 1.2
const SHORTCUT_REGION_BANNERS: Array[String] = ["INK CATHEDRAL", "BLAME! MEGASTRUCTURE", "GOTHIC ECLIPSE"]
var shortcut_dwell: float = 0.0
var shortcut_arrival_cd: float = 0.0
var shortcut_status: String = ""
var shortcut_banner: String = ""
var shortcut_banner_timer: float = 0.0
var shortcut_sealed_sfx_cd: float = 0.0
# Nearest open gate this tick. Proximity only arms it; travel is always explicit.
var shortcut_near_gate: Dictionary = {}

# --- V8 Task 2: step-down-only mobile thermal auto-guard ---------------------
# 4 s under the tier's FPS floor buys exactly ONE tier, then a 10 s lockout. It
# never climbs back on its own: a Vulkan render-target resize mid-duel costs more
# frames than the tier it buys, so stepping back up stays a manual Tab 8 choice.
const THERMAL_LOW_HOLD: float = 4.0
const THERMAL_RECOVER_BAND: float = 5.0
const THERMAL_STEP_COOLDOWN: float = 10.0
const THERMAL_STATUS_TIME: float = 3.5
var thermal_low_accum: float = 0.0
var thermal_step_cooldown: float = 0.0
var thermal_status: String = ""
var thermal_status_timer: float = 0.0
var thermal_steps_taken: int = 0
var _thermal_guard_was_on: bool = false

# --- Arena edge + fall rescue ------------------------------------------------
# The edge is the visible wall built by arena_bounds.gd. Nothing clamps the
# player; only a real fall below the floor is rescued, to the nearest safe point.
const PunchFx := preload("res://punch_fx.gd")
const ArenaBounds := preload("res://arena_bounds.gd")
const ARENA_FALL_RESCUE_Y: float = 1.6
const ARENA_FALL_THRESHOLD: float = -4.0

# --- V9 Wave 1: free roam + superdash ---------------------------------------
# Free roam gives the camera its full orbit and leaves the rival passive. The superdash is a 20-mana, 1.25x piercing lunge.
const SUPERDASH_MANA_COST: float = 20.0
var free_roam_active: bool = false
var superdash_pierce_timer: float = 0.0
# Look pitch is -12 deg (up) to +42 deg (down). cam_rot_x is the pivot rotation,
# where negative looks down, so the stored clamp is the mirror of that range.
const CAMERA_PITCH_UP_MAX: float = 12.0
# 40 degrees: the most the lens may swing in one rendered frame.
const CAM_MAX_YAW_STEP: float = 0.698
# Under 0.6 m of flat distance the lock-on bearing is noise.
const LOCK_YAW_MIN_DIST_SQ: float = 0.36
const CAMERA_PITCH_DOWN_MAX: float = 42.0
var camera_pitch_min: float = -CAMERA_PITCH_DOWN_MAX
var camera_pitch_max: float = CAMERA_PITCH_UP_MAX

# --- First / third person ----------------------------------------------------
# Three things choose the view, in this order: the lock on the HUD button, the
# camera zone the player stands in, and how close the opponent is. Lock-on,
# cut-ins and pause never do, and attacks and dashes hold it where it is.
enum ViewLock { AUTO, TPP, FPP }
const VIEW_LOCK_LABELS: Array[String] = ["AUTO", "TPP", "FPP"]
const CameraZone := preload("res://camera_zone.gd")
const FppRing := preload("res://fpp_ring.gd")
const FPP_BLEND_TIME: float = 0.22
# Render layer carrying the player's own head mask, culled in first person.
const HEAD_MASK_RENDER_LAYER: int = 2
# The head, mask and halo always leave the lens (layer 2). Torso and cloak sit on
# their own layer: shown, they can fill the frame in a leaning pose, so they are
# culled unless Tab 8 "fpp_show_torso" is on. Arms and weapon always stay.
const FPP_HIDDEN_SLOTS: Array[String] = ["Slot_HeadMask_"]
const FPP_TORSO_SLOTS: Array[String] = ["Slot_VeilCloak_", "Slot_UpperGarb_", "Slot_LowerSkirt_"]
const TORSO_RENDER_LAYER: int = 3
const FPP_EYE_LIFT: float = 0.05
# Slightly behind the head's centre so a jab has room to extend into frame;
# further forward when the torso is shown, to get ahead of the collar.
const FPP_EYE_FORWARD: float = -0.02
const FPP_EYE_FORWARD_TORSO: float = 0.2
# Lock-on tilt in first person, in place of the third-person pitch bias.
const FPP_PITCH_BIAS: float = -14.0
const FPP_LOCK_PITCH_UP_MAX: float = 55.0
# The cast pose is authored for a chase camera; first person raises and extends
# the hands into the lens.
const FPP_CAST_LIFT: float = 0.2
const FPP_CAST_PUSH: float = 0.14
var fpp_view_active: bool = false
var fpp_blend: float = 0.0
var camera_zones: Node3D = null
var active_zone: Variant = null
var fpp_ring: Node3D = null
var view_source: String = "proximity" # lock, zone or proximity
var view_rival: Node3D = null
var view_rival_dist: float = -1.0
var view_rival_height: float = 0.0
var view_hold_left: float = 0.0
var view_prox_dwell: float = 0.0
var view_calm_left: float = 0.0
var _view_combat: Node = null
var _face_pending: bool = false
var _view_logged: String = ""
var view_blend_time: float = FPP_BLEND_TIME
# Counts down while the eyelids cross the screen.
var whip_timer: float = 0.0
var whip_duration: float = 0.12
var _fov_base: float = 0.0
var _view_saved: Array = []

func _ready() -> void:
	# Never tilt the capsule. Wall-running rolls VisualRoot and the camera only;
	# a tilted up_direction would make move_and_slide() slide down the wall.
	up_direction = Vector3.UP
	_setup_tilt_pivot()
	# The arm must never collide with its own capsule, or the lens pops inward.
	spring_arm.add_excluded_object(get_rid())
	DirAccess.make_dir_recursive_absolute("user://models")
	DirAccess.make_dir_recursive_absolute("user://vfx")
	DirAccess.make_dir_recursive_absolute("user://assets")
	data_store = CombatDataScript.new()
	data_store.name = "CombatData"
	add_child(data_store)

	light_rig = LightRigScript.new()
	light_rig.name = "LightRig"
	light_rig.player = self
	add_child(light_rig)

	fpp_ring = FppRing.new()
	fpp_ring.name = "FppRing"
	fpp_ring.player = self
	add_child(fpp_ring)
	var look4: Node = load("res://sprite_lab/look4.gd").new() # switch "look4", off by default
	look4.name = "Look4"
	add_child(look4)
	var studio: Node = load("res://studio/wardrobe.gd").new() # studio fighters: whole new bodies on the same moves
	studio.name = "Studio"
	add_child(studio)
	fx_rig = FxRigScript.new()
	fx_rig.name = "FxRig"
	fx_rig.player = self
	add_child(fx_rig)

	dash_vfx = DashVFXScript.new()
	dash_vfx.name = "DashVFX"
	add_child(dash_vfx)

	punch_fx = PunchFx.new()
	punch_fx.setup(self)
	add_child(punch_fx)

	_setup_materials()
	_setup_weapon_rig()
	_register_input_actions()
	# Order matters: profile defaults first, saved values second, then push the saved
	# values back into the shader and proportions. Reversing this silently discarded
	# every saved tunable, because apply_race_by_name() overwrote them.
	apply_race_by_name(active_race_name)
	data_store.load_from_disk(self, combat)
	_register_input_actions()
	_sync_demo_fighter()
	if not data_store.placed_blocks.is_empty():
		dash_vfx.load_serialized_blocks(data_store.placed_blocks)
	apply_character_proportions()
	update_cel_shader(cel_cut_threshold, outline_width, rim_strength)
	update_eye_shader()
	_build_sdf_face_texture()
	_build_tone_textures()
	apply_quality_tier()
	# A saved free-roam session comes back with its 96 m arena and open camera.
	if data_store.tuning_bool("free_roam_enabled", false):
		set_free_roam(true)

	# The camera rig is driven every RENDER frame in _process() (spring follow, FOV
	# kick, wall-run roll). With physics interpolation enabled, writing an
	# interpolated Camera3D outside _physics_process makes 4.7 log
	# "[Physics interpolation] Interpolated Camera3D triggered from outside physics
	# process". Opting the rig out keeps the 120 Hz smoothness (the parent capsule
	# still interpolates the rig's base transform) and silences the warning.
	for cam_node in [camera_pivot, spring_arm, camera]:
		if cam_node:
			(cam_node as Node).physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	if is_desktop_pc():
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

# Not DisplayServer.is_touchscreen_available(): emulate_touch_from_mouse makes
# that report true on a laptop, which silently disabled every PC control.
func is_desktop_pc() -> bool:
	return not OS.has_feature("mobile")

# While the mouse is captured, its emulated touches must not drive the touch pads:
# a left click is an attack, never also a tap-to-jump or a camera drag.
func is_captured_mouse_touch(event: InputEvent) -> bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return false
	return event.device == InputEvent.DEVICE_ID_EMULATION and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED

func _setup_tilt_pivot() -> void:
	if visual_root == null:
		return
	tilt_pivot = Node3D.new()
	tilt_pivot.name = "TiltPivot"
	visual_root.add_child(tilt_pivot)
	for child in visual_root.get_children():
		if child != tilt_pivot:
			child.reparent(tilt_pivot, false)

# -Z forward yaw (radians) for a world direction. A direction with no usable
# horizontal part keeps the fallback instead of snapping to atan2(0, 0).
static func facing_yaw(dir: Vector3, fallback: float) -> float:
	if Vector2(dir.x, dir.z).length_squared() <= 1e-4:
		return fallback
	return atan2(-dir.x, -dir.z)

# Shortest-arc chase with a hard per-frame cap, so neither the +-180 seam nor a
# long frame can read as a snap spin.
static func camera_yaw_step(current: float, target: float, weight: float) -> float:
	var step: float = angle_difference(current, lerp_angle(current, target, clampf(weight, 0.0, 1.0)))
	return wrapf(current + clampf(step, -CAM_MAX_YAW_STEP, CAM_MAX_YAW_STEP), -PI, PI)

# Turn camera and body to look at a world point (teleport-behind moves).
func snap_view_to(point: Vector3) -> void:
	var yaw: float = facing_yaw(point - global_position, deg_to_rad(cam_rot_y))
	cam_rot_y = rad_to_deg(yaw)
	if visual_root:
		visual_root.rotation.y = yaw

# A release can be swallowed by focus loss or a menu; a stale pointer id would
# leave the next finger unable to steer.
func release_touch_pointers() -> void:
	left_touch_id = -1
	right_look_touch_id = -1
	is_left_dragging = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_touch_pointers()

# Procedural iris (eye_shape 0..4), shared by the eye shader and the merged
# fighter shader.
const EYE_GLSL: String = """
uniform int eye_shape = 0;
uniform float eye_hue : hint_range(0.0, 1.0) = 0.98;
uniform float pupil_scale : hint_range(0.3, 2.5) = 1.0;
uniform float glow_str : hint_range(0.2, 5.0) = 1.8;
uniform float awaken : hint_range(0.5, 4.0) = 1.0;

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec3 eye_pattern(vec2 uv) {
	vec2 p = (uv - vec2(0.5)) * 2.0 / max(0.3, pupil_scale);
	float mask = 0.0;
	if (eye_shape == 0) {
		float slit = 1.0 - smoothstep(0.18, 0.38, abs(p.y) + abs(p.x) * 0.25);
		float core = 1.0 - smoothstep(0.08, 0.18, length(p * vec2(2.0, 0.7)));
		mask = max(slit, core);
	} else if (eye_shape == 1) {
		float r = length(p);
		float r1 = smoothstep(0.22, 0.30, r) * (1.0 - smoothstep(0.46, 0.54, r));
		float r2 = smoothstep(0.68, 0.75, r) * (1.0 - smoothstep(0.88, 0.95, r));
		float dc = 1.0 - smoothstep(0.12, 0.18, r);
		mask = max(max(r1, r2), dc);
	} else if (eye_shape == 2) {
		float hb = 1.0 - smoothstep(0.12, 0.24, abs(p.y) + abs(p.x) * 0.14);
		float vb = 1.0 - smoothstep(0.12, 0.24, abs(p.x) + abs(p.y) * 0.14);
		mask = max(hb, vb);
	} else if (eye_shape == 3) {
		float oc = 1.0 - smoothstep(0.65, 0.76, length(p));
		float cc = smoothstep(0.45, 0.55, length(p - vec2(0.28, 0.16)));
		mask = oc * cc;
	} else {
		// 4: Celestial Constellation (@ITSJUAN.NDS) — cyan-white radial iris,
		// one concentric dark ring, six starlight dots around the pupil.
		float r = length(p);
		float glow_r = 1.0 - smoothstep(0.0, 0.62, r);
		float iris = smoothstep(0.16, 0.42, r) * (1.0 - smoothstep(0.50, 0.58, r));
		float core = 1.0 - smoothstep(0.07, 0.17, r);
		float dark_ring = smoothstep(0.42, 0.455, r) * (1.0 - smoothstep(0.50, 0.545, r));
		float stars = 0.0;
		for (int i = 0; i < 6; i++) {
			float a = float(i) * 1.0471975512 + 0.264;
			float rr = 0.34 + 0.055 * float(i % 2);
			vec2 c = vec2(cos(a), sin(a)) * rr;
			stars = max(stars, 1.0 - smoothstep(0.028, 0.062, length(p - c)));
		}
		mask = max(max(iris * 0.85, core), stars);
		mask *= (1.0 - dark_ring * 0.85) * (0.35 + 0.65 * glow_r);
	}
	vec3 base_col = hsv2rgb(vec3(eye_hue, 0.88, 1.0)) * glow_str * awaken;
	vec3 hot_core = vec3(1.0, 0.98, 0.95) * (glow_str * 0.7 * awaken);
	return mix(vec3(0.005, 0.005, 0.01), mix(base_col, hot_core, mask * 0.45), mask);
}
"""

func _setup_materials() -> void:
	var base_code := """
shader_type spatial;
// Unshaded on purpose: all lighting is our own cel math driven by the global key
// from light_rig.gd, so a fighter looks the same from every side of the sun.
render_mode unshaded;
uniform vec4 albedo : source_color = vec4(0.18, 0.20, 0.26, 1.0);
uniform vec4 rim_color : source_color = vec4(0.95, 0.12, 0.18, 1.0);
uniform float cel_cut : hint_range(0.0, 1.0) = 0.45;
uniform float hatch_width : hint_range(0.0, 0.3) = 0.08;
uniform float rim_str : hint_range(0.0, 2.5) = 0.9;

global uniform vec3 anime_key_dir;
global uniform vec4 anime_key_color;
global uniform vec4 anime_shadow_tint;
global uniform vec4 anime_rim_color;
global uniform vec4 anime_terminator_color;
global uniform float anime_backlit;
global uniform vec4 npr_band; // x shadow floor, y band softness, z terminator width
global uniform vec4 npr_rim;  // x width, y strength x, z backlit boost, w key energy
global uniform vec4 npr_cel;  // x mid tone (0 = flat), y rim flat-face guard, z hair ring width, w hair ring strength (ring height = npr_band.w)
#include "res://grade.gdshaderinc"
//FX_LIGHT_GLSL

// Vertex color packing (see build_models.py):
//   R = shadow threshold bias, G = outline weight, B = spec/matcap mask,
//   A = 1.0 on unmasked anime-face skin (enables the SDF face path).
uniform float vertex_bias : hint_range(0.0, 2.0) = 1.0;
uniform float face_sdf_enabled : hint_range(0.0, 1.0) = 0.0;
uniform float face_proxy : hint_range(0.0, 1.0) = 0.0; // A3: 1 = VRM face lit by its clean proxy normals instead of the SDF mask
uniform float face_vrm : hint_range(0.0, 1.0) = 0.0; // VRM face skin: SDF UV comes from COLOR.r / COLOR.b
uniform float face_softness : hint_range(0.01, 0.25) = 0.06;
// Anime face: the SDF threshold moves toward lit, so only a strong side or back light shades the face.
uniform float face_lit_bias : hint_range(0.0, 0.6) = 0.0;
// A5 beast mode (VRM only, set by VrmFighter): x blush, y under-eye tint, z forehead hair shadow, w unused.
uniform vec4 a5_face = vec4(0.0);
// x core shadow (deeper tone inside the shadow), y shadow-side accent rim.
uniform vec4 a5_look = vec4(0.0);
uniform sampler2D sdf_face_tex : source_color, filter_linear, repeat_disable;
uniform vec3 head_forward = vec3(0.0, 0.0, -1.0);
uniform vec3 head_right = vec3(1.0, 0.0, 0.0);

// Merged fighters: one material per model, colour picked per vertex by the
// palette index in UV2.x (data/ink_palette.json). Kinds: 0 cel, 1 gilded rim,
// 2 ash rim, 3 void black, 4 starlight, 5 procedural iris, 6 flat eye glow, 7 hair.
uniform float use_palette = 0.0;
uniform vec4 ink_palette[48] : source_color;
uniform float ink_kind[48];
uniform float hair_rim_boost = 1.0; // kind 7 (VRM hair): stronger rim
// VRM fighters in texture mode: the merged albedo atlas replaces the palette colour (UV = atlas).
uniform float use_albedo_tex = 0.0;
uniform float skin_tex = 0.0; // Block H 1c: a roster fighter with a painted face; its skin (kind 8) reads the atlas too, per material
uniform float face_rim = 1.0; // Block H 1c: share of the back-light rim on face skin (painted roster faces: Tab 8 roster_face_rim), per material
uniform float albedo_floor = 0.0; // lifts pure-black texels (sleeve linings, covered skin) to a deep blue-black
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 gilded_rim : source_color = vec4(1.0, 0.92, 0.55, 1.0);
uniform vec4 ash_rim : source_color = vec4(1.0, 0.85, 0.45, 1.0);
//EYE_GLSL

varying vec4 v_col;
varying vec2 v_uv;
varying vec3 v_obj; // model-space position: the painted cloth folds are radial bands round the body axis
varying flat float v_ink;
varying flat float v_hand; // VRM hands (UV2.y): 1 bare hand (spared by the near-cut), 2 cuff (hidden in first person)

// Block 2A impact dent. Declared identically in the cel and outline shaders so
// both passes read the same per-instance slots and the ink shell dents with the body.
instance uniform vec4 hit_local_pos_rad : instance_index(0);
instance uniform vec4 hit_local_dir_amp : instance_index(1);
instance uniform vec4 hit_rim_params : instance_index(2);
// Block C smear: fist position (w = reach, 0 = off) and motion (w = outline boil).
instance uniform vec4 smear_point : instance_index(6) = vec4(0.0);
instance uniform vec4 smear_vec : instance_index(7) = vec4(0.0);
// First person: own pixels nearer the lens than this are not drawn.
instance uniform float fpp_near : instance_index(8) = 0.0;
// First person: x sleeve-cap band (m), y outline taper length (m), z outline width kept at the cut edge (0..1).
instance uniform vec4 fpp_cut_params : instance_index(9) = vec4(0.0);
// Block 0 hit flash: rgb = flat flash colour, a = amount (0 = off). Cel shader only.
instance uniform vec4 hit_flash : instance_index(3);
// Character look: rgb + mix weight. Zero (unset) leaves the material's own rim.
instance uniform vec4 char_rim : instance_index(4) = vec4(0.0);
// Per-fighter key light (A3): xyz = world direction toward the light, w = 1 when set. Zero extra real lights.
instance uniform vec4 fighter_key : instance_index(11) = vec4(0.0);
global uniform vec4 npr_strive; // x cel threshold, y vertex bias strength, z 1 = threshold + bias cel, 0 = legacy cel, w 1 = tone ramp
instance uniform float fighter_ramp : instance_index(12) = 0.0; // which ramp block this fighter reads (standard / phase 2 / soft)
uniform sampler2D tone_ramp : filter_nearest, repeat_disable;
uniform vec2 ramp_dims = vec2(4.0, 3.0);
uniform sampler2D matcap_tex : source_color, filter_linear, repeat_disable;
uniform float matcap_strength : hint_range(0.0, 2.0) = 0.0;
global uniform vec4 anime_hatch; // x density, yz direction
// Block S "Ink Comic" preset. Its fragment code (//IC_*) is compiled in only while Tab 8 `ink_comic` is on.
uniform vec4 ic_skin_lit : source_color = vec4(0.851, 0.741, 0.690, 1.0);
uniform vec4 ic_skin_shade : source_color = vec4(0.541, 0.439, 0.463, 1.0);
uniform vec4 ic_cloth_lit : source_color = vec4(0.059, 0.055, 0.078, 1.0);
uniform vec4 ic_cloth_shade : source_color = vec4(0.020, 0.020, 0.031, 1.0);
uniform vec4 ic_accent : source_color = vec4(0.404, 0.227, 0.208, 1.0);
uniform vec4 ic_rim : source_color = vec4(0.851, 0.741, 0.690, 1.0);
uniform vec4 ic_ink_fill : source_color = vec4(0.043, 0.039, 0.047, 1.0);
uniform vec4 ic_params = vec4(1.5, 0.18, 0.3, 0.55); // x inner rim px @1080p, y dark cloth luma, z accent saturation, w accent shadow
uniform vec4 ic_hatch = vec4(26.0, 0.22, 0.45, 0.0); // x hatch lines per metre, y ink share, z other shadow brightness, w skin hatch
uniform vec2 ic_hatch_dir = vec2(0.7071, 0.7071);
uniform float ic_own_accent = 0.0; // 1 = a roster fighter keeps its own accent colour (Varkhen's ember) in Ink Comic; per material, not shared
uniform float ic_own_skin = 0.0; // 1 = a roster fighter keeps his own (painted) skin in Ink Comic, shaded by the look's lit/shade ratio; per material
uniform vec4 ic_skin_tint : source_color = vec4(1.0); // per material: own skin x this in Ink Comic (the albedo is compensated for the arena key, Ink Comic has none)
//IC2_UNIFORMS

void vertex() {
	v_col = COLOR;
	v_uv = UV;
	v_obj = VERTEX;
//TARGET_VERT
	v_ink = UV2.x;
	v_hand = UV2.y;
	if (smear_point.w > 0.0) {
		vec3 rel = VERTEX - smear_point.xyz;
		float near = 1.0 - smoothstep(smear_point.w * 0.6, smear_point.w, length(rel));
		float back = smoothstep(0.04, -0.05, dot(rel, normalize(smear_vec.xyz + vec3(0.00001))));
		VERTEX -= smear_vec.xyz * near * back;
	}
	if (hit_local_dir_amp.w != 0.0) {
		float rad = max(hit_local_pos_rad.w, 0.001);
		float dist = distance(VERTEX, hit_local_pos_rad.xyz);
		float push = 1.0 - smoothstep(0.0, rad, dist);
		float rim_ring = smoothstep(rad * 0.55, rad, dist) * (1.0 - smoothstep(rad, rad * max(hit_rim_params.y, 1.01), dist));
		VERTEX += hit_local_dir_amp.xyz * hit_local_dir_amp.w * push;
		VERTEX += normalize(NORMAL) * rim_ring * hit_local_dir_amp.w * hit_rim_params.x;
	}
}

void fragment() {
//NEAR_CUT
	vec3 base = albedo.rgb;
	vec3 rim_src = rim_color.rgb;
	int kind = 0;
	if (use_palette > 0.5) {
		int slot = clamp(int(v_ink + 0.5), 0, 47);
		base = ink_palette[slot].rgb;
		kind = int(ink_kind[slot] + 0.5);
		if (use_albedo_tex > 0.5 && (kind != 8 || skin_tex > 0.5)) {
			vec3 tex = texture(albedo_tex, v_uv).rgb;
//LOW_CUT{
			// Painted folds: the local average as a flat colour, with hard dark shapes where the texel is darker than it.
			// Painted skin keeps its own shapes (no fold filter): one condition, no extra branch on the phone.
			vec3 avg = textureLod(albedo_tex, v_uv, 4.0).rgb;
			float dark = step(dot(tex, vec3(0.299, 0.587, 0.114)), dot(avg, vec3(0.299, 0.587, 0.114)) * npr_ref2.w);
			tex = mix(tex, avg * mix(1.0, 0.5, dark), npr_ref2.z * float(kind != 8));
//LOW_CUT}
			base = tex;
		}
		float floor_k = 1.0;
//IC2_FLOOR
		base = max(base, vec3(albedo_floor * 0.9, albedo_floor * 0.9, albedo_floor * 1.15) * floor_k);
	}
	if (kind < 3 || kind > 6) {
		base = ref_desat(base);
	}
	if (kind == 1) {
		rim_src = gilded_rim.rgb;
	} else if (kind == 2) {
		rim_src = ash_rim.rgb;
	}
	if (kind == 3 || kind == 4) {
		ALBEDO = base;
	} else if (kind == 5) {
		ALBEDO = eye_pattern(v_uv);
	} else if (kind == 6) {
		ALBEDO = pow(hsv2rgb(vec3(eye_hue, 0.88, 1.0)), vec3(2.2));
	} else {
		vec3 v = normalize(VIEW);
		vec3 n = dot(NORMAL, NORMAL) > 0.0001 ? normalize(NORMAL) : v; // a degenerate normal must not turn the pixel black (NaN)
		vec3 key_w = fighter_key.w > 0.5 ? normalize(fighter_key.xyz) : anime_key_dir;
		vec3 l = normalize((VIEW_MATRIX * vec4(key_w, 0.0)).xyz);
		float boost = npr_rim.z * anime_backlit;
//IC_DECL

		// Painted shadow: tinted, with a floor so no surface can reach pure black.
		vec3 hue = anime_shadow_tint.rgb / max(max(anime_shadow_tint.r, anime_shadow_tint.g), max(anime_shadow_tint.b, 0.001));
		vec3 shade_old = max(base * mix(vec3(1.0), hue, 0.8) * 0.28, hue * npr_band.x);
		vec3 shade = ref_shade(base, shade_old);
		if (kind == 7) {
			shade = mix(shade_old, shade, 0.3); // pale hair stays pale in shadow
		}
		shade *= 1.0 + boost * 0.8;
		vec3 lit = max(base * anime_key_color.rgb * npr_rim.w, shade * 1.8);
//LOW_CUT{
		// Painted folds on dark cloth: hard radial bands. The lit plane is lifted a little, the fold between planes drops to shadow.
		if (npr_ref2.z > 0.0 && (kind < 3 || kind > 8) && dot(base, vec3(0.299, 0.587, 0.114)) < 0.2) {
			float ang = atan(v_obj.x, v_obj.z);
			float band = sin(ang * 7.0 + sin(v_obj.y * 5.0 + ang * 2.0) * 1.7 + v_obj.y * 2.2);
			float fold = step(0.35, band);
			vec3 plane = lit + vec3(0.04, 0.04, 0.055) * npr_ref2.z;
			lit = mix(plane, max(shade * 1.5, base), fold * npr_ref2.z);
		}
//LOW_CUT}

		vec3 color;
		// Unmasked anime face: a horizontally shifted SDF mask, so the shadow edge
		// follows the light instead of the topology. World XZ, so camera pitch cannot move it.
		if ((face_sdf_enabled > 0.5 || face_vrm > 0.5) && face_proxy < 0.5 && v_col.a > 0.5) {
			vec2 key_flat = normalize(key_w.xz + vec2(0.00001, 0.0));
			float f_dot_l = dot(normalize(head_forward.xz + vec2(0.0, 0.00001)), key_flat);
			float r_dot_l = dot(normalize(head_right.xz + vec2(0.00001, 0.0)), key_flat);
			vec2 face_uv = face_vrm > 0.5 ? vec2(v_col.r, v_col.b) : v_uv;
			vec2 suv = vec2(r_dot_l > 0.0 ? 1.0 - face_uv.x : face_uv.x, face_uv.y);
			float thresh = 0.5 - f_dot_l * 0.5 - face_lit_bias;
			float sdf = texture(sdf_face_tex, suv).r;
			float face_lit = step(0.5, smoothstep(thresh - face_softness, thresh + face_softness, sdf));
			color = mix(shade * 1.25, lit, face_lit);
//IC_BAND_FACE
			if (face_vrm > 0.5) {
				color = a5_face.x + a5_face.y + a5_face.z > 0.0 ? min(color, vec3(1.0)) : color; // a blown-out face would hide every painted shape
				// A5: flat painted face shapes in the face-local coordinates (u across, v down). Hard edges, no gradients.
				float side = abs(face_uv.x - 0.5);
				float cheek = step(length(vec2(side - 0.16, (face_uv.y - 0.77) * 1.2)), 0.05);
				float under = step(abs(face_uv.y - 0.69), 0.013) * step(0.07, side) * step(side, 0.2);
				float fringe = step(face_uv.y, 0.34 + 0.025 * sin(face_uv.x * 21.0) + 0.015 * sin(face_uv.x * 53.0));
				color = mix(color, vec3(0.93, 0.46, 0.52) * (0.35 + 0.65 * min(dot(color, vec3(0.333)), 1.0)), cheek * a5_face.x * 0.6);
				color = mix(color, color * vec3(0.55, 0.45, 0.75), under * a5_face.y);
				color = mix(color, shade * 0.85, fringe * a5_face.z);
			}
		} else {
			// Armor / cloth / masked head: 2-band cel with diagonal ink hatch.
			float bias = mix(1.0, v_col.r * 2.0, clamp(vertex_bias, 0.0, 1.0));
			float ndl = clamp(dot(n, l) * bias, 0.0, 1.0);
			// Under a grade: harder edge, bigger shadow.
			float soft = max(npr_band.y * (1.0 - grade_strength), 0.0001);
			float cut = cel_cut + grade_shadow_crush * 1.5;
			if (npr_strive.z > 0.5) {
				// Threshold + bias map: R 0.5 neutral, below = crevice (shadow sooner), above = highlight. Face skin keeps R for its coordinates.
				float bias_map = v_col.a > 0.5 ? 0.5 : mix(0.5, v_col.r, clamp(vertex_bias, 0.0, 1.0));
				ndl = clamp(dot(n, l), 0.0, 1.0);
				cut = npr_strive.x + (0.5 - bias_map) * npr_strive.y + grade_shadow_crush * 1.5;
			}
			float ramp_v = -1.0;
//LOW_CUT{
			if (npr_strive.z > 0.5 && npr_strive.w > 0.5) {
				// Tone ramp (A3 part 2): half-Lambert of the dot shifted by threshold and bias, so the ramp's edge sits at 0.5.
				float dot_v = dot(n, l) - cut;
				float hl = clamp(dot_v * 0.5 + 0.5, 0.01, 0.99);
				float rtype = kind == 8 ? 0.0 : (kind == 7 ? 2.0 : (kind == 1 ? 3.0 : 1.0));
				ramp_v = texture(tone_ramp, vec2((rtype + 0.5) / ramp_dims.x, (fighter_ramp + hl) / ramp_dims.y)).r;
				ndl = dot_v + cut; // keep ndl meaningful for the hatch and terminator maths below
			}
//LOW_CUT}
//IC_BAND_BODY
			float hatch = anime_hatch.x > 0.0 ? step(0.0, sin(dot(FRAGCOORD.xy, anime_hatch.yz) * 1.35 * anime_hatch.x)) : 1.0;
			float edge = cut + hatch_width;
			color = mix(shade, mix(shade, lit, hatch * npr_cel.x), smoothstep(cut - soft, cut + soft, ndl));
			color = mix(color, lit, smoothstep(edge - soft, edge + soft, ndl));
			// Terminator: the warm sub-surface line on the lit side of the edge.
			if (npr_band.z > 0.0 && ndl >= edge && ndl < edge + npr_band.z) {
				color = lit * mix(vec3(1.0), anime_terminator_color.rgb * 1.6, 0.7);
			}
//LOW_CUT{
			if (ramp_v >= 0.0) {
				color = mix(shade, lit, ramp_v);
				if (ramp_v > 0.5 && ndl >= cut && ndl < edge) {
					color = mix(shade, lit, hatch * npr_cel.x);
				}
				if (npr_band.z > 0.0 && ndl >= edge && ndl < edge + npr_band.z && ramp_v > 0.5) {
					color = lit * mix(vec3(1.0), anime_terminator_color.rgb * 1.6, 0.7);
				}
			}
			// A5: a deeper core tone well inside the shadow (two-tone shadow: base shade + core).
			if (a5_look.x > 0.0 && ndl < cut - 0.3) {
				color = mix(color, color * 0.45, a5_look.x);
			}
//LOW_CUT}
		}

		// Block 0 fake VFX lights: two hard bands, world space, from fx_rig.gd.
		vec3 fx_wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 fx_wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
		color += fx_lights_total(fx_wp, fx_wn) * 0.8;

		// B = metallic mask: stepped highlight on iron, gold and the visor only.
		float spec = step(0.88, pow(max(dot(n, normalize(l + v)), 0.0), 16.0)) * ((face_vrm > 0.5 || face_proxy > 0.5) && v_col.a > 0.5 ? 0.0 : v_col.b);
		color = mix(color, anime_key_color.rgb * (base * 3.0 + 0.25), spec);
//LOW_CUT{
		// View-space MatCap on the same mask (armour, gold, gloss): a stepped lobe from one small texture.
		float gloss = ((face_vrm > 0.5 || face_proxy > 0.5) && v_col.a > 0.5) ? 0.0 : v_col.b;
		if (matcap_strength > 0.0 && gloss > 0.01) {
			color += texture(matcap_tex, n.xy * 0.5 + 0.5).rgb * anime_key_color.rgb * gloss * matcap_strength;
		}
//LOW_CUT}

		// Rim reads as a back light: only on the side away from the key, unless the
		// camera is staring into the sun, when the whole silhouette glows.
		float fres = 1.0 - clamp(dot(n, v), 0.0, 1.0);
		// A grade's rim is thinner and brighter.
		float rim = step(1.0 - npr_rim.x * (1.0 + boost * 0.5) * (1.0 - 0.45 * grade_rim_boost), fres);
		// A flat face seen edge-on has a constant fres, so the whole face would glow (white shards on sleeves and
		// skirts). A real silhouette changes fast across the pixel: keep the rim only where it does.
		rim *= mix(1.0, smoothstep(0.004, 0.03, fwidth(fres)), npr_cel.y);
		// A painted roster face: its sphere normals put the whole jaw in the rim; the sheet's face has none.
		rim *= mix(1.0, face_rim, step(0.5, v_col.a) * step(0.5, face_vrm));
		float away = max(1.0 - smoothstep(0.1, 0.45, dot(n, l)), anime_backlit);
		vec3 rim_tone = mix(mix(anime_rim_color.rgb, rim_src, 0.55), pow(char_rim.rgb, vec3(2.2)), char_rim.a);
		rim_tone = mix(rim_tone, grade_rim.rgb * grade_rim.rgb, grade_strength);
		float kind_rim = (kind == 7) ? hair_rim_boost : 1.0;
		// Hair: one hard angel-ring band where the normal faces the camera's up direction.
		if (kind == 7) {
			float up_dot = dot(n, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz));
			float ring = step(abs(up_dot - npr_band.w), npr_cel.z) * npr_cel.w;
			color = mix(color, mix(base, vec3(1.0), 0.65), ring);
		}
		float shadow_rim = rim * (1.0 - smoothstep(-0.1, 0.3, dot(n, l))) * a5_look.y;
		ALBEDO = color + rim_tone * (kind_rim * rim * away * rim_str * npr_rim.y * (1.0 + boost) * 0.45 * (1.0 + 1.6 * grade_rim_boost)) + rim_src * shadow_rim * 0.55;
//IC_FRAG
	}
	if (hit_flash.a > 1.5) {
		// C1 stage 3: the impact frame. The fighter drops to flat 1-bit black and white for a couple of frames.
		ALBEDO = vec3(step(0.3, dot(ALBEDO, vec3(0.299, 0.587, 0.114))));
	} else if (hit_flash.a > 0.001) {
		ALBEDO = mix(ALBEDO, hit_flash.rgb, hit_flash.a);
	}
	ALBEDO = GRADE_VIEW(ALBEDO);
}
"""
	var outline_code := """
shader_type spatial;
render_mode cull_front, unshaded;
global uniform vec4 npr_outline; // x px, y min px, z max px (at 1080p), w tint
global uniform vec4 anime_outline_color;
#include "res://grade.gdshaderinc"
// Character look: rgb ink colour, a = width multiplier. Zero = region default.
instance uniform vec4 char_outline : instance_index(5) = vec4(0.0);
uniform float width_mult = 1.0;
// Ink sketch experiment (off = zeros): x uneven line weight, y boil amplitude (m), z boil step (changes every held frame).
uniform vec4 sketch_ink = vec4(0.0);
// VRM hands (UV2.y) in first person: thicker ink, and never near-cut.
uniform float hand_boost = 1.0;
varying flat float v_hand;
varying float v_away; // view-space facing of the ink shell: < 0 = a back face turned fully away (open sleeve ends, hair cards)
uniform float hull_cull : hint_range(0.0, 1.0) = 0.4;
uniform float ink_push = 0.0; // metres the hull is pushed away from the camera in close-ups (per-vertex share baked in UV2.y's fraction)
uniform float dist_falloff : hint_range(0.0, 1.0) = 0.0;
// Block S "Ink Comic": one ink colour, constant screen width (//IC_INK_* compiled in only while the preset is on).
uniform vec4 ic_ink : source_color = vec4(0.043, 0.039, 0.047, 1.0);
uniform float ic_ink_px = 2.6;
//IC2_INK_UNIFORMS
// Block 2A impact dent. Declared identically in the cel and outline shaders so
// both passes read the same per-instance slots and the ink shell dents with the body.
instance uniform vec4 hit_local_pos_rad : instance_index(0);
instance uniform vec4 hit_local_dir_amp : instance_index(1);
instance uniform vec4 hit_rim_params : instance_index(2);
// Block C smear: fist position (w = reach, 0 = off) and motion (w = outline boil).
instance uniform vec4 smear_point : instance_index(6) = vec4(0.0);
instance uniform vec4 smear_vec : instance_index(7) = vec4(0.0);
// First person: own pixels nearer the lens than this are not drawn.
instance uniform float fpp_near : instance_index(8) = 0.0;
// First person: x sleeve-cap band (m), y outline taper length (m), z outline width kept at the cut edge (0..1).
instance uniform vec4 fpp_cut_params : instance_index(9) = vec4(0.0);
void vertex() {
	v_hand = UV2.y;
	if (hit_local_dir_amp.w != 0.0) {
		float rad = max(hit_local_pos_rad.w, 0.001);
		float dist = distance(VERTEX, hit_local_pos_rad.xyz);
		float push = 1.0 - smoothstep(0.0, rad, dist);
		float rim_ring = smoothstep(rad * 0.55, rad, dist) * (1.0 - smoothstep(rad, rad * max(hit_rim_params.y, 1.01), dist));
		VERTEX += hit_local_dir_amp.xyz * hit_local_dir_amp.w * push;
		VERTEX += normalize(NORMAL) * rim_ring * hit_local_dir_amp.w * hit_rim_params.x;
	}
	if (smear_point.w > 0.0) {
		vec3 rel = VERTEX - smear_point.xyz;
		float near = 1.0 - smoothstep(smear_point.w * 0.6, smear_point.w, length(rel));
		float back = smoothstep(0.04, -0.05, dot(rel, normalize(smear_vec.xyz + vec3(0.00001))));
		VERTEX -= smear_vec.xyz * near * back;
		VERTEX += NORMAL * sin(dot(VERTEX, vec3(91.0, 57.0, 73.0)) + floor(TIME * 24.0) * 2.1) * smear_vec.w * near;
	}
	if (sketch_ink.y > 0.0) {
		float boil = fract(sin(dot(floor(VERTEX * 14.0) + vec3(sketch_ink.z), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		VERTEX += NORMAL * (boil - 0.5) * 2.0 * sketch_ink.y;
	}
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 view_n = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	v_away = dot(view_n, normalize(-view_pos.xyz));
	// Close-ups: push the hull away along the view ray so it never clips the lens. UV2.y = hand flag + 0.4 * (this vertex's share).
	float near_k = smoothstep(1.4, 0.35, length(view_pos.xyz));
	view_pos.xyz += normalize(view_pos.xyz) * ink_push * (0.25 + 0.75 * clamp(fract(UV2.y + 0.0001) / 0.4, 0.0, 1.0)) * near_k;
	// A hair further from the lens, so lines never poke through front faces.
	view_pos.z -= 0.012;
	vec4 clip = PROJECTION_MATRIX * view_pos;
	// Extrude in screen space: constant pixel width at any distance and angle.
	vec2 dir = (mat2(PROJECTION_MATRIX[0].xy, PROJECTION_MATRIX[1].xy) * view_n.xy) * VIEWPORT_SIZE;
	float len = length(dir);
	if (len > 0.0001 && width_mult > 0.0) {
		float falloff = mix(1.0, clamp(6.0 / max(-view_pos.z, 0.1), 0.5, 2.0), dist_falloff);
		// First person: the ink thins toward the sleeve end so the cut edge carries no heavy ring.
		float taper = 1.0;
		if (fpp_near > 0.0 && fpp_cut_params.y > 0.0 && v_hand < 0.5) {
			float from_cut = length(VERTEX) - (fpp_near + 0.16);
			taper = mix(clamp(fpp_cut_params.z, 0.0, 1.0), 1.0, smoothstep(0.0, fpp_cut_params.y, from_cut));
		}
		float px = clamp(npr_outline.x * width_mult * falloff, npr_outline.y, npr_outline.z) * COLOR.g * (char_outline.a > 0.0 ? char_outline.a : 1.0) * (1.0 + 0.6 * grade_strength) * (1.0 + step(0.5, v_hand) * step(v_hand, 1.5) * (fpp_near != 0.0 ? hand_boost - 1.0 : 0.0)) * taper;
		px *= 1.0 + sketch_ink.x * 0.8 * sin(dot(VERTEX, vec3(23.0, 17.0, 29.0)) + sin(VERTEX.y * 41.0));
//IC_INK_PX
		// Pixels are authored at 1080p, so a lower render scale keeps the same look.
		clip.xy += (dir / len) * px * (VIEWPORT_SIZE.y / 1080.0) * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	if (npr_outline.z <= 0.0001) {
		clip = vec4(2.0, 2.0, 2.0, 1.0); // a max width of 0 switches the ink pass off (nothing is rasterised)
	}
	POSITION = clip;
}
void fragment() {
//NEAR_CUT
//HULL_CULL
	ALBEDO = GRADE_VIEW((char_outline.a > 0.0 ? pow(char_outline.rgb, vec3(2.2)) : anime_outline_color.rgb) * (0.35 + npr_outline.w * 22.0));
//IC_INK_FRAG
}
"""
	# `discard` costs phones their early depth test even when the branch is never
	# taken, so only the first-person variants contain it.
	_cel_src = base_code.replace("//EYE_GLSL", EYE_GLSL).replace("//FX_LIGHT_GLSL", FxRigScript.LIGHT_GLSL)
	_ink_src = outline_code
	outline_mat = ShaderMaterial.new()
	outline_mat.shader = Shader.new()
	# VRM fighters: their cloth is single sided and open at the cuffs, so the ink shell must not paint the inside of a sleeve black.
	vrm_outline_mat = ShaderMaterial.new()
	vrm_outline_mat.shader = Shader.new()
	anime_mat = ShaderMaterial.new()
	anime_mat.shader = Shader.new()
	anime_mat.next_pass = outline_mat
	_cut_shader = Shader.new()
	_cut_outline_shader = Shader.new()
	_compile_fighter_shaders()
	_cut_mats.clear()
	var eye_code := "shader_type spatial;\nrender_mode unshaded, cull_disabled;\n#include \"res://grade.gdshaderinc\"\n" + EYE_GLSL + "void fragment() { ALBEDO = GRADE_VIEW(eye_pattern(UV)); }\n"
	eye_mat = ShaderMaterial.new()
	eye_mat.shader = Shader.new()
	eye_mat.shader.code = eye_code
	update_eye_shader()
	update_cel_shader(cel_cut_threshold, outline_width, rim_strength)
	if body_mesh: body_mesh.set_surface_override_material(0, anime_mat)
	if visor_mesh: visor_mesh.set_surface_override_material(0, anime_mat)
	# Low-poly self-shadows flicker the cel bands; the outline already reads the
	# silhouette, so characters stop casting onto themselves.
	if body_mesh: body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if visor_mesh: visor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Procedural 64x64 anime face SDF: a lit cheek/nose ramp that the light() branch
# samples horizontally. Drop res://assets/sdf_face.png in to override it.
func _build_sdf_face_texture() -> void:
	if not anime_mat: return
	# `tex_size`, not `size`: BaseMaterial3D owns `size`, and 4.7.2 flags the local
	# as SHADOWED_VARIABLE_BASE_CLASS.
	var tex_size := 64
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	for y in range(tex_size):
		for x in range(tex_size):
			var u := (float(x) + 0.5) / float(tex_size)
			var v := (float(y) + 0.5) / float(tex_size)
			var cx := absf(u - 0.5) * 2.0
			var nose := 1.0 - smoothstep(0.0, 0.16, absf(cx - 0.02))
			var cheek := smoothstep(0.34, 0.86, cx)
			var brow := smoothstep(0.28, 0.10, v)
			var lit := clampf(1.0 - maxf(nose * 0.55, cheek * 0.75) - brow * 0.35, 0.0, 1.0)
			img.set_pixel(x, y, Color(lit, lit, lit, 1.0))
	sdf_face_tex = ImageTexture.create_from_image(img)
	var external := "res://assets/sdf_face.png"
	if ResourceLoader.exists(external):
		var ext = load(external)
		if ext is Texture2D:
			sdf_face_tex = ext as Texture2D
	anime_mat.set_shader_parameter("sdf_face_tex", sdf_face_tex)

# A3 part 2: the tone ramp and the MatCap, one small texture each.
var tone_ramp_tex: Texture2D = null
var matcap_tex: Texture2D = null

func _build_tone_textures() -> void:
	if not anime_mat:
		return
	tone_ramp_tex = RampLibrary.build_ramp_texture()
	matcap_tex = ImageTexture.create_from_image(RampLibrary.build_matcap_image())
	anime_mat.set_shader_parameter("tone_ramp", tone_ramp_tex)
	anime_mat.set_shader_parameter("ramp_dims", RampLibrary.ramp_dims())
	anime_mat.set_shader_parameter("matcap_tex", matcap_tex)

func _push_head_basis() -> void:
	if not anime_mat or a4_pose_locked(): return
	var b: Basis = visual_root.global_basis if visual_root else global_basis
	var fwd := -b.z
	var right := b.x
	# Epsilon-cached: 1e-6 squared is ~0.06 degrees, far below a visible SDF
	# shift, so animation still drives the uniform while idle ticks cost nothing.
	if fwd.distance_squared_to(_head_fwd_applied) > 0.000001:
		_head_fwd_applied = fwd
		anime_mat.set_shader_parameter("head_forward", fwd)
	if right.distance_squared_to(_head_right_applied) > 0.000001:
		_head_right_applied = right
		anime_mat.set_shader_parameter("head_right", right)
	# The Void Wanderer's skin is its own cel copy, so it needs the same basis.
	var skin = _cel_mat_cache.get("animefaceskin", null)
	if skin != null:
		(skin as ShaderMaterial).set_shader_parameter("head_forward", fwd)
		(skin as ShaderMaterial).set_shader_parameter("head_right", right)
	for merged in [_ink_mat, _ink_bare_mat]:
		if merged != null:
			merged.set_shader_parameter("head_forward", fwd)
			merged.set_shader_parameter("head_right", right)
	for k in _cel_mat_cache.keys():
		if str(k).begins_with("vrm:") and _cel_mat_cache[k] is ShaderMaterial:
			(_cel_mat_cache[k] as ShaderMaterial).set_shader_parameter("head_forward", fwd)
			(_cel_mat_cache[k] as ShaderMaterial).set_shader_parameter("head_right", right)

const GOTHIC_ECLIPSE: int = 2
const GOTHIC_LOW_SCALE: float = 0.55

# The 3D render scale this tier and this arena ask for. Gothic Eclipse is the slowest arena on a LOW phone and gets a smaller one.
func base_render_scale() -> float:
	var tier: int = data_store.quality_tier_index()
	var wanted: float = clampf(data_store.tuning_get("render_scale", float(data_store.tier_profile(tier)["scale"])), 0.5, 1.0)
	if tier == 0 and current_region_index() == GOTHIC_ECLIPSE and data_store.tuning_bool("low_scale_055", true):
		wanted = minf(wanted, GOTHIC_LOW_SCALE)
	# TARGET on a big screen (4590 x 2580 on the laptop): the 3D picture has this many lines at most, the HUD keeps them all.
	var lines: float = data_store.tuning_get("target_lines", 1440.0)
	var tall: float = float(get_window().size.y) if is_inside_tree() else 0.0
	if tier == 4 and lines > 0.0 and tall > lines:
		wanted = clampf(minf(wanted, lines / tall), 0.25, 1.0)
	return wanted

func _watch_window() -> void:
	if not get_window().size_changed.is_connected(apply_render_scale):
		get_window().size_changed.connect(apply_render_scale)

# Also called on every arena change. While the governor runs it owns the scale and starts from base_render_scale().
func apply_render_scale() -> void:
	if is_inside_tree():
		_watch_window()
	var vp := get_viewport()
	if vp != null and data_store != null:
		vp.scaling_3d_scale = scale_override if scale_override > 0.0 else base_render_scale()

# Applies the selected quality tier to the live viewport, sun, fog, outline
# material, afterimages and debris budget. Called on boot and whenever tab 8
# changes quality_tier, so it doubles as the live preview for the sliders.
func apply_quality_tier() -> void:
	if not data_store: return
	var tier: int = clampi(int(round(data_store.tuning_get("quality_tier", 2.0))), 0, CombatData.QUALITY_TIERS.size() - 1)
	var prof: Dictionary = data_store.tier_profile(tier)
	# Look defaults follow a tier CHANGE only, so a Tab 8 override survives reboot.
	if int(data_store.tuning_get("tier_stamp_npr", -1.0)) != tier:
		data_store.tuning["tier_stamp_npr"] = tier
		data_store.tuning["npr_terminator_enabled"] = tier > 0
	apply_render_scale()
	var vp := get_viewport()
	if vp:
		# Bare int -> enum is INT_AS_ENUM_WITHOUT_CAST; msaa is a Viewport.MSAA.
		vp.msaa_3d = int(prof["msaa"]) as Viewport.MSAA
	var sun := get_node_or_null("../DirectionalLight3D") as DirectionalLight3D
	if sun:
		sun.shadow_enabled = bool(prof["shadow"])
	var we := get_node_or_null("../WorldEnvironment") as WorldEnvironment
	if we and we.environment:
		we.environment.fog_enabled = bool(prof["fog"])
	# Fighters keep their ink on LOW (the anime read needs it); the arena hull lines stay a tier setting.
	var fighter_ink: bool = bool(prof["outline"]) or (tier == 0 and data_store.tuning_bool("low_fighter_ink", true))
	if anime_mat:
		anime_mat.next_pass = outline_mat if fighter_ink else null
	ArenaCelScript.set_outlines(bool(prof["outline"]))
	ArenaCelScript.set_low(tier == 0 and data_store.tuning_bool("perf_low_arena", true))
	var simple: bool = tier == 0 and data_store.tuning_bool("perf_low_simple_cel", false)
	if simple != low_cel_on:
		low_cel_on = simple
		_compile_fighter_shaders()
	_quality_afterimage_ok = bool(prof["afterimage"])
	afterimage_enabled = afterimage_profile and _quality_afterimage_ok
	_sync_cel_materials()
	if dash_vfx:
		dash_vfx.debris_cap = int(prof["debris"])
		if not afterimage_enabled:
			dash_vfx.clear_afterimages()
		_push_water()
	_push_fx_budget()
	_applied_tier = tier
	push_perf_lod()
	print("QUALITY_TIER_APPLIED: %s scale=%.2f debris=%d" % [str(prof["label"]), vp.scaling_3d_scale if vp else 1.0, int(prof["debris"])])

# Simple clouds and lighter floor hatching: always on LOW, and on any tier when
# the governor is shedding heat.
func push_perf_lod() -> void:
	perf_cheap_on = lod_override or (data_store != null and bool(data_store.tier_profile(data_store.quality_tier_index())["cheap"]))
	RenderingServer.global_shader_parameter_set("perf_cheap", 1.0 if perf_cheap_on else 0.0)

# V9 Wave 1: the user picks a tier and OWNS it. Locking the choice disarms the
# thermal guard (otherwise the next 4 s dip would silently undo the pick) and
# persists through the merged user://dev_profile.json writer.
func set_user_quality_tier(tier: int) -> void:
	if data_store == null:
		return
	var locked_tier: int = clampi(tier, 0, CombatData.QUALITY_TIERS.size() - 1)
	data_store.tuning["quality_tier"] = locked_tier
	data_store.tuning["quality_user_locked"] = true
	data_store.tuning["thermal_guard_enabled"] = false
	thermal_low_accum = 0.0
	thermal_step_cooldown = 0.0
	thermal_status = ""
	thermal_status_timer = 0.0
	_thermal_guard_was_on = false
	apply_quality_tier()
	data_store.save_to_disk(self, combat)

# --- V8 Task 2: Step-Down-Only Mobile Thermal Auto-Guard ---------------------
# Fed the measured frame rate from the live physics tick. Sustained low FPS steps
# ONE tier down and arms a 10 s cooldown; the accumulator only resets once the
# device clears floor + 5 FPS, so a device hovering on the floor cannot ratchet
# itself down. Returns true only on the tick that actually stepped.
func tick_thermal_guard(dt: float, measured_fps: float) -> bool:
	if thermal_status_timer > 0.0:
		thermal_status_timer = maxf(0.0, thermal_status_timer - dt)
	if data_store == null:
		return false
	var guard_on: bool = data_store.tuning_bool("thermal_guard_enabled", false)
	# Turning the guard ON is the explicit hand-off of tier control, so it releases
	# a manual lock exactly once. While the lock is held the guard stays inert.
	if guard_on and not _thermal_guard_was_on:
		data_store.tuning["quality_user_locked"] = false
	_thermal_guard_was_on = guard_on
	if not guard_on:
		thermal_low_accum = 0.0
		thermal_status = ""
		return false
	if data_store.tuning_bool("quality_user_locked", false):
		thermal_low_accum = 0.0
		return false
	var tree := get_tree()
	if tree != null and tree.paused:
		return false
	if measured_fps <= 0.0:
		# No sample yet (first frames, or a headless run): never a slow device.
		return false
	if thermal_step_cooldown > 0.0:
		thermal_step_cooldown = maxf(0.0, thermal_step_cooldown - dt)
	var tier_now: int = data_store.quality_tier_index()
	if tier_now <= 0:
		# LOW is the floor of the ladder: nothing left to give up.
		thermal_low_accum = 0.0
		return false
	var floor_fps: float = data_store.tuning_get("thermal_fps_floor", 75.0)
	if measured_fps >= floor_fps + THERMAL_RECOVER_BAND:
		# A clean window clears the debt, so an old dip can never stack with a new one.
		thermal_low_accum = 0.0
		return false
	if measured_fps >= floor_fps:
		# Inside the hysteresis band the accumulator only decays, never grows.
		thermal_low_accum = maxf(0.0, thermal_low_accum - dt)
		return false
	thermal_low_accum += maxf(0.0, dt)
	if thermal_low_accum < THERMAL_LOW_HOLD or thermal_step_cooldown > 0.0:
		return false
	var next_tier: int = maxi(0, tier_now - 1)
	data_store.tuning["quality_tier"] = next_tier
	data_store.tuning["render_scale"] = float(data_store.tier_profile(next_tier)["scale"])
	apply_quality_tier()
	thermal_low_accum = 0.0
	thermal_step_cooldown = THERMAL_STEP_COOLDOWN
	thermal_steps_taken += 1
	thermal_status = "THERMAL GUARD: TIER -> %s" % data_store.tier_label(next_tier)
	thermal_status_timer = THERMAL_STATUS_TIME
	return true

# VFX budget: tab-8 toggles + the active tier's cap, pushed to dash_vfx. Called
# every tick next to set_water_enabled() so the checkboxes are live with no
# extra polling state and no rebuild of the tab.
# Water is tier-gated: LOW never renders it (a 240x240 plane at 32x32
# subdivisions is not free on an Adreno 618), MID and up get the full 3-band
# shader with both contact ripples. Toggle + height + ripple come from tab 8.

# Radius of the current region's wall (Tab 8, one slider per region).
func arena_radius() -> float:
	var idx: int = dash_vfx.curated_region_idx if dash_vfx != null else 0
	if data_store == null:
		return ArenaBounds.DEFAULT_RADIUS
	return data_store.tuning_get("world_arena_radius_%d" % idx, ArenaBounds.DEFAULT_RADIUS)

# Destination of a move the player asked for (vanish, gap close): never past the wall.
func keep_inside_arena(p: Vector3, margin: float = 1.0) -> Vector3:
	return Court.inside(p, arena_radius(), margin) if court_open() else ArenaBounds.keep_inside(p, arena_radius(), margin)

# The court beyond the east gate of the Gothic Eclipse (arena_court.gd): on the TARGET tier, never in a linked match.
const Court := preload("res://arena_court.gd")

func court_open() -> bool:
	return dash_vfx != null and dash_vfx.curated_region_idx == Court.REGION and not pvp_rules and data_store != null and data_store.quality_tier_index() >= 4 and tune_bool("ink_v2", false) and tune_bool("world_court", true)

func duel_middle() -> Vector3:
	return Court.home(global_position, arena_radius(), court_open())

# Rescues a fall through the floor. Returns true when it fired.
func clamp_arena_bounds() -> bool:
	if global_position.y >= ARENA_FALL_THRESHOLD:
		return false
	var safe: Vector3 = keep_inside_arena(global_position, 2.0)
	global_position = Vector3(safe.x, ARENA_FALL_RESCUE_Y, safe.z)
	velocity = Vector3.ZERO
	return true

func _touching_boundary() -> bool:
	for i in range(get_slide_collision_count()):
		var hit: Object = get_slide_collision(i).get_collider()
		if hit is Node and (hit as Node).is_in_group(ArenaBounds.GROUP):
			return true
	return false

func _push_water() -> void:
	if not (data_store and dash_vfx):
		return
	# Quality no longer gates the water: the 9 VFX switches own it, so a LOW
	# device that asks for the authored floor still gets it. Region mood still
	# comes from water_floor_enabled (region 2 only).
	var want: bool = data_store.tuning_bool("vfx_water_floor", true) and data_store.tuning_bool("water_floor_enabled", false)
	dash_vfx.set_water_enabled(
		want,
		data_store.tuning_get("water_wave_height", 0.12),
		data_store.tuning_get("water_ripple_strength", 1.0))

# V9 Wave 1: free roam syncs the checkbox and tells the rival to stand down.
func set_free_roam(enabled: bool) -> void:
	free_roam_active = enabled
	if data_store:
		data_store.tuning["free_roam_enabled"] = enabled
	cam_rot_x = clampf(cam_rot_x, camera_pitch_min, camera_pitch_max)
	if combat != null and combat.has_method("set_free_roam_passive"):
		combat.call("set_free_roam_passive", enabled)

func _push_fx_budget() -> void:
	if not (data_store and dash_vfx):
		return
	var tier: int = clampi(int(round(data_store.tuning_get("quality_tier", 2.0))), 0, CombatData.QUALITY_TIERS.size() - 1)
	var prof: Dictionary = data_store.tier_profile(tier)
	dash_vfx.set_fx_budget(
		int(prof["debris"]),
		tier == 0,
		data_store.tuning_bool("impact_slash_enabled", true),
		data_store.tuning_get("impact_slash_intensity", 1.0),
		data_store.tuning_bool("cel_smoke_enabled", true),
		data_store.tuning_get("cel_smoke_density", 1.0))
	dash_vfx.set_sfx_tuning(
		data_store.tuning_bool("sfx_enabled", true),
		data_store.tuning_get("sfx_volume", 0.75),
		data_store.tuning_get("music_volume", 0.75),
		data_store.tuning_get("music_duck_heavy_db", 7.0),
		data_store.tuning_get("music_duck_ko_db", 20.0))

func _setup_weapon_rig() -> void:
	if not tilt_pivot: return
	weapon_pivot = Node3D.new()
	weapon_pivot.name = "WeaponPivot"
	weapon_pivot.position = Vector3(0.52, 1.15, -0.15)
	tilt_pivot.add_child(weapon_pivot)

	var dark_iron := StandardMaterial3D.new()
	dark_iron.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	dark_iron.albedo_color = Color(0.02, 0.02, 0.03)

	var white_edge := StandardMaterial3D.new()
	white_edge.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	white_edge.albedo_color = Color(0.96, 0.95, 0.92)

	var blade_core := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(0.09, 2.35, 0.28)
	blade_core.mesh = b_box
	blade_core.position = Vector3(0, 1.15, 0)
	blade_core.material_override = dark_iron
	weapon_pivot.add_child(blade_core)

	var blade_edge := MeshInstance3D.new()
	var e_box := BoxMesh.new()
	e_box.size = Vector3(0.04, 2.42, 0.34)
	blade_edge.mesh = e_box
	blade_edge.position = Vector3(0, 1.15, -0.04)
	blade_edge.material_override = white_edge
	weapon_pivot.add_child(blade_edge)

	weapon_pivot.rotation_degrees = Vector3(38.0, 0.0, -22.0)

	offhand_halo = MeshInstance3D.new()
	var t_mesh := TorusMesh.new()
	t_mesh.inner_radius = 0.28
	t_mesh.outer_radius = 0.35
	offhand_halo.mesh = t_mesh
	offhand_halo.position = Vector3(-0.62, 1.25, -0.35)
	offhand_halo.rotation_degrees = Vector3(75.0, 0.0, 15.0)
	var h_mat := StandardMaterial3D.new()
	h_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	h_mat.albedo_color = Color(0.95, 0.15, 0.22)
	offhand_halo.material_override = h_mat
	tilt_pivot.add_child(offhand_halo)

func _attach_hitbox_to_skeleton(skel: Skeleton3D) -> void:
	if not skel: return
	if sword_bone_attachment and is_instance_valid(sword_bone_attachment):
		sword_bone_attachment.queue_free()
	sword_bone_attachment = BoneAttachment3D.new()
	sword_bone_attachment.name = "SwordBoneAttachment"
	var b_idx := skel.find_bone("Arm_R")
	if b_idx != -1:
		sword_bone_attachment.bone_name = "Arm_R"
	skel.add_child(sword_bone_attachment)

	sword_hitbox_area = Area3D.new()
	sword_hitbox_area.name = "SwordHitboxArea"
	var col_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 2.8, 3.2) * weapon_scale
	col_shape.shape = box
	col_shape.position = Vector3(0, 0, -1.4)
	sword_hitbox_area.add_child(col_shape)
	sword_bone_attachment.add_child(sword_hitbox_area)

const StrikeReach := preload("res://strike_reach.gd")

func is_target_in_blade_arc(target: Node3D) -> bool:
	if not is_instance_valid(target): return false
	# Whom could he hit from here: the arm, and the step it may take (strike_reach.gd). Whether a blow lands is judged when it does.
	var reach: float = StrikeReach.range_of(self, "heavy")
	var to_t := target.global_position - global_position
	var dist := to_t.length()
	if dist > reach: return false
	var fwd := -visual_root.global_transform.basis.z if visual_root else -global_transform.basis.z
	var flat_fwd := Vector2(fwd.x, fwd.z).normalized()
	var flat_to := Vector2(to_t.x, to_t.z).normalized()
	if flat_to.length_squared() < 0.001: return true
	return flat_fwd.dot(flat_to) >= 0.22

func trigger_hitstop(duration: float = 0.048, shake: float = 0.42) -> void:
	# Hitstop / shake are scaled in ONE place so every call site gets the tuning for free.
	var hs := 1.0
	var ss := 1.0
	if data_store:
		hs = data_store.tuning_get("hitstop_scale", 1.0)
		ss = data_store.tuning_get("shake_scale", 1.0)
	if duration > 0.0 and hs > 0.0:
		hitstop_timer = maxf(hitstop_timer, duration * hs)
	if ss > 0.0:
		cam_shake_trauma = minf(1.0, cam_shake_trauma + shake * ss)

# The phone's vibration for a felt moment: "light" | "heavy" | "parry" | "ko".
func vibrate(kind: String) -> void:
	if data_store != null:
		haptics.play(kind, data_store)

# C1 stage 3: one entry for the feel of a landed hit. what: "light" | "heavy" | "parry" | "ko" (a KO freezes and shakes like a
# parry, only its pulse is its own). Hitstop in 60 Hz frames (6 / 12 / 15), a stepped directional screen shake (12 / 24 / 34 px
# over 5-8 frames) along `dir_world` (the blow's direction), and the phone's vibration.
var _big_stop_at: int = -1000

func hit_feel(what: String, dir_world: Vector3 = Vector3.ZERO, own_f: float = -1.0) -> void: # own_f = a stop of its own, in frames
	if data_store == null:
		return
	vibrate(what)
	var kind: String = "parry" if what == "ko" else what
	var frames: float = own_f if own_f >= 0.0 else data_store.tuning_get("hitstop_" + kind + "_f", 6.0)
	if FaceHits.on(self) and own_f < 0.0 and what != "ko": # short stops; the second big one right after another only half, a full drawing needs its own time
		frames = data_store.tuning_get("stop_" + kind + "_f", 4.0 if kind == "light" else 10.0)
		if kind != "light":
			if tricks.enabled() and tricks.is_on("ink"):
				frames += data_store.tuning_get("target_impact_frames", 2.0) * data_store.tuning_get("target_impact_s", 0.05) * 60.0
			if Engine.get_physics_frames() - _big_stop_at < 30:
				frames *= 0.5
			_big_stop_at = Engine.get_physics_frames()
	if what != "light":
		Motion.big_hit(tune_f("big_hold_s", 0.1))
	if frames > 0.0:
		trigger_hitstop(frames / 60.0, 0.0)
	var px: float = data_store.tuning_get("shake_px_" + kind, 12.0) * data_store.tuning_get("shake_scale", 1.0)
	if px <= 0.0 or camera == null:
		return
	var cam_basis: Basis = camera.global_transform.basis
	var d := Vector2(dir_world.dot(cam_basis.x), dir_world.dot(cam_basis.y))
	if d.length() < 0.2:
		d = Vector2.RIGHT if randf() < 0.5 else Vector2.LEFT
	_dshake_dir = d.normalized()
	_dshake_px = px
	_dshake_total = data_store.tuning_get("shake_f_" + kind, 6.0) / 60.0
	_dshake_t = _dshake_total

func take_damage(amount: float, flash_event: String = "") -> bool:
	# Returns true when this hit killed the player. Sandbox immortal clamps at 1 HP.
	# The hit flash lives HERE, the one choke point every damage source passes
	# through (rival strikes, PvP hits, anything added later), so none can skip it.
	if is_defeated: return false
	var applied := maxf(0.0, amount)
	var event_id: String = flash_event if flash_event != "" else ("heavy_hit" if applied >= 60.0 else "light_hit")
	if data_store and data_store.tuning_bool("immortal_mode", false) and not pvp_rules:
		hp = maxf(1.0, hp - applied)
		if applied > 0.0:
			vibrate("heavy" if event_id == "heavy_hit" else "light")
			fx_hit_flash(custom_model_root, event_id)
		return false
	hp = maxf(0.0, hp - applied)
	if hp <= 0.0 and FighterTraits.survives(stats, trait_state):
		hp = 1.0
	if applied > 0.0: # felt like a blow of his own (haptic_pulse.gd: one pulse at a time, the VIBRATION switch); burning is no blow
		vibrate("ko" if hp <= 0.0 else ("heavy" if event_id == "heavy_hit" else "light"))
	if applied > 0.0 and fight_director != null:
		fight_director.impacts.hit(global_position + Vector3(0.0, 1.2, 0.0), Vector3.ZERO, applied >= 60.0, hp <= 0.0)
		var ahead: Vector3 = -visual_root.global_basis.z if visual_root != null else Vector3.ZERO
		fight_director.gore.struck(custom_model_root, global_position + Vector3(randf_range(-0.2, 0.2), randf_range(0.0, 0.5), 0.0) + ahead * 0.15, applied >= 60.0, [1, -1, 0, 9, 9].pick_random())
	if hp <= 0.0:
		is_defeated = true
		var given: String = tricks.begin("ko")
		fx_hit_flash(custom_model_root, "ko")
		if given == "ink":
			heavy_taken.emit(get_impact_point())
		elif given == "slash" and dash_vfx != null and tricks.on("slash"):
			dash_vfx.trigger_screen_slash(get_impact_point(), -28.0, 1.35)
		return true
	if applied > 0.0:
		if event_id == "heavy_hit":
			tricks.begin("taken")
		fx_hit_flash(custom_model_root, event_id)
		if applied >= 60.0:
			a4_impact_frame()
		if event_id == "heavy_hit":
			heavy_taken.emit(get_impact_point())
	return false

func revive(at_pos: Vector3 = Vector3.ZERO) -> void:
	A4Anim.clear_all(get_tree())
	is_defeated = false
	hp = max_hp
	trait_state = FighterTraits.fresh()
	mana = max_mana
	hitstun_timer = 0.0
	ragdoll_timer = 0.0
	hitstop_timer = 0.0
	cam_shake_trauma = 0.0
	is_locked_on = false
	lock_target = null
	state = MoveState.GROUND
	velocity = Vector3.ZERO
	global_position = at_pos
	_reset_dash_visuals()
	own_moves.reset()
	steps.reset()
	slide_s = 0.0
	play_character_anim("idle")

func apply_character_proportions() -> void:
	if custom_model_root and is_instance_valid(custom_model_root):
		custom_model_root.scale = Vector3(char_width, char_height, char_width) * model_scale * float(custom_model_root.get_meta("vrm_fit_scale", 1.0))
	elif visual_root:
		visual_root.scale = Vector3(char_width, char_height, char_width)
	if active_skeleton:
		veil_bone_idx = active_skeleton.find_bone("Veil_Back")
		var arm_idx := active_skeleton.find_bone("Arm_R")
		if arm_idx != -1:
			active_skeleton.set_bone_pose_scale(arm_idx, Vector3.ONE * weapon_scale)
	# Only walk the whole GLB hierarchy when a slot actually changed.
	if _slots_dirty:
		_slots_dirty = false
		apply_modular_clothing_slots()

func apply_modular_clothing_slots(root_node: Node = null) -> void:
	var target_root := root_node if root_node != null else custom_model_root
	if not target_root or not is_instance_valid(target_root): return
	var slot_map := {
		"Slot_HeadMask_": slot_head,
		"Slot_VeilCloak_": slot_veil,
		"Slot_UpperGarb_": slot_upper,
		"Slot_LowerSkirt_": slot_lower,
		"Slot_Weapon_": slot_weapon
	}
	var demo: bool = target_root == custom_model_root and is_demo_fighter_active()
	var maskless: bool = demo and tune_bool("demo_maskless_head", false)
	if demo:
		# The demo rig owns its own style names; profile slot strings do not apply.
		slot_map = {
			"Slot_HeadMask_": "MASKLESS" if maskless else "HERO",
			"Slot_VeilCloak_": "HERO",
			"Slot_UpperGarb_": "HERO",
			"Slot_LowerSkirt_": "HERO",
			"Slot_Weapon_": "GAUNTLET" if tune_bool("demo_unarmed_gauntlets", true) else "HERO",
		}
	else:
		var outfit: String = VrmFighter.outfit_for(active_model_path, data_store) if target_root == custom_model_root else ""
		if outfit != "": # Block M2: an original fighter picked by slot wears his own set
			for prefix in slot_map:
				slot_map[prefix] = outfit
		if target_root == custom_model_root and is_unarmed():
			slot_map["Slot_Weapon_"] = "NONE"
	_set_slot_visibility_recursive(target_root, slot_map)
	if target_root == custom_model_root:
		_tag_head_mask_layer(target_root)
		_flag_torso_vertices(target_root)
	# A head-slot change can switch a character onto (or off) the SDF face path.
	face_sdf_active = maskless if demo else slot_head == "ANIME_FACE"
	if anime_mat:
		anime_mat.set_shader_parameter("face_sdf_enabled", 1.0 if face_sdf_active else 0.0)
		_sync_cel_materials()

func _set_slot_visibility_recursive(n: Node, slot_map: Dictionary) -> void:
	if n is MeshInstance3D:
		for prefix in slot_map.keys():
			if n.name.begins_with(prefix):
				var active_style: String = str(slot_map[prefix])
				# A VRM fighter has one mesh per slot (named *_HERO): every style shows it except NONE.
				if n.has_meta("vrm_slot"):
					n.visible = active_style != "NONE"
				else:
					n.visible = (n.name == prefix + active_style)
	for c in n.get_children():
		_set_slot_visibility_recursive(c, slot_map)

# The hero's Body mesh holds arms, torso and legs in one piece, so the render layers cannot drop
# the torso alone. Its torso vertices get v_hand = 3 (once per mesh); the near-cut materials, the
# only ones FPP wears, discard them. Arms and legs stay. Only meshes with a UV2 set and bone weights qualify.
const FPP_TORSO_BONES: Array[String] = ["Hips", "Spine", "Chest", "Neck"]
const TORSO_FLAG: float = 3.0

func _flag_torso_vertices(root: Node) -> void:
	for node in root.find_children("Body", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.has_meta("torso_flagged") or mi.mesh == null or mi.skin == null or mi.mesh.get_surface_count() != 1:
			continue
		mi.set_meta("torso_flagged", true)
		var src: Mesh = mi.mesh
		var arrays: Array = src.surface_get_arrays(0)
		if arrays[Mesh.ARRAY_TEX_UV2] == null or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
			continue
		var torso_ids := PackedInt32Array()
		for i in range(mi.skin.get_bind_count()):
			if FPP_TORSO_BONES.has(str(mi.skin.get_bind_name(i))):
				torso_ids.append(i)
		var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per_vertex: int = int(float(bones.size()) / float(maxi(1, uv2.size())))
		var flagged: int = 0
		for v in range(uv2.size()):
			var share: float = 0.0
			for k in range(per_vertex):
				if torso_ids.has(bones[v * per_vertex + k]):
					share += weights[v * per_vertex + k]
			if share > 0.5 and uv2[v].y < 0.5:
				uv2[v] = Vector2(uv2[v].x, TORSO_FLAG)
				flagged += 1
		if flagged == 0:
			continue
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		var out := ArrayMesh.new()
		out.blend_shape_mode = (src as ArrayMesh).blend_shape_mode if src is ArrayMesh else Mesh.BLEND_SHAPE_MODE_NORMALIZED
		var shapes: Array = []
		for b in range(src.get_blend_shape_count()):
			out.add_blend_shape(src.get_blend_shape_name(b))
		if src.get_blend_shape_count() > 0:
			shapes = src.surface_get_blend_shape_arrays(0)
		out.add_surface_from_arrays(src.surface_get_primitive_type(0), arrays, shapes)
		out.surface_set_material(0, src.surface_get_material(0))
		out.custom_aabb = src.get_aabb()
		mi.mesh = out
		print("TORSO_FLAGGED %d of %d vertices on %s" % [flagged, uv2.size(), mi.name])

# Debug builds only: any mesh in group "fx_mesh" that is drawn by this camera and has the camera
# inside its bounds (grown by the near plane) is a full-screen flash waiting to happen.
var _fx_assert_left: float = 0.0
var _fx_assert_seen: Dictionary = {}

func vfx_near_plane_offenders() -> Array[String]:
	var out: Array[String] = []
	if camera == null:
		return out
	var eye: Vector3 = camera.global_position
	for node in get_tree().get_nodes_in_group("fx_mesh"):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_visible_in_tree() or (mi.layers & camera.cull_mask) == 0:
			continue
		if mi.get_aabb().grow(camera.near + 0.05).has_point(mi.global_transform.affine_inverse() * eye):
			out.append("%s (%s, parent %s, aabb %s, at %s)" % [mi.name, mi.mesh.get_class(), mi.get_parent().name, mi.get_aabb().size, mi.global_position])
	return out

func _tick_vfx_assert(delta: float) -> void:
	if not OS.is_debug_build():
		return
	_fx_assert_left -= delta
	if _fx_assert_left > 0.0:
		return
	_fx_assert_left = 0.25
	for who in vfx_near_plane_offenders():
		if not _fx_assert_seen.has(who):
			_fx_assert_seen[who] = true
			print("VFX_NEAR_PLANE: %s is drawn with the camera inside it (full-screen flash)" % who)

func _is_lens_blocker(part: String) -> bool:
	for prefix in FPP_HIDDEN_SLOTS:
		if part.begins_with(prefix):
			return true
	return false

func _tag_head_mask_layer(n: Node) -> void:
	if n is MeshInstance3D:
		if _is_lens_blocker(n.name):
			(n as MeshInstance3D).layers = 1 << (HEAD_MASK_RENDER_LAYER - 1)
		for prefix in FPP_TORSO_SLOTS:
			if str(n.name).begins_with(prefix):
				(n as MeshInstance3D).layers = 1 << (TORSO_RENDER_LAYER - 1)
	for c in n.get_children():
		_tag_head_mask_layer(c)

# First person hides his trunk and his legs. Who kicks sees the leg that does it.
var legs_shown: bool = false

func show_own_legs(yes: bool) -> void:
	if yes == legs_shown or custom_model_root == null or not is_instance_valid(custom_model_root):
		return
	legs_shown = yes
	for n in custom_model_root.find_children("Slot_LowerSkirt_*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).set_layer_mask_value(1, yes)
		if fpp_lens_active(): # under nought the near cut lets him keep what is no arm (look_director.gd)
			(n as MeshInstance3D).set_instance_shader_parameter("fpp_near", -0.3 if yes else data_store.tuning_get("fpp_near_cut", 0.47))

const CLOAK_MAX_ROLL: float = 30.0
var _cloak_last_pos: Vector3 = Vector3.INF
var cloak_reset_count: int = 0

# A teleport or rescue must not whip the cloth: put it back at rest.
func reset_cloak() -> void:
	veil_spring_rot = Vector3(12.0 + jiggle_gravity * 18.0, 0.0, 0.0)
	veil_spring_vel = Vector3.ZERO
	prev_player_vel = velocity
	cloak_reset_count += 1
	VrmFighter.reset_springs(custom_model_root)
	if active_skeleton and veil_bone_idx >= 0:
		active_skeleton.set_bone_pose_rotation(veil_bone_idx, Quaternion.from_euler(veil_spring_rot * (PI / 180.0)))

func _check_cloak_snap() -> void:
	if _cloak_last_pos != Vector3.INF and global_position.distance_to(_cloak_last_pos) > (data_store.tuning_get("cloak_snap_m", 1.5) if data_store else 1.5):
		reset_cloak()
	_cloak_last_pos = global_position

func _update_spring_bone_jiggle(dt: float) -> void:
	if not active_skeleton: return
	if veil_bone_idx == -1:
		veil_bone_idx = active_skeleton.find_bone("Veil_Back")
	if veil_bone_idx == -1: return

	# Convert world acceleration and movement into local cape/veil whip
	var accel := ((velocity - prev_player_vel) / maxf(0.004, dt)).limit_length(60.0)
	prev_player_vel = velocity
	var fwd := -visual_root.global_transform.basis.z if visual_root else -global_transform.basis.z
	var right := visual_root.global_transform.basis.x if visual_root else global_transform.basis.x
	var fwd_speed := velocity.dot(fwd)
	var side_speed := velocity.dot(right)
	var swing_impulse := 28.0 if swing_anim_timer > 0.0 else 0.0

	# Target angle in degrees: billow back on forward run/dash, lift on fall, whip on slash
	var lift: float = data_store.tuning_get("cloak_max_lift", 48.0) if data_store else 48.0
	var fall: float = 0.0 if is_on_floor() else velocity.y
	var target_pitch := clampf(12.0 + fwd_speed * 1.45 - fall * 1.8 + jiggle_gravity * 18.0 + swing_impulse, -35.0, lift)
	var target_roll := clampf(-side_speed * 1.35 - accel.dot(right) * 0.12, -CLOAK_MAX_ROLL, CLOAK_MAX_ROLL)
	var target_vec := Vector3(target_pitch, 0.0, target_roll)

	# Small sub-steps and a hard clamp: a long frame can never stretch the cloth.
	var slices: int = clampi(int(ceil(dt * 60.0)), 1, 8)
	var h: float = minf(dt, 8.0 / 60.0) / float(slices)
	for i in range(slices):
		var spring_force := (target_vec - veil_spring_rot) * jiggle_stiffness
		veil_spring_vel = (veil_spring_vel + spring_force * h) * maxf(0.0, 1.0 - jiggle_damping * h)
		veil_spring_rot += veil_spring_vel * h
		veil_spring_rot.x = clampf(veil_spring_rot.x, -35.0, lift)
		veil_spring_rot.z = clampf(veil_spring_rot.z, -CLOAK_MAX_ROLL, CLOAK_MAX_ROLL)

	var q := Quaternion.from_euler(Vector3(deg_to_rad(veil_spring_rot.x), deg_to_rad(veil_spring_rot.y), deg_to_rad(veil_spring_rot.z)))
	active_skeleton.set_bone_pose_rotation(veil_bone_idx, q)

# =============================================================================
#  PARKOUR WALL-RUN  (video_2.mp4 — @UCHBLOX cliff/pillar running)
#  Gate first, physics second: a dodge or a swing next to a pillar must never
#  magnetise the player to it mid-combo. The gate is a pure function so the
#  rules are testable headless without a physics world.
# =============================================================================
func _wall_run_enabled() -> bool:
	return data_store == null or data_store.tuning_bool("wall_run_enabled", true)

# on_wall: is_on_wall(); ny: absf(get_wall_normal().y) (a floor is 1.0);
# busy: attacking, dashing, hitstun or defeated.
func wall_run_gate(on_wall: bool, ny: float, sprint_held: bool, h_speed: float, busy: bool) -> bool:
	if not _wall_run_enabled() or busy:
		return false
	if not on_wall or ny >= 0.35:
		return false
	return sprint_held or h_speed > WALL_RUN_MIN_SPEED

# The second version (wall_run.gd), Varkhen first: the user decides about the others.
const WallRun := preload("res://wall_run.gd")
var wall := WallRun.new()

func _tick_wall_run(delta: float, mv_vec: Vector2, sprint_held: bool) -> void:
	if WallRun.mine(self):
		wall.tick(self, delta, mv_vec)
		return
	if wall_run_latch > 0.0:
		wall_run_latch = maxf(0.0, wall_run_latch - delta)
	var busy: bool = is_defeated or state == MoveState.HITSTUN or state == MoveState.DASH or state == MoveState.WINDUP
	var wn := get_wall_normal()
	# High on the arena wall there is nothing to hold, or chained kick-offs
	# would walk the player over the edge of the world.
	if global_position.y > ArenaBounds.CLIMB_CEILING and _touching_boundary():
		if is_wall_running:
			_end_wall_run(0.4)
		return
	if is_wall_running:
		if busy or not is_on_wall() or not _wall_run_enabled():
			_end_wall_run(0.22)
		elif wall_run_timer > WALL_RUN_MAX_TIME:
			_end_wall_run(0.4)
		elif mv_vec.length() < 0.15 and not sprint_held:
			# Intent dropped: the player let go of the stick, so stop hugging the wall.
			_end_wall_run(0.2)
		return
	if wall_run_latch > 0.0:
		return
	if mv_vec.length() < 0.15 and not sprint_held:
		return
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	if not wall_run_gate(is_on_wall(), absf(wn.y), sprint_held, h_speed, busy):
		return
	is_wall_running = true
	wall_run_timer = 0.0
	wall_run_normal = Vector3(wn.x, 0.0, wn.z).normalized()
	if wall_run_normal.length_squared() < 0.01:
		wall_run_normal = -visual_root.global_transform.basis.z
	jump_count = 1
	if tilt_pivot:
		tilt_pivot.rotation.z = 0.0
	if dash_vfx:
		dash_vfx.play_sfx("vanish")
		dash_vfx.spawn_cel_smoke(global_position + Vector3(0.0, 0.7, 0.0), 3, -wall_run_normal, 0.55)

func _apply_wall_run_velocity(delta: float, mv_vec: Vector2) -> void:
	if WallRun.mine(self):
		wall.drive(self, delta, mv_vec)
		return
	wall_run_timer += delta
	var wn := wall_run_normal
	var cam_fwd := -camera.global_transform.basis.z
	cam_fwd.y = 0.0
	cam_fwd = cam_fwd.normalized()
	var cam_right := camera.global_transform.basis.x
	cam_right.y = 0.0
	cam_right = cam_right.normalized()
	var input_world := cam_right * mv_vec.x + cam_fwd * -mv_vec.y
	if input_world.length_squared() < 0.01:
		input_world = cam_fwd
	input_world = input_world.normalized()
	var along := input_world.slide(wn)
	if along.length_squared() < 0.05:
		along = cam_fwd.slide(wn)
	if along.length_squared() < 0.05:
		along = Vector3.UP.cross(wn)
	along = along.normalized()
	wall_run_forward = along

	var speed := 26.0
	var gscale := 0.15
	if data_store:
		speed = data_store.tuning_get("wall_run_speed", 26.0)
		gscale = clampf(data_store.tuning_get("wall_run_gravity_scale", 0.15), 0.0, 1.0)

	# Pushing the stick into the wall means "climb"; running along it keeps only
	# a fraction of gravity, which is what makes the arc read as a wall-run.
	var into_wall: float = clampf(-input_world.dot(wn), 0.0, 1.0)
	if into_wall > 0.35:
		velocity.y = lerpf(velocity.y, speed * 0.42, 14.0 * delta)
	else:
		velocity.y += get_gravity().y * gscale * delta
		velocity.y = maxf(velocity.y, -7.0)
	velocity.x = along.x * speed - wn.x * WALL_RUN_STICK
	velocity.z = along.z * speed - wn.z * WALL_RUN_STICK
	wall_run_side = signf(cam_right.dot(-wn))

func _after_wall_move(delta: float) -> void:
	if WallRun.mine(self):
		wall.pose(self, delta)
		return
	if not is_wall_running:
		camera_roll_target = 0.0
		if tilt_pivot and not is_on_floor() and state != MoveState.HITSTUN:
			tilt_pivot.rotation.z = lerpf(tilt_pivot.rotation.z, 0.0, 8.0 * delta)
		return
	# Auto ledge-vault: the wall ended while we were still climbing, so we just
	# cleared its top edge. Hop over it instead of dropping down the face.
	if not is_on_wall():
		# Auto ledge-vault, gated by real clearance: chest and head both open in
		# front means we cleared the lip and have somewhere to land. Without the
		# check the vault launched the player into overhangs and low arches.
		if velocity.y > 0.5 and _ledge_vault_clear():
			_vault_onto_ledge()
		else:
			_end_wall_run(0.2)
		return
	if tilt_pivot:
		tilt_pivot.rotation.z = lerpf(tilt_pivot.rotation.z, deg_to_rad(-9.0 * wall_run_side), 10.0 * delta)
	camera_roll_target = deg_to_rad(-8.0 * wall_run_side)

func _end_wall_run(latch: float = 0.25) -> void:
	if WallRun.mine(self):
		if is_wall_running:
			wall.end(self, "stopped", latch)
		return
	if is_wall_running and tilt_pivot:
		tilt_pivot.rotation.z = 0.0
	is_wall_running = false
	wall_run_timer = 0.0
	wall_run_latch = latch
	wall_run_side = 0.0
	camera_roll_target = 0.0

# Chest-height and head-height rays forward from the body. Both must be open:
# the first proves we are above the wall lip, the second proves there is air to
# vault into rather than a ceiling. All physics layers, own body excluded.
func _ledge_vault_clear() -> bool:
	# The arena wall is the edge of the world, not a ledge.
	if _touching_boundary():
		return false
	var fwd := wall_run_forward
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		return false
	fwd = fwd.normalized()
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	for h in [1.1, 2.2]:
		var from: Vector3 = global_position + Vector3(0.0, float(h), 0.0)
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 0.75)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			return false
	# Forward rays are also clear when running horizontally past the SIDE of a
	# pillar into open air, which used to launch a vault into the void. Require a
	# real landing surface below the forward clearance point.
	var lip: Vector3 = global_position + Vector3(0.0, 1.1, 0.0) + fwd * 0.75
	return _has_floor_below(lip, LEDGE_FLOOR_DEPTH)

# True when a mostly-up-facing surface sits within `depth` below `from_point`.
func _has_floor_below(from_point: Vector3, depth: float = 2.4) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(from_point, from_point + Vector3.DOWN * depth)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	return (hit["normal"] as Vector3).y > 0.5

func _vault_onto_ledge() -> void:
	var fwd := wall_run_forward
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else -wall_run_normal
	velocity.x = fwd.x * 14.0
	velocity.y = 11.5
	velocity.z = fwd.z * 14.0
	state = MoveState.AIR
	_end_wall_run(0.0)
	wall_run_latch = 0.12
	jump_count = 1
	if dash_vfx:
		dash_vfx.play_sfx(DashVFX.SFX_WALL_KICK)
		dash_vfx.spawn_cel_smoke(global_position + Vector3(0.0, 1.0, 0.0), 5, Vector3.UP, 0.8)
		dash_vfx.spawn_step_sigil(global_position + Vector3(0.0, 0.2, 0.0), Color(0.55, 0.92, 1.0), 1.2)

func trigger_weapon_windup(dir: Vector2) -> void:
	if weapon_pivot:
		weapon_pivot.rotation_degrees = Vector3(65.0 + dir.y * 35.0, dir.x * 45.0, -55.0 * signf(dir.x if absf(dir.x) > 0.1 else 1.0))

# arc = false: the caller draws the blade's arc itself, on the contact drawing (spawn_weapon_arc).
func trigger_weapon_swing(roll_deg: float, core_col: Color = Color(0.98, 0.96, 0.92), arc: bool = true) -> void:
	if has_own_library() and not arc:
		pass # the blow brings its own clip in the same tick
	elif absf(roll_deg - 90.0) < 25.0:
		play_character_anim("slash_up")
	elif absf(roll_deg + 90.0) < 25.0:
		play_character_anim("slash_down")
	else:
		play_character_anim("slash_side")
	swing_anim_timer = 0.24
	swing_target_rot = Vector3(-95.0, deg_to_rad(roll_deg) * 25.0, roll_deg * 0.65)
	if weapon_pivot:
		weapon_pivot.rotation_degrees = swing_target_rot
	if arc:
		spawn_weapon_arc(roll_deg, core_col)

# A spell leaves at once, so the body is in the drawing of the release at once: both arms torn apart. A side slash used to begin
# here and the orb was gone before the arms had moved.
const CAST_FROM_S: float = 0.30 # just past the release drawing (frame 7 of 24): the hit freezes the picture right after it
func trigger_cast_pose(core_col: Color) -> void:
	if play_combat_clip("cleave_arc", "slash_side", 0.36) == "cleave_arc":
		active_anim_player.seek(CAST_FROM_S, true)
	swing_anim_timer = 0.24
	spawn_weapon_arc(0.0, core_col)

func spawn_weapon_arc(roll_deg: float, core_col: Color) -> void:
	if dash_vfx and not is_unarmed():
		var fwd := -visual_root.global_transform.basis.z if visual_root else -global_transform.basis.z
		dash_vfx.spawn_slash_arc(global_position + Vector3(0, 1.2 * char_height, 0) + fwd * 0.8, fwd, roll_deg, core_col)

func update_eye_shader() -> void:
	if not eye_mat: return
	for m in [eye_mat, _ink_mat, _ink_bare_mat]:
		if m == null:
			continue
		m.set_shader_parameter("eye_shape", clampf(eye_shape, 0, 4))
		m.set_shader_parameter("eye_hue", eye_hue)
		m.set_shader_parameter("pupil_scale", eye_pupil_scale)
		m.set_shader_parameter("glow_str", eye_glow_strength)
		m.set_shader_parameter("awaken", maxf(1.0, eye_awaken_boost))

func _setup_physical_ragdoll(skel: Skeleton3D) -> void:
	# Name kept (verify gate + save compatibility) but this now prepares a
	# deterministic procedural ragdoll instead of rigid bodies. Removes 12 Jolt
	# "Failed to correctly scale body" errors per profile/model swap and 4 physics
	# bodies per character, and stops two systems fighting over the same bones.
	if not skel: return
	ragdoll_bones.clear()
	for pair in [["Spine", 1.0], ["Head", 1.4], ["Arm_R", -1.8], ["Arm_L", 1.8], ["Veil_Back", 2.2]]:
		var idx := skel.find_bone(pair[0])
		if idx != -1:
			ragdoll_bones.append({"idx": idx, "m": float(pair[1])})

func trigger_ragdoll_ko(duration: float = 1.15, impulse: Vector3 = Vector3(0, 11.0, 14.0)) -> void:
	ragdoll_timer = maxf(ragdoll_timer, duration)
	state = MoveState.HITSTUN
	hitstun_timer = maxf(hitstun_timer, duration)
	velocity = impulse
	if has_own_library():
		own_moves.struck(self, impulse, true)
	ragdoll_ang_vel = Vector3(randf_range(-10.0, 10.0), randf_range(-8.0, 8.0), randf_range(-10.0, 10.0))
	trigger_hitstop(0.055, 0.65)
	if dash_vfx:
		dash_vfx.play_sfx(DashVFX.SFX_KO if is_defeated else "rubble")

# The frame delta is unused: the pose is a pure function of stepped_time, which is
# why the argument is underscored (UNUSED_PARAMETER otherwise).
func _update_ragdoll_bones(_dt: float) -> void:
	if not active_skeleton or ragdoll_bones.is_empty(): return
	for rb in ragdoll_bones:
		var mult: float = rb["m"]
		var eul := Vector3(
			sin(stepped_time * 9.0 * mult) * 0.85,
			cos(stepped_time * 7.0 * mult) * 0.65,
			sin(stepped_time * 11.0 * mult) * 0.95
		)
		active_skeleton.set_bone_pose_rotation(int(rb["idx"]), Quaternion.from_euler(eul))

const INK_WIDTH_REFERENCE: float = 0.018
const CEL_SHARED_PARAMS: Array[String] = ["cel_cut", "hatch_width", "rim_str", "vertex_bias", "face_softness", "face_lit_bias", "face_sdf_enabled", "sdf_face_tex", "tone_ramp", "ramp_dims", "matcap_tex", "matcap_strength",
	"ic_skin_lit", "ic_skin_shade", "ic_cloth_lit", "ic_cloth_shade", "ic_accent", "ic_rim", "ic_ink_fill", "ic_params", "ic_hatch", "ic_hatch_dir", "ic2_front", "ic2_shape", "ic2_tone", "ic2_cloth", "ic2_earth", "tg_key", "tg_shade", "tg_rim", "tg_light", "tg_steel", "tg_metal"]

func update_cel_shader(cel: float, out_w: float, rim_s: float, rim_col: Color = Color(0.95, 0.12, 0.18)) -> void:
	cel_cut_threshold = cel
	outline_width = out_w
	rim_strength = rim_s
	_rim_col_base = rim_col
	if anime_mat:
		anime_mat.set_shader_parameter("cel_cut", cel)
		anime_mat.set_shader_parameter("hatch_width", hatch_width)
		anime_mat.set_shader_parameter("rim_str", rim_s)
		anime_mat.set_shader_parameter("rim_color", rim_col)
		if data_store:
			anime_mat.set_shader_parameter("vertex_bias", data_store.tuning_get("vertex_shadow_bias", 0.0))
			anime_mat.set_shader_parameter("face_softness", data_store.tuning_get("sdf_face_softness", 0.06))
			anime_mat.set_shader_parameter("face_lit_bias", data_store.tuning_get("face_lit_bias", 0.3))
			anime_mat.set_shader_parameter("matcap_strength", data_store.tuning_get("matcap_strength", 0.6))
	if outline_mat:
		# The old world-space width survives as a multiplier on the pixel width.
		outline_mat.set_shader_parameter("width_mult", out_w / INK_WIDTH_REFERENCE)
		vrm_outline_mat.set_shader_parameter("width_mult", out_w / INK_WIDTH_REFERENCE * (data_store.tuning_get("a5_sil_width", 1.0) if data_store else 1.0))
		if data_store:
			outline_mat.set_shader_parameter("ink_push", data_store.tuning_get("ink_push_m", 0.04))
			vrm_outline_mat.set_shader_parameter("ink_push", data_store.tuning_get("ink_push_m", 0.04))
			outline_mat.set_shader_parameter("dist_falloff", data_store.tuning_get("outline_dist_scale", 0.0))
			vrm_outline_mat.set_shader_parameter("dist_falloff", data_store.tuning_get("outline_dist_scale", 0.0))
			for line in [key_mat, vrm_key_mat]:
				if line != null:
					line.set_shader_parameter("ink_push", data_store.tuning_get("ink_push_m", 0.04))
	_sync_cel_materials()

func _reset_dash_visuals() -> void:
	_end_wall_run(0.0)
	if visual_root:
		visual_root.visible = true
		visual_root.scale = Vector3.ONE
		visual_root.rotation.x = 0.0
		visual_root.rotation.z = 0.0
		visual_root.position = Vector3.ZERO
	if tilt_pivot:
		tilt_pivot.rotation = Vector3.ZERO
	apply_character_proportions()

func trigger_air_hang(duration: float = 0.42) -> void:
	air_hang_timer = maxf(air_hang_timer, duration)
	if not is_on_floor() and velocity.y < 1.5:
		velocity.y = 1.5

# V9 Wave 3: the launch half of the Air Meteor Dive Slam. Validation lives in
# GestureCombat.trigger_air_slam(); this only commits the body to the plunge.
func begin_air_slam() -> bool:
	if is_defeated or air_slam_active:
		return false
	if state == MoveState.HITSTUN:
		return false
	air_slam_active = true
	is_wall_running = false
	air_hang_timer = 0.0
	state = MoveState.AIR
	velocity.y = AIR_SLAM_DIVE_SPEED
	if is_locked_on and is_instance_valid(lock_target):
		var to_t: Vector3 = lock_target.global_position - global_position
		to_t.y = 0.0
		if to_t.length_squared() > 0.01:
			to_t = to_t.normalized()
			velocity.x = to_t.x * AIR_SLAM_HOMING_SPEED
			velocity.z = to_t.z * AIR_SLAM_HOMING_SPEED
	return true

# A committed dive: the vertical speed is re-clamped every tick so nothing in
# the normal air branch can soften the plunge, and a locked target is homed on
# horizontally for the whole fall.
func _tick_air_slam(delta: float) -> void:
	velocity.y = minf(velocity.y, AIR_SLAM_DIVE_SPEED)
	if is_locked_on and is_instance_valid(lock_target):
		var to_t: Vector3 = lock_target.global_position - global_position
		to_t.y = 0.0
		if to_t.length_squared() > 0.01:
			to_t = to_t.normalized()
			velocity.x = lerpf(velocity.x, to_t.x * AIR_SLAM_HOMING_SPEED, 10.0 * delta)
			velocity.z = lerpf(velocity.z, to_t.z * AIR_SLAM_HOMING_SPEED, 10.0 * delta)

# Landing hands the impact to GestureCombat, which applies the AoE, the guard
# shatter and the mana payout. The resolve clears air_slam_active itself.
func _finish_air_slam() -> void:
	if combat and combat.has_method("resolve_air_slam_impact"):
		combat.call("resolve_air_slam_impact", global_position)
	air_slam_active = false
	velocity.y = 0.0
	state = MoveState.GROUND if is_on_floor() else MoveState.AIR

func apply_hitstun(duration: float, knock_vec: Vector3) -> void:
	if combat != null and combat.has_method("armour_holds") and combat.armour_holds():
		trigger_hitstop(0.04, 0.35) # Ember Plate: he feels it and swings on
		return
	if combat: combat.cancel_aura_flex()
	_reset_dash_visuals()
	state = MoveState.HITSTUN
	hitstun_timer = duration
	velocity = knock_vec
	trigger_hitstop(0.04, 0.35)
	if has_own_library():
		own_moves.struck(self, knock_vec, false)
	elif visual_root:
		visual_root.rotation.x = deg_to_rad(24.0)

func trigger_sonic_sway_pose(duration: float = 0.28) -> void:
	sway_timer = maxf(sway_timer, duration)
	if has_own_library():
		return # a tap is a blow, not a guard: the guard shows when it is held or when something stops against it
	play_character_anim("guard_sway")

func apply_race_by_name(r_name: String) -> void:
	if not data_store or not data_store.profiles.has(r_name): return
	if not (data_store.profiles[r_name] is Dictionary): return
	active_race_name = r_name
	var r: Dictionary = data_store.profiles[r_name]
	max_hp = float(r.get("max_hp", 1000.0))
	hp = max_hp
	hp_regen = float(r.get("hp_regen", 15.0))
	max_mana = float(r.get("max_mana", 100.0))
	mana = max_mana
	mana_regen = float(r.get("mana_regen", 14.0))
	physical_strength = float(r.get("physical_strength", 1.0))
	base_power = float(r.get("base_power", 1.0))
	step_mult = float(r.get("step_mult", 1.15))
	dash_style = int(r.get("dash_style", 0)) as DashStyle
	afterimage_profile = bool(r.get("afterimage_on", false))
	afterimage_enabled = afterimage_profile and _quality_afterimage_ok
	char_height = float(r.get("char_height", 1.0))
	char_width = float(r.get("char_width", 1.0))
	weapon_scale = float(r.get("weapon_scale", 1.0))
	slot_head = str(r.get("slot_head", "HERO"))
	slot_veil = str(r.get("slot_veil", "HERO"))
	slot_upper = str(r.get("slot_upper", "HERO"))
	slot_lower = str(r.get("slot_lower", "HERO"))
	slot_weapon = str(r.get("slot_weapon", "HERO"))
	face_sdf_active = slot_head == "ANIME_FACE"
	if anime_mat:
		anime_mat.set_shader_parameter("face_sdf_enabled", 1.0 if face_sdf_active else 0.0)
	var ac: Array = r.get("aura_color", [0.95, 0.12, 0.18])
	update_cel_shader(cel_cut_threshold, outline_width, rim_strength, Color(ac[0], ac[1], ac[2]))
	if dash_vfx and not afterimage_enabled:
		dash_vfx.clear_afterimages()
	_slots_dirty = true
	var m_path: String = str(r.get("model_path", "res://models/hero.glb"))
	if m_path.is_empty(): m_path = "res://models/hero.glb"
	swap_custom_model(m_path)

func swap_custom_model(path: String) -> bool:
	if path.is_empty(): return false
	var requested := path
	path = _resolve_model_path(VrmFighter.override_path(path, data_store))
	var new_node: Node3D = null
	if ResourceLoader.exists(path):
		var res = ResourceLoader.load(path)
		if res is PackedScene: new_node = res.instantiate() as Node3D
	elif FileAccess.file_exists(path):
		var gltf := GLTFDocument.new()
		var state_obj := GLTFState.new()
		if gltf.append_from_file(path, state_obj) == OK:
			new_node = gltf.generate_scene(state_obj) as Node3D
	if not new_node: return false
	if custom_model_root and is_instance_valid(custom_model_root):
		custom_model_root.queue_free()
	custom_model_root = new_node
	requested_model_path = requested
	active_model_path = path
	# Overrides BEFORE the model enters the tree: a GLB surface with no material makes
	# the renderer log "Parameter material is null" for a frame otherwise.
	var vrm_fit: float = 1.0
	if VrmFighter.is_fighter(custom_model_root):
		vrm_fit = VrmFighter.prepare(self, custom_model_root)
	else:
		_apply_seinen_shader_to_glb(custom_model_root)
	if is_demo_fighter_active():
		_apply_demo_eyes(custom_model_root)
	tilt_pivot.add_child(custom_model_root)
	if vrm_fit != 1.0:
		# The converted rig is a different height: keep it as tall as the procedural fighter.
		custom_model_root.set_meta("vrm_fit_scale", vrm_fit)
	custom_model_root.rotation.y = deg_to_rad(model_rot_offset) + (VrmFighter.FACING_TURN if VrmFighter.is_fighter(custom_model_root) else 0.0)
	if body_mesh: body_mesh.visible = false
	if visor_mesh: visor_mesh.visible = false
	if weapon_pivot: weapon_pivot.visible = false
	if offhand_halo: offhand_halo.visible = false
	active_anim_player = _find_anim_player(custom_model_root)
	VrmFighter.set_loops(active_anim_player)
	active_skeleton = _find_skeleton(custom_model_root)
	_attach_hitbox_to_skeleton(active_skeleton)
	_setup_physical_ragdoll(active_skeleton)
	_setup_cast_ik(active_skeleton)
	_setup_aura_rig(active_skeleton)
	_slots_dirty = true
	apply_character_proportions()
	_apply_demo_loadout()
	update_eye_shader()
	_ground_model()
	refresh_stats()
	slash_anim_lock = 0.0 # the old model's intro or blow does not hold the new one
	play_character_anim("idle")
	return true

# One cel material per surface name, so the character is not a single flat
# colour: the shader takes albedo from a uniform, not from the GLB material.
const CEL_ALBEDO: Dictionary = {
	"obsidiancloak": Color(0.048, 0.048, 0.062),
	"ashvestment": Color(0.72, 0.70, 0.66),
	"tarnishediron": Color(0.13, 0.13, 0.16),
	"porcelainlily": Color(0.88, 0.86, 0.82),
	"gildedfiligree": Color(0.84, 0.67, 0.24),
	"cathedralveil": Color(0.80, 0.78, 0.73),
	# Void Wanderer: deep glossy void blue-black + clean Dark Seinen pale skin.
	"obsidianindigo": Color(0.030, 0.026, 0.085),
	"animefaceskin": Color(0.86, 0.74, 0.68),
}
var _cel_mat_cache: Dictionary = {}
var _cut_shader: Shader = null
var _cut_outline_shader: Shader = null

# --- Block S "Ink Comic" preset ------------------------------------------------------------------
# Its GLSL is compiled into the five fighter shaders only while Tab 8 `ink_comic` is on: a uniform branch costs the
# phone GPU time even when it is never taken (the arena learned this with the ink sketch: +4 ms on the Redmi).
var _cel_src: String = ""
var _ink_src: String = ""
var ink_comic_on: bool = false
var ink_v2_on: bool = false

const IC_DECL: String = "\t\tfloat ic_band = 1.0;\n"
const IC_BAND_FACE: String = "\t\t\tic_band = face_lit;\n"
const IC_BAND_BODY: String = "\t\t\tic_band = step(cut, ndl);\n"
const IC_FRAG: String = """
		{
			// Ink Comic: flat palette colour per vertex, two hard tones, hatching inside the shadow in object space
			// (it does not swim with the camera), a bone inner rim on dark cloth. Eyes and kinds 3-6 never come here.
			vec3 ic_b = base;
			if (use_palette > 0.5) { ic_b = ink_palette[clamp(int(v_ink + 0.5), 0, 47)].rgb; }
			float ic_luma = dot(ic_b, vec3(0.299, 0.587, 0.114));
			float ic_sat = max(max(ic_b.r, ic_b.g), ic_b.b) - min(min(ic_b.r, ic_b.g), ic_b.b);
			bool ic_skin = kind == 8 || ((face_vrm > 0.5 || face_sdf_enabled > 0.5) && v_col.a > 0.5);
			bool ic_dark = !ic_skin && ic_luma < ic_params.y;
			bool ic_acc = !ic_skin && !ic_dark && kind != 7 && ic_sat > ic_params.z;
			vec3 ic_ac = mix(ic_accent.rgb, ic_b, ic_own_accent);
			vec3 ic_sl = mix(ic_skin_lit.rgb, base * ic_skin_tint.rgb, ic_own_skin);
			vec3 ic_ss = mix(ic_skin_shade.rgb, base * ic_skin_tint.rgb * ic_skin_shade.rgb / max(ic_skin_lit.rgb, vec3(0.001)), ic_own_skin);
			vec3 ic_l = ic_skin ? ic_sl : (ic_dark ? ic_cloth_lit.rgb : (ic_acc ? ic_ac : ic_b));
			vec3 ic_s = ic_skin ? ic_ss : (ic_dark ? ic_cloth_shade.rgb : (ic_acc ? ic_ac * ic_params.w : ic_b * ic_hatch.z));
			vec3 ic_c = mix(ic_s, ic_l, ic_band);
			float ic_h = fract(dot(vec2(v_obj.x + v_obj.z, v_obj.y), ic_hatch_dir) * ic_hatch.x);
			ic_c = mix(ic_c, ic_ink_fill.rgb, step(1.0 - ic_hatch.y, ic_h) * (1.0 - ic_band) * (ic_skin ? ic_hatch.w : 1.0));
			float ic_ndv = clamp(dot(n, v), 0.0, 1.0);
			float ic_px = ic_ndv / max(fwidth(ic_ndv), 0.0001);
			ic_c = mix(ic_c, ic_rim.rgb, (ic_dark ? 1.0 : 0.0) * step(ic_px, ic_params.x * VIEWPORT_SIZE.y / 1080.0));
			ALBEDO = ic_c + fx_lights_total(fx_wp, fx_wn) * 0.8;
		}
"""
# Constant screen width: no distance falloff, no min/max clamp of the anime outline.
const IC_INK_PX: String = "\t\tpx = ic_ink_px * COLOR.g * (char_outline.a > 0.0 ? char_outline.a : 1.0) * (1.0 + 0.6 * grade_strength) * taper * (1.0 + step(0.5, v_hand) * step(v_hand, 1.5) * (fpp_near != 0.0 ? hand_boost - 1.0 : 0.0));\n"
const IC_INK_FRAG: String = "\tALBEDO = GRADE_VIEW(ic_ink.rgb);\n"
# --- "Ink Comic v2" (Tab 8 `ink_v2`): the same hooks, a different drawing. Large black shapes with a brushed edge, two flat
# tones per colour, the painted detail turned into ink, muted earth colours, a light inner edge on dark cloth, an ink line that
# swells on the shadow side. Compiled in instead of the code above; with both switches off neither is in any shader.
const IC2_UNIFORMS: String = """
uniform vec4 ic2_shape = vec4(0.3, 0.12, 9.0, 0.45); // x how far below the tone edge the black starts, y brushed edge, z strokes per metre, w black along the contour
uniform vec4 ic2_tone = vec4(0.62, 0.52, 0.42, 0.22); // x muted, y second tone brightness, z flat steps per doubling, w how much of the lit side the shadow takes
uniform vec4 ic2_cloth = vec4(0.05, 2.0, 0.0, 0.012); // x painted detail darker than this is ink, y dark cloth and steel are lit this much, w lit dark cloth is never darker than earth x this
uniform float ic2_front = 1.1; // how much of the ink light comes from the camera side: a fighter against the light keeps his shapes
uniform vec4 ic2_earth : source_color = vec4(0.82, 0.72, 0.58, 1.0); // the tint every colour is pulled to
"""
# The face's own two tones, lit by the same camera-side share as the body: no stripe down the nose when the sun is behind him.
const IC2_BAND_FACE: String = """
			vec3 ic2_kw = normalize(key_w + (INV_VIEW_MATRIX * vec4(0.0, 0.0, ic2_front, 0.0)).xyz);
			vec2 ic2_kf = normalize(ic2_kw.xz + vec2(0.00001, 0.0));
			float ic2_f = dot(normalize(head_forward.xz + vec2(0.0, 0.00001)), ic2_kf);
			float ic2_r = dot(normalize(head_right.xz + vec2(0.00001, 0.0)), ic2_kf);
			float ic2_sdf = texture(sdf_face_tex, vec2(ic2_r > 0.0 ? 1.0 - face_uv.x : face_uv.x, face_uv.y)).r;
			ic_band = step(0.5 - ic2_f * 0.5 - face_lit_bias, ic2_sdf);
"""
const IC2_BAND_BODY: String = "\t\t\tfloat ic2_w = sin(v_obj.y * ic2_shape.z + sin(v_obj.x * ic2_shape.z * 1.7 + v_obj.z * 5.0) * 1.6) * 0.6 + sin((v_obj.x - v_obj.y * 0.6) * ic2_shape.z * 2.9) * 0.4;\n\t\t\tfloat ic2_nl = dot(n, ic2_l);\n\t\t\tcut += ic2_tone.w;\n\t\t\tic_band = step(cut, ic2_nl + ic2_w * ic2_shape.y * 0.4);\n\t\t\tic2_black = step(ic2_nl + ic2_w * ic2_shape.y, cut - ic2_shape.x);\n"
const IC2_FRAG: String = """
		{
			bool ic_face = (face_vrm > 0.5 || face_proxy > 0.5 || face_sdf_enabled > 0.5) && v_col.a > 0.5;
			bool ic_skin = kind == 8 || ic_face;
			// One flat colour: brightness snapped to steps, so painted gradients become shapes.
			float luma = max(dot(base, vec3(0.299, 0.587, 0.114)), 0.0005);
			vec3 flat_c = ic_skin ? base * mix(vec3(1.0), ic_skin_tint.rgb, ic_own_skin) : base * (exp2((floor(log2(luma) * ic2_tone.z) + 0.5) / ic2_tone.z) / luma);
			float fl = dot(flat_c, vec3(0.299, 0.587, 0.114));
			flat_c = mix(flat_c, ic2_earth.rgb / dot(ic2_earth.rgb, vec3(0.299, 0.587, 0.114)) * fl * (ic_skin ? 1.0 : 0.72 - 0.4 * clamp((max(max(base.r, base.g), base.b) - min(min(base.r, base.g), base.b)) * 1.5, 0.0, 1.0)), ic2_tone.x * (ic_skin ? 0.4 : 1.0));
			bool ic_dark = !ic_skin && fl < ic_params.y;
			// Dark things are lifted together, not to one floor: steel stays lighter than cloth, cloth lighter than hair, each in its own hue.
			vec3 lit_c = ic_dark ? max(flat_c * (1.0 + (ic2_cloth.y - 1.0) * exp(-fl * 22.0)), ic2_earth.rgb * ic2_cloth.w) : flat_c;
			vec3 c = mix(lit_c * (ic_skin ? mix(ic2_tone.y, 1.0, 0.25) : ic2_tone.y * (ic_dark ? 0.5 : 1.0)), lit_c, ic_band);
			if (!ic_face) {
				// The black: deep shadow, the contour that turns away from the light, and the darkest painted detail.
				float side = step(clamp(dot(n, v), 0.0, 1.0), ic2_shape.w * clamp(0.75 - dot(n, ic2_l), 0.0, 1.0));
				float drawn = ic_skin || use_albedo_tex < 0.5 ? 0.0 : step(luma, ic2_cloth.x); // only a painted atlas has drawn detail
				c = mix(c, ic_ink_fill.rgb, max(ic2_black, max(side, drawn)));
			}
			// Effect light colours the lit tone; added to it, a spell in the hand turned black cloth pink.
			vec3 fx_l = min(fx_lights_total(fx_wp, fx_wn), vec3(1.2));
			ALBEDO = c * (vec3(1.0) + fx_l * 1.5) + fx_l * 0.035 * step(0.004, dot(c, vec3(1.0)));
//TARGET_FIGHTER
		}
"""
# The TARGET tier's own light on a fighter, apart from the arena's: a warm key on the lit shapes, a coloured shade under it, and a hot rim from
# behind and above that is fixed to the view, so it is there from every side. Brighter than white on purpose: the glow picks it up.
const TARGET_UNIFORMS: String = """
uniform vec4 tg_key : source_color = vec4(1.0, 0.93, 0.82, 1.0);
uniform vec4 tg_shade : source_color = vec4(0.62, 0.40, 0.46, 1.0);
uniform vec4 tg_rim : source_color = vec4(1.0, 0.34, 0.16, 1.0);
uniform vec4 tg_hair = vec4(0.115, 0.075, 0.082, 0.955); // the sheen's colour, a how narrow
uniform vec4 tg_light = vec4(1.25, 2.0, 0.34, 0.0); // x key, y rim, z rim width, w how much sooner the face falls into shadow
uniform vec4 tg_wound[6]; // gore.gd: where a blow drew blood, in the rest pose, w = how wide (m)
uniform vec4 tg_blood = vec4(0.0); // its colour, a = 1 when there is any
"""
const TARGET_METAL: String = """
uniform sampler2D tg_wear : filter_linear_mipmap, repeat_enable; // models/vrm/target/metal_wear.png: rg dents, b scratches, a gashes
uniform float tg_marked = 0.0; // per material: 1 = this fighter has marks, the others keep their old armour
uniform vec4 tg_metal = vec4(1.0, 0.8, 1.0, 1.0); // x how much metal, y scratches, z dents, w worn edges
uniform vec4 tg_steel : source_color = vec4(0.80, 0.76, 0.74, 1.0); // bare steel, a = how dark the plate is between two lights
varying vec4 v_rest; // place in the rest pose, w = edge (tools/roster/mark_metal.gd)
"""
# Plates only (COLOR.b): the marks lie on the plate from its nearest side; the lights are fixed to the view, two hard streaks and a dark ground under
# them, as metal is drawn, and a dent bends them.
const TARGET_METAL_FRAG: String = """
			if (tg_marked * tg_metal.x > 0.0 && v_col.b > 0.3 && kind != 7 && kind != 8 && !ic_face) {
				vec3 flat_m = abs(cross(dFdx(v_rest.xyz), dFdy(v_rest.xyz)));
				vec2 lay_m = flat_m.x > flat_m.y && flat_m.x > flat_m.z ? v_rest.zy : (flat_m.y > flat_m.z ? v_rest.xz : v_rest.xy);
				vec4 wear_m = texture(tg_wear, lay_m * 2.1 + vec2(0.37 * floor(v_rest.y * 5.0), 0.0));
				vec3 n_m = normalize(n + vec3(wear_m.r - 0.5, 0.5 - wear_m.g, 0.0) * 1.5 * tg_metal.z);
				float up_m = dot(reflect(-v, n_m), normalize(vec3(-0.30, 0.86, 0.42)));
				float side_m = dot(reflect(-v, n_m), normalize(vec3(0.86, 0.18, 0.30)));
				float glint_m = 0.13 * sin((lay_m.x + lay_m.y * 1.6) * 21.0) - 0.06;
				up_m += glint_m; // a flat face gets slanting glints, not one big lit area
				vec3 steel_m = mix(vec3(dot(ALBEDO, vec3(0.299, 0.587, 0.114))), ALBEDO, 0.72);
				steel_m *= min(1.0, 0.34 / max(dot(steel_m, vec3(0.299, 0.587, 0.114)), 0.001)); // the body of a plate is never as bright as its lights
				steel_m = max(steel_m, tg_steel.rgb * tg_shade.rgb * 0.24); // nor ever quite black: a blade in his own shadow is still steel
				vec3 plate_m = steel_m * mix(tg_steel.a, 0.80, smoothstep(-0.02, 0.02, up_m + 0.10)); // the ground in it: one hard dark band
				float hot_m = step(0.90, up_m) + step(0.66, up_m) * step(up_m, 0.70) * 0.6 + step(0.93, side_m + glint_m) * 0.5;
				plate_m = mix(plate_m, tg_steel.rgb * tg_key.rgb * 1.25 * mix(0.45, 1.0, ic_band), clamp(hot_m, 0.0, 1.0) * 0.86);
				float edge_m = step(1.0 - 0.36 * tg_metal.w * (0.55 + 0.9 * wear_m.r), v_rest.w); // polished by years of use, never in a clean line
				float line_m = max(step(0.55, wear_m.b) * tg_metal.y, edge_m);
				plate_m = mix(plate_m, tg_steel.rgb * tg_key.rgb * mix(0.34, 0.80, ic_band), clamp(line_m, 0.0, 1.0) * 0.8);
				plate_m *= 1.0 - 0.82 * step(0.45, wear_m.a) * min(1.0, tg_metal.y);
				ALBEDO = mix(ALBEDO, plate_m, tg_metal.x);
			}
"""
const TARGET_FRAG: String = """
			{
				vec3 lit_t = ALBEDO * tg_key.rgb * (ic_skin ? 0.92 : tg_light.x);
				vec3 dark_t = ALBEDO * tg_shade.rgb * (ic_face ? 1.45 : 1.0); // skin_shade of target_face.gdshader
				ALBEDO = mix(dark_t, lit_t, ic_band);
				if (kind == 7) { // hair: one hard dull sheen along the top of each clump, broken where the clumps part
					float sheen_t = dot(n, normalize(vec3(-0.35, 0.86, 0.38)));
					ALBEDO = mix(ALBEDO, tg_key.rgb * tg_hair.rgb, step(tg_hair.a, sheen_t + 0.02 * sin(v_obj.x * 420.0 + v_obj.z * 160.0)) * step(0.5, ic_band));
				}
				if (tg_blood.a > 0.0) {
					float wet_t = 0.0;
					vec3 grid_t = floor(v_rest.xyz * 46.0);
					float dot_t = fract(sin(dot(grid_t, vec3(12.99, 78.23, 37.72))) * 43758.55);
					vec3 spot_t = fract(v_rest.xyz * 46.0) - 0.5 - (fract(vec3(dot_t * 91.7, dot_t * 57.3, dot_t * 23.9)) - 0.5) * 0.5;
					float round_t = 0.62 * (dot_t - 0.55) - length(spot_t * vec3(1.0, 0.6, 1.0)); // spray: every second place empty, no two alike
					float torn_t = sin(v_rest.x * 61.0 + sin(v_rest.y * 43.0) * 2.0) * sin(v_rest.y * 37.0 + v_rest.z * 71.0) * 0.30 + sin(v_rest.x * 139.0 + v_rest.z * 97.0) * 0.12;
					for (int i = 0; i < 6; i++) {
						vec3 off_t = v_rest.xyz - tg_wound[i].xyz;
						off_t.y *= off_t.y < 0.0 ? 0.42 + 0.5 * abs(sin(v_rest.x * 83.0 + v_rest.z * 59.0)) : 1.15; // it runs down in threads
						float far_t = length(off_t) / max(tg_wound[i].w, 0.0001);
						wet_t = max(wet_t, max(step(far_t, 0.80 + torn_t), step(far_t, 1.6) * step(0.0, round_t)));
					}
					vec3 red_t = tg_blood.rgb * mix(0.42, 1.0, ic_band) + tg_key.rgb * 0.30 * step(0.955, dot(n, normalize(vec3(-0.25, 0.75, 0.6)))); // wet: one small hard light
					ALBEDO = mix(ALBEDO, red_t, wet_t);
				}
				float away_t = 1.0 - clamp(dot(n, v), 0.0, 1.0);
				float left_t = dot(n, normalize(vec3(-0.62, 0.55, -0.35)));
				float right_t = dot(n, normalize(vec3(0.75, 0.25, -0.55)));
				float rim_t = step(1.0 - tg_light.z, away_t) * step(0.30, left_t) + 0.55 * step(1.0 - tg_light.z * 0.6, away_t) * step(0.42, right_t);
				ALBEDO += tg_rim.rgb * tg_light.y * rim_t * (ic_face ? 0.45 : (kind == 7 ? 0.0 : 1.0)) * (0.06 + 0.94 * smoothstep(0.02, 0.12, fl));
			}
"""
var target_on: bool = false
var target_push: float = 0.0 # degrees the lens closes in on a heavy hit (target_look.gd)
signal heavy_contact(at: Vector3)
signal heavy_taken(at: Vector3) # the rival's heavy blow landed on him

func note_heavy_contact(at: Vector3) -> void:
	heavy_contact.emit(at)

const IC2_INK_UNIFORMS: String = """
global uniform vec3 anime_key_dir;
uniform vec4 ic2_line = vec4(4.2, 0.45, 0.8, 11.0); // x px at 1080p, y uneven width, z extra weight on the shadow side, w swells per metre
"""
# The light inner edge: a second, narrower shell in front of the black one, so every contour has it: hair spikes, plates and hems
# too, whose flat normals never turn away from the camera (the edge used to be read from the normals and was missing there, dark on
# dark). Never thinner than 1.6 px of the rendered picture, or a low render scale breaks it into dots. Compiled and drawn in v2 only.
const IC2_KEY_UNIFORMS: String = """
global uniform vec3 anime_key_dir;
uniform vec4 ic2_key = vec4(1.8, 0.25, 0.0, 0.0); // x px at 1080p, y how much thinner in the breaks, z 1 = only on the side the light comes from
uniform vec4 ic2_key_col : source_color = vec4(0.88, 0.84, 0.76, 1.0);
"""
# From a few metres on only the clean outer edges keep it: on hair and in creases (lower line weight) it fell apart into dots.
const IC2_KEY_PX: String = "\t\tfloat ic2_far = smoothstep(1.6, 2.6, length(view_pos.xyz));\n\t\tpx = max(ic2_key.x, 1728.0 / VIEWPORT_SIZE.y) * step(0.01, ic2_key.x) * COLOR.g * taper * (1.0 - ic2_key.y * (1.0 - ic2_far) * step(0.35, sin(VERTEX.y * 13.0 + VERTEX.x * 9.0))) * mix(1.0, smoothstep(0.90, 0.96, COLOR.g), ic2_far) * mix(1.0, step(0.12, dot(view_n, normalize((VIEW_MATRIX * vec4(anime_key_dir, 0.0)).xyz * vec3(1.0, 0.5, 0.25) + vec3(0.0, 0.55, 0.0)))), ic2_key.z);\n"
const IC2_KEY_FRAG: String = "\tALBEDO = GRADE_VIEW(ic2_key_col.rgb);\n"
var key_mat: ShaderMaterial = null     # behind outline_mat
var vrm_key_mat: ShaderMaterial = null # behind vrm_outline_mat
const IC2_INK_PX: String = "\t\tpx = ic2_line.x * COLOR.g * (char_outline.a > 0.0 ? char_outline.a : 1.0) * (1.0 + 0.6 * grade_strength) * taper * (1.0 + step(0.5, v_hand) * step(v_hand, 1.5) * (fpp_near != 0.0 ? hand_boost - 1.0 : 0.0)) * (1.0 + ic2_line.y * sin(VERTEX.y * ic2_line.w + sin(VERTEX.x * ic2_line.w * 1.3 + VERTEX.z * 7.0) * 2.0)) * (1.0 + ic2_line.z * clamp(-dot(view_n, normalize((VIEW_MATRIX * vec4(anime_key_dir, 0.0)).xyz)), 0.0, 1.0));\n"
const IC2_PARAMS: Array[String] = ["ic2_front", "ic2_shape", "ic2_tone", "ic2_cloth", "ic2_earth", "tg_key", "tg_shade", "tg_rim", "tg_light", "tg_steel", "tg_metal"]
const IC_CEL_PARAMS: Array[String] = ["ic_skin_lit", "ic_skin_shade", "ic_cloth_lit", "ic_cloth_shade", "ic_accent", "ic_rim", "ic_ink_fill", "ic_params", "ic_hatch", "ic_hatch_dir"]

# LOW tier, Tab 8 perf_low_simple_cel: the parts between //LOW_CUT{ and //LOW_CUT} are not compiled at all (a second
# albedo fetch, the radial cloth folds, tone ramp, core shadow, MatCap). Bands, rim, face shapes and hit flash stay.
var low_cel_on: bool = false

static func low_cel(code: String) -> String:
	var parts: PackedStringArray = code.split("//LOW_CUT{")
	var out: String = parts[0]
	for i in range(1, parts.size()):
		out += parts[i].get_slice("//LOW_CUT}", 1)
	return out

# mode: 0 the game's own look, 1 Ink Comic, 2 Ink Comic v2.
func _look_mode() -> int:
	return 2 if ink_v2_on else (1 if ink_comic_on else 0)

func _ic_cel(code: String, mode: int) -> String:
	if low_cel_on:
		code = low_cel(code)
	var parts: Array = [["", "", "", "", ""], ["", IC_DECL, IC_BAND_FACE, IC_BAND_BODY, IC_FRAG],
		[IC2_UNIFORMS, IC_DECL + "\t\tfloat ic2_black = 0.0;\n\t\tvec3 ic2_l = normalize(l + vec3(0.0, 0.25, ic2_front));\n", IC2_BAND_FACE, IC2_BAND_BODY, IC2_FRAG]][mode]
	var marks: Array[String] = ["//IC2_UNIFORMS", "//IC_DECL", "//IC_BAND_FACE", "//IC_BAND_BODY", "//IC_FRAG"]
	for i in range(marks.size()):
		code = code.replace(marks[i], parts[i])
	code = code.replace("//TARGET_FIGHTER", TARGET_FRAG.replace("				float away_t =", TARGET_METAL_FRAG + "				float away_t =") if target_on and mode == 2 else "").replace("//TARGET_VERT", "	v_rest = CUSTOM0;" if target_on and mode == 2 else "")
	if target_on and mode == 2:
		code = code.replace("uniform vec4 ic2_earth", TARGET_UNIFORMS + TARGET_METAL + "uniform vec4 ic2_earth").replace("ic_band = step(cut, ic2_nl + ic2_w * ic2_shape.y * 0.4);", "ic_band = v_col.a > 0.5 ? smoothstep(-0.012, 0.012, ic2_nl - cut - tg_light.w) : step(cut, ic2_nl + ic2_w * ic2_shape.y * 0.4);")
	# The floor under dark colours makes steel, coat and hair one tone; Ink v2 sets its own darks further down.
	return code.replace("//IC2_FLOOR", "\t\tfloor_k = 0.03;" if mode == 2 else "")

func _ic_ink(code: String, mode: int) -> String:
	code = code.replace("//IC2_INK_UNIFORMS", IC2_INK_UNIFORMS if mode == 2 else "")
	var line: String = ["", IC_INK_PX, IC2_INK_PX][mode]
	if target_on and mode == 2: # his jaw (outline weight 0.87 to 0.9, vrm_converter_target.gd) has the heaviest line of the face
		line = line.replace("ic2_line.x * COLOR.g", "ic2_line.x * COLOR.g * (COLOR.g > 0.868 && COLOR.g < 0.9 ? 1.9 : 1.0)")
	return code.replace("//IC_INK_PX", line).replace("//IC_INK_FRAG", IC_INK_FRAG if mode > 0 else "")

func _body_cel_code(mode: int) -> String:
	return _ic_cel(_cel_src.replace("//NEAR_CUT", ""), mode)

func _vrm_ink_code(mode: int) -> String:
	return _ic_ink(_ink_src.replace("//NEAR_CUT", "").replace("//HULL_CULL", "\tif (v_away < -hull_cull) { discard; }"), mode)

# The same shell code with its own width and colour, a hair nearer than the black one.
func _key_code(vrm: bool) -> String:
	return _ink_src.replace("//NEAR_CUT", "").replace("//HULL_CULL", "\tif (v_away < -hull_cull) { discard; }" if vrm else "").replace("view_pos.z -= 0.012;", "view_pos.z -= 0.006;") \
		.replace("//IC2_INK_UNIFORMS", IC2_KEY_UNIFORMS).replace("//IC_INK_PX", IC2_KEY_PX + "\t\tif (COLOR.g < 0.9) { clip = vec4(0.0, 0.0, -10.0, 1.0); }\n" if target_on else IC2_KEY_PX).replace("//IC_INK_FRAG", IC2_KEY_FRAG) # TARGET: no pale wire round hair and face

func _hang_key_line(mode: int) -> void:
	if mode == 2 and key_mat == null:
		key_mat = ShaderMaterial.new()
		key_mat.shader = Shader.new()
		ShaderSwap.write(key_mat.shader, _key_code(false))
		vrm_key_mat = ShaderMaterial.new()
		vrm_key_mat.shader = Shader.new()
		ShaderSwap.write(vrm_key_mat.shader, _key_code(true))
		for line in [key_mat, vrm_key_mat]:
			line.set_shader_parameter("ink_push", data_store.tuning_get("ink_push_m", 0.04) if data_store != null else 0.04)
		vrm_key_mat.set_shader_parameter("hull_cull", data_store.tuning_get("vrm_hull_cull", 0.4) if data_store != null else 0.4)
	elif key_mat != null and key_mat.shader.code != _key_code(false):
		ShaderSwap.write(key_mat.shader, _key_code(false))
		ShaderSwap.write(vrm_key_mat.shader, _key_code(true))
	outline_mat.next_pass = key_mat if mode == 2 else null
	vrm_outline_mat.next_pass = vrm_key_mat if mode == 2 else null

# Writes the code of all five fighter shaders (cel, first-person cut copy, ink shell, VRM ink shell, cut ink shell).
# Materials keep their parameters; every fighter shares these Shader objects (VRM materials are duplicates of anime_mat).
func _compile_fighter_shaders() -> void:
	if _cel_src.is_empty():
		return
	var mode: int = _look_mode()
	ShaderSwap.write(outline_mat.shader, _ic_ink(_ink_src.replace("//NEAR_CUT", "").replace("//HULL_CULL", ""), mode))
	ShaderSwap.write(vrm_outline_mat.shader, _vrm_ink_code(mode))
	_hang_key_line(mode)
	ShaderSwap.write(anime_mat.shader, _body_cel_code(mode))
	# v_hand: 0 body, 1 bare hand (kept), 2 cuff (hidden), 3 torso (hidden unless fpp_near < 0, the Tab 8 "show torso" case).
	# Sleeve cap: culling is off for the cut copy so the inside of a cut arm tube is seen, and back faces
	# within fpp_cut_params.x of the cut are painted a flat dark cloth tone (a closed sleeve end); other back faces are discarded.
	ShaderSwap.write(_cut_shader, _ic_cel(_cel_src.replace("render_mode unshaded;", "render_mode unshaded, cull_disabled;").replace("\tALBEDO = GRADE_VIEW(ALBEDO);\n}", "\tALBEDO = GRADE_VIEW(ALBEDO);\n\tif (sleeve_cap) { ALBEDO = GRADE_VIEW(albedo.rgb * 0.22); }\n}").replace("//NEAR_CUT", "\tbool sleeve_cap = false;\n\tif (!FRONT_FACING) { if (v_hand < 0.5 && fpp_near > 0.0 && length(VERTEX) < fpp_near + fpp_cut_params.x) { sleeve_cap = true; } else { discard; } }\n\tif ((v_hand > 1.5 && v_hand < 2.5) || (v_hand > 2.5 && fpp_near >= 0.0) || (v_hand < 0.5 && length(VERTEX) < abs(fpp_near))) { discard; }"), mode))
	ShaderSwap.write(_cut_outline_shader, _ic_ink(_ink_src.replace("//HULL_CULL", "").replace("//NEAR_CUT", "\tif (fpp_near != 0.0 && ((v_hand > 1.5 && v_hand < 2.5) || (v_hand > 2.5 && fpp_near > 0.0) || (v_hand < 0.5 && length(VERTEX) < abs(fpp_near) + 0.16))) { discard; }"), mode))

# Called by the look director. values: colours (region look) + numbers (Tab 8). The code flips only when a switch changes.
func set_ink_comic(on: bool, values: Dictionary = {}, v2: bool = false) -> void:
	if anime_mat == null:
		return
	var target: bool = v2 and data_store != null and data_store.quality_tier_index() == CombatData.TARGET_TIER
	if on != ink_comic_on or v2 != ink_v2_on or target != target_on:
		target_on = target
		ink_comic_on = on
		ink_v2_on = v2
		_compile_fighter_shaders()
		_cut_mats.clear()
	if not (on or v2):
		return
	_write_ink_values(anime_mat, [outline_mat, vrm_outline_mat], values)
	_sync_cel_materials()

func _write_ink_values(cel: ShaderMaterial, inks: Array, values: Dictionary) -> void:
	for key in IC_CEL_PARAMS + IC2_PARAMS:
		if values.has(key):
			cel.set_shader_parameter(key, values[key])
	for ink in inks:
		for key in ["ic_ink", "ic_ink_px", "ic2_line"]:
			if values.has(key):
				(ink as ShaderMaterial).set_shader_parameter(key, values[key])
		for key in ["ic2_key", "ic2_key_col"]:
			if values.has(key) and (ink as ShaderMaterial).next_pass is ShaderMaterial:
				((ink as ShaderMaterial).next_pass as ShaderMaterial).set_shader_parameter(key, values[key])

# A copy of a fighter's materials in one fixed look, whatever the game wears now: the compare view shows two looks at once.
# Every surface gets its own material on two shaders of its own, so nothing the live fighter uses is touched.
func dress_in_look(root: Node, mode: int, values: Dictionary) -> void:
	if anime_mat == null or root == null:
		return
	var cel := Shader.new()
	cel.code = _body_cel_code(mode)
	var hull := Shader.new()
	hull.code = _vrm_ink_code(mode)
	var made: Dictionary = {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in range(mi.get_surface_override_material_count()):
			var src := mi.get_surface_override_material(i) as ShaderMaterial
			if src == null or src.shader != anime_mat.shader:
				continue
			if not made.has(src):
				var copy := src.duplicate() as ShaderMaterial
				copy.shader = cel
				var inks: Array = []
				if src.next_pass is ShaderMaterial:
					var line := src.next_pass.duplicate() as ShaderMaterial
					line.shader = hull
					line.next_pass = null
					if mode == 2:
						var key := ShaderMaterial.new()
						key.shader = Shader.new()
						key.shader.code = _key_code(true)
						line.next_pass = key
					copy.next_pass = line
					inks.append(line)
				_write_ink_values(copy, inks, values)
				made[src] = copy
			mi.set_surface_override_material(i, made[src])

var _cut_mats: Dictionary = {} # ordinary material -> its near-cut copy

# Swaps a fighter between the ordinary materials and the copies that drop pixels
# closer than fpp_near (an instance uniform).
func set_near_cut(root: Node, on: bool) -> void:
	if root == null or anime_mat == null:
		return
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in range(mi.get_surface_override_material_count()):
			var mat := mi.get_surface_override_material(s) as ShaderMaterial
			if mat == null:
				continue
			if mat.has_meta("cut_of"):
				if on and _cut_mats.get(mat.get_meta("cut_of")) == mat:
					continue
				mat = mat.get_meta("cut_of")
				mi.set_surface_override_material(s, mat)
			if on and mat.shader == anime_mat.shader:
				mi.set_surface_override_material(s, _cut_material(mat))

# A change of tier or model hangs the ordinary materials back on: in first person his own shoulders would stand before the lens.
func near_cut_worn(root: Node) -> bool:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in range(mi.get_surface_override_material_count()):
			var mat := mi.get_surface_override_material(s) as ShaderMaterial
			if mat != null and mat.shader == anime_mat.shader:
				return false
	return true

func _cut_material(mat: ShaderMaterial) -> ShaderMaterial:
	if not _cut_mats.has(mat):
		var copy := mat.duplicate() as ShaderMaterial
		copy.shader = _cut_shader
		if mat.next_pass is ShaderMaterial:
			var ink := mat.next_pass.duplicate() as ShaderMaterial
			ink.shader = _cut_outline_shader
			ink.next_pass = null # no light edge on one's own arms: its shell is not cut at the lens
			copy.next_pass = ink
		copy.set_meta("cut_of", mat)
		_cut_mats[mat] = copy
	# The ink pass follows the source material (a tier change may have removed it).
	var cut: ShaderMaterial = _cut_mats[mat]
	if mat.next_pass == null:
		cut.next_pass = null
	elif cut.next_pass == null and mat.next_pass is ShaderMaterial:
		var again := mat.next_pass.duplicate() as ShaderMaterial
		again.shader = _cut_outline_shader
		again.next_pass = null
		cut.next_pass = again
	return cut

# Throwaway copies of your fighter's meshes wearing the near-cut materials, for
# the shader warm-up to draw.
func near_cut_proxies() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if custom_model_root == null or anime_mat == null:
		return out
	for node in custom_model_root.find_children("*", "MeshInstance3D", true, false):
		var source := node as MeshInstance3D
		if source.mesh == null:
			continue
		var proxy := MeshInstance3D.new()
		proxy.mesh = source.mesh
		for s in range(source.mesh.get_surface_count()):
			var mat := source.get_surface_override_material(s) as ShaderMaterial
			if mat != null and mat.shader == anime_mat.shader:
				proxy.set_surface_override_material(s, _cut_material(mat))
		out.append(proxy)
	return out

func set_outlines(on: bool) -> void:
	if anime_mat:
		anime_mat.next_pass = outline_mat if on else null
		_sync_cel_materials()

# Opaque cel with no ink pass: the alpha-hashed veil it replaces shimmered as
# noise at every angle. No next_pass, so it costs no extra draw call.
var _veil_mat: ShaderMaterial = null

func _veil_material() -> ShaderMaterial:
	if _veil_mat == null:
		_veil_mat = anime_mat.duplicate() as ShaderMaterial
		_veil_mat.set_shader_parameter("albedo", CEL_ALBEDO["cathedralveil"])
		_veil_mat.next_pass = null
	return _veil_mat

const INK_ATLAS_NAME: String = "InkAtlas"
const INK_PALETTE_PATH: String = "res://data/ink_palette.json"
const INK_PALETTE_SIZE: int = 48
const INK_KINDS: Dictionary = {"cel": 0, "gilded": 1, "ash": 2, "void": 3, "star": 4, "eye": 5, "glow": 6}
var _ink_mat: ShaderMaterial = null
var _ink_bare_mat: ShaderMaterial = null

# Every merged fighter surface shares one of two materials: with the ink pass, or
# without it for a surface that has no outline weight anywhere.
func _ink_material(inked: bool) -> ShaderMaterial:
	var found: ShaderMaterial = _ink_mat if inked else _ink_bare_mat
	if found != null:
		return found
	var colors := PackedColorArray()
	var kinds := PackedFloat32Array()
	colors.resize(INK_PALETTE_SIZE)
	kinds.resize(INK_PALETTE_SIZE)
	var parsed: Variant = CombatData.read_json_dict(INK_PALETTE_PATH)
	var rows: Array = (parsed as Dictionary).get("materials", []) if parsed != null else []
	if rows.is_empty() or rows.size() > INK_PALETTE_SIZE:
		push_error("ink palette must hold 1..%d materials, got %d" % [INK_PALETTE_SIZE, rows.size()])
	for i in range(mini(rows.size(), INK_PALETTE_SIZE)):
		var rgb: Array = rows[i]["albedo"]
		colors[i] = Color(rgb[0], rgb[1], rgb[2])
		kinds[i] = float(INK_KINDS.get(rows[i]["kind"], 0))
	var m := anime_mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("use_palette", 1.0)
	m.set_shader_parameter("ink_palette", colors)
	m.set_shader_parameter("ink_kind", kinds)
	m.next_pass = anime_mat.next_pass if inked else null
	if inked:
		_ink_mat = m
	else:
		_ink_bare_mat = m
	update_eye_shader()
	return m

func _surface_wants_ink(mesh: Mesh, surface: int) -> bool:
	var colors: Variant = mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
	if not (colors is PackedColorArray) or (colors as PackedColorArray).is_empty():
		return true
	for c in (colors as PackedColorArray):
		if c.g > 0.02:
			return true
	return false

func _cel_material_for(mat_name: String) -> ShaderMaterial:
	var key := mat_name.to_lower()
	if _cel_mat_cache.has(key):
		return _cel_mat_cache[key] as ShaderMaterial
	var m := anime_mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("albedo", CEL_ALBEDO.get(key, Color(0.18, 0.20, 0.26)))
	_cel_mat_cache[key] = m
	return m

# Tab-8 sliders and the quality tier write to anime_mat; the per-surface copies
# have to follow or the character ignores every slider.
# The ink pass VRM fighters wear: the ordinary shell with open-sleeve culling, or nothing when ink is off for this tier.
func vrm_ink_pass() -> ShaderMaterial:
	return vrm_outline_mat if anime_mat != null and anime_mat.next_pass != null else null

func _sync_cel_materials() -> void:
	if not anime_mat:
		return
	_cut_mats.clear() # rebuilt from the current values on the next near-cut pass
	if _veil_mat != null:
		for p in CEL_SHARED_PARAMS:
			_veil_mat.set_shader_parameter(p, anime_mat.get_shader_parameter(p))
	if _ink_mat != null:
		_ink_mat.next_pass = anime_mat.next_pass
	for merged in [_ink_mat, _ink_bare_mat]:
		if merged == null:
			continue
		merged.set_shader_parameter("rim_color", anime_mat.get_shader_parameter("rim_color"))
		for p in CEL_SHARED_PARAMS:
			merged.set_shader_parameter(p, anime_mat.get_shader_parameter(p))
	# Accent copies keep their own albedo and rim colour; every other knob follows.
	for accent in _accent_mats.values():
		(accent as ShaderMaterial).next_pass = anime_mat.next_pass
		for p in CEL_SHARED_PARAMS:
			(accent as ShaderMaterial).set_shader_parameter(p, anime_mat.get_shader_parameter(p))
	for k in _cel_mat_cache.keys():
		var m = _cel_mat_cache[k]
		if not (m is ShaderMaterial) or not is_instance_valid(m):
			continue
		if not (m as ShaderMaterial).has_meta("no_outline"):
			(m as ShaderMaterial).next_pass = vrm_ink_pass() if str(k).begins_with("vrm:") else anime_mat.next_pass
		(m as ShaderMaterial).set_shader_parameter("rim_color", anime_mat.get_shader_parameter("rim_color"))
		for p in CEL_SHARED_PARAMS:
			(m as ShaderMaterial).set_shader_parameter(p, anime_mat.get_shader_parameter(p))

func _apply_seinen_shader_to_glb(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			for s_idx in range(mi.mesh.get_surface_count()):
				var smat := mi.mesh.surface_get_material(s_idx)
				var mname := smat.resource_name if smat else ""
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if mname == INK_ATLAS_NAME:
					mi.set_surface_override_material(s_idx, _ink_material(_surface_wants_ink(mi.mesh, s_idx)))
				elif "VoidFace" in mname:
					var vmat := StandardMaterial3D.new()
					vmat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
					vmat.albedo_color = Color(0.005, 0.005, 0.01)
					mi.set_surface_override_material(s_idx, vmat)
				elif "CrimsonEye" in mname:
					mi.set_surface_override_material(s_idx, eye_mat)
				elif "GildedFiligree" in mname:
					mi.set_surface_override_material(s_idx, _accent_material_for("gilded", Color(0.95, 0.74, 0.22, 1.0), Color(1.0, 0.92, 0.55, 1.0)))
				elif "CathedralVeil" in mname:
					mi.set_surface_override_material(s_idx, _veil_material())
				elif "PorcelainLily" in mname or "AshVestment" in mname:
					mi.set_surface_override_material(s_idx, _accent_material_for("ash", Color(0.95, 0.92, 0.86, 1.0), Color(1.0, 0.85, 0.45, 1.0)))
				else:
					if "starlightcore" in mname.to_lower():
						# Brave's new Cosmic Halo Hero face flare: an unshaded blazing
						# warm-white-gold emissive with zero outline so the flare
						# reads cleanly even in pitch-black shadows. Matched
						# case-insensitively against the GLB surface name.
						var shim := StandardMaterial3D.new()
						shim.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
						shim.albedo_color = Color(1.0, 0.94, 0.72)
						shim.emission_enabled = true
						shim.emission = Color(1.0, 0.94, 0.72)
						shim.emission_energy_multiplier = 2.4
						mi.set_surface_override_material(s_idx, shim)
					else:
						mi.set_surface_override_material(s_idx, _cel_material_for(mname))
	for c in n.get_children():
		_apply_seinen_shader_to_glb(c)
	_sync_cel_materials()

func play_character_anim(anim_name: String) -> void:
	if not active_anim_player: return
	for candidate in [anim_name, anim_name.to_lower()]:
		if active_anim_player.has_animation(candidate):
			if candidate.begins_with("slash_"):
				# 0.85 of the authored length still reads as a full swing but lets
				# the next locomotion tick recover without a hard cut.
				var anim: Animation = active_anim_player.get_animation(candidate)
				slash_anim_lock = maxf(0.12, (anim.length if anim != null else 0.24) * 0.85)
			active_anim_player.speed_scale = 1.0
			active_anim_player.play(candidate)
			active_anim_player.seek(0.0, true)
			current_anim_clip = candidate
			return

# V9 Wave 3: one guarded entry point for the signature moveset clips. Brave's
# feint_snap / cleave_arc / air_slam / awaken_roar may not exist in an older
# hero.glb, so the preferred clip falls back to an existing bake instead of
# erroring, and the caller's beat is still held on slash_anim_lock. Returns the
# clip actually chosen ("" when the rig owns neither).
func play_combat_clip(preferred: String, fallback: String, lock_sec: float = 0.36) -> String:
	var chosen: String = ""
	if active_anim_player:
		if not preferred.is_empty() and active_anim_player.has_animation(preferred):
			chosen = preferred
		elif not fallback.is_empty() and active_anim_player.has_animation(fallback):
			chosen = fallback
	slash_anim_lock = maxf(slash_anim_lock, lock_sec)
	if chosen.is_empty() or active_anim_player == null:
		return ""
	if fpp_view_active and has_own_library() and active_anim_player.has_animation(chosen + "_fpp"):
		chosen += "_fpp"
	active_anim_player.speed_scale = 1.0
	active_anim_player.play(chosen)
	if tune_bool("anim_stepped_12fps", true):
		active_anim_player.advance(0.0)
	active_anim_player.seek(0.0, true)
	current_anim_clip = chosen
	return chosen

# V9 Wave 1: Art Pass 3 baked run_stride / dash_lunge / hit_recoil / ko_collapse
# (plus guard_sway) into hero.glb. One guarded entry point so the locomotion
# picker can never cut an active slash_* swing, and a missing clip is harmless.
func play_locomotion_clip(clip_name: String, blend: float = 0.12, speed: float = 1.0) -> bool:
	if active_anim_player == null:
		return false
	if has_own_library():
		blend = 0.0 # his body melts one move into the next (target_body.gd)
	if slash_anim_lock > 0.0 and clip_name != current_anim_clip:
		return false
	if not active_anim_player.has_animation(clip_name):
		return false
	if current_anim_clip == clip_name:
		active_anim_player.speed_scale = speed
		return true
	active_anim_player.play(clip_name, blend, speed)
	if tune_bool("anim_stepped_12fps", true):
		active_anim_player.advance(0.0)
	current_anim_clip = clip_name
	return true

# Block M2: the winner's own pose is on (fighters without one keep the shared idle).
var ko_s: float = 0.0 # seconds since the rival is beaten (target_look.gd counts them, slow motion or not)

# TARGET: the fall is still being watched; the winner's pose, the turn of the lens and the card wait.
func ko_holds() -> bool:
	return combat != null and data_store != null and data_store.quality_tier_index() == 4 and str(combat.get("result_state")) == "VICTORY" and not pvp_rules and ko_s < tune_f("target_ko_s", 1.5)

func posing_win() -> bool:
	return combat != null and not ko_holds() and not is_defeated and str(combat.get("result_state")) == "VICTORY" and is_on_floor() \
		and active_anim_player != null and active_anim_player.has_animation("win_pose")

# A fighter with a movement library of his own (TARGET tier) is drawn by target_moves.gd.
var own_moves := TargetMoves.new()
var slide_s: float = 0.0 # a blocked blow is still pushing him over the floor (target_moves.gd)

# A blow stopped against the raised guard. Only the one with a library of his own gives way for now.
func guard_struck(push: Vector3) -> void:
	if has_own_library() and not is_defeated and state != MoveState.HITSTUN:
		own_moves.blocked(self, push)
const TargetMoves := preload("res://target_moves.gd")
var _move_wish: bool = false

func wants_to_move() -> bool:
	return _move_wish

func has_own_library() -> bool:
	return custom_model_root != null and active_anim_player != null and VrmFighter.has_library(custom_model_root)

# One decision per physics tick: defeated > hitstun > dash > guard > run > idle.
func _update_locomotion_clips() -> void:
	if active_anim_player == null:
		return
	if has_own_library():
		if posing_win() and camera != null and visual_root != null:
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, facing_yaw(camera.global_position - global_position, visual_root.rotation.y) + 0.4, 0.2)
		if weapon != null and is_instance_valid(weapon):
			weapon.tick(self, get_physics_process_delta_time())
		elif stats.has("weapon") and WeaponMode.offered(self):
			_wear_weapon()
		own_moves.tick(self, get_physics_process_delta_time())
		return
	if is_defeated:
		play_locomotion_clip("ko_collapse", 0.08)
		return
	# Block M2: the winner's own pose stays up under the result card; an intro gives way to the first step.
	if posing_win():
		play_locomotion_clip("win_pose", 0.1)
		if camera != null and visual_root != null: # he turns to the lens; the pose itself stands about 70 degrees off it
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, facing_yaw(camera.global_position - global_position, visual_root.rotation.y) - 0.6, 0.2)
		return
	if current_anim_clip == "intro" and slash_anim_lock > 0.0 and Vector2(velocity.x, velocity.z).length() > 1.5:
		slash_anim_lock = 0.0
	# First person: the recoil and run clips are third-person poses that take the hands below the lens, so the raised-fist
	# clip stays on (only the arms are drawn there, and the camera itself carries the hit and the run).
	var fpp_hands: bool = fpp_view_active and tune_bool("fpp_arms_always", true) and is_unarmed() and active_anim_player.has_animation("fist_idle_fpp")
	if fpp_hands and (state == MoveState.HITSTUN or state == MoveState.GROUND or state == MoveState.SPRINT):
		play_locomotion_clip("fist_idle_fpp", 0.08)
		return
	if state == MoveState.HITSTUN:
		play_locomotion_clip("hit_recoil", 0.05)
		return
	if state == MoveState.DASH or superdash_pierce_timer > 0.0:
		play_locomotion_clip("dash_lunge", 0.04)
		return
	if state == MoveState.GUARD:
		play_locomotion_clip("guard_sway", 0.12)
		return
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and h_speed > 0.4 and h_speed < run_speed * tune_f("moves_walk_share", 0.45) and active_anim_player.has_animation("walk_prowl"):
		play_locomotion_clip("walk_prowl", 0.14, clampf(h_speed / maxf(1.0, run_speed * 0.3), 0.7, 1.5))
		return
	if is_on_floor() and h_speed > 1.5:
		play_locomotion_clip("run_stride", 0.14, clampf(h_speed / maxf(1.0, run_speed), 0.85, 1.45))
		return
	if is_unarmed() and active_anim_player.has_animation("fist_idle"):
		var guard_clip: String = "fist_idle"
		if fpp_view_active and active_anim_player.has_animation("fist_idle_fpp"):
			guard_clip = "fist_idle_fpp"
		play_locomotion_clip(guard_clip, 0.18)
		return
	play_locomotion_clip("idle", 0.18)

func tune_f(key: String, fallback: float) -> float:
	return data_store.tuning_get(key, fallback) if data_store != null else fallback

# Fight start: a fighter with an intro of his own plays it once; anything the player does cuts it short.
func play_intro() -> void:
	if active_anim_player != null and active_anim_player.has_animation("intro"):
		play_combat_clip("intro", "", active_anim_player.get_animation("intro").length)

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer: return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_anim_player(c)
		if r: return r
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n as Skeleton3D
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r: return r
	return null

# Every key by name (keys.gd); called again when the save is read and when the player changes one.
func _register_input_actions() -> void:
	Keys.apply(data_store.key_binds if data_store != null else {})

# Returns the new is_locked_on state. `cycle_target` keeps the lock and steps to
# the next live rival (the dedicated lock button's tap-vs-hold gesture).
func toggle_lock_on(cycle_target: bool = false) -> bool:
	if is_locked_on and cycle_target:
		cycle_lock_target()
		return is_locked_on
	if is_locked_on:
		is_locked_on = false
		lock_target = null
		return false
	cycle_lock_target()
	return is_locked_on

func cycle_lock_target() -> void:
	var targets := get_tree().get_nodes_in_group("lock_on_targets")
	var valid_targets: Array[Node3D] = []
	for t in targets:
		if t is Node3D and t != self:
			valid_targets.append(t as Node3D)
	if valid_targets.is_empty():
		is_locked_on = false
		lock_target = null
		return
	if not is_locked_on or not is_instance_valid(lock_target):
		lock_target = valid_targets[0]
		is_locked_on = true
	else:
		var idx := valid_targets.find(lock_target)
		lock_target = valid_targets[(idx + 1) % valid_targets.size()]
		is_locked_on = true

func _unhandled_input(event: InputEvent) -> void:
	if is_captured_mouse_touch(event):
		# The pointer may have been captured mid-drag: still honour the release.
		if event is InputEventScreenTouch and not event.pressed and event.index == right_look_touch_id:
			right_look_touch_id = -1
		return
	if combat != null and combat.signs.takes(event):
		return
	var vp_size := get_viewport().get_visible_rect().size

	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var sens: float = data_store.tuning_get("pc_mouse_look_sens", 0.18) if data_store else 0.18
		cam_rot_y -= event.relative.x * sens
		cam_rot_x = clampf(cam_rot_x - event.relative.y * sens, camera_pitch_min, camera_pitch_max)

	if event is InputEventScreenTouch:
		if event.pressed:
			# A finger on a control belongs to that control: it neither steers, turns the camera, nor (a short tap on the left half) jumps.
			if combat and (combat.is_point_in_right_dot(event.position) or combat.is_point_in_left_dot(event.position) or combat.is_point_in_tuner(event.position) or combat.is_point_on_button(event.position)):
				return
			if combat and combat.build_mode_active and event.position.y > 68.0:
				combat.handle_build_tap(event.position)
				return
			if event.position.x < vp_size.x * 0.5:
				if left_touch_id == -1:
					left_touch_id = event.index
					left_touch_start = event.position
					left_touch_current = event.position
					left_touch_start_time = Time.get_ticks_msec() / 1000.0
					steps.press(event.position)
					is_left_dragging = false
			else:
				if right_look_touch_id == -1:
					right_look_touch_id = event.index
		else:
			if event.index == left_touch_id:
				# A canceled touch is not a gesture: no jump, no flick dash.
				if not event.is_canceled():
					_handle_left_release(event.position)
				left_touch_id = -1
				is_left_dragging = false
			elif event.index == right_look_touch_id:
				right_look_touch_id = -1

	elif event is InputEventScreenDrag:
		if event.index == left_touch_id:
			left_touch_current = event.position
			steps.move(event.position)
			if left_touch_current.distance_to(left_touch_start) > 16.0:
				is_left_dragging = true
			left_flick_peak_dist = maxf(left_flick_peak_dist, left_touch_current.distance_to(left_touch_start))
			if left_flick_peak_dist > 0.0 and left_flick_peak_time <= 0.0:
				left_flick_peak_time = Time.get_ticks_msec() / 1000.0
		# Emulated drags are the mouse wearing a finger costume: never camera look.
		elif event.index == right_look_touch_id and event.device != InputEvent.DEVICE_ID_EMULATION and not event.is_canceled():
			cam_rot_y -= event.relative.x * camera_sensitivity
			cam_rot_x = clampf(cam_rot_x - event.relative.y * camera_sensitivity, camera_pitch_min, camera_pitch_max)

	if event.is_action_pressed("lock_on"):
		toggle_lock_on()
	if event.is_action_pressed("view"):
		cycle_camera_mode()
	if p5_camera_override:
		return
	if event.is_action_pressed("jump"):
		request_jump()
	if event.is_action_pressed("turn"):
		steps.turn(self)
	if event.is_action_pressed("dash"):
		var in_v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if in_v.y > 0.75 and SwipeSteps.on(self):
			steps.back(self)
			return
		var cf: Vector3 = stick_ahead()
		var cr: Vector3 = cf.cross(Vector3.UP)
		var d := (cr * in_v.x + cf * -in_v.y).normalized()
		if d.length_squared() < 0.01: d = cf
		trigger_dash(d)

func _handle_left_release(pos: Vector2) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	var delta := pos - left_touch_start
	var dist := delta.length()
	var dir := delta.normalized()
	var duration := now - left_touch_start_time

	if steps.lift(self, pos, duration, LEFT_FLICK_MIN_PX, LEFT_FLICK_MAX_PX):
		left_flick_times.clear()
		return

	# A flick is a quick, short travel: clear the pixel floor, stay inside the
	# quick window, and have peaked early so a held drag never fires.
	var peaked_quick: bool = (left_flick_peak_time - left_touch_start_time) <= LEFT_FLICK_PEAK_WINDOW
	if dist >= LEFT_FLICK_MIN_PX and duration <= 0.24 and peaked_quick and dist <= LEFT_FLICK_MAX_PX:
		if _was_left_flick_recently(now):
			_try_superdash_flick(now)
		else:
			_note_left_flick(now)
			_dash_from_flick(pos, dir)
			if dir.y < -0.75:
				steps.ahead(self)
		return

	# Preserve the original short-tap jump (under 28 px) and its sub-quarter-second
	# window. The old 28-36 px dead zone resolved to a jump for <28 and a dash
	# for >=36; keep a short <36 tap a jump so the flick floor above is the only
	# place a real directional dash is produced.
	if duration < 0.24 and dist < 36.0:
		_trigger_jump()

func _was_left_flick_recently(now: float) -> bool:
	var recent: float = -1.0
	for t in left_flick_times:
		if float(t) > recent:
			recent = float(t)
	return recent > 0.0 and (now - recent) <= LEFT_DOUBLE_FLICK_GAP

func _try_superdash_flick(_now: float) -> void:
	left_flick_times.clear()
	if trigger_superdash_pierce():
		return
	# No mana / busy: the same flick still reads as a dash so the input never
	# appears dead.
	_dash_from_flick(Vector2.LEFT, Vector2.RIGHT)

func _dash_from_flick(_pos: Vector2, dir: Vector2) -> void:
	var cf: Vector3 = stick_ahead()
	var cr: Vector3 = cf.cross(Vector3.UP)
	var w_dir := (cr * dir.x + cf * -dir.y).normalized()
	if w_dir.length_squared() < 0.01:
		return
	if not is_on_floor() and data_store and data_store.tuning_bool("ab_air_boost_enabled", true):
		# Air-boost: airborne the flick boosts instead of walking, which is what
		# lets the hero chain between floating monoliths. It reuses the dash
		# velocity and state so the travel, FOV kick and VFX all behave alike.
		if dash_cd_timer <= 0.0:
			air_boost_active = true
			_start_dash(w_dir)
			air_boost_timer = dash.time
			whip_lag_timer = camera_whip_lag
			if dash_vfx:
				dash_vfx.dash_accent = own_accent()
				dash_vfx.trigger_style_fx(dash_style, dash_start_pos, global_position + dash_dir * 6.0, visual_root, afterimage_enabled)
				dash_vfx.check_destruction(global_position, 3.2, dash_dir, false)
		return
	trigger_dash(w_dir)

# Record the flick so a quick follow-up flick within the superdash window is
# detected on the NEXT release. The first release is a plain dash.
func _note_left_flick(now: float) -> void:
	left_flick_times.append(now)
	# Bound the list so it cannot grow without limit across a long session.
	while left_flick_times.size() > 8:
		left_flick_times.pop_front()
	if left_flick_times.size() > 2 and (now - left_flick_times[0]) > 0.6:
		left_flick_times.clear()

func _trigger_jump() -> void:
	if combat != null and is_on_floor() and combat.air.chase(combat): # he hangs up there: after him
		return
	if state == MoveState.HITSTUN: return
	if is_wall_running and WallRun.mine(self):
		wall.jump(self)
		return
	if is_wall_running:
		# Wall kick-off: launch away from the wall and up, the anime backflip exit.
		var kick: float = 18.0
		if data_store:
			kick = data_store.tuning_get("wall_kick_force", 18.0)
		var n := wall_run_normal
		if n.length_squared() < 0.01:
			n = -visual_root.global_transform.basis.z
		velocity = n.normalized() * kick + Vector3(0.0, jump_velocity * 1.1, 0.0)
		state = MoveState.AIR
		jump_count = 1
		var push_dir := n.normalized()
		_end_wall_run(0.35)
		if dash_vfx:
			dash_vfx.play_sfx(DashVFX.SFX_WALL_KICK)
			dash_vfx.spawn_step_sigil(global_position + Vector3(0, 0.8, 0), Color(0.55, 0.92, 1.0), 1.5)
			dash_vfx.spawn_cel_smoke(global_position + Vector3(0, 0.9, 0), 4, push_dir, 0.7)
		return
	if jump_count < max_jumps:
		jump_count += 1
		state = MoveState.AIR
		velocity.y = jump_apex_speed(jump_velocity * (1.12 if jump_count == 2 else 1.0))
		if dash_vfx:
			dash_vfx.spawn_step_sigil(global_position, Color(0.95, 0.95, 1.0), 1.1)

# C1: a jump never rises more than `jump_apex_x` fighter heights above the last floor (default 1.5, about 2.7 m). Before this
# the raw 13.5 m/s launch under 9.8 gravity rose 9.4 m (11.7 m with the air step), far out of frame. `jump_velocity` stays the
# ceiling. The air step is guaranteed at least 40% of the apex so it never turns into a no-op near the top of the first jump.
var _floor_y: float = 0.9
var _launcher_t: float = 0.0

# Player gravity (m/s^2): code side, so it ships in a patch (the project setting would need a new APK).
func player_gravity() -> float:
	return data_store.tuning_get("player_gravity", 30.0) if data_store else 30.0

func jump_apex_height() -> float:
	var apex: float = data_store.tuning_get("jump_apex_m", 2.6) if data_store else 2.6
	return apex * char_height

# An uppercut / launcher may carry the fighter higher than a jump (the only thing that may pass 4 m).
func launch_speed(lift: float) -> float:
	if lift <= 4.0 or data_store == null:
		return jump_apex_speed(lift)
	_launcher_t = 1.4
	var apex: float = data_store.tuning_get("jump_launcher_m", 4.6) * char_height
	return minf(lift, sqrt(2.0 * player_gravity() * apex))

func jump_apex_speed(base_speed: float) -> float:
	var apex: float = jump_apex_height()
	if apex <= 0.0:
		return base_speed
	var room: float = maxf(apex * 0.4, _floor_y + apex - global_position.y)
	return minf(base_speed, sqrt(2.0 * player_gravity() * room))

# V9 Wave 1: one jump entry point for every button. A ground jump always resets
# the air budget, so a landing can never bank a free second hop. The A/B switch
# decides whether an AIR step exists at all.
func request_jump() -> bool:
	if is_defeated or state == MoveState.HITSTUN:
		return false
	if is_wall_running:
		_trigger_jump()
		return true
	if is_on_floor():
		air_jumps_used = 0
		jump_count = 0
		_trigger_jump()
		return true
	var air_step: bool = data_store != null and data_store.tuning_bool("ab_jump_air_step", false)
	if air_step and air_jumps_used < 1 and jump_count < max_jumps:
		air_jumps_used += 1
		jump_count = maxi(jump_count, 1)
		_trigger_jump()
		return true
	return false

func trigger_dash(dir: Vector3) -> void:
	if combat != null and combat.close.busy(): # held he gets out with it, holding he opens his hands
		if not combat.close.dash_asked(combat):
			return
	if state == MoveState.HITSTUN:
		if combat: combat.queue_buffered_action("DASH", Vector2(dir.x, dir.z))
		return
	if dash_cd_timer > 0.0:
		if state != MoveState.DASH or dash.braking():
			_dash_wait = dir
			_dash_wait_s = 0.24
		return
	if combat: combat.cancel_aura_flex()
	if combat and combat.try_vanish_counter_on_dash():
		return
	# V8 Task 3: dash-cancel mid-combo windup or swing recovery so cancelling
	# feels instant without bypassing HITSTUN or defeat locks.
	if state == MoveState.WINDUP or swing_anim_timer > 0.0:
		swing_anim_timer = 0.0
	# V8 Task 4: a dash onto a LAUNCHED rival is a Z-Chase vanish pursuit. HITSTUN
	# already returned above and a defeated player is refused, so this never
	# bypasses either lock; it only claims the dash when the pursuit really fires.
	if combat and not is_defeated and combat.try_vanish_pursuit():
		return
	if not air_dash_left():
		return
	if not is_on_floor():
		_air_dashes += 1
	_reset_dash_visuals()
	var to: Vector3 = dir.normalized() if dir.length_squared() > 0.01 else -global_transform.basis.z
	if is_locked_on and is_instance_valid(lock_target):
		# Towards the rival is AT the rival (and up to him in the air); the way ends in front of him (dash_rules.gd).
		var line: Vector3 = lock_target.global_position - global_position
		var flat := Vector3(line.x, 0.0, line.z).normalized()
		if to.dot(flat) > 0.45:
			to = flat if absf(line.y) < 1.2 else line.normalized()
	_start_dash(to)
	if step_next: # a step leaves no streak
		if dash_vfx:
			dash_vfx.play_sfx(DashVFX.SFX_SWING)
			dash_vfx.spawn_cel_smoke(global_position - Vector3.UP * 0.75, 2, -to, 0.5)
		return

	if dash_vfx:
		dash_vfx.dash_accent = own_accent()
		dash_vfx.trigger_style_fx(dash_style, dash_start_pos, global_position + dash_dir * 6.0, visual_root, afterimage_enabled)
		dash_vfx.check_destruction(global_position, 3.2, dash_dir, false)

const SwipeSteps := preload("res://swipe_steps.gd")
var steps := SwipeSteps.new()   # flicks back, running on, turning round
var step_next: bool = false     # the dash that begins now is only a step back

func _start_dash(to: Vector3, big: bool = false) -> void:
	state = MoveState.DASH
	dash_start_pos = global_position
	dash_dir = to.normalized()
	dash.begin(self, dash_dir, big, step_next)
	dash_timer = dash.time
	dash_cd_timer = dash.time + DashRules.value(self, "dash_cd_s")
	velocity = dash_dir * dash.length / maxf(dash.time, 0.05)
	whip_lag_timer = camera_whip_lag
	_dash_wait_s = 0.0

# Only the first part of a dash slips a blow, however long the dash is.
func dash_evades() -> bool:
	return (state == MoveState.DASH and dash.t <= DashRules.value(self, "dash_evade_s")) or steps.slips(self)

func end_dash() -> void:
	_reset_dash_visuals()
	superdash_pierce_timer = 0.0
	dash_timer = 0.0
	velocity = dash_dir * minf(velocity.length(), 3.0) if not wants_to_move() else dash_dir * minf(velocity.length(), run_speed * DashRules.run_share(self))
	state = MoveState.AIR if not is_on_floor() else MoveState.GROUND

# V9 Wave 1: B-variant superdash. 20 mana buys a 1.25x piercing 0.28 s lunge that
# shatters pillars on the way out. Every optional VFX hook is has_method()-guarded
# so an older dash_vfx still plays the dash without erroring.
func trigger_superdash_pierce() -> bool:
	if is_defeated or state == MoveState.HITSTUN:
		return false
	if data_store == null:
		return false
	var paid: bool = false
	if combat != null and combat.has_method("spend_mana"):
		paid = bool(combat.call("spend_mana", SUPERDASH_MANA_COST))
	elif combat != null and combat.get("mana") != null:
		if float(combat.get("mana")) < SUPERDASH_MANA_COST:
			return false
		combat.set("mana", float(combat.get("mana")) - SUPERDASH_MANA_COST)
		paid = true
	else:
		if mana < SUPERDASH_MANA_COST:
			return false
		mana = maxf(0.0, mana - SUPERDASH_MANA_COST)
		paid = true
	if not paid:
		return false
	_reset_dash_visuals()
	var fwd: Vector3 = -visual_root.global_transform.basis.z if visual_root else -global_transform.basis.z
	fwd.y = 0.0
	dash_dir = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	_start_dash(dash_dir, true)
	superdash_pierce_timer = maxf(dash.time, 0.05)
	moment("dash")
	play_locomotion_clip("dash_lunge", 0.04)
	if dash_vfx:
		if dash_vfx.has_method("spawn_superdash_ring"):
			dash_vfx.call("spawn_superdash_ring", global_position, dash_dir)
		if has_method("shatter_pillars_in_radius"):
			call("shatter_pillars_in_radius", global_position, 4.2)
		elif dash_vfx.has_method("shatter_pillars_in_radius"):
			dash_vfx.call("shatter_pillars_in_radius", global_position, 4.2)
		if dash_vfx.has_method("spawn_water_skim_splash"):
			dash_vfx.call("spawn_water_skim_splash", global_position + Vector3(0.0, 0.08, 0.0), dash_dir)
		dash_vfx.play_sfx(DashVFX.SFX_WALL_KICK)
	return true


# --- V6 Task 2B: shortcut gate API -------------------------------------------
func story_manager() -> Node:
	var studio: Node = get_node_or_null("../DevStudio")
	if studio == null:
		return null
	var mgr = studio.get("story_mgr")
	return mgr as Node

func current_region_index() -> int:
	var studio: Node = get_node_or_null("../DevStudio")
	if studio == null:
		return 0
	return int(studio.get("region_idx"))

# Read-only probe for the gauntlet flag owned by DevStudio. A scene with no
# studio (or an older studio) simply reads false, so nothing else changes.
func boss_rush_live() -> bool:
	var studio: Node = get_node_or_null("../DevStudio")
	if studio == null:
		return false
	var raw = studio.get("boss_rush_active")
	return typeof(raw) == TYPE_BOOL and bool(raw)

func shortcut_flag_unlocked(flag: String) -> bool:
	if flag.is_empty():
		return true
	if data_store and data_store.tuning_bool("unlock_all_shortcuts", false):
		return true
	var mgr := story_manager()
	return mgr != null and mgr.has_method("has_flag") and bool(mgr.call("has_flag", flag))

# Persists the region's progression flag (Region 0 -> blame, Region 1 -> eclipse)
# through the merged "story_state" writer. Returns the flag it tried to open.
func unlock_shortcut_for_region(region_idx: int) -> String:
	var mgr := story_manager()
	if mgr == null or not mgr.has_method("shortcut_flag_for_region"):
		return ""
	var flag: String = str(mgr.call("shortcut_flag_for_region", region_idx))
	if not flag.is_empty():
		mgr.call("unlock_shortcut", flag)
	_refresh_shortcut_visuals()
	return flag

func _refresh_shortcut_visuals() -> void:
	if not dash_vfx:
		return
	var flags: Dictionary = {}
	var mgr := story_manager()
	if mgr != null:
		var raw = mgr.get("story_flags")
		if typeof(raw) == TYPE_DICTIONARY:
			flags = raw
	var unlock_all: bool = data_store != null and data_store.tuning_bool("unlock_all_shortcuts", false)
	dash_vfx.refresh_shortcut_gate_visuals(unlock_all, flags)

# --- V6 Task 4: read-only HUD hooks -----------------------------------------
# 0.0..1.0 fill for the gate dwell bar, and a guard/poise read for the player.
func shortcut_dwell_ratio() -> float:
	return clampf(shortcut_dwell / SHORTCUT_GATE_HOLD, 0.0, 1.0)

# The player has no separate posture meter, so poise is read from the recovery
# window: 1.0 while steady, falling toward 0.0 for the length of a hitstun.
func guard_ratio() -> float:
	if hitstun_timer <= 0.0:
		return 1.0
	return clampf(1.0 - hitstun_timer / 0.36, 0.0, 1.0)

# Attacking, dashing, hitstun, guarding or being dead all cancel a dwell attempt.
func _shortcut_busy() -> bool:
	return is_defeated or state == MoveState.WINDUP or state == MoveState.DASH \
		or state == MoveState.HITSTUN or state == MoveState.GUARD or state == MoveState.STEP

func _tick_shortcut_gates(delta: float) -> void:
	if shortcut_banner_timer > 0.0:
		shortcut_banner_timer = maxf(0.0, shortcut_banner_timer - delta)
	if shortcut_arrival_cd > 0.0:
		shortcut_arrival_cd = maxf(0.0, shortcut_arrival_cd - delta)
	if shortcut_sealed_sfx_cd > 0.0:
		shortcut_sealed_sfx_cd = maxf(0.0, shortcut_sealed_sfx_cd - delta)
	_refresh_shortcut_visuals()
	# V8 Task 2: a gauntlet owns the arena. Dwelling inside an edge gate would yank
	# the player into another region mid-run, so the dwell AND the travel are both
	# suspended until the rush ends.
	if boss_rush_live():
		shortcut_dwell = 0.0
		shortcut_status = ""
		shortcut_near_gate = {}
		return
	if not dash_vfx:
		return
	if _shortcut_busy() or shortcut_arrival_cd > 0.0:
		shortcut_dwell = 0.0
		shortcut_status = ""
		shortcut_near_gate = {}
		return
	var best := -1
	var best_d: float = SHORTCUT_GATE_RADIUS
	for i in range(dash_vfx.shortcut_gates.size()):
		var g: Dictionary = dash_vfx.shortcut_gates[i]
		var gp: Vector3 = g["position"]
		if absf(gp.y - global_position.y) > 4.0:
			continue
		var d: float = Vector2(gp.x - global_position.x, gp.z - global_position.z).length()
		if d <= best_d:
			best_d = d
			best = i
	if best == -1:
		shortcut_dwell = 0.0
		shortcut_status = ""
		shortcut_near_gate = {}
		return
	var gate: Dictionary = dash_vfx.shortcut_gates[best]
	if bool(gate.get("locked", true)):
		# Locked gates refuse travel but never block input or movement.
		shortcut_dwell = 0.0
		shortcut_status = "SEALED GATE — Defeat rival to unlock"
		# One muted thud per bump, then 1.2 s of silence, so standing on a sealed
		# gate can never machine-gun the speaker on the physics tick.
		if shortcut_sealed_sfx_cd <= 0.0:
			if dash_vfx:
				dash_vfx.play_sfx(DashVFX.SFX_GATE_SEALED)
			shortcut_sealed_sfx_cd = SHORTCUT_SEALED_SFX_CD
		return
	shortcut_dwell = minf(SHORTCUT_GATE_HOLD, shortcut_dwell + delta)
	shortcut_status = "SHORTCUT OPEN — confirm to travel"
	# Proximity only arms the prompt. Travel is an explicit confirm (P5 row /
	# interact button), so a duel can never be yanked into another region by
	# standing still on a gate.
	shortcut_near_gate = is_near_shortcut_gate()

# Nearest OPEN gate inside the gate radius, or {} when none is in reach. A pure
# scan, so the HUD, the P5 row and the tests all read the same answer without
# depending on tick order.
func _nearest_shortcut_gate() -> Dictionary:
	if dash_vfx == null:
		return {}
	var best: Dictionary = {}
	var best_d: float = SHORTCUT_GATE_RADIUS
	for g in dash_vfx.shortcut_gates:
		if typeof(g) != TYPE_DICTIONARY:
			continue
		if bool((g as Dictionary).get("locked", true)):
			continue
		var gp: Vector3 = (g as Dictionary).get("position", Vector3.ZERO)
		if absf(gp.y - global_position.y) > 4.0:
			continue
		var d: float = Vector2(gp.x - global_position.x, gp.z - global_position.z).length()
		if d <= best_d:
			best_d = d
			best = g
	return best

# Read-only probe for the HUD prompt. near/target_region/label only.
func is_near_shortcut_gate() -> Dictionary:
	var miss: Dictionary = {"near": false, "target_region": -1, "label": ""}
	if dash_vfx == null or _shortcut_busy() or shortcut_arrival_cd > 0.0 or boss_rush_live():
		return miss
	var gate := _nearest_shortcut_gate()
	if gate.is_empty():
		return miss
	var target: int = int(gate.get("target_region", -1))
	var gate_label: String = ""
	if target >= 0 and target < SHORTCUT_REGION_BANNERS.size():
		gate_label = SHORTCUT_REGION_BANNERS[target]
	return {"near": true, "target_region": target, "label": gate_label}

# The only travel entry point a button may call. Returns true when the tram fired.
func confirm_shortcut_gate_travel() -> bool:
	if not bool(is_near_shortcut_gate().get("near", false)):
		return false
	var gate := _nearest_shortcut_gate()
	if gate.is_empty():
		return false
	_travel_through_shortcut(gate)
	return true

# Just inside the gate that leads back where we came from (or the first gate).
func shortcut_arrival_point(source_region: int) -> Vector3:
	var at := Vector3.ZERO
	for g in dash_vfx.shortcut_gates:
		if at == Vector3.ZERO or int(g.get("target_region", -1)) == source_region:
			at = g.get("position", Vector3.ZERO)
	at = keep_inside_arena(at, SHORTCUT_ARRIVAL_INSET + 3.0)
	return Vector3(at.x, ARENA_FALL_RESCUE_Y, at.z)

func _travel_through_shortcut(gate: Dictionary) -> void:
	var target: int = int(gate.get("target_region", 0))
	var source: int = dash_vfx.curated_region_idx
	var studio: Node = get_node_or_null("../DevStudio")
	if studio != null and studio.has_method("travel_to_region"):
		studio.call("travel_to_region", target)
	var arrival: Vector3 = shortcut_arrival_point(source)
	global_position = arrival
	velocity = Vector3.ZERO
	var inward: Vector3 = Vector3(-arrival.x, 0.0, -arrival.z).normalized()
	var combat_node: Node = get_node_or_null("../CombatManager")
	if combat_node != null:
		var rivals = combat_node.get("target_stats")
		if typeof(rivals) == TYPE_DICTIONARY:
			for t in (rivals as Dictionary).keys():
				if is_instance_valid(t) and t is Node3D:
					(t as Node3D).global_position = arrival + inward * SHORTCUT_RIVAL_SEPARATION
	if dash_vfx:
		dash_vfx.play_sfx(DashVFX.SFX_GATE_TRAVEL)
	var banner_idx: int = clampi(target, 0, SHORTCUT_REGION_BANNERS.size() - 1)
	shortcut_banner = SHORTCUT_REGION_BANNERS[banner_idx]
	shortcut_banner_timer = 1.8
	shortcut_status = "SHORTCUT TAKEN"
	shortcut_dwell = 0.0
	shortcut_arrival_cd = SHORTCUT_ARRIVAL_CD

# Tab 8 tunable lookup owned by this class (gesture_combat.gd keeps its own
# copy for its module; flame_p5_pvp.gd must never name PlayerController).
func tune_bool(key: String, fallback: bool = false) -> bool:
	if data_store == null:
		return fallback
	return data_store.tuning_bool(key, fallback)

# Stepped anime pose quantization: poses land anime_step_fps times a second while
# camera, locomotion and physics stay at full rate. 0 = smooth playback. The
# accumulator lives on the mixer, so the hero and the rival step independently.
func anime_step_rate() -> float:
	if not tune_bool("anim_stepped_12fps", true):
		return 0.0
	return maxf(0.0, data_store.tuning_get("anime_step_fps", 12.0)) if data_store else 12.0

# A3: impacts hold their key poses less long (anime_hit_fps, "2s") than ordinary motion (anime_step_fps, "3s"
# at the default). The pose is still sampled-and-held: time is quantised, never interpolated.
func anime_impact_rate() -> float:
	var base: float = anime_step_rate()
	if base <= 0.0:
		return 0.0
	return maxf(base, data_store.tuning_get("anime_hit_fps", 20.0)) if data_store else base

# A4: while a key attack clip holds one drawing, the key-light shadow and head basis keep that drawing's values.
func a4_pose_locked() -> bool:
	return active_anim_player != null and bool(active_anim_player.get_meta("a4_held", false)) and tune_bool("a4_lock_shadow", true)

# A4 impact frame: 1-2 frames (at 24 per second) of frozen poses and hitstop on a heavy hit.
func a4_impact_frame() -> void:
	if data_store == null:
		return
	var frames: float = data_store.tuning_get("a4_impact_frames", 2.0)
	if frames <= 0.0:
		return
	A4Anim.freeze(frames)
	trigger_hitstop(frames / A4Anim.BASE_FPS, 0.0)

func player_in_impact() -> bool:
	return state == MoveState.HITSTUN or swing_anim_timer > 0.0

# --- Own numbers (fighter_stats.gd). {} = the shared numbers of old.
const FighterStats := preload("res://fighter_stats.gd")
var stats: Dictionary = {}
var pvp_rules: bool = false # linked: only the stats file counts, no Tab 8 damage, health, speed or immortal
var _air_dashes: int = 0

func stat_slot() -> int:
	if pvp_rules and data_store != null:
		return int(round(data_store.tuning_get("vrm_model", 0.0)))
	if data_store == null or not tune_bool("fighter_stats", true) or data_store.tuning_get("fighter_model", 0.0) < 0.5:
		return 0
	return int(round(data_store.tuning_get("vrm_model", 0.0)))

# --- Weapon mode (weapon_mode.gd): one tap draws, one tap puts back.
const WeaponMode := preload("res://weapon_mode.gd")
var weapon: Node = null # of the model he wears now; null = that one has none

func weapon_armed() -> bool:
	return weapon != null and is_instance_valid(weapon) and bool(weapon.armed)

func toggle_weapon() -> bool:
	if not WeaponMode.offered(self):
		return false
	_wear_weapon()
	return weapon != null and weapon.toggle(self)

func put_weapon_away() -> void:
	if weapon != null and is_instance_valid(weapon):
		weapon.put_away(self)

func _wear_weapon() -> void:
	if weapon == null or not is_instance_valid(weapon):
		weapon = WeaponMode.of(custom_model_root, true)

# The five-fight run (five_run.gd): health does not come back by itself, and a bonus raises the whole bar.
var run_rules: bool = false
var run_hp_mult: float = 1.0

func refresh_stats() -> void:
	var had: bool = not stats.is_empty()
	stats = FighterStats.of(stat_slot())
	if weapon_armed():
		stats = FighterStats.armed(stats)
	if stats.is_empty() and not had and not pvp_rules:
		return
	var share: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	var profile: Dictionary = data_store.profiles.get(active_race_name, {}) if data_store.profiles.get(active_race_name, {}) is Dictionary else {}
	var base: float = float(profile.get("max_hp", 1000.0)) if not pvp_rules else 1000.0
	max_hp = base * (float(stats["health"]) / 1000.0 if not stats.is_empty() else 1.0) * run_hp_mult
	hp = max_hp * share

const FighterTraits := preload("res://fighter_traits.gd")
var trait_state: Dictionary = FighterTraits.fresh()

func has_trait(id: String) -> bool:
	return str(stats.get("trait", "")) == id

# Fighters with own numbers dash once in the air, Zevrik twice. The floor, a wall or a landed blow gives the dash back.
func air_dash_left() -> bool:
	return stats.is_empty() or is_on_floor() or is_wall_running or _air_dashes < (2 if has_trait("second_wind") else 1)

# The contact drawing just went up: the held-drawing effects (smear ribbon) see it like any other new drawing.
# His fist finds the body it is meant for (target_body.gd); without a body of drawings of his own the step alone has to do.
func aim_fist(at: Node3D, clip: String, spot: Callable = Callable()) -> void:
	var body: Node = active_skeleton.get_node_or_null("TargetBody") if active_skeleton != null else null
	if body != null:
		body.aim_fist(at, clip, spot)

func contact_drawn(ap: AnimationPlayer) -> void:
	var own_body: Node = active_skeleton.get_node_or_null("TargetBody") if active_skeleton != null else null
	if own_body != null:
		own_body.fist_landed()
	var key: String = A4Anim.key_of(ap.current_animation)
	if key != "" and tune_bool("anim_stepped_12fps", true):
		A4Anim.on_step(ap, self, key)

const Motion := preload("res://motion.gd")

func _step_anime_pose(ap: AnimationPlayer, dt: float, impact: bool = false) -> void:
	if ap == null:
		return
	var rate: float = anime_impact_rate() if impact else anime_step_rate()
	if rate <= 0.0:
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		ap.set_meta("step_accum", 0.0)
		ap.set_meta("a4_held", false)
		return
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	# A4: key attack clips are drawn on twos or threes, and an impact frame freezes every pose.
	A4Anim.ensure(ap, self)
	if str(ap.current_animation) == "" and ap.has_meta("swing"):
		ap.remove_meta("swing")
	if ap.has_meta("swing"): # a wind-up is on: the combat tick shows its drawings and the contact (contact_sync.gd)
		ap.set_meta("a4_held", true)
		return
	var a4_key: String = A4Anim.key_of(ap.current_animation)
	# Block M2: a roster fighter's own clip brings its own hold and striking limb.
	var own: Dictionary = VrmFighter.move_of(ap.get_parent(), ap.current_animation)
	ap.set_meta("a4_overlay", float(own.get("overlay", 0.0)) if not own.is_empty() and not own.has("shared") else 1.0)
	ap.set_meta("a4_limb", str(own.get("limb", "")))
	if own.has("hold"):
		rate = maxf(1.0, A4Anim.hold_rate(float(own["hold"])))
		if own.has("limb"):
			a4_key = ap.current_animation
	elif a4_key != "" and data_store != null:
		var hold: float = A4Anim.hold_rate(data_store.tuning_get("a4_hold_" + a4_key, 0.0))
		if hold > 0.0:
			rate = hold
	if own.has("authored") and Motion.smooth():
		rate = Motion.per_s
	if A4Anim.frozen():
		ap.set_meta("a4_held", true)
		return
	# A new clip shows its first pose now instead of waiting for the next step.
	var clip: String = ap.current_animation
	if str(ap.get_meta("step_clip", "")) != clip:
		ap.set_meta("step_clip", clip)
		ap.set_meta("step_accum", 0.0)
		ap.advance(0.0)
		return
	var step: float = 1.0 / rate
	var accum: float = float(ap.get_meta("step_accum", 0.0)) + dt
	if own.has("authored") and Motion.per_s == Motion.HELD and hitstop_timer <= 0.0 and int(ap.get_meta("hit_id", 0)) != Motion.hit_id:
		ap.set_meta("hit_id", Motion.hit_id)
		accum = step
	var stepped_now: bool = false
	var pend: bool = data_store != null and data_store.tuning_bool("pendulum_enabled", true) and PendulumTiming.is_attack_clip(clip) and not own.has("authored") and ap.current_animation_length > 0.05
	while accum >= step - 1e-5:
		accum -= step
		var speed: float = 1.0
		if pend:
			# Pendulum timing (A3 part 2): the clip plays slow, bursts through the strike, then settles; its length is unchanged.
			speed = PendulumTiming.speed_at(ap.current_animation_position / ap.current_animation_length, ap.current_animation_length, data_store.tuning_get("pendulum_hold", 0.42), data_store.tuning_get("pendulum_burst_s", 0.12), data_store.tuning_get("pendulum_strength", 0.8))
		ap.advance(step * speed)
		stepped_now = true
	ap.set_meta("step_accum", accum)
	ap.set_meta("a4_held", a4_key != "" and not stepped_now)
	if stepped_now and a4_key != "" and not own.has("authored"):
		A4Anim.on_step(ap, self, a4_key)

# Tab 8 / live tuner cel + ink knobs. Applied only when the number changes, so
# the Tab 5 shader sliders are not overwritten every tick.
var _look_applied: Vector4 = Vector4(-1.0, -1.0, -1.0, -1.0)

func _sync_live_look() -> void:
	if data_store == null:
		return
	var look := Vector4(data_store.tuning_get("cel_shadow_cut", 0.42), data_store.tuning_get("ink_outline_width", 0.018), data_store.tuning_get("ink_push_m", 0.04), data_store.tuning_get("matcap_strength", 0.6))
	if look.is_equal_approx(_look_applied):
		return
	_look_applied = look
	update_cel_shader(look.x, look.y, rim_strength, _rim_col_base)

# --- Aura Flex pose: "The Executioner's Invitation" --------------------------
# Cosmetic only: it never changes MoveState, so parry and dodge stay instant.
const AURA_HALO_TILT_DEG: float = 35.0
const AURA_RIM_GOLD: Color = Color(1.0, 0.8, 0.25)
var aura_pose_active: bool = false
var _aura_blend: float = 0.0
var _aura_clock: float = 0.0
var _aura_point: Vector3 = Vector3.ZERO
var _rim_col_base: Color = Color(0.95, 0.12, 0.18)
var aura_ik: TwoBoneIK3D = null
var _aura_target: Node3D = null
var _aura_pole: Node3D = null
var halo_tilt: HaloTiltModifier = null

# Runs after the AnimationMixer, so a stepped or smooth clip cannot stomp it.
class HaloTiltModifier extends SkeletonModifier3D:
	var bone: int = -1
	var roll: float = 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		var skel: Skeleton3D = get_skeleton()
		if skel == null or bone < 0 or roll == 0.0:
			return
		skel.set_bone_pose_rotation(bone, Quaternion(Vector3.BACK, roll) * skel.get_bone_rest(bone).basis.get_rotation_quaternion())

func _setup_aura_rig(skel: Skeleton3D) -> void:
	aura_ik = null
	halo_tilt = null
	aura_pose_active = false
	_aura_blend = 0.0
	if skel == null:
		return
	if skel.find_bone("Halo") >= 0:
		halo_tilt = HaloTiltModifier.new()
		halo_tilt.name = "AuraHaloTilt"
		halo_tilt.bone = skel.find_bone("Halo")
		skel.add_child(halo_tilt)
	for bone_name in ["Chest", "Arm_R", "Elbow_R", "Hand_R"]:
		if skel.find_bone(bone_name) < 0:
			return
	var ik := TwoBoneIK3D.new()
	ik.name = "AuraHandIK"
	ik.active = false
	ik.influence = 0.0
	skel.add_child(ik)
	ik.set_setting_count(1)
	_aura_target = Node3D.new()
	_aura_target.name = "AuraHandTarget"
	skel.add_child(_aura_target)
	_aura_pole = Node3D.new()
	_aura_pole.name = "AuraElbowPole"
	skel.add_child(_aura_pole)
	ik.set_root_bone_name(0, "Arm_R")
	ik.set_middle_bone_name(0, "Elbow_R")
	ik.set_end_bone_name(0, "Hand_R")
	ik.set_target_node(0, ik.get_path_to(_aura_target))
	ik.set_pole_node(0, ik.get_path_to(_aura_pole))
	aura_ik = ik

func set_aura_flex_pose(active: bool, rival_point: Vector3 = Vector3.ZERO) -> void:
	if active:
		_aura_point = rival_point
		_aura_clock = 0.0
		if visual_root:
			visual_root.rotation.y = facing_yaw(rival_point - global_position, visual_root.rotation.y)
		play_character_anim("idle")
	aura_pose_active = active
	if not active:
		# A cancel must free the arm at once, so the parry or dodge reads clean.
		_aura_blend = 0.0
		_apply_aura_blend()
		update_cel_shader(cel_cut_threshold, outline_width, rim_strength, _rim_col_base)

func _tick_aura_pose(delta: float) -> void:
	if not aura_pose_active:
		return
	_aura_clock += delta
	_aura_blend = move_toward(_aura_blend, 1.0, delta * 8.0)
	_apply_aura_blend()
	var pulse: float = 0.5 + 0.5 * sin(_aura_clock * 14.0)
	var rim: Color = _rim_col_base.lerp(AURA_RIM_GOLD, 0.6 + 0.4 * pulse)
	if anime_mat:
		anime_mat.set_shader_parameter("rim_color", rim)
		_sync_cel_materials()

func _apply_aura_blend() -> void:
	var tilt: float = deg_to_rad(AURA_HALO_TILT_DEG) * _aura_blend
	if halo_tilt and is_instance_valid(halo_tilt):
		halo_tilt.roll = tilt
	if offhand_halo:
		offhand_halo.rotation.x = deg_to_rad(75.0) + tilt
	if aura_ik == null or not is_instance_valid(aura_ik) or active_skeleton == null:
		return
	aura_ik.influence = _aura_blend
	aura_ik.active = _aura_blend > 0.0
	if _aura_blend <= 0.0:
		return
	var shoulder: Vector3 = active_skeleton.get_bone_global_pose(active_skeleton.find_bone("Arm_R")).origin
	var toward: Vector3 = active_skeleton.to_local(_aura_point + Vector3(0.0, 1.0, 0.0)) - shoulder
	if toward.length_squared() < 1e-4:
		return
	_aura_target.position = shoulder + toward.normalized() * 0.55
	_aura_pole.position = shoulder + Vector3(signf(shoulder.x) * 0.4, -0.6, 0.1)

func get_anim_step_mode_active() -> bool:
	return active_anim_player != null and active_anim_player.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

# Pixel drag -> analog stick: dead centre, then a walk that ramps up to a run.
func stick_vector(drag: Vector2) -> Vector2:
	var dist: float = drag.length()
	if dist <= STICK_DEAD_PX:
		return Vector2.ZERO
	return drag / dist * clampf(dist / STICK_FULL_PX, 0.35, 1.0)

func _physics_process(delta: float) -> void:
	if not StallLog.on:
		_do_physics(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_physics(delta)
	StallLog.add("player physics", t0)

func _do_physics(delta: float) -> void:
	# Block 2A: loadout toggles are live, and dent rebound / cast IK keep ticking
	# through hitstop so an impact never freezes half-dented.
	_sync_demo_fighter()
	_tick_dents(delta)
	_tick_cast_ik(delta)
	if custom_model_root != null and VrmFighter.is_fighter(custom_model_root):
		VrmFighter.tick_hands(self, custom_model_root, delta)
		var look_at_pos: Variant = null
		if combat != null and combat.primary_rival() != null:
			look_at_pos = combat.primary_rival().global_position + Vector3(0.0, 1.4, 0.0)
		VrmFighter.tick_expression(self, custom_model_root, delta, -1, look_at_pos)
	# Live tier switching: the Tab 8 slider re-applies on the next physics tick.
	if data_store and int(round(data_store.tuning_get("quality_tier", 2.0))) != _applied_tier:
		apply_quality_tier()
	# The water checkbox + wave height in Tab 8 are live, no tier change needed.
	if data_store and dash_vfx:
		_push_water()
		_push_fx_budget()
	if face_sdf_active or custom_model_root != null and VrmFighter.is_fighter(custom_model_root):
		_push_head_basis()
	# V8 Task 2: sustained low FPS steps one tier down (never up) on a live tick.
	if not p5_camera_override and scale_override <= 0.0:
		tick_thermal_guard(delta, Engine.get_frames_per_second())
	if p5_camera_override: return
	clamp_arena_bounds()
	_tick_shortcut_gates(delta)
	if not is_defeated:
		hp = minf(max_hp, hp + (hp_regen if not pvp_rules and not run_rules else 0.0) * delta)
		hp = minf(max_hp, FighterTraits.tick(stats, trait_state, hp, max_hp, delta))
	mana = minf(max_mana, mana + mana_regen * delta)
	if dash_cd_timer > 0.0: dash_cd_timer -= delta
	if _dash_wait_s > 0.0:
		_dash_wait_s -= delta
		if dash_cd_timer <= 0.0 and state != MoveState.HITSTUN:
			_dash_wait_s = 0.0
			trigger_dash(_dash_wait)
	if whip_lag_timer > 0.0: whip_lag_timer -= delta
	if air_hang_timer > 0.0: air_hang_timer -= delta
	if superdash_pierce_timer > 0.0: superdash_pierce_timer = maxf(0.0, superdash_pierce_timer - delta)
	if slash_anim_lock > 0.0: slash_anim_lock = maxf(0.0, slash_anim_lock - delta)
	_update_locomotion_clips()
	if sway_timer > 0.0: sway_timer -= delta
	if swing_anim_timer > 0.0: swing_anim_timer -= delta

	# Freeze physics & pose advance during Hitstop frames for anime impact weight!
	if hitstop_timer > 0.0:
		hitstop_timer -= delta
		return

	var mv_vec := Vector2.ZERO
	var is_sprint_drag := false
	_move_wish = false
	# One analog source per tick: free left-half drag, then the WEAVE pad, then keys.
	var drag := Vector2.ZERO
	if left_touch_id != -1 and is_left_dragging:
		drag = left_touch_current - left_touch_start
	elif combat:
		drag = combat.get_move_drag()
	if drag != Vector2.ZERO:
		mv_vec = stick_vector(drag)
		is_sprint_drag = drag.length() > STICK_SPRINT_PX
	else:
		mv_vec = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		is_sprint_drag = Input.is_action_pressed("dash")
	steps.tick(self, delta)
	if mv_vec != Vector2.ZERO:
		steps.running = false
	elif steps.runs(self): # straight ahead, wherever the view turns
		mv_vec = Vector2(0.0, -1.0)
		is_sprint_drag = true

	if combat != null and combat.signs.holds_still(): # the price of a sign
		mv_vec = Vector2.ZERO
		is_sprint_drag = false
		steps.running = false # and he does not run on when it is over
		left_flick_times.clear()
	_move_wish = mv_vec.length() > 0.05
	_tick_wall_run(delta, mv_vec, is_sprint_drag)

	match state:
		MoveState.HITSTUN:
			hitstun_timer -= delta
			if ragdoll_timer > 0.0:
				ragdoll_timer -= delta
				velocity.x = lerpf(velocity.x, 0.0, 2.5 * delta)
				velocity.z = lerpf(velocity.z, 0.0, 2.5 * delta)
				velocity.y -= player_gravity() * delta
				if is_on_floor() and velocity.y < -2.0:
					velocity.y = absf(velocity.y) * ragdoll_bouncy
					if dash_vfx: dash_vfx.check_destruction(global_position, 3.2, Vector3.DOWN, true)
				if tilt_pivot and not has_own_library():
					# Tumble pitches and rolls only; yaw is never accumulated.
					tilt_pivot.rotation.x += ragdoll_ang_vel.x * delta
					tilt_pivot.rotation.z += ragdoll_ang_vel.z * delta
					ragdoll_ang_vel = ragdoll_ang_vel.lerp(Vector3.ZERO, 3.0 * delta)
				if not has_own_library():
					_update_ragdoll_bones(delta)
					if ragdoll_timer <= 0.0:
						play_character_anim("idle")
			else:
				velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
				velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
				if not is_on_floor():
					velocity.y -= player_gravity() * delta
			if hitstun_timer <= 0.0:
				ragdoll_timer = 0.0
				_reset_dash_visuals()
				if not has_own_library():
					play_character_anim("idle")
				state = MoveState.AIR if not is_on_floor() else MoveState.GROUND
		MoveState.DASH:
			velocity = dash.tick(self, delta)
			dash_timer = dash.time - dash.t
			if dash_vfx:
				dash_vfx.check_destruction(global_position, 3.0, dash_dir, false)
			if dash_style == DashStyle.MACH_CONE_BURST and visual_root and not has_own_library():
				visual_root.rotation.x = deg_to_rad(-42.0)
				visual_root.scale = Vector3(0.8, 0.8, 1.45)
			if is_locked_on and is_instance_valid(lock_target) and fpp_blend <= 0.0:
				var to_him: Vector3 = lock_target.global_position - global_position
				visual_root.rotation.y = lerp_angle(visual_root.rotation.y, facing_yaw(to_him, visual_root.rotation.y), minf(1.0, 18.0 * delta))
		_:
			var cf: Vector3 = stick_ahead()
			var cr: Vector3 = cf.cross(Vector3.UP)
			var t_dir := (cr * mv_vec.x + cf * -mv_vec.y).normalized()
			var spd := (sprint_speed if is_sprint_drag else run_speed) * minf(1.0, mv_vec.length())
			if combat != null and combat.magic != null and combat.magic.charging():
				spd *= 0.22 # rooted by what he holds
			if data_store and not pvp_rules:
				spd *= data_store.tuning_get("move_run_speed", 16.0) / 16.0
			if not stats.is_empty():
				spd *= float(stats["run"]) / 16.0
			spd *= FighterTraits.speed(trait_state) * DashRules.run_share(self)
			if is_on_floor():
				_air_dashes = 0
			if state == MoveState.GUARD:
				spd *= 0.35
			var hold: float = 14.0 * delta * wall.grip() * steps.grip() * (combat.air.grip() if combat != null else 1.0) # thrown off a wall he flies on, leaping back too
			if slide_s > 0.0: # driven back behind his guard: the feet do not grip at once
				slide_s -= delta
				hold *= 0.45
			velocity.x = lerpf(velocity.x, t_dir.x * spd, hold)
			velocity.z = lerpf(velocity.z, t_dir.z * spd, hold)

			if not is_on_floor():
				var g_scale := air_combo_gravity_scale if air_hang_timer > 0.0 else 1.0
				if velocity.y < 0.0 and air_hang_timer <= 0.0 and data_store != null:
					g_scale *= data_store.tuning_get("fast_fall_mult", 1.35) # fast fall
				velocity.y -= player_gravity() * g_scale * delta
				# C1: nothing in the air (jump, air step, attack spam on the air hang) climbs past 1.4 apex heights; a launcher gets its own ceiling.
				var ceiling_rise: float = jump_apex_height() * 1.4
				if _launcher_t > 0.0 and data_store != null:
					ceiling_rise = data_store.tuning_get("jump_launcher_m", 4.6) * char_height
				if ceiling_rise > 0.0 and not is_wall_running and wall_run_latch <= 0.0 and velocity.y > 0.0 and global_position.y > _floor_y + ceiling_rise:
					velocity.y = 0.0
			elif velocity.y < 0.0:
				velocity.y = 0.0

			# In FPP the body follows the eyes (_process); movement must not fight it.
			if fpp_blend > 0.0 or posing_win() or (is_wall_running and WallRun.mine(self)):
				pass
			elif is_locked_on and is_instance_valid(lock_target):
				var to_t := lock_target.global_position - global_position
				visual_root.rotation.y = lerp_angle(visual_root.rotation.y, facing_yaw(to_t, visual_root.rotation.y), minf(1.0, 18.0 * delta))
			elif t_dir.length_squared() > 0.01:
				visual_root.rotation.y = lerp_angle(visual_root.rotation.y, facing_yaw(t_dir, visual_root.rotation.y), minf(1.0, 15.0 * delta))

	# V9 Wave 3: the Air Meteor Dive Slam owns the vertical velocity for this
	# tick, and its landing resolves on the same 60 Hz step.
	if air_slam_active:
		_tick_air_slam(delta)
	# Wall physics runs last so it owns velocity for this tick (the ground/air
	# branch above would otherwise lerp it back to run_speed).
	if is_wall_running:
		_apply_wall_run_velocity(delta, mv_vec)
	_slide_off_head(delta)
	if combat != null:
		combat.drive_step(delta)
	move_and_slide()
	if state == MoveState.DASH and dash.done(): # after the last step, so the whole way is gone
		end_dash()
	_after_wall_move(delta)
	if air_slam_active and (is_on_floor() or global_position.y <= AIR_SLAM_LAND_HEIGHT):
		_finish_air_slam()
	if is_on_floor():
		jump_count = 0
		air_jumps_used = 0
		if state == MoveState.AIR:
			state = MoveState.GROUND

	if dash_vfx:
		var cam_p := camera.global_position if camera else Vector3.ZERO
		dash_vfx.update_vfx(delta, state == MoveState.DASH, dash_style, visual_root, afterimage_enabled, cam_p, global_position, _water_focus_pos())
	_check_cloak_snap()
	_update_stepped_animation(delta)
	Motion.tick(self)
	_step_anime_pose(active_anim_player, delta, player_in_impact())
	_sync_live_look()
	_tick_aura_pose(delta)

# Landed on somebody's head: off to the side, whatever the stick says (off_head.gd). A dash or a meteor dive carries him on by itself.
const OffHead := preload("res://off_head.gd")
var _off_head := OffHead.new()

func _slide_off_head(delta: float) -> void:
	if state == MoveState.DASH or air_slam_active or is_wall_running:
		_off_head.let_go(self)
		return
	if combat == null or (_off_head.low == null and global_position.y < 0.9 + OffHead.LOW_M):
		return # the usual case: he stands on the floor
	var going := Vector3(velocity.x, 0.0, velocity.z)
	var push: Vector3 = _off_head.push(self, combat.target_stats.keys(), velocity.y, going if going.length() > 1.0 else camera.global_transform.basis.x, keep_inside_arena, tune_f("head_slide_s", 0.2), delta)
	if push != OffHead.NONE:
		velocity = push

func _update_stepped_animation(delta: float) -> void:
	var step_interval: float = 1.0 / maxf(1.0, anim_step_fps)
	anim_step_accum += delta
	if anim_step_accum >= step_interval:
		var passed: int = int(anim_step_accum / step_interval)
		var advance_time: float = float(passed) * step_interval
		anim_step_accum -= advance_time
		stepped_time += advance_time
		if offhand_halo:
			offhand_halo.rotation.z += advance_time * 3.2
		if weapon_pivot and swing_anim_timer <= 0.0 and state != MoveState.WINDUP:
			if state == MoveState.GUARD or sway_timer > 0.0:
				weapon_pivot.rotation_degrees = Vector3(15.0, 45.0, -70.0)
			else:
				weapon_pivot.rotation_degrees = Vector3(38.0 + sin(stepped_time * 3.5) * 4.0, 0.0, -22.0)

		if active_anim_player:
			# _step_anime_pose() is the only owner of the mixer mode and advance().
			_update_spring_bone_jiggle(advance_time)
		elif state != MoveState.DASH and visual_root:
			if sway_timer > 0.0:
				visual_root.position.x = sin(stepped_time * 42.0) * 0.42
				tilt_pivot.rotation.z = sin(stepped_time * 42.0) * deg_to_rad(18.0)
			else:
				visual_root.position.x = 0.0
				tilt_pivot.rotation.z = 0.0
				var h_speed: float = Vector2(velocity.x, velocity.z).length()
				if h_speed > 1.5 and is_on_floor():
					visual_root.position.y = absf(sin(stepped_time * 11.0)) * 0.14
					visual_root.rotation.x = deg_to_rad(-8.0)
				elif state != MoveState.HITSTUN:
					visual_root.position.y = sin(stepped_time * 3.5) * 0.04
					visual_root.rotation.x = 0.0

# The one strong colour of the fighter who is worn (data/roster/*.json); the crimson of the game for anybody else.
func own_accent() -> Color:
	var slot: int = int(round(data_store.tuning_get("vrm_model", 0.0))) if data_store != null else 0
	return RosterInfo.of(slot).get("accent", Color("#E0171F"))

# Where "up" on the stick goes: at the locked rival, else into the picture. The fight camera looks across the two, so its own axis would be off by that angle.
func stick_ahead() -> Vector3:
	if fight_cam_on() and is_locked_on and is_instance_valid(lock_target) and fpp_blend <= 0.0:
		return Vector3(-sin(fight_cam.bearing), 0.0, -cos(fight_cam.bearing))
	var f: Vector3 = -camera.global_basis.z
	f.y = 0.0
	return f.normalized()

const FightCamera := preload("res://fight_camera.gd")
var fight_cam := FightCamera.new()
var _arm_mask: int = -1 # what the old spring arm bumps into, kept while the fight camera leads

func fight_cam_on() -> bool:
	return tune_bool("cam_fight", true)

# The menu, first person or the old camera takes over.
func _leave_fight_cam() -> void:
	fight_cam.stop()
	if _arm_mask >= 0:
		spring_arm.collision_mask = _arm_mask
		_arm_mask = -1

func _fight_cam_numbers() -> Dictionary:
	return {"near": _cam_tune("cam_fight_dist", 2.7), "mid": _cam_tune("cam_wall_mid", 0.6) if is_wall_running else 1.0, "far": _cam_tune("cam_fight_far", 12.0), "across_near": _cam_tune("cam_fight_across_near", 32.0), "across_far": _cam_tune("cam_fight_across_far", 10.0),
		"pitch": _cam_tune("cam_fight_pitch", -5.0), "quick": _cam_tune("cam_fight_quick", 9.0), "wide": _cam_tune("cam_fight_wide", 0.86), "top": _cam_tune("cam_fight_top", 0.8), "low": _cam_tune("cam_fight_low", 0.92),
		"shoulder": _cam_tune("cam_fight_shoulder", 0.55), "open": _cam_tune("cam_fight_open", 14.0), "down": _cam_tune("cam_pitch_down", 16.0), "up": _cam_tune("cam_pitch_up", 12.0),
		"ring": arena_radius() - 1.3, "court": arena_radius() if court_open() else 0.0, "floor": _pair_floor(), "fov": _cam_tune("cam_tpp_fov", 54.0), "aspect": _aspect()}

func _aspect() -> float:
	var size_px: Vector2 = get_viewport().get_visible_rect().size
	return size_px.x / maxf(1.0, size_px.y)

# Third person as a whole (fight_camera.gd): where the lens stands, how it looks, how far it opens. Shots may only open or close it a little and tilt it a
# little; they never take a body out of the picture.
func _tick_fight_cam(delta: float, shake: Vector3, shot_w: float, shot_fov: float, shot_roll: float) -> void:
	var v: Dictionary = _fight_cam_numbers()
	var him: Node3D = lock_target if is_locked_on and is_instance_valid(lock_target) and not posing_win() else null
	if combat != null and combat.magic != null and combat.magic.charging(): # what he holds is before him: seen past his shoulder
		var past: float = _cam_tune("cam_fight_charge", 62.0)
		if data_store.quality_tier_index() == 4: # TARGET: nearly from the side, or his own back hides the ball
			past = maxf(past, _cam_tune("target_cam_charge", 76.0))
		v["across_near"] = maxf(float(v["across_near"]), past)
		v["across_far"] = maxf(float(v["across_far"]), past * 0.75)
	var win: bool = posing_win()
	if win:
		v["shoulder"] = 0.0
		v["near"] = _cam_tune("cam_win_dist", 3.2)
		v["low"] = _cam_tune("cam_win_low", 0.1)
		v["top"] = 0.70 if data_store.quality_tier_index() == 4 else 0.86 # TARGET: his head stays under the bars at the top
	v["back"] = 0.15 * cam_pull # a throw, a dash, a big spell: a little farther off
	if fight_director != null and fight_director.shot_dist > 1.0:
		v["near"] = float(v["near"]) * fight_director.shot_dist
	camera_pitch_min = -float(v["down"])
	camera_pitch_max = float(v["up"])
	cam_rot_x = clampf(cam_rot_x, camera_pitch_min, camera_pitch_max)
	cam_rot_y = wrapf(cam_rot_y, -180.0, 180.0)
	fight_cam.step(self, him, delta, camera.fov, float(v["aspect"]), deg_to_rad(cam_rot_y), deg_to_rad(cam_rot_x), v)
	fight_cam.home(self, him, v)
	if him != null:
		cam_rot_y = rad_to_deg(fight_cam.yaw)
		cam_rot_x = rad_to_deg(fight_cam.pitch)
	var view: Basis = Basis(Vector3.UP, fight_cam.yaw) * Basis(Vector3.RIGHT, fight_cam.pitch)
	var lens: Vector3 = fight_cam.lens + (view.x * shake.x + view.y * shake.y) * _cam_tune("cam_shake_share", 0.45)
	if _arm_mask < 0:
		_arm_mask = spring_arm.collision_mask
	spring_arm.collision_mask = 0 # the lens has looked for its own way round the walls
	spring_arm.position = Vector3.ZERO
	spring_arm.spring_length = fight_cam.reach
	camera.position = Vector3(0.0, 0.0, fight_cam.reach) # the arm itself would bring it there one tick later
	camera_pivot.global_position = lens - view.z * fight_cam.reach
	camera_pivot.global_rotation = Vector3(fight_cam.pitch, fight_cam.yaw, 0.0)
	var target_fov: float = float(v["fov"]) + fight_cam.open
	if state == MoveState.DASH:
		target_fov = maxf(target_fov, _cam_tune("cam_dash_fov", 62.0))
	if shot_fov > 0.0:
		target_fov = lerpf(target_fov, shot_fov, shot_w * _cam_tune("cam_shot_share", 0.5))
	if _fov_base <= 0.0:
		_fov_base = camera.fov
	_fov_base = lerpf(_fov_base, target_fov, minf(1.0, 12.0 * delta))
	_was_fpp = false
	_fov_force_t = 0.0
	camera.fov = minf(_fov_base + _cam_tune("cam_kick_fov", 14.0) * whip_amount() * 0.4, _cam_tune("cam_fov_max", 85.0)) - target_push * _cam_tune("cam_shot_share", 0.5)
	camera.rotation = Vector3(0.0, 0.0, lerpf(camera.rotation.z, (camera_roll_target + shot_roll) * _cam_tune("cam_roll_share", 0.3), minf(1.0, 9.0 * delta)))
	punch_kick = 0.0
	_pair.rest(delta, 20.0)
	_pair_arm = 0.0

func view_lock() -> int:
	if data_store == null:
		return ViewLock.AUTO
	return clampi(int(round(data_store.tuning_get("cam_view_lock", 0.0))), 0, ViewLock.FPP)

func set_view_lock(value: int) -> void:
	if data_store:
		data_store.tuning["cam_view_lock"] = clampi(value, 0, ViewLock.FPP)

# The HUD button: a tap locks the view the player is not in.
func tap_view_button() -> void:
	set_view_lock(ViewLock.TPP if fpp_view_active else ViewLock.FPP)
	_keep_view()

# The chosen view is there again next time.
func _keep_view() -> void:
	if data_store != null and not pvp_rules:
		data_store.save_to_disk(self, combat)

func cycle_camera_mode() -> int:
	var next: int = ViewLock.TPP if view_lock() == ViewLock.FPP else ViewLock.FPP # the player chooses; AUTO is left to the slider
	set_view_lock(next)
	_keep_view()
	shortcut_banner = "CAMERA: " + VIEW_LOCK_LABELS[next]
	shortcut_banner_timer = 1.2
	return next

# Positive looks down at the floor, negative looks up.
func get_camera_pitch_deg() -> float:
	return -cam_rot_x

func fpp_enter_radius() -> float:
	return _cam_tune("cam_fpp_enter_radius", 4.0)

# Always outside the enter radius, or the two would fight every frame.
func fpp_exit_radius() -> float:
	return maxf(_cam_tune("cam_fpp_exit_radius", 5.5), fpp_enter_radius() + 0.5)

# The locked target, else the nearest rival still fighting.
func view_opponent() -> Node3D:
	if combat == null:
		return null
	var enemies: Array = combat.get_active_enemies()
	if is_locked_on and is_instance_valid(lock_target) and enemies.has(lock_target):
		return lock_target
	var best: Node3D = null
	var best_dist: float = INF
	for enemy: Node3D in enemies:
		var off: Vector3 = enemy.global_position - global_position
		var dist: float = Vector2(off.x, off.z).length_squared()
		if dist < best_dist:
			best = enemy
			best_dist = dist
	return best

func _measure_rival() -> void:
	view_rival = view_opponent()
	if view_rival == null:
		view_rival_dist = -1.0
		view_rival_height = 0.0
		return
	var off: Vector3 = view_rival.global_position - global_position
	view_rival_dist = Vector2(off.x, off.z).length()
	view_rival_height = absf(off.y)

# A rival overhead (launched or flying) is not "close".
func _rival_within(radius: float) -> bool:
	return view_rival_dist >= 0.0 and view_rival_height <= _cam_tune("cam_fpp_max_height_diff", 3.0) and view_rival_dist <= radius

func rival_inside_ring() -> bool:
	return _rival_within(fpp_enter_radius())

# Mid-swing, mid-dash or mid-dive: the view waits.
func view_busy() -> bool:
	return state == MoveState.DASH or state == MoveState.WINDUP or state == MoveState.STEP \
		or swing_anim_timer > 0.0 or superdash_pierce_timer > 0.0 or air_slam_active

# Attacks, combos, parries and hitstop: the view never switches under them.
func view_action_now() -> bool:
	if view_busy() or hitstop_timer > 0.0:
		return true
	if _view_combat == null:
		_view_combat = get_node_or_null("../CombatManager")
	if _view_combat != null:
		# A WEAVE charge or cast (thumb down, or a dual cast) and a running combo chain hold the view;
		# the calm window after them is the hysteresis.
		return float(_view_combat.get("combo_timer")) > 0.0 or float(_view_combat.get("parry_window_timer")) > 0.0 or float(_view_combat.get("deflect_recovery_timer")) > 0.0 \
			or bool(_view_combat.get("sonic_sway_holding")) or str(_view_combat.get("spell_weave_state")) != "" or int(_view_combat.get("left_weave_touch_id")) != -1
	return false

func tick_camera_mode(real_delta: float) -> void:
	# A deleted or reloaded zone must not be held on to.
	if not is_instance_valid(active_zone):
		active_zone = null
	var zone: CameraZone = null
	if camera_zones != null:
		zone = camera_zones.zone_at(global_position, active_zone, _cam_tune("cam_zone_hysteresis", 0.4))
	var lock: int = view_lock()
	_measure_rival()
	view_hold_left = maxf(0.0, view_hold_left - real_delta)
	var source: String = "lock" if lock != ViewLock.AUTO else ("zone" if zone != null else "proximity")
	var want: bool = lock == ViewLock.FPP
	if source == "zone":
		want = zone.view == CameraZone.View.FPP
	elif source == "proximity":
		# Hysteresis: enter at the inner circle, stay until past the outer one.
		want = _rival_within(fpp_enter_radius()) or (fpp_view_active and _rival_within(fpp_exit_radius()))
		# A rival that merely brushes past the circle must not flip the camera: while
		# locked on (or when leaving first person), the new side has to hold for
		# cam_fpp_lock_dwell_s first.
		view_prox_dwell = view_prox_dwell + real_delta if want != fpp_view_active else 0.0
		var acting: bool = view_action_now()
		view_calm_left = _cam_tune("cam_fpp_after_s", 1.0) if acting else maxf(0.0, view_calm_left - real_delta)
		# Right after a lock or a zone lets go the rule applies at once. Between
		# its own switches it waits out the hold, your attacks, parries, hitstop
		# and a short calm afterwards.
		if view_source == "proximity" and (view_hold_left > 0.0 or acting or view_calm_left > 0.0):
			want = fpp_view_active
		elif view_source == "proximity" and (is_locked_on or fpp_view_active) and want != fpp_view_active \
				and view_prox_dwell < _cam_tune("cam_fpp_lock_dwell_s", 0.75):
			want = fpp_view_active
	if posing_win(): # the pose is for the third-person lens
		source = "win"
		want = false
	view_source = source
	whip_timer = maxf(0.0, whip_timer - real_delta)
	if want != fpp_view_active:
		# Entering uses the new zone's blend, leaving uses the one just left.
		var from_zone: CameraZone = zone if zone != null else active_zone
		view_blend_time = from_zone.blend_time if lock == ViewLock.AUTO and from_zone != null else FPP_BLEND_TIME
		fpp_view_active = want
		view_hold_left = _cam_tune("cam_fpp_min_hold", 0.8)
		whip_duration = _cam_tune("cam_kick_in_s", 0.1) + _cam_tune("cam_kick_out_s", 0.167)
		whip_timer = whip_duration
		_face_pending = want and source == "proximity" and not is_locked_on and tune_bool("cam_fpp_face_rival", true)
	active_zone = zone
	_tick_face_rival()
	_log_view(lock)
	fpp_blend = move_toward(fpp_blend, 1.0 if fpp_view_active else 0.0, real_delta / maxf(0.01, view_blend_time))
	if camera:
		# C1: the body is hidden once the lens is within 0.45 m of the head and comes back beyond 0.55 m (hysteresis: no flicker).
		var arm_now: float = _cam_tune("cam_tpp_dist", 3.0) * (1.0 - smoothstep(0.0, 1.0, fpp_blend)) # the arm the camera tick is easing to
		if arm_now <= _cam_tune("cam_fpp_hide_m", 0.45):
			_fpp_body_hidden = true
		elif arm_now >= _cam_tune("cam_fpp_show_m", 0.55):
			_fpp_body_hidden = false
		camera.set_cull_mask_value(HEAD_MASK_RENDER_LAYER, not _fpp_body_hidden)
		camera.set_cull_mask_value(TORSO_RENDER_LAYER, not _fpp_body_hidden or _shows_torso())

# Proximity can switch with the rival behind you: turn to them while the lids
# are shut, so first person never opens on a blank wall.
func _tick_face_rival() -> void:
	if not _face_pending or whip_timer > whip_duration * 0.75:
		return
	_face_pending = false
	if not fpp_view_active or is_locked_on or not is_instance_valid(view_rival):
		return
	var off: Vector3 = view_rival.global_position - global_position
	if Vector2(off.x, off.z).length_squared() <= LOCK_YAW_MIN_DIST_SQ:
		return
	cam_rot_y = rad_to_deg(atan2(-off.x, -off.z))
	if camera_pivot:
		camera_pivot.rotation.y = deg_to_rad(cam_rot_y)

func view_status_text() -> String:
	var how: String = "LOCK " if view_source == "lock" else ("AUTO-zone " if view_source == "zone" else "AUTO-prox ")
	var far: String = "none" if view_rival_dist < 0.0 else "%.1f m" % view_rival_dist
	return "view: %s%s, rival %s" % [how, "FPP" if fpp_view_active else "TPP", far]

# One line per change, so a phone's output shows why the view is what it is.
func _log_view(lock: int) -> void:
	var key: String = "%d %s %s" % [lock, view_source, fpp_view_active]
	if key == _view_logged:
		return
	_view_logged = key
	var zone_count: int = camera_zones.zones.size() if camera_zones != null else 0
	print("VIEW: lock=%s zones=%d %s -> %s (%s)" % [VIEW_LOCK_LABELS[lock], zone_count,
		"no rival" if view_rival_dist < 0.0 else "rival=%.1f m" % view_rival_dist, "FPP" if fpp_view_active else "TPP", view_source])

# True while the lens is in his head: the very moment the cull mask hides head and torso, so the near-cut materials never cut a body
# that is already (or still) seen from outside. By the blend alone the lens was 1.5 m away and a face and two blades flew without a body.
func fpp_lens_active() -> bool:
	return _fpp_body_hidden

func _shows_torso() -> bool:
	return tune_bool("fpp_show_torso", false)

# 0..1..0 over the view switch: the lens widens and settles back (the FOV whip, no black frames).
func whip_amount() -> float:
	if whip_timer <= 0.0 or whip_duration <= 0.0:
		return 0.0
	var up: float = _cam_tune("cam_kick_in_s", 0.1)
	var t: float = whip_duration - whip_timer
	return smoothstep(0.0, 1.0, t / maxf(up, 0.01)) if t < up else 1.0 - smoothstep(0.0, 1.0, (t - up) / maxf(whip_duration - up, 0.01))

# Eye position in player space. It takes the Head bone's height only: following
# the head forward through a punch swings the lens past the fists.
func _fpp_eye_anchor() -> Vector3:
	var eye := Vector3(0.0, 0.75 * char_height, 0.0)
	if active_skeleton and is_instance_valid(active_skeleton):
		var head_idx: int = active_skeleton.find_bone("Head")
		if head_idx >= 0:
			eye.y = to_local(active_skeleton.global_transform * active_skeleton.get_bone_global_pose(head_idx).origin).y + FPP_EYE_LIFT - own_moves.eyes.x
	return eye + Basis(Vector3.UP, deg_to_rad(cam_rot_y)) * Vector3(0.0, 0.0, -(FPP_EYE_FORWARD_TORSO if _shows_torso() else FPP_EYE_FORWARD))

# X2 item 4: the lens never renders from inside solid geometry (a grey screen). Two cheap physics queries per
# frame move the camera pivot: (1) a ray from the body core to the pivot pulls it in front of any wall between
# them, (2) a small sphere at the final lens position pushes it out of whatever it overlaps. The existing
# camera rig does the moving; there is no second camera system. Slider `cam_clear_m` (0 = off).
var _cam_safe_pivot: Vector3 = Vector3.ZERO
var _cam_safe_valid: bool = false
var cam_clear_pushes: int = 0 # frames the clearance moved the camera (read by the test / debug HUD)

func _camera_clearance() -> void:
	if camera == null or camera_pivot == null or data_store == null or not is_inside_tree():
		return
	var clear: float = data_store.tuning_get("cam_clear_m", 0.2)
	if clear <= 0.0:
		return
	var space := get_world_3d().direct_space_state
	var moved: bool = false
	var core := Vector3(global_position.x, camera_pivot.global_position.y, global_position.z)
	var to_pivot: Vector3 = camera_pivot.global_position - core
	if to_pivot.length() > 0.05:
		var q := PhysicsRayQueryParameters3D.create(core, camera_pivot.global_position + to_pivot.normalized() * clear)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit["collider"] is StaticBody3D:
			var back: Vector3 = hit["position"] - to_pivot.normalized() * clear
			if core.distance_to(back) < to_pivot.length():
				camera_pivot.global_position = back
				moved = true
	var sphere := SphereShape3D.new()
	sphere.radius = clear
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = sphere
	sq.transform = Transform3D(Basis.IDENTITY, camera.global_position)
	sq.exclude = [get_rid()]
	var rest := space.get_rest_info(sq)
	if not rest.is_empty() and instance_from_id(int(rest.get("collider_id", 0))) is StaticBody3D:
		var away: Vector3 = camera.global_position - rest["point"]
		if away.length() < 0.001:
			away = rest["normal"]
		camera_pivot.global_position += away.normalized() * (clear - minf(away.length(), clear) + 0.02)
		moved = true
	# Still inside (the body itself is embedded after a dash or vanish, so nothing points outward):
	# hold the last pivot that was clear until the body is out again.
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = camera.global_position
	pq.exclude = [get_rid()]
	var inside_static: bool = false
	for res in space.intersect_point(pq, 8):
		if res["collider"] is StaticBody3D:
			inside_static = true
	if inside_static:
		if _cam_safe_valid:
			camera_pivot.global_position = _cam_safe_pivot
		moved = true
	else:
		_cam_safe_pivot = camera_pivot.global_position
		_cam_safe_valid = true
	if moved:
		cam_clear_pushes += 1

# The pause menu poses the camera itself from third person. The view is set
# aside here and put back exactly on the first frame after the menu closes.
func _reset_fpp_view() -> void:
	if not _view_saved.is_empty():
		return
	_view_saved = [fpp_view_active, fpp_blend]
	fpp_blend = 0.0
	whip_timer = 0.0
	_fpp_body_hidden = false
	if camera:
		camera.set_cull_mask_value(HEAD_MASK_RENDER_LAYER, true)
		camera.set_cull_mask_value(TORSO_RENDER_LAYER, true)
	_pair = PairCamera.new()
	_pair_arm = 0.0
	if spring_arm:
		spring_arm.spring_length = camera_distance
		spring_arm.position = Vector3(camera_offset_x, 0.0, 0.0)

func _restore_view() -> void:
	if _view_saved.is_empty():
		return
	fpp_view_active = _view_saved[0]
	fpp_blend = _view_saved[1]
	_view_saved = []

const CAM_LOCK_SPREAD_MAX: float = 1.0
const CAM_ARM_HARD_MAX: float = 5.0 # the arm never exceeds this, shots included
const CAM_LAUNCH_HEIGHT: float = 4.0
const CAM_LAUNCH_SPEED: float = 9.0
const CAM_LOCK_NEAR: float = 7.0
var cam_pull: float = 0.0
var cam_big_spell_timer: float = 0.0

func _cam_tune(key: String, fallback: float) -> float:
	return data_store.tuning_get(key) if data_store != null and data_store.tuning.has(key) else fallback

# Ink sketch experiment: boil step advances at sketch_boil_fps and stands still during A4 held drawings, so the line and
# the pose change together. Off by default: nothing runs and the outline uniforms stay zero.
var _sketch_t: float = 0.0
var _sketch_was_on: bool = false

func _sync_sketch(delta: float) -> void:
	if data_store == null or outline_mat == null or vrm_outline_mat == null:
		return
	var on: bool = data_store.tuning_bool("ink_sketch", false)
	if not on and not _sketch_was_on:
		return
	_sketch_was_on = on
	if on and not A4Anim.frozen():
		_sketch_t += delta
	var ink := Vector4(0.0, 0.0, 0.0, 0.0)
	if on:
		ink = Vector4(data_store.tuning_get("sketch_line_noise", 0.6), data_store.tuning_get("sketch_boil_amp", 0.004), floorf(_sketch_t * data_store.tuning_get("sketch_boil_fps", 8.0)), 0.0)
	outline_mat.set_shader_parameter("sketch_ink", ink)
	vrm_outline_mat.set_shader_parameter("sketch_ink", ink)

# The model hangs on the body's origin, which is the middle of the capsule: its feet hung 0.9 m over the floor (Block M2; the
# rival's model was always lowered). Third person puts it on the ground. First person keeps the old height, where the hands
# were framed against the lens, and the two blend as the view changes.
const BODY_HALF_M: float = 0.9

func ground_offset() -> float:
	if not tune_bool("model_on_ground", true):
		return 0.0
	if has_own_library():
		return -BODY_HALF_M # his lens stands where his eyes are, in both views
	return -BODY_HALF_M * (1.0 - (0.0 if p5_camera_override else smoothstep(0.0, 1.0, fpp_blend)))

func _ground_model() -> void:
	if custom_model_root == null or not is_instance_valid(custom_model_root):
		return
	var y: float = ground_offset()
	if not is_equal_approx(custom_model_root.position.y, y):
		custom_model_root.position.y = y

func _process(delta: float) -> void:
	if not StallLog.on:
		_do_process(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_process(delta)
	StallLog.add("player", t0)

func _do_process(delta: float) -> void:
	haptics.tick()
	_ground_model()
	_launcher_t = maxf(0.0, _launcher_t - delta)
	if is_on_floor():
		_floor_y = global_position.y
	_sync_sketch(delta)
	if p5_camera_override:
		_leave_fight_cam()
		_reset_fpp_view()
		return
	_restore_view()
	steps.look(self, delta)
	_tick_vfx_assert(delta)
	tick_camera_mode(delta / maxf(0.05, Engine.time_scale))
	var fpp_w: float = smoothstep(0.0, 1.0, fpp_blend)
	if cam_shake_trauma > 0.0:
		cam_shake_trauma = maxf(0.0, cam_shake_trauma - delta * 3.2)
	var shake_mag := cam_shake_trauma * cam_shake_trauma * 0.48
	var shake_offset := Vector3(randf_range(-shake_mag, shake_mag), randf_range(-shake_mag, shake_mag), 0.0)
	if _dshake_t > 0.0:
		_dshake_t = maxf(0.0, _dshake_t - delta)
		_dshake_frame += 1
		var vp_h: float = maxf(1.0, get_viewport().get_visible_rect().size.y)
		var metres: float = _dshake_px / vp_h * 2.0 * tan(deg_to_rad(camera.fov) * 0.5) * maxf(1.0, spring_arm.spring_length)
		var sgn: float = 1.0 if (_dshake_frame >> 1) % 2 == 0 else -1.0 # a hard back-and-forth every two frames, decaying
		var amp: float = metres * (_dshake_t / maxf(0.001, _dshake_total)) * sgn
		shake_offset += Vector3(_dshake_dir.x * amp, _dshake_dir.y * amp, 0.0)

	# F1.5 combat framing: close on the fighter, pulling out only for launches,
	# dashes and big spells; lock-on widens just enough to keep both in frame.
	var pull_target: float = 0.0
	cam_big_spell_timer = maxf(0.0, cam_big_spell_timer - delta)
	if state == MoveState.DASH or cam_big_spell_timer > 0.0 or global_position.y > CAM_LAUNCH_HEIGHT or velocity.y > CAM_LAUNCH_SPEED:
		pull_target = 1.0
	cam_pull = lerpf(cam_pull, pull_target, minf(1.0, (7.0 if pull_target > cam_pull else 3.0) * delta))
	# C1 stage 1: over-the-shoulder arm 3.0 m; locked on it scales 2.5 -> 3.1 m with the rival's distance (then spreads to at most 4.2 m);
	# in the air it opens to 3.6-4.4 m and never past 5 m.
	var frame_dist: float = _cam_tune("cam_tpp_dist", 3.0)
	var locked: bool = is_locked_on and is_instance_valid(lock_target)
	if locked:
		var apart: float = global_position.distance_to(lock_target.global_position)
		var near_t: float = clampf((apart - CAM_LOCK_NEAR) / 9.0, 0.0, 1.0)
		frame_dist = lerpf(_cam_tune("cam_lock_min", 2.5), _cam_tune("cam_lock_far", 3.1), near_t)
		frame_dist += clampf((apart - 12.0) * _cam_tune("cam_lock_spread", 0.12), 0.0, 1.1)
	frame_dist = minf(frame_dist, _cam_tune("cam_lock_cap", 4.2))
	frame_dist = lerpf(frame_dist, minf(frame_dist * _cam_tune("cam_air_pullout", 1.25), _cam_tune("cam_air_dist_max", 4.4)), cam_pull)
	var frame_height: float = _cam_tune("cam_tpp_height", 1.25) * (1.0 + 0.3 * cam_pull) # pivot metres (x char_height below)

	# A camera shot adds to the framing; in first person it may only roll and
	# change the lens, so the view never leaves the eyes.
	var shot_w: float = 0.0
	var shot_fov: float = 0.0
	var shot_roll: float = 0.0
	var shot_pitch: float = 0.0
	var shot_height: float = 1.0
	if fight_director != null and fight_director.shot_weight > 0.0:
		var beat: float = 1.0 - _pair.share * (1.0 - fpp_w) # during a high juggle seeing both fighters comes before the shot
		shot_w = fight_director.shot_weight * beat
		shot_fov = fight_director.shot_fov
		shot_roll = deg_to_rad(fight_director.shot_roll) * (1.0 - 0.5 * fpp_w) * beat
		shot_pitch = fight_director.shot_pitch * (1.0 - fpp_w) * beat
		shot_height = lerpf(1.0, fight_director.shot_height, beat)
		frame_dist = minf(frame_dist * lerpf(1.0, fight_director.shot_dist, beat), CAM_ARM_HARD_MAX)
		whip_lag_timer = maxf(whip_lag_timer, fight_director.shot_lag)

	if fight_cam_on() and fpp_w <= 0.0 and spring_arm != null and camera_pivot != null:
		_tick_fight_cam(delta, shake_offset, shot_w, shot_fov, shot_roll)
		return
	_leave_fight_cam()

	# C1: in the air the pivot follows the player's height at 65% (the rival, or the floor, supplies the other 35%), so a jump
	# never carries the lens up with it.
	var air_lift: float = 0.0
	if cam_pull > 0.0 and not is_on_floor():
		var ref_y: float = lock_target.global_position.y if locked else _floor_y
		air_lift = clampf((1.0 - _cam_tune("cam_air_follow", 0.65)) * (ref_y - global_position.y), -3.0, 3.0) * cam_pull
	# Block M2: the pivot comes down with the model, so he keeps his place in the picture.
	var tpp_pivot := Vector3(0.0, frame_height * shot_height * char_height + air_lift + ground_offset() * _cam_tune("cam_ground_follow", 0.75), 0.0)
	if camera_pivot:
		if fpp_w > 0.0:
			camera_pivot.position = tpp_pivot.lerp(_fpp_eye_anchor(), fpp_w) + shake_offset * (1.0 - 0.6 * fpp_w)
		else:
			camera_pivot.position = camera_pivot.position.lerp(tpp_pivot + shake_offset, 18.0 * delta)
			if _pair.share > 0.0:
				camera_pivot.position.y = _pair.root_height(delta, global_position.y + tpp_pivot.y, _pair_root(), _cam_tune("cam_juggle_quick", 12.0)) - global_position.y + shake_offset.y
	if spring_arm and fpp_w > 0.0:
		spring_arm.position = Vector3(_cam_tune("cam_shoulder_x", 0.45) * (1.0 - fpp_w) + (fight_director.shot_side if fight_director != null else 0.0) * (1.0 - fpp_w), 0.0, 0.0)
		spring_arm.spring_length = frame_dist * (1.0 - fpp_w)
		# The body faces where the eyes do, so both hands stay in frame.
		if visual_root:
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, deg_to_rad(cam_rot_y), fpp_w)
	elif spring_arm:
		spring_arm.position = spring_arm.position.lerp(Vector3(_cam_tune("cam_shoulder_x", 0.45) + (fight_director.shot_side if fight_director != null else 0.0), 0.0, 0.0), 14.0 * delta)
		var usual: float = lerpf(spring_arm.spring_length - _pair_arm, frame_dist, 10.0 * delta)
		_follow_pair(delta, locked, usual)
		spring_arm.spring_length = usual + _pair_arm

	_camera_clearance()

	# C1: third-person pitch -16..+12 on the ground; -45 in the air (so the arena void never fills the view); first person keeps its own.
	camera_pitch_min = -lerpf(lerpf(_cam_tune("cam_pitch_down", 16.0), _cam_tune("cam_pitch_down_air", 45.0), cam_pull), CAMERA_PITCH_DOWN_MAX, fpp_w)
	camera_pitch_max = lerpf(_cam_tune("cam_pitch_up", 12.0), CAMERA_PITCH_UP_MAX, fpp_w)
	var pitch_max_now: float = camera_pitch_max
	if is_locked_on and is_instance_valid(lock_target):
		# Aim from wherever the lens really is: the eye sits a metre under the
		# chase camera, and aiming from up there pins FPP at the floor.
		var eye_height: float = frame_height * char_height
		if fpp_w > 0.0:
			eye_height = lerpf(eye_height, _fpp_eye_anchor().y, fpp_w)
		var cam_eye := global_position + Vector3(0.0, eye_height, 0.0)
		if fpp_w > 0.0:
			# Aim from the lens itself (the pivot already holds the FPP eye anchor and any push-out).
			cam_eye = cam_eye.lerp(camera_pivot.global_position, fpp_w)
		var target_focus := lock_target.global_position + Vector3(0.0, 1.0, 0.0)
		var diff := target_focus - cam_eye
		var flat := Vector2(diff.x, diff.z)
		# Standing on or above the rival the bearing is undefined: hold the last
		# yaw, or it flips every frame and the whole view whirls.
		if flat.length_squared() > LOCK_YAW_MIN_DIST_SQ:
			cam_rot_y = rad_to_deg(atan2(-flat.x, -flat.y))
		# Third person flattens the pitch for a close rival (it would nod wildly); the lens in first person
		# must aim at the real angle or a close rival slides out of the central 60% (X2 item 5).
		var elevation_deg := rad_to_deg(atan2(diff.y, maxf(lerpf(2.5, 0.9, fpp_w), flat.length())))
		cam_rot_x = elevation_deg + lerpf(camera_pitch_bias * 0.55, FPP_PITCH_BIAS, fpp_w)
		if fpp_w > 0.0:
			# The hands bias looks a little below the rival, never so far that it leaves the central
			# `cam_lock_center` share of the screen, and the pitch ceiling lifts for a rival above the lens.
			var half_h: float = tan(deg_to_rad(camera.fov * 0.5)) * _cam_tune("cam_lock_center", 0.6) * 0.9
			var lim_deg: float = rad_to_deg(atan(half_h))
			cam_rot_x = lerpf(cam_rot_x, clampf(cam_rot_x, elevation_deg - lim_deg, elevation_deg + lim_deg), fpp_w)
			pitch_max_now = lerpf(camera_pitch_max, FPP_LOCK_PITCH_UP_MAX, fpp_w)
		elif _pair_arm > 0.0: # a long arm stays over the floor; the lens looks up by itself
			pitch_max_now = minf(pitch_max_now, PairCamera.low_pitch(spring_arm.spring_length, camera_pivot.global_position.y - _pair_floor(), _cam_tune("cam_juggle_low_m", 0.5)))
	cam_rot_x = clampf(cam_rot_x, camera_pitch_min, pitch_max_now)

	var cam_lerp := 6.0 if whip_lag_timer > 0.0 else 24.0
	cam_rot_y = wrapf(cam_rot_y, -180.0, 180.0)
	if _pair.calm and fpp_w <= 0.0 and locked:
		var beside: float = Vector2(lock_target.global_position.x - global_position.x, lock_target.global_position.z - global_position.z).length()
		camera_pivot.rotation.y = _pair.turn(camera_pivot.rotation.y, deg_to_rad(cam_rot_y), beside / maxf(1.0, spring_arm.spring_length), _cam_tune("cam_juggle_turn", 240.0), delta)
	else:
		camera_pivot.rotation.y = camera_yaw_step(camera_pivot.rotation.y, deg_to_rad(cam_rot_y), cam_lerp * delta)
	camera_pivot.rotation_degrees.x = lerpf(camera_pivot.rotation_degrees.x, cam_rot_x + shot_pitch, minf(1.0, cam_lerp * delta * lerpf(1.0, 0.3, _pair.share * (1.0 - fpp_w))))
	# C1: third person stays in 55-65 degrees even pulled out; only first person opens to base_fov.
	var tpp_fov: float = lerpf(_cam_tune("cam_tpp_fov", 54.0), _cam_tune("cam_air_fov", 58.0), cam_pull)
	tpp_fov = lerpf(tpp_fov, maxf(tpp_fov, _cam_tune("cam_juggle_fov", 62.0)), _pair.share)
	var combat_fov: float = lerpf(tpp_fov, _cam_tune("cam_fpp_fov", 82.0), fpp_w)
	var target_fov: float = lerpf(_cam_tune("cam_dash_fov", 78.0), _cam_tune("cam_fpp_fov", 82.0), fpp_w) if state == MoveState.DASH else combat_fov
	if shot_fov > 0.0:
		target_fov = lerpf(target_fov, shot_fov, shot_w)
	if _fov_base <= 0.0:
		_fov_base = camera.fov
	_fov_base = lerpf(_fov_base, target_fov, 12.0 * delta)
	# C1: when a cut-in / shot / first-person view ends, the lens is forced onto its resting value after the ease-out.
	var in_fpp: bool = fpp_w > 0.01
	if _was_fpp and not in_fpp:
		camera_beat_end()
	_was_fpp = in_fpp
	if _fov_force_t > 0.0:
		_fov_force_t -= delta
		if _fov_force_t <= 0.0 and shot_w <= 0.0 and state != MoveState.DASH and not in_fpp:
			_fov_base = target_fov
	# The FOV whip rides the view switch on top of the settled lens.
	camera.fov = minf(_fov_base + _cam_tune("cam_kick_fov", 14.0) * whip_amount(), _cam_tune("cam_fov_max", 85.0)) - target_push
	# The capsule never rolls; only the camera does, and only on a wall.
	camera.rotation.z = lerpf(camera.rotation.z, camera_roll_target + shot_roll, 9.0 * delta)
	punch_kick = move_toward(punch_kick, 0.0, delta * 18.0)
	camera.rotation.x = deg_to_rad(punch_kick) if fpp_w > 0.0 else deg_to_rad(_pair.tilt)
	if fpp_w > 0.0: # a hit, a fall, the floor
		camera.rotation.x += own_moves.eyes.z * fpp_w
		camera.rotation.z = lerpf(camera.rotation.z, camera_roll_target + shot_roll + own_moves.eyes.y, fpp_w * minf(1.0, 30.0 * delta))
	if fpp_w > 0.0:
		_pair.rest(delta, 20.0)
		_pair_arm = 0.0

# Both fighters in the picture, however high one of them is (pair_camera.gd): the arm's extra length and the lens' own tilt.
const PairCamera := preload("res://pair_camera.gd")
var _pair := PairCamera.new()
var _pair_arm: float = 0.0 # what is in the arm now

func _pair_floor() -> float:
	return minf(_floor_y, global_position.y) - BODY_HALF_M

# Height of the arm's root over a player who stands on the floor.
func _pair_root() -> float:
	return minf(_floor_y, global_position.y) + _cam_tune("cam_tpp_height", 1.25) * char_height + ground_offset() * _cam_tune("cam_ground_follow", 0.75)

func _follow_pair(delta: float, locked: bool, usual: float) -> void:
	var most: float = _cam_tune("cam_juggle_max_m", 12.0)
	var back: float = _cam_tune("cam_juggle_back", 4.0)
	if not locked or most <= 0.0 or camera_pivot == null:
		_pair.rest(delta, back)
	else:
		var yaw: float = camera_pivot.global_rotation.y
		if spring_arm.get_hit_length() < spring_arm.spring_length - 0.5:
			_pair.blocked(spring_arm.get_hit_length() + 0.5 - usual)
		_pair.follow(delta, Vector3(camera_pivot.global_position.x, _pair_root(), camera_pivot.global_position.z), Vector3(-sin(yaw), 0.0, -cos(yaw)), usual,
			camera_pivot.rotation_degrees.x, camera.global_position, global_position, lock_target.global_position, _pair_floor(),
			{"fov": _cam_tune("cam_juggle_fov", 62.0), "top": _cam_tune("cam_juggle_top", 0.68), "edge": _cam_tune("cam_juggle_edge", 0.86), "most": most, "from": _cam_tune("cam_juggle_from_m", 2.5),
			"clear": _cam_tune("cam_juggle_low_m", 0.5), "lead": _cam_tune("cam_juggle_lead_s", 0.4), "quick": _cam_tune("cam_juggle_quick", 12.0), "back": back})
	_pair_arm = _pair.arm

var _fov_force_t: float = 0.0
var _fpp_body_hidden: bool = false
var _was_fpp: bool = false

# Called when a camera beat ends (shot cancelled, first person left): 0.45 s later the lens snaps onto the resting FOV.
func camera_beat_end() -> void:
	_fov_force_t = 0.45

# Where the water shader draws its second ripple ring.
func _water_focus_pos() -> Vector3:
	if is_locked_on and is_instance_valid(lock_target):
		return lock_target.global_position
	if combat and combat.get("target_stats") != null and not combat.target_stats.is_empty():
		var first = combat.target_stats.keys()[0]
		if is_instance_valid(first):
			return (first as Node3D).global_position
	return Vector3(9999.0, 0.0, 9999.0)

# =============================================================================
#  BLOCK 2A: VOID WANDERER LOADOUT
#  Any request for hero.glb is served by demo_fighter.glb while use_demo_fighter
#  is on. Boss and custom GLB paths pass through untouched.
# =============================================================================
const HERO_MODEL_PATH: String = "res://models/hero.glb"
const DEMO_MODEL_PATH: String = "res://models/demo_fighter.glb"
const DEMO_MORPHS: Array[String] = ["morph_shoulder_width", "morph_torso_build", "morph_jaw_sharpness", "morph_chest_depth", "morph_limb_bulk", "morph_collar_flare"]
var requested_model_path: String = ""
var active_model_path: String = ""
var _demo_signature: Array = []
var _accent_mats: Dictionary = {}

func _accent_material_for(key: String, albedo: Color, rim: Color) -> ShaderMaterial:
	if not _accent_mats.has(key):
		var m := anime_mat.duplicate() as ShaderMaterial
		m.set_shader_parameter("albedo", albedo)
		m.set_shader_parameter("rim_color", rim)
		_accent_mats[key] = m
	return _accent_mats[key] as ShaderMaterial

# Fists instead of the sword: either player model, unless the toggle is off.
func is_unarmed() -> bool:
	# A VRM fighter fights with its fists too (its finger bones curl, see vrm_fighter.gd).
	if custom_model_root != null and VrmFighter.is_fighter(custom_model_root):
		return true
	return (active_model_path == HERO_MODEL_PATH or active_model_path == DEMO_MODEL_PATH) and tune_bool("demo_unarmed_gauntlets", true)

# Degrees of camera nod that a landed punch adds in first person.
var punch_kick: float = 0.0
var punch_fx: Node = null

func add_punch_kick(deg: float) -> void:
	if fpp_view_active:
		punch_kick = minf(4.0, punch_kick + deg * data_store.tuning_get("fpp_punch_kick", 1.0))

func _resolve_model_path(path: String) -> String:
	if path == HERO_MODEL_PATH and tune_bool("use_demo_fighter", true) and ResourceLoader.exists(DEMO_MODEL_PATH):
		return DEMO_MODEL_PATH
	return path

func is_demo_fighter_active() -> bool:
	return active_model_path == DEMO_MODEL_PATH

func _sync_demo_fighter() -> void:
	if data_store == null or custom_model_root == null:
		return
	var sig: Array = [data_store.tuning_get("fighter_model", 0.0), data_store.tuning_get("vrm_spring_joints", 24.0), data_store.tuning_get("vrm_hair_rim", 1.8), data_store.tuning_get("vrm_black_floor", 0.07), data_store.tuning_get("vrm_hull_cull", 0.4), data_store.tuning_get("vrm_face_mode", 0.0), data_store.tuning_get("vrm_albedo", 0.0), data_store.tuning_get("vrm_hand_outline", 1.4), data_store.tuning_get("vrm_fist_curl", 1.0), data_store.tuning_get("vrm_fpp_arm_drop", 28.0), data_store.tuning_get("vrm_fpp_arm_spread", 14.0), tune_bool("use_demo_fighter", true), tune_bool("demo_maskless_head", false), tune_bool("demo_unarmed_gauntlets", true), data_store.tuning_get("vrm_model", 0.0), tune_bool("fighter_back_blades", true), tune_bool("fighter_back_blades_low", false), data_store.tuning_get("fighter_blade_thick_cm", 4.0), data_store.tuning_get("roster_face_rim", 0.15), tune_bool("own_moves", true), tune_bool("moves_for_all", true), tune_bool("fighter_stats", true)]
	for morph in DEMO_MORPHS:
		sig.append(data_store.tuning_get(morph, 0.0))
	if sig == _demo_signature:
		return
	_demo_signature = sig
	refresh_stats()
	if _resolve_model_path(VrmFighter.override_path(requested_model_path, data_store)) != active_model_path:
		swap_custom_model(requested_model_path)
		return
	if VrmFighter.is_fighter(custom_model_root):
		VrmFighter.refresh(self)
		return
	if is_demo_fighter_active():
		_apply_demo_loadout()
	else:
		_slots_dirty = true
		apply_modular_clothing_slots()

func _apply_demo_loadout() -> void:
	if data_store == null or not is_demo_fighter_active():
		return
	apply_modular_clothing_slots()
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(custom_model_root, meshes)
	for mi in meshes:
		for morph in DEMO_MORPHS:
			var idx: int = mi.find_blend_shape_by_name(morph)
			if idx >= 0:
				mi.set_blend_shape_value(idx, clampf(data_store.tuning_get(morph, 0.0), 0.0, 1.0))

# The demo mask's eye quads carry no UVs, so the procedural iris shader would
# sample one corner and render them black. A flat glow keeps them lit.
func _apply_demo_eyes(root_node: Node) -> void:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color.from_hsv(eye_hue, 0.88, 1.0)
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(root_node, meshes)
	for mi in meshes:
		for s_idx in range(mi.mesh.get_surface_count() if mi.mesh else 0):
			var smat := mi.mesh.surface_get_material(s_idx)
			if smat and "CrimsonEye" in smat.resource_name:
				mi.set_surface_override_material(s_idx, glow)

func _collect_mesh_instances(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_mesh_instances(c, out)

# =============================================================================
#  BLOCK 0: FIGHT LOOK HOOKS (fx_rig.gd)
#  Null-safe wrappers so combat, VFX and the flame module never need to know
#  whether the rig exists (headless tests, partial scenes).
# =============================================================================
func fx_light_pulse(world_pos: Vector3, color: Color, intensity: float = 1.0, hold: float = 0.06) -> void:
	# A hit light between two fighters would wash the puncher white.
	if punch_fx != null and punch_fx.punching():
		intensity *= data_store.tuning_get("punch_light_mult", 0.15)
	intensity *= sparkle()
	if intensity > 0.0 and fx_rig != null and is_instance_valid(fx_rig):
		fx_rig.pulse(world_pos, color, intensity, hold)

# Slider EFFECTS: rings, hit star, arcs, sparks, light pulses, cuts and words. 1 = all of them as big as they were drawn, 0 = none.
func sparkle() -> float:
	return data_store.tuning_get("fx_sparkle", 0.35) if data_store != null else 1.0

# How big such a thing is drawn: with few effects smaller ones, and fewer.
func sparkle_size() -> float:
	var s: float = sparkle()
	return lerpf(0.3, 1.0, s) if s < 1.0 else s

# A fight moment for the director: colour grade, camera shot, effects.
func moment(id: String) -> void:
	if fight_director != null and is_instance_valid(fight_director):
		fight_director.moment(id)

# Flashes a fighter flat bone-white or crimson, as the FEEL_EVENTS entry asks.
func fx_hit_flash(root_node: Node3D, event_id: String) -> void:
	if fx_rig == null or not is_instance_valid(fx_rig):
		return
	var ev: Dictionary = CombatData.get_feel_event(event_id)
	if ev.is_empty():
		return
	var kind: String = str(ev.get("flash_kind", "white"))
	var frames: int = int(ev.get("flash_f", 2))
	# C1 stage 3: heavy hits flip to 1-bit for 2 frames, parries / finishers / KOs for 4.
	var onebit_f: int = 0
	if event_id == "heavy_hit":
		onebit_f = int(data_store.tuning_get("fx_onebit_heavy_f", 2.0)) if data_store else 0
	elif event_id == "parry" or event_id == "ko" or event_id == "finisher":
		onebit_f = int(data_store.tuning_get("fx_onebit_parry_f", 4.0)) if data_store else 0
	if data_store != null and data_store.tuning_bool("reduce_flash", false):
		onebit_f = 0
	if onebit_f > 0 and not tricks.on("one_bit"): # its turn has not come: one white frame, and with few effects not even that
		if sparkle() < 0.5:
			return
		onebit_f = 0
		kind = "white"
		frames = 1
	if onebit_f > 0:
		kind = FxRigScript.ONEBIT_KIND
		frames = onebit_f
	fx_rig.flash(root_node, kind, frames)

# =============================================================================
#  BLOCK 2A: SPATIAL VERTEX DENT + BONE RECOIL
#  Three instance uniforms per mesh, a damped spring decayed on the physics tick,
#  and one additive chest rotation. No extra draw calls, no physics bodies.
#  Rivals are plain Node3Ds, so target_root lets this drive their meshes too.
# =============================================================================
const DENT_RIM_BULGE: float = 0.22
const DENT_RIM_REACH: float = 1.45
const DENT_RECOIL_RAD_PER_M: float = 1.8

class DentRecoilModifier extends SkeletonModifier3D:
	var bone_idx: int = -1
	var axis: Vector3 = Vector3.RIGHT
	var angle: float = 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		var skel := get_skeleton()
		if skel == null or bone_idx < 0:
			return
		skel.set_bone_pose_rotation(bone_idx, Quaternion(axis, angle) * skel.get_bone_pose_rotation(bone_idx))

var _dents: Dictionary = {}

func get_impact_point(target_root: Node3D = null) -> Vector3:
	var root_node: Node3D = target_root if target_root != null else custom_model_root
	if root_node == null or not is_instance_valid(root_node):
		return global_position + Vector3(0.0, 1.3, 0.0)
	var skel := _find_skeleton(root_node)
	if skel != null:
		var chest: int = skel.find_bone("Chest")
		if chest >= 0:
			return skel.global_transform * skel.get_bone_global_pose(chest).origin + Vector3(0.0, 0.08, 0.0)
	return root_node.global_position + Vector3(0.0, 1.3, 0.0)

func apply_impact_dent(world_hit_pos: Vector3, world_impulse_dir: Vector3, is_heavy: bool, target_root: Node3D = null) -> void:
	var root_node: Node3D = target_root if target_root != null else custom_model_root
	if data_store == null or root_node == null or not is_instance_valid(root_node) or not root_node.is_inside_tree():
		return
	var depth: float = data_store.tuning_get("dent_heavy_depth" if is_heavy else "dent_light_depth", 0.055)
	if depth <= 0.0:
		return
	var radius: float = data_store.tuning_get("dent_radius", 0.35)
	var dir: Vector3 = world_impulse_dir.normalized() if world_impulse_dir.length_squared() > 0.0001 else Vector3.BACK
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(root_node, meshes)
	var hits: Array = []
	for mi in meshes:
		var xf: Transform3D = mi.global_transform
		var unit: float = maxf(0.001, xf.basis.get_scale().x)
		var local_pos: Vector3 = xf.affine_inverse() * world_hit_pos
		var local_dir: Vector3 = (xf.basis.inverse() * dir).normalized()
		mi.set_instance_shader_parameter("hit_local_pos_rad", Vector4(local_pos.x, local_pos.y, local_pos.z, radius / unit))
		mi.set_instance_shader_parameter("hit_rim_params", Vector4(DENT_RIM_BULGE, DENT_RIM_REACH, 0.0, 0.0))
		hits.append({"mesh": mi, "dir": local_dir, "unit": unit})
	var key: int = root_node.get_instance_id()
	if _dents.has(key):
		_release_recoil(_dents[key])
	var entry: Dictionary = {
		"root": root_node, "hits": hits, "depth": depth, "age": 0.0, "amp": depth,
		"duration": maxf(0.016, data_store.tuning_get("dent_rebound_ms", 180.0) / 1000.0),
		"recoil": _start_recoil(_find_skeleton(root_node), dir, depth),
	}
	_dents[key] = entry
	_push_dent_amplitude(entry)

func get_dent_amplitude(target_root: Node3D = null) -> float:
	var root_node: Node3D = target_root if target_root != null else custom_model_root
	if root_node == null or not _dents.has(root_node.get_instance_id()):
		return 0.0
	return float(_dents[root_node.get_instance_id()]["amp"])

func _start_recoil(skel: Skeleton3D, world_dir: Vector3, depth: float) -> DentRecoilModifier:
	if skel == null:
		return null
	var bone: int = skel.find_bone("Chest")
	if bone < 0:
		return null
	var mod := skel.get_node_or_null("DentRecoil") as DentRecoilModifier
	if mod == null:
		mod = DentRecoilModifier.new()
		mod.name = "DentRecoil"
		skel.add_child(mod)
	# Tip the torso along the blow, expressed in the chest's parent bone space.
	var skel_dir: Vector3 = skel.global_transform.basis.inverse() * world_dir
	var tip_axis: Vector3 = Vector3.UP.cross(skel_dir)
	if tip_axis.length_squared() < 0.0001:
		tip_axis = Vector3.RIGHT
	var parent: int = skel.get_bone_parent(bone)
	if parent >= 0:
		tip_axis = skel.get_bone_global_pose(parent).basis.orthonormalized().inverse() * tip_axis
	mod.bone_idx = bone
	mod.axis = tip_axis.normalized()
	mod.angle = depth * DENT_RECOIL_RAD_PER_M
	mod.active = true
	return mod

func _release_recoil(entry: Dictionary) -> void:
	var mod = entry.get("recoil", null)
	if is_instance_valid(mod):
		(mod as DentRecoilModifier).angle = 0.0
		(mod as DentRecoilModifier).active = false

func _push_dent_amplitude(entry: Dictionary) -> void:
	var amp: float = float(entry["amp"])
	for hit in entry["hits"]:
		var mi = hit["mesh"]
		if is_instance_valid(mi):
			var d: Vector3 = hit["dir"]
			(mi as MeshInstance3D).set_instance_shader_parameter("hit_local_dir_amp", Vector4(d.x, d.y, d.z, amp / float(hit["unit"])))
	var mod = entry.get("recoil", null)
	if is_instance_valid(mod):
		(mod as DentRecoilModifier).angle = amp * DENT_RECOIL_RAD_PER_M

func _tick_dents(delta: float) -> void:
	for key in _dents.keys():
		var entry: Dictionary = _dents[key]
		if not is_instance_valid(entry["root"]):
			_dents.erase(key)
			continue
		entry["age"] = float(entry["age"]) + delta
		var u: float = float(entry["age"]) / float(entry["duration"])
		var done: bool = u >= 1.0
		entry["amp"] = 0.0 if done else float(entry["depth"]) * exp(-2.5 * u) * cos(u * PI * 2.5) * (1.0 - u)
		_push_dent_amplitude(entry)
		if done:
			_release_recoil(entry)
			_dents.erase(key)

# =============================================================================
#  BLOCK 2A: DUAL-ARM SPELL SHAPING (analytic TwoBoneIK3D)
#  The modifier is inactive whenever the blend is zero, so it costs nothing
#  outside a cast. Targets live in skeleton space; the rig faces -Z.
# =============================================================================
var cast_ik: TwoBoneIK3D = null
var _cast_targets: Array[Node3D] = []
var _cast_poles: Array[Node3D] = []
var _cast_active: bool = false
var _cast_blend: float = 0.0
var _cast_charge: float = 0.0
var _cast_spread: float = 0.0
var _cast_tilt: Vector2 = Vector2.ZERO
var _cast_clock: float = 0.0

func _setup_cast_ik(skel: Skeleton3D) -> void:
	cast_ik = null
	_cast_targets.clear()
	_cast_poles.clear()
	_cast_active = false
	_cast_blend = 0.0
	if skel == null:
		return
	for bone_name in ["Chest", "Arm_L", "Elbow_L", "Hand_L", "Arm_R", "Elbow_R", "Hand_R"]:
		if skel.find_bone(bone_name) < 0:
			return
	var ik := TwoBoneIK3D.new()
	ik.name = "DualCastIK"
	ik.active = false
	ik.influence = 0.0
	skel.add_child(ik)
	ik.set_setting_count(2)
	var sides: Array[String] = ["L", "R"]
	for i in range(2):
		var target := Node3D.new()
		target.name = "CastTarget_" + sides[i]
		skel.add_child(target)
		var pole := Node3D.new()
		pole.name = "CastElbowPole_" + sides[i]
		skel.add_child(pole)
		ik.set_root_bone_name(i, "Arm_" + sides[i])
		ik.set_middle_bone_name(i, "Elbow_" + sides[i])
		ik.set_end_bone_name(i, "Hand_" + sides[i])
		ik.set_target_node(i, ik.get_path_to(target))
		ik.set_pole_node(i, ik.get_path_to(pole))
		_cast_targets.append(target)
		_cast_poles.append(pole)
	cast_ik = ik

# charge_ratio 0..1 pushes the hands out from the sternum, thumb_spread -1..+1
# squeezes or opens them. Ending with charge_ratio > 0 is a cast (release snap);
# ending with 0 is a clean cancel.
func set_dual_cast_pose(active: bool, charge_ratio: float, thumb_spread: float, aim_tilt: Vector2) -> void:
	if has_own_library():
		_cast_active = active # his own drawings hold it (target_moves.gd), no hand is pulled anywhere
		return
	var was_active: bool = _cast_active
	_cast_active = active
	if active:
		_cast_charge = clampf(charge_ratio, 0.0, 1.0)
		_cast_spread = clampf(thumb_spread, -1.0, 1.0)
		_cast_tilt = aim_tilt.limit_length(1.0)
		if not was_active:
			play_combat_clip("dual_cast_charge", "guard_sway", 0.2)
		slash_anim_lock = maxf(slash_anim_lock, 0.1)
		_update_cast_targets()
	elif was_active:
		slash_anim_lock = 0.0
		if charge_ratio > 0.0:
			# Drop most of the IK weight at once so the authored snap reads.
			_cast_blend = minf(_cast_blend, 0.35)
			play_combat_clip("dual_cast_release", "slash_side", 0.58)

func get_cast_ik_influence() -> float:
	return cast_ik.influence if cast_ik != null and is_instance_valid(cast_ik) else 0.0

func get_cast_hand_separation() -> float:
	if _cast_targets.size() < 2:
		return 0.0
	return _cast_targets[0].position.distance_to(_cast_targets[1].position)

func _tick_cast_ik(delta: float) -> void:
	if cast_ik == null or not is_instance_valid(cast_ik):
		return
	if not _cast_active and _cast_blend <= 0.0 or has_own_library():
		return
	_cast_clock += delta
	_cast_blend = move_toward(_cast_blend, 1.0 if _cast_active else 0.0, delta * (7.0 if _cast_active else 6.0))
	cast_ik.influence = _cast_blend
	cast_ik.active = _cast_blend > 0.0
	if _cast_active:
		_update_cast_targets()

func _update_cast_targets() -> void:
	if cast_ik == null or active_skeleton == null or _cast_targets.size() < 2:
		return
	var spread_m: float = data_store.tuning_get("dual_cast_ik_spread_m", 0.42) if data_store else 0.42
	var tremor_amp: float = data_store.tuning_get("dual_cast_tremor_amp", 0.018) if data_store else 0.018
	var chest: Vector3 = active_skeleton.get_bone_global_pose(active_skeleton.find_bone("Chest")).origin
	var separation: float = spread_m * clampf(0.3 + 0.4 * _cast_charge + 0.6 * _cast_spread, 0.12, 1.35)
	var reach: float = 0.2 + 0.18 * _cast_charge
	var ahead: float = -reach
	var center: Vector3 = chest + Vector3(_cast_tilt.x * 0.15, 0.02 - _cast_tilt.y * 0.15, ahead)
	if fpp_blend > 0.0 and camera != null:
		# First person: the hands belong in front of the lens (a chest-relative target left them
		# below the camera, so the arms vanished during a WEAVE cast).
		var fwd: float = _cam_tune("fpp_cast_forward_m", 0.66) + 0.08 * _cast_charge
		var in_view: Vector3 = active_skeleton.global_transform.affine_inverse() * (camera.global_transform * Vector3(0.0, -_cam_tune("fpp_cast_drop_m", 0.14), -fwd))
		center = center.lerp(in_view, smoothstep(0.0, 1.0, fpp_blend))
	var shake: Vector3 = Vector3(sin(_cast_clock * 61.0), sin(_cast_clock * 47.0 + 1.7), 0.0) * tremor_amp * _cast_charge
	var arms: Array[String] = ["Arm_L", "Arm_R"]
	for i in range(2):
		var shoulder: Vector3 = active_skeleton.get_bone_global_rest(active_skeleton.find_bone(arms[i])).origin
		var side: float = 1.0 if shoulder.x >= 0.0 else -1.0
		_cast_targets[i].position = center + Vector3(side * separation * 0.5, 0.0, 0.0) + shake * side
		_cast_poles[i].position = chest + Vector3(side * 0.7, -0.35, 0.1)
