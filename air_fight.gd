extends RefCounted

# Fighting in the air inside a combo (switch "air_fight", solo fights). One of them is thrown up (launcher, rising blow, throw up), the other is with him:
#   a tap    a blow that keeps both up there: hook, straight, heel; the last one of the row is the axe that sends him into the floor
#   a swipe  down = the axe at once, up = kicked higher (once), to a side = both feet, he flies that way (into a wall, if there is one)
#   jump     from the floor, while he hangs up there: up to him. A tap from the floor does the same and strikes.
# And from the air at one who stands: a tap is a kick that comes down on him and carries the kicker off again.
# The blows run through the strike of gesture_combat.gd (one wind-up, one contact drawing, one hit); here is only which one, and what it does to him.
const FighterStats := preload("res://fighter_stats.gd")
const StrikeReach := preload("res://strike_reach.gd")
const CLIPS: Dictionary = {"1": ["air_1", "jab_l"], "2": ["air_2", "cross_r"], "3": ["air_3", "hook_heavy"], "down": ["air_down", "slash_down"], "up": ["air_up", "uppercut_launch"], "side": ["air_side", "hook_heavy"]}
const STANDS: Array[String] = ["", "idle", "fist_idle", "guard", "guard_sway", "walk_prowl", "run_stride"]
const LIMP: Array[String] = ["air_limp", "air_hurt", "air_hurt_b", "air_hurt_c", "air_arch"]
const HURT: Dictionary = {"1": "air_hurt", "2": "air_hurt_b", "3": "air_hurt_c", "down": "air_fall", "up": "air_arch", "side": "air_fall", "dive": "hurt_heavy"}
const FLOOR_Y: float = 1.0        # where the middle of a rival is when he stands

var count: int = 0                # taps of this row
var over: bool = false            # the row has had its last blow
var lifted: bool = false          # kicked higher once
var chasing: float = 0.0          # seconds left of the jump after him
var diving: float = 0.0           # ... of the kick from the air
var string_up: bool = false       # the second tap of the string on the floor threw him up: its third is the hammer, as always
var said: String = ""             # for tests: the last thing that happened
var _queue: Array[String] = []
var _wait: float = 0.0            # after a blow
var _him: Node3D = null
var _falls: bool = false          # sent down, he has not reached the floor
var _side: float = 1.0
var _dive_way := Vector3.FORWARD

static func on(p: Node) -> bool:
	return p != null and not p.pvp_rules and p.data_store != null and p.data_store.tuning_bool("air_fight", true)

func reset() -> void:
	count = 0
	over = false
	lifted = false
	chasing = 0.0
	diving = 0.0
	_queue.clear()
	_wait = 0.0
	_him = null
	_falls = false

# The rival who hangs in the air and can be struck there; null = nobody.
func hanging(c: Node) -> Node3D:
	var td: Node3D = c.primary_rival()
	if td == null or not c.target_stats.has(td) or not is_instance_valid(td) or c.close.busy():
		return null
	var s: Dictionary = c.target_stats[td]
	var aloft: bool = int(s["ai_state"]) in [c.AIState.LAUNCHED, c.AIState.STAGGERED] and td.global_position.y > FLOOR_Y + 0.55
	return td if aloft and float(s.get("slam_hold", 0.0)) <= 0.0 else null

func _flat(c: Node, td: Node3D) -> float:
	var to: Vector3 = td.global_position - c.player.global_position
	return Vector2(to.x, to.z).length()

# Both are up there together.
func paired(c: Node) -> bool:
	var td: Node3D = hanging(c)
	return td != null and not c.player.is_on_floor() and not c.player.air_slam_active and _flat(c, td) < c.tune("air_reach_m", 3.6) and absf(td.global_position.y - c.player.global_position.y) < 2.6

func _free(c: Node) -> bool:
	var p: Node = c.player
	return on(p) and not p.is_defeated and p.state != p.MoveState.HITSTUN and not p.is_wall_running and c.result_state.is_empty()

