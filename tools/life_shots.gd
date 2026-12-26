extends "res://tools/target_clips.gd"

# The living arena to look at: godot --path . --resolution 1600x720 --fixed-fps 60 --write-movie <file.avi> -s res://tools/life_shots.gd -- <dir> [arena=2]
# Wall and arches from near, a walk round, the wide view, then a heavy blow. Prints SHOT <name> <frame>.
func _main() -> void:
	await _ready_scene()
	studio.visible = false
	for shot in [["arches", Vector3(6.0, 2.2, -70.0), Vector3(2.0, 7.0, -91.0), 46.0], ["wall", Vector3(-40.0, 2.4, -58.0), Vector3(-66.0, 9.0, -64.0), 58.0], ["wide", Vector3(0.0, 3.0, 30.0), Vector3(0.0, 24.0, -90.0), 66.0], ["birds", Vector3(10.0, 2.0, 10.0), Vector3(30.0, 34.0, -30.0), 60.0]]:
		_look_from(shot[1], shot[2], shot[3], 0.0)
		await _wait(0.3)
		print("SHOT %s %d" % [shot[0], Engine.get_process_frames()])
		await _wait(3.0)
	if own_cam != null:
		own_cam.queue_free()
		own_cam = null
	player.camera.make_current()
	await _marks(2.2)
	print("SHOT blow %d" % Engine.get_process_frames())
	await _wait(0.4)
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _wait(3.0)
	print("CLIP_END %d" % Engine.get_process_frames())
	quit()
