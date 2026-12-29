extends RefCounted

# The half swipe on the ATK pad (switch "new_hits", solo fights). The finger goes out to one side: that same moment the far hand starts a hook to that side,
# and it is a fake. Lifted there it is the swipe it always was. Turned back before it lifts, the body goes on round, shows its back and the elbow of the other
# arm arrives. One press gives one answer. The side: -1 = the finger went left, +1 = right.
# The same up and down (switch "level_fakes"): up and back = he looks high and sweeps the feet away, down and back = he drops and comes up under the chin.
const FaceHits := preload("res://face_hits.gd")
const WAITS_S: float = 0.5        # a blow still runs: the fake waits this long for its turn
const BELIEVES_M: float = 4.5     # a rival farther off does not care for a fake

var side: int = 0                 # 0 = nothing going on
var level: int = 0                # the fake goes up (-1) or down (+1)
var shown: float = -1.0           # seconds since the hand started, -1 = it has not
var turned: bool = false
var down: bool = false            # the finger (or nobody, with a key)
var spent: bool = false           # this press has had its answer
var last: int = 1
var seen_through: int = 0         # how often a rival did not believe it
var luck: float = -1.0            # tests: 0..1 instead of a throw of the dice
var _from := Vector2.ZERO
var _far: float = 0.0
var _waited: float = 0.0

static func on(p: Node) -> bool:
	return FaceHits.on(p) and p.has_own_library() and p.tune_bool("feint_break_enabled", true)

static func levels(p: Node) -> bool:
	return on(p) and p.tune_bool("level_fakes", true)

func drop() -> void:
	side = 0
	level = 0
	shown = -1.0
	turned = false
	down = false

func press(at: Vector2) -> void:
	drop()
	spent = false
	down = true
	_from = at

# The finger moved. True = this is a half swipe, nothing else may read it as a wind-up.
func feel(c: Node, at: Vector2) -> bool:
	if not down or not on(c.player):
		return false
	var way: Vector2 = at - _from
	if level != 0:
		_far = maxf(_far, way.y * level)
		if not turned and _far - way.y * level >= c.tune("feint_back_px", 24.0):
			turned = true
		return true
	if side == 0 and not spent and levels(c.player) and c.player.is_on_floor() and absf(way.y) >= c.tune("feint_out_px", 24.0) and absf(way.y) > absf(way.x) * 1.5:
		_start(0)
		level = int(signf(way.y))
		_far = absf(way.y)
		return true
	if side == 0:
		if absf(way.x) < c.tune("feint_out_px", 24.0) or absf(way.x) < absf(way.y) * 1.5:
			return false
		_start(int(signf(way.x)))
		_far = absf(way.x)
		return true
	_far = maxf(_far, way.x * side)
	if not turned and _far - way.x * side >= c.tune("feint_back_px", 24.0):
		turned = true
	return true

# The finger lifts. True = the answer is on its way or was given, the pad has nothing left to say.
func lift() -> bool:
	down = false
	if spent or ((side != 0 or level != 0) and turned):
		return true
	drop()
	return false

# One key, the whole feint.
func key(c: Node, way: int) -> bool:
	if side != 0 or level != 0 or not on(c.player):
		return false
	press(Vector2.ZERO)
	down = false
	_start(way if way != 0 else -last)
	turned = true
	return true

# ... up (-1) or down (+1).
func key_level(c: Node, way: int) -> bool:
	if side != 0 or level != 0 or not levels(c.player):
		return false
	press(Vector2.ZERO)
	down = false
	_start(0)
	level = way
	turned = true
	return true

func _start(way: int) -> void:
	side = way
	last = way if way != 0 else last
	shown = -1.0
	turned = false
	_waited = 0.0

func tick(c: Node, delta: float) -> void:
	if side == 0 and level == 0:
		return
	var p: Node = c.player
	if p.is_defeated or not on(p) or not c.result_state.is_empty() or p.state == p.MoveState.HITSTUN or p.state == p.MoveState.DASH or not p.is_on_floor():
		drop()
		return
	if p.hitstop_timer > 0.0:
		return
	if shown < 0.0:
		if level != 0 and not turned: # a swipe up or down on its way: nothing shows before it is clear that he waits
			_waited += delta
			if _waited < c.tune("level_wait_s", 0.14):
				return
		if c.strike_pending() or c._strike_gap > 0.0:
			_waited += delta
			if _waited > WAITS_S:
				drop()
			return
		shown = 0.0
		if level != 0:
			c.show_level(level)
		else:
			c.show_fake(side)
		return
	shown += delta
	p.slash_anim_lock = maxf(p.slash_anim_lock, 0.12) # the hand hangs there as long as the finger does
	if turned and shown >= c.tune("feint_fake_f" if level == 0 else "level_fake_f", 5.0 if level == 0 else 8.0) / 60.0 - 0.001:
		var way: int = side
		var high: int = level
		drop()
		spent = true
		if high != 0:
			c.trigger_level(high)
		else:
			c.trigger_feint_spin(way)

# Does the rival fall for it? The sharper he is, the less.
func believes(resistance: float) -> bool:
	return (luck if luck >= 0.0 else randf()) >= resistance
