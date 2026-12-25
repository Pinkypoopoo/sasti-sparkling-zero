extends RefCounted

# Plays one side of a PvP match by itself, for tests between two phones (auto_pvp.gd, launch word play=bot; never in a normal match).
# It knows what a player sees, where the other one stands and whether he winds up, answers after a human delay, and acts through the calls
# a finger or the keyboard makes: walk, dash, guard (which opens the parry window), the tap string, a heavy. tools/bot_fights.gd plays the
# solo fights for the balance table; it is a program of its own and cannot run inside the game.

const REACT_S: Vector2 = Vector2(0.18, 0.34)
const GUARD_S: Vector2 = Vector2(0.3, 0.7)
const BREATH_S: Vector2 = Vector2(0.5, 1.3)
const RUN_MPS: float = 16.0

var player: PlayerController = null
var combat: Node = null
var rng := RandomNumberGenerator.new()
var did: Dictionary = {"tap": 0, "heavy": 0, "guard": 0, "dash": 0}
var _saw_swing: bool = false
var _plan: String = ""
var _plan_in: float = 0.0
var _guard_left: float = 0.0
var _burst: int = 0
var _breath: float = 1.0
var _side: float = 1.0

func setup(p_player: PlayerController, p_combat: Node, seed_no: int) -> void:
	player = p_player
	combat = p_combat
	rng.seed = seed_no

# Hands off: between two rounds and at the end.
func stop() -> void:
	combat.set_pc_guard(false)
	_guard_left = 0.0
	_plan = ""
	_burst = 0
	_breath = 1.0

# Once per physics tick, before the fighters move.
func step(dt: float, other: Vector3, other_swings: bool) -> void:
	if player.is_defeated or player.hp <= 0.0 or player.state == PlayerController.MoveState.HITSTUN:
		return
	var to := Vector3(other.x - player.global_position.x, 0.0, other.z - player.global_position.z)
	var dist: float = to.length()
	var dir: Vector3 = to / dist if dist > 0.1 else Vector3.FORWARD
	if other_swings and not _saw_swing and _plan == "":
		var roll: float = rng.randf()
		_plan = "guard" if roll < 0.4 else ("dash" if roll < 0.55 else "")
		_plan_in = rng.randf_range(REACT_S.x, REACT_S.y)
	_saw_swing = other_swings
	if _guard_left > 0.0:
		_guard_left -= dt
		if _guard_left <= 0.0:
			combat.set_pc_guard(false)
		return
	if _plan != "":
		_plan_in -= dt
		if _plan_in <= 0.0:
			_answer(dir, dist)
			return
	_breath -= dt
	var reach: float = float(player.stats["reach"]) if not player.stats.is_empty() else 4.8
	if dist > reach * 0.75 and not combat.strike_pending():
		if dist > 8.0 and rng.randf() < dt * 1.5:
			player.trigger_dash(dir)
			did["dash"] += 1
		else:
			_walk(dir, 1.0)
		return
	if combat.strike_pending() or combat._strike_gap > 0.0:
		return
	if _breath > 0.0:
		_walk(dir.rotated(Vector3.UP, PI * 0.5 * _side), 0.4) # walks round him
		return
	_strike()

func _answer(dir: Vector3, dist: float) -> void:
	if dist < 8.0 and not combat.strike_pending():
		if _plan == "guard":
			combat.set_pc_guard(true)
			_guard_left = rng.randf_range(GUARD_S.x, GUARD_S.y)
		else:
			player.trigger_dash(dir.rotated(Vector3.UP, PI * 0.5 * _side))
			_side = -_side
		did[_plan] += 1
	_plan = ""

func _strike() -> void:
	if _burst == 0 and rng.randf() < 0.2:
		combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
		did["heavy"] += 1
		_breath = rng.randf_range(BREATH_S.x, BREATH_S.y)
		return
	_burst = 3 if _burst == 0 else _burst
	combat.trigger_tap_attack()
	did["tap"] += 1
	_burst -= 1
	if _burst == 0:
		_breath = rng.randf_range(BREATH_S.x, BREATH_S.y)

func _walk(dir: Vector3, share: float) -> void:
	var run: float = (float(player.stats["run"]) if not player.stats.is_empty() else RUN_MPS) * share
	player.velocity.x = dir.x * run
	player.velocity.z = dir.z * run
