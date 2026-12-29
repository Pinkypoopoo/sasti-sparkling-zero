class_name GestureCombat
extends Node

enum AIMode { STATIC_BAG, FEINT_TESTER, COMBO_ATTACKER, ADAPTIVE_RIVAL }

# Typed rival state machine. "ai_state" used to be a bare string, so a typo in any
# of the 27 comparisons silently fell through to the else branch. The labels array
# keeps HUD text stable for anything that still wants a string.
enum AIState { IDLE, PURSUIT, TELEGRAPH, STRIKE_ACTIVE, STAGGERED, BAITED_WHIFF, LAUNCHED, Z_VANISH_COUNTER, RAGDOLL_KO, DEAD }
const AI_STATE_LABELS: Array[String] = [
	"IDLE", "PURSUIT", "TELEGRAPH", "STRIKE ACTIVE", "STAGGERED",
	"BAITED WHIFF!", "LAUNCHED", "Z-VANISH COUNTER!", "RAGDOLL KO", "DEAD"
]

# --- V6 Task 3: regional boss profiles, phase 2, stagger finishers ----------
# One profile per curated region, applied by apply_region_boss_profile() from
# DevStudio._apply_region() so the rival always matches the arena it stands in.
# A story-spawned rival keeps its authored name, scale and slot visibility.
const BOSS_PROFILES: Dictionary = {
	0: {"archetype": "INK_DUELIST", "name": "KATANA WARDEN OF THE NAVE",
		"speed": 1.0, "telegraph": 1.0, "combo": 3, "phase2_attack": "THRUST"},
	1: {"archetype": "BLAME_RUSHDOWN", "name": "MONOLITH STALKER",
		"speed": 1.24, "telegraph": 0.82, "combo": 3, "phase2_attack": "LUNGE"},
	2: {"archetype": "GOTHIC_SANCTUM", "name": "SANCTUM GUARDIAN",
		"speed": 0.86, "telegraph": 1.3, "combo": 2, "phase2_attack": "SLAM"},
}
const BOSS_TELEGRAPH_NONE: String = "NONE"
const BOSS_TELEGRAPH_PARRIABLE: String = "PARRIABLE"
const BOSS_TELEGRAPH_UNBLOCKABLE: String = "UNBLOCKABLE"
const BOSS_PHASE2_HP_RATIO: float = 0.5
# V9 Wave 2 tightened this from 2.0 s: a broken guard used to buy a free
# three-second sandbag, so a finisher now has to be committed to promptly.
const STAGGER_TIME: float = 1.05
const STAGGER_FINISHER_MULT: float = 2.0
const STAGGER_CHAIN_LOCK: float = 1.1
const BOSS_TELEGRAPH_PARRIABLE_COL: Color = Color(1.0, 0.94, 0.62)
const BOSS_TELEGRAPH_UNBLOCKABLE_COL: Color = Color(0.95, 0.05, 0.10)

func ai_state_label(s: Dictionary) -> String:
	var st = s.get("ai_state", AIState.IDLE)
	if typeof(st) == TYPE_STRING:
		return str(st)  # legacy string written by an old save or an addon
	return AI_STATE_LABELS[clampi(int(st), 0, AI_STATE_LABELS.size() - 1)]

# The two pads. Place and size come from the touch layout; a press opens a pad by this many HUD units, so the finger can travel.
const AtkTrace := preload("res://atk_trace.gd")
const StallLog := preload("res://stall_log.gd")
const TouchLayout := preload("res://touch_layout.gd")
const WEAVE_OPENS_BY: float = 89.0
const ATK_OPENS_BY: float = 97.0
var left_dot_pos: Vector2 = Vector2.ZERO
var right_dot_pos: Vector2 = Vector2.ZERO
var left_dot_collapsed_r: float = 46.0
var right_dot_collapsed_r: float = 48.0
var left_dot_expanded_r: float = 135.0
var right_dot_expanded_r: float = 145.0

var is_left_dot_active: bool = false
var is_right_dot_active: bool = false
var right_dot_pinned: bool = false
var left_dot_pinned: bool = false
var auto_lock_enabled: bool = true

var right_touch_id: int = -1
var left_weave_touch_id: int = -1
var right_touch_start: Vector2 = Vector2.ZERO
var right_touch_current: Vector2 = Vector2.ZERO
var left_anchor_pos: Vector2 = Vector2.ZERO
var left_weave_current: Vector2 = Vector2.ZERO
var left_press_time: float = -10.0
var right_press_time: float = -10.0

var current_swipe_chain: Array[String] = []
var swipe_chain_timer: float = 0.0
var active_infusion: String = "READY"
var last_combat_action: String = "READY"

# --- Input buffer (data/wave4_contract.md §7): one press made while stunned waits here and comes out on the first free tick. ---
# The stronger action keeps the slot, among equals the newest. The window is buffer_window_ms (Tab 8).
const BUFFER_LADDER: Dictionary = {"TAP": 1, "SWIPE": 2, "FEINT": 3, "DASH": 4}
var buffered_action_type: String = ""
var buffered_action_vec: Vector2 = Vector2.ZERO
var buffered_action_more: Vector2 = Vector2.ZERO # SWIPE: (speed, 0). FEINT: the direction after the bend.
var input_buffer_timer: float = 0.0

# --- Minecraft-Style In-Game Level Builder State ---
var build_mode_active: bool = false
var selected_block_kind: String = "GOTHIC_PILLAR"
var build_rot_deg: float = 0.0
var delete_mode_active: bool = false

var projectiles: Array[Dictionary] = []
var hush: bool = false # TARGET: a ki blast brings its own pictures (target_ki.gd), the general hit drawings stay away
const DashBrush := preload("res://dash_brush.gd")
var spell_strokes: Array[Dictionary] = [] # {"node": DashBrush, "orb": the orb it follows}
var spell_stroke_at: int = 0
const ElementalMagic := preload("res://elemental_magic.gd")
var magic: Node3D = null

var target_stats: Dictionary = {}
# V8 Task 1B: one regional boss at a time.
# main.tscn ships TWO nodes in "lock_on_targets". _init_targets() used to register
# both, so apply_region_boss_profile() stamped the same regional name on each and
# a phone playtest met two MONOLITH STALKERs in BLAME MEGASTRUCTURE. Anything
# past the primary rival is parked here: hidden, out of target_stats, out of the
# lock-on group, collision off. set_multi_enemy_sandbox(true) is the only way
# back, and it is an explicit dev-panel toggle.
var parked_rivals: Dictionary = {}
var player_habits: Dictionary = {}
var ai_mode: AIMode = AIMode.ADAPTIVE_RIVAL
var ai_telegraph_time: float = 0.46
# Read-only mirrors of the primary rival, refreshed on the physics tick so the
# HUD and the tests never have to reach into target_stats.
var boss_phase: int = 1
var region_archetype: String = "INK_DUELIST"
var telegraph_kind: String = "NONE"
var phase2_awakenings: int = 0
# --- V10 Wave 3.5: Phase 2 Overdrive + habit-adaptive rival + style grade ----
# rival_phase mirrors the 50% overdrive on its own clock: the per-rival
# "boss_phase" is stamped by _awaken_phase_two(), while this one also owns the
# 0.45 s armor beat and the one-shot escalation the HUD reads.
var rival_phase: int = 1
var rival_phase_armor_timer: float = 0.0
var habit_tap_count: int = 0
var habit_swipe_count: int = 0
var habit_feint_count: int = 0
var habit_air_count: int = 0
var duel_air_slams: int = 0
var duel_void_finishers: int = 0
var duel_flow_chains: int = 0
var duel_hits_taken: int = 0
var duel_best_combo: int = 0
const RIVAL_OVERDRIVE_SPEED_MULT: float = 1.18
const RIVAL_OVERDRIVE_ARMOR_TIME: float = 0.45
const RIVAL_OVERDRIVE_GUARD_MULT: float = 0.72
const HABIT_MIN_ACTIONS: int = 4
const HABIT_DOMINANT_RATIO: float = 0.45
const HABIT_TAP_READ_BONUS: float = 0.06

# --- V6 Task 6: per-duel metrics + deterministic S/A/B/C grading ------------
var duel_elapsed: float = 0.0
var duel_damage_taken: float = 0.0
var duel_parries_landed: int = 0
var duel_stagger_finishers: int = 0
var duel_perfect_dodges: int = 0
var perfect_dodge_banner_timer: float = 0.0
var last_victory_summary: Dictionary = {}
const DUEL_RANK_BANDS: Array = [["S", 900], ["A", 650], ["B", 400], ["C", 0]]
# --- V8 Task 4: Z-Chase vanish pursuit --------------------------------------
# A launched rival leaves blade reach, so the answer is a 20-mana vanish onto
# its back that buys one 1.35x follow-up. WINDUP cancels stay the counter's job
# and a rival still inside dash range is left to the normal dash.
var duel_vanish_pursuits: int = 0
var pursuit_bonus_timer: float = 0.0
var pursuit_banner_timer: float = 0.0
const VANISH_PURSUIT_COST: float = 20.0
const VANISH_PURSUIT_MIN_DIST: float = 4.5
const VANISH_PURSUIT_MAX_DIST: float = 24.0
const VANISH_PURSUIT_DAMAGE_MULT: float = 1.35
const VANISH_PURSUIT_BONUS_TIME: float = 1.25
const VANISH_PURSUIT_BANNER_TIME: float = 0.9
const VANISH_PURSUIT_OFFSET: float = 2.4
var ai_attack_cooldown: float = 1.25
var ai_adaptation_rate: float = 0.30

# --- V9 Wave 1: rhythm read, 3-layer touch combat, ink-resonance mana --------
# The rival reads a player who mashes the same strike button without ever
# feinting: three blind strikes inside 0.72 s open a 0.28 s counter-glint that
# answers with a rotating punish. The player's attack button is never locked
# out — the read punishes one hit, it does not disable input.
var ai_spam_read: float = 0.0
var ai_counter_glint_timer: float = 0.0
var ai_pending_punish: String = ""
var ai_punish_idx: int = 0
var ai_last_mash_ms: int = -10000
var free_roam_passive: bool = false
var tap_combo_step: int = 0
var tap_combo_last_ms: int = -10000
var flow_chain_timer: float = 0.0
var feint_bonus_pending: bool = false
var duel_feint_breaks: int = 0
var mana_dry_timer: float = 0.0
var eclipse_awakening_timer: float = 0.0
const AI_SPAM_READ_GAIN: float = 0.40
const AI_SPAM_READ_DECAY: float = 0.22
const AI_SPAM_WINDOW: float = 0.72
const AI_COUNTER_GLINT_TIME: float = 0.28
const AI_PUNISH_KINDS: Array[String] = ["DEFLECT_RIPOSTE", "HYPER_ARMOR_SWING", "SHADOW_STEP_COUNTER"]
const COUNTER_REACH_M: float = 5.2
const AI_HYPER_ARMOR_KNOCKBACK: float = 13.0
const AI_SHADOW_STEP_OFFSET: float = 2.2
const TAP_COMBO_IDLE: float = 0.85
const MANA_TAP_GAIN: float = 4.0
const MANA_SWIPE_GAIN: float = 8.0
const MANA_FLOW_CHAIN_GAIN: float = 8.0
const MANA_FEINT_GAIN: float = 15.0
const MANA_SEGMENT_3: float = 99.5
const MANA_SEGMENT_2: float = 50.0
const MANA_SEGMENT_1: float = 20.0
const FLOW_CHAIN_MIN_SPEED: float = 900.0
const FLOW_CHAIN_POSTURE_MULT: float = 1.2
const FLOW_CHAIN_RECOVERY_MULT: float = 0.85
const FLOW_CHAIN_TIME: float = 0.9
const RESONANCE_CLEAVE_COST: float = 50.0
const RESONANCE_CLEAVE_DAMAGE: float = 150.0
const RESONANCE_CLEAVE_POSTURE: float = 45.0
const ECLIPSE_AWAKENING_COST: float = 99.5
const ECLIPSE_AWAKENING_TIME: float = 8.0
const ECLIPSE_CADENCE_MULT: float = 1.22
const ECLIPSE_CHEAP_COST: float = 25.0
const MANA_DRY_TIME: float = 0.45
const FEINT_BEND_DOT: float = -0.17
const FEINT_POSTURE_MULT: float = 1.3

# --- V9 Wave 2: rival guard, gap-close dash, strings, feints, evasion --------
# Playtest footage: the 3-stage Boss Rush died in ~17 s because rivals stood
# passive, lost posture to two pokes and then sandbagged in STAGGERED. Every
# clock below ticks in _update_enemy_ai() on the physics tick and is read only
# by ADAPTIVE_RIVAL, so STATIC_BAG damage math stays deterministic.
const RIVAL_GUARD_TIME: float = 1.5
const RIVAL_GUARD_SWEEP: float = 0.55
const RIVAL_GUARD_DAMAGE_MULT: float = 0.25
const RIVAL_GUARD_POSTURE_MULT: float = 0.4
const RIVAL_GUARD_FRONTAL_DOT: float = 0.15
const RIVAL_CLOCK_KEYS: Array[String] = ["guard_timer", "gap_cd", "evade_cd", "feint_cd", "guard_shattered_timer", "thrown_s", "reads_s"]
const RIVAL_POSTURE_REGEN_IDLE: float = 24.0
const RIVAL_POSTURE_REGEN_UNPRESSURED: float = 60.0
const RIVAL_UNPRESSURED_DIST: float = 6.0
const RIVAL_GAP_CLOSE_DIST: float = 4.2
const RIVAL_TOUCH_M: float = 1.4       # between the bodies when his fist arrives; his lunge brings him there or he misses
const RIVAL_GAP_CLOSE_SPEED: float = 27.0
const RIVAL_WALL_MARGIN: float = 0.6
const RIVAL_GAP_CLOSE_COOLDOWN: float = 1.8
const RIVAL_STRAFE_SPEED: float = 10.5
const RIVAL_SETTLE_SPEED: float = 6.0
const RIVAL_FEINT_TIME: float = 0.18
const RIVAL_FEINT_COOLDOWN: float = 3.4
const RIVAL_FEINT_EVERY: int = 3
const RIVAL_EVADE_COOLDOWN: float = 1.5
const RIVAL_EVADE_DIST: float = 2.4
const RIVAL_COMBO_CADENCE: float = 0.74
const RIVAL_THREAT_MAX: int = 3
# V9 Wave 3: signature moveset response, guard-shatter punish window and the
# Air Meteor Dive Slam payload.
const RIVAL_GUARD_SHATTER_TIME: float = 0.85
const RIVAL_GUARD_SHATTER_DAMAGE_MULT: float = 1.25
const VOID_FINISHER_MULT: float = 1.35
const VOID_FINISHER_POSTURE: float = 18.0
const AIR_SLAM_MIN_HEIGHT: float = 1.5
const AIR_SLAM_LAND_HEIGHT: float = 0.15
const AIR_SLAM_RADIUS: float = 5.5
const AIR_SLAM_DAMAGE_MULT: float = 1.55
const AIR_SLAM_POSTURE: float = 55.0
const AIR_SLAM_MANA_GAIN: float = 12.0
var parry_window_timer: float = 0.0
var sonic_sway_holding: bool = false
var impact_flash_timer: float = 0.0
var impact_frame_cooldown: float = 0.0
var clash_tension: int = 0

# --- @NOBI_2D screen-space impact slash (video_4.mp4, 00:01–00:02) ----------
# Recorded in 3D, drawn as 2D canvas vectors in DevStudio._draw(): a full-screen
# diagonal bisect, a singularity ring and a 4-point star, all at zero 3D cost.
const IMPACT_SLASH_TIME: float = 0.16
var impact_slash_pos_3d: Vector3 = Vector3.ZERO
var impact_slash_angle: float = -0.62
var impact_slash_timer: float = 0.0
var impact_flash_scale: float = 1.0

# --- Result / feel state ------------------------------------------------------
var result_state: String = ""            # "" | "VICTORY" | "DEFEAT"
var combo_hits: int = 0
var combo_timer: float = 0.0
var hurt_vignette_timer: float = 0.0

# --- TimeScaleArbiter: the single owner of Engine.time_scale -----------------
# Callers hold a priority token; the highest live token wins and an empty table
# means 1.0. Durations are real milliseconds, so slow-mo never stretches itself.
enum TimePriority { BASE, FEEL, INK_CUT, PHASE2, KO }

class TimeScaleArbiter extends RefCounted:
	# priority -> Vector2(time scale, remaining real ms)
	var tokens: Dictionary = {}
	# The Tab 8 "test_time_scale" slow-motion floor under every token.
	var base_scale: float = 1.0

	func request(priority: int, ts: float, duration_ms: float) -> void:
		tokens[priority] = Vector2(clampf(ts, 0.05, 1.0), duration_ms)
		apply()

	func release(priority: int) -> void:
		tokens.erase(priority)
		apply()

	func clear() -> void:
		tokens.clear()
		base_scale = 1.0
		apply()

	func tick(real_ms: float) -> void:
		for key in tokens.keys():
			var token: Vector2 = tokens[key]
			token.y -= real_ms
			if token.y <= 0.0:
				tokens.erase(key)
			else:
				tokens[key] = token
		apply()

	func top_priority() -> int:
		var best: int = 0
		for key in tokens.keys():
			best = maxi(best, int(key))
		return best

	func apply() -> void:
		var top: int = top_priority()
		Engine.time_scale = ((tokens[top] as Vector2).x if tokens.has(top) else 1.0) * base_scale

var time_arbiter: TimeScaleArbiter = TimeScaleArbiter.new()
var _arbiter_last_ms: int = 0

# --- Ink Cut: slow-mo stroke window earned by a heavy or chained parry -------
const INK_CUT_SCALE: float = 0.15
const INK_CUT_MS: float = 720.0
const INK_CUT_COOLDOWN_MS: float = 2500.0
const INK_CUT_CHAIN_MS: float = 1800.0
const INK_CUT_PHASE_A_MS: float = 160.0
const INK_CUT_POPUP_MS: float = 600.0
const INK_CUT_DAMAGE: float = 220.0
const INK_CUT_POSTURE: float = 40.0
const INK_CUT_MIN_STROKE_PX: float = 60.0
const INK_CUT_GUIDE_ANGLE: float = -0.6
var _ink_remaining_ms: float = 0.0
# Length of the current window, latched at the start so a slider drag cannot move it.
var _ink_window_ms: float = INK_CUT_MS
var _ink_cooldown_ms: float = 0.0
var _parry_chain_ms: float = 0.0
var _ink_popup_ms: float = 0.0
var _ink_grade: String = ""
var _ink_deflected: bool = false
# Where every control is (touch_layout.gd); the HUD sets it. A press on a button never starts a pad, however far an open pad reaches.
var touch: TouchLayout = null

func is_point_on_button(pos: Vector2) -> bool:
	return touch != null and touch.button_at(pos) != ""

# Live tuner rows: a finger there never reaches orbs or camera.
var tuner_exclusion_rects: Array[Rect2] = []

func is_point_in_tuner(pos: Vector2) -> bool:
	for r in tuner_exclusion_rects:
		if r.has_point(pos):
			return true
	return false

# --- Aura Flex: "The Executioner's Invitation" --------------------------------
# Hold ATK / J for 0.45 s without swiping (or U) on a STAGGERED rival, once per
# stagger. Pays ink now and arms a posture bonus for the next Heavy that lands.
const AURA_HOLD_TIME: float = 0.45
const AURA_FLEX_TIME: float = 0.9
const AURA_MANA_GAIN: float = 20.0
const AURA_POSTURE_MULT: float = 1.35
var aura_flex_timer: float = 0.0
var aura_heavy_ready: bool = false
var aura_flash_frames: int = 0
var atk_hold_active: bool = false
var atk_hold_time: float = 0.0
var atk_hold_fired: bool = false
var _j_deferred: bool = false

func can_aura_flex() -> bool:
	if not _pc_can_act():
		return false
	if player.state == PlayerController.MoveState.HITSTUN or player.state == PlayerController.MoveState.DASH:
		return false
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return false
	var s: Dictionary = target_stats[td]
	return int(s["ai_state"]) == AIState.STAGGERED and not bool(s.get("aura_flexed", false))

func trigger_aura_flex() -> bool:
	if not can_aura_flex():
		return false
	var td := primary_rival()
	(target_stats[td] as Dictionary)["aura_flexed"] = true
	aura_flex_timer = AURA_FLEX_TIME
	aura_heavy_ready = true
	sonic_sway_holding = false
	player.sway_timer = 0.0
	if player.state == PlayerController.MoveState.GUARD or player.state == PlayerController.MoveState.WINDUP:
		player.state = PlayerController.MoveState.GROUND
	_grant_mana(AURA_MANA_GAIN)
	player.set_aura_flex_pose(true, td.global_position)
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_AURA_CHIME)
		player.dash_vfx.spawn_aura_callout(player.global_position)
	last_combat_action = "THE EXECUTIONER'S INVITATION"
	return true

# Ends the pose only. The ink and the armed Heavy are already earned.
func cancel_aura_flex() -> void:
	atk_hold_active = false
	if aura_flex_timer <= 0.0:
		return
	aura_flex_timer = 0.0
	if player:
		player.set_aura_flex_pose(false)

func begin_atk_hold() -> void:
	atk_hold_active = true
	atk_hold_time = 0.0
	atk_hold_fired = false

# True when this hold already turned into a flex, so the release is spent.
func end_atk_hold() -> bool:
	atk_hold_active = false
	return atk_hold_fired

func _tick_aura(delta: float) -> void:
	for t in target_stats.keys():
		var s: Dictionary = target_stats[t]
		if int(s["ai_state"]) != AIState.STAGGERED:
			s["aura_flexed"] = false
	if atk_hold_active and not atk_hold_fired:
		atk_hold_time += delta
		if atk_hold_time >= AURA_HOLD_TIME - 1e-4:
			atk_hold_fired = trigger_aura_flex()
			if not atk_hold_fired:
				atk_hold_active = false
	if aura_flex_timer > 0.0:
		aura_flex_timer -= delta
		if aura_flex_timer <= 0.0:
			aura_flex_timer = 0.0
			if player:
				player.set_aura_flex_pose(false)
var dmg_numbers: Array[Dictionary] = []

# --- Block 2A: deflection parry + riposte ------------------------------------
const DEFLECT_RANGE: float = 5.0
const DEFLECT_STAGGER_TIME: float = 1.1
const DEFLECT_RECOVERY_TIME: float = 0.45
const RIPOSTE_DELAY: float = 0.12
const RIPOSTE_BASE_DAMAGE: float = 190.0
var riposte_timer: float = 0.0
var riposte_target: Node3D = null
var deflect_recovery_timer: float = 0.0

# --- Block 2A: alternating unarmed strings -----------------------------------
const MELEE_LIGHT_CLIPS: Array[String] = ["jab_l", "cross_r"]
const MELEE_HEAVY_CLIPS: Array[String] = ["hook_heavy", "uppercut_launch"]
const DENT_HEAVY_DAMAGE: float = 130.0
var melee_light_step: int = 0
var melee_heavy_step: int = 0
var _tap_string_at: int = -1 # 0..2 while a tap of the three-hit string is being struck

# --- Block 2A: dual-thumb power cast -----------------------------------------
# Touch: both orbs held still. Desktop: Q+E held (R widens the hands).
const SPELL_WEAVE_CHARGE: String = "SPELL_WEAVE_CHARGE"
const CAST_STILL_PX: float = 26.0
# Block 2C: the WEAVE pad is also the analog stick. A slow drag steers; only a
# fast flick that leaves the outer ring (or extends a live chain) is a WEAVE step.
const WEAVE_FLICK_MS: int = 180
const WEAVE_RING_PX: float = 80.0
const WEAVE_DOUBLE_FLICK_MS: int = 300
const PC_HEAVY_SWIPE_SPEED: float = 600.0
var _left_anchor_ms: int = 0
var _left_touch_stepped: bool = false
var _weave_flick_ms: int = -100000
var _weave_flick_dir: String = ""
var pc_guard_held: bool = false
const CAST_MIN_CHARGE: float = 0.15
const INK_NOVA_SPREAD: float = 0.25
const INK_NOVA_RADIUS: float = 9.0
const INK_NOVA_DAMAGE: float = 160.0
const INK_LANCE_DAMAGE: float = 230.0
const INK_LANCE_SPEED: float = 70.0
const INK_CAST_COLOR: Color = Color(0.42, 0.20, 0.95)
var spell_weave_state: String = ""
var cast_hold_time: float = 0.0
var cast_charge: float = 0.0
var cast_thumb_spread: float = 0.0
var cast_from_keys: bool = false
var _cast_start_separation: float = 0.0
var _right_orb_moved: bool = false
var _left_orb_moved: bool = false
var _left_orb_origin: Vector2 = Vector2.ZERO

@onready var player: PlayerController = get_node_or_null("../Player") as PlayerController

func _ready() -> void:
	_update_dot_positions()
	get_viewport().size_changed.connect(_update_dot_positions)
	_setup_damage_numbers()
	_init_targets()
	_setup_projectile_pool()
	magic = ElementalMagic.new()
	magic.setup(self, player)
	add_child(magic)
	# V9 Wave 1: live play boots with a real ADAPTIVE_RIVAL opponent. Headless
	# harnesses (combat_test.gd) keep the scene's declaration untouched so the
	# 449 asserts stay deterministic.
	if DisplayServer.get_name() != "headless":
		ai_mode = AIMode.ADAPTIVE_RIVAL

# =============================================================================
#  Tuning access + feel helpers
# =============================================================================
func tune(key: String, fallback: float = 0.0) -> float:
	if player and player.data_store:
		return player.data_store.tuning_get(key, fallback)
	return fallback

func tune_bool(key: String, fallback: bool = false) -> bool:
	if player and player.data_store:
		return player.data_store.tuning_bool(key, fallback)
	return fallback

# =============================================================================
#  V9 Wave 1: adaptive rival reads, 3-layer touch combat, ink-resonance mana
#  Every gate is tune_bool()/tune() with a default, so these systems work before
#  combat_data.gd grows the matching Tab 8 entries. Nothing here is a hard lock:
#  the player's attack button keeps working every single frame.
# =============================================================================
func get_ai_read_ratio() -> float:
	return clampf(ai_spam_read, 0.0, 1.0)

func is_ai_counter_glinting() -> bool:
	return ai_counter_glint_timer > 0.0

func get_mana_segments() -> int:
	if player == null: return 0
	if player.mana >= MANA_SEGMENT_3: return 3
	if player.mana >= MANA_SEGMENT_2: return 2
	if player.mana >= MANA_SEGMENT_1: return 1
	return 0

# Free Roam pause: rivals stop pursuing and the read/glint state is dropped, so
# a player walking the arena is never punished for it.
func set_free_roam_passive(passive: bool) -> void:
	free_roam_passive = passive
	if not passive:
		return
	ai_spam_read = 0.0
	ai_counter_glint_timer = 0.0
	ai_pending_punish = ""
	ai_last_mash_ms = -10000

func _grant_mana(amount: float) -> void:
	if player == null or amount <= 0.0: return
	player.mana = minf(player.max_mana, player.mana + amount)

# 3-segment ink bar: a move costs full ink, or half inside the Eclipse window
# while the move is small (<= 25). A dry bar opens a short MANA DRY beat instead
# of silently swallowing the input.
func spend_mana(amount: float) -> bool:
	if player == null or amount <= 0.0:
		return false
	var cost: float = amount
	if eclipse_awakening_timer > 0.0 and amount <= ECLIPSE_CHEAP_COST:
		cost = amount * 0.5
	if player.mana < cost:
		mana_dry_timer = MANA_DRY_TIME
		last_combat_action = "MANA DRY!"
		return false
	player.mana = maxf(0.0, player.mana - cost)
	return true

func _note_mashed_strike(now_ms: int) -> void:
	if player == null or player.is_defeated: return
	if ai_mode != AIMode.ADAPTIVE_RIVAL: return
	if not tune_bool("ai_anti_spam_enabled", true): return
	if free_roam_passive or is_ai_counter_glinting(): return
	var td: Node3D = primary_rival()
	if td == null or not target_stats.has(td): return
	var st: int = int((target_stats[td] as Dictionary).get("ai_state", AIState.IDLE))
	if st == AIState.STAGGERED or st == AIState.DEAD or st == AIState.RAGDOLL_KO:
		return
	if float((target_stats[td] as Dictionary).get("thrown_s", 0.0)) > 0.0: # TARGET: a heavy threw him metres away (target_look.gd), he reads nobody until he stands
		ai_spam_read = 0.0
		return
	var gap_ms: int = now_ms - ai_last_mash_ms
	ai_last_mash_ms = now_ms
	if gap_ms < 0 or gap_ms > int(AI_SPAM_WINDOW * 1000.0):
		# A fresh chain starts at one read: the 3rd mash inside 0.65 s is what
		# reaches 1.0 and opens the glint. Only a rival that can still read may
		# start one; a chain already in flight keeps counting its own launcher.
		if st == AIState.LAUNCHED:
			ai_spam_read = 0.0
			return
		ai_spam_read = AI_SPAM_READ_GAIN
	else:
		ai_spam_read = clampf(ai_spam_read + AI_SPAM_READ_GAIN, 0.0, 2.0)
	if ai_spam_read >= 1.0:
		_open_counter_glint()

func _open_counter_glint() -> void:
	ai_spam_read = 0.0
	ai_counter_glint_timer = AI_COUNTER_GLINT_TIME
	var idx: int = clampi(ai_punish_idx, 0, AI_PUNISH_KINDS.size() - 1)
	ai_pending_punish = AI_PUNISH_KINDS[idx]
	ai_punish_idx = (ai_punish_idx + 1) % AI_PUNISH_KINDS.size()
	last_combat_action = "RIVAL READ!!"
	if player == null or player.dash_vfx == null:
		return
	player.dash_vfx.play_sfx(DashVFX.SFX_UNBLOCKABLE_WARN)
	player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0.0, 1.0, 0.0), BOSS_TELEGRAPH_UNBLOCKABLE_COL, 1.5)
	# V9 Wave 3: the read is only half the story if nobody can see it. Firefox's
	# rival glint ring marks the 0.28 s window on the rival itself.
	var ring_td: Node3D = primary_rival()
	if ring_td != null and player.dash_vfx.has_method("spawn_rival_glint_ring"):
		player.dash_vfx.call("spawn_rival_glint_ring", ring_td.global_position + Vector3(0.0, 1.1, 0.0), false)

# The read pays back when its 0.28 s glint ends: a riposte counter-slash, a
# hyper-armor swing, or a shadow-step onto the player's back.
func _resolve_counter_glint() -> void:
	ai_counter_glint_timer = 0.0
	var kind: String = ai_pending_punish
	ai_pending_punish = ""
	if kind.is_empty(): return
	var td: Node3D = primary_rival()
	if td == null or not is_instance_valid(td) or not target_stats.has(td): return
	var s: Dictionary = target_stats[td]
	if int(s.get("ai_state", AIState.IDLE)) == AIState.DEAD: return
	match kind:
		"DEFLECT_RIPOSTE":
			if _counter_blow(td, s, BOSS_TELEGRAPH_PARRIABLE) and result_state.is_empty():
				last_combat_action = "RIPOSTE COUNTER!!"
		"HYPER_ARMOR_SWING":
			if _counter_blow(td, s, BOSS_TELEGRAPH_UNBLOCKABLE) and result_state.is_empty():
				var away: Vector3 = (player.global_position - td.global_position).normalized()
				player.apply_hitstun(0.32, away * AI_HYPER_ARMOR_KNOCKBACK + Vector3(0.0, 2.2, 0.0))
				player.trigger_hitstop(0.05, 0.6)
				last_combat_action = "HYPER-ARMOR SWING!!"
		"SHADOW_STEP_COUNTER":
			if player == null: return
			var behind: Vector3 = player.global_transform.basis.z
			behind.y = 0.0
			if behind.length_squared() < 0.01:
				behind = Vector3.BACK
			var dest: Vector3 = player.global_position + behind.normalized() * AI_SHADOW_STEP_OFFSET
			td.global_position = player.keep_inside_arena(Vector3(dest.x, td.global_position.y, dest.z))
			if player.dash_vfx:
				player.dash_vfx.play_sfx("vanish")
				player.dash_vfx.spawn_cel_smoke(td.global_position + Vector3(0.0, 1.0, 0.0), 4, Vector3.UP, 0.9)
			var prev_kind: String = str(s.get("telegraph_kind", BOSS_TELEGRAPH_NONE))
			s["telegraph_kind"] = BOSS_TELEGRAPH_UNBLOCKABLE
			_resolve_enemy_strike_on_player(td, s)
			s["telegraph_kind"] = prev_kind
			if result_state.is_empty():
				last_combat_action = "SHADOW STEP COUNTER!!"
		_:
			last_combat_action = "RIVAL READ!!"

