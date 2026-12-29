extends RefCounted

# Hand to hand (switch "close_fight", solo fights of the fighter with a movement library of his own). Gestures only:
#   hold the ATK pad (guard) and push up: he reaches for the rival. Or: hold the pad through a perfect parry and the hand stays on the wrist it has caught.
#   he has him: a tap is a knee, a pull to a side throws him there, down slams him into the floor, up throws him into the air. Too long and he bursts loose.
#   the rival does the same, most of all to somebody who hides behind his guard: a dash or a step evades the reach, a parry turns it round, and whoever is
#   held gets out with any swipe or tap in time.
# While one has the other nobody's own legs count: this file puts both where they stand, on the way of the throw too.
const FaceHits := preload("res://face_hits.gd")
const ContactSync := preload("res://contact_sync.gd")
enum Phase { NONE, REACH, HOLD, THROW, CAUGHT, TOSSED, LOOSE }
const GRAB: String = "GRAB"       # telegraph_kind of the rival's reach
const KNEE_PULL_M: float = 0.13
const HOLD_M: float = 0.84        # between the two while one has the other
# How a throw goes, by its share of time: [share, degrees round the thrower, metres from him, height, degrees tipped over backwards, metres his body is drawn back over the thrower]
const WAYS: Dictionary = {
	"side": [[0.0, 0.0, 0.84, 0.0, 0.0], [0.38, 26.0, 0.88, 0.12, 12.0], [0.75, 70.0, 1.0, 0.30, 30.0], [1.0, 104.0, 1.2, 0.35, 48.0]],
	"down": [[0.0, 0.0, 0.84, 0.0, 0.0, 0.0], [0.2, 0.0, 0.85, 0.05, 0.0, 0.0], [0.55, 0.0, 0.76, 1.0, 58.0, 0.55], [0.74, 0.0, 0.8, 1.55, 90.0, 1.3], [1.0, 0.0, 1.1, 0.0, 86.0, 0.0]],
	"up": [[0.0, 0.0, 0.84, 0.0, 0.0], [0.5, 0.0, 0.85, 0.0, 0.0], [1.0, 0.0, 0.8, 0.75, -14.0]],
}
# The same ways for whoever has drawings of his own for being thrown ("flung_*"): how he lies in the air is in the drawing, only the place is here.
const OWN_WAYS: Dictionary = {
	"side": [[0.0, 0.0, 0.84, 0.0], [0.25, 8.0, 0.80, 0.0], [0.5, 34.0, 0.92, 0.10], [0.75, 74.0, 1.04, 0.24], [1.0, 104.0, 1.18, 0.34]],
	"down": [[0.0, 0.0, 0.84, 0.0], [0.18, 0.0, 0.74, 0.0], [0.36, 0.0, 0.52, 0.62], [0.55, 0.0, 0.16, 1.18], [0.73, 0.0, 0.06, 1.26], [0.87, 0.0, 0.62, 1.0], [1.0, 0.0, 1.10, 0.0]],
	"up": [[0.0, 0.0, 0.84, 0.0], [0.5, 0.0, 0.72, -0.04], [0.83, 0.0, 0.66, 0.42], [1.0, 0.0, 0.70, 0.75]],
}
const TIMES: Dictionary = {"side": 8.0 / 24.0, "down": 11.0 / 24.0, "up": 6.0 / 24.0}

var phase: Phase = Phase.NONE
var him: Node3D = null            # the other one, whoever has whom
var t: float = 0.0
var kind: String = ""             # side, down, up
var side: float = 1.0             # +1 = the thrower's own left
var knees: int = 0
var said: String = ""             # the last thing that came of it, for the gate: got, slipped, missed, threw side.., loose, caught, tossed, escaped, evaded, turned
var luck: float = -1.0            # tests: 0..1 instead of a throw of the dice
var _knee_t: float = -1.0
var _ahead := Vector3.FORWARD     # from the thrower to the thrown, when it began
var _foot := Vector3.ZERO
var _wait: float = 0.0            # before the next reach
var _his_wait: float = 4.0
var _guarded: float = 0.0         # how long the player has been hiding
var _pulled_from := Vector2.ZERO
var _body: CharacterBody3D = null  # the player
var _higher: float = 0.0          # the two do not stand at the same height of their bodies: so much the held one is above the holder
var _early: bool = false          # the hands go for him before they arrive

