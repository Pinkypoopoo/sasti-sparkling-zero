extends RefCounted

# Nobody stands on a head. Two fighters are upright capsules, so one who comes down on the other used to stay up there like on a floor
# (a rival for 4 to 5 s, a training dummy for good, and he was carried along when the one below walked). Now he slides off to the side.
# One of these per body, asked every tick by the side that moves it: the rival's in gesture_combat.gd, the player's in
# character_body_3d.gd. Online each phone moves only its own fighter: the upper one slides on his own phone, the other phone sees it.
# While he slides the two do not collide (a head would carry him like a moving floor); he follows the round of the head instead.

const NONE := Vector3.INF
const RIM_M: float = 1.02      # both radii: farther to the side nobody is over the other one
const LOW_M: float = 0.85      # between the middles of the bodies: beside each other ...
const HIGH_M: float = 2.0      # ... and clear above (standing on the head they are 1.9 apart)
const RISING_MPS: float = 0.5
const LIFT_M: float = 0.35     # the way is tried this much higher, so nobody's shoulder is in it

var low: Node3D = null         # whose head
var way: Vector3 = Vector3.ZERO

static func over(up: Node3D, under: Node3D, rising: float) -> bool:
	var gap: Vector3 = up.global_position - under.global_position
	return rising <= RISING_MPS and gap.y > LOW_M and gap.y < HIGH_M and Vector2(gap.x, gap.z).length() < RIM_M

# The velocity for this tick, or NONE while `up` is on nobody's head. rising = his speed upwards, side = where to go when he stands exactly
# on top, seconds = how long the way off may take.
func push(up: CharacterBody3D, others: Array, rising: float, side: Vector3, keep_inside: Callable, seconds: float, dt: float) -> Vector3:
	if low != null and (not is_instance_valid(low) or not over(up, low, rising)):
		let_go(up)
	if low == null:
		for o in others:
			if is_instance_valid(o) and o is Node3D and o != up and over(up, o, rising):
				low = o
				way = _free_way(up, side, keep_inside)
				if low is PhysicsBody3D:
					up.add_collision_exception_with(low)
				break
	if low == null:
		return NONE
	# Off within `seconds`, on top of the pace of the one below, who may be running along.
	var under: Vector3 = (low as CharacterBody3D).velocity if low is CharacterBody3D else Vector3.ZERO
	var v: Vector3 = way * (RIM_M + 0.03) / maxf(0.05, seconds) + Vector3(under.x, 0.0, under.z)
	var gap: Vector3 = up.global_position - low.global_position + way * (RIM_M + 0.03) / maxf(0.05, seconds) * dt
	var round_y: float = low.global_position.y + 0.9 + sqrt(maxf(0.0, 1.0 - Vector2(gap.x, gap.z).length_squared()))
	v.y = clampf((round_y - up.global_position.y) / maxf(dt, 0.001), -8.0, 0.0)
	return v

func let_go(up: CharacterBody3D) -> void:
	if low != null and is_instance_valid(low) and low is PhysicsBody3D:
		up.remove_collision_exception_with(low)
	low = null
	way = Vector3.ZERO

# Away from the middle of the head; exactly on top, to `side`. Blocked by a wall or the edge of the arena: the first free quarter turn.
func _free_way(up: CharacterBody3D, side: Vector3, keep_inside: Callable) -> Vector3:
	var gap: Vector3 = up.global_position - low.global_position
	var flat := Vector3(gap.x, 0.0, gap.z)
	side.y = 0.0
	var first: Vector3 = flat.normalized() if flat.length() > 0.12 else (side.normalized() if side.length() > 0.01 else Vector3.RIGHT)
	var from: Transform3D = up.global_transform.translated(Vector3(0.0, LIFT_M, 0.0))
	for turn in [0.0, PI * 0.5, -PI * 0.5, PI]:
		var dir: Vector3 = first.rotated(Vector3.UP, turn)
		var goal: Vector3 = up.global_position + dir * (RIM_M + 0.2)
		if not up.test_move(from, dir * (RIM_M + 0.2)) and (keep_inside.call(goal) as Vector3).is_equal_approx(goal):
			return dir
	return first