# The rival's answer to blind mashing lands on YOU (until 2026-12-24 it took health from the rival himself). It is an ordinary
# blow of his: his own numbers x rival_counter_mult, within his reach, and a parry, a dash or (the riposte) a guard answers it.
# Returns whether it landed.
func _counter_blow(td: Node3D, s: Dictionary, kind: String) -> bool:
	if player == null or player.is_defeated:
		return false
	if player.global_position.distance_to(td.global_position) > COUNTER_REACH_M * _rival_num(s, "reach", 5.2):
		last_combat_action = "COUNTER WHIFFED!"
		return false
	var before: int = duel_hits_taken
	var was: String = str(s.get("telegraph_kind", BOSS_TELEGRAPH_NONE))
	s["telegraph_kind"] = kind
	s["blow_mult"] = tune("rival_counter_mult", 1.5) / (_rival_num(s, "heavy", 135.0) if kind == BOSS_TELEGRAPH_UNBLOCKABLE else 1.0)
	_boss_anim(s, "slash_up" if kind == BOSS_TELEGRAPH_PARRIABLE else "slash_down")
	_resolve_enemy_strike_on_player(td, s)
	s.erase("blow_mult")
	s["telegraph_kind"] = was
	return duel_hits_taken > before

# Layer 1: a quick tap chains SIDE -> UP -> DOWN, +4 ink per hit.
func trigger_tap_attack() -> bool:
	if player == null or player.is_defeated: return false
	if close.busy():
		return close.gesture(self, Vector2.ZERO)
	if not tune_bool("tap_auto_combo_enabled", true): return false
	if player.state == PlayerController.MoveState.HITSTUN:
		queue_buffered_action("TAP")
		return false
	if player.WallRun.mine(player) and player.wall.leap(player, trigger_tap_attack):
		return true
	if air.tap(self):
		return true
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - tap_combo_last_ms > int(TAP_COMBO_IDLE * 1000.0):
		tap_combo_step = 0
	tap_combo_last_ms = now_ms
	var dirs: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0)]
	var tap: int = clampi(tap_combo_step, 0, 2)
	# A tap that the full queue drops leaves the string where it is, or fast tapping lands on the third blow again and again.
	if not strike_queue_full():
		tap_combo_step = (tap + 1) % dirs.size()
	habit_tap_count += 1
	_grant_mana(MANA_TAP_GAIN)
	_tap_string_at = tap
	_commit_strike(dirs[tap])
	_tap_string_at = -1
	# Counted after the swing: the read is the rival's answer to this mash, so
	# the NEXT mashed hit is the one that gets deflected.
	_note_mashed_strike(now_ms)
	# Tap-heavy player: the rival reads the mash 0.06 faster than a balanced one.
	if tune_bool("ai_habit_adapt_enabled", true) and _habit_dominant() == "TAP":
		ai_spam_read = minf(1.0, ai_spam_read + HABIT_TAP_READ_BONUS)
	return true

# Layer 2: a fast swipe is UP (launcher), DOWN (overhead guard-crusher) or
# LEFT/RIGHT (a wide cut). At >= 900 px/s during a live combo it pays a FLOW
# CHAIN: faster recovery, +20% posture damage and +8 ink.
func trigger_fast_swipe(dir_vec: Vector2, swipe_speed_px_s: float) -> bool:
	if player == null or player.is_defeated: return false
	if close.busy():
		return close.gesture(self, dir_vec)
	if not tune_bool("fast_swipe_enabled", true): return false
	if player.state == PlayerController.MoveState.HITSTUN:
		queue_buffered_action("SWIPE", dir_vec, Vector2(swipe_speed_px_s, 0.0))
		return false
	if player.WallRun.mine(player) and player.wall.leap(player, trigger_fast_swipe.bind(dir_vec, swipe_speed_px_s)):
		return true
	var dir: Vector2 = dir_vec.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2(0.0, -1.0)
	if air.swipe(self, dir):
		return true
	# V9 Wave 3: a DOWN swipe in the air is the Air Meteor Dive Slam. The trigger
	# rejects cleanly when grounded, so the same gesture still cuts on the floor.
	if dir.y > 0.65 and trigger_air_slam():
		return true
	habit_swipe_count += 1
	_grant_mana(MANA_SWIPE_GAIN)
	var flow_chain: bool = swipe_speed_px_s >= FLOW_CHAIN_MIN_SPEED and combo_hits >= 1
	if flow_chain:
		flow_chain_timer = FLOW_CHAIN_TIME
	_commit_strike(dir)
	_note_mashed_strike(Time.get_ticks_msec())
	if flow_chain:
		_grant_mana(MANA_FLOW_CHAIN_GAIN)
		player.swing_anim_timer = maxf(0.0, player.swing_anim_timer * FLOW_CHAIN_RECOVERY_MULT)
		duel_flow_chains += 1
		if result_state.is_empty() and not str(last_combat_action).begins_with("K.O."):
			last_combat_action = "FLOW CHAIN!"
	return true

# Layer 3: a sharp bend (>= ~100 degrees) aborts the wind-up, wipes the rival's
# read, baits it out of a DEFLECT_RIPOSTE and lands a +30% posture strike.
func trigger_feint_break(from_dir: Vector2, to_dir: Vector2) -> bool:
	if player == null or player.is_defeated: return false
	if not tune_bool("feint_break_enabled", true): return false
	if from_dir.length_squared() < 0.01 or to_dir.length_squared() < 0.01: return false
	var a: Vector2 = from_dir.normalized()
	var b: Vector2 = to_dir.normalized()
	if a.dot(b) > FEINT_BEND_DOT: return false
	if player.state == PlayerController.MoveState.HITSTUN:
		queue_buffered_action("FEINT", from_dir, to_dir)
		return false
	if player.state == PlayerController.MoveState.WINDUP:
		player.state = PlayerController.MoveState.GROUND
	player.swing_anim_timer = 0.0
	ai_spam_read = 0.0
	ai_last_mash_ms = -10000
	if ai_pending_punish == "DEFLECT_RIPOSTE":
		ai_pending_punish = ""
		ai_counter_glint_timer = 0.0
	feint_bonus_pending = true
	duel_feint_breaks += 1
	habit_feint_count += 1
	_grant_mana(MANA_FEINT_GAIN)
	_cancel_strike() # a feint drops whatever was winding up
	_commit_strike(b)
	feint_bonus_pending = false
	return true

# The hand of a half swipe goes out (half_swipe.gd): only a picture, and what the rival makes of it. Believed, he covers that side and forgets his own plans.
func show_fake(side: int) -> void:
	cancel_aura_flex()
	player.state = PlayerController.MoveState.WINDUP
	if player.is_locked_on and is_instance_valid(player.lock_target) and not player.fpp_view_active and player.visual_root:
		player.visual_root.rotation.y = PlayerController.facing_yaw((player.lock_target.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0), player.visual_root.rotation.y)
	_play_player_combat_clip("fake" if side < 0 else "fake_b", "", 0.12)
	_fooled("guard_sway")

# The same up (-1) or down (+1).
func show_level(way: int) -> void:
	cancel_aura_flex()
	player.state = PlayerController.MoveState.WINDUP
	if player.is_locked_on and is_instance_valid(player.lock_target) and not player.fpp_view_active and player.visual_root:
		player.visual_root.rotation.y = PlayerController.facing_yaw((player.lock_target.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0), player.visual_root.rotation.y)
	_play_player_combat_clip("fake_high" if way < 0 else "fake_low", "", 0.12)
	_fooled("guard_sway" if way < 0 else "guard_low")

func _fooled(cover: String) -> void:
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_SWING)
	var td: Node3D = primary_rival()
	if ai_mode != AIMode.ADAPTIVE_RIVAL or free_roam_passive or td == null or not target_stats.has(td) or td.global_position.distance_to(player.global_position) > half.BELIEVES_M:
		return
	var s: Dictionary = target_stats[td]
	if not int(s.get("ai_state", AIState.IDLE)) in [AIState.IDLE, AIState.PURSUIT]:
		return
	if half.believes(float((player.data_store.DIFFICULTY_PRESETS[player.data_store.active_difficulty_preset] as Dictionary).get("feint_resistance", 0.3))):
		s["guard_timer"] = maxf(float(s.get("guard_timer", 0.0)), tune("feint_fooled_s", 0.5))
		s["state_timer"] = maxf(float(s["state_timer"]), tune("feint_fooled_s", 0.5))
		_covers(s, cover)
	else:
		s["reads_s"] = 0.8

func _covers(s: Dictionary, how: String) -> void:
	var ap: Variant = s.get("anim", null)
	_boss_anim(s, how if is_instance_valid(ap) and ap is AnimationPlayer and (ap as AnimationPlayer).has_animation(how) else "guard_sway")

# And what was meant: round with his back to the rival, the far elbow into the cheek. The bookkeeping of the feint break, another blow.
func trigger_feint_spin(side: int) -> bool:
	_spin_side = side
	var went: bool = trigger_feint_break(Vector2(side, 0.0), Vector2(-side, 0.0))
	_spin_side = 0
	return _seen_through(went, "guard_sway")

# Looked high, strikes low: the legs go. Looked low, strikes high: up under the chin, and the two of them are in the air.
func trigger_level(way: int) -> bool:
	_level = way
	var went: bool = trigger_feint_break(Vector2(0.0, way), Vector2(0.0, -way))
	_level = 0
	return _seen_through(went, "guard_low" if way < 0 else "guard_sway")

func _seen_through(went: bool, cover: String) -> bool:
	var td: Node3D = primary_rival()
	if not went or td == null or not target_stats.has(td):
		return went
	var s: Dictionary = target_stats[td]
	if float(s.get("reads_s", 0.0)) > 0.0 and int(s["ai_state"]) in [AIState.IDLE, AIState.PURSUIT]: # he saw through it: covers the right side, or is quicker
		half.seen_through += 1
		if half.seen_through % 2 == 0:
			s["guard_timer"] = 0.5
			s["state_timer"] = maxf(float(s["state_timer"]), 0.5)
			_covers(s, cover)
		else:
			s["combo_left"] = 1
			_begin_telegraph(s, td)
			s["feint_pending"] = false
			s["feint_done"] = true
			s["telegraph_kind"] = BOSS_TELEGRAPH_PARRIABLE
			s["state_timer"] = tune("feint_jab_f", 8.0) / 60.0
			_rival_windup(s, "jab_l", float(s["state_timer"]))
	return went

var _spin_side: int = 0
var _level: int = 0
const AirFight := preload("res://air_fight.gd")
var air := AirFight.new() # the fight in the air

func trigger_resonance_cleave() -> bool:
	if player == null or player.is_defeated: return false
	var td: Node3D = primary_rival()
	if td == null or not target_stats.has(td): return false
	if not spend_mana(RESONANCE_CLEAVE_COST): return false
	var s: Dictionary = target_stats[td]
	s["ai_state"] = AIState.STAGGERED
	s["state_timer"] = 1.2
	s["combo_left"] = 0
	_begin_strike(_play_player_combat_clip("cleave_arc", "slash_down", 0.52), windup_s(true), _land_resonance_cleave.bind(td))
	_strike["move"] = FighterStats.Move.CLEAVE
	return true

func _land_resonance_cleave(td: Node3D) -> void:
	if not is_instance_valid(td) or not target_stats.has(td):
		return
	var shove: Vector3 = (td.global_position - player.global_position).normalized() * 8.0 + Vector3(0.0, 4.0, 0.0)
	_note_move(FighterStats.Move.CLEAVE)
	apply_damage(td, RESONANCE_CLEAVE_DAMAGE * FighterStats.power(player.stats), RESONANCE_CLEAVE_POSTURE, shove, true)
	if result_state.is_empty():
		last_combat_action = "RESONANCE CLEAVE!!"
	trigger_impact_slash(player.global_position + (-player.camera.global_transform.basis.z) * 3.0 + Vector3(0.0, 1.3, 0.0), -48.0, 1.4, true)
	if player.dash_vfx and player.dash_vfx.has_method("trigger_parry_shockwave"):
		player.dash_vfx.call("trigger_parry_shockwave", player.global_position + Vector3(0.0, 1.0, 0.0), 1.8)

func trigger_eclipse_awakening() -> bool:
	if player == null or player.is_defeated: return false
	if not tune_bool("eclipse_awakening_enabled", true): return false
	if not spend_mana(ECLIPSE_AWAKENING_COST): return false
	eclipse_awakening_timer = ECLIPSE_AWAKENING_TIME
	player.moment("ultimate")
	if player.light_rig != null:
		player.light_rig.key_shot("player", 55.0, 12.0, 0.7) # the key swings round the hero for the finisher
	if result_state.is_empty():
		last_combat_action = "ECLIPSE AWAKENING!!"
	trigger_impact_slash(player.global_position + (-player.camera.global_transform.basis.z) * 2.4 + Vector3(0.0, 1.4, 0.0), -52.0, 1.6, true)
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_BOSS_AWAKEN)
		player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0.0, 1.0, 0.0), Color(0.95, 0.15, 0.25), 2.4)
	player.fx_light_pulse(player.global_position + Vector3(0.0, 1.2, 0.0), Color(0.95, 0.15, 0.25), 1.5, 0.25)
	_play_player_combat_clip("awaken_roar", "guard_sway", 0.56)
	player.cam_big_spell_timer = 1.6
	return true

func trigger_smart_art() -> bool:
	if player == null or player.is_defeated: return false
	if player.mana >= MANA_SEGMENT_3:
		return trigger_eclipse_awakening()
	if player.mana >= MANA_SEGMENT_2:
		return trigger_resonance_cleave()
	spend_mana(RESONANCE_CLEAVE_COST)
	return false

# V9 Wave 3: Air Meteor Dive Slam. The hero's own physics tick owns the plunge;
# this entry point validates the launch, plays the signature clip and hands the
# landing to the impact resolver below. Returns false when grounded, already
# slamming, reeling from a hit or simply too low to dive.
func trigger_air_slam() -> bool:
	if player == null or player.is_defeated:
		return false
	if player.air_slam_active:
		return false
	if player.state == PlayerController.MoveState.HITSTUN:
		return false
	if player.is_on_floor():
		return false
	if player.global_position.y < AIR_SLAM_MIN_HEIGHT:
		return false
	if not player.begin_air_slam():
		return false
	habit_air_count += 1
	_play_player_combat_clip("air_slam", "slash_down", 0.48)
	if result_state.is_empty():
		last_combat_action = "METEOR DIVE!!"
	return true

# Landing payload: a 5.5 m shockwave at 1.55x the overhead's damage and +55
# posture, which also shatters a live guard, pays 12 ink and reads as a slam.
func resolve_air_slam_impact(world_pos: Vector3) -> void:
	if player == null:
		return
	player.air_slam_active = false
	if player.active_anim_player != null and player.active_anim_player.has_animation("air_slam"):
		var slam_at: float = _contact_time(player.custom_model_root, "air_slam")
		ContactSync.strike(player.active_anim_player, "air_slam", slam_at)
		_log_contact("player", player.active_anim_player, "air_slam", slam_at)
	var strike_dmg: float = 130.0
	if player.data_store and player.data_store.move_slots.has("Slot_2_Down"):
		strike_dmg = float((player.data_store.move_slots["Slot_2_Down"] as Dictionary).get("dmg", 130.0))
	_note_move(FighterStats.Move.SLAM)
	var dmg: float = strike_dmg * FighterStats.power(player.stats) * player.physical_strength * AIR_SLAM_DAMAGE_MULT * tune("player_damage_mult", 1.0)
	var hit_any: bool = false
	for t in target_stats.keys():
		if not is_instance_valid(t) or not (t is Node3D):
			continue
		var td := t as Node3D
		if td.global_position.distance_to(world_pos) > AIR_SLAM_RADIUS:
			continue
		if int((target_stats[td] as Dictionary).get("ai_state", AIState.IDLE)) == AIState.DEAD:
			continue
		var shove: Vector3 = td.global_position - world_pos
		shove.y = 0.0
		if shove.length_squared() < 0.01:
			shove = Vector3.FORWARD
		shove = shove.normalized() * 7.0 + Vector3(0.0, 4.5, 0.0)
		apply_damage(td, dmg, AIR_SLAM_POSTURE, shove, true, "AIR_SLAM")
		hit_any = true
	_grant_mana(AIR_SLAM_MANA_GAIN)
	if hit_any:
		duel_air_slams += 1
		# Air-heavy player: the rival stops waiting and gap-closes the landing.
		if tune_bool("ai_habit_adapt_enabled", true) and _habit_dominant() == "AIR":
			var air_td: Node3D = primary_rival()
			if air_td != null and target_stats.has(air_td):
				var air_s: Dictionary = target_stats[air_td]
				if int(air_s.get("ai_state", AIState.IDLE)) != AIState.DEAD:
					air_s["gap_cd"] = 0.0
	if result_state.is_empty():
		last_combat_action = "METEOR SLAM!!"
	if player.dash_vfx:
		player.dash_vfx.play_sfx("rubble")
		if player.dash_vfx.has_method("shatter_pillars_in_radius"):
			player.dash_vfx.call("shatter_pillars_in_radius", world_pos, AIR_SLAM_RADIUS - 0.5)
		if player.dash_vfx.has_method("spawn_meteor_impact"):
			player.dash_vfx.call("spawn_meteor_impact", world_pos)
	if hit_any and tune_bool("vfx_hitstop_shake", true):
		player.trigger_hitstop(0.075, 0.85)

# 60 Hz backstop for the landing: the hero's own tick resolves first, but a
# paused/harnessed hero must never be able to park mid-plunge.
func _tick_air_slam() -> void:
	if player == null or not player.air_slam_active:
		return
	if player.is_on_floor() or player.global_position.y <= AIR_SLAM_LAND_HEIGHT:
		resolve_air_slam_impact(player.global_position)

func _setup_damage_numbers() -> void:
	dmg_numbers.clear()
	for i in range(12):
		dmg_numbers.append({"pos": Vector3.ZERO, "timer": 0.0, "text": "", "col": Color.WHITE, "crit": false, "rise": 0.0})

func _pop_damage_number(world_pos: Vector3, amount: float, col: Color = Color(1.0, 0.9, 0.45), crit: bool = false) -> void:
	if not tune_bool("show_damage_numbers", true): return
	for d in dmg_numbers:
		if d["timer"] <= 0.0:
			d["pos"] = world_pos + Vector3(randf_range(-0.45, 0.45), 1.5, randf_range(-0.45, 0.45))
			d["timer"] = 0.85
			d["text"] = ("%d!" % int(round(amount))) if crit else str(int(round(amount)))
			d["col"] = col
			d["crit"] = crit
			d["rise"] = 0.0
			return

func _bump_combo() -> void:
	combo_hits += 1
	combo_timer = tune("combo_grace", 1.4)
	duel_best_combo = maxi(duel_best_combo, combo_hits)

func _start_slowmo() -> void:
	_end_ink_cut()
	var dur := tune("ko_slowmo_time", 0.55)
	if dur <= 0.0: return
	time_arbiter.request(TimePriority.KO, tune("ko_slowmo_scale", 0.28), dur * 1000.0)

func _maintain_slowmo() -> void:
	var now: int = Time.get_ticks_msec()
	var real_ms: float = float(now - _arbiter_last_ms) if _arbiter_last_ms > 0 else 0.0
	_arbiter_last_ms = now
	if player and player.p5_camera_override:
		force_time_scale_normal()
		return
	_tick_time_scale(real_ms)

func _tick_time_scale(real_ms: float) -> void:
	var ink_was_active: bool = is_ink_cut_active()
	_parry_chain_ms = maxf(0.0, _parry_chain_ms - real_ms)
	_ink_cooldown_ms = maxf(0.0, _ink_cooldown_ms - real_ms)
	_ink_popup_ms = maxf(0.0, _ink_popup_ms - real_ms)
	_ink_remaining_ms = maxf(0.0, _ink_remaining_ms - real_ms)
	time_arbiter.base_scale = clampf(tune("test_time_scale", 1.0), 0.1, 1.0)
	time_arbiter.tick(real_ms)
	if ink_was_active and not is_ink_cut_active():
		_release_ink_audio(true)

# Pause, focus loss, mode switch and teardown all funnel through here.
func force_time_scale_normal() -> void:
	_release_ink_audio(false)
	_ink_remaining_ms = 0.0
	_ink_popup_ms = 0.0
	time_arbiter.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		force_time_scale_normal()

func _exit_tree() -> void:
	force_time_scale_normal()

func _register_parry(is_heavy: bool) -> void:
	var chained: bool = _parry_chain_ms > 0.0
	_parry_chain_ms = INK_CUT_CHAIN_MS
	if is_heavy or chained:
		start_ink_cut()

func start_ink_cut() -> bool:
	if is_ink_cut_active() or _ink_cooldown_ms > 0.0 or result_state != "":
		return false
	clear_input_buffer()
	_ink_window_ms = tune("ink_cut_duration_ms", INK_CUT_MS)
	_ink_remaining_ms = _ink_window_ms
	_ink_cooldown_ms = INK_CUT_COOLDOWN_MS
	_ink_popup_ms = 0.0
	time_arbiter.request(TimePriority.INK_CUT, INK_CUT_SCALE, _ink_window_ms)
	if player != null:
		player.moment("ink_cut")
	if player and player.dash_vfx:
		player.dash_vfx.begin_ink_duck()
	return true

func _release_ink_audio(completed: bool) -> void:
	if player and is_instance_valid(player) and is_instance_valid(player.dash_vfx) and player.dash_vfx.ink_duck_active:
		player.dash_vfx.end_ink_duck(completed)

func is_ink_cut_active() -> bool:
	return _ink_remaining_ms > 0.0

func _end_ink_cut() -> void:
	_release_ink_audio(false)
	_ink_remaining_ms = 0.0
	time_arbiter.release(TimePriority.INK_CUT)

func abort_ink_cut(reason: String = "") -> void:
	_ink_popup_ms = 0.0
	_end_ink_cut()
	if reason == "pause" or reason == "mode_switch":
		force_time_scale_normal()

func get_ink_cut_state() -> Dictionary:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var active: bool = is_ink_cut_active()
	return {
		"active": active,
		"phase_a": active and _ink_window_ms - _ink_remaining_ms < INK_CUT_PHASE_A_MS,
		"capture_armed": active,
		"guide_visible_ms": _ink_remaining_ms,
		"guide_origin_x": vp.x * 0.62,
		"guide_origin_y": vp.y * 0.45,
		"guide_length_px": vp.y * 0.4,
		"guide_angle_rad": INK_CUT_GUIDE_ANGLE,
		"last_popup_timer": _ink_popup_ms / 1000.0,
		"grade": _ink_grade,
		"deflected": _ink_deflected,
	}

# A stroke ALONG the guide cuts; a stroke ACROSS it deflects. A straight stroke
# close to either axis is CLEAN and hits harder than a GRAZE.
func submit_ink_cut_stroke(start_pt: Vector2, end_pt: Vector2, chord_ratio: float, _max_perp_px: float = 0.0, _down_visible_ms: float = 0.0) -> void:
	var stroke: Vector2 = end_pt - start_pt
	if not is_ink_cut_active() or stroke.length() < INK_CUT_MIN_STROKE_PX:
		return
	var align: float = absf(stroke.normalized().dot(Vector2.from_angle(INK_CUT_GUIDE_ANGLE)))
	var clean: bool = chord_ratio >= 0.85 and (align >= 0.9 or align <= 0.35)
	_ink_deflected = align < 0.5
	_ink_grade = "CLEAN" if clean else "GRAZE"
	_ink_popup_ms = INK_CUT_POPUP_MS
	_end_ink_cut()
	var rival: Node3D = primary_rival()
	if rival != null:
		if player and player.dash_vfx:
			player.dash_vfx.flash_impact_word("BREAK!", rival.global_position + Vector3(0.0, 1.4, 0.0))
		var mult: float = 1.0 if clean else 0.5
		apply_damage(rival, INK_CUT_DAMAGE * mult, INK_CUT_POSTURE * mult, Vector3.ZERO, true)
	# After the damage, so the hit's own thud cannot cut the crack off.
	if player and player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_INK_CUT_CRACK)
	last_combat_action = "INK DEFLECT!!" if _ink_deflected else "INK CUT!!"

func queue_buffered_action(act_type: String, vec: Vector2 = Vector2.ZERO, more: Vector2 = Vector2.ZERO) -> void:
	if input_buffer_timer > 0.0 and int(BUFFER_LADDER.get(act_type, 0)) < int(BUFFER_LADDER.get(buffered_action_type, 0)):
		AtkTrace.say("dropped", AtkTrace.acting, "stunned, and a %s already waits" % buffered_action_type)
		return
	if AtkTrace.on and act_type != "DASH":
		if input_buffer_timer > 0.0:
			AtkTrace.say("dropped", _buffer_no, "stunned, a newer press took its place")
		_buffer_no = AtkTrace.acting
		AtkTrace.say("buffer", _buffer_no, "stunned for %.2f s more" % player.hitstun_timer)
	buffered_action_type = act_type
	buffered_action_vec = vec
	buffered_action_more = more
	input_buffer_timer = tune("buffer_window_ms", 240.0) / 1000.0
	last_combat_action = "BUFFERED: " + act_type

func clear_input_buffer() -> void:
	buffered_action_type = ""
	input_buffer_timer = 0.0

# 60 Hz. The window stands still in hitstop and in an Ink Cut, and runs only while the fighter is stunned.
func _tick_input_buffer(delta: float) -> void:
	if input_buffer_timer <= 0.0 or player.hitstop_timer > 0.0 or is_ink_cut_active():
		return
	if player.is_defeated or not result_state.is_empty():
		clear_input_buffer()
		return
	if player.state == PlayerController.MoveState.HITSTUN:
		input_buffer_timer -= delta
		if AtkTrace.on and input_buffer_timer <= 0.0:
			AtkTrace.say("dropped", _buffer_no, "still stunned when the buffer ran out")
		return
	AtkTrace.acting = _buffer_no
	var act: String = buffered_action_type
	var vec: Vector2 = buffered_action_vec
	var more: Vector2 = buffered_action_more
	clear_input_buffer()
	match act:
		"TAP": trigger_tap_attack()
		"SWIPE": trigger_fast_swipe(vec, more.x)
		"FEINT": trigger_feint_break(vec, more)
		"DASH": player.trigger_dash(Vector3(vec.x, 0.0, vec.y))

func handle_build_tap(screen_pos: Vector2) -> void:
	if not player or not player.camera or not player.dash_vfx: return
	var ray_origin := player.camera.project_ray_origin(screen_pos)
	var ray_dir := player.camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.01: return
	var t := (0.5 - ray_origin.y) / ray_dir.y
	if t <= 0.0 or t > 85.0: return
	var hit_pt := ray_origin + ray_dir * t
	if delete_mode_active:
		if player.dash_vfx.remove_nearest_block(hit_pt, 5.0):
			last_combat_action = "DELETED BLOCK"
	else:
		player.dash_vfx.spawn_arena_block(selected_block_kind, hit_pt, build_rot_deg, true)
		last_combat_action = "PLACED: " + selected_block_kind
	if player.data_store:
		player.data_store.placed_blocks = player.dash_vfx.serialize_user_blocks()

# The way of an orb as one drawn stroke: it crosses the ring in nine frames and left nothing to see. Looks only.
func stroke_behind(orb: MeshInstance3D, col: Color, wide: float = 1.0) -> void:
	spell_stroke_at = (spell_stroke_at + 1) % spell_strokes.size()
	var s: Dictionary = spell_strokes[spell_stroke_at]
	s["orb"] = orb
	(s["node"] as DashBrush).begin(orb.global_position, col, true, clampf(wide * 2.0, 1.2, 4.0))

func _tick_spell_strokes(delta: float) -> void:
	for s in spell_strokes:
		var orb: MeshInstance3D = s["orb"]
		if orb != null:
			(s["node"] as DashBrush).follow(delta, orb.visible, orb.global_position)
			if not (s["node"] as DashBrush).visible:
				s["orb"] = null

func _setup_projectile_pool() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.3
	sphere.height = 0.6
	sphere.radial_segments = 16
	sphere.rings = 8
	for i in range(6):
		var mi := MeshInstance3D.new()
		mi.mesh = sphere
		mi.top_level = true
		mi.visible = false
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://cel_fx.gdshader")
		mi.material_override = mat
		mi.add_to_group("fx_mesh")
		add_child(mi)
		projectiles.append({"mesh": mi, "mat": mat, "vel": Vector3.ZERO, "timer": 0.0, "dmg": 150.0, "posture": 60.0})
	for i in range(2): # in the tree from the start: the shader warm-up only knows what is there
		var stroke := DashBrush.new()
		add_child(stroke)
		spell_strokes.append({"node": stroke, "orb": null})

func _update_dot_positions() -> void:
	if touch == null:
		return
	left_dot_pos = touch.centre("weave")
	right_dot_pos = touch.centre("atk")
	left_dot_collapsed_r = touch.drawn("weave")
	right_dot_collapsed_r = touch.drawn("atk")
	left_dot_expanded_r = left_dot_collapsed_r + WEAVE_OPENS_BY
	right_dot_expanded_r = right_dot_collapsed_r + ATK_OPENS_BY