static func on(p: Node) -> bool:
	return FaceHits.on(p) and p.has_own_library() and p.tune_bool("close_fight", true)

func busy() -> bool:
	return phase != Phase.NONE

func holds() -> bool:
	return phase == Phase.HOLD

# This rival is where close_fight.gd puts him.
func owns(td: Node3D) -> bool:
	return td == him and phase in [Phase.HOLD, Phase.THROW, Phase.CAUGHT, Phase.TOSSED]

func drop(c: Node = null) -> void:
	if c != null:
		_open_hands(c)
		if is_instance_valid(him) and c.target_stats.has(him):
			_upright(c, him)
	_apart(true)
	phase = Phase.NONE
	him = null
	_knee_t = -1.0

func reset(c: Node) -> void:
	drop(c)
	_wait = 0.0
	_his_wait = 4.0
	_guarded = 0.0

# --- The player ----------------------------------------------------------------------------------------------------------------------

func reach(c: Node) -> bool:
	var p: Node = c.player
	if busy() or _wait > 0.0 or not on(p) or not c._pc_can_act() or not p.is_on_floor() or c.strike_pending() or p.state in [p.MoveState.HITSTUN, p.MoveState.DASH]:
		return false
	him = c.primary_rival()
	if him == null or not c.target_stats.has(him):
		return false
	c.half.drop()
	c.parry_window_timer = 0.0
	c.pc_guard_held = false
	c.sonic_sway_holding = false
	p.state = p.MoveState.GROUND
	_begin(Phase.REACH)
	_wait = c.tune("grab_cooldown_s", 0.6)
	_early = false
	_play(c, "seize", 0.6)
	p.dash_vfx.play_sfx("slash")
	c.last_combat_action = "REACHES FOR HIM"
	return true

# The finger is still down after a perfect parry: the hand that met the wrist stays on it.
func catch_arm(c: Node, td: Node3D, limb: String) -> void:
	him = td
	c._cancel_strike()
	_have(c, limb)
	said = "caught his arm"
	c.last_combat_action = "CAUGHT HIS ARM!"

func _have(c: Node, limb: String = "") -> void:
	var p: Node = c.player
	var s: Dictionary = c.target_stats[him]
	_begin(Phase.HOLD)
	knees = 0
	_knee_t = -1.0
	said = "got"
	_ahead = _flat(him.global_position - p.global_position)
	s["swing_clip"] = ""
	s["guard_timer"] = 0.0
	s["feint_pending"] = false
	s["telegraph_kind"] = c.BOSS_TELEGRAPH_NONE
	s["combo_left"] = 0
	c._stand_up(him, s)
	_higher = him.global_position.y - p.global_position.y
	_play(c, "got_him", 0.5)
	_he_plays(s, "seized")
	_feels_held(c, him, _ahead, true)
	_take_hold(p.active_skeleton, FaceHits.skeleton_of(c._rival_model_root(him)), limb)
	p.dash_vfx.play_sfx("guard")
	p.hit_feel("light", _ahead)
	c.last_combat_action = "GOT HIM!"

# Tap or swipe while something of all this goes on. True = it belonged to it.
func gesture(c: Node, pull: Vector2) -> bool:
	match phase:
		Phase.HOLD:
			if pull == Vector2.ZERO:
				if _knee_t < 0.0 and knees < 3:
					_knee_t = 0.0
					knees += 1
					_play(c, "knee_him", 0.5, true)
				return true
			_throw(c, pull)
			return true
		Phase.CAUGHT:
			_burst(c)
			return true
	return busy()

# A dash: out of his hands with it, or away from the one he holds. False = nothing more comes of it.
func dash_asked(c: Node) -> bool:
	if phase == Phase.CAUGHT:
		_burst(c)
		return false
	if phase == Phase.HOLD or phase == Phase.REACH:
		_feels_held(c, him, _ahead, false)
		drop(c)
	return phase == Phase.NONE

