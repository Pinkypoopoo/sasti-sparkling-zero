extends "res://world_lab/play.gd"

# The living arena as its own thread starts it, plus F10 back to the list.
const Back := preload("res://play_all/back.gd")

func _initialize() -> void:
	super()
	root.add_child.call_deferred(Back.new())