# --- what the thumb asks -----------------------------------------------------------------------------------------------------------------
# True = it was one of these, the string on the floor does not get it.
func tap(c: Node) -> bool:
	if not _free(c):
		return false
	if diving > 0.0:
		return true
	if string_up and count == 0 and c.tap_combo_step == 2 and Time.get_ticks_msec() - c.tap_combo_last_ms <= int(c.TAP_COMBO_IDLE * 1000.0):
		return false
	if paired(c):
		if not over:
			_ask(c, "tap")
			c._grant_mana(c.MANA_TAP_GAIN)
		return true
	if chasing > 0.0:
		_ask(c, "tap")
		return true
	var p: Node = c.player
	if hanging(c) != null and p.is_on_floor() and not over and not c.strike_pending() and chase(c):
		_ask(c, "tap")
		return true
	return _dive(c)

func swipe(c: Node, dir: Vector2) -> bool:
	if not _free(c) or not (paired(c) or chasing > 0.0):
		return false
	if over:
		return true
	c._grant_mana(c.MANA_SWIPE_GAIN)
	if dir.y > 0.65:
		_ask(c, "down")
	elif dir.y < -0.65:
		_ask(c, "up" if not lifted else "tap")
	else:
		_side = signf(dir.x)
		_ask(c, "side")
	return true

func _ask(c: Node, what: String) -> void:
	if _queue.size() < 2:
		_queue.append(what)
	if chasing <= 0.0:
		_next(c)

# Jump, pressed on the floor.
func chase(c: Node) -> bool:
	var p: Node = c.player
	var td: Node3D = hanging(c)
	if not _free(c) or td == null or over or not p.is_on_floor() or _flat(c, td) > c.tune("air_chase_m", 7.0) or td.global_position.y < p.global_position.y + 0.9:
		return false
	c._cancel_strike()
	p.end_dash()
	_him = td
	chasing = c.tune("air_chase_s", 0.26)
	p.state = p.MoveState.AIR
	p.jump_count = 1
	p.is_locked_on = true
	p.lock_target = td
	p.velocity.y = 6.0
	c.target_stats[td]["state_timer"] = maxf(float(c.target_stats[td]["state_timer"]), chasing + 0.5)
	p.trigger_air_hang(chasing + 0.45)
	p.launch_speed(13.5) # the ceiling of a launcher, not that of a jump
	_aim(c, td)
	if p.dash_vfx != null:
		p.dash_vfx.play_sfx("vanish")
		p.dash_vfx.spawn_cel_smoke(p.global_position - Vector3.UP * 0.75, 6, Vector3.DOWN, 1.0)
	said = "chase"
	return true

func _aim(c: Node, td: Node3D) -> void:
	c._aim = StrikeReach.new()
	c._aim.target = td
	c._air_pair_s = 0.9

# --- the blows -----------------------------------------------------------------------------------------------------------------------------
func _next(c: Node) -> void:
	if _queue.is_empty() or c.strike_pending() or _wait > 0.0 or c.player.hitstop_timer > 0.0 or over:
		return
	if not paired(c):
		_queue.clear()
		return
	var p: Node = c.player
	var what: String = _queue.pop_front()
	var last: int = int(c.tune("air_blows", 4.0))
	if what == "tap":
		count += 1
		what = "down" if count >= last else str((count - 1) % 3 + 1)
	_him = hanging(c)
	var ends: bool = what in ["down", "side"]
	if ends:
		over = true
		_queue.clear()
	if what == "up":
		lifted = true
	if not p.is_locked_on:
		p.is_locked_on = true
		p.lock_target = _him
	var clip: String = c._punch_started(c._play_player_combat_clip(CLIPS[what][0], CLIPS[what][1], 0.5))
	var wind: float = c.tune("air_wind_f", 7.0) / 60.0 if not ends else c.tune("air_end_f", 14.0) / 60.0
	if what == "3":
		wind *= 1.35
	p.state = p.MoveState.AIR
	p.trigger_air_hang(wind + 0.5)
	c._air_pair_s = 0.9
	var s: Dictionary = c.target_stats[_him]
	s["state_timer"] = maxf(float(s["state_timer"]), wind + 0.45)
	c._begin_strike(clip, wind, _land.bind(c, what), "heavy")
	c._strike["heavy"] = ends
	c._strike["move"] = FighterStats.Move.SWIPE
	if p.steps != null:
		p.steps.leaping = false

