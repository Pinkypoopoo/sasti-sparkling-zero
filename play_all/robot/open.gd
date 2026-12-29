extends Node

# The robot without the start page, for trying it on a PC: puts the robot over everything and leaves. The robot opens the tests.
func _ready() -> void:
	get_tree().root.add_child.call_deferred((load("res://play_all/robot/robot.gd") as GDScript).new())
