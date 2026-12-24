extends SceneTree

# Balance: bot fights with the real combat code, headless. The player side is a simple bot, the other side the game's own rival.
#   godot --headless --fixed-fps 60 --path . -s res://tools/bot_fights.gd -- <player slot> <rival slot> <fights> <seed>
# Prints BOT <a> <b> wins <player wins> of <n> avg <seconds>. tools/bot_fights.sh plays every pairing from both sides (so the
# difference between a bot and the rival AI cancels out) and prints the win table. The rival gets more health and damage here until a mirror match is about even.

const FIGHT_CAP_S: float = 90.0
var player: Node3D = null
var combat: Node = null
var rival: Node3D = null
var rng := RandomNumberGenerator.new()
var _seen_seq: int = -1
var _plan: String = ""
var _react: float = 0.0
var _press: float = 0.0
var _tap_burst: int = 0
var pause_s: float = BOT_PAUSE_S

func _initialize() -> void:
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var a: int = int(args[0])
	var b: int = int(args[1])
	var fights: int = int(args[2])
	rng.seed = int(args[3]) * 1000 + a * 37 + b
	seed(int(args[3]) * 77 + a * 5 + b)
	for i in range(40):
		await physics_frame
	player = root.find_child("Player", true, false)
	combat = root.find_child("CombatManager", true, false)
	if OS.get_environment("BOT_PAUSE") != "":
		pause_s = float(OS.get_environment("BOT_PAUSE"))
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", float(a)], ["vrm_rival_model", float(b)], ["rival_hp_mult", float(OS.get_environment("BOT_HP")) if OS.get_environment("BOT_HP") != "" else RIVAL_HP], ["immortal_mode", false], ["cam_view_lock", 1],
			["enemy_damage", float(OS.get_environment("BOT_ENEMY")) if OS.get_environment("BOT_ENEMY") != "" else ENEMY_DAMAGE], ["fx_blood_level", 0.0], ["a5_debris", 0.0], ["auto_quality", false], ["quality_tier", 0.0]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	var hud: Node = root.find_child("DevStudio", true, false) # no HUD work in a balance run
	hud.visible = false
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	player.swap_custom_model("res://models/hero.glb")
	combat.seat_rival_slot(-1)
	rival = combat.primary_rival()
	player.hp_regen = 0.0
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	var wins: float = 0.0
	var total_s: float = 0.0
	for n in range(fights):
		var r: Array = await _fight()
		wins += float(r[0])
		total_s += float(r[1])
	print("BOT %d %d wins %.1f of %d avg %.1f s" % [a, b, wins, fights, total_s / maxf(1.0, float(fights))])
	quit()

const RIVAL_HP: float = 1.5
const BOT_PAUSE_S: float = 1.2
# What a level rival must hit for, so a bot and the rival AI of the same fighter split their fights.
const ENEMY_DAMAGE: float = 100.0 # 140 until 2026-12-24, when his counters still hit himself

func _fight() -> Array:
	combat.reset_duel()
	combat.player_habits.clear()
	player.revive(Vector3(0.0, 1.0, 5.0))
	player.hp_regen = 0.0
	player.state = PlayerController.MoveState.GROUND
	player.is_locked_on = true
	player.lock_target = rival
	rival.global_position = Vector3(rng.randf_range(-1.0, 1.0), 1.0, -2.0)
	_seen_seq = -1
	_plan = ""
	var t: float = 0.0
	while t < FIGHT_CAP_S:
		await physics_frame
		t += 1.0 / 60.0
		if player.is_defeated or player.hp <= 0.0:
			return [0.0, t]
		if str(combat.result_state) == "VICTORY" or float(combat.target_stats[rival]["hp"]) <= 0.0:
			return [1.0, t]
		_bot(1.0 / 60.0)
	var mine: float = player.hp / player.max_hp
	var his: float = float(combat.target_stats[rival]["hp"]) / float(combat.target_stats[rival]["max_hp"])
	return [1.0 if mine > his else 0.0, t]

func _walk(dir: Vector3, share: float = 1.0) -> void:
	var run: float = 16.0 * (float(player.stats["run"]) / 16.0 if not player.stats.is_empty() else 1.0) * share
	player.velocity.x = dir.x * run
	player.velocity.z = dir.z * run

func _bot(dt: float) -> void:
	if player.state == PlayerController.MoveState.HITSTUN:
		return
	var s: Dictionary = combat.target_stats[rival]
	var to: Vector3 = rival.global_position - player.global_position
	to.y = 0.0
	var dist: float = to.length()
	var dir: Vector3 = to.normalized()
	var ai: int = int(s["ai_state"])
	_press -= dt
	# A telegraph is answered once, after a human delay: back off, dash through, parry, or trade.
	if ai == combat.AIState.TELEGRAPH and int(s.get("telegraph_seq", 0)) != _seen_seq:
		_seen_seq = int(s.get("telegraph_seq", 0))
		_react = rng.randf_range(0.16, 0.3)
		var roll: float = rng.randf()
		_plan = "back" if roll < 0.35 else ("dash" if roll < 0.5 else ("parry" if roll < 0.62 else ("guard" if roll < 0.7 else "trade")))
	if ai == combat.AIState.TELEGRAPH or ai == combat.AIState.STRIKE_ACTIVE:
		_react -= dt
		if _react <= 0.0 and _plan != "trade" and not combat.strike_pending():
			match _plan:
				"back":
					_walk(-dir)
				"dash":
					if ai == combat.AIState.STRIKE_ACTIVE:
						player.trigger_dash(dir.rotated(Vector3.UP, PI * 0.5))
						_plan = "trade"
				"parry":
					if ai == combat.AIState.STRIKE_ACTIVE or float(s["state_timer"]) < 0.08:
						combat.parry_window_timer = 0.14
						_plan = "trade"
				"guard":
					player.state = PlayerController.MoveState.GUARD
			return
	if player.state == PlayerController.MoveState.GUARD:
		player.state = PlayerController.MoveState.GROUND
	var reach: float = float(player.stats["reach"]) if not player.stats.is_empty() else 4.8
	if dist > reach * 0.8 and not combat.strike_pending():
		if player.has_trait("fault_line") and dist > reach and dist < 8.0 and _press <= 0.0 and rng.randf() < 0.012:
			combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
			_press = 0.4
			return
		if dist > 7.0 and rng.randf() < 0.05:
			player.trigger_dash(dir)
		else:
			_walk(dir)
		return
	if _press > 0.0 and dist < 3.0:
		_walk(-dir, 0.35)
	if _press > 0.0 or combat.strike_pending() or combat._strike_gap > 0.0:
		return
	# In reach: finish a started string, open a guard with a heavy or a feint, sometimes a heavy or a breath.
	if _tap_burst > 0:
		_tap_burst -= 1
		combat.trigger_tap_attack()
		if _tap_burst == 0:
			_press = rng.randf_range(0.6, 1.4) * pause_s # nobody mashes without a breath
		return
	var pick: float = rng.randf()
	if combat.is_rival_guarding() and pick < 0.45 and not player.has_trait("grave_grip"):
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	elif pick < 0.12:
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	elif pick < 0.22:
		_press = rng.randf_range(0.6, 1.4) * pause_s
	else:
		combat.tap_combo_step = 0
		_tap_burst = 2
		combat.trigger_tap_attack()