func _throw(c: Node, pull: Vector2) -> void:
	var p: Node = c.player
	var s: Dictionary = c.target_stats[him]
	_begin(Phase.THROW)
	_knee_t = -1.0
	_foot = p.global_position
	_ahead = _flat(him.global_position - p.global_position)
	kind = "down" if pull.y > absf(pull.x) else ("up" if -pull.y > absf(pull.x) else "side")
	var to_right: Vector3 = p.camera.global_transform.basis.x
	side = signf((to_right * signf(pull.x)).dot(_ahead.rotated(Vector3.UP, PI * 0.5))) if kind == "side" else 1.0
	side = side if side != 0.0 else 1.0
	_play(c, "throw_" + kind + ("_b" if side < 0.0 else ""), 0.7, true)
	_he_plays(s, _flung())
	_feels_held(c, him, _ahead, false)
	_carry_hold(p.active_skeleton, FaceHits.skeleton_of(c._rival_model_root(him)))
	p.dash_vfx.play_sfx("slash_heavy")

func _thrown(c: Node) -> void:
	var p: Node = c.player
	var td: Node3D = him
	var s: Dictionary = c.target_stats[td]
	var out: Vector3 = _ahead.rotated(Vector3.UP, deg_to_rad(90.0 * side)) if kind == "side" else _ahead
	var base: float = c.tune("grab_damage", 1.0) * c.tune("player_damage_mult", 1.0) * p.physical_strength * p.FighterStats.power(p.stats)
	_open_hands(c)
	_feels_held(c, td, _ahead, false)
	said = "threw " + kind
	s["react_way"] = out
	p.tricks.begin("throw")
	match kind:
		"side":
			c.apply_damage(td, 120.0 * base, 24.0, out * c.tune("grab_throw_ms", 17.0) + Vector3.UP * 5.0, false, "THROW")
			c.last_combat_action = "THROWN!"
		"down":
			c.apply_damage(td, 170.0 * base, 34.0, _ahead * 2.0, true, "THROW")
			p.fight_director.impacts.ground_crack(td.global_position)
			p.dash_vfx.spawn_cel_smoke(td.global_position - Vector3.UP * 0.7, 6, Vector3.UP, 1.0)
			p.dash_vfx.play_sfx("rubble")
			p.fight_director.gore.break_bone(td, c.tune("gore_bone_s", 1.2))
			c.last_combat_action = "INTO THE FLOOR!"
		"up":
			c.apply_damage(td, 60.0 * base, 14.0, Vector3.UP * 12.0 + _ahead * 2.0, false, "THROW")
			c.last_combat_action = "UP!"
	if int(s["ai_state"]) == c.AIState.DEAD:
		_begin(Phase.LOOSE)
		return
	s.erase("face_then")
	c.straighten(td, s)
	if kind == "down":
		_lies(c, td, s)
		s["vel"] = _ahead * 1.5
		if int(s["ai_state"]) != c.AIState.STAGGERED: # not when that broke his posture
			s["ai_state"] = c.AIState.LAUNCHED
			s["state_timer"] = 1.15 if not _own(s, "getup") else 1.28
	else:
		_upright(c, td)
		if _own(s, "thrown_up"):
			_he_plays(s, "thrown_up" if kind == "up" else _flung().replace("flung", "thrown"))
		s["react_way"] = out
		if not _own(s, "thrown_up"):
			for part in p.get_tree().get_nodes_in_group("target_ki"):
				part.struck(td, "hook_heavy", out, side > 0.0)
		if int(s["ai_state"]) == c.AIState.LAUNCHED and (kind == "side" or _own(s, "getup")):
			s["state_timer"] = (1.5 if not _own(s, "getup") else 1.7) if kind == "side" else 1.2
			s["drop_s"] = 0.0 # he comes down on his back and has to get up
	_begin(Phase.LOOSE)

# --- The rival -----------------------------------------------------------------------------------------------------------------------

# He is near and could strike: does he reach instead?
func he_reaches(c: Node, td: Node3D, s: Dictionary) -> bool:
	var p: Node = c.player
	var much: float = c.tune("rival_grab", 0.16)
	if busy() or much <= 0.0 or _his_wait > 0.0 or not on(p) or not p.is_on_floor() or p.state == p.MoveState.HITSTUN:
		return false
	var chance: float = minf(1.0, much * (3.0 if _guarded > 0.35 else 1.0))
	if (luck if luck >= 0.0 else randf()) >= chance:
		_his_wait = 0.8 # asked again a little later, not on every blow
		return false
	_his_wait = c.tune("rival_grab_every_s", 6.0)
	s["combo_left"] = 1
	c._begin_telegraph(s, td)
	s["feint_pending"] = false
	s["feint_done"] = true
	s["telegraph_kind"] = GRAB
	s["guard_timer"] = 0.0 # both hands are open
	s["state_timer"] = maxf(float(s["state_timer"]), c.tune("rival_grab_warn_s", 0.42))
	var ap: Variant = s.get("anim", null)
	c._rival_windup(s, "seize" if is_instance_valid(ap) and (ap as AnimationPlayer).has_animation("seize") else "cross_r", float(s["state_timer"]))
	p.dash_vfx.play_sfx(DashVFX.SFX_UNBLOCKABLE_WARN)
	return true