func _find_mesh_instance(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D: return n as MeshInstance3D
	for c in n.get_children():
		var r := _find_mesh_instance(c)
		if r: return r
	return null

func _attach_dummy_weapon(td: Node3D) -> Node3D:
	var existing_boss := td.get_node_or_null("BossVeilModel")
	if existing_boss: return existing_boss as Node3D
	var boss_node: Node3D = null
	var b_path := "res://models/boss_veil.glb"
	if player != null:
		b_path = _rival_path(b_path)
	if ResourceLoader.exists(b_path):
		var res = ResourceLoader.load(b_path)
		if res is PackedScene: boss_node = res.instantiate() as Node3D
	if boss_node:
		boss_node.name = "BossVeilModel"
		boss_node.position = Vector3(0, -1.0, 0)
		# Seating a Boss Rush stage compares this tag, so a re-seat only rebuilds
		# the silhouette when the stage actually changed its GLB.
		boss_node.set_meta("v10_model_path", b_path)
		# Material overrides BEFORE add_child: a GLB surface with no material makes the
		# renderer log "Parameter material is null" for a frame otherwise.
		if player:
			_dress_rival(boss_node)
		td.add_child(boss_node)
		var orig_mi := _find_mesh_instance(td)
		if orig_mi and orig_mi.get_parent() == td:
			orig_mi.visible = false
		if player:
			var boss_slots := {"Slot_HeadMask_": "VEIL", "Slot_VeilCloak_": "VEIL", "Slot_UpperGarb_": "VEIL", "Slot_LowerSkirt_": "VEIL", "Slot_Weapon_": "VEIL"}
			player._set_slot_visibility_recursive(boss_node, boss_slots)
		var ap := player._find_anim_player(boss_node) if player else null
		if ap and ap.has_animation("idle"):
			ap.play("idle")
		return boss_node

	var existing := td.get_node_or_null("DummyWeaponPivot")
	if existing: return existing as Node3D
	var wp := Node3D.new()
	wp.name = "DummyWeaponPivot"
	wp.position = Vector3(0.55, 0.4, -0.2)
	td.add_child(wp)
	return wp

func _init_targets() -> void:
	target_stats.clear()
	for t in get_tree().get_nodes_in_group("lock_on_targets"):
		if t is Node3D:
			var td := t as Node3D
			var mi := _find_mesh_instance(td)
			var dmat := StandardMaterial3D.new()
			dmat.albedo_color = Color(0.22, 0.24, 0.30)
			dmat.roughness = 0.8
			if mi:
				mi.material_override = dmat
			var wp := _attach_dummy_weapon(td)
			var anim: AnimationPlayer = null
			if wp and player:
				anim = player._find_anim_player(wp)
				player.VrmFighter.set_loops(anim)
				if anim and anim.has_animation("idle"):
					anim.play("idle")
			target_stats[td] = {
				"hp": 1500.0, "max_hp": 1500.0,
				"posture": 0.0, "max_posture": 300.0,
				"hit_flash": 0.0, "ai_state": AIState.IDLE,
				"state_timer": 1.0, "whiff_timer": 0.0,
				"combo_left": 0, "strike_hit_done": false,
				"vel": Vector3.ZERO, "home_pos": td.global_position,
				"mat": dmat, "weapon": wp, "anim": anim,
				"boss_name": "LADY OF THE GILDED VEIL",
				# V6 Task 3 boss state
				"boss_phase": 1, "telegraph_kind": "NONE", "stagger_immunity": 0.0,
				"archetype": "INK_DUELIST", "archetype_speed": 1.0,
				"archetype_telegraph": 1.0, "archetype_combo": 3,
				"phase2_attack": "THRUST", "telegraph_seq": 0, "story_override": false,
				# V9 Wave 2 rival-duelist state (guard, string, dash, evade, feint).
				"guard_timer": 0.0, "combo_step": 0, "gap_cd": 0.0,
				"evade_cd": 0.0, "feint_cd": 0.0, "feint_pending": false,
				"feint_done": true, "threat_tier": 1
			}
	# Boot ends with the single-boss invariant applied, exactly like region travel.
	enforce_single_active_rival()

# The single-active-boss invariant. Called from _init_targets() (boot),
# apply_region_boss_profile() (region travel + boss rush) and the sandbox toggle,
# so those three paths can never disagree about how many rivals are alive.
func enforce_single_active_rival() -> Node3D:
	var primary: Node3D = null
	if player and player.is_locked_on and is_instance_valid(player.lock_target) and target_stats.has(player.lock_target):
		primary = player.lock_target
	else:
		for t in target_stats.keys():
			if is_instance_valid(t) and t is Node3D:
				primary = t as Node3D
				break
	if primary == null:
		return null
	for t in target_stats.keys():
		if not is_instance_valid(t) or not (t is Node3D) or t == primary:
			continue
		var extra := t as Node3D
		_park_rival(extra, target_stats[extra])
		target_stats.erase(extra)
	return primary

func _park_rival(td: Node3D, s: Dictionary) -> void:
	if parked_rivals.has(td):
		return
	parked_rivals[td] = {"stats": s, "layer": td.collision_layer, "mask": td.collision_mask}
	td.visible = false
	td.remove_from_group("lock_on_targets")
	td.collision_layer = 0
	td.collision_mask = 0

# The "multi-enemy sandbox button" exception, in one call: true wakes every
# parked dummy with the stats it went to sleep with, false re-parks all but the
# primary rival. Returns the number of live rivals.
func set_multi_enemy_sandbox(enabled: bool) -> int:
	if enabled:
		for t in parked_rivals.keys():
			var entry: Dictionary = parked_rivals[t]
			parked_rivals.erase(t)
			if not is_instance_valid(t) or not (t is Node3D):
				continue
			var td := t as Node3D
			target_stats[td] = entry.get("stats", {})
			td.visible = true
			td.add_to_group("lock_on_targets")
			td.collision_layer = int(entry.get("layer", 1))
			td.collision_mask = int(entry.get("mask", 1))
	else:
		enforce_single_active_rival()
	return target_stats.size()

# =============================================================================
#  V6 Task 3: regional boss identity, 50% phase 2, stagger finishers
#  Every knob below is either a TUNING_SPEC/TUNING_BOOLS entry or a constant;
#  nothing here runs on the render tick.
# =============================================================================
func boss_profile_for_region(region_idx: int) -> Dictionary:
	var key: int = clampi(region_idx, 0, 2)
	if BOSS_PROFILES.has(key):
		return BOSS_PROFILES[key]
	return BOSS_PROFILES[0]

func region_archetype_for(region_idx: int) -> String:
	return str(boss_profile_for_region(region_idx).get("archetype", "INK_DUELIST"))

# Called by DevStudio._apply_region(): the arena and the rival hosting it change
# in the same beat, and the boss always re-enters in phase 1 with a clean guard.
func apply_region_boss_profile(region_idx: int) -> String:
	var prof := boss_profile_for_region(region_idx)
	region_archetype = str(prof.get("archetype", "INK_DUELIST"))
	boss_phase = 1
	_reset_duel_metrics()
	# One regional boss before one regional name: a tram can never leave a second
	# rival standing beside the new guardian.
	enforce_single_active_rival()
	# V10 Wave 3.5: Boss Rush stage 0/1/2 seats veil / oni / apex. Region travel
	# outside a rush resolves stage 0, i.e. the authored veil guardian.
	var stage_model_path: String = resolve_rival_model_path(_boss_rush_stage_index())
	for t in target_stats.keys():
		if not is_instance_valid(t) or not (t is Node3D):
			continue
		var s: Dictionary = target_stats[t]
		_seat_rival_model(t, s, stage_model_path)
		s["archetype"] = region_archetype
		s["archetype_speed"] = float(prof.get("speed", 1.0))
		s["archetype_telegraph"] = float(prof.get("telegraph", 1.0))
		s["archetype_combo"] = int(prof.get("combo", 3))
		s["phase2_attack"] = str(prof.get("phase2_attack", "THRUST"))
		# A story choice owns its name/scale/slots; the archetype only owns cadence.
		if not bool(s.get("story_override", false)):
			s["boss_name"] = str(prof.get("name", "RIVAL"))
		s["boss_phase"] = 1
		s["posture"] = 0.0
		s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
		s["stagger_immunity"] = 0.0
		s["telegraph_seq"] = 0
		s["combo_left"] = 0
		_reset_rival_string_state(s)
		if int(s.get("ai_state", AIState.IDLE)) not in [AIState.DEAD, AIState.RAGDOLL_KO]:
			s["ai_state"] = AIState.IDLE
		# hp is deliberately untouched: taking a shortcut mid-duel never heals.
	return region_archetype

# --- V7 Task 1: authored story-choice rival duels ----------------------------
# True while the duel's rival carries the JSON story override, so the HUD can
# badge story encounters differently from generic regional guardians.
# A Boss Rush stage is the regional guardian, not an authored story choice: drop
# the story name/scale lock so apply_region_boss_profile() can stamp the stage's
# own region on it. The authored identity returns on the next spawn_story_rival().
func clear_story_override() -> void:
	for t in target_stats.keys():
		if is_instance_valid(t) and t is Node3D:
			(target_stats[t] as Dictionary)["story_override"] = false

func is_story_rival_duel() -> bool:
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return false
	return bool((target_stats[td] as Dictionary).get("story_override", false))

# --- V6 Task 6: duel metrics -------------------------------------------------
# Only a live duel ticks: no result card, no defeat, no hitstop freeze, and a
# rival that is not already dead.
func _tick_duel_metrics(delta: float) -> void:
	if not player or result_state != "" or player.is_defeated or player.hitstop_timer > 0.0:
		return
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return
	if int((target_stats[td] as Dictionary).get("ai_state", AIState.IDLE)) == AIState.DEAD:
		return
	duel_elapsed += delta

func _reset_duel_metrics() -> void:
	duel_elapsed = 0.0
	duel_damage_taken = 0.0
	duel_parries_landed = 0
	duel_stagger_finishers = 0
	# V9 Wave 1: a fresh duel never inherits a read, a glint, a tap combo, an
	# Eclipse window or feint-break debt.
	ai_spam_read = 0.0
	ai_counter_glint_timer = 0.0
	ai_pending_punish = ""
	ai_last_mash_ms = -10000
	tap_combo_step = 0
	tap_combo_last_ms = -10000
	flow_chain_timer = 0.0
	feint_bonus_pending = false
	duel_feint_breaks = 0
	mana_dry_timer = 0.0
	eclipse_awakening_timer = 0.0
	# V8 Task 4: a fresh duel never inherits pursuits or a live damage window.
	duel_vanish_pursuits = 0
	pursuit_bonus_timer = 0.0
	pursuit_banner_timer = 0.0
	duel_perfect_dodges = 0
	perfect_dodge_banner_timer = 0.0
	last_victory_summary = {}
	# V10 Wave 3.5: a fresh duel is phase 1 with no habits and no style debt.
	rival_phase = 1
	rival_phase_armor_timer = 0.0
	habit_tap_count = 0
	habit_swipe_count = 0
	habit_feint_count = 0
	habit_air_count = 0
	duel_air_slams = 0
	duel_void_finishers = 0
	duel_flow_chains = 0
	duel_hits_taken = 0
	duel_best_combo = 0

# Pure and deterministic: same metrics always give the same rank. Speed, clean
# HP and style (parries + finishers) pay; a slow or bloody duel falls to B/C.
func compute_duel_rank() -> Dictionary:
	var elapsed: float = maxf(0.0, duel_elapsed)
	var taken: float = maxf(0.0, duel_damage_taken)
	var parries: int = maxi(0, duel_parries_landed)
	var finishers: int = maxi(0, duel_stagger_finishers)
	var pursuits: int = maxi(0, duel_vanish_pursuits)
	var dodges: int = maxi(0, duel_perfect_dodges)
	var score: int = 1000 + parries * 90 + finishers * 140 + pursuits * 50 + dodges * 60 - int(round(elapsed * 20.0)) - int(round(taken * 2.0))
	score = clampi(score, 0, 1600)
	var rank: String = "C"
	for band in DUEL_RANK_BANDS:
		if score >= int(band[1]):
			rank = str(band[0])
			break
	return {
		"rank": rank, "score": score, "elapsed": elapsed,
		"damage_taken": taken, "parries": parries, "finishers": finishers,
		"vanish_pursuits": pursuits,
		"perfect_dodges": dodges,
	}

func _phase_speed(s: Dictionary) -> float:
	var slow: float = magic.slow_factor(s) if magic != null else 1.0
	if int(s.get("boss_phase", 1)) < 2:
		return slow
	if not tune_bool("boss_phase2_enabled", true):
		return slow
	return clampf(tune("boss_phase2_speed_mult", 1.22), 1.0, 1.6) * slow

# One number drives wind-up AND recovery, so phase 2 never shortens only one
# half of the cadence and turns the rival into an unreadable machine gun.
func _boss_cadence(s: Dictionary) -> float:
	var prof_speed: float = maxf(0.5, float(s.get("archetype_speed", 1.0)))
	var cadence: float = _phase_speed(s) * prof_speed
	# The Eclipse pays the player with a 1.22x rival cadence for its 8 s window.
	if eclipse_awakening_timer > 0.0:
		cadence *= ECLIPSE_CADENCE_MULT
	return maxf(0.35, cadence)

# The five-fight run's level: how long his warnings and his pauses are (never saved, unlike ai_telegraph_time).
var run_warn: float = 1.0
var run_pause: float = 1.0

func _telegraph_duration(s: Dictionary) -> float:
	var mult: float = maxf(0.5, float(s.get("archetype_telegraph", 1.0)))
	return maxf(0.18, ai_telegraph_time * run_warn * mult * lerpf(1.0, _rival_num(s, "wind_heavy_f", 10.0), 0.6) / _boss_cadence(s))

func _attack_cooldown_for(s: Dictionary) -> float:
	var st: Dictionary = s.get("stats", {})
	return maxf(0.25, ai_attack_cooldown * run_pause * (FighterStats.string_s(st) / 1.25 if not st.is_empty() else 1.0) / _boss_cadence(s))

func _begin_telegraph(s: Dictionary, td: Node3D) -> void:
	s["telegraph_seq"] = int(s.get("telegraph_seq", 0)) + 1
	var kind := BOSS_TELEGRAPH_PARRIABLE
	# Region 2's guardian lands its crimson slam on every second wind-up once
	# phase 2 is live. Regions 0/1 stay readable and parriable all fight long.
	var slam_ready: bool = int(s.get("boss_phase", 1)) >= 2 and str(s.get("phase2_attack", "")) == "SLAM"
	if slam_ready and int(s["telegraph_seq"]) % 2 == 0:
		kind = BOSS_TELEGRAPH_UNBLOCKABLE
	# V9 Wave 2 strings: the last hit of a tier-2+ string is the unblockable
	# finisher, and a non-finisher wind-up can cancel into a Rival Feint.
	var tier: int = _rival_threat_tier(s)
	s["threat_tier"] = tier
	if ai_mode == AIMode.ADAPTIVE_RIVAL:
		s["combo_step"] = int(s.get("combo_step", 0)) + 1
		if int(s.get("combo_left", 0)) <= 1 and tier >= 2 and int(s["telegraph_seq"]) % 2 == 0:
			kind = BOSS_TELEGRAPH_UNBLOCKABLE
		var can_feint: bool = float(s.get("feint_cd", 0.0)) <= 0.0 and int(s.get("combo_left", 0)) >= 2 and int(s["telegraph_seq"]) % RIVAL_FEINT_EVERY == 0
		s["feint_pending"] = can_feint
		s["feint_done"] = false
		if can_feint:
			s["feint_cd"] = RIVAL_FEINT_COOLDOWN
	else:
		s["feint_pending"] = false
		s["feint_done"] = true
	s["ai_state"] = AIState.TELEGRAPH
	s["state_timer"] = _telegraph_duration(s)
	s["telegraph_kind"] = kind
	s["strike_hit_done"] = false
	var swing_clips: Array[String] = ["slash_side", "slash_up", "slash_down"]
	_rival_windup(s, KICK if _kicks_now(s, kind) else swing_clips[(int(s["telegraph_seq"]) - 1) % swing_clips.size()], float(s["state_timer"]))
	if player and player.dash_vfx:
		var cue: Color = BOSS_TELEGRAPH_PARRIABLE_COL if kind == BOSS_TELEGRAPH_PARRIABLE else BOSS_TELEGRAPH_UNBLOCKABLE_COL
		if kind == BOSS_TELEGRAPH_UNBLOCKABLE:
			player.dash_vfx.play_sfx(DashVFX.SFX_UNBLOCKABLE_WARN)
		player.dash_vfx.spawn_step_sigil(td.global_position + Vector3(0.0, 0.9, 0.0), cue, 1.6)

# Every so many of his blows is a kick into the ribs (switch "new_hits"): never the one that cannot be parried, never one that turns out to be a feint.
const KICK: String = "kick"

func _kicks_now(s: Dictionary, kind: String) -> bool:
	var every: int = int(tune("rival_kick_every", 4.0))
	var ap: Variant = s.get("anim", null)
	if every <= 0 or not FaceHits.on(player) or kind != BOSS_TELEGRAPH_PARRIABLE or bool(s.get("feint_pending", false)) or not is_instance_valid(ap) or not (ap as AnimationPlayer).has_animation(KICK):
		return false
	s["blows"] = int(s.get("blows", 0)) + 1
	return int(s["blows"]) % every == 0

func _kicked(s: Dictionary) -> bool:
	return not contact_log.is_empty() and str((contact_log[-1] as Dictionary)["who"]) == "rival" and _limb_of(s.get("anim", null), str((contact_log[-1] as Dictionary)["clip"])).begins_with("Foot")

# The foot finds his ribs as a fist finds a face.
func _foot_on_player(td: Node3D, clip: String) -> void:
	if player.fpp_view_active:
		return
	for body in _rival_model_root(td).find_children("TargetBody", "SkeletonModifier3D", true, false):
		body.aim_fist(player, clip)
		body.fist_landed()

# The rival's warning time is his wind-up: its drawings are spread over it, and the contact drawing goes up on the tick his
# blow reaches (or misses) the player.
func _rival_windup(s: Dictionary, clip: String, wind: float) -> void:
	s["swing_clip"] = clip
	s["swing_wind"] = maxf(0.05, wind)
	s["swing_t"] = 0.0
	_pose_rival_swing(s, 0.0)

func _pose_rival_swing(s: Dictionary, delta: float) -> void:
	var clip: String = str(s.get("swing_clip", ""))
	var ap: Variant = s.get("anim", null)
	if clip == "" or not is_instance_valid(ap) or not (ap is AnimationPlayer):
		return
	s["swing_t"] = float(s["swing_t"]) + delta
	ContactSync.pose(ap, clip, s["swing_t"], s["swing_wind"], _contact_time(s.get("weapon", null), clip))

func _rival_contact(td: Node3D, s: Dictionary) -> void:
	var clip: String = str(s.get("swing_clip", ""))
	var ap: Variant = s.get("anim", null)
	s["swing_clip"] = ""
	if clip != "" and is_instance_valid(ap) and ap is AnimationPlayer:
		ContactSync.strike(ap, clip, _contact_time(s.get("weapon", null), clip))
		_log_contact("rival", ap, clip, _contact_time(s.get("weapon", null), clip))
	if player and player.dash_vfx:
		var ahead: Vector3 = player.global_position - td.global_position
		ahead = Vector3(ahead.x, 0.0, ahead.z).normalized() if Vector2(ahead.x, ahead.z).length() > 0.05 else Vector3.FORWARD
		player.dash_vfx.spawn_slash_arc(td.global_position + Vector3(0, 1.1, 0) + ahead * 0.7, ahead, 25.0 * float(s["combo_left"]), Color(0.98, 0.18, 0.22))

func _awaken_phase_two(t: Node3D, s: Dictionary) -> void:
	s["boss_phase"] = 2
	s["telegraph_seq"] = 0
	s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
	s["state_timer"] = maxf(float(s.get("state_timer", 0.0)), 0.35)
	boss_phase = 2
	phase2_awakenings += 1
	if player != null:
		player.moment("boss_phase2")
	last_combat_action = "PHASE 2 — %s AWAKENS!" % str(s.get("boss_name", "RIVAL"))
	# Reuses the V5 impact slash + pooled cel smoke, so the cue respects the
	# active GPU tier budget and allocates nothing new.
	trigger_impact_slash(t.global_position + Vector3(0.0, 1.4, 0.0), 22.0, 1.25, true)
	if player:
		# Cinematic kick with zero hitstop: the awakening must not freeze the boss
		# mid-transition, only sell the weight of it.
		player.trigger_hitstop(0.0, 0.9)
		if player.dash_vfx:
			player.dash_vfx.play_sfx(DashVFX.SFX_BOSS_AWAKEN)
			player.dash_vfx.spawn_cel_smoke(t.global_position + Vector3(0.0, 1.0, 0.0), 6, Vector3.UP, 1.15)
	simulate_clash(true)

func _break_posture(s: Dictionary, message: String) -> void:
	if player != null:
		player.moment("guard_break")
	s["ai_state"] = AIState.STAGGERED
	s["state_timer"] = STAGGER_TIME
	s["posture"] = 0.0
	s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
	s["combo_left"] = 0
	s["guard_timer"] = 0.0
	s["combo_step"] = 0
	s["feint_pending"] = false
	s["feint_done"] = true
	s["aura_flexed"] = false
	last_combat_action = message
	if player and player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_STAGGER_BREAK)
	simulate_clash(true)

func _stagger_finisher_fx(t: Node3D) -> void:
	# Bonus damage rides the normal hit path; this only sells the beat.
	trigger_impact_slash(t.global_position + Vector3(0.0, 1.2, 0.0), -18.0, 1.4)
	if player:
		# Heavier stop + kick than a normal hit: the finisher lands like a door
		# closing, alongside the slash, the smoke and its own synth cue.
		player.trigger_hitstop(0.075, 1.0)
		if player.dash_vfx:
			player.dash_vfx.play_sfx(DashVFX.SFX_STAGGER_FINISHER)
			player.dash_vfx.spawn_cel_smoke(t.global_position + Vector3(0.0, 1.1, 0.0), 5, Vector3.UP, 1.25)
			player.dash_vfx.spawn_step_sigil(t.global_position + Vector3(0.0, 1.0, 0.0), Color(0.95, 0.82, 1.0), 2.0)

func current_boss_phase() -> int:
	var td := primary_rival()
	if td != null and target_stats.has(td):
		return int((target_stats[td] as Dictionary).get("boss_phase", boss_phase))
	return boss_phase

func current_region_archetype() -> String:
	return region_archetype

func current_telegraph_kind() -> String:
	var td := primary_rival()
	if td != null and target_stats.has(td):
		return str((target_stats[td] as Dictionary).get("telegraph_kind", BOSS_TELEGRAPH_NONE))
	return telegraph_kind

# The duelist the HUD lights up: the lock target when it is a real rival, else
# the first registered one. Same rule the physics tick uses, in one place.
func primary_rival() -> Node3D:
	if player and player.is_locked_on and is_instance_valid(player.lock_target) and target_stats.has(player.lock_target):
		return player.lock_target
	if not target_stats.is_empty():
		return target_stats.keys()[0] as Node3D
	return null

# Rivals still in the fight: feeds the hybrid camera and the edge threat markers.
func get_active_enemies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for t in target_stats.keys():
		if not is_instance_valid(t) or not (t is Node3D):
			continue
		var st: int = int((target_stats[t] as Dictionary).get("ai_state", AIState.IDLE))
		if st != AIState.DEAD and st != AIState.RAGDOLL_KO:
			out.append(t as Node3D)
	return out

func boss_display_name() -> String:
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return ""
	return str((target_stats[td] as Dictionary).get("boss_name", "RIVAL"))

func boss_hp_ratio() -> float:
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return 0.0
	var s: Dictionary = target_stats[td]
	return clampf(float(s["hp"]) / maxf(1.0, float(s["max_hp"])), 0.0, 1.0)

func boss_posture_ratio() -> float:
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return 0.0
	var s: Dictionary = target_stats[td]
	return clampf(float(s["posture"]) / maxf(1.0, float(s["max_posture"])), 0.0, 1.0)

func is_boss_staggered() -> bool:
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return false
	return int((target_stats[td] as Dictionary).get("ai_state", AIState.IDLE)) == AIState.STAGGERED

# --- V9 Wave 2 telemetry: HUD and tests read these, never target_stats ------
func is_rival_guarding() -> bool:
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return false
	return float((target_stats[td] as Dictionary).get("guard_timer", 0.0)) > 0.0

func get_rival_combo_step() -> int:
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return 0
	return maxi(0, int((target_stats[td] as Dictionary).get("combo_step", 0)))

func get_rival_ai_threat_tier() -> int:
	var td := primary_rival()
	if td == null or not target_stats.has(td):
		return 1
	return clampi(int((target_stats[td] as Dictionary).get("threat_tier", 1)), 1, RIVAL_THREAT_MAX)

# Boss Rush stage 1/2/3 (0/1/2 on DevStudio) -> threat tier 1/2/3, and a phase-2
# rival is always one step angrier. Read defensively: the harness scene may not
# carry a DevStudio at all.
func _boss_rush_stage_index() -> int:
	var host: Node = get_parent()
	if host == null:
		return 0
	var desk: Node = host.get_node_or_null("DevStudio")
	if desk == null:
		return 0
	var raw_stage: Variant = desk.get("boss_rush_stage")
	if typeof(raw_stage) == TYPE_INT or typeof(raw_stage) == TYPE_FLOAT:
		return clampi(int(raw_stage), 0, 2)
	return 0

func _rival_threat_tier(s: Dictionary) -> int:
	var tier: int = 1 + _boss_rush_stage_index()
	if int(s.get("boss_phase", 1)) >= 2:
		tier += 1
	return clampi(tier, 1, RIVAL_THREAT_MAX)

# A fresh duel, stage change or respawn never inherits a guard, a string, a
# dash charge or a feint in flight.
func _reset_rival_string_state(s: Dictionary) -> void:
	s["guard_timer"] = 0.0
	s["guard_shattered_timer"] = 0.0
	s["combo_step"] = 0
	s["gap_cd"] = 0.0
	s["evade_cd"] = 0.0
	s["feint_cd"] = 0.0
	s["feint_pending"] = false
	s["feint_done"] = true
	s["threat_tier"] = 1

# =============================================================================
#  V10 Wave 3.5: Boss Phase 2 Overdrive, habit-adaptive rival, duel style grade
#  Everything here reads the 60 Hz enemy tick. No new nodes, no draw calls: the
#  overdrive cue reuses the boss clip and the pooled glint ring.
# =============================================================================
func get_rival_phase() -> int:
	return rival_phase

# 1.18x gap-close speed once the rival is in overdrive, neutral before that.
func _rival_overdrive_speed() -> float:
	return RIVAL_OVERDRIVE_SPEED_MULT if rival_phase >= 2 else 1.0

# Shorter guard recovery and shorter mid-string sweeps while in overdrive.
func _rival_guard_clock(base_time: float) -> float:
	return base_time * (RIVAL_OVERDRIVE_GUARD_MULT if rival_phase >= 2 else 1.0)

func _habit_ratio(count: int, total: int) -> float:
	if total <= 0:
		return 0.0
	return float(count) / float(total)

func _habit_total() -> int:
	return maxi(0, habit_tap_count) + maxi(0, habit_swipe_count) + maxi(0, habit_feint_count) + maxi(0, habit_air_count)

# The rival's read of the player: BALANCED until 4 actions and one 45% share.
func get_player_habit_summary() -> Dictionary:
	var total: int = _habit_total()
	var tap_r: float = _habit_ratio(habit_tap_count, total)
	var swipe_r: float = _habit_ratio(habit_swipe_count, total)
	var feint_r: float = _habit_ratio(habit_feint_count, total)
	var air_r: float = _habit_ratio(habit_air_count, total)
	var dom: String = "BALANCED"
	if total >= HABIT_MIN_ACTIONS:
		var best: float = tap_r
		dom = "TAP"
		if swipe_r > best:
			best = swipe_r
			dom = "SWIPE"
		if feint_r > best:
			best = feint_r
			dom = "FEINT"
		if air_r > best:
			best = air_r
			dom = "AIR"
		if best < HABIT_DOMINANT_RATIO:
			dom = "BALANCED"
	return {"dominant": dom, "tap_ratio": tap_r, "feint_ratio": feint_r, "air_ratio": air_r}

func _habit_dominant() -> String:
	return str(get_player_habit_summary().get("dominant", "BALANCED"))

# One-shot 50% escalation, resolved on the physics tick instead of inside
# apply_damage(): a cut that both halves the bar and kills the rival can never
# roar from the grave, and the 0.45 s armor beat lands in the same place.
func _tick_rival_phase(td: Node3D, s: Dictionary, delta: float) -> void:
	if rival_phase_armor_timer > 0.0:
		rival_phase_armor_timer = maxf(0.0, rival_phase_armor_timer - delta)
	if rival_phase >= 2:
		return
	if ai_mode != AIMode.ADAPTIVE_RIVAL or free_roam_passive:
		return
	if not is_instance_valid(td) or float(s.get("max_hp", 1.0)) <= 0.0:
		return
	var st: int = int(s.get("ai_state", AIState.IDLE))
	if st == AIState.DEAD or st == AIState.RAGDOLL_KO:
		return
	if not tune_bool("boss_phase2_enabled", true):
		return
	if float(s.get("hp", 0.0)) > float(s["max_hp"]) * BOSS_PHASE2_HP_RATIO:
		return
	rival_phase = 2
	rival_phase_armor_timer = RIVAL_OVERDRIVE_ARMOR_TIME
	s["boss_phase"] = 2
	s["stagger_immunity"] = maxf(float(s.get("stagger_immunity", 0.0)), RIVAL_OVERDRIVE_ARMOR_TIME)
	boss_phase = 2
	if player != null:
		player.moment("boss_phase2")
	var ap = s.get("anim", null)
	if ap is AnimationPlayer:
		var ap_typed := ap as AnimationPlayer
		if ap_typed.has_animation("awaken_roar"):
			ap_typed.play("awaken_roar")
		elif ap_typed.has_animation("guard_sway"):
			ap_typed.play("guard_sway")
	if result_state.is_empty():
		last_combat_action = "BOSS PHASE II: ECLIPSE WRATH!!"
	if player and player.dash_vfx and player.dash_vfx.has_method("spawn_rival_glint_ring"):
		player.dash_vfx.call("spawn_rival_glint_ring", td.global_position, false)

# Delegates to the Dark Seinen grader in flame_p5_pvp.gd so the duel and the PvP
# result card can never disagree about what a rank means.
func get_duel_style_grade() -> Dictionary:
	return FlameP5PvPModule.compute_style_grade({
		"feint_breaks": maxi(0, duel_feint_breaks),
		"perfect_parries": maxi(0, duel_parries_landed),
		"air_slams": maxi(0, duel_air_slams),
		"void_finishers": maxi(0, duel_void_finishers),
		"flow_chains": maxi(0, duel_flow_chains),
		"max_combo": maxi(0, duel_best_combo),
		"hits_taken": maxi(0, duel_hits_taken),
	})

# Materials for a rival model: a converted VRM fighter brings its own palette, anything else
# gets the seinen look. Both run before the model enters the tree.
func _dress_rival(boss_node: Node3D) -> void:
	if player.VrmFighter.is_fighter(boss_node):
		boss_node.set_meta("vrm_owner", "rival") # own materials: never shares the hero's palette material
		var fit: float = player.VrmFighter.prepare(player, boss_node)
		boss_node.scale = Vector3.ONE * fit
		boss_node.rotation.y = player.VrmFighter.FACING_TURN
		player.VrmFighter.set_fists(boss_node)
	else:
		player._apply_seinen_shader_to_glb(boss_node)
		var outfit: String = player.VrmFighter.outfit_for(str(boss_node.get_meta("v10_model_path", "")), player.data_store, "vrm_rival_model", rival_slot_forced)
		if outfit != "":
			player._set_slot_visibility_recursive(boss_node, {"Slot_HeadMask_": outfit, "Slot_VeilCloak_": outfit, "Slot_UpperGarb_": outfit, "Slot_LowerSkirt_": outfit, "Slot_Weapon_": outfit})

# 3-boss roster: Boss Rush stage 0/1/2 -> veil / oni / apex. A missing GLB falls
# back to the veil silhouette instead of seating an invisible rival.
func resolve_rival_model_path(stage_index: int) -> String:
	var stage: int = clampi(stage_index, 0, 2)
	if stage == 1 and ResourceLoader.exists("res://models/boss_oni.glb"):
		return "res://models/boss_oni.glb"
	if stage == 2 and ResourceLoader.exists("res://models/boss_apex.glb"):
		return "res://models/boss_apex.glb"
	return "res://models/boss_veil.glb"

# Block U: whose fighter the rival wears. -1 = the profile's own pick (vrm_rival_model), else a PvP challenger's roster slot.
var rival_slot_forced: int = -1

func _rival_path(path: String) -> String:
	return player.VrmFighter.override_path(path, player.data_store, "vrm_rival_model", rival_slot_forced)

# The rival fights with the numbers of the fighter he wears; solo gives him `rival_hp_mult` times that fighter's health.
func rival_stat_slot() -> int:
	if player == null or player.data_store == null or not tune_bool("fighter_stats", true) or player.data_store.tuning_get("fighter_model", 0.0) < 0.5:
		return 0
	return rival_slot_forced if rival_slot_forced >= 0 else int(round(player.data_store.tuning_get("vrm_rival_model", 0.0)))

func _apply_rival_stats(s: Dictionary) -> void:
	var had: bool = not (s.get("stats", {}) as Dictionary).is_empty()
	var now: Dictionary = FighterStats.of(rival_stat_slot())
	s["stats"] = now
	if (now.is_empty() and not had) or bool(s.get("story_override", false)):
		return
	var share: float = clampf(float(s["hp"]) / maxf(1.0, float(s["max_hp"])), 0.0, 1.0)
	s["max_hp"] = float(now["health"]) * tune("rival_hp_mult", 1.5) if not now.is_empty() else 1500.0
	s["hp"] = float(s["max_hp"]) * share

const FighterTraits := preload("res://fighter_traits.gd")

func _trait_state(s: Dictionary) -> Dictionary:
	if not s.has("trait_state"):
		s["trait_state"] = FighterTraits.fresh()
	return s["trait_state"]

func _rival_trait(s: Dictionary, id: String) -> bool:
	return str((s.get("stats", {}) as Dictionary).get("trait", "")) == id

func _rival_num(s: Dictionary, key: String, ref: float) -> float:
	var st: Dictionary = s.get("stats", {})
	return float(st[key]) / ref if not st.is_empty() else 1.0

func seat_rival_slot(slot: int) -> void:
	rival_slot_forced = slot
	for t in target_stats.keys():
		if is_instance_valid(t) and t is Node3D:
			_seat_rival_model(t, target_stats[t], resolve_rival_model_path(_boss_rush_stage_index()))

# The name over the rival's bar; region travel writes the guardian's own again. Empty = leave it.
func name_rival(text: String) -> void:
	var td: Node3D = primary_rival()
	if td != null and text != "":
		(target_stats[td] as Dictionary)["boss_name"] = text

# Swaps the rival's silhouette in place and keeps the node name, so the story
# slot overrides and the HUD keep finding "BossVeilModel".
func _seat_rival_model(td: Node3D, s: Dictionary, model_path: String) -> void:
	if not is_instance_valid(td) or player == null:
		return
	if not ResourceLoader.exists(model_path):
		return
	model_path = _rival_path(model_path)
	_apply_rival_stats(s)
	var existing := td.get_node_or_null("BossVeilModel")
	if existing != null and str(existing.get_meta("v10_model_path", "")) == model_path:
		return # the silhouette that is asked for already stands there
	var res = ResourceLoader.load(model_path)
	if not (res is PackedScene):
		return
	var boss_node := (res as PackedScene).instantiate() as Node3D
	if boss_node == null:
		return
	if existing != null:
		td.remove_child(existing)
		existing.queue_free()
	boss_node.name = "BossVeilModel"
	boss_node.position = Vector3(0, -1.0, 0)
	boss_node.set_meta("v10_model_path", model_path)
	# Material override BEFORE add_child, same reason as _attach_dummy_weapon().
	_dress_rival(boss_node)
	td.add_child(boss_node)
	var new_ap := player._find_anim_player(boss_node)
	player.VrmFighter.set_loops(new_ap)
	# The stats dict cached the old silhouette as both "weapon" and "anim" owner.
	s["weapon"] = boss_node
	s["anim"] = new_ap
	if new_ap != null and new_ap.has_animation("idle"):
		new_ap.play("idle")

func is_point_in_right_dot(pos: Vector2) -> bool:
	var r := right_dot_expanded_r if (is_right_dot_active or right_dot_pinned) else right_dot_collapsed_r * TouchLayout.PAD_REACH
	return pos.distance_to(right_dot_pos) <= r

func is_point_in_left_dot(pos: Vector2) -> bool:
	var r := left_dot_expanded_r if (is_left_dot_active or left_dot_pinned) else left_dot_collapsed_r * TouchLayout.PAD_REACH
	return pos.distance_to(left_dot_pos) <= r