func _land(c: Node, what: String) -> void:
	var p: Node = c.player
	var td: Node3D = _him
	_wait = c.tune("air_gap_f", 5.0) / 60.0
	c._note_move(FighterStats.Move.SWIPE)
	if td == null or not is_instance_valid(td) or not c._aim.lands_on(p, td):
		c.last_combat_action = "AIR (WHIFF)"
		said = "missed"
		return
	var s: Dictionary = c.target_stats[td]
	var ahead: Vector3 = c._aim.way(p)
	var ends: bool = what in ["down", "side"]
	var flies: Vector3 = ahead * 1.6 + Vector3.UP * 2.0
	match what:
		"down": flies = ahead * 2.5 + Vector3.DOWN * c.tune("air_spike_ms", 27.0)
		"side": flies = (ahead * 0.35 + ahead.cross(Vector3.UP) * _side).normalized() * c.tune("air_side_ms", 19.0) + Vector3.UP * 2.5
		"up": flies = Vector3.UP * c.tune("air_up_ms", 7.0) + ahead * 1.0
	var share: float = c.tune("air_end_dmg", 1.15) if ends else c.tune("air_dmg", 0.7)
	var dmg: float = FighterStats.damage(p.stats, FighterStats.Move.TAP3 if ends else FighterStats.Move.SWIPE) * p.physical_strength * share * c.tune("player_damage_mult", 1.0)
	p.velocity.x *= 0.2
	p.velocity.z *= 0.2
	c.apply_damage(td, dmg, 42.0 if ends else 18.0, flies, ends, "AIR")
	said = what
	c.last_combat_action = {"down": "INTO THE FLOOR!", "side": "AWAY WITH HIM!", "up": "HIGHER!"}.get(what, "AIR HIT %d" % count) if float(s["hp"]) > 0.0 else c.last_combat_action
	if int(s["ai_state"]) == c.AIState.DEAD:
		_falls = false
		return
	s["vel"] = flies if what != "up" else s["vel"]
	s["ai_state"] = c.AIState.LAUNCHED if int(s["ai_state"]) != c.AIState.STAGGERED else c.AIState.STAGGERED
	s["state_timer"] = maxf(float(s["state_timer"]), 1.6 if ends else 0.95)
	s["guard_timer"] = 0.0
	s["combo_left"] = 0
	_throw_him(c, td, s, what)
	if ends:
		_falls = what == "down"
		c._air_pair_s = 0.0
		p.velocity.y = 2.0
		p.air_hang_timer = minf(p.air_hang_timer, 0.22) # so he falls at once, not as slowly as they fought
	else:
		p.trigger_air_hang(0.5)
		c._air_pair_s = 0.9

# What his body does. Whoever has drawings of his own for it comes down on his back and has to get up.
func _throw_him(c: Node, td: Node3D, s: Dictionary, what: String) -> void:
	var clip: String = HURT[what]
	var ap: AnimationPlayer = c.own_body(s)
	if ap == null or not ap.has_animation(clip):
		if what in ["down", "side"]:
			s["drop_s"] = 0.0
		return
	c.straighten(td, s)
	s["react_t"] = 0.0
	s["react_clip"] = false
	if s.has("face_then"): # the picture stands: the fist is in his face, the rest of him follows when it runs again
		s["face_then"]["clip"] = clip
		s["face_then"]["thrown"] = false
	else:
		ap.stop(true)
		ap.play(clip)
		ap.seek(0.0, true)
	s["drop_s"] = 0.0

