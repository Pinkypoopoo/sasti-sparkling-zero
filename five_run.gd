extends Node

# The five-fight run: Easy, Normal or Hard, five different rivals in a row, one of three bonuses after every win, health carries over.
# It reuses what is there: the boss rush's grading and its stage separation (dev_studio.gd), the menu for its pages (main_menu.gd), and values that
# are lent for the time of the run (combat_data.borrow), so nothing of it can land in the save. Only the best result per level is kept.

const RosterInfo := preload("res://roster_info.gd")
const STAGES: int = 5
const LEVELS: Array[String] = ["easy", "normal", "hard"]
const LEVEL_TEXT: Dictionary = {
	"easy": "Slow warnings, soft blows. Half your health back after a win",
	"normal": "The usual fight. Less than half your health back after a win",
	"hard": "Fast, heavy, tough. Little comes back after a win"}
const BONUSES: Dictionary = {
	"skin": ["THICK SKIN", "20 % more health"],
	"edge": ["SHARP EDGE", "Your blows do 12 % more"],
	"breath": ["SECOND BREATH", "45 % of your health back, now"],
	"guard": ["LONG GUARD", "The parry window is 35 % longer"],
	"blood": ["BLOOD PRICE", "Every blow that lands mends you a little"],
	"weight": ["HEAVY HAND", "Guards break 25 % sooner"],
	"calm": ["SLOW HEART", "You see every attack coming 15 % longer"]}
const BLOOD_SHARE: float = 0.012 # of full health, per landed blow

var studio: Control = null
var player: Node3D = null
var combat: Node = null
var on: bool = false
var state: String = ""          # "fight" | "won" | "pick" | "over"
var level: String = "normal"
var stage: int = 0
var wins: int = 0
var rivals: Array[int] = []
var taken: Array[String] = []   # the bonuses, in the order they were picked
var offer: Array[String] = []
var hp_left: float = 0.0
var ledger: Dictionary = {}
var summary: Dictionary = {}
var _arena: int = 0
var _own: Dictionary = {}       # his own values of what the bonuses change
var _at_ms: int = 0
var _rng := RandomNumberGenerator.new()

func setup(p_studio: Control) -> void:
	studio = p_studio
	player = studio.player
	combat = studio.combat
	name = "FiveRun"
	combat.blow_landed.connect(_on_blow)

func _tune(key: String, fallback: float) -> float:
	return player.data_store.tuning_get(key, fallback)

func count(bonus: String) -> int:
	return taken.count(bonus)

func begin(p_level: String, slot: int, arena: int, run_seed: int = -1) -> void:
	stop()
	level = p_level if LEVELS.has(p_level) else "normal"
	if run_seed >= 0:
		_rng.seed = run_seed
	else:
		_rng.randomize()
	on = true
	stage = 0
	wins = 0
	_arena = arena
	taken.clear()
	summary = {}
	ledger = {"elapsed": 0.0, "damage_taken": 0.0, "parries": 0, "finishers": 0}
	rivals = draw_rivals(slot)
	_own = {"player_damage_mult": _tune("player_damage_mult", 1.0), "parry_window": _tune("parry_window", 0.24), "posture_damage_mult": _tune("posture_damage_mult", 1.0)}
	_enter(0)

# Five different fighters, never the one he plays himself.
func draw_rivals(mine: int) -> Array[int]:
	var pool: Array[int] = []
	for s in RosterInfo.pick_slots(false):
		if s != mine:
			pool.append(s)
	var out: Array[int] = []
	while out.size() < STAGES and not pool.is_empty():
		out.append(pool.pop_at(_rng.randi() % pool.size()))
	return out

func rules(n: int) -> Dictionary:
	var grow: float = 1.0 + _tune("run_grow", 0.06) * float(n)
	return {
		"immortal_mode": false, "vrm_rival_model": float(rivals[n]),
		"rival_hp_mult": _tune("run_hp_" + level, 1.3) * grow, "enemy_damage": _tune("run_dmg_" + level, 60.0) * grow,
		"player_damage_mult": float(_own["player_damage_mult"]) * pow(1.12, count("edge")),
		"parry_window": float(_own["parry_window"]) * pow(1.35, count("guard")),
		"posture_damage_mult": float(_own["posture_damage_mult"]) * pow(1.25, count("weight"))}

func _enter(n: int) -> void:
	stage = n
	state = "fight"
	player.data_store.borrow(rules(n))
	var region: int = (_arena + n) % 3
	if studio.region_idx != region:
		studio.travel_to_region(region)
	player.run_rules = true
	player.run_hp_mult = pow(1.2, count("skin"))
	combat.run_warn = _tune("run_warn_" + level, 1.0) * pow(1.15, count("calm"))
	combat.run_pause = _tune("run_warn_" + level, 1.0)
	combat.seat_rival_slot(-1)
	combat.name_rival(RosterInfo.full_name(rivals[n]))
	player.refresh_stats()
	combat.reset_duel() # both whole; his carried health is written over it
	if n > 0:
		player.hp = minf(player.max_hp, hp_left + player.max_hp * _tune("run_heal_" + level, 0.35))
	studio._seat_boss_rush_stage()
	combat.play_intros()
	combat.last_combat_action = "FIGHT %d OF %d" % [n + 1, STAGES]