func _input(event: InputEvent) -> void:
	_update_dot_positions()

	if player and player.is_captured_mouse_touch(event):
		return
	if player and signs.eats(self, event):
		return
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if event.pressed:
			handle_pc_mouse_button(event.button_index)
		return

	if is_spell_weaving() and _handle_weave_input(event):
		if AtkTrace.on and event is InputEventScreenTouch and event.pressed:
			AtkTrace.say("not_atk", AtkTrace.touch, "a spell is being woven")
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			if is_point_on_button(event.position) or is_point_in_tuner(event.position):
				AtkTrace.say("not_atk", AtkTrace.touch, "on another button")
				return
			# While Ink Cut is live the right side belongs to the cut stroke.
			if is_ink_cut_active() and event.position.x >= get_viewport().get_visible_rect().size.x * 0.40:
				return
			if is_point_in_right_dot(event.position) and right_touch_id == -1:
				right_touch_id = event.index
				_atk_no = AtkTrace.touch
				AtkTrace.say("pad", _atk_no, "state=%s" % PlayerController.MoveState.keys()[player.state])
				right_press_time = Time.get_ticks_msec() / 1000.0
				_start_right_orb(event.position)
				if absf(right_press_time - left_press_time) <= tune("super_parry_window", 0.09):
					_trigger_super_parry()
			elif is_point_in_right_dot(event.position):
				AtkTrace.say("not_atk", AtkTrace.touch, "finger %d still counts as down on ATK" % right_touch_id)
			elif is_point_in_left_dot(event.position) and left_weave_touch_id == -1:
				left_weave_touch_id = event.index
				left_press_time = Time.get_ticks_msec() / 1000.0
				_start_left_orb(event.position)
				if absf(right_press_time - left_press_time) <= tune("super_parry_window", 0.09):
					_trigger_super_parry()
		else:
			if event.index == right_touch_id:
				_release_right_orb(event.position, event.canceled)
				right_touch_id = -1
			elif event.index == left_weave_touch_id:
				_release_left_orb(event.position)
				left_weave_touch_id = -1

	elif event is InputEventScreenDrag:
		if event.index == right_touch_id:
			_drag_right_orb(event.position)
		elif event.index == left_weave_touch_id:
			_drag_left_orb(event.position)

# --- Block 2C: PC keyboard + mouse -------------------------------------------
# Keys arrive through _unhandled_input so a focused text field keeps its letters.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.echo:
		return
	var down: bool = event.is_pressed()
	if signs.eats_key(self, event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action("guard"):
		set_pc_guard(down)
	elif event.is_action("attack"):
		if down and _pc_can_act():
			# On a staggered rival the tap waits for the release, so holding the key
			# can become the Invitation without spending the finisher.
			if can_aura_flex():
				_j_deferred = true
				begin_atk_hold()
			else:
				trigger_tap_attack()
		elif not down and _j_deferred:
			_j_deferred = false
			if not end_atk_hold() and _pc_can_act():
				trigger_tap_attack()
	elif not down:
		return
	elif event.is_action("aura"):
		trigger_aura_flex()
	elif event.is_action("heavy"):
		trigger_heavy_attack()
	elif event.is_action("feint"):
		trigger_key_feint()
	elif event.is_action("grab"):
		trigger_key_grab()
	elif event.is_action("weapon"):
		player.toggle_weapon()
	elif event.is_action("art") and _pc_can_act():
		trigger_smart_art()
	elif event.is_action("gate") and _pc_can_act():
		player.confirm_shortcut_gate_travel()

func handle_pc_mouse_button(button: int) -> void:
	if not _pc_can_act():
		return
	match button:
		MOUSE_BUTTON_LEFT:
			trigger_tap_attack()
		MOUSE_BUTTON_RIGHT:
			trigger_heavy_attack()
		MOUSE_BUTTON_MIDDLE:
			player.toggle_lock_on()

func _pc_can_act() -> bool:
	return player != null and not player.p5_camera_override and not player.is_defeated and result_state.is_empty() and not build_mode_active and not is_spell_weaving() and not signs.holds_still()

# Heavy is the DOWN swipe: overhead guard-crusher, or the meteor slam in the air.
func trigger_heavy_attack() -> bool:
	if not _pc_can_act():
		return false
	var way := Vector2.DOWN
	if air.paired(self) and Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.5: # up there the run keys say where to
		way = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return trigger_fast_swipe(way, PC_HEAVY_SWIPE_SPEED)

# The whole feint on one key, to the side he runs to, else once left and once right.
func trigger_key_feint() -> bool:
	if not _pc_can_act():
		return false
	var way: int = int(signf(Input.get_axis("move_left", "move_right")))
	var high: float = Input.get_axis("move_forward", "move_back")
	if way == 0 and absf(high) > 0.5 and HalfSwipe.levels(player) and player.is_on_floor():
		return half.key_level(self, int(signf(high)))
	if HalfSwipe.on(player):
		return half.key(self, way)
	return trigger_feint_break(Vector2.LEFT if way <= 0 else Vector2.RIGHT, Vector2.RIGHT if way <= 0 else Vector2.LEFT)

# Reach; once he has him the same key throws, to the side he runs to, back = into the floor, ahead = up, none = into the floor.
func trigger_key_grab() -> bool:
	if not _pc_can_act():
		return false
	if close.busy():
		var way: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		return close.gesture(self, way if way.length() > 0.3 else Vector2.DOWN)
	return close.reach(self)

# Hold to guard; the press itself opens the deflect window, like the ATK orb.
func set_pc_guard(held: bool) -> void:
	if held and close.busy():
		return
	if held and is_spell_weaving() and magic != null and magic.charging(): # a raised guard ends the gathering, here too
		_end_dual_cast(false)
		magic.break_off()
	if not held:
		if pc_guard_held:
			pc_guard_held = false
			if player and player.state == PlayerController.MoveState.GUARD:
				player.state = PlayerController.MoveState.GROUND
		return
	if not _pc_can_act() or player.state == PlayerController.MoveState.HITSTUN:
		return
	cancel_aura_flex()
	pc_guard_held = true
	parry_window_timer = tune("parry_window", 0.24)
	player.state = PlayerController.MoveState.GUARD
	if auto_lock_enabled and not player.is_locked_on:
		player.toggle_lock_on()
	if not _orb_parry_check():
		_trigger_parry()

# Thumb offset from where it first landed on the WEAVE pad; zero when not steering.
func get_move_drag() -> Vector2:
	if left_weave_touch_id == -1 or is_spell_weaving():
		return Vector2.ZERO
	var drag: Vector2 = left_weave_current - _left_orb_origin
	return drag if _left_orb_moved else Vector2.ZERO

# --- The ATK pad: one finger (right_touch_id), one press, one answer (atk_gesture.gd). Pressed it guards and opens the parry window;
# a tap goes on with the string, a swipe is one strike, a sharply bent swipe the feint break, a still hold was only the guard. ---
const AtkGesture := preload("res://atk_gesture.gd")
const HalfSwipe = preload("res://half_swipe.gd")
const CloseFight := preload("res://close_fight.gd")
var close := CloseFight.new() # catching, holding, throwing
const HandSigns := preload("res://hand_signs.gd")
var signs := HandSigns.new() # the casting mode: both thumbs draw, he stands still
var half := HalfSwipe.new() # the fake that a half swipe starts
var _atk_line := PackedVector2Array() # where the finger has been since it went down
var _atk_down_ms: int = 0
var _atk_rested_s: float = -1.0 # how long the finger lay still before it moved, -1 = it has not moved
var _atk_spent: bool = false     # this press was a reach or a pull

# The finger that parried is still where it was, or the guard key is down.
func finger_rests() -> bool:
	return pc_guard_held or (right_touch_id != -1 and not _right_orb_moved)

var _atk_no: int = 0      # the touch that is down (atk_trace.gd)
var _buffer_no: int = 0   # the touch that waits in the stun buffer

func _start_right_orb(pos: Vector2) -> void:
	cancel_aura_flex()
	begin_atk_hold()
	_atk_line = PackedVector2Array([pos])
	_atk_down_ms = Time.get_ticks_msec()
	is_right_dot_active = true
	right_touch_start = pos
	right_touch_current = pos
	_atk_rested_s = -1.0
	if close.busy():
		_right_orb_moved = false
		half.drop()
		return
	half.press(pos)
	_right_orb_moved = false
	parry_window_timer = tune("parry_window", 0.24)
	sonic_sway_holding = true
	if player and player.state != PlayerController.MoveState.HITSTUN:
		player.state = PlayerController.MoveState.GUARD
	if auto_lock_enabled and player and not player.is_locked_on:
		player.toggle_lock_on()
	_orb_parry_check()

func _drag_right_orb(pos: Vector2) -> void:
	right_touch_current = pos
	_atk_line.append(pos)
	var dist := right_touch_start.distance_to(pos)
	if _atk_rested_s < 0.0 and dist >= 12.0:
		_atk_rested_s = float(Time.get_ticks_msec() - _atk_down_ms) / 1000.0
	if close.finger(self, right_touch_start, pos, _atk_rested_s):
		_right_orb_moved = true
		atk_hold_active = false
		_atk_spent = true
		return
	if dist >= minf(CAST_STILL_PX, tune("atk_swipe_px", 24.0)):
		_right_orb_moved = true
		atk_hold_active = false
	var fakes: bool = half.feel(self, pos)
	if dist >= 32.0 and (fakes or half.spent):
		sonic_sway_holding = false
		if player and not half.spent and player.state != PlayerController.MoveState.HITSTUN:
			player.state = PlayerController.MoveState.WINDUP
	elif dist >= 32.0:
		sonic_sway_holding = false
		var d2 := (pos - right_touch_start).normalized()
		if player:
			player.trigger_weapon_windup(d2)
			if player.state != PlayerController.MoveState.WINDUP and player.state != PlayerController.MoveState.HITSTUN:
				player.state = PlayerController.MoveState.WINDUP
				var cf: Vector3 = player.stick_ahead()
				var cr: Vector3 = cf.cross(Vector3.UP)
				player.velocity += (cr * d2.x + cf * -d2.y).normalized() * 14.0
	else:
		sonic_sway_holding = true

func _release_right_orb(pos: Vector2, lost: bool = false) -> void:
	sonic_sway_holding = false
	if _atk_spent or close.busy():
		if close.busy() and not _atk_spent and not lost: # a new press while he has him: a tap is a knee, a swipe a throw
			close.gesture(self, pos - right_touch_start if right_touch_start.distance_to(pos) >= tune("atk_swipe_px", 24.0) else Vector2.ZERO)
		_atk_spent = false
		half.drop()
		atk_hold_active = false
		is_right_dot_active = right_dot_pinned
		return
	if end_atk_hold():
		AtkTrace.say("lift", _atk_no, "nothing: the hold became an aura flex")
		is_right_dot_active = right_dot_pinned
		return
	_atk_line.append(pos)
	var drawn: Dictionary = AtkGesture.read(_atk_line, float(Time.get_ticks_msec() - _atk_down_ms), tune("atk_tap_ms", 220.0), tune("atk_swipe_px", 24.0), tune("atk_bend_deg", 100.0))
	var kind: int = int(drawn["kind"])
	if AtkTrace.on:
		AtkTrace.acting = _atk_no
		var why: String = " nothing: taken away by the system" if lost else (" nothing: an ink cut is open" if is_ink_cut_active() else ("" if _pc_can_act() else " nothing: menu, build mode, spell or end of the fight"))
		AtkTrace.say("lift", _atk_no, "%s after %d ms, moved %.0f px, state=%s%s" % [AtkGesture.Kind.keys()[kind], Time.get_ticks_msec() - _atk_down_ms, _atk_line[0].distance_to(pos), PlayerController.MoveState.keys()[player.state], why])
	# A touch the system took away, an open Ink Cut, a menu or the end of the fight: the finger lifts, nothing strikes.
	if lost:
		half.drop()
	elif half.lift() and (kind == AtkGesture.Kind.SWIPE or kind == AtkGesture.Kind.BENT):
		is_right_dot_active = right_dot_pinned
		return
	if not lost and not is_ink_cut_active() and _pc_can_act():
		match kind:
			AtkGesture.Kind.TAP: trigger_tap_attack()
			AtkGesture.Kind.SWIPE: trigger_fast_swipe(drawn["dir"], drawn["speed"])
			AtkGesture.Kind.BENT: trigger_feint_break(drawn["from"], drawn["to"])
	if kind == AtkGesture.Kind.TAP or kind == AtkGesture.Kind.HOLD:
		# A deflect already spent this press; a sway now would cut its animation.
		if deflect_recovery_timer > 0.0:
			is_right_dot_active = right_dot_pinned
			return
		if not _orb_parry_check():
			if parry_window_timer > 0.0:
				_trigger_parry()
			else:
				_trigger_sonic_sway()
		right_dot_pinned = not right_dot_pinned
		is_right_dot_active = right_dot_pinned
		if player and player.state != PlayerController.MoveState.HITSTUN:
			player.state = PlayerController.MoveState.GROUND
		return

	is_right_dot_active = right_dot_pinned
	if player and player.state != PlayerController.MoveState.HITSTUN and player.state != PlayerController.MoveState.AIR:
		player.state = PlayerController.MoveState.GROUND

func try_vanish_counter_on_dash() -> bool:
	return _check_active_parry_against_enemies()

# V8 Task 4: dash onto a LAUNCHED rival. Returns false for everything else, so a
# close-range dash, a WINDUP cancel and a shadow-step dodge are untouched.
func try_vanish_pursuit() -> bool:
	if not tune_bool("vanish_pursuit_enabled", true):
		return false
	if player == null or player.is_defeated:
		return false
	if player.state == PlayerController.MoveState.HITSTUN:
		return false
	if player.mana < VANISH_PURSUIT_COST:
		return false
	var td := primary_rival()
	if td == null or not is_instance_valid(td) or not target_stats.has(td):
		return false
	var s: Dictionary = target_stats[td]
	if int(s.get("ai_state", AIState.IDLE)) != AIState.LAUNCHED:
		return false
	var dist: float = player.global_position.distance_to(td.global_position)
	if dist < VANISH_PURSUIT_MIN_DIST or dist > VANISH_PURSUIT_MAX_DIST:
		return false

	player.mana = maxf(0.0, player.mana - VANISH_PURSUIT_COST)
	# Land behind/beside the airborne rival, never outside the arena bounds.
	var behind: Vector3 = td.global_transform.basis.z
	behind.y = 0.0
	if behind.length_squared() < 0.01:
		behind = player.global_position - td.global_position
		behind.y = 0.0
	behind = behind.normalized()
	var dest: Vector3 = td.global_position + behind * VANISH_PURSUIT_OFFSET
	dest = player.keep_inside_arena(dest)
	dest.y = maxf(1.2, td.global_position.y)
	player.global_position = dest
	# Face the rival: the same yaw convention the lock-on camera writes.
	player.snap_view_to(td.global_position)
	player.trigger_air_hang(0.55)
	player.whip_lag_timer = player.camera_whip_lag
	if player.dash_vfx:
		player.dash_vfx.play_sfx("vanish")
		player.dash_vfx.spawn_cel_smoke(player.global_position + Vector3(0.0, 1.0, 0.0), 5, Vector3.UP, 1.1)
		player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0.0, 1.0, 0.0), Color(0.95, 0.15, 0.25), 1.6)
	duel_vanish_pursuits += 1
	pursuit_bonus_timer = VANISH_PURSUIT_BONUS_TIME
	pursuit_banner_timer = VANISH_PURSUIT_BANNER_TIME
	last_combat_action = "Z-CHASE VANISH PURSUIT!!"
	return true

func _check_active_parry_against_enemies() -> bool:
	if not player: return false
	for t in target_stats.keys():
		if is_instance_valid(t) and t is Node3D:
			var td := t as Node3D
			var s: Dictionary = target_stats[td]
			var st: int = int(s["ai_state"])
			if (st == AIState.TELEGRAPH or st == AIState.STRIKE_ACTIVE) and player.global_position.distance_to(td.global_position) <= 9.0:
				player.global_position = player.keep_inside_arena(td.global_position + (td.global_transform.basis.z * Vector3(1.0, 0.0, 1.0)).normalized() * 2.2) # he leans while he winds up: never into the floor
				player.snap_view_to(td.global_position)
				player.whip_lag_timer = player.camera_whip_lag
				player.trigger_air_hang(0.55)
				player.mana = minf(player.max_mana, player.mana + 22.0)
				player.trigger_weapon_swing(15.0, Color(1.0, 0.9, 0.25))
				player.trigger_hitstop(0.055, 0.55)
				# Z-Vanish counter reads as a parry, so it earns the impact slash too.
				trigger_impact_slash(player.global_position + (-player.camera.global_transform.basis.z) * 3.0 + Vector3(0, 1.2, 0), -42.0, 1.05)
				if player.dash_vfx:
					player.dash_vfx.play_sfx("clash")
					player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0, 1.0, 0), Color(1.0, 0.95, 0.3), 1.9)
				var was_heavy: bool = str(s.get("telegraph_kind", BOSS_TELEGRAPH_NONE)) == BOSS_TELEGRAPH_UNBLOCKABLE
				if player.dash_vfx:
					if player.tricks.on("word"):
						player.dash_vfx.flash_impact_word("CLANNG!", td.global_position + Vector3(0.0, 1.4, 0.0))
				_register_parry(was_heavy)
				s["ai_state"] = AIState.STAGGERED
				s["state_timer"] = 1.15
				s["combo_left"] = 0
				s["posture"] = minf(s["max_posture"], s["posture"] + 75.0)
				last_combat_action = "Z-VANISH COUNTER!!"
				duel_parries_landed += 1
				simulate_clash(true)
				return true
	return false

func _start_left_orb(pos: Vector2) -> void:
	is_left_dot_active = true
	left_anchor_pos = pos
	left_weave_current = pos
	_left_orb_origin = pos
	_left_orb_moved = false
	_left_touch_stepped = false
	_left_anchor_ms = Time.get_ticks_msec()
	if swipe_chain_timer <= 0.0:
		current_swipe_chain.clear()
	swipe_chain_timer = 0.85

func _drag_left_orb(pos: Vector2) -> void:
	var now: int = Time.get_ticks_msec()
	# Slide the flick anchor along, so slow steering never adds up to a flick.
	if now - _left_anchor_ms > WEAVE_FLICK_MS:
		left_anchor_pos = left_weave_current
		_left_anchor_ms = now
	left_weave_current = pos
	if _left_orb_origin.distance_to(pos) >= CAST_STILL_PX:
		_left_orb_moved = true
	var delta := pos - left_anchor_pos
	if delta.length() >= 40.0 and _is_weave_reach(pos):
		_register_weave_step(delta, now)

func _is_weave_reach(pos: Vector2) -> bool:
	if current_swipe_chain.size() >= 3:
		return false
	return _left_orb_origin.distance_to(pos) >= WEAVE_RING_PX or (_left_touch_stepped and not current_swipe_chain.is_empty())

func _register_weave_step(delta: Vector2, now: int) -> void:
	var dir_str := _vec_to_cardinal(delta.normalized())
	# Two flicks the same way in quick succession are the superdash.
	var double_flick: bool = not _left_touch_stepped and dir_str == _weave_flick_dir and now - _weave_flick_ms <= WEAVE_DOUBLE_FLICK_MS
	_weave_flick_ms = now
	_weave_flick_dir = dir_str
	_left_touch_stepped = true
	current_swipe_chain.append(dir_str)
	left_anchor_pos = left_weave_current
	_left_anchor_ms = now
	swipe_chain_timer = 0.85
	active_infusion = ",".join(current_swipe_chain)
	last_combat_action = "WEAVE: " + active_infusion
	if double_flick and player and player.trigger_superdash_pierce():
		_weave_flick_dir = ""
		return
	# Elemental magic: the flick only picks the element; the cast waits for the lift.
	if magic != null and magic.active():
		magic.pick(dir_str)
		return
	_execute_swipe_step(dir_str)

func _vec_to_cardinal(d: Vector2) -> String:
	if absf(d.x) > absf(d.y):
		return "RIGHT" if d.x > 0.0 else "LEFT"
	return "DOWN" if d.y > 0.0 else "UP"

func _execute_swipe_step(dir_str: String) -> void:
	if not player or player.state == PlayerController.MoveState.HITSTUN: return
	var cf: Vector3 = player.stick_ahead()
	var cr: Vector3 = cf.cross(Vector3.UP)
	var step_dir := cf
	match dir_str:
		"UP": step_dir = cf
		"DOWN": step_dir = -cf
		"LEFT": step_dir = -cr
		"RIGHT": step_dir = cr
	player.velocity = step_dir * 24.0 + Vector3(0.0, 5.5, 0.0)
	player.trigger_air_hang(0.45)
	if player.dash_vfx:
		player.dash_vfx.play_sfx("vanish")
		player.dash_vfx.spawn_step_sigil(player.global_position, Color(0.95, 0.15, 0.25), 1.25)

func _release_left_orb(pos: Vector2) -> void:
	var delta := pos - left_anchor_pos
	var now: int = Time.get_ticks_msec()
	if magic != null and magic.charging() and not is_spell_weaving(): # held still long enough to gather: letting go throws it
		is_left_dot_active = left_dot_pinned
		magic.release()
		current_swipe_chain.clear()
		return
	if not _left_touch_stepped and not _left_orb_moved and delta.length() < 24.0:
		left_dot_pinned = not left_dot_pinned
		is_left_dot_active = left_dot_pinned
		return

	if delta.length() >= 32.0 and now - _left_anchor_ms <= WEAVE_FLICK_MS and _is_weave_reach(pos):
		left_weave_current = pos
		_register_weave_step(delta, now)

	is_left_dot_active = left_dot_pinned
	if _left_touch_stepped and not current_swipe_chain.is_empty():
		if magic != null and magic.active():
			magic.release()
			current_swipe_chain.clear()
		else:
			_cast_matched_spell(",".join(current_swipe_chain))

func _cast_matched_spell(seq_key: String) -> void:
	if not player or not player.data_store: return
	player.cam_big_spell_timer = 0.9
	var spells: Dictionary = player.data_store.spell_slots
	var chosen_key := "Spell_Slot_1"
	for k in spells.keys():
		if str(spells[k].get("sequence", "")).to_upper().replace(" ", "") == seq_key:
			chosen_key = k
			break
	var sp_data: Dictionary = spells[chosen_key]
	var col_arr: Array = sp_data.get("color", [0.95, 0.15, 0.2])
	var col := Color(col_arr[0], col_arr[1], col_arr[2])

	last_combat_action = "%s [%s]" % [chosen_key, seq_key]
	active_infusion = chosen_key
	_note_move(FighterStats.Move.SPELL)
	player.velocity.y = float(sp_data.get("vertical_hop", 5.0))
	player.trigger_air_hang(0.55)
	player.trigger_cast_pose(col)
	if player.dash_vfx:
		player.dash_vfx.spawn_step_sigil(player.global_position, col, 1.6)

	_spawn_spell_projectile(col, float(sp_data.get("proj_speed", 48.0)), float(sp_data.get("dmg", 150.0)) * player.base_power, float(sp_data.get("posture", 65.0)))
	current_swipe_chain.clear()

func _spawn_spell_projectile(col: Color, spd: float, dmg: float, post: float) -> void:
	if not player: return
	for p in projectiles:
		if p["timer"] <= 0.0:
			var mi: MeshInstance3D = p["mesh"]
			var mat: ShaderMaterial = p["mat"]
			# From the palms (the midpoint of both hands), never from inside the chest where the lens sits.
			var origin: Vector3 = magic.palm_world() if magic != null else player.global_position + Vector3(0, 1.2 * player.char_height, 0)
			var aim_dir := -player.camera.global_transform.basis.z
			if player.is_locked_on and is_instance_valid(player.lock_target):
				aim_dir = ((player.lock_target.global_position + Vector3(0, 1.0, 0)) - origin).normalized()
			mi.global_position = magic.release_origin(origin, aim_dir) if magic != null else origin
			p["vel"] = aim_dir * spd
			p["timer"] = 2.0
			p["dmg"] = dmg
			p["posture"] = post
			mat.set_shader_parameter("core_color", col.lerp(Color.WHITE, 0.65))
			mat.set_shader_parameter("edge_color", col)
			mi.scale = Vector3.ONE
			mi.visible = true
			stroke_behind(mi, col)
			player.fx_light_pulse(origin + aim_dir * 1.1, col, 1.0, 0.08) # before the hands: he stands dark against his own spell
			break

func _trigger_parry() -> void:
	last_combat_action = "PARRY STANCE!"
	if player:
		player.mana = minf(player.max_mana, player.mana + 12.0)
		if player.dash_vfx:
			player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0, 1.0, 0), Color(1, 1, 1), 1.5)

func _trigger_sonic_sway(blocked: bool = false) -> void:
	last_combat_action = "SONIC SWAY DODGE!"
	if player:
		player.trigger_sonic_sway_pose(0.32)
		player.mana = minf(player.max_mana, player.mana + 14.0)
		if player.dash_vfx:
			player.dash_vfx.play_sfx(DashVFX.SFX_GUARD if blocked else "vanish")
			player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0, 1.0, 0), Color(0.3, 0.9, 1.0), 1.5)

func _trigger_super_parry() -> void:
	last_combat_action = "SUPER PARRY BREAKER!"
	if player != null:
		player.moment("super_parry")
	duel_parries_landed += 1
	if player and player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_PARRY)
	if player:
		player.hitstun_timer = 0.0
		player.state = PlayerController.MoveState.GROUND
		player.mana = minf(player.max_mana, player.mana + 30.0)
		player.trigger_weapon_swing(0.0, Color(0.95, 0.15, 0.25))
		player.hit_feel("parry", -player.camera.global_transform.basis.z)
		player.fx_light_pulse(player.global_position + Vector3(0.0, 1.3, 0.0), Color(0.95, 0.15, 0.25), 1.2, 0.08)
		trigger_impact_slash(player.global_position + (-player.camera.global_transform.basis.z) * 3.2 + Vector3(0, 1.2, 0), 42.0, 1.1)
		if player.dash_vfx:
			player.dash_vfx.play_sfx("clash")
			player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0, 1.0, 0), Color(0.95, 0.15, 0.25), 2.4)
			player.dash_vfx.check_destruction(player.global_position, 5.0, Vector3.UP, true)
		for t in target_stats.keys():
			if is_instance_valid(t) and player.global_position.distance_to((t as Node3D).global_position) <= 8.0:
				target_stats[t]["ai_state"] = AIState.STAGGERED
				target_stats[t]["state_timer"] = 1.2
				target_stats[t]["vel"] = ((t as Node3D).global_position - player.global_position).normalized() * 14.0
	simulate_clash(true)

# --- Contact sync (contact_sync.gd): one strike of the player at a time, the next taps wait in a short queue -------------------
const ContactSync := preload("res://contact_sync.gd")
const STRIKE_QUEUE_MAX: int = 2
const StrikeReach := preload("res://strike_reach.gd")
var _aim := StrikeReach.new()        # who the running blow is for, and the step to him
var _strike: Dictionary = {}        # clip, wind, t, contact, land
var _strike_queue: Array[Array] = [] # [dir, tap of the string]
var _strike_gap: float = 0.0         # recovery after a blow, from the fighter's numbers
var _armour_used: bool = false
var last_move: int = 0               # FighterStats.Move of the last blow that landed or missed (PvP sends it)
var move_count: int = 0              # goes up with every blow
var _fault_lines: Array[Dictionary] = []
const FighterStats := preload("res://fighter_stats.gd")

# Ember Plate: the first hit during his heavy wind-up does not stop it.
func armour_holds() -> bool:
	if _strike.is_empty() or not bool(_strike["heavy"]) or not player.has_trait("ember_plate") or _armour_used or player.is_defeated:
		return false
	_armour_used = true
	return true

signal blow_landed(move: int) # PvP puts it on the wire

func _note_move(move: int) -> void:
	last_move = move
	move_count += 1
	blow_landed.emit(move)

# --- PvP: a blow of the other phone, judged here with this phone's own copy of the numbers. ------------------------------
# from / yaw = where the peer stood and looked in the same packet. Returns "hit", "block", "parry", "evade" or "miss".
const NET_TOUCH_M: float = 1.45      # between two bodies when a fist lands (strike_reach.gd)
const NET_REACH_SLACK_M: float = 1.2 # what one of them walks while the packets travel
const NET_BLOCK_SHARE: float = 0.25

func take_net_blow(td: Node3D, peer_stats: Dictionary, move: int, from: Vector3, yaw: float) -> String:
	if player == null or player.is_defeated or not target_stats.has(td):
		return "miss"
	var s: Dictionary = target_stats[td]
	var clip: String = _net_clip(td, move)
	var contact: float = _contact_time(s.get("weapon", null), clip)
	if is_instance_valid(s.get("anim", null)):
		ContactSync.strike(s["anim"], clip, contact)
	s["net_swing"] = false
	var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, yaw)
	if move == FighterStats.Move.CRACK:
		_send_fault_line("rival", from, ahead, FighterStats.damage(peer_stats, move))
		return "miss" # the crack itself will tell
	var gap: Vector3 = player.global_position - from
	var reach: float = 5.5 if move == FighterStats.Move.SLAM else NET_TOUCH_M + float(peer_stats.get("blade_m", 0.0))
	var flat := Vector2(gap.x, gap.z)
	var thrown: bool = move >= FighterStats.Move.KI0 and move <= FighterStats.Move.CAST3 # it flew here: how far he stands and where he looks say nothing
	if not thrown and gap.length() > reach + NET_REACH_SLACK_M or (not thrown and flat.length() > 0.6 and move != FighterStats.Move.SLAM and Vector2(ahead.x, ahead.z).dot(flat.normalized()) < 0.2):
		return "miss"
	if player.dash_evades():
		last_combat_action = "DASH EVADE!"
		return "evade"
	if parry_window_timer > 0.0 and player.state != PlayerController.MoveState.HITSTUN:
		_perform_deflect_parry(td, s, move == FighterStats.Move.HEAVY)
		return "parry"
	var heavy: bool = move == FighterStats.Move.HEAVY
	var dmg: float = FighterStats.damage(peer_stats, move) * FighterTraits.scale(player.stats, peer_stats, player.trait_state, heavy, player.hp / maxf(1.0, player.max_hp))
	var grip: bool = move == FighterStats.Move.TAP3 and str(peer_stats.get("trait", "")) == "grave_grip" and gap.length() <= FighterStats.GRIP_REACH_M + NET_REACH_SLACK_M
	var breaks: bool = grip or move in [FighterStats.Move.HEAVY, FighterStats.Move.FEINT, FighterStats.Move.CLEAVE, FighterStats.Move.SLAM]
	var blocked: bool = (sonic_sway_holding or player.state == PlayerController.MoveState.GUARD) and not breaks
	if blocked:
		dmg *= NET_BLOCK_SHARE
	else:
		FighterTraits.landed(peer_stats, player.trait_state, heavy)
	var big: bool = move in [FighterStats.Move.KI2, FighterStats.Move.KI3, FighterStats.Move.CAST1, FighterStats.Move.CAST2, FighterStats.Move.CAST3, FighterStats.Move.TAP3, FighterStats.Move.HEAVY, FighterStats.Move.CLEAVE, FighterStats.Move.SLAM]
	var lethal: bool = player.take_damage(dmg, "heavy_hit" if big else "light_hit")
	_pop_damage_number(player.global_position + Vector3(0, 1.9, 0), dmg, Color(1.0, 0.32, 0.28))
	var knock: Vector3 = Vector3(gap.x, 0.0, gap.z).normalized() * (12.0 if big else 6.0) + Vector3(0, 3.0 if big else 1.0, 0)
	if lethal:
		player.trigger_ragdoll_ko(1.4, knock * 1.5)
	elif not blocked:
		player.apply_hitstun(0.3 if big else 0.2, knock)
	else:
		player.guard_struck(knock)
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_GUARD if blocked else (DashVFX.SFX_PUNCH_HEAVY if big else DashVFX.SFX_PUNCH_LIGHT))
	last_combat_action = "BLOCKED" if blocked else "HIT!"
	return "block" if blocked else "hit"

# The other phone's fighter drew his weapon or put it back.
func show_net_weapon(td: Node3D, on: bool) -> void:
	if not target_stats.has(td):
		return
	var s: Dictionary = target_stats[td]
	var node: Node = player.WeaponMode.of(s.get("weapon", null), on)
	if node == null:
		return
	node.show_armed(on)
	var ap: Variant = s.get("anim", null)
	if is_instance_valid(ap) and ap is AnimationPlayer and (ap as AnimationPlayer).has_animation("w_draw"):
		_boss_anim(s, "w_draw" if on else "w_sheath")

# Aureate Cage: the peer parried our move and sends a quarter of it back. It never kills.
func take_net_cage(move: int) -> void:
	var back: float = FighterStats.damage(player.stats, move) * FighterStats.CAGE_SHARE
	player.take_damage(minf(back, maxf(0.0, player.hp - 1.0)), "light_hit")
	last_combat_action = "AUREATE CAGE!"

