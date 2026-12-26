extends "res://tools/target_clips.gd"

# Can his pose be read? Stills from the game camera, each once with him and once without (the difference is his shape), for tools/readable_still.py.
#   godot --path . --resolution 1600x720 --fixed-fps 60 -s res://tools/readable_still.gd -- <dir> [arena=2] [set=...]
func _main() -> void:
	await _ready_scene()
	var dir: String = OS.get_cmdline_user_args()[0]
	var moves: Array = [["idle", 0.8], ["guard", 0.5], ["run", 0.9], ["heavy", 0.17], ["armed", 1.4], ["hurt", 0.06]]
	for m in moves:
		await _marks(3.0)
		match str(m[0]):
			"guard": combat.set_pc_guard(true)
			"run": _go(Vector2(0.0, 130.0))
			"heavy": combat.trigger_fast_swipe(Vector2.DOWN, 500.0)
			"armed": player.toggle_weapon()
			"hurt": player.apply_hitstun(0.36, -(rival.global_position - player.global_position).normalized() * 11.0 + Vector3.UP * 3.0)
		await _wait(float(m[1]))
		await _shoot(dir, str(m[0]))
		_go(Vector2.ZERO)
		combat.set_pc_guard(false)
	quit()

func _go(v: Vector2) -> void:
	player.is_left_dragging = v != Vector2.ZERO
	player.left_touch_id = 5 if v != Vector2.ZERO else -1
	player.left_touch_start = Vector2(200.0, 400.0)
	player.left_touch_current = player.left_touch_start + v

func _shoot(dir: String, what: String) -> void:
	paused = true
	var root_model: Node3D = player.custom_model_root
	for with_him in [true, false]:
		root_model.visible = with_him
		for i in range(3):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [dir, str(opt["arena"]), what, "with" if with_him else "bare"])
	root_model.visible = true
	paused = false
	print("STILL ", what)