# A rival with drawings of his own never stands on air: between two blows he hangs there limp, and on the floor he lands.
func floats(c: Node, td: Node3D, s: Dictionary) -> void:
	var ap: AnimationPlayer = c.own_body(s)
	if ap == null or not ap.has_animation("air_limp") or not on(c.player):
		return
	var limp: bool = ap.assigned_animation == "air_limp"
	var up: bool = int(s["ai_state"]) in [c.AIState.LAUNCHED, c.AIState.STAGGERED] and td.global_position.y > FLOOR_Y + (0.10 if limp else 0.40)
	if s.has("drop_s") and not s.has("on_floor") and ap.assigned_animation in LIMP and td.global_position.y < FLOOR_Y + 1.6 and (s["vel"] as Vector3).y < -2.0:
		ap.play("air_sink") # on his way to the floor he tips over, so that he lies when he is there
	elif up and not limp and ap.assigned_animation in STANDS and not s.has("on_floor"):
		ap.play("air_limp")
	elif limp and not up:
		if float(s.get("limp_y", 99.0)) - td.global_position.y < 0.9:
			ap.play("land")
			ap.queue("idle")
		else: # put somewhere else, not fallen
			ap.play("idle")
	if limp:
		s["limp_y"] = td.global_position.y

# --- the kick out of the air -----------------------------------------------------------------------------------------------------------------
func _dive(c: Node) -> bool:
	var p: Node = c.player
	var td: Node3D = c.primary_rival()
	if td == null or not c.target_stats.has(td) or p.is_on_floor() or p.state != p.MoveState.AIR or p.air_slam_active or c.strike_pending() or p.steps.leaping:
		return false
	var s: Dictionary = c.target_stats[td]
	var high: float = p.global_position.y - td.global_position.y
	var far: float = _flat(c, td)
	if td.global_position.y > FLOOR_Y + 0.55 or high < c.tune("dive_from_m", 1.1) or far > c.tune("dive_reach_m", 7.5) or int(s["ai_state"]) in [c.AIState.DEAD, c.AIState.LAUNCHED] or s.has("on_floor"):
		return false
	if p.is_locked_on and p.lock_target != td:
		return false
	_him = td
	diving = 0.6
	c._grant_mana(c.MANA_TAP_GAIN)
	c._punch_started(c._play_player_combat_clip("dive_kick", "slash_down", 0.6))
	p.is_locked_on = true
	p.lock_target = td
	p.steps.running = false
	if p.dash_vfx != null:
		p.dash_vfx.play_sfx(DashVFX.SFX_SWING_HEAVY)
	said = "dive"
	return true

func _dive_tick(c: Node, delta: float) -> void:
	var p: Node = c.player
	if p.state == p.MoveState.HITSTUN or p.is_defeated or not c.result_state.is_empty() or not is_instance_valid(_him) or p.state == p.MoveState.DASH:
		diving = 0.0
		return
	if p.hitstop_timer > 0.0:
		return
	diving -= delta
	var to: Vector3 = _him.global_position + Vector3(0.0, 0.35, 0.0) - p.global_position
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() > 0.2:
		_dive_way = flat.normalized()
	if flat.length() <= 1.15 and to.y > -1.0:
		diving = 0.0
		_kick(c)
	elif p.is_on_floor() or diving <= 0.0:
		diving = 0.0
		p.slash_anim_lock = 0.0