# What is winding up here, for the peer's screen: "move.percent", "0.0" = nothing.
func net_windup() -> String:
	if _strike.is_empty():
		if magic != null and magic.charging(): # 1xx = he holds something, by its strength
			var weave: bool = is_spell_weaving()
			return "%d.%d" % [(FighterStats.Move.CAST0 if weave else FighterStats.Move.KI0) + magic.stage_for(cast_charge if weave else magic.held_intensity()), 100]
		return "0.0"
	return "%d.%d" % [int(_strike.get("move", 1)), clampi(int(100.0 * float(_strike["t"]) / maxf(0.01, float(_strike["wind"]))), 0, 99)]

func show_net_windup(td: Node3D, txt: String) -> void:
	var s: Dictionary = target_stats[td]
	var two: PackedStringArray = txt.split(".")
	var move: int = int(two[0]) if two.size() == 2 and two[0].is_valid_int() else 0
	if move >= FighterStats.Move.KI0 and move <= FighterStats.Move.CAST3 and two[1].is_valid_int() and int(two[1]) >= 100: # he is gathering
		s["net_swing"] = false
		var held: String = "%s_hold_%d" % ["ki" if move <= FighterStats.Move.KI3 else "cast", maxi(1, (move - FighterStats.Move.KI0) % 4)]
		var holder: Variant = s.get("anim", null)
		if is_instance_valid(holder) and holder is AnimationPlayer:
			_boss_anim(s, held if (holder as AnimationPlayer).has_animation(held) else "guard_sway")
		return
	s["net_swing"] = move > 0 and move <= FighterStats.Move.CAST3
	if not bool(s["net_swing"]) or not is_instance_valid(s.get("anim", null)):
		return
	var clip: String = _net_clip(td, move)
	ContactSync.pose(s["anim"], clip, clampf(float(two[1]) / 100.0, 0.0, 0.99), 1.0, _contact_time(s.get("weapon", null), clip))

# The clip a move wears on the peer's own model.
func _net_clip(td: Node3D, move: int) -> String:
	var s: Dictionary = target_stats[td]
	var ap: Variant = s.get("anim", null)
	var model: Variant = s.get("weapon", null)
	var own: Dictionary = player.VrmFighter.moves_of(model) if is_instance_valid(model) and model is Node else {}
	var tap: Array = own.get("tap", ["jab_l", "cross_r", "hook_heavy"])
	var clip: String = "slash_side"
	match move:
		FighterStats.Move.TAP1, FighterStats.Move.TAP2, FighterStats.Move.TAP3:
			clip = str(tap[move - FighterStats.Move.TAP1])
		FighterStats.Move.HEAVY, FighterStats.Move.CRACK:
			clip = str((own.get("heavy", ["hook_heavy"]) as Array)[0])
		FighterStats.Move.SWIPE:
			clip = "cross_r"
		FighterStats.Move.FEINT:
			clip = "feint_snap"
		FighterStats.Move.RIPOSTE:
			clip = "parry_riposte"
		FighterStats.Move.CLEAVE:
			clip = "cleave_arc"
		FighterStats.Move.SLAM:
			clip = "air_slam"
		FighterStats.Move.KI0:
			clip = "ki_tap"
		FighterStats.Move.KI1, FighterStats.Move.KI2, FighterStats.Move.KI3:
			clip = "ki_fire"
		FighterStats.Move.CAST0, FighterStats.Move.CAST1, FighterStats.Move.CAST2, FighterStats.Move.CAST3:
			clip = "cast_fire"
	if is_instance_valid(ap) and ap is AnimationPlayer and not (ap as AnimationPlayer).has_animation(clip):
		clip = "slash_down" if move in [FighterStats.Move.TAP3, FighterStats.Move.HEAVY, FighterStats.Move.CRACK] else "slash_side"
	return clip

# Kharzul's Fault Line: a crack runs along the floor and hurts once whoever stands on it. sender = "player" or "rival".
func _send_fault_line(sender: String, from: Vector3, dir: Vector3, dmg: float) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.05:
		return
	_fault_lines.append({"owner": sender, "at": Vector3(from.x, 0.1, from.z), "dir": flat.normalized(), "left": FighterStats.CRACK_REACH_M, "mark": 0.0, "dmg": dmg})

func _tick_fault_lines(delta: float) -> void:
	for i in range(_fault_lines.size() - 1, -1, -1):
		var c: Dictionary = _fault_lines[i]
		var step: float = minf(float(c["left"]), 24.0 * delta)
		c["at"] = (c["at"] as Vector3) + (c["dir"] as Vector3) * step
		c["left"] = float(c["left"]) - step
		c["mark"] = float(c["mark"]) - step
		if float(c["mark"]) <= 0.0:
			c["mark"] = 1.6
			if player.fight_director != null:
				player.fight_director.impacts.ground_crack(c["at"])
		var victim: Node3D = primary_rival() if c["owner"] == "player" else player
		var done: bool = float(c["left"]) <= 0.001
		if victim != null and is_instance_valid(victim):
			var off: Vector3 = victim.global_position - (c["at"] as Vector3)
			if Vector2(off.x, off.z).length() < 1.1 and off.y < 1.6: # jump over it
				done = true
				if c["owner"] == "player":
					apply_damage(victim, float(c["dmg"]), 20.0, (c["dir"] as Vector3) * 4.0)
				elif player.state != PlayerController.MoveState.DASH and not player.is_defeated:
					if player.take_damage(float(c["dmg"]), "light_hit"):
						player.trigger_ragdoll_ko(1.5, (c["dir"] as Vector3) * 10.0 + Vector3(0, 6.0, 0))
						result_state = "DEFEAT"
					else:
						player.apply_hitstun(0.2, (c["dir"] as Vector3) * 5.0)
		if done:
			_fault_lines.remove_at(i)
var contact_log: Array[Dictionary] = [] # the last strikes, for the gate: clip, frame, position in the clip

func _contact_time(model: Variant, clip: String) -> float:
	var own: Dictionary = player.VrmFighter.move_of(model, clip) if is_instance_valid(model) and model is Node else {}
	return ContactSync.contact_of(clip, model == player.custom_model_root and player.is_demo_fighter_active(), own)

# Seconds from the press to the contact drawing.
func windup_s(heavy: bool) -> float:
	if not player.stats.is_empty():
		return float(player.stats["wind_heavy_f" if heavy else "wind_light_f"]) / 60.0
	return tune("contact_heavy_f", 10.0) / 60.0 if heavy else tune("contact_light_f", 5.0) / 60.0

func strike_pending() -> bool:
	return not _strike.is_empty()

func _begin_strike(clip: String, wind: float, land: Callable, kind: String = "heavy") -> void:
	_cancel_strike(false)
	_aim = StrikeReach.new()
	_aim.plan(player, target_stats.keys(), clip, _contact_time(player.custom_model_root, clip), kind)
	if _aim.target != null and player.visual_root and not player.fpp_view_active:
		var ahead: Vector3 = _aim.way(player)
		player.visual_root.rotation.y = PlayerController.facing_yaw(ahead, player.visual_root.rotation.y)
	player.aim_fist(_aim.target if _aim.landing else null, clip, _face_spot.bind(_aim.target, clip) if FaceHits.on(player) and _aim.landing else Callable())
	_strike_gap = 0.0
	_armour_used = false
	var ap: AnimationPlayer = player.active_anim_player
	_strike = {"clip": clip, "wind": wind, "t": 0.0, "contact": _contact_time(player.custom_model_root, clip), "land": land, "ap": ap, "heavy": false}
	player.slash_anim_lock = maxf(player.slash_anim_lock, wind + 0.12)
	ContactSync.pose(ap, clip, 0.0, wind, float(_strike["contact"]))
	if player.dash_vfx: # the arm is heard on its way, the blow on contact
		player.dash_vfx.play_sfx(DashVFX.SFX_SWING_HEAVY if wind >= windup_s(true) - 0.001 else DashVFX.SFX_SWING)

func _cancel_strike(drop_queue: bool = true) -> void:
	if AtkTrace.on and not (_strike.is_empty() and (_strike_queue.is_empty() or not drop_queue)):
		var why: String = "stopped by a hit" if player.state == PlayerController.MoveState.HITSTUN else ("stopped by a dash" if player.state == PlayerController.MoveState.DASH else "stopped (%s)" % PlayerController.MoveState.keys()[player.state])
		if not _strike.is_empty():
			AtkTrace.say("dropped", int(_strike.get("no", 0)), "%s %.0f ms before contact" % [why, maxf(0.0, float(_strike["wind"]) - float(_strike["t"])) * 1000.0])
		if drop_queue:
			for waiting in _strike_queue:
				AtkTrace.say("dropped", int(waiting[2]), "waiting in the queue, " + why)
	if not _strike.is_empty():
		ContactSync.release(_strike["ap"])
	_strike = {}
	if drop_queue:
		_strike_queue.clear()

func _tick_strike(delta: float) -> void:
	if _strike.is_empty():
		if _strike_gap > 0.0:
			_strike_gap = 0.0 if player.state == PlayerController.MoveState.DASH else _strike_gap - delta # a dash cuts the recovery
			return
		if player.state == PlayerController.MoveState.DASH and not player.dash.braking():
			return
		if not _strike_queue.is_empty() and player.hitstop_timer <= 0.0:
			var next: Array = _strike_queue.pop_front()
			_tap_string_at = int(next[1])
			AtkTrace.acting = int(next[2])
			_commit_strike(next[0])
			_tap_string_at = -1
		return
	# A hit taken, a dash or the end of the fight stops the arm before it lands.
	if player.is_defeated or player.state == PlayerController.MoveState.HITSTUN or player.state == PlayerController.MoveState.DASH or not result_state.is_empty():
		_cancel_strike()
		return
	if player.hitstop_timer > 0.0:
		return
	_strike["t"] = float(_strike["t"]) + delta
	if float(_strike["wind"]) - float(_strike["t"]) <= 0.034 and player.dash_vfx and player.dash_vfx.sounds != null and FaceHits.on(player):
		player.dash_vfx.sounds.hush_swing()
	if float(_strike["t"]) >= float(_strike["wind"]) - 0.001:
		_contact_now()
	elif is_instance_valid(_strike["ap"]):
		ContactSync.pose(_strike["ap"], _strike["clip"], _strike["t"], _strike["wind"], _strike["contact"])

var _air_pair_s: float = 0.0

# Called by the body before it moves (character_body_3d.gd): the step belongs to the blow, not to the stick.
func drive_step(delta: float) -> void:
	if player.hitstop_timer > 0.0:
		return
	if close.busy():
		close.drive(self)
		return
	if air.drive(self, delta):
		return
	if not _strike.is_empty():
		var thrown: Vector3 = Vector3.ZERO
		if target_stats.has(_aim.target) and int((target_stats[_aim.target] as Dictionary)["ai_state"]) == AIState.LAUNCHED:
			thrown = (target_stats[_aim.target] as Dictionary)["vel"]
		_aim.drive(player, float(_strike["wind"]) - float(_strike["t"]), delta, thrown)
	# Two in the air after a launcher stay at one height, so the next blow of the string finds a body and not the air under it.
	elif player.state == PlayerController.MoveState.AIR and not player.air_slam_active and not player.is_wall_running and _air_pair_s > 0.0 and is_instance_valid(_aim.target) and target_stats.has(_aim.target):
		var s: Dictionary = target_stats[_aim.target]
		if int(s["ai_state"]) == AIState.LAUNCHED and not player.is_on_floor():
			player.velocity.y = clampf((s["vel"] as Vector3).y + (_aim.target.global_position.y - player.global_position.y) * 9.0, -16.0, 18.0)
	_air_pair_s = maxf(0.0, _air_pair_s - delta)

func _contact_now() -> void:
	var done: Dictionary = _strike
	_strike = {}
	player.velocity.x *= 0.1
	player.velocity.z *= 0.1
	AtkTrace.acting = int(done.get("no", 0))
	if is_instance_valid(done["ap"]):
		ContactSync.strike(done["ap"], done["clip"], done["contact"])
		player.contact_drawn(done["ap"])
		_log_contact("player", done["ap"], done["clip"], done["contact"])
	signs.by_hand = true
	(done["land"] as Callable).call()
	signs.by_hand = false

func _log_contact(who: String, ap: AnimationPlayer, clip: String, contact: float) -> void:
	contact_log.append({"who": who, "clip": clip, "frame": Engine.get_physics_frames(), "at": ap.current_animation_position if ap.current_animation == clip else -1.0, "contact": contact})
	if contact_log.size() > 24:
		contact_log.pop_front()

# Tests and scripted scenes: the pending blow lands now, on its contact drawing.
func flush_strikes() -> void:
	while not _strike.is_empty():
		_aim.finish(player)
		_contact_now()

# One blow runs (or recovers) and two wait: the next press comes to nothing.
func strike_queue_full() -> bool:
	return (strike_pending() or _strike_gap > 0.0) and _strike_queue.size() >= STRIKE_QUEUE_MAX

func _commit_strike(dir: Vector2) -> void:
	if not player or not player.data_store or player.state == PlayerController.MoveState.HITSTUN: return
	if player.state == PlayerController.MoveState.DASH and player.dash.braking(): # a blow out of a dash begins with the brake
		player.end_dash()
	if strike_pending() or _strike_gap > 0.0 or player.state == PlayerController.MoveState.DASH:
		if not strike_queue_full():
			_strike_queue.append([dir, _tap_string_at, AtkTrace.acting])
			AtkTrace.say("queue", AtkTrace.acting, "%d waiting" % _strike_queue.size())
		else:
			AtkTrace.say("dropped", AtkTrace.acting, "one blow runs and %d wait" % _strike_queue.size())
		return
	cancel_aura_flex()
	if is_ai_counter_glinting() and ai_pending_punish == "DEFLECT_RIPOSTE":
		# The read deflects the mashed hit: zero damage to the rival, sparks and a
		# parry shockwave, but the attack button is never taken away.
		var stubborn: Node3D = primary_rival()
		if stubborn != null:
			if player.dash_vfx:
				if player.dash_vfx.has_method("trigger_parry_shockwave"):
					player.dash_vfx.call("trigger_parry_shockwave", player.global_position + Vector3(0.0, 1.0, 0.0), 1.2)
				player.dash_vfx.play_sfx(DashVFX.SFX_PARRY)
			player.trigger_hitstop(0.045, 0.4)
			trigger_impact_slash(player.global_position + (-player.camera.global_transform.basis.z) * 2.6 + Vector3(0.0, 1.2, 0.0), 42.0, 0.9)
			simulate_clash(true)
			last_combat_action = "RIPOSTE DEFLECT!!"
			return
	var slot_key := "Slot_4_Right"
	if dir.y < -0.65: slot_key = "Slot_1_Up"
	elif dir.y > 0.65: slot_key = "Slot_2_Down"
	elif dir.x < -0.65: slot_key = "Slot_3_Left"
	elif dir.x < -0.25 and dir.y < -0.25: slot_key = "Slot_5_Diag_UL"
	elif dir.x > 0.25 and dir.y < -0.25: slot_key = "Slot_6_Diag_UR"
	elif dir.y > 0.25 and absf(dir.x) > 0.25: slot_key = "Slot_7_Burst"

	var moves: Dictionary = player.data_store.move_slots
	if not moves.has(slot_key): slot_key = moves.keys()[0]
	var data: Dictionary = moves[slot_key]
	last_combat_action = slot_key
	# V9 Wave 2: the rival's guard reads the strike's shape. A Half-Swipe Feint
	# Break or a Heavy Overhead (DOWN) shatters it; everything else is caught.
	var attack_kind: String = "NORMAL"
	if feint_bonus_pending:
		attack_kind = "FEINT"
	elif slot_key == "Slot_2_Down":
		# With own numbers the third tap is a tap: a guard catches it (Dromak's grip apart). The swipe down stays the guard breaker.
		attack_kind = "TAP3" if _tap_string_at == 2 and not player.stats.is_empty() else "HEAVY"

	var fwd := -player.visual_root.global_transform.basis.z if player.visual_root else -player.global_transform.basis.z
	if player.is_locked_on and is_instance_valid(player.lock_target):
		fwd = (player.lock_target.global_position - player.global_position).normalized()
		if player.visual_root:
			player.visual_root.rotation.y = atan2(-fwd.x, -fwd.z)

	var roll_deg := float(data.get("roll_deg", 0.0))
	var heavy: bool = attack_kind == "HEAVY" or attack_kind == "TAP3" or slot_key == "Slot_7_Burst"
	var tap: int = _tap_string_at
	var move: int = FighterStats.Move.FEINT if attack_kind == "FEINT" else (FighterStats.Move.TAP1 + tap if tap >= 0 else (FighterStats.Move.HEAVY if heavy else FighterStats.Move.SWIPE))
	var wind: float = windup_s(heavy)
	if not player.is_on_floor():
		player.velocity.y = maxf(player.velocity.y, 0.0)
	player.trigger_weapon_swing(roll_deg, Color(0.98, 0.96, 0.92), false)
	var clip: String = str(player.current_anim_clip)
	if attack_kind == "FEINT":
		if _spin_side != 0:
			wind = tune("feint_spin_f", 15.0) / 60.0
			clip = _play_player_combat_clip("feint_spin" if _spin_side < 0 else "feint_spin_b", "feint_snap", 0.36)
		elif _level != 0:
			wind = tune("level_blow_f", 11.0) / 60.0
			clip = _play_player_combat_clip("sweep" if _level < 0 else "rise", "feint_snap", 0.36)
		else:
			clip = _play_player_combat_clip("feint_snap", "slash_side", 0.36)
	else:
		var fist: String = _play_melee_clip(heavy)
		clip = fist if fist != "" else clip
	if not player.is_on_floor():
		player.state = PlayerController.MoveState.AIR
		player.trigger_air_hang(0.45)

	player_habits[slot_key] = player_habits.get(slot_key, 0.0) + ai_adaptation_rate
	for k in player_habits.keys():
		if k != slot_key: player_habits[k] = maxf(0.0, player_habits[k] - 0.1)
	_begin_strike(clip, wind, _land_strike.bind(slot_key, attack_kind, fwd, move), "light" if tap >= 0 and tap < 2 else ("swipe" if move == FighterStats.Move.SWIPE else "heavy"))
	_strike["heavy"] = heavy
	_strike["move"] = move
	if _spin_side != 0 or _level < 0:
		player.slash_anim_lock = maxf(player.slash_anim_lock, wind + (0.36 if _level == 0 else 0.5)) # he comes the rest of the way round
	_strike["no"] = AtkTrace.acting
	AtkTrace.say("swing", AtkTrace.acting, "%s, lands in %.0f ms" % [clip, wind * 1000.0])

# The blow itself, on the contact drawing: sparks, sound, hitstop and damage in one tick.
func _land_strike(slot_key: String, attack_kind: String, aimed: Vector3, move: int = 0) -> void:
	var fwd: Vector3 = _aim.way(player) if _aim.target != null else aimed
	var data: Dictionary = player.data_store.move_slots[slot_key]
	_note_move(move)
	if not player.stats.is_empty():
		data = data.duplicate()
		data["dmg"] = FighterStats.damage(player.stats, move)
		var gaps: Array = player.stats["gaps_f"]
		_strike_gap = float(gaps[clampi(move - FighterStats.Move.TAP1, 0, 2)] if move <= FighterStats.Move.TAP3 else gaps[2 if move == FighterStats.Move.HEAVY else 1]) / 60.0
	var sweeps: bool = attack_kind == "FEINT" and str(player.current_anim_clip).begins_with("sweep")
	if sweeps:
		data = data.duplicate()
		data.merge({"vertical_lift": 0.0, "launch_y": 0.0, "knockback": 1.5, "dmg": float(data["dmg"]) * tune("sweep_dmg", 0.8)}, true)
	var lift := float(data.get("vertical_lift", 0.0))
	feint_bonus_pending = attack_kind == "FEINT"
	if lift != 0.0:
		player.velocity.y = player.launch_speed(lift) if lift > 0.0 else lift # C1: launches obey the apex caps (a launcher has its own ceiling)
	if lift > 4.0:
		player.state = PlayerController.MoveState.AIR
		player.trigger_air_hang(0.45)
	player.spawn_weapon_arc(float(data.get("roll_deg", 0.0)), Color(0.98, 0.96, 0.92))
	if player.dash_vfx:
		player.dash_vfx.check_destruction(player.global_position + fwd * 2.5, 4.2, fwd, slot_key == "Slot_2_Down" or slot_key == "Slot_7_Burst")
	air.string_up = move == FighterStats.Move.TAP2
	_swept = {}
	_resolve_strike(slot_key, attack_kind, fwd, data)
	if sweeps:
		_take_legs(fwd)
	feint_bonus_pending = false
	if attack_kind == "FEINT":
		if result_state.is_empty() and not str(last_combat_action).begins_with("K.O."):
			last_combat_action = "FEINT BREAK!!"
		if player.dash_vfx:
			player.dash_vfx.play_sfx("clash")
			player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.85, 0.25), 1.9)

func _resolve_strike(slot_key: String, attack_kind: String, fwd: Vector3, data: Dictionary) -> void:
	var hit_any := false
	var kind_asked: String = attack_kind
	for t in target_stats.keys():
		if is_instance_valid(t) and t is Node3D:
			var td := t as Node3D
			attack_kind = kind_asked
			if attack_kind == "TAP3":
				attack_kind = "HEAVY" if player.has_trait("grave_grip") and player.global_position.distance_to(td.global_position) <= FighterStats.GRIP_REACH_M else "NORMAL"
			# True Bone-Attached & Directional Blade Arc Check (Fixes hitting enemies behind back!)
			if not _aim.lands_on(player, td): # only what the fist can touch from here
				continue
			hit_any = true
			var s: Dictionary = target_stats[td]
			var st: int = int(s["ai_state"])

			if st == AIState.STRIKE_ACTIVE or (st == AIState.TELEGRAPH and s["state_timer"] < ai_telegraph_time * 0.5):
				last_combat_action = "DBZ / ELDEN CLASH!!"
				var push_dir := (player.global_position - td.global_position).normalized()
				player.velocity = push_dir * 12.0 + Vector3(0, 6.5, 0)
				player.trigger_air_hang(0.65)
				player.trigger_hitstop(0.065, 0.72)
				s["vel"] = -push_dir * 12.0 + Vector3(0, 6.5, 0)
				s["ai_state"] = AIState.STAGGERED
				s["state_timer"] = 0.65
				s["combo_left"] = 0
				if player.dash_vfx:
					player.dash_vfx.play_sfx("clash")
					var mid_pt := player.global_position.lerp(td.global_position, 0.5)
					player.dash_vfx.spawn_step_sigil(mid_pt + Vector3(0, 1.0, 0), Color(1.0, 0.9, 0.3), 2.2)
					player.dash_vfx.check_destruction(mid_pt, 5.5, push_dir, true)
				simulate_clash(true)
				return

			if ai_mode == AIMode.ADAPTIVE_RIVAL and player_habits.get(slot_key, 0.0) >= 0.9 and s["whiff_timer"] <= 0.0 and st != AIState.STAGGERED:
				s["ai_state"] = AIState.Z_VANISH_COUNTER
				td.global_position = player.global_position + player.global_transform.basis.z * 2.2
				s["state_timer"] = 0.35
				s["combo_left"] = 2
				if player.dash_vfx: player.dash_vfx.play_sfx("vanish")
				simulate_clash(false)
				player_habits[slot_key] = 0.0
				return

			var staggered: bool = st == AIState.STAGGERED
			var mult: float = STAGGER_FINISHER_MULT if staggered else (1.5 if s["whiff_timer"] > 0.0 else 1.0)
			if staggered:
				# The stagger window is consumed by this hit. Clearing it here (and
				# leaving a chain-lock) is what stops an infinite re-break loop.
				s["ai_state"] = AIState.IDLE
				s["state_timer"] = _attack_cooldown_for(s) * 0.6
				s["combo_left"] = 0
				s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
				s["stagger_immunity"] = STAGGER_CHAIN_LOCK
				s["guard_timer"] = 0.0
				s["combo_step"] = 0
				last_combat_action = "STAGGER FINISHER!!"
				duel_stagger_finishers += 1
				_stagger_finisher_fx(td)
			var dmg_out: float = float(data.get("dmg", 90.0)) * player.physical_strength * mult * tune("player_damage_mult", 1.0)
			# V8 Task 4: the pursuit window pays once, then it is spent.
			if pursuit_bonus_timer > 0.0:
				dmg_out *= VANISH_PURSUIT_DAMAGE_MULT
				pursuit_bonus_timer = 0.0
			var posture_out: float = float(data.get("posture", 40.0))
			if feint_bonus_pending:
				posture_out *= FEINT_POSTURE_MULT
			if flow_chain_timer > 0.0:
				posture_out *= FLOW_CHAIN_POSTURE_MULT
			# V9 Wave 3: Void Odachi 3-hit string. combo_hits counts the cuts that
			# already connected, so this cut is combo_count 3, 6, 9 ... and it
			# escalates instead of reading as one more poke.
			var combo_count: int = combo_hits + 1
			if ai_mode == AIMode.ADAPTIVE_RIVAL and combo_count > 0 and combo_count % 3 == 0:
				dmg_out *= VOID_FINISHER_MULT
				posture_out += VOID_FINISHER_POSTURE
				trigger_impact_slash(td.global_position + Vector3(0, 1.2, 0), -62.0, 1.25) # his third drawing stays: a new clip here would start after the blow
				duel_void_finishers += 1
				if result_state.is_empty():
					last_combat_action = "VOID FINISHER!!"
			# The invited Heavy keeps its posture even as a stagger finisher, or
			# the +35% would be thrown away with the rest of the broken bar.
			var invited: bool = aura_heavy_ready and attack_kind == "HEAVY"
			if invited:
				posture_out *= AURA_POSTURE_MULT
				s["stagger_immunity"] = 0.0
			apply_damage(td, dmg_out, posture_out, fwd * float(data.get("knockback", 6.0)) + Vector3(0, float(data.get("launch_y", 0.0)), 0), mult > 1.0, attack_kind)
			if staggered and not invited and float(s["hp"]) > 0.0:
				s["posture"] = 0.0
			if invited:
				aura_heavy_ready = false
				aura_flash_frames = 1
				if staggered:
					s["stagger_immunity"] = STAGGER_CHAIN_LOCK

	if hit_any:
		player._air_dashes = 0
	elif attack_kind == "HEAVY" and player.has_trait("fault_line") and player.global_position.y < 1.6:
		_note_move(FighterStats.Move.CRACK)
		_send_fault_line("player", player.global_position, fwd, FighterStats.damage(player.stats, FighterStats.Move.CRACK) * player.physical_strength * tune("player_damage_mult", 1.0))
	if not hit_any:
		last_combat_action = slot_key + " (WHIFF)"
		# V9 Wave 2: a whiffed swing is neutral lost, so the rival side-steps
		# and immediately contests the space it was just given.
		_on_player_whiff()

var _swept: Dictionary = {} # who was struck by the blow that lands now, and whether he had it covered

# The low sweep has hit: his feet go up, his back goes down (his own drawings, or the old way of falling), and he has to get up.
func _take_legs(fwd: Vector3) -> void:
	for t in _swept:
		var s: Dictionary = target_stats[t]
		if bool(_swept[t]) or int(s["ai_state"]) == AIState.DEAD or s.has("on_floor"):
			continue
		s.erase("face_then")
		straighten(t, s)
		s["react_clip"] = false
		s["drop_s"] = 0.0
		if own_body(s) != null and own_body(s).has_animation("swept"):
			t.global_position.y = maxf(t.global_position.y, 1.10)
			s["vel"] = fwd * 1.2 + Vector3.UP * 3.6
			own_body(s).stop(true)
			own_body(s).play("swept")
			own_body(s).seek(0.0, true)
		if int(s["ai_state"]) != AIState.STAGGERED:
			s["ai_state"] = AIState.LAUNCHED
		s["state_timer"] = maxf(float(s["state_timer"]), 1.25)
		s["combo_left"] = 0
		last_combat_action = "SWEPT OFF HIS FEET!"

func apply_damage(t: Node3D, dmg: float, post_dmg: float, launch_vec: Vector3 = Vector3.ZERO, crit: bool = false, attack_kind: String = "NORMAL") -> void:
	if not target_stats.has(t): return
	var s: Dictionary = target_stats[t]
	if int(s.get("ai_state", AIState.IDLE)) == AIState.DEAD: return
	dmg *= signs.edge(self)

	# V9 Wave 2 active guard: a frontal, non-feint, non-heavy strike is caught on
	# the rival's blade for 0.25x HP and a fraction of the posture. A Half-Swipe
	# Feint Break, a Heavy Overhead (DOWN) or an Air Meteor Slam shatters it.
	var blocked: bool = false
	if ai_mode == AIMode.ADAPTIVE_RIVAL and float(s.get("guard_timer", 0.0)) > 0.0:
		if (attack_kind == "FEINT" and float(s.get("reads_s", 0.0)) <= 0.0) or attack_kind == "HEAVY" or attack_kind == "AIR_SLAM" or not _rival_guards_front(t):
			s["guard_timer"] = 0.0
			s["combo_step"] = 0
			# V9 Wave 3: breaking the block opens a crisp 0.85 s GUARD SHATTERED
			# punish window instead of just removing the guard.
			s["guard_shattered_timer"] = RIVAL_GUARD_SHATTER_TIME
			if result_state.is_empty():
				last_combat_action = "GUARD SHATTERED!!"
			_boss_anim(s, "guard_sway")
			if player and player.dash_vfx:
				player.dash_vfx.play_sfx("shatter")
				player.dash_vfx.spawn_step_sigil(t.global_position + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.62, 0.25), 1.4)
				if player.dash_vfx.has_method("spawn_rival_glint_ring"):
					player.dash_vfx.call("spawn_rival_glint_ring", t.global_position + Vector3(0.0, 1.1, 0.0), true)
		else:
			if _rival_trait(s, "aureate_cage") and player != null and not player.is_defeated:
				player.take_damage(minf(dmg * FighterStats.CAGE_SHARE, maxf(0.0, player.hp - 1.0)), "light_hit") # a block never kills
			elif _rival_trait(s, "clean_read"):
				s["state_timer"] = maxf(0.0, float(s["state_timer"]) - 0.3) # reads the blow and answers sooner
			dmg *= RIVAL_GUARD_DAMAGE_MULT
			post_dmg *= RIVAL_GUARD_POSTURE_MULT
			blocked = true
	_swept[t] = blocked
	if blocked and attack_kind == "FEINT": # he had it covered: his feet stay where they are
		launch_vec = launch_vec * Vector3(0.5, 0.0, 0.5)
	# Every cut inside the punish window pays 1.25x. The shattering hit itself is
	# not doubled, so a feint break still reads as one clean full-damage cut.
	if float(s.get("guard_shattered_timer", 0.0)) > 0.0 and attack_kind != "FEINT" and attack_kind != "HEAVY" and attack_kind != "AIR_SLAM":
		dmg *= RIVAL_GUARD_SHATTER_DAMAGE_MULT

	if player != null and not player.pvp_rules:
		var tst: Dictionary = _trait_state(s)
		dmg *= FighterTraits.scale(s.get("stats", {}), player.stats, tst, attack_kind == "HEAVY", float(s["hp"]) / maxf(1.0, float(s["max_hp"])))
		FighterTraits.landed(player.stats, tst, attack_kind == "HEAVY")
		if dmg >= float(s["hp"]) and FighterTraits.survives(s.get("stats", {}), tst):
			dmg = float(s["hp"]) - 1.0
	s["hp"] = maxf(1.0 if player != null and player.pvp_rules else 0.0, s["hp"] - dmg) # linked: the other phone owns its health and its KO
	# A stagger finisher leaves a short chain-lock so posture cannot be re-broken
	# on the very next hit.
	if float(s.get("stagger_immunity", 0.0)) <= 0.0:
		s["posture"] = minf(s["max_posture"], s["posture"] + post_dmg * tune("posture_damage_mult", 1.0))
	s["hit_flash"] = 0.16
	s["vel"] = launch_vec
	if str(s.get("telegraph_kind", "")) == CloseFight.GRAB and not blocked: # a blow is faster than his open hands
		_rival_stand_down(s)
		s["ai_state"] = AIState.STAGGERED
		s["state_timer"] = 0.45
		s["vel"] = launch_vec
	var heavy_blow: bool = crit or dmg >= DENT_HEAVY_DAMAGE or attack_kind == "HEAVY" or attack_kind == "AIR_SLAM"
	_face_now = _face_contact(t, blocked) if player != null else {}
	if player != null and not blocked:
		_ask_trick(t, s, attack_kind, crit, heavy_blow)
	_dent_rival(t, heavy_blow)
	_react(t, s, launch_vec, heavy_blow, blocked)
	var on_face: bool = not _face_now.is_empty()
	var face_side: int = int(_face_now.get("side", 9))
	_face_now = {}
	if player != null and player.get("fight_director") != null:
		var away: Vector3 = launch_vec if launch_vec.length_squared() > 0.1 else t.global_position - player.global_position
		player.fight_director.impacts.hit(t.global_position + Vector3(0, 1.2, 0), away, heavy_blow, s["hp"] <= 0.0)
		if not blocked:
			var from: Vector3 = player.global_position - t.global_position
			player.fight_director.gore.struck(_rival_model_root(t), t.global_position + (from * Vector3(1.0, 0.0, 1.0)).normalized() * 0.16 + Vector3(randf_range(-0.2, 0.2), randf_range(0.1, 0.5), 0.0), heavy_blow, face_side)
			if heavy_blow and s["hp"] <= 0.0:
				player.fight_director.gore.break_bone(t, 0.0)
	if player:
		# Damage-scaled hitstop: light hits snap, heavy hits hang.
		player.hit_feel("ko" if s["hp"] <= 0.0 else ("heavy" if heavy_blow else "light"), t.global_position - player.global_position, 2.0 if signs.foreign and s["hp"] > 0.0 else -1.0)
		if heavy_blow and not signs.foreign:
			player.a4_impact_frame()
	_pop_damage_number(t.global_position + Vector3(0, 1.7, 0), dmg, Color(1.0, 0.92, 0.35) if crit else Color(1.0, 0.86, 0.45), crit)
	if crit:
		trigger_impact_slash(t.global_position + Vector3(0, 1.2, 0), -35.0, 1.0)
	_bump_combo()
	var plated: bool = _rival_trait(s, "ember_plate") and int(s["ai_state"]) == AIState.TELEGRAPH and str(s.get("telegraph_kind", "")) == BOSS_TELEGRAPH_UNBLOCKABLE and int(s.get("plate_seq", -1)) != int(s.get("telegraph_seq", 0))
	if plated: # Ember Plate: the first hit does not stop his heavy
		s["plate_seq"] = int(s.get("telegraph_seq", 0))
		s["vel"] = Vector3.ZERO
	elif launch_vec.y > 6.0 or launch_vec.length() > 14.0:
		if launch_vec.y > 6.0:
			s["vel"].y = player.launch_speed(launch_vec.y) if player != null else launch_vec.y # both fly by the same rule
			_air_pair_s = 0.9
		s["ai_state"] = AIState.LAUNCHED
		s["state_timer"] = 0.75
		s["combo_left"] = 0
		if not on_face: # struck in the face he keeps the pose the blow found him in until the stop is over
			_boss_anim(s, "guard_sway")
	if player and player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_GUARD if blocked else _blow_cue(heavy_blow, on_face))
		if not hush:
			player.dash_vfx.spawn_step_sigil(t.global_position + Vector3(0, 1.0, 0), Color(1.0, 0.85, 0.2), 1.3)
		player.dash_vfx.check_destruction(t.global_position, 4.5, launch_vec, launch_vec.y < -6.0)
	if player != null:
		if attack_kind == "AIR_SLAM":
			player.moment("air_slam")
		elif launch_vec.y > 8.0:
			player.moment("launch")
		elif heavy_blow and not hush:
			player.moment("heavy_hit")
	var below_half: bool = s["hp"] <= float(s["max_hp"]) * BOSS_PHASE2_HP_RATIO
	if s["hp"] <= 0.0:
		_kill_rival(t, s)
	elif int(s.get("boss_phase", 1)) == 1 and tune_bool("boss_phase2_enabled", true) and below_half:
		_awaken_phase_two(t, s)
	elif s["posture"] >= s["max_posture"]:
		# Posture break is a reward window, NOT a full heal + reset (that made the
		# boss effectively immortal and the fight unwinnable).
		trigger_impact_slash(t.global_position + Vector3(0, 1.3, 0), 18.0, 1.15)
		_boss_anim(s, "guard_sway")
		_break_posture(s, "POSTURE BREAK — FREE HIT WINDOW!")
		if player and player.dash_vfx:
			player.dash_vfx.play_sfx("shatter")

