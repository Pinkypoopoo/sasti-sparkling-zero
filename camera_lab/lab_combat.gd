extends "res://gesture_combat.gd"

# The game lets only the locked rival think. In the test every living rival may: `thinkers` holds those besides the first.
var thinkers: Array[Node3D] = []

func _update_enemy_ai(td: Node3D, s: Dictionary, delta: float, is_active_duelist: bool) -> void:
	super(td, s, delta, is_active_duelist or thinkers.has(td))