# His hands arrive. A guard is no help against them.
func his_hands(c: Node, td: Node3D, s: Dictionary) -> void:
	var p: Node = c.player
	him = td
	if c.parry_window_timer > 0.0 and p.state != p.MoveState.HITSTUN: # turned round: now he is the one who is held
		c.parry_window_timer = 0.0
		c.duel_parries_landed += 1
		c._register_parry(false)
		p.tricks.begin("parry")
		p.state = p.MoveState.GROUND
		_have(c)
		said = "turned"
		c.last_combat_action = "TURNED ROUND!"
		return
	if p.dash_evades() or p.sway_timer > 0.0 or not p.is_on_floor() or p.state == p.MoveState.HITSTUN:
		said = "evaded"
		if p.dash_evades():
			c.duel_perfect_dodges += 1
			p.mana = minf(p.max_mana, p.mana + 18.0)
		s["ai_state"] = c.AIState.BAITED_WHIFF
		s["state_timer"] = 0.6
		c.last_combat_action = "SLIPPED HIS HANDS!"
		him = null
		return
	c._cancel_strike()
	c.half.drop()
	c.clear_input_buffer()
	_begin(Phase.CAUGHT)
	_foot = td.global_position
	_ahead = _flat(p.global_position - td.global_position)
	said = "caught"
	c.pc_guard_held = false
	c.sonic_sway_holding = false
	_stuck(p)
	_higher = p.global_position.y - td.global_position.y
	_play(c, "seized", 0.6)
	_he_plays(s, "got_him")
	_take_hold(FaceHits.skeleton_of(c._rival_model_root(td)), p.active_skeleton, "")
	p.dash_vfx.play_sfx("guard")
	p.hit_feel("light", -_ahead)
	c.last_combat_action = "HE HAS YOU! STRIKE TO GET OUT"

func _burst(c: Node) -> void: # out of his hands
	var p: Node = c.player
	var s: Dictionary = c.target_stats[him]
	_open_hands(c)
	said = "escaped"
	p.state = p.MoveState.GROUND
	p.hitstun_timer = 0.0
	_play(c, "break_free", 0.36, true)
	p.velocity = _ahead * 5.0
	s["vel"] = -_ahead * 7.0
	s["ai_state"] = c.AIState.STAGGERED
	s["state_timer"] = 0.55
	_he_plays(s, "pushed_off")
	p.mana = minf(p.max_mana, p.mana + 10.0)
	p.dash_vfx.play_sfx(DashVFX.SFX_PARRY)
	p.hit_feel("light", -_ahead)
	c.last_combat_action = "OUT OF HIS HANDS!"
	_begin(Phase.LOOSE)

func _toss(c: Node) -> void: # not out in time
	var s: Dictionary = c.target_stats[him]
	_begin(Phase.TOSSED)
	_foot = him.global_position
	kind = "down" if int(s.get("telegraph_seq", 0)) % 2 == 0 else "side"
	side = 1.0 if int(s.get("telegraph_seq", 0)) % 4 < 2 else -1.0
	_he_plays(s, "throw_" + kind + ("_b" if side < 0.0 and kind == "side" else ""))
	_play(c, _flung(), 0.7, true)
	_carry_hold(FaceHits.skeleton_of(c._rival_model_root(him)), c.player.active_skeleton)
	c.player.dash_vfx.play_sfx("slash_heavy")