# The teaching fight: his fall opens no gate and counts for no record.
var practice: bool = false

func _kill_rival(t: Node3D, s: Dictionary) -> void:
	clear_input_buffer()
	if player != null and is_instance_valid(t):
		player.fx_hit_flash(_rival_model_root(t), "ko")
		player.moment("ko")
	s["hp"] = 0.0
	s["posture"] = 0.0
	s["ai_state"] = AIState.DEAD
	s["state_timer"] = 999.0
	s["combo_left"] = 0
	_reset_rival_string_state(s)
	_boss_anim(s, "ko_collapse" if own_body(s) == null else "fly")
	s["react_clip"] = false
	s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
	s["stagger_immunity"] = 0.0
	trigger_impact_slash(t.global_position + Vector3(0, 1.4, 0), -28.0, 1.35)
	var ko_dir := (t.global_position - player.global_position).normalized() if player else Vector3.BACK
	s["vel"] = ko_dir * 16.0 + Vector3(0, 11.5, 0)
	last_combat_action = "K.O. — %s IS DOWN!" % str(s.get("boss_name", "RIVAL"))
	if player and player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_KO)
		player.dash_vfx.check_destruction(t.global_position, 6.0, Vector3.UP, true)
		player.dash_vfx.spawn_step_sigil(t.global_position + Vector3(0, 1.0, 0), Color(1.0, 0.9, 0.3), 3.0)
	# V6 Task 2B + 6: the KO opens this region's flag, then the duel is graded and
	# the regional clear is written through world_story (merged story_state save).
	var region: int = 0
	var flag: String = ""
	if player and player.has_method("current_region_index"):
		region = int(player.call("current_region_index"))
	if player and player.has_method("unlock_shortcut_for_region") and not practice:
		flag = str(player.call("unlock_shortcut_for_region", region))
	var rank_info: Dictionary = compute_duel_rank()
	var mastery: Dictionary = {}
	var unlock_note: String = ""
	var region_title: String = ""
	var mgr: Node = null
	if player and player.has_method("story_manager"):
		mgr = player.call("story_manager") as Node
	if player:
		var titles: Array = player.SHORTCUT_REGION_BANNERS
		if not titles.is_empty():
			region_title = str(titles[clampi(region, 0, titles.size() - 1)])
	var origin_id: String = ""
	var origin_title: String = ""
	var story_rival: bool = bool(s.get("story_override", false))
	var rival_name: String = str(s.get("boss_name", "RIVAL"))
	if mgr != null:
		var raw_origin = mgr.get("active_origin_id")
		if typeof(raw_origin) == TYPE_STRING:
			origin_id = raw_origin
		if mgr.has_method("active_origin_title"):
			origin_title = str(mgr.call("active_origin_title"))
		if mgr.has_method("region_clear_note"):
			unlock_note = str(mgr.call("region_clear_note", region))
		if mgr.has_method("record_region_victory") and not practice:
			var raw_mastery = mgr.call("record_region_victory", region, str(rank_info["rank"]), float(rank_info["elapsed"]), origin_id, story_rival, rival_name)
			if typeof(raw_mastery) == TYPE_DICTIONARY:
				mastery = raw_mastery
	last_victory_summary = {
		"region": region,
		"region_title": region_title,
		"rank": str(rank_info["rank"]),
		"score": int(rank_info["score"]),
		"elapsed": float(rank_info["elapsed"]),
		"damage_taken": float(rank_info["damage_taken"]),
		"parries": int(rank_info["parries"]),
		"finishers": int(rank_info["finishers"]),
		"vanish_pursuits": int(rank_info.get("vanish_pursuits", duel_vanish_pursuits)),
		"unlock_note": unlock_note,
		"best_rank": str(mastery.get("best_rank", "")),
		"clears": int(mastery.get("clears", 0)),
		"origin_id": origin_id,
		"origin_title": origin_title,
		"story_rival": story_rival,
		"best_origin": str(mastery.get("best_origin", "")),
		"cleared_origins": mastery.get("cleared_origins", []),
		"story_rivals_defeated": int(mgr.call("story_rivals_defeated_count")) if (mgr != null and mgr.has_method("story_rivals_defeated_count")) else 0,
	}
	if not flag.is_empty() and not unlock_note.is_empty():
		last_combat_action = "K.O. — %s IS DOWN! %s" % [str(s.get("boss_name", "RIVAL")), unlock_note]
	simulate_clash(true)
	result_state = "VICTORY"
	_start_slowmo()

func reset_duel() -> void:
	clear_input_buffer()
	air.reset()
	half.drop()
	close.reset(self)
	signs.reset(self)
	if player != null:
		player.tricks.reset()
	_answer = {}
	_cancel_strike()
	_fault_lines.clear()
	_strike_gap = 0.0
	_face_open = []
	for t in target_stats:
		(target_stats[t] as Dictionary).erase("face_then")
	A4Anim.clear_all(get_tree())
	if player != null and player.get("fight_director") != null:
		player.fight_director.reset_beat()
	cancel_aura_flex()
	aura_heavy_ready = false
	aura_flash_frames = 0
	_j_deferred = false
	if is_spell_weaving():
		_end_dual_cast(false)
	cast_hold_time = 0.0
	parry_window_timer = 0.0
	deflect_recovery_timer = 0.0
	riposte_timer = 0.0
	riposte_target = null
	_reset_duel_metrics()
	result_state = ""
	combo_hits = 0
	# A retry is a fresh encounter: phase 1, no telegraph, no stagger debt.
	boss_phase = 1
	telegraph_kind = BOSS_TELEGRAPH_NONE
	phase2_awakenings = 0
	combo_timer = 0.0
	hurt_vignette_timer = 0.0
	force_time_scale_normal()
	_parry_chain_ms = 0.0
	_ink_cooldown_ms = 0.0
	for t in target_stats.keys():
		if not is_instance_valid(t) or not (t is Node3D): continue
		var td := t as Node3D
		var s: Dictionary = target_stats[td]
		_stand_up(td, s)
		s["burn_t"] = 0.0 # a new round burns nobody
		s["slow_t"] = 0.0
		s["hp"] = s["max_hp"]
		s["trait_state"] = FighterTraits.fresh()
		s["posture"] = 0.0
		s["ai_state"] = AIState.IDLE
		s["state_timer"] = 1.0
		s["vel"] = Vector3.ZERO
		s["combo_left"] = 0
		s["whiff_timer"] = 0.0
		s["hit_flash"] = 0.0
		s["boss_phase"] = 1
		s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
		s["stagger_immunity"] = 0.0
		s["telegraph_seq"] = 0
		_reset_rival_string_state(s)
		td.global_position = s.get("home_pos", td.global_position)
		td.rotation = Vector3.ZERO
		_boss_anim(s, "idle")
	if player:
		player.revive(Vector3(0, 1, 0))
		if not player.is_locked_on:
			player.toggle_lock_on()
	last_combat_action = "DUEL RESET — ROUND 2"

# angle_deg is the screen-space tilt of the bisect line; flash scales the white
# frame. Both are cosmetic, so a crit and a KO can read differently.
func trigger_impact_slash(world_pos: Vector3, angle_deg: float = -35.0, flash: float = 1.0, always: bool = false) -> void: # always = his own big arts
	if hush or (player != null and (player.sparkle() <= 0.0 or (not always and not player.tricks.on("slash")))):
		return
	impact_slash_pos_3d = world_pos
	impact_slash_angle = deg_to_rad(angle_deg + randf_range(-7.0, 7.0))
	impact_slash_timer = IMPACT_SLASH_TIME
	impact_flash_scale = clampf(flash, 0.4, 1.6)
	impact_flash_timer = maxf(impact_flash_timer, 0.045)
	# Drawn on the player's CanvasLayer so the slash sits above the 3D world and
	# above the HUD, instead of inside the DevStudio Control's _draw().
	if player and player.dash_vfx:
		player.dash_vfx.trigger_screen_slash(world_pos, angle_deg, flash)

func simulate_clash(is_super: bool) -> void:
	clash_tension += 1
	if is_super or clash_tension >= 3:
		clash_tension = 0
		if player != null:
			player.moment("clash")
		if impact_frame_cooldown <= 0.0:
			impact_flash_timer = 0.055
			impact_frame_cooldown = 1.5
		if player != null:
			player.fx_light_pulse(player.global_position + Vector3(0.0, 1.3, 0.0), Color(1.0, 0.9, 0.55), 1.3, 0.1)

# Every signature move routes through the hero's guarded clip picker, so a rig
# that does not own Brave's newest bake silently falls back instead of erroring.
func _play_player_combat_clip(preferred: String, fallback: String, lock_sec: float) -> String:
	if player == null or not player.has_method("play_combat_clip"):
		return ""
	return str(player.call("play_combat_clip", preferred, fallback, lock_sec))

# The rival is drawn on the same anime cadence as the hero.
func _tick_rival_pose_steps(delta: float) -> void:
	if player == null:
		return
	for t in target_stats.keys():
		var ap = (target_stats[t] as Dictionary).get("anim", null)
		if is_instance_valid(ap) and ap is AnimationPlayer:
			var rival_state: int = int((target_stats[t] as Dictionary).get("ai_state", AIState.IDLE))
			if rival_state != AIState.TELEGRAPH and rival_state != AIState.STRIKE_ACTIVE and not bool((target_stats[t] as Dictionary).get("net_swing", false)):
				ContactSync.release(ap) # staggered, launched or done: nothing is winding up any more
			var rival_impact: bool = rival_state == AIState.STAGGERED or rival_state == AIState.STRIKE_ACTIVE or rival_state == AIState.LAUNCHED
			air.floats(self, t as Node3D, target_stats[t])
			player._step_anime_pose(ap as AnimationPlayer, delta, rival_impact)
		# A VRM rival blinks and reacts like the player does (stepped, 12 Hz).
		var model: Variant = (target_stats[t] as Dictionary).get("weapon", null)
		if is_instance_valid(model) and model is Node and player.VrmFighter.is_fighter(model):
			player.VrmFighter.tick_expression(player, model, delta, player.VrmFighter.rival_expression(int((target_stats[t] as Dictionary).get("ai_state", AIState.IDLE))), player.global_position + Vector3(0.0, 1.4, 0.0))

# Block M2: intros at the start of a menu fight, and the rival's win pose when the player falls.
func play_intros() -> void:
	player.play_intro()
	var td: Node3D = primary_rival()
	if td != null:
		_boss_anim(target_stats[td], "intro")

func _tick_win_pose() -> void:
	if result_state != "DEFEAT":
		return
	var td: Node3D = primary_rival()
	var ap: Variant = (target_stats[td] as Dictionary).get("anim", null) if td != null else null
	if is_instance_valid(ap) and ap is AnimationPlayer and (ap as AnimationPlayer).has_animation("win_pose") and (ap as AnimationPlayer).assigned_animation != "win_pose":
		(ap as AnimationPlayer).play("win_pose")

func _boss_anim(s: Dictionary, anim_name: String) -> void:
	var ap = s.get("anim", null)
	if s.has("on_floor") and anim_name in ["idle", "fist_idle", "guard_sway", "walk_prowl", "run_stride"] and own_body(s) != null and (ap as AnimationPlayer).is_playing():
		return # he gets up first
	if ap is AnimationPlayer and (ap as AnimationPlayer).assigned_animation in ["air_limp", "land"] and anim_name in AirFight.STANDS and (ap as AnimationPlayer).is_playing():
		return # he hangs in the air, or he is just landing
	if ap is AnimationPlayer and (ap as AnimationPlayer).has_animation(anim_name):
		(ap as AnimationPlayer).play(anim_name)

func _move_body(td: Node3D, vel: Vector3, delta: float, pushed: bool = false) -> void:
	# CharacterBody3D enemies must respect arena geometry (they used to walk through
	# pillars because the code wrote global_position directly).
	if td is CharacterBody3D:
		var cb := td as CharacterBody3D
		# A water-slowed rival walks slowly; a knocked-back one still flies.
		if magic != null and target_stats.has(td) and not pushed:
			var st: Dictionary = target_stats[td]
			if int(st.get("ai_state", 0)) != AIState.LAUNCHED and int(st.get("ai_state", 0)) != AIState.RAGDOLL_KO:
				vel *= FighterTraits.speed(st.get("trait_state", {}))
				vel *= magic.slow_factor(st)
		cb.velocity = vel
		cb.move_and_slide()
	else:
		td.global_position += vel * delta

# --- V9 Wave 2: the rival's neutral game ------------------------------------
# A rival only blocks what it can see: the guard test is a facing dot product.
func _rival_guards_front(t: Node3D) -> bool:
	if player == null:
		return false
	var to_player: Vector3 = player.global_position - t.global_position
	to_player.y = 0.0
	if to_player.length_squared() < 0.01:
		return true
	var facing: Vector3 = -t.global_transform.basis.z
	facing.y = 0.0
	if facing.length_squared() < 0.01:
		return true
	return facing.normalized().dot(to_player.normalized()) > RIVAL_GUARD_FRONTAL_DOT

# Free Roam / passive mode: drop every Wave 2 clock and any live aggression, so
# a player walking the arena is never chased, dashed at or feinted.
func _rival_stand_down(s: Dictionary) -> void:
	s["guard_timer"] = 0.0
	s["gap_cd"] = 0.0
	s["evade_cd"] = 0.0
	s["feint_pending"] = false
	s["feint_done"] = true
	var st: int = int(s.get("ai_state", AIState.IDLE))
	if st == AIState.PURSUIT or st == AIState.TELEGRAPH or st == AIState.STRIKE_ACTIVE:
		s["ai_state"] = AIState.IDLE
		s["state_timer"] = _attack_cooldown_for(s)
		s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
		s["combo_step"] = 0
	var still: Vector3 = s["vel"]
	still.x = 0.0
	still.z = 0.0
	s["vel"] = still

# Neutral tick: guard up while waiting, a committed gap-close dash from range, a
# circle-strafe while that dash recharges, then a 2-3 hit directional string.
func _rival_neutral_tick(td: Node3D, s: Dictionary, delta: float, dist: float, to_p: Vector3) -> void:
	if player == null:
		return
	s["threat_tier"] = _rival_threat_tier(s)
	var tier: int = int(s["threat_tier"])
	var cadence: float = _boss_cadence(s)
	# V10 Wave 3.5: the rival studies what the player actually throws. Read once
	# per tick, so the whole bias stays well under 0.05 ms.
	var habit_dom: String = _habit_dominant() if tune_bool("ai_habit_adapt_enabled", true) else "BALANCED"
	var flat_dir: Vector3 = Vector3(to_p.x, 0.0, to_p.z)
	if flat_dir.length_squared() < 0.01:
		flat_dir = Vector3.FORWARD
	flat_dir = flat_dir.normalized()

	if dist <= RIVAL_GAP_CLOSE_DIST + 0.3:
		# In reach and still recovering: hold guard instead of standing idle.
		# A feint-heavy player gets a baited, half-open front instead of a wall.
		if habit_dom != "FEINT" and float(s.get("guard_timer", 0.0)) <= 0.0 and float(s["state_timer"]) > 0.0:
			s["guard_timer"] = _rival_guard_clock(RIVAL_GUARD_TIME)
			_boss_anim(s, "guard_sway")
		if float(s["state_timer"]) <= 0.0:
			s["ai_state"] = AIState.IDLE
			s["guard_timer"] = 0.0
			s["combo_step"] = 0
			var link_cap: int = 3 if tier >= 3 else 2
			if rival_phase >= 2:
				link_cap = mini(3, link_cap + 1)
			s["combo_left"] = link_cap
			if close.he_reaches(self, td, s):
				return
			_begin_telegraph(s, td)
			return
		if dist > 1.8:
			_move_body(td, flat_dir * RIVAL_SETTLE_SPEED * cadence, delta)
		return

	# Rival Gap-Close Dash: a committed lunge, never a slow drift into blade reach.
	if float(s.get("gap_cd", 0.0)) <= 0.0:
		s["gap_cd"] = RIVAL_GAP_CLOSE_COOLDOWN
		s["ai_state"] = AIState.PURSUIT
		s["guard_timer"] = 0.0
		s["vel"] = flat_dir * RIVAL_GAP_CLOSE_SPEED * cadence * _rival_overdrive_speed() * _rival_num(s, "run", 16.0)
		if _rival_trait(s, "second_wind") and not bool(s.get("wind_used", false)):
			s["gap_cd"] = 0.35 # Second Wind: one more dash right behind the first
			s["wind_used"] = true
		else:
			s["wind_used"] = false
		_boss_anim(s, "dash_lunge")
		if player.dash_vfx:
			player.dash_vfx.play_sfx("vanish")
			player.dash_vfx.spawn_cel_smoke(td.global_position + Vector3(0.0, 1.0, 0.0), 4, -flat_dir, 0.9)
			if player.dash_vfx.has_method("spawn_afterimage"):
				player.dash_vfx.call("spawn_afterimage", td.global_transform, Color(0.55, 0.72, 1.0), 0.7)
		return

	# Dash recharging: circle-strafe so the rival is never a static target.
	var tangent: Vector3 = Vector3(-flat_dir.z, 0.0, flat_dir.x)
	var sweep_sign: float = 1.0 if int(s.get("telegraph_seq", 0)) % 2 == 0 else -1.0
	var strafe: Vector3 = (tangent * sweep_sign * 0.7 + flat_dir * 0.5).normalized()
	_move_body(td, strafe * RIVAL_STRAFE_SPEED * cadence * _rival_num(s, "run", 16.0), delta)
	s["ai_state"] = AIState.PURSUIT

# A 0.18 s Rival Feint: the wind-up is cancelled into a side-step slash, so the
# player has to read the model instead of reflex-parrying the gold cue.
func _rival_feint_cancel(td: Node3D, s: Dictionary, to_p: Vector3) -> void:
	s["feint_done"] = true
	s["feint_pending"] = false
	var flat_dir: Vector3 = Vector3(to_p.x, 0.0, to_p.z)
	if flat_dir.length_squared() < 0.01:
		flat_dir = Vector3.FORWARD
	flat_dir = flat_dir.normalized()
	var side: Vector3 = Vector3(-flat_dir.z, 0.0, flat_dir.x)
	if int(s.get("telegraph_seq", 0)) % 2 == 0:
		side = -side
	var dest: Vector3 = td.global_position + side * 1.6 + flat_dir * 0.6
	td.global_position = player.keep_inside_arena(Vector3(dest.x, td.global_position.y, dest.z))
	s["ai_state"] = AIState.STRIKE_ACTIVE
	s["state_timer"] = RIVAL_FEINT_TIME
	s["strike_hit_done"] = false
	s["telegraph_kind"] = BOSS_TELEGRAPH_PARRIABLE
	s["guard_timer"] = 0.0
	s["vel"] = flat_dir * 18.0 * _boss_cadence(s)
	_rival_windup(s, "slash_side", RIVAL_FEINT_TIME)
	if player and player.dash_vfx:
		player.dash_vfx.play_sfx("vanish")
		player.dash_vfx.spawn_cel_smoke(td.global_position + Vector3(0.0, 1.0, 0.0), 3, side, 0.8)
		player.dash_vfx.spawn_step_sigil(td.global_position + Vector3(0.0, 1.0, 0.0), Color(0.98, 0.72, 0.22), 1.2)
	if result_state.is_empty():
		last_combat_action = "RIVAL FEINT!"

# The player missed: the rival side-steps the recovery and immediately contests
# neutral instead of politely waiting for the next swing.
func _on_player_whiff() -> void:
	if ai_mode != AIMode.ADAPTIVE_RIVAL or free_roam_passive:
		return
	if player == null or player.is_defeated:
		return
	var td: Node3D = primary_rival()
	if td == null or not target_stats.has(td):
		return
	var s: Dictionary = target_stats[td]
	var st: int = int(s.get("ai_state", AIState.IDLE))
	if st == AIState.DEAD or st == AIState.RAGDOLL_KO or st == AIState.STAGGERED:
		return
	# Never cancel its own live swing into a dodge.
	if st == AIState.TELEGRAPH or st == AIState.STRIKE_ACTIVE:
		return
	if float(s.get("evade_cd", 0.0)) > 0.0:
		return
	# A feint-heavy player is answered with more Evasive Side-Steps, not blocks.
	var evade_wait: float = RIVAL_EVADE_COOLDOWN
	if tune_bool("ai_habit_adapt_enabled", true) and _habit_dominant() == "FEINT":
		evade_wait *= 0.55
	s["evade_cd"] = evade_wait
	var away: Vector3 = td.global_position - player.global_position
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3.FORWARD
	away = away.normalized()
	var side: Vector3 = Vector3(-away.z, 0.0, away.x)
	if int(s.get("telegraph_seq", 0)) % 2 == 0:
		side = -side
	var dest: Vector3 = td.global_position + side * RIVAL_EVADE_DIST - away * 0.6
	td.global_position = player.keep_inside_arena(Vector3(dest.x, td.global_position.y, dest.z))
	s["gap_cd"] = 0.0
	s["guard_timer"] = _rival_guard_clock(RIVAL_GUARD_TIME)
	s["ai_state"] = AIState.PURSUIT
	s["state_timer"] = 0.0
	_boss_anim(s, "dash_lunge")
	if player.dash_vfx:
		player.dash_vfx.play_sfx("vanish")
		player.dash_vfx.spawn_cel_smoke(td.global_position + Vector3(0.0, 1.0, 0.0), 4, -side, 0.9)
		if player.dash_vfx.has_method("spawn_afterimage"):
			player.dash_vfx.call("spawn_afterimage", td.global_transform, Color(0.85, 0.9, 1.0), 0.6)
	if result_state.is_empty():
		last_combat_action = "RIVAL SIDE-STEP!"

# How far his state leans him as a whole. A drawn body goes there over a few pictures, it does not jump.
const TIP_S: float = 420.0 # degrees a second

func _tip(td: Node3D, s: Dictionary, deg: float, delta: float) -> void:
	td.rotation.x = deg_to_rad(deg) if own_body(s) == null else move_toward(td.rotation.x, deg_to_rad(deg), deg_to_rad(TIP_S) * delta)

func _update_enemy_ai(td: Node3D, s: Dictionary, delta: float, is_active_duelist: bool) -> void:
	if not player or player.hitstop_timer > 0.0: return
	_tick_reaction(td, s, delta)
	if s["ai_state"] == AIState.DEAD:
		_lay_down(td, s, delta)
		return
	var to_p := player.global_position - td.global_position
	var flat_to_p := Vector2(to_p.x, to_p.z)
	var dist := to_p.length()

	if flat_to_p.length_squared() > 0.05 and not s.has("on_floor"): # nobody turns towards the other one on his back
		td.rotation.y = lerp_angle(td.rotation.y, atan2(-to_p.x, -to_p.z), 12.0 * delta)

	var dmat: StandardMaterial3D = s["mat"]
	var wp: Node3D = s.get("weapon", null)
	if s["hit_flash"] > 0.0:
		dmat.albedo_color = Color(1.0, 1.0, 1.0)
	elif s["ai_state"] == AIState.TELEGRAPH:
		# Gold/white = parriable, crimson = the unblockable sanctum slam.
		dmat.albedo_color = BOSS_TELEGRAPH_PARRIABLE_COL if str(s.get("telegraph_kind", "NONE")) == BOSS_TELEGRAPH_PARRIABLE else BOSS_TELEGRAPH_UNBLOCKABLE_COL
		_tip(td, s, 18.0, delta)
		if wp and wp.name == "DummyWeaponPivot": wp.rotation_degrees = Vector3(75.0, -35.0, -65.0)
	elif s["ai_state"] == AIState.STRIKE_ACTIVE:
		dmat.albedo_color = Color(1.0, 0.88, 0.25)
		_tip(td, s, -24.0, delta)
		if wp and wp.name == "DummyWeaponPivot": wp.rotation_degrees = Vector3(-85.0, 25.0, 40.0)
	elif s["ai_state"] == AIState.RAGDOLL_KO or s["ai_state"] == AIState.DEAD:
		dmat.albedo_color = Color(1.0, 0.45, 0.15)
		td.rotation.x += 11.0 * delta
		td.rotation.z += 8.5 * delta
	elif s["ai_state"] == AIState.STAGGERED or s["ai_state"] == AIState.BAITED_WHIFF:
		dmat.albedo_color = Color(0.3, 0.85, 1.0)
		_tip(td, s, 0.0 if own_body(s) != null and (s.has("on_floor") or close.owns(td)) else 14.0, delta)
		td.rotation.z = 0.0
		if wp and wp.name == "DummyWeaponPivot": wp.rotation_degrees = Vector3(15.0, 0.0, -80.0)
	else:
		dmat.albedo_color = Color(0.22, 0.24, 0.30)
		_tip(td, s, 0.0, delta)
		td.rotation.z = 0.0
		if wp and wp.name == "DummyWeaponPivot": wp.rotation_degrees = Vector3(35.0, 0.0, -20.0)

	if is_active_duelist and not player.pvp_rules and int(s["ai_state"]) != AIState.DEAD:
		s["hp"] = minf(float(s["max_hp"]), FighterTraits.tick(s.get("stats", {}), _trait_state(s), float(s["hp"]), float(s["max_hp"]), delta))
	if ai_mode == AIMode.STATIC_BAG or not is_active_duelist:
		return
	if free_roam_passive:
		_rival_stand_down(s)
		return

	# V9 Wave 2 clocks: guard, gap-close, evasion and feint all tick at 60 Hz.
	for clock_key in RIVAL_CLOCK_KEYS:
		if float(s.get(clock_key, 0.0)) > 0.0:
			s[clock_key] = maxf(0.0, float(s[clock_key]) - delta)

	# Neutral posture regen: an unpressured rival rebuilds guard integrity, so a
	# couple of lucky pokes can no longer end a duel on their own.
	if ai_mode == AIMode.ADAPTIVE_RIVAL and float(s["posture"]) > 0.0 and int(s["ai_state"]) != AIState.STAGGERED and float(s.get("stagger_immunity", 0.0)) <= 0.0:
		var regen: float = RIVAL_POSTURE_REGEN_UNPRESSURED if dist > RIVAL_UNPRESSURED_DIST else RIVAL_POSTURE_REGEN_IDLE
		s["posture"] = maxf(0.0, float(s["posture"]) - regen * delta)

	s["state_timer"] -= delta
	if str(s.get("swing_clip", "")) != "" and int(s["ai_state"]) in [AIState.TELEGRAPH, AIState.STRIKE_ACTIVE]:
		_pose_rival_swing(s, delta)
	match int(s["ai_state"]):
		AIState.IDLE, AIState.PURSUIT:
			if _rival_leash(td, s, delta):
				pass
			elif ai_mode == AIMode.ADAPTIVE_RIVAL:
				_rival_neutral_tick(td, s, delta, dist, to_p)
			elif dist > 4.2 and dist < 38.0:
				s["ai_state"] = AIState.PURSUIT
				var move_dir := to_p.normalized()
				var spd := 11.0 * _boss_cadence(s)
				_move_body(td, Vector3(move_dir.x, 0.0, move_dir.z) * spd, delta)
				if player.global_position.y - td.global_position.y > 2.0:
					s["vel"].y = 14.0
				elif dist <= 4.5 and s["state_timer"] <= 0.0:
					s["combo_left"] = 2
					_begin_telegraph(s, td)
		AIState.TELEGRAPH:
			if ai_mode == AIMode.ADAPTIVE_RIVAL and bool(s.get("feint_pending", false)) and not bool(s.get("feint_done", true)) and s["state_timer"] <= RIVAL_FEINT_TIME:
				_rival_feint_cancel(td, s, to_p)
			elif s["state_timer"] <= 0.0:
				s["ai_state"] = AIState.STRIKE_ACTIVE
				s["state_timer"] = 0.20
				s["strike_hit_done"] = false
				s["guard_timer"] = 0.0
				var lunge_dir := to_p.normalized()
				var lunge_speed := 22.0 * float(s.get("archetype_speed", 1.0))
				if str(s.get("telegraph_kind", "NONE")) == BOSS_TELEGRAPH_UNBLOCKABLE:
					lunge_speed *= 1.15
				s["vel"] = lunge_dir * lunge_speed
				if player.global_position.y > 1.8:
					s["vel"].y = clampf(to_p.y / 0.12, 4.5, 11.0)
				if player.dash_vfx:
					player.dash_vfx.play_sfx(DashVFX.SFX_SWING_HEAVY if str(s.get("telegraph_kind", "NONE")) == BOSS_TELEGRAPH_UNBLOCKABLE else DashVFX.SFX_SWING)
		AIState.STRIKE_ACTIVE:
			if not s["strike_hit_done"] and flat_to_p.length() <= RIVAL_TOUCH_M and absf(to_p.y) <= StrikeReach.HIGH_M:
				s["strike_hit_done"] = true
				s["vel"] = Vector3.ZERO # his step ends where his fist is
				_rival_contact(td, s)
				_resolve_enemy_strike_on_player(td, s)
			elif not s["strike_hit_done"] and s["state_timer"] <= 0.0:
				_rival_contact(td, s) # a miss: the arm still goes through
				if _rival_trait(s, "fault_line") and str(s.get("telegraph_kind", "")) == BOSS_TELEGRAPH_UNBLOCKABLE:
					_send_fault_line("rival", td.global_position, to_p, tune("enemy_damage", 55.0) * _rival_num(s, "heavy", 135.0) * FighterStats.CRACK_SHARE)
			if s["state_timer"] <= 0.0:
				s["combo_left"] -= 1
				if s["combo_left"] > 0 and dist <= 6.5:
					# Mid-string guard, then the next link on a short readable beat.
					s["guard_timer"] = _rival_guard_clock(RIVAL_GUARD_SWEEP)
					_begin_telegraph(s, td)
					s["state_timer"] = minf(float(s["state_timer"]), RIVAL_COMBO_CADENCE)
				else:
					s["ai_state"] = AIState.IDLE
					s["state_timer"] = _attack_cooldown_for(s)
					s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
					s["combo_step"] = 0
					s["feint_pending"] = false
					s["feint_done"] = true
		AIState.STAGGERED, AIState.BAITED_WHIFF, AIState.LAUNCHED, AIState.Z_VANISH_COUNTER, AIState.RAGDOLL_KO:
			if s["state_timer"] <= 0.0:
				if s["ai_state"] == AIState.Z_VANISH_COUNTER:
					s["ai_state"] = AIState.TELEGRAPH
					s["state_timer"] = 0.26
				else:
					s["ai_state"] = AIState.IDLE
					s["state_timer"] = _attack_cooldown_for(s) * 0.7
					s["telegraph_kind"] = BOSS_TELEGRAPH_NONE

	if is_active_duelist:
		# HUD + tests read these three without poking target_stats.
		boss_phase = int(s.get("boss_phase", 1))
		region_archetype = str(s.get("archetype", region_archetype))
		telegraph_kind = str(s.get("telegraph_kind", BOSS_TELEGRAPH_NONE))

