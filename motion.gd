extends RefCounted

# How often a body with a movement library of his own (TARGET look) gets a new pose. Slider motion_fps: 60 = in every picture, 24 and less = the old
# way, a new drawing 24 times a second and calm clips on twos. Only a big hit (heavy, parry, the end) still stands in held drawings: the stop itself,
# then big_hold_s of a drawing or two. The player ticks it once a physics frame; whoever draws asks step().
const DRAWN: float = 24.0
const HELD: float = 12.0
static var per_s: float = DRAWN
static var _hold_f: int = 0         # frames of held drawings still to come once the stop is over
static var hit_id: int = 0          # counts the big hits: whoever is drawn jumps one held drawing on as soon as the stop is over

static func tick(p: Node) -> void:
	var wanted: float = p.tune_f("motion_fps", 60.0) if p.has_own_library() and p.tune_bool("anim_stepped_12fps", true) else DRAWN
	per_s = maxf(DRAWN, wanted)
	if _hold_f > 0:
		if smooth():
			per_s = HELD
		if p.hitstop_timer <= 0.0:
			_hold_f -= 1

static func smooth() -> bool:
	return per_s != DRAWN

static func step() -> float:
	return 1.0 / per_s

# A big hit: the held drawings begin when its stop is over, however long that lasts.
static func big_hit(hold_s: float) -> void:
	hit_id += 1
	_hold_f = int(round(hold_s * 60.0))