# On the HUD's 10 Hz beat, like the boss rush. The title of a won or lost fight stands first, then the next page opens.
func tick() -> void:
	if not on or get_tree().paused:
		return
	if state == "fight":
		if combat.result_state == "VICTORY":
			won()
		elif combat.result_state == "DEFEAT":
			lost()
		return
	if state in ["won", "over"] and Time.get_ticks_msec() - _at_ms >= int(_tune("ui_victory_s", 1.6) * 1000.0):
		if state == "won":
			draw_offer()
			studio.menu.open(studio.menu.Page.BONUS)
		else:
			finish()
			studio.menu.open(studio.menu.Page.RUN_END)

func _note() -> void:
	var d: Dictionary = combat.compute_duel_rank()
	for key in ledger:
		ledger[key] += d[key]
	_at_ms = Time.get_ticks_msec()

func won() -> void:
	_note()
	wins += 1
	hp_left = player.hp
	state = "over" if wins >= STAGES else "won"

func lost() -> void:
	_note()
	hp_left = 0.0
	state = "over"

func draw_offer() -> void:
	state = "pick"
	var pool: Array = BONUSES.keys()
	if hp_left > player.max_hp * 0.8:
		pool.erase("breath") # no gift that gives nothing
	offer.clear()
	while offer.size() < 3:
		offer.append(str(pool.pop_at(_rng.randi() % pool.size())))

func take(bonus: String) -> void:
	if state != "pick" or not offer.has(bonus):
		return
	taken.append(bonus)
	if bonus == "breath":
		hp_left += player.max_hp * 0.45
	_enter(stage + 1)

func _on_blow(move: int) -> void:
	if move in [player.FighterStats.Move.SPELL, player.FighterStats.Move.DRAW, player.FighterStats.Move.SHEATH]: # reported when it is thrown, hit or not; no blow at all
		return
	if on and state == "fight" and count("blood") > 0 and player.hp > 0.0:
		player.hp = minf(player.max_hp, player.hp + player.max_hp * BLOOD_SHARE * float(count("blood")))

# What a run is worth. Every fight won counts most, then parries and finishers; slow fights and blows taken cost, but never more than a win brings.
# (It borrowed the boss rush's numbers at first: there a run of ordinary length was worth 0, and one lost in the first fight more than a finished one.)
const RANKS: Array = [["S", 1250], ["A", 1050], ["B", 880], ["C", 0]]
const LEVEL_WORTH: Dictionary = {"easy": 1.0, "normal": 1.15, "hard": 1.3}

static func grade(p_level: String, p_wins: int, elapsed: float, damage: float, parries: int, finishers: int) -> Array:
	var fights: float = float(mini(STAGES, p_wins + (0 if p_wins >= STAGES else 1)))
	var slow: float = minf(160.0, maxf(0.0, elapsed / fights - 18.0) * 8.0)
	var hurt: float = minf(400.0, 400.0 * damage / (1000.0 * fights))
	var score: int = maxi(0, roundi((200.0 * p_wins + 12.0 * parries + 30.0 * finishers - (slow + hurt) * fights / float(STAGES)) * float(LEVEL_WORTH.get(p_level, 1.0))))
	for band in RANKS:
		if score >= int(band[1]):
			return [str(band[0]), score]
	return ["C", score]

# The end, won or lost: grade it, keep the best per level.
func finish() -> void:
	var got: Array = grade(level, wins, float(ledger["elapsed"]), float(ledger["damage_taken"]), int(ledger["parries"]), int(ledger["finishers"]))
	summary = ledger.duplicate()
	summary.merge({"level": level, "wins": wins, "won": wins >= STAGES, "rank": got[0] if wins >= STAGES else "-", "score": got[1], "bonuses": taken.duplicate(), "rivals": rivals.duplicate()})
	var best: Dictionary = studio.story_mgr.record_run_result(level, wins, str(summary["rank"]), float(ledger["elapsed"])) if studio.story_mgr != null else {}
	summary["best"] = best
	_give_back()

func stop() -> void:
	if on:
		_give_back()

func _give_back() -> void:
	on = false
	state = ""
	player.data_store.give_back()
	player.run_rules = false
	player.run_hp_mult = 1.0
	player.refresh_stats()
	combat.run_warn = 1.0
	combat.run_pause = 1.0
	combat.seat_rival_slot(-1)
