extends "res://tools/target_clips.gd"

# The living arena to look at: godot --path . --resolution 1600x720 --fixed-fps 60 --write-movie <file.avi> -s res://tools/life_shots.gd -- <dir> [arena=2]
# Wall and arches from near, a walk round, the wide view, then a heavy blow. Prints SHOT <name> <frame>.
func _main() -> void:
	await _ready_scene()
	studio.visible = false
	if opt.get("court", "") != "": # through the east gate and a fight behind it
		await _through()
		return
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

func _stick(v: Vector2) -> void:
	player.is_left_dragging = v != Vector2.ZERO
	player.left_touch_id = 5 if v != Vector2.ZERO else -1
	player.left_touch_start = Vector2(200.0, 400.0)
	player.left_touch_current = player.left_touch_start + v

func _through() -> void:
	if own_cam != null:
		own_cam.queue_free()
		own_cam = null
	player.camera.make_current()
	combat.reset_duel()
	var out_way: Vector3 = player.Court.OUT
	player.revive(out_way * 60.0 + Vector3.UP)
	rival.global_position = out_way * 40.0 + Vector3.UP
	player.is_locked_on = false
	player.lock_target = null
	player.cam_rot_y = rad_to_deg(atan2(-out_way.x, -out_way.z))
	player.camera_pivot.global_rotation.y = deg_to_rad(player.cam_rot_y)
	await _wait(0.6)
	print("SHOT gate %d" % Engine.get_process_frames())
	for i in range(240):
		_stick(Vector2(0.0, -90.0))
		await process_frame
		if player.global_position.dot(out_way) > player.arena_radius() + 34.0:
			break
	_stick(Vector2.ZERO)
	print("SHOT court %d" % Engine.get_process_frames())
	await _wait(1.4)
	player.is_locked_on = true
	player.lock_target = combat.primary_rival()
	await _wait(1.0)
	print("SHOT fight %d at %s rival %s" % [Engine.get_process_frames(), str(player.global_position), str(rival.global_position)])
	combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
	await _wait(2.0)
	_look_from(out_way * 62.0 + Vector3(0.0, 52.0, 18.0), out_way * 122.0, 55.0, 0.0)
	await _wait(0.5)
	print("SHOT above %d" % Engine.get_process_frames())
	await _wait(1.0)
	print("CLIP_END %d" % Engine.get_process_frames())
	quit()