func _resolve_enemy_strike_on_player(td: Node3D, s: Dictionary) -> void:
	if not player: return
	var kind := str(s.get("telegraph_kind", BOSS_TELEGRAPH_NONE))
	var guard_up: bool = sonic_sway_holding or player.state == PlayerController.MoveState.GUARD
	if kind == CloseFight.GRAB:
		close.his_hands(self, td, s)
		return
	# Block 2A: a TIMED parry physically deflects light and heavy strikes alike.
	if parry_window_timer > 0.0 and player.state != PlayerController.MoveState.HITSTUN and player.global_position.distance_to(td.global_position) <= DEFLECT_RANGE:
		_perform_deflect_parry(td, s, kind == BOSS_TELEGRAPH_UNBLOCKABLE)
		return
	if kind == BOSS_TELEGRAPH_UNBLOCKABLE:
		# Crimson slam: a raised guard is worthless. Only a timed Sonic Sway, a
		# live parry window or a dash actually avoids it.
		if player.sway_timer > 0.0:
			_trigger_sonic_sway()
			duel_parries_landed += 1
			s["posture"] = minf(s["max_posture"], s["posture"] + 35.0)
			if s["posture"] >= s["max_posture"]:
				_break_posture(s, "SWAY POSTURE BREAK!!")
			return
		if parry_window_timer > 0.0:
			_check_active_parry_against_enemies()
			return
		if player.dash_evades():
			if tune_bool("perfect_dodge_enabled", true):
				# SHADOW STEP: a perfect dodge through an unblockable slam.
				duel_perfect_dodges += 1
				perfect_dodge_banner_timer = 1.0
				player.mana = minf(player.max_mana, player.mana + 18.0)
				s["posture"] = minf(s["max_posture"], s["posture"] + 25.0)
				if s["posture"] >= s["max_posture"]:
					_break_posture(s, "SHADOW STEP POSTURE BREAK!!")
				player.trigger_hitstop(0.045, 0.45)
				if player.dash_vfx:
					player.dash_vfx.play_sfx("vanish")
					player.dash_vfx.spawn_cel_smoke(player.global_position + Vector3(0, 1.0, 0), 4, -player.global_position.normalized(), 0.7)
				last_combat_action = "SHADOW STEP — SLAM EVADED!"
			else:
				last_combat_action = "DASH EVADE — SLAM WHIFFED!"
			return
	elif guard_up and not (_rival_trait(s, "grave_grip") and int(s.get("combo_left", 0)) <= 1 and player.global_position.distance_to(td.global_position) <= FighterStats.GRIP_REACH_M):
		_trigger_sonic_sway(true)
		player.guard_struck(player.global_position - td.global_position)
		duel_parries_landed += 1
		s["posture"] = minf(s["max_posture"], s["posture"] + 35.0)
		if s["posture"] >= s["max_posture"]:
			_break_posture(s, "SWAY POSTURE BREAK!!")
		return

	if parry_window_timer > 0.0:
		_check_active_parry_against_enemies()
		return

	if player.dash_evades():
		if tune_bool("perfect_dodge_enabled", true):
			# SHADOW STEP: a perfect dodge through a parriable strike.
			duel_perfect_dodges += 1
			perfect_dodge_banner_timer = 1.0
			player.mana = minf(player.max_mana, player.mana + 18.0)
			s["posture"] = minf(s["max_posture"], s["posture"] + 25.0)
			if s["posture"] >= s["max_posture"]:
				_break_posture(s, "SHADOW STEP POSTURE BREAK!!")
			player.trigger_hitstop(0.045, 0.45)
			if player.dash_vfx:
				player.dash_vfx.play_sfx("vanish")
				player.dash_vfx.spawn_cel_smoke(player.global_position + Vector3(0, 1.0, 0), 4, -player.global_position.normalized(), 0.7)
			last_combat_action = "SHADOW STEP!!"
		else:
			last_combat_action = "DASH EVADE!"
		return

	var dmg_in := tune("enemy_damage", 55.0) * (_rival_num(s, "heavy", 135.0) if kind == BOSS_TELEGRAPH_UNBLOCKABLE else FighterStats.power(s.get("stats", {})))
	dmg_in *= float(s.get("blow_mult", 1.0)) # a counter-attack
	var kicked: bool = _kicked(s)
	if kicked:
		dmg_in *= tune("rival_kick_damage", 1.2)
	var slam: bool = kind == BOSS_TELEGRAPH_UNBLOCKABLE
	dmg_in *= FighterTraits.scale(player.stats, s.get("stats", {}), player.trait_state, slam, player.hp / maxf(1.0, player.max_hp))
	FighterTraits.landed(s.get("stats", {}), player.trait_state, slam)
	var hp_before: float = player.hp
	var lethal := player.take_damage(dmg_in, "heavy_hit" if kind == BOSS_TELEGRAPH_UNBLOCKABLE else "light_hit")
	duel_damage_taken += maxf(0.0, hp_before - player.hp)
	duel_hits_taken += 1
	_parry_chain_ms = 0.0
	hurt_vignette_timer = 0.5
	combo_hits = 0
	combo_timer = 0.0
	_pop_damage_number(player.global_position + Vector3(0, 1.9, 0), dmg_in, Color(1.0, 0.32, 0.28))
	var knock := (player.global_position - td.global_position).normalized() * 14.0 + Vector3(0, 3.5, 0)
	var blow_dir: Vector3 = Vector3(knock.x, 0.0, knock.z).normalized()
	player.apply_impact_dent(player.get_impact_point() - blow_dir * 0.18, blow_dir, kind == BOSS_TELEGRAPH_UNBLOCKABLE)
	if lethal:
		player.trigger_ragdoll_ko(1.5, knock * 1.6 + Vector3(0, 6.0, 0))
		result_state = "DEFEAT"
		player.moment("defeat")
		_start_slowmo()
		last_combat_action = "K.O. — YOU WERE DEFEATED"
	else:
		_face_player(td, s, kind == BOSS_TELEGRAPH_UNBLOCKABLE)
		if kicked:
			_foot_on_player(td, KICK)
		if kind != BOSS_TELEGRAPH_UNBLOCKABLE and player.has_own_library():
			player.own_moves.light_at(player, _spot_hit_by(td))
		player.apply_hitstun(0.36, knock)
		if player.dash_vfx: player.dash_vfx.play_sfx(_blow_cue(kicked or kind == BOSS_TELEGRAPH_UNBLOCKABLE, not _face_open.is_empty()))
		if kind == BOSS_TELEGRAPH_UNBLOCKABLE:
			last_combat_action = "GUARD BROKEN — UNBLOCKABLE SLAM!"
		else:
			last_combat_action = "HIT BY ENEMY! (TAP BOTH ORBS TO BREAK)"

# Thrown by the rival (close_fight.gd).
func hurt_by_throw(dmg: float, flies: Vector3) -> void:
	var hp_before: float = player.hp
	var lethal: bool = player.take_damage(dmg, "heavy_hit")
	duel_damage_taken += maxf(0.0, hp_before - player.hp)
	duel_hits_taken += 1
	_parry_chain_ms = 0.0
	hurt_vignette_timer = 0.5
	combo_hits = 0
	combo_timer = 0.0
	_pop_damage_number(player.global_position + Vector3(0, 1.9, 0), dmg, Color(1.0, 0.32, 0.28))
	player.trigger_ragdoll_ko(1.5 if lethal else 0.75, flies)
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_BODY_HEAVY)
	if lethal:
		result_state = "DEFEAT"
		player.moment("defeat")
		_start_slowmo()
		last_combat_action = "K.O. — YOU WERE DEFEATED"

func _process(delta: float) -> void:
	if not StallLog.on:
		_do_process(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_process(delta)
	StallLog.add("combat", t0)

func _do_process(delta: float) -> void:
	# V8 Task 4: the pursuit damage window and its callout run on the render tick.
	if pursuit_bonus_timer > 0.0: pursuit_bonus_timer = maxf(0.0, pursuit_bonus_timer - delta)
	if pursuit_banner_timer > 0.0: pursuit_banner_timer = maxf(0.0, pursuit_banner_timer - delta)
	if parry_window_timer > 0.0: parry_window_timer -= delta
	if impact_flash_timer > 0.0: impact_flash_timer -= delta
	if impact_slash_timer > 0.0: impact_slash_timer = maxf(0.0, impact_slash_timer - delta)
	if impact_frame_cooldown > 0.0: impact_frame_cooldown -= delta
	if swipe_chain_timer > 0.0:
		swipe_chain_timer -= delta
		if swipe_chain_timer <= 0.0 and not is_left_dot_active:
			current_swipe_chain.clear()

	if sonic_sway_holding and player:
		player.trigger_sonic_sway_pose(0.15)

	_maintain_slowmo()
	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo_hits = 0
	if hurt_vignette_timer > 0.0:
		hurt_vignette_timer = maxf(0.0, hurt_vignette_timer - delta * 2.2)
	for d in dmg_numbers:
		if d["timer"] > 0.0:
			d["timer"] = maxf(0.0, float(d["timer"]) - delta)
			d["rise"] = float(d["rise"]) + delta

	# Defeat can also arrive from PvP damage, so poll it once per frame.
	if player and player.is_defeated and result_state == "":
		result_state = "DEFEAT"
		player.moment("defeat")
		_start_slowmo()

func _physics_process(delta: float) -> void:
	if not StallLog.on:
		_do_physics(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_physics(delta)
	StallLog.add("combat and rival physics", t0)

func _do_physics(delta: float) -> void:
	# Enemy AI, knockback and projectiles belong on the physics tick. Running them in
	# _process made them 2.75x faster at a 165 Hz render rate than at 60 Hz.
	if player and player.p5_camera_override:
		if is_spell_weaving():
			_end_dual_cast(false)
		return
	_tick_duel_metrics(delta)
	_tick_aura(delta)
	if player != null:
		_tick_input_buffer(delta)
		half.tick(self, delta)
		close.tick(self, delta)
		air.tick(self, delta)
		signs.tick(self, delta)
		_tick_answer()
		_tick_strike(delta)
		_tick_fault_lines(delta)
	_tick_win_pose()
	_tick_rival_pose_steps(delta)
	_tick_dual_cast(delta)
	_tick_riposte(delta)
	if player != null:
		_tick_face()
	# V9 Wave 1: the rhythm read, the counter-glint and the mana/Eclipse clocks
	# all tick at 60 Hz, never on the render tick.
	if ai_spam_read > 0.0:
		ai_spam_read = maxf(0.0, ai_spam_read - AI_SPAM_READ_DECAY * delta)
	if ai_counter_glint_timer > 0.0:
		ai_counter_glint_timer -= delta
		if ai_counter_glint_timer <= 0.0:
			_resolve_counter_glint()
	if flow_chain_timer > 0.0:
		flow_chain_timer = maxf(0.0, flow_chain_timer - delta)
	if mana_dry_timer > 0.0:
		mana_dry_timer = maxf(0.0, mana_dry_timer - delta)
	if eclipse_awakening_timer > 0.0:
		eclipse_awakening_timer = maxf(0.0, eclipse_awakening_timer - delta)
	_tick_air_slam()
	if magic != null:
		magic.tick_charge(delta)

	for p in projectiles:
		if p["timer"] > 0.0:
			p["timer"] -= delta
			var mi: MeshInstance3D = p["mesh"]
			mi.global_position += p["vel"] * delta
			if str(p.get("element", "")) != "":
				magic.fly(p, delta)
			if player and player.dash_vfx:
				player.dash_vfx.check_destruction(mi.global_position, 2.8, p["vel"], false)
			for t in target_stats.keys():
				if is_instance_valid(t) and mi.global_position.distance_to((t as Node3D).global_position + Vector3(0, 1.0, 0)) <= float(p.get("radius", 2.4)):
					if str(p.get("element", "")) != "":
						p["hit"] = t
						magic.on_hit(p, t as Node3D)
						p["element"] = ""
					else:
						apply_damage(t as Node3D, p["dmg"], p["posture"], p["vel"].normalized() * 8.0 + Vector3(0, 4.0, 0))
					p["timer"] = 0.0
					mi.global_position = (t as Node3D).global_position + Vector3(0.0, 0.42, 0.0) # the stroke ends in his chest, not 2.4 m short of it
					break
			if p["timer"] <= 0.0:
				mi.visible = false
	_tick_spell_strokes(delta)

	var primary_duelist: Node3D = primary_rival()

	for t in target_stats.keys():
		if is_instance_valid(t) and t is Node3D:
			var td := t as Node3D
			var s: Dictionary = target_stats[td]
			if s["hit_flash"] > 0.0: s["hit_flash"] -= delta
			if s["whiff_timer"] > 0.0: s["whiff_timer"] -= delta
			if s["stagger_immunity"] > 0.0: s["stagger_immunity"] -= delta
			magic.tick_status(td, s, delta)
			if s.get("slam_wait", 0.0) > 0.0: s["slam_wait"] -= delta
			# Splatted on a wall: pinned there, no thinking and no falling.
			if s.get("slam_hold", 0.0) > 0.0:
				s["slam_hold"] -= delta
				if s["slam_hold"] <= 0.0:
					_squash_rival(td, s, false)
				continue
			if close.owns(td):
				continue

			if td == primary_duelist:
				_tick_rival_phase(td, s, delta)
			var off: Vector3 = _off_head_push(td, s, delta)
			var sliding: bool = off != OffHead.NONE
			if not sliding or not (int(s["ai_state"]) in [AIState.IDLE, AIState.PURSUIT]): # sliding off a head he does not walk
				_update_enemy_ai(td, s, delta, td == primary_duelist)

			var v: Vector3 = off if sliding else s["vel"]
			if (v.length_squared() > 0.1 or td.global_position.y > 1.05) and (not player or player.hitstop_timer <= 0.0):
				_move_body(td, v, delta, sliding)
				if not sliding and _try_wall_slam(td, s, v):
					continue
				if player and player.dash_vfx and v.length_squared() > 25.0:
					player.dash_vfx.check_destruction(td.global_position, 3.5, v, false)
				v.x = lerpf(v.x, 0.0, 6.0 * delta)
				v.z = lerpf(v.z, 0.0, 6.0 * delta)
				if player != null and player.pvp_rules: # linked: his height comes with every packet, nothing here pulls him down between two
					v.y = lerpf(v.y, 0.0, minf(1.0, 14.0 * delta))
				elif td.global_position.y > 1.0:
					var g_mult := 0.2 if (player and player.air_hang_timer > 0.0) else 1.0
					v.y -= 24.0 * g_mult * delta
				else:
					td.global_position.y = 1.0
					if (s["ai_state"] == AIState.RAGDOLL_KO or s["ai_state"] == AIState.DEAD) and v.y < -3.5:
						var b_factor := player.ragdoll_bouncy if player else 0.48
						v.y = absf(v.y) * b_factor
						if player and player.dash_vfx:
							player.dash_vfx.check_destruction(td.global_position, 4.0, Vector3.DOWN, true)
					else:
						v.y = 0.0
				# V8 Task 3: keep rivals inside the arena so knockbacks never soft-lock a duel.
			clamp_rival_bounds(td, s)
			s["vel"] = v


# A rival who comes down on somebody's head slides off to the side (off_head.gd): the velocity for this tick, NONE = he is on nobody.
# Online the stand-in belongs to the other phone, which slides its own fighter.
const OffHead := preload("res://off_head.gd")
var _off_heads: Dictionary = {} # rival: OffHead

func _off_head_push(td: Node3D, s: Dictionary, delta: float) -> Vector3:
	if player == null or not (td is CharacterBody3D):
		return OffHead.NONE
	if not _off_heads.has(td):
		_off_heads[td] = OffHead.new()
	var slide: OffHead = _off_heads[td]
	if slide.low == null and (player.pvp_rules or td.global_position.y < 1.0 + OffHead.LOW_M - 0.1):
		return OffHead.NONE # the usual case: he stands on the floor
	var side: Vector3 = player.camera.global_transform.basis.x
	if side.dot(s["vel"]) < 0.0:
		side = -side
	var others: Array = [player]
	if target_stats.size() > 1:
		others.append_array(target_stats.keys())
	return slide.push(td as CharacterBody3D, others, float(s["vel"].y), side, player.keep_inside_arena.bind(RIVAL_WALL_MARGIN), tune("head_slide_s", 0.2), delta)

# A rival knocked hard into a wall (a prop or the arena edge) sticks to it for
# a moment, cracking it.
const SLAM_REPEAT_S: float = 1.0

func _try_wall_slam(td: Node3D, s: Dictionary, v: Vector3) -> bool:
	if player == null or player.get("fight_director") == null or s.get("slam_wait", 0.0) > 0.0:
		return false
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() < tune("fx_slam_speed", 7.0):
		return false
	var dir: Vector3 = flat.normalized()
	var point := Vector3.ZERO
	var normal := Vector3.ZERO
	var body := td as CharacterBody3D
	if body != null:
		for i in range(body.get_slide_collision_count()):
			var hit: KinematicCollision3D = body.get_slide_collision(i)
			var n: Vector3 = hit.get_normal()
			# Head-on into something upright that is not another fighter.
			if absf(n.y) < 0.4 and n.dot(dir) < -0.4 and not (hit.get_collider() is CharacterBody3D):
				point = hit.get_position()
				normal = n
				break
	if normal == Vector3.ZERO:
		var inside: Vector3 = player.keep_inside_arena(td.global_position, RIVAL_WALL_MARGIN)
		var out := Vector3(td.global_position.x, 0.0, td.global_position.z)
		if inside.is_equal_approx(td.global_position) or out.normalized().dot(dir) < 0.4:
			return false
		td.global_position = inside
		normal = -out.normalized()
		point = inside - normal * RIVAL_WALL_MARGIN
	# The web is centred on the chest, wherever the body first touched.
	point.y = maxf(point.y, td.global_position.y + 0.7)
	s["slam_wait"] = SLAM_REPEAT_S
	s["slam_hold"] = tune("fx_slam_hold", 0.4)
	s["vel"] = Vector3.ZERO
	_squash_rival(td, s, true)
	_boss_anim(s, "guard_sway")
	player.fight_director.impacts.slam(point, normal)
	player.fight_director.impacts.hit(td.global_position + Vector3(0, 1.0, 0), normal, true)
	player.moment("wall_slam")
	return true

func _squash_rival(td: Node3D, s: Dictionary, flat: bool) -> void:
	var model: Node3D = _rival_model_root(td)
	if flat:
		if not s.has("slam_scale"):
			s["slam_scale"] = model.scale
		model.scale = (s["slam_scale"] as Vector3) * Vector3(1.18, 0.96, 0.6)
	elif s.has("slam_scale"):
		model.scale = s["slam_scale"]
		s.erase("slam_scale")

# Rivals move by writing positions, so the wall is applied to them by radius,
# and fall-throughs go to the nearest safe floor point. Returns true on a fix.
func clamp_rival_bounds(td: Node3D, s: Dictionary) -> bool:
	if player == null:
		return false
	var corrected: bool = false
	var inside: Vector3 = player.keep_inside_arena(td.global_position, RIVAL_WALL_MARGIN)
	if not inside.is_equal_approx(td.global_position):
		var over: Vector3 = td.global_position - inside
		var dir := Vector2(over.x, over.z).normalized()
		td.global_position = inside
		var hvel := Vector2(s["vel"].x, s["vel"].z)
		hvel -= dir * maxf(0.0, hvel.dot(dir))
		s["vel"].x = hvel.x
		s["vel"].z = hvel.y
		corrected = true
	if td.global_position.y < -4.0:
		var safe: Vector3 = player.keep_inside_arena(td.global_position, 2.0)
		td.global_position = Vector3(safe.x, 1.0, safe.z)
		s["vel"] = Vector3.ZERO
		corrected = true
	return corrected

# A rival that strays too far walks back toward the duel ring before it engages
# again. Returns true while it is on the way back.
func _rival_leash(td: Node3D, s: Dictionary, delta: float) -> bool:
	var home: Vector3 = (player.duel_middle() - td.global_position) * Vector3(1.0, 0.0, 1.0)
	var leash: float = tune("ai_leash_radius", 40.0)
	if home.length() > leash:
		s["leashing"] = true
	elif home.length() < leash * 0.5:
		s["leashing"] = false
	if not bool(s.get("leashing", false)):
		return false
	s["ai_state"] = AIState.PURSUIT
	_move_body(td, home.normalized() * RIVAL_GAP_CLOSE_SPEED * 0.6, delta)
	return true

func spawn_story_rival(nd: Dictionary) -> void:
	if target_stats.is_empty() or not player: return
	var primary_td: Node3D = null
	if player.is_locked_on and is_instance_valid(player.lock_target) and target_stats.has(player.lock_target):
		primary_td = player.lock_target
	else:
		primary_td = target_stats.keys()[0] as Node3D
	if not is_instance_valid(primary_td): return

	var s: Dictionary = target_stats[primary_td]
	_reset_duel_metrics()
	# Story nodes are authored JSON: every optional field below is type-checked so a
	# partial node (or a hand-edited one) spawns a sane rival instead of erroring.
	var raw_hp = nd.get("rival_hp", 1800.0)
	var max_h: float = clampf(float(raw_hp) if typeof(raw_hp) in [TYPE_INT, TYPE_FLOAT] else 1800.0, 1.0, 99999.0)
	s["max_hp"] = max_h
	s["hp"] = max_h
	s["posture"] = 0.0
	s["ai_state"] = AIState.TELEGRAPH
	s["state_timer"] = 0.65
	s["boss_name"] = str(nd.get("rival_name", "RIVAL BOSS"))
	s["anim"] = s.get("anim", null)
	# The authored name/scale/slots outrank the regional profile from now on.
	s["story_override"] = true
	s["boss_phase"] = 1
	s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
	s["stagger_immunity"] = 0.0
	s["telegraph_seq"] = 0
	_reset_rival_string_state(s)
	boss_phase = 1
	phase2_awakenings = 0
	telegraph_kind = BOSS_TELEGRAPH_NONE
	result_state = ""
	combo_hits = 0
	force_time_scale_normal()
	_parry_chain_ms = 0.0
	_ink_cooldown_ms = 0.0
	_boss_anim(s, "slash_up")

	var raw_scale = nd.get("rival_scale", 1.08)
	var r_scale: float = clampf(float(raw_scale) if typeof(raw_scale) in [TYPE_INT, TYPE_FLOAT] else 1.08, 0.5, 2.0)
	primary_td.scale = Vector3.ONE * r_scale
	var fwd := -player.visual_root.global_transform.basis.z if player.visual_root else -player.global_transform.basis.z
	primary_td.global_position = player.global_position + Vector3(fwd.x, 0.0, fwd.z).normalized() * 7.5
	primary_td.global_position.y = 1.0

	var boss_model := primary_td.get_node_or_null("BossVeilModel")
	var raw_slots = nd.get("rival_slots", {})
	var slots: Dictionary = raw_slots if typeof(raw_slots) == TYPE_DICTIONARY else {}
	if boss_model and not slots.is_empty():
		player._set_slot_visibility_recursive(boss_model, slots)

	player.lock_target = primary_td
	player.is_locked_on = true
	if player.dash_vfx:
		player.dash_vfx.play_sfx("clash")
		player.dash_vfx.spawn_step_sigil(primary_td.global_position + Vector3(0, 1.0, 0), Color(1.0, 0.85, 0.2), 2.5)
	last_combat_action = "RIVAL CHALLENGE: " + s["boss_name"]

# =============================================================================
#  BLOCK 2A: IMPACT DENTS + UNARMED STRINGS
# =============================================================================
# The rival takes the blow on the frame it lands, and the way it came: his recoil begins past its first drawing, his body bends round it and comes back.
const BLOW_WAY: Dictionary = {"hook_heavy": Vector3(0.75, 0.0, 0.65), "launch": Vector3(0.0, 0.9, 0.45), "uppercut_launch": Vector3(0.0, 0.9, 0.45), "light_3": Vector3(0.0, -0.9, 0.45)} # side, up, ahead as the striker sees it
const REACT_S: float = 0.34

# A blow on a face (face_hits.gd, switch "new_hits"). side: +1 the struck one's own left, -1 his right, 0 the chin; strength 0..1, over 0.5 the jaw goes
# with it, 0 = the picture runs again, let go; frame = the physics frame; at = the spot in the world; push = where the blow drives the head.
signal face_hit(fighter: Node3D, side: int, strength: float, frame: int, at: Vector3, push: Vector3)
const FaceHits := preload("res://face_hits.gd")
var _face_now: Dictionary = {}    # the blow that lands this tick: {at, side, strong, push}

# What target_body.gd asks for while the fist is on its way. {} = he guards, he looks away or this blow is not for the face.
func _face_spot(skel: Skeleton3D, limb: String, t: Node3D, clip: String) -> Dictionary:
	if not is_instance_valid(t) or not target_stats.has(t):
		return {}
	var kind: int = int(_strike.get("move", -1)) if strike_pending() else -1
	if kind >= 0 and not (kind in [FighterStats.Move.HEAVY, FighterStats.Move.FEINT]) and ai_mode == AIMode.ADAPTIVE_RIVAL and float((target_stats[t] as Dictionary).get("guard_timer", 0.0)) > 0.0 and _rival_guards_front(t):
		return {}
	return FaceHits.spot(skel, clip, limb, player.global_position)

func _limb_of(ap: Variant, clip: String) -> String:
	return str((ap as AnimationPlayer).get_animation(clip).get_meta("limb", "")) if is_instance_valid(ap) and (ap as AnimationPlayer).has_animation(clip) else ""

func _face_contact(t: Node3D, blocked: bool) -> Dictionary:
	var worn: String = str(player.current_anim_clip)
	if blocked or not FaceHits.on(player) or not player.has_own_library() or not strike_fresh(worn.trim_suffix("_fpp")):
		return {}
	var limb: String = _limb_of(player.active_anim_player, worn)
	var spot: Dictionary = FaceHits.spot(FaceHits.skeleton_of(_rival_model_root(t)), worn, limb, player.global_position)
	if spot.is_empty():
		return {}
	var side: int = FaceHits.side_of(worn, limb)
	return {"at": spot["at"], "side": side, "strong": FaceHits.strong(worn), "push": FaceHits.push(worn, side, ((t.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)).normalized())}

func _blow_cue(heavy: bool, on_face: bool) -> String:
	if on_face:
		return DashVFX.SFX_FACE_HEAVY if heavy else DashVFX.SFX_FACE_LIGHT
	if heavy and FaceHits.on(player):
		return DashVFX.SFX_BODY_HEAVY
	return DashVFX.SFX_PUNCH_HEAVY if heavy else DashVFX.SFX_PUNCH_LIGHT

func _bend_face(who: Node3D, model: Node, blow: Dictionary) -> void:
	var much: float = 1.0 if bool(blow["strong"]) else 0.5
	for face in model.find_children("TargetFace", "SkeletonModifier3D", true, false):
		face.struck(int(blow["side"]), much, player)
	face_hit.emit(who, int(blow["side"]), much, Engine.get_physics_frames(), blow["at"], blow["push"])

# The rival's fist on the player's face, on the drawing that hurts him. In first person his own face is nobody's picture.
func _face_player(td: Node3D, s: Dictionary, hard: bool) -> void:
	if not FaceHits.on(player) or not player.has_own_library() or contact_log.is_empty() or str((contact_log[-1] as Dictionary)["who"]) != "rival":
		return
	var clip: String = str((contact_log[-1] as Dictionary)["clip"])
	var limb: String = _limb_of(s.get("anim", null), clip)
	var spot: Dictionary = FaceHits.spot(player.active_skeleton, clip, limb, td.global_position)
	if spot.is_empty():
		return
	var side: int = FaceHits.side_of(clip, limb)
	if not player.fpp_view_active:
		for body in _rival_model_root(td).find_children("TargetBody", "SkeletonModifier3D", true, false):
			body.aim_fist(player, clip, func(skel: Skeleton3D, with: String) -> Dictionary: return FaceHits.spot(skel, clip, with, td.global_position) if is_instance_valid(td) else {})
			body.fist_landed()
	_bend_face(player, player.custom_model_root, {"at": spot["at"], "side": side, "strong": hard or FaceHits.strong(clip), "push": FaceHits.push(clip, side, ((player.global_position - td.global_position) * Vector3(1.0, 0.0, 1.0)).normalized())})
	_face_open = [player, side, spot["at"]]

var _face_open: Array = []        # [who, side, at] until the stop is over

func _tick_face() -> void:
	if not _face_open.is_empty() and player.hitstop_timer <= 0.0:
		if is_instance_valid(_face_open[0]):
			face_hit.emit(_face_open[0], int(_face_open[1]), 0.0, Engine.get_physics_frames(), _face_open[2], Vector3.ZERO)
		_face_open = []

# For a drawn look laid over the fight: what somebody shows now. {pose, drawing (of 24 a second), yaw (radians, where the body faces)}
func pose_of(who: Node3D) -> Dictionary:
	var ap: Variant = player.active_anim_player if who == player else (target_stats.get(who, {}) as Dictionary).get("anim", null)
	var turned: Node3D = player.visual_root if who == player else who
	if not is_instance_valid(ap) or not is_instance_valid(turned):
		return {}
	var a: AnimationPlayer = ap
	return {"pose": str(a.assigned_animation), "drawing": int(floorf(a.current_animation_position * 24.0 + 0.01)) if a.current_animation != "" else 0, "yaw": turned.global_rotation.y}

func _react(t: Node3D, s: Dictionary, away: Vector3, heavy: bool, blocked: bool) -> void:
	if player == null or not is_instance_valid(t):
		return
	var ahead: Vector3 = (t.global_position - player.global_position) * Vector3(1.0, 0.0, 1.0)
	ahead = ahead.normalized() if ahead.length() > 0.05 else (away * Vector3(1.0, 0.0, 1.0)).normalized()
	var worn: String = str(player.current_anim_clip).trim_suffix("_fpp")
	var clip: String = worn.trim_prefix("w_")
	var fresh: bool = strike_fresh(worn)
	var by: Vector3 = BLOW_WAY.get(clip, Vector3(0.0, 0.0, 1.0)) if fresh else Vector3(0.0, 0.0, 1.0)
	s["react_way"] = (ahead * by.z + ahead.cross(Vector3.UP) * by.x).normalized() * (-0.7 if by.y < -0.5 else 1.0) # struck from above he folds towards it
	s["react_t"] = REACT_S
	for part in get_tree().get_nodes_in_group("target_ki"): # TARGET: head, chin, side or crown answer by themselves
		if not blocked and fresh and not _face_now.is_empty() and int(_face_now["side"]) != 0:
			part.face_struck(t, _face_now["push"], int(_face_now["side"]), bool(_face_now["strong"]))
			# What the whole body does comes when the picture runs again: until then the pose stands and only the head goes with the fist.
			s["face_then"] = {"way": ahead, "clip": "hurt_heavy" if bool(_face_now["strong"]) else ("hurt_b" if int(_face_now["side"]) > 0 else "hurt"), "thrown": clip == "hook_heavy"}
		elif not blocked and fresh:
			if not _face_now.is_empty(): # the chin from below
				s["face_then"] = {"way": ahead, "clip": "hurt_heavy", "thrown": false}
			part.struck(t, clip, ahead, clip in ["hook_heavy", "cross_r", "cleave_arc"])
	if not _face_now.is_empty():
		_bend_face(t, _rival_model_root(t), _face_now)
		_face_open = [t, _face_now["side"], _face_now["at"]]
	if clip == "light_3" and fresh and not blocked:
		s["drop_s"] = 0.0 # struck down: he hits the floor, lies a moment and comes up again
	s["react_deg"] = (10.0 if blocked else (26.0 if heavy else 17.0)) * tune("hit_react", 1.0)
	var ap: Variant = s.get("anim", null)
	if s.has("on_floor") and own_body(s) != null: # struck while he lies: off the floor once more
		if not blocked:
			s["drop_s"] = minf(float(s.get("drop_s", 0.0)), 0.1)
			s.erase("face_then")
			own_body(s).stop(true)
			own_body(s).play("down")
			own_body(s).seek(2.0 / 24.0, true)
	elif not blocked and not s.has("face_then") and int(s["ai_state"]) != AIState.TELEGRAPH and is_instance_valid(ap) and ap is AnimationPlayer and (ap as AnimationPlayer).has_animation("hit_recoil"):
		(ap as AnimationPlayer).stop(true)
		(ap as AnimationPlayer).play("hit_recoil")
		(ap as AnimationPlayer).seek(0.05, true)
		s["react_clip"] = true
	_lean_rival(t, s)

# The spot of the player's skin the rival's fist, elbow or foot is nearest to; straight ahead when there is no skeleton to ask.
func _spot_hit_by(t: Node3D) -> Vector3:
	var model: Node3D = _rival_model_root(t)
	var skels: Array = model.find_children("*", "Skeleton3D", true, false) if model != null else []
	if skels.is_empty() or player.active_skeleton == null:
		return player.get_impact_point()
	return StrikeReach.Touch.blow(skels[0], player.active_skeleton).get("at", player.get_impact_point())

func strike_fresh(clip: String) -> bool:
	return not contact_log.is_empty() and str((contact_log[-1] as Dictionary)["clip"]).trim_suffix("_fpp") == clip and Engine.get_physics_frames() - int((contact_log[-1] as Dictionary)["frame"]) <= 1

func _lean_rival(t: Node3D, s: Dictionary) -> void:
	var model: Node3D = _rival_model_root(t)
	if model == t:
		return
	var share: float = clampf(float(s["react_t"]) / REACT_S, 0.0, 1.0)
	var bend: float = sin(share * share * PI * 0.5) * deg_to_rad(float(s["react_deg"]))
	var axis: Vector3 = Vector3.UP.cross(t.global_basis.orthonormalized().inverse() * (s["react_way"] as Vector3))
	if not s.has("model_basis"):
		s["model_basis"] = model.basis
	model.basis = (Basis(axis.normalized(), bend) if axis.length() > 0.01 and bend > 0.0005 else Basis.IDENTITY) * (s["model_basis"] as Basis)

# Beaten he falls over backwards, away from the last blow, once he touches the floor, and stays there.
func _lay_down(t: Node3D, s: Dictionary, delta: float) -> void:
	if own_body(s) != null:
		if t.global_position.y < 1.08 and not s.has("on_floor"):
			hits_the_floor(t, s)
		return
	var model: Node3D = _rival_model_root(t)
	if model == t or t.global_position.y > 1.25 or player == null:
		return
	if not s.has("model_basis"):
		s["model_basis"] = model.basis
	if not s.has("model_at"):
		s["model_at"] = model.position
	var down: float = minf(1.0, float(s.get("lie_down", 0.0)) + delta / 0.34)
	s["lie_down"] = down
	var away: Vector3 = s.get("react_way", t.global_position - player.global_position)
	away.y = 0.0
	var axis: Vector3 = Vector3.UP.cross(t.global_basis.orthonormalized().inverse() * away.normalized()) if away.length() > 0.05 else Vector3.RIGHT
	model.basis = Basis(axis.normalized(), deg_to_rad(86.0) * down * down) * (s["model_basis"] as Basis)
	model.position = (s["model_at"] as Vector3) + Vector3.UP * 0.14 * down

func _stand_up(t: Node3D, s: Dictionary) -> void:
	var model: Node3D = _rival_model_root(t)
	if model != t and s.has("model_basis"):
		model.basis = s["model_basis"]
	if model != t and s.has("model_at"):
		model.position = s["model_at"]
	for key in ["model_basis", "model_at", "lie_down", "drop_s", "rise_s", "on_floor"]:
		s.erase(key)
	s["react_t"] = 0.0
	s["react_clip"] = false

# TARGET: whoever has drawings of his own for it hits the floor, lies and gets up in them. Nobody tips his standing body over like a plank.
func own_body(s: Dictionary) -> AnimationPlayer:
	var ap: Variant = s.get("anim", null)
	return ap if is_instance_valid(ap) and ap is AnimationPlayer and (ap as AnimationPlayer).has_animation("down") and (ap as AnimationPlayer).has_animation("getup") else null

# The lean of the last blow (_lean_rival) goes at once: from here on his drawings say how he hangs.
func straighten(t: Node3D, s: Dictionary) -> void:
	s["react_t"] = 0.0
	if s.has("model_basis") and _rival_model_root(t) != t:
		_rival_model_root(t).basis = s["model_basis"]
		s.erase("model_basis")

func hits_the_floor(t: Node3D, s: Dictionary) -> void:
	var ap: AnimationPlayer = own_body(s)
	if ap == null:
		return
	s["lie_down"] = 1.0
	s["react_t"] = 0.0
	s["react_clip"] = false
	s["on_floor"] = true
	straighten(t, s)
	ap.stop(true)
	ap.play("down")
	ap.seek(0.0, true)

# He lies, then he gets up. Another move that begins takes over.
func _tick_floor(t: Node3D, s: Dictionary, ap: AnimationPlayer, delta: float) -> void:
	if not s.has("lie_down"):
		hits_the_floor(t, s)
	s["drop_s"] = float(s["drop_s"]) + delta
	var doing: int = int(s["ai_state"])
	if ap.assigned_animation == "down" and doing in [AIState.LAUNCHED, AIState.STAGGERED] and float(s["drop_s"]) < FLOOR_S:
		return
	if ap.assigned_animation == "down":
		ap.play("getup", -1.0, GETUP_SPEED)
		return
	if ap.assigned_animation == "getup" and ap.is_playing() and ap.current_animation_position < ap.current_animation_length - 0.02:
		return
	_stand_up(t, s)
	if ap.assigned_animation == "getup":
		_boss_anim(s, "fist_idle" if ap.has_animation("fist_idle") else "idle")

const DROP_LIE_S: float = 0.50
const GETUP_SPEED: float = 1.8
const FLOOR_S: float = 0.36 # the same for a drawn body, which takes longer to get up
const RISE_S: float = 0.80

# Struck to the floor by the hammer, and up again. Only the picture; how long he is out of the fight belongs to his state.
func _tick_drop(t: Node3D, s: Dictionary, delta: float) -> void:
	if not s.has("drop_s"):
		return
	if t.global_position.y > (1.3 if own_body(s) == null else 1.08) and float(s["drop_s"]) <= 0.0:
		return # still on his way down
	if float(s["drop_s"]) <= 0.0 and player != null and player.fight_director != null:
		player.fight_director.impacts.ground_crack(t.global_position)
		if player.dash_vfx != null:
			player.dash_vfx.spawn_cel_smoke(t.global_position - Vector3.UP * 0.7, 5, Vector3.UP, 0.9)
	if own_body(s) != null:
		_tick_floor(t, s, own_body(s), delta)
		return
	s["drop_s"] = float(s["drop_s"]) + delta
	if float(s["drop_s"]) < DROP_LIE_S:
		_lay_down(t, s, delta * 1.9)
		return
	var own: Array[Node] = get_tree().get_nodes_in_group("target_ki")
	if not own.is_empty() and _rival_model_root(t) != t: # TARGET: over a crouch, not like a plank
		if not s.has("rise_s"):
			s["rise_s"] = 0.0
			for part in own:
				part.rises(t, s.get("react_way", t.global_position - player.global_position))
		var doing: int = int(s["ai_state"])
		s["rise_s"] = float(s["rise_s"]) + delta * (1.0 if doing in [AIState.IDLE, AIState.PURSUIT, AIState.LAUNCHED] else (1.8 if doing == AIState.TELEGRAPH else 5.0)) # he is up when his blow comes
		var u: float = clampf(float(s["rise_s"]) / RISE_S, 0.0, 1.0)
		s["lie_down"] = sqrt(1.0 - smoothstep(0.0, 0.70, u)) # _lay_down squares it
		_lay_down(t, s, 0.0)
		var low: float = smoothstep(0.0, 0.30, u) * (1.0 - smoothstep(0.62, 1.0, u))
		_rival_model_root(t).position = (s["model_at"] as Vector3) + Vector3.UP * (0.14 * float(s["lie_down"]) - 0.46 * low * (1.0 - float(s["lie_down"])))
		if u >= 1.0:
			s.erase("rise_s")
			_stand_up(t, s)
			s.erase("drop_s")
		return
	s["lie_down"] = maxf(0.0, float(s.get("lie_down", 0.0)) - delta / 0.34 * 2.0)
	_lay_down(t, s, delta)
	if float(s["lie_down"]) <= 0.05:
		_stand_up(t, s)
		s.erase("drop_s")

func _tick_reaction(t: Node3D, s: Dictionary, delta: float) -> void:
	if s.has("face_then"): # the stop is over
		var then: Dictionary = s["face_then"]
		s.erase("face_then")
		if bool(then["thrown"]): # now he flies
			for part in get_tree().get_nodes_in_group("target_ki"):
				part.struck(t, "hook_heavy", then["way"], true)
		var hurt: Variant = s.get("anim", null)
		if not (int(s["ai_state"]) in [AIState.TELEGRAPH, AIState.STRIKE_ACTIVE, AIState.DEAD]) and is_instance_valid(hurt) and (hurt as AnimationPlayer).has_animation("hit_recoil"):
			(hurt as AnimationPlayer).stop(true)
			(hurt as AnimationPlayer).play(str(then["clip"]) if (hurt as AnimationPlayer).has_animation(str(then["clip"])) else "hit_recoil")
			s["react_clip"] = true
	_tick_drop(t, s, delta)
	if s.has("lie_down"):
		s["react_t"] = 0.0
	if float(s.get("react_t", 0.0)) <= 0.0:
		return
	s["react_t"] = maxf(0.0, float(s["react_t"]) - delta)
	_lean_rival(t, s)
	if float(s["react_t"]) <= 0.0:
		s.erase("model_basis")
		var ap: Variant = s.get("anim", null)
		if bool(s.get("react_clip", false)) and not (int(s["ai_state"]) in [AIState.DEAD, AIState.RAGDOLL_KO]) and is_instance_valid(ap) and ap is AnimationPlayer and str((ap as AnimationPlayer).assigned_animation) in ["hit_recoil", "hurt", "hurt_b", "hurt_heavy"]:
			_boss_anim(s, "fist_idle" if (ap as AnimationPlayer).has_animation("fist_idle") else "idle")
		s["react_clip"] = false

# What kind of moment this blow is, for the big tricks (trick_director.gd).
func _ask_trick(t: Node3D, s: Dictionary, attack_kind: String, crit: bool, heavy_blow: bool) -> void:
	if hush: # a ki blast draws its own pictures
		player.tricks.begin("ko" if float(s["hp"]) <= 0.0 else "blast")
		return
	var what: String = "heavy_hit" if heavy_blow else ""
	if float(s["hp"]) <= 0.0:
		what = "ko"
	elif float(s["posture"]) >= float(s["max_posture"]) or (heavy_blow and is_equal_approx(float(s.get("guard_shattered_timer", 0.0)), RIVAL_GUARD_SHATTER_TIME)):
		what = "guard_break"
	elif heavy_blow and player.hp < player.max_hp * tune("trick_comeback", 0.3) and player.hp / player.max_hp < float(s["hp"]) / maxf(1.0, float(s["max_hp"])):
		what = "comeback"
	elif attack_kind == "FEINT":
		what = "feint"
	elif str(player.current_anim_clip).begins_with("parry_"):
		what = "counter"
	elif crit and heavy_blow:
		what = "finisher"
	if what == "":
		return
	match player.tricks.begin(what): # the drawing of a light last blow, too
		"ink":
			if not heavy_blow:
				player.note_heavy_contact(_touch_point(t, (t.global_position - player.global_position).normalized()))
		"one_bit": player.fx_hit_flash(_rival_model_root(t), "finisher")
		"slash": trigger_impact_slash(t.global_position + Vector3(0.0, 1.2, 0.0), -35.0, 1.2)

func _dent_rival(t: Node3D, is_heavy: bool) -> void:
	if player == null or not is_instance_valid(t) or not t.is_inside_tree():
		return
	var dir: Vector3 = t.global_position - player.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	if player.is_unarmed() and player.punch_fx != null:
		player.punch_fx.contact(_touch_point(t, dir), is_heavy)
	if t.has_method("apply_impact_dent"):
		t.call("apply_impact_dent", t.global_position + Vector3(0.0, 1.0, 0.0) - dir * 0.18, dir, is_heavy)
		player.fx_hit_flash(t, "heavy_hit" if is_heavy else "light_hit")
		return
	var root_node: Node3D = _rival_model_root(t)
	if _face_now.is_empty() or player.tricks.is_on("one_bit"): # a white body would hide the face the blow bends
		player.fx_hit_flash(root_node, "heavy_hit" if is_heavy else "light_hit")
	player.apply_impact_dent(player.get_impact_point(root_node) - dir * 0.18, dir, is_heavy, root_node)

# Where the fist meets him: the skin of his body on the striker's side, at the height of a fist.
func _touch_point(t: Node3D, dir: Vector3) -> Vector3:
	if not _face_now.is_empty(): # the burst leaves on the far side, or it would stand before the face it is about
		return (_face_now["at"] as Vector3) + (_face_now["push"] as Vector3) * 0.30
	for sk in _rival_model_root(t).find_children("*", "Skeleton3D", true, false):
		if (sk as Skeleton3D).find_bone("Chest") >= 0:
			return StrikeReach.Touch.nearest(sk, t.global_position + Vector3(0.0, 0.42, 0.0) - dir * 0.8)["at"]
	return t.global_position + Vector3(0.0, 0.42, 0.0) - dir * 0.2 # the body's origin is its middle

func _rival_model_root(t: Node3D) -> Node3D:
	var model := t.get_node_or_null("BossVeilModel") as Node3D
	return model if model != null else t

# Sword clips stay for armed loadouts; the gauntlets alternate their own pair so
# two lights (or two heavies) in a row never look the same.
func _play_melee_clip(is_heavy: bool) -> String:
	if player == null or not player.is_unarmed():
		return ""
	# Block M2: a roster fighter's own string: one clip per tap, then his own heavies.
	var own: Dictionary = player.VrmFighter.moves_of(player.custom_model_root)
	var tap: Array = own.get("tap", [])
	if _tap_string_at >= 0 and _tap_string_at < tap.size():
		melee_light_step = 0
		return _punch_started(_play_player_combat_clip(_punch_clip(str(tap[_tap_string_at])), "slash_down" if is_heavy else "slash_side", 0.6 if is_heavy else 0.4))
	if is_heavy and not (own.get("heavy", []) as Array).is_empty():
		var heavies: Array = own["heavy"]
		melee_heavy_step += 1
		return _punch_started(_play_player_combat_clip(_punch_clip(str(heavies[(melee_heavy_step - 1) % heavies.size()])), "slash_down", 0.6))
	if is_heavy:
		var heavy_clip: String = MELEE_HEAVY_CLIPS[melee_heavy_step % MELEE_HEAVY_CLIPS.size()]
		melee_heavy_step += 1
		return _punch_started(_play_player_combat_clip(_punch_clip(heavy_clip), "slash_down", 0.6))
	var light_clip: String = MELEE_LIGHT_CLIPS[melee_light_step % MELEE_LIGHT_CLIPS.size()]
	melee_light_step += 1
	return _punch_started(_play_player_combat_clip(_punch_clip(light_clip), "slash_side", 0.4))

# The first-person version of a punch clip, when the model has one.
func _punch_clip(clip: String) -> String:
	var variant: String = clip + "_fpp"
	if player.fpp_view_active and player.active_anim_player != null and player.active_anim_player.has_animation(variant):
		return variant
	return clip

func _punch_started(clip: String) -> String:
	if not clip.is_empty() and player.punch_fx != null:
		player.punch_fx.punch(clip)
	return clip

# =============================================================================
#  BLOCK 2A: DEFLECTION PARRY + RIPOSTE
# =============================================================================
# True while a close rival's strike is still on its way: the orb press must leave
# the parry window open for it instead of Z-vanishing out of range.
func _melee_strike_incoming() -> bool:
	if player == null:
		return false
	for t in target_stats.keys():
		if not is_instance_valid(t) or not (t is Node3D):
			continue
		var s: Dictionary = target_stats[t]
		var st: int = int(s["ai_state"])
		var pending: bool = st == AIState.TELEGRAPH or (st == AIState.STRIKE_ACTIVE and not bool(s.get("strike_hit_done", false)))
		if pending and player.global_position.distance_to((t as Node3D).global_position) <= DEFLECT_RANGE:
			return true
	return false

func _orb_parry_check() -> bool:
	if _melee_strike_incoming():
		return true
	return _check_active_parry_against_enemies()

func _perform_deflect_parry(td: Node3D, s: Dictionary, is_heavy: bool) -> void:
	player.tricks.begin("super_parry" if is_heavy else "parry")
	parry_window_timer = 0.0
	sonic_sway_holding = false
	deflect_recovery_timer = DEFLECT_RECOVERY_TIME
	if is_heavy:
		player.moment("super_parry")
	else:
		player.moment("parry")
	duel_parries_landed += 1
	var side_basis: Node3D = player.visual_root if player.visual_root else player
	var from_left: bool = (side_basis.global_transform.affine_inverse() * td.global_position).x < 0.0
	if player.has_trait("clean_read"):
		player.mana = minf(player.max_mana, player.mana + 30.0)
	elif player.has_trait("aureate_cage"):
		s["hp"] = maxf(1.0, float(s["hp"]) - tune("enemy_damage", 55.0) * (_rival_num(s, "heavy", 135.0) if is_heavy else FighterStats.power(s.get("stats", {}))) * FighterStats.CAGE_SHARE)
	if _answer_begins(td, s, is_heavy):
		return
	_play_player_combat_clip("parry_deflect_left" if from_left else "parry_deflect_right", "guard_sway", 0.3)
	player.state = PlayerController.MoveState.GROUND
	player.mana = minf(player.max_mana, player.mana + 20.0)
	var away: Vector3 = td.global_position - player.global_position
	away.y = 0.0
	away = away.normalized()
	s["ai_state"] = AIState.STAGGERED
	s["state_timer"] = DEFLECT_STAGGER_TIME
	s["combo_left"] = 0
	s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
	s["guard_timer"] = 0.0
	s["vel"] = away * (7.0 if is_heavy else 4.0)
	s["posture"] = minf(s["max_posture"], s["posture"] + (45.0 if is_heavy else 30.0))
	_boss_anim(s, "hit_recoil")
	for part in get_tree().get_nodes_in_group("target_ki"): # TARGET: his weapon arm is flung wide open
		part.flung_open(td, away)
	player.hit_feel("parry", td.global_position - player.global_position)
	player.fx_hit_flash(_rival_model_root(td), "parry")
	trigger_impact_slash(player.global_position.lerp(td.global_position, 0.5) + Vector3(0.0, 1.2, 0.0), -42.0 if from_left else 42.0, 1.1 if is_heavy else 0.9)
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_PARRY)
		player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0.0, 1.0, 0.0), BOSS_TELEGRAPH_PARRIABLE_COL, 2.0 if is_heavy else 1.6)
	simulate_clash(is_heavy)
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_DEFLECT_CLANG)
		if player.tricks.on("word"):
			player.dash_vfx.flash_impact_word("CLANNG!", td.global_position + Vector3(0.0, 1.4, 0.0))
	_register_parry(is_heavy)
	riposte_target = td
	riposte_timer = RIPOSTE_DELAY
	last_combat_action = "HEAVY DEFLECT!!" if is_heavy else "DEFLECT!!"

