extends RefCounted

# Traits that change what a blow does to the one it hits. Each side keeps one small state dictionary for its own body: the player
# in player.trait_state, the rival in his stats entry s["trait_state"]. In PvP every phone runs this for its own fighter only
# (the victim's phone judges), from the peer's roster slot, so nothing extra travels.
#   dust_veil     a blow within CHAIN_S of the one before hurts her less
#   carrion_eye   her blows hurt more once you are low
#   widow_burn    her heavy leaves a fire
#   undertow      heavies hurt him less
#   still_water   low on health she mends, up to a limit each round
#   last_ember    one killing blow a round leaves him standing at 1
#   black_ice     her heavy slows

const CHAIN_S: float = 0.8
const CHAIN_SHARE: float = 0.8
const LOW_SHARE: float = 0.35
const LOW_BONUS: float = 1.2
const BURN_DAMAGE: float = 30.0
const BURN_S: float = 3.0
const UNDERTOW_SHARE: float = 0.8
const MEND_BELOW: float = 0.3
const MEND_PER_S: float = 12.0
const MEND_MAX: float = 110.0
const SLOW_S: float = 1.2
const SLOW_SHARE: float = 0.6

static func fresh() -> Dictionary:
	return {"since": 99.0, "burn": 0.0, "slow": 0.0, "mended": 0.0, "ember": false}

static func _is(stats: Dictionary, id: String) -> bool:
	return str(stats.get("trait", "")) == id

# What a blow really does. Call once per blow, before it is taken off.
static func scale(victim: Dictionary, striker: Dictionary, state: Dictionary, heavy: bool, share_left: float) -> float:
	var k: float = 1.0
	if _is(victim, "dust_veil") and float(state["since"]) < CHAIN_S:
		k *= CHAIN_SHARE
	if _is(victim, "undertow") and heavy:
		k *= UNDERTOW_SHARE
	if _is(striker, "carrion_eye") and share_left < LOW_SHARE:
		k *= LOW_BONUS
	state["since"] = 0.0
	return k

# The blow went through (not blocked).
static func landed(striker: Dictionary, state: Dictionary, heavy: bool) -> void:
	if not heavy:
		return
	if _is(striker, "widow_burn"):
		state["burn"] = BURN_DAMAGE
	elif _is(striker, "black_ice"):
		state["slow"] = SLOW_S

# Would have been the end: true once a round for the Last Ember.
static func survives(victim: Dictionary, state: Dictionary) -> bool:
	if not _is(victim, "last_ember") or bool(state["ember"]):
		return false
	state["ember"] = true
	return true

# Health after `dt` of burning and mending. Fire alone never kills.
static func tick(victim: Dictionary, state: Dictionary, hp: float, max_hp: float, dt: float) -> float:
	state["since"] = float(state["since"]) + dt
	state["slow"] = maxf(0.0, float(state["slow"]) - dt)
	if hp <= 0.0:
		return hp
	if float(state["burn"]) > 0.0:
		var bite: float = minf(float(state["burn"]), BURN_DAMAGE / BURN_S * dt)
		state["burn"] = float(state["burn"]) - bite
		hp = maxf(minf(hp, 1.0), hp - bite)
	if _is(victim, "still_water") and hp < max_hp * MEND_BELOW and float(state["mended"]) < MEND_MAX:
		var gain: float = minf(MEND_PER_S * dt, MEND_MAX - float(state["mended"]))
		state["mended"] = float(state["mended"]) + gain
		hp += gain
	return hp

static func speed(state: Dictionary) -> float:
	return SLOW_SHARE if float(state.get("slow", 0.0)) > 0.0 else 1.0