func _tossed(c: Node) -> void:
	var p: Node = c.player
	var s: Dictionary = c.target_stats[him]
	var out: Vector3 = _ahead.rotated(Vector3.UP, deg_to_rad(90.0 * side)) if kind == "side" else _ahead
	_open_hands(c)
	said = "tossed"
	p.visual_root.rotation.x = 0.0
	s["ai_state"] = c.AIState.IDLE
	s["state_timer"] = c._attack_cooldown_for(s) + 0.5
	s["telegraph_kind"] = c.BOSS_TELEGRAPH_NONE
	s["combo_step"] = 0
	if kind == "down":
		p.fight_director.impacts.ground_crack(p.global_position)
	if p.own_moves != null:
		p.own_moves.flight = "thrown_down" if kind == "down" else _flung().replace("flung", "thrown")
	c.hurt_by_throw(c.tune("enemy_damage", 55.0) * c.tune("rival_grab_damage", 1.7) * p.FighterStats.power(s.get("stats", {})), out * (4.0 if kind == "down" else 13.0) + Vector3.UP * (4.5 if kind == "down" else 6.0))
	p.hit_feel("heavy", out)
	c.last_combat_action = "THROWN!" if c.result_state.is_empty() else c.last_combat_action
	_begin(Phase.LOOSE)

# --- Every tick ----------------------------------------------------------------------------------------------------------------------

func tick(c: Node, delta: float) -> void:
	var p: Node = c.player
	_body = p
	_guarded = _guarded + delta if p.state == p.MoveState.GUARD else maxf(0.0, _guarded - delta * 2.0)
	if p.hitstop_timer > 0.0:
		return
	_wait = maxf(0.0, _wait - delta)
	_his_wait = maxf(0.0, _his_wait - delta)
	if phase == Phase.NONE:
		_keep_the_wrist(c)
		return
	if phase != Phase.LOOSE and (not is_instance_valid(him) or not c.target_stats.has(him) or p.is_defeated or int(c.target_stats[him]["ai_state"]) in [c.AIState.DEAD, c.AIState.RAGDOLL_KO]):
		drop(c)
		return
	t += delta
	match phase:
		Phase.REACH: _tick_reach(c)
		Phase.HOLD: _tick_hold(c, delta)
		Phase.THROW:
			p.slash_anim_lock = maxf(p.slash_anim_lock, 0.12)
			_still(c.target_stats[him], c)
			_carry(c, him, minf(1.0, t / float(TIMES[kind])))
			if t >= float(TIMES[kind]) - 0.001:
				_thrown(c)
		Phase.CAUGHT:
			_stuck(p)
			_still(c.target_stats[him], c)
			p.global_position = p.global_position.lerp(_foot + _ahead * HOLD_M, 0.3)
			if t >= c.tune("grab_escape_s", 0.5):
				_toss(c)
		Phase.TOSSED:
			_stuck(p)
			_still(c.target_stats[him], c)
			_carry(c, p, minf(1.0, t / float(TIMES[kind])))
			if t >= float(TIMES[kind]) - 0.001:
				_tossed(c)
		Phase.LOOSE:
			if t >= 0.24:
				phase = Phase.NONE
				him = null

func _tick_reach(c: Node) -> void:
	var p: Node = c.player
	if p.state == p.MoveState.HITSTUN:
		drop()
		return
	var s: Dictionary = c.target_stats[him]
	var gap: Vector3 = him.global_position - p.global_position
	var left: float = c.tune("grab_reach_f", 10.0) / 60.0 - t
	if not _early and left < 0.07 and Vector2(gap.x, gap.z).length() < c.tune("grab_reach_m", 1.6): # they close on the collar, not on the air beside it
		_early = true
		_take_hold(p.active_skeleton, FaceHits.skeleton_of(c._rival_model_root(him)), "")
	if left > 0.001:
		return
	if Vector2(gap.x, gap.z).length() > c.tune("grab_reach_m", 1.6) or absf(gap.y) > 0.6 or int(s["ai_state"]) == c.AIState.LAUNCHED or s.has("lie_down"):
		_misses(c, "missed")
		c.last_combat_action = "HANDS CLOSE ON NOTHING"
		return
	var free: bool = int(s["ai_state"]) in [c.AIState.IDLE, c.AIState.PURSUIT] and float(s.get("guard_timer", 0.0)) <= 0.0 and c.ai_mode == c.AIMode.ADAPTIVE_RIVAL
	if free and (luck if luck >= 0.0 else randf()) < c.tune("grab_slip", 0.12) * float(s.get("threat_tier", 1)): # whoever hides behind a guard cannot slip away
		_misses(c, "slipped")
		s["vel"] = _flat(gap) * 11.0
		s["state_timer"] = 0.3
		c._boss_anim(s, "dash_lunge")
		c.last_combat_action = "HE SLIPPED AWAY"
		return
	_have(c)