# Parry and answer in one movement (switch "new_hits"): the hand meets his wrist on the drawing that would have hurt, the picture stands, the arm is pushed
# across him, and out of the same turn comes the other fist. Only when his arm is really there and the two stand close; else the parry it always was.
const ANSWER_M: float = 1.9
const SHIN: float = 0.3 # a leg is taken so far up from the ankle to the knee
var _answer_td: Node3D = null
var _answer_limb: String = ""
var _answer: Dictionary = {}      # {td, limb}: his arm is still to be pushed away once the picture runs again

func _answer_begins(td: Node3D, s: Dictionary, is_heavy: bool) -> bool:
	if not FaceHits.on(player) or not player.has_own_library() or contact_log.is_empty() or (contact_log[-1] as Dictionary)["who"] != "rival" or int((contact_log[-1] as Dictionary)["frame"]) != Engine.get_physics_frames():
		return false
	var limb: String = _limb_of(s.get("anim", null), str((contact_log[-1] as Dictionary)["clip"]))
	var gap: Vector3 = td.global_position - player.global_position
	if not (limb.begins_with("Hand") or limb.begins_with("Foot")) or Vector2(gap.x, gap.z).length() > ANSWER_M or absf(gap.y) > 0.5 or not player.is_on_floor():
		return false
	var from_right: bool = limb.ends_with("L") # the rig's names: Arm_L hangs on the true right
	player.state = PlayerController.MoveState.GROUND
	player.mana = minf(player.max_mana, player.mana + 20.0)
	s["ai_state"] = AIState.STAGGERED
	s["state_timer"] = DEFLECT_STAGGER_TIME
	s["combo_left"] = 0
	s["telegraph_kind"] = BOSS_TELEGRAPH_NONE
	s["guard_timer"] = 0.0
	s["vel"] = Vector3.ZERO
	s["posture"] = minf(s["max_posture"], s["posture"] + (45.0 if is_heavy else 30.0))
	var leg: bool = limb.begins_with("Foot")
	var clip: String = _play_player_combat_clip(("parry_leg" if leg else "parry_answer") + ("" if from_right else "_b"), "parry_riposte", 0.4)
	_begin_strike(clip, tune("parry_answer_f", 12.0) / 60.0, _land_riposte.bind(td), "heavy")
	_strike["move"] = FighterStats.Move.RIPOSTE
	var body: Node = player.active_skeleton.get_node_or_null("TargetBody")
	if body != null:
		var his: Skeleton3D = FaceHits.skeleton_of(_rival_model_root(td))
		var wrist: int = his.find_bone(limb) if his != null else -1
		body.catch_wrist(clip, "L" if from_right else "R", func() -> Variant:
			if is_instance_valid(his) and wrist >= 0:
				return his.global_transform * his.get_bone_global_pose(wrist).origin.lerp(his.get_bone_global_pose(maxi(0, his.get_bone_parent(wrist))).origin, SHIN if leg else 0.0)
			return null)
	_answer = {"td": td, "right": from_right, "leg": leg}
	_answer_td = td
	_answer_limb = limb
	player.hit_feel("parry", gap, tune("parry_touch_f", 6.0))
	player.fx_hit_flash(_rival_model_root(td), "parry")
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_PARRY)
		player.dash_vfx.play_sfx(DashVFX.SFX_DEFLECT_CLANG)
		if player.tricks.on("word"):
			player.dash_vfx.flash_impact_word("CLANNG!", td.global_position + Vector3(0.0, 1.4, 0.0))
	if player.tricks.is_on("slash"):
		trigger_impact_slash(player.global_position.lerp(td.global_position, 0.5) + Vector3(0.0, 1.2, 0.0), -42.0, 0.9)
	simulate_clash(is_heavy)
	_register_parry(is_heavy)
	last_combat_action = "HEAVY DEFLECT!!" if is_heavy else "DEFLECT!!"
	return true

func _tick_answer() -> void:
	if _answer.is_empty() or player.hitstop_timer > 0.0:
		return
	var td: Variant = _answer["td"]
	if is_instance_valid(td):
		for part in get_tree().get_nodes_in_group("target_ki"):
			part.swept(td, ((td as Node3D).global_position - player.global_position) * Vector3(1.0, 0.0, 1.0), bool(_answer["right"]), bool(_answer["leg"]))
	_answer = {}

# The counter lands once the deflect's hitstop has released, so both read.
func _tick_riposte(delta: float) -> void:
	if deflect_recovery_timer > 0.0:
		deflect_recovery_timer = maxf(0.0, deflect_recovery_timer - delta)
	if riposte_timer <= 0.0 or player == null or player.hitstop_timer > 0.0:
		return
	riposte_timer -= delta
	if riposte_timer > 0.0:
		return
	var td: Node3D = riposte_target
	riposte_target = null
	if td == null or not is_instance_valid(td) or not target_stats.has(td) or player.is_defeated or not result_state.is_empty():
		return
	_begin_strike(_play_player_combat_clip("parry_riposte", "slash_side", 0.5), windup_s(false), _land_riposte.bind(td))
	_strike["move"] = FighterStats.Move.RIPOSTE

func _land_riposte(td: Node3D) -> void:
	if not is_instance_valid(td) or not target_stats.has(td):
		return
	var dir: Vector3 = (td.global_position - player.global_position).normalized()
	_note_move(FighterStats.Move.RIPOSTE)
	var dmg: float = RIPOSTE_BASE_DAMAGE * FighterStats.power(player.stats) * player.physical_strength * tune("deflect_riposte_mult", 1.35) * tune("player_damage_mult", 1.0)
	apply_damage(td, dmg, 40.0, Vector3(dir.x, 0.0, dir.z) * 5.0, true, "HEAVY")
	if result_state.is_empty():
		last_combat_action = "PARRY RIPOSTE!!"

# =============================================================================
#  BLOCK 2A: DUAL-THUMB POWER CAST
# =============================================================================
func is_spell_weaving() -> bool:
	return spell_weave_state == SPELL_WEAVE_CHARGE

func _is_cast_chord_pressed() -> bool:
	return Input.is_action_pressed("weave_a") and Input.is_action_pressed("weave_b")

func _are_both_thumbs_still() -> bool:
	return right_touch_id != -1 and left_weave_touch_id != -1 and not _right_orb_moved and not _left_orb_moved

func _can_power_cast() -> bool:
	if player == null or player.is_defeated or player.state == PlayerController.MoveState.HITSTUN or not result_state.is_empty() or build_mode_active:
		return false
	return not is_spell_weaving() or player.state != PlayerController.MoveState.DASH # a dash takes it out of his hands

func _tick_dual_cast(delta: float) -> void:
	var chord: bool = _is_cast_chord_pressed()
	if not is_spell_weaving():
		if (chord or _are_both_thumbs_still()) and _can_power_cast():
			cast_hold_time += delta
			if cast_hold_time * 1000.0 >= tune("dual_cast_hold_ms", 180.0):
				_begin_dual_cast(not _are_both_thumbs_still())
		else:
			cast_hold_time = 0.0
		return
	if not _can_power_cast():
		_end_dual_cast(false)
		return
	if cast_from_keys and not chord:
		_release_dual_cast()
		return
	# A lift that never reached _input (focus loss, menu) must not strand the cast.
	if not cast_from_keys and (right_touch_id == -1 or left_weave_touch_id == -1):
		_end_dual_cast(false)
		return
	var cast_tab: Dictionary = magic.KiCharge.table(player.stats, "cast")
	if not cast_tab.is_empty() and player.hitstop_timer <= 0.0:
		var word: String = magic.charge.tick(cast_tab, delta, player)
		cast_charge = magic.charge.intensity(cast_tab)
		if word == "release":
			_release_dual_cast()
			return
	elif cast_tab.is_empty():
		cast_charge = minf(1.0, cast_charge + tune("dual_cast_charge_rate", 0.85) * delta)
	var tilt: Vector2 = Vector2.ZERO
	if cast_from_keys:
		cast_thumb_spread = move_toward(cast_thumb_spread, 1.0 if Input.is_action_pressed("weave_wide") else -0.5, 4.0 * delta)
	else:
		var span: float = maxf(80.0, get_viewport().get_visible_rect().size.x * 0.2)
		cast_thumb_spread = clampf((right_touch_current.distance_to(left_weave_current) - _cast_start_separation) / span, -1.0, 1.0)
		tilt = ((right_touch_current - right_touch_start) + (left_weave_current - _left_orb_origin)) * 0.5 / right_dot_expanded_r
	player.set_dual_cast_pose(true, cast_charge, cast_thumb_spread, tilt)

func _begin_dual_cast(from_keys: bool) -> void:
	cancel_aura_flex()
	spell_weave_state = SPELL_WEAVE_CHARGE
	if magic != null:
		magic.element = ""
		magic.charge.reset("cast")
		magic.charge.t = magic.KiCharge.TAP_S
	cast_from_keys = from_keys
	cast_charge = 0.0
	cast_thumb_spread = 0.0
	_cast_start_separation = right_touch_current.distance_to(left_weave_current)
	sonic_sway_holding = false
	parry_window_timer = 0.0
	current_swipe_chain.clear()
	if player.state == PlayerController.MoveState.GUARD or player.state == PlayerController.MoveState.WINDUP:
		player.state = PlayerController.MoveState.GROUND
	# The cast aims at the rival, so it takes the lock if the duel is FREE.
	if auto_lock_enabled and not player.is_locked_on:
		player.toggle_lock_on()
	player.set_dual_cast_pose(true, 0.0, 0.0, Vector2.ZERO)
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_DUAL_CAST_HUM)
	last_combat_action = "SPELL WEAVE CHARGE"

# While weaving, the two thumbs only shape the spell: no strikes, sways or steps.
func _handle_weave_input(event: InputEvent) -> bool:
	if event is InputEventScreenDrag:
		if event.index == right_touch_id:
			right_touch_current = event.position
		elif event.index == left_weave_touch_id:
			left_weave_current = event.position
		else:
			return false
		return true
	if event is InputEventScreenTouch and not event.pressed and (event.index == right_touch_id or event.index == left_weave_touch_id):
		if event.canceled:
			_end_dual_cast(false)
		else:
			_release_dual_cast()
		return true
	return false

func _release_dual_cast() -> void:
	if cast_charge < CAST_MIN_CHARGE:
		_end_dual_cast(false)
		return
	if not magic.KiCharge.table(player.stats, "cast").is_empty():
		_strike_the_cast()
		return
	var power: float = (0.5 + cast_charge) * player.base_power
	if cast_thumb_spread > INK_NOVA_SPREAD:
		for t in target_stats.keys():
			if is_instance_valid(t) and t is Node3D and player.global_position.distance_to((t as Node3D).global_position) <= INK_NOVA_RADIUS:
				var out: Vector3 = ((t as Node3D).global_position - player.global_position).normalized()
				apply_damage(t as Node3D, INK_NOVA_DAMAGE * power, 70.0 * cast_charge, out * 9.0 + Vector3(0.0, 4.0, 0.0), false, "HEAVY")
		if player.dash_vfx:
			player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0.0, 1.0, 0.0), INK_CAST_COLOR, 4.5)
			player.dash_vfx.check_destruction(player.global_position, INK_NOVA_RADIUS * 0.6, Vector3.UP, true)
		last_combat_action = "INK NOVA!!"
	else:
		_spawn_spell_projectile(INK_CAST_COLOR, INK_LANCE_SPEED, INK_LANCE_DAMAGE * power, 80.0 * cast_charge)
		if player.dash_vfx:
			player.dash_vfx.spawn_step_sigil(player.global_position + Vector3(0.0, 1.0, 0.0), INK_CAST_COLOR, 1.8)
		last_combat_action = "INK LANCE!!"
	player.trigger_hitstop(0.04, 0.3 + 0.3 * cast_charge)
	if player.dash_vfx:
		player.dash_vfx.play_sfx(DashVFX.SFX_DUAL_CAST_FIRE)
	_end_dual_cast(true)

# Magic and fist together: he drives his fist through what he has gathered. It leaves on the contact drawing; whoever stands right before it also takes the blow.
func _strike_the_cast() -> void:
	var tab: Dictionary = magic.KiCharge.table(player.stats, "cast")
	var i: float = cast_charge
	var stage: int = magic.KiCharge.stage(i)
	var dmg: float = magic.KiCharge.damage(tab, stage) * player.base_power
	magic.last_cast = {"element": "fire", "intensity": i, "stage": stage, "damage": dmg, "mana": magic.charge.paid, "spawned": true}
	magic.charge.reset()
	_end_dual_cast(true)
	player.slash_anim_lock = 0.0
	last_combat_action = "FIST THROUGH FIRE%s" % ["", " II", " III", " MAX"][stage]
	var clip: String = _play_player_combat_clip("cast_fire", "dual_cast_release", 1.0)
	_begin_strike(clip, 10.0 / 60.0, func() -> void:
		player.trigger_hitstop(0.05 + 0.015 * stage, 0.4 + 0.2 * i)
		magic._let_go("fire", i, stage, dmg, 1), "still")
	_strike["move"] = FighterStats.Move.CAST0 + stage
	_strike["heavy"] = true
	player.slash_anim_lock = maxf(player.slash_anim_lock, 1.0)

# Single exit for every cast, fired or cancelled: pose, orbs and timers all reset.
func _end_dual_cast(fired: bool) -> void:
	if player:
		player.set_dual_cast_pose(false, cast_charge if fired else 0.0, 0.0, Vector2.ZERO)
		if player.state == PlayerController.MoveState.GUARD or player.state == PlayerController.MoveState.WINDUP:
			player.state = PlayerController.MoveState.GROUND
	spell_weave_state = ""
	cast_hold_time = 0.0
	cast_charge = 0.0
	cast_thumb_spread = 0.0
	cast_from_keys = false
	right_touch_id = -1
	left_weave_touch_id = -1
	sonic_sway_holding = false
	is_right_dot_active = right_dot_pinned
	is_left_dot_active = left_dot_pinned
	current_swipe_chain.clear()