func _kick(c: Node) -> void:
	var p: Node = c.player
	var s: Dictionary = c.target_stats[_him]
	var covers: bool = float(s.get("guard_timer", 0.0)) > 0.0 and c._rival_guards_front(_him)
	c._note_move(FighterStats.Move.SWIPE)
	if p.active_anim_player != null:
		c._log_contact("player", p.active_anim_player, str(p.current_anim_clip), 2.0 / 24.0)
	var dmg: float = FighterStats.damage(p.stats, FighterStats.Move.SWIPE) * p.physical_strength * c.tune("dive_dmg", 1.0) * c.tune("player_damage_mult", 1.0)
	c.apply_damage(_him, dmg, 34.0, _dive_way * 7.0, false, "DIVE")
	c.last_combat_action = "DIVE KICK!" if float(s["hp"]) > 0.0 else c.last_combat_action
	said = "kicked"
	if not covers and int(s["ai_state"]) in [c.AIState.IDLE, c.AIState.PURSUIT, c.AIState.TELEGRAPH, c.AIState.STAGGERED] and c.ai_mode == c.AIMode.ADAPTIVE_RIVAL:
		s["ai_state"] = c.AIState.STAGGERED
		s["state_timer"] = maxf(float(s["state_timer"]), 0.45)
		s["combo_left"] = 0
	p.velocity = -_dive_way * 5.5 + Vector3.UP * 7.5
	c._play_player_combat_clip("dive_off", "", 0.5)
	_off_s = 0.55

var _off_s: float = 0.0

# --- the clock -------------------------------------------------------------------------------------------------------------------------------
func tick(c: Node, delta: float) -> void:
	var p: Node = c.player
	if diving > 0.0:
		_dive_tick(c, delta)
	if p.hitstop_timer > 0.0:
		return
	_wait = maxf(0.0, _wait - delta)
	_off_s = maxf(0.0, _off_s - delta) if not p.is_on_floor() else 0.0
	if chasing > 0.0:
		chasing -= delta
		if p.state != p.MoveState.AIR or hanging(c) == null:
			chasing = 0.0
			_queue.clear()
	if is_instance_valid(_him) and c.target_stats.has(_him):
		var s: Dictionary = c.target_stats[_him]
		if s.has("drop_s") and not s.has("on_floor") and int(s["ai_state"]) == c.AIState.LAUNCHED and _him.global_position.y > FLOOR_Y + 0.08:
			s["state_timer"] = maxf(float(s["state_timer"]), 0.45) # struck up there he finds no footing before the floor
	if _falls and is_instance_valid(_him) and c.target_stats.has(_him) and _him.global_position.y < FLOOR_Y + 0.1:
		_falls = false
		p.cam_shake_trauma = minf(1.0, p.cam_shake_trauma + 0.55)
		if p.dash_vfx != null:
			p.dash_vfx.play_sfx("rubble")
			p.dash_vfx.spawn_cel_smoke(_him.global_position - Vector3.UP * 0.7, 8, Vector3.UP, 1.2)
	if p.is_on_floor() and chasing <= 0.0 and (count > 0 or over or lifted) and hanging(c) == null:
		count = 0
		over = false
		lifted = false
		_queue.clear()
	if not _queue.is_empty() and chasing <= 0.0:
		_next(c)

# Called before the body moves: who flies after him or kicks out of the air does not steer.
func drive(c: Node, delta: float) -> bool:
	var p: Node = c.player
	if diving > 0.0 and is_instance_valid(_him):
		var at: Vector3 = _him.global_position + Vector3(0.0, 0.35, 0.0) - _dive_way * 0.95
		var way: Vector3 = at - p.global_position
		p.velocity = way.normalized() * minf(c.tune("dive_ms", 21.0), way.length() / maxf(delta, 0.001))
		return true
	if chasing > 0.0 and is_instance_valid(_him):
		var s: Dictionary = c.target_stats[_him]
		var left: float = maxf(chasing, delta)
		var to: Vector3 = _him.global_position - p.global_position
		var flat := Vector3(to.x, 0.0, to.z)
		var need: Vector3 = flat.normalized() * maxf(0.0, flat.length() - 1.05) / left
		p.velocity = Vector3(need.x, clampf(to.y / left + (s["vel"] as Vector3).y, -4.0, 26.0), need.z)
		return true
	return false

# How much the stick has to say while he is up there.
func grip() -> float:
	return 0.15 if _off_s > 0.0 else 1.0