func _misses(c: Node, what: String) -> void:
	said = what
	_open_hands(c)
	_begin(Phase.LOOSE)
	t = -0.1

func _tick_hold(c: Node, delta: float) -> void:
	var p: Node = c.player
	var s: Dictionary = c.target_stats[him]
	p.slash_anim_lock = maxf(p.slash_anim_lock, 0.12)
	_still(s, c)
	var yank: float = smoothstep(0.08, 0.17, t) * (1.0 - smoothstep(0.24, 0.46, t)) * 0.04 if knees == 0 else 0.0
	var goal: Vector3 = p.global_position + _ahead * (HOLD_M - yank - (KNEE_PULL_M if _knee_t >= 0.0 and _knee_t < 0.25 else 0.0)) # he is pulled onto the knee
	him.global_position = him.global_position.lerp(Vector3(goal.x, p.global_position.y + _higher, goal.z), 1.0 - exp(-18.0 * delta))
	him.rotation = Vector3(0.0, atan2(_ahead.x, _ahead.z), 0.0)
	if _knee_t >= 0.0:
		var was: float = _knee_t
		_knee_t += delta
		if was < 4.0 / 24.0 and _knee_t >= 4.0 / 24.0:
			_knee_lands(c, s)
		elif _knee_t > 0.42:
			_knee_t = -1.0
			_play(c, "has_him", 0.5)
	if phase == Phase.HOLD and t >= c.tune("grab_hold_s", 1.1) and _knee_t < 0.0: # too long
		_open_hands(c)
		_feels_held(c, him, _ahead, false)
		said = "loose"
		_he_plays(s, "break_free")
		s["ai_state"] = c.AIState.IDLE
		s["state_timer"] = 0.45
		s["vel"] = _ahead * 6.0
		p.velocity = -_ahead * 5.0
		_play(c, "pushed_off", 0.3, true)
		p.dash_vfx.play_sfx("guard")
		p.hit_feel("light", -_ahead)
		c.last_combat_action = "HE BURSTS LOOSE"
		_begin(Phase.LOOSE)

func _knee_lands(c: Node, s: Dictionary) -> void:
	var p: Node = c.player
	ContactSync.strike(p.active_anim_player, p.current_anim_clip, 4.0 / 24.0) # the drawing with the knee in him, before the picture stands
	c.apply_damage(him, 45.0 * c.tune("grab_damage", 1.0) * c.tune("player_damage_mult", 1.0) * p.physical_strength * p.FighterStats.power(p.stats), 10.0, Vector3.ZERO, false, "KNEE")
	if int(s["ai_state"]) == c.AIState.DEAD or him == null:
		return
	t = maxf(0.0, t - 0.25)
	s.erase("face_then")
	c.straighten(him, s)
	_he_plays(s, "kneed" if _own(s, "kneed") else "caught")
	_feels_held(c, him, _ahead, true)
	if not _own(s, "kneed"):
		for part in c.get_tree().get_nodes_in_group("target_ki"):
			part.kneed(him)

# Held or thrown he does nothing of his own.
func _still(s: Dictionary, c: Node) -> void:
	s["vel"] = Vector3.ZERO
	s["ai_state"] = c.AIState.STAGGERED
	s["state_timer"] = 0.3
	s["telegraph_kind"] = c.BOSS_TELEGRAPH_NONE
	s["swing_clip"] = ""

func _stuck(p: Node) -> void: # the player in his hands
	p.state = p.MoveState.HITSTUN
	p.hitstun_timer = maxf(p.hitstun_timer, 0.1)
	p.velocity = Vector3.ZERO
	p.slash_anim_lock = maxf(p.slash_anim_lock, 0.12)

# The player's legs belong to the hold as well.
func drive(c: Node) -> void:
	var p: Node = c.player
	if phase == Phase.REACH and p.state != p.MoveState.HITSTUN and is_instance_valid(him) and p.hitstop_timer <= 0.0:
		var gap: Vector3 = (him.global_position - p.global_position) * Vector3(1.0, 0.0, 1.0)
		var left: float = maxf(0.02, c.tune("grab_reach_f", 10.0) / 60.0 - t)
		var go: float = clampf(gap.length() - HOLD_M, 0.0, c.tune("grab_step_m", 1.5))
		p.velocity = gap.normalized() * minf(go / left, 13.0) + Vector3.UP * p.velocity.y
	elif phase in [Phase.HOLD, Phase.THROW, Phase.CAUGHT, Phase.TOSSED]:
		p.velocity = Vector3.ZERO

