extends "res://target_debris.gd"

# Stands where the game's own loose stones stood. What the fight throws up now comes out of the ground of the nave and stays there.
var world: Node3D = null

# The game calls it for a heavy blow (power = the slider, size = how big the blow is) and for a blast (power 0.8 / 1.0 / 1.2 by how long it was held).
func burst(at: Vector3, away: Vector3, power: float, size: float = 1.0) -> void:
	var strength: float = power * size
	if is_equal_approx(size, 1.0) and power > 0.75: # a blast: the longest hold is the giant spell
		strength = remap(power, 0.8, 1.2, 0.85, 1.7) if absf(power - 1.0) > 0.01 else 1.0
	world.hit(at + Vector3.UP * 0.6, away, strength)
