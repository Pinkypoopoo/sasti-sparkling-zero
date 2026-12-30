extends RefCounted

# One dash: a way, a length in metres and a time in seconds. Three presets, switched live (tab 8 and the TUNE rail, dash_preset 0 A, 1 B, 2 C).
#   first half    full speed from the first tick
#   then          an eased brake down to a tenth of it, and he stands
# The way ends in front of any rival who stands on it. Linked matches always run preset A with the numbers below, whatever the sliders say.
const PRESETS: Array = [["dash_a_m", 6.0, "dash_a_s", 0.22], ["dash_b_m", 8.0, "dash_b_s", 0.30], ["dash_c_m", 10.0, "dash_c_s", 0.40]]
const FIXED: Dictionary = {"dash_preset": 0.0, "dash_a_m": 6.0, "dash_a_s": 0.22, "dash_cd_s": 0.25, "dash_gap_m": 1.5, "dash_brake_from": 0.45, "dash_evade_s": 0.20,
	"superdash_m": 14.0, "superdash_s": 0.42, "move_near_share": 0.70, "move_near_m": 14.0}
const END_SPEED: float = 0.12     # of the first speed, on the last tick
const BODY_M: float = 0.85        # a rival this far beside the way is still in it
const SHORTEST_S: float = 0.10

var dir := Vector3.FORWARD
var way: String = "f"             # f, b, l or r as his body stood when it began (the drawings)
var length: float = 0.0
var time: float = 0.0
var t: float = 0.0
var brake_from: float = 0.45
var gone: float = 0.0             # metres
var super_dash: bool = false
var short: bool = false           # one step back (swipe_steps.gd)
var halted: bool = false          # a rival was in the way

static func value(p: Node, key: String) -> float:
	return float(FIXED[key]) if p.pvp_rules else p.tune_f(key, float(FIXED.get(key, 0.0)))

# How long, how far for him now: [metres, seconds]
static func numbers(p: Node, big: bool = false) -> Array:
	if big:
		return [value(p, "superdash_m"), value(p, "superdash_s")]
	var row: Array = PRESETS[clampi(int(value(p, "dash_preset")), 0, 2)]
	var own: float = float(p.stats["dash"]) / 62.0 if not p.stats.is_empty() else 1.0
	var race: float = 1.0 if p.pvp_rules else p.step_mult / 1.15 # the profile's own step, 1.15 being the usual one
	return [(float(FIXED["dash_a_m"]) if p.pvp_rules else p.tune_f(row[0], row[1])) * own * race, float(FIXED["dash_a_s"]) if p.pvp_rules else p.tune_f(row[2], row[3])]

func begin(p: Node, to: Vector3, big: bool = false, step: bool = false) -> void:
	dir = to.normalized()
	super_dash = big
	short = step
	var n: Array = numbers(p, big) if not step else [p.tune_f("step_back_m", 1.9), p.tune_f("step_back_s", 0.16)]
	length = n[0]
	time = n[1]
	brake_from = clampf(value(p, "dash_brake_from"), 0.1, 0.9)
	t = 0.0
	gone = 0.0
	halted = false
	way = _way(p)
	var free: float = room(p)
	if free < length: # the same first speed, a shorter way
		time = maxf(SHORTEST_S, time * maxf(0.0, free) / maxf(length, 0.1))
		length = maxf(0.0, free)

func braking() -> bool:
	return t >= time * brake_from

func done() -> bool:
	return t >= time - 0.0005

# The share of the way after the share u of the time.
func share(u: float) -> float:
	return _area(clampf(u, 0.0, 1.0)) / _area(1.0)

func _area(u: float) -> float:
	if u <= brake_from:
		return u
	var w: float = 1.0 - brake_from
	var x: float = (u - brake_from) / w
	return brake_from + w * (x - (1.0 - END_SPEED) * (x * x * x - x * x * x * x * 0.5))

# The speed of this tick; the ticks together make exactly the length.
func tick(p: Node, delta: float) -> Vector3:
	var before: float = share(t / maxf(time, 0.001))
	t += delta
	var step: float = (share(t / maxf(time, 0.001)) - before) * length
	var free: float = room(p)
	if step > free:
		step = maxf(0.0, free)
		halted = true
		t = maxf(t, time * brake_from)
	gone += step
	return dir * step / delta

# Metres to go before he would run into somebody: hitting range in front of him, not inside him and not behind him.
func room(p: Node) -> float:
	var best: float = INF
	if p.combat == null:
		return best
	var gap: float = value(p, "dash_gap_m")
	for r in p.combat.target_stats.keys():
		if not is_instance_valid(r) or not (r is Node3D) or not (r as Node3D).visible:
			continue
		var to: Vector3 = (r as Node3D).global_position - p.global_position
		if absf(to.y) > 1.6 and absf(dir.y) < 0.2:
			continue # over or under him
		var along: float = to.dot(dir)
		var beside: float = (to - dir * along).length()
		if along <= 0.0 or beside >= BODY_M:
			continue
		best = minf(best, along - sqrt(maxf(0.0, gap * gap - beside * beside)))
	return best

func _way(p: Node) -> String:
	var turn: Basis = p.visual_root.global_basis.orthonormalized()
	var flat := Vector3(dir.x, 0.0, dir.z)
	var ahead: float = flat.dot(-turn.z)
	var right: float = flat.dot(turn.x) # Arm_L hangs on his +X side (the rig's own names)
	if absf(ahead) >= absf(right) * 0.9:
		return "f" if ahead > 0.0 else "b"
	return "l" if right > 0.0 else "r"

# Beside a rival a run is a fighter's run; across the arena it is as fast as ever.
static func run_share(p: Node) -> float:
	var near: float = value(p, "move_near_m")
	var r: Node3D = p.combat.primary_rival() if p.combat != null else null
	if r == null or not is_instance_valid(r):
		return 1.0
	var far: float = Vector2(r.global_position.x - p.global_position.x, r.global_position.z - p.global_position.z).length()
	return lerpf(value(p, "move_near_share"), 1.0, smoothstep(near, near * 1.8, far))