# Along the way of the throw, `who` round the other.
func _carry(c: Node, who: Node3D, u: float) -> void:
	var drawn: bool = who == c.player or _own(c.target_stats[who], "flung_up")
	var row: Array = OWN_WAYS[kind] if drawn else WAYS[kind]
	var now: Array = row[-1]
	for i in range(1, row.size()):
		if u <= float(row[i][0]):
			var w: float = (u - float(row[i - 1][0])) / (float(row[i][0]) - float(row[i - 1][0]))
			now = [u]
			for k in range(1, (row[i] as Array).size()):
				now.append(lerpf(row[i - 1][k], row[i][k], w))
			break
	var dir: Vector3 = _ahead.rotated(Vector3.UP, deg_to_rad(float(now[1]) * side))
	var at: Vector3 = c.player.keep_inside_arena(_foot + dir * float(now[2]))
	who.global_position = Vector3(at.x, _foot.y + _higher + float(now[3]), at.z)
	if who == c.player:
		return
	who.rotation = Vector3(0.0, atan2(dir.x, dir.z), 0.0)
	if drawn:
		return
	var model: Node3D = c._rival_model_root(who)
	var s: Dictionary = c.target_stats[who]
	if model == who:
		return
	if not s.has("model_basis"):
		s["model_basis"] = model.basis
	var axis: Vector3 = Vector3.UP.cross(who.global_basis.orthonormalized().inverse() * dir).normalized()
	model.basis = Basis(axis, deg_to_rad(float(now[4]))) * (s["model_basis"] as Basis)
	if now.size() > 5:
		if not s.has("carry_at"):
			s["carry_at"] = model.position
		model.position = (s["carry_at"] as Vector3) - who.global_basis.orthonormalized().inverse() * dir * float(now[5])

# On his back where the slam left him; gesture_combat.gd lets him lie and get up.
func _lies(c: Node, td: Node3D, s: Dictionary) -> void:
	if _own(s, "down"):
		s["react_way"] = _ahead
		s["drop_s"] = 0.0
		c.hits_the_floor(td, s)
		return
	var model: Node3D = c._rival_model_root(td)
	if s.has("carry_at"):
		model.position = s["carry_at"]
		s.erase("carry_at")
	if model != td and not s.has("model_at"):
		s["model_at"] = model.position
	s["react_way"] = _ahead
	s["lie_down"] = 1.0
	s["drop_s"] = 0.02
	c._lay_down(td, s, 0.0)

func _upright(c: Node, td: Node3D) -> void:
	var s: Dictionary = c.target_stats[td]
	if s.has("carry_at"):
		(c._rival_model_root(td) as Node3D).position = s["carry_at"]
		s.erase("carry_at")
	if s.has("model_basis"):
		c._stand_up(td, s)

# --- Pictures ------------------------------------------------------------------------------------------------------------------------

func _begin(what: Phase) -> void:
	phase = what
	t = 0.0
	_apart(not what in [Phase.HOLD, Phase.THROW, Phase.CAUGHT, Phase.TOSSED])

# While one holds the other their bodies do not push each other away.
func _apart(yes: bool) -> void:
	if _body == null or not is_instance_valid(him) or not him is PhysicsBody3D:
		return
	if yes:
		_body.remove_collision_exception_with(him)
	else:
		_body.add_collision_exception_with(him)

func _flat(v: Vector3) -> Vector3:
	var out := Vector3(v.x, 0.0, v.z)
	return out.normalized() if out.length() > 0.01 else Vector3.FORWARD

func _play(c: Node, clip: String, lock: float, again: bool = false) -> void:
	var p: Node = c.player
	if again:
		p.current_anim_clip = ""
	p.slash_anim_lock = 0.0
	c._play_player_combat_clip(clip, "guard_sway", lock)

func _flung() -> String:
	return "flung_" + kind + ("_b" if side < 0.0 and kind == "side" else "")

static func _own(s: Dictionary, clip: String) -> bool:
	var ap: Variant = s.get("anim", null)
	return is_instance_valid(ap) and ap is AnimationPlayer and (ap as AnimationPlayer).has_animation(clip)

func _he_plays(s: Dictionary, clip: String) -> void:
	var ap: Variant = s.get("anim", null)
	if not is_instance_valid(ap) or not (ap is AnimationPlayer):
		return
	var a: AnimationPlayer = ap
	a.remove_meta("swing")
	var name: String = clip if a.has_animation(clip) else str({"got_him": "has_him", "seized": "hit_recoil", "caught": "hit_recoil", "pushed_off": "hit_recoil"}.get(clip, "hit_recoil" if clip.begins_with("flung") else "guard_sway"))
	if not a.has_animation(name):
		name = "guard_sway"
	if a.has_animation(name):
		a.stop(true)
		a.play(name)
		a.seek(0.0, true)
	s["react_clip"] = true

# One hand on the collar, one on the near arm; after a parry on the wrist it has caught (rig names: Arm_L is the true right).
func _take_hold(mine: Skeleton3D, his: Skeleton3D, limb: String) -> void:
	var body: Node = mine.get_node_or_null("TargetBody") if mine != null else null
	if body == null or his == null:
		return
	var neck: int = his.find_bone("Neck")
	var arm: int = his.find_bone(limb if limb != "" else "Elbow_R")
	var hand: String = "L" if limb == "" or limb.ends_with("L") else "R"
	body.grip({
		hand: func() -> Variant:
			if not is_instance_valid(his) or arm < 0:
				return null
			return his.global_transform * his.get_bone_global_pose(arm).origin,
		("R" if hand == "L" else "L"): func() -> Variant:
			if not is_instance_valid(his) or neck < 0:
				return null
			var at: Vector3 = his.global_transform * his.get_bone_global_pose(neck).origin
			return at + _flat(mine.global_position - at) * 0.09 + Vector3.DOWN * 0.05})

# Carried: one hand stays at the collar, the other goes under him.
func _carry_hold(mine: Skeleton3D, his: Skeleton3D) -> void:
	var body: Node = mine.get_node_or_null("TargetBody") if mine != null else null
	if body == null or his == null or kind == "side":
		return
	var under: Callable = func(bone: int) -> Variant:
		if not is_instance_valid(his) or bone < 0:
			return null
		return his.global_transform * his.get_bone_global_pose(bone).origin + Vector3.DOWN * 0.10
	body.grip({"R": under.bind(his.find_bone("Hips")), "L": under.bind(his.find_bone("Chest"))})

func _open_hands(c: Node) -> void:
	for skel in [c.player.active_skeleton, FaceHits.skeleton_of(c._rival_model_root(him)) if is_instance_valid(him) else null]:
		if skel != null and is_instance_valid(skel):
			var body: Node = skel.get_node_or_null("TargetBody")
			if body != null:
				body.let_go()

func _feels_held(c: Node, td: Node3D, way: Vector3, now: bool) -> void:
	for part in c.get_tree().get_nodes_in_group("target_ki"):
		part.held(td, way, now)

# --- The finger ----------------------------------------------------------------------------------------------------------------------

# It has rested on the pad (the guard is up) and now goes up: he reaches. Once he has him the same finger pulls him where he shall fly.
func finger(c: Node, from: Vector2, now: Vector2, rested_s: float) -> bool:
	if phase == Phase.HOLD:
		if _pulled_from == Vector2.ZERO:
			_pulled_from = now
		var pull: Vector2 = now - _pulled_from
		if pull.length() >= c.tune("grab_pull_px", 56.0):
			_pulled_from = Vector2.ZERO
			gesture(c, pull)
		return true
	_pulled_from = Vector2.ZERO
	if busy():
		return true
	var way: Vector2 = now - from
	return rested_s >= c.tune("grab_rest_s", 0.2) and -way.y >= c.tune("atk_swipe_px", 24.0) and -way.y > absf(way.x) * 1.4 and reach(c)

# A perfect parry, and the finger (or the guard key) is still down when the counter would start.
func _keep_the_wrist(c: Node) -> void:
	if not on(c.player) or c._strike.is_empty() or not str(c._strike["clip"]).begins_with("parry_answer") or not (c._answer_td is Node3D) or not is_instance_valid(c._answer_td):
		return
	if float(c._strike["t"]) >= c.tune("grab_catch_f", 5.0) / 60.0 - 0.001 and c.finger_rests():
		catch_arm(c, c._answer_td, c._answer_limb)
