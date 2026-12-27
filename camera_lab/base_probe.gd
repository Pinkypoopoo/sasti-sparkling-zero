extends SceneTree

# One walk in and out, printed picture by picture: godot --headless --fixed-fps 60 -s res://camera_lab/base_probe.gd -- new=0
const LabScene := preload("res://camera_lab/lab_scene.gd")
const Recorder := preload("res://camera_lab/recorder.gd")
var lab := LabScene.new()
var opt: Dictionary = {"new": "0", "tier": "4", "lock": "1", "print": "1"}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	lab.build(self, opt["new"] == "1")
	_main.call_deferred()

func _main() -> void:
	await lab.ready_up(self, int(opt["tier"]), 2)
	var t0: int = Time.get_ticks_msec()
	var foe: Node3D = lab.foes[0]
	lab.player.global_position = Vector3(0, 1, 4)
	foe.global_position = Vector3(0, 1, -4)
	lab.player.is_locked_on = opt["lock"] == "1"
	lab.player.lock_target = foe if opt["lock"] == "1" else null
	for i in range(120):
		await process_frame
	var rec := Recorder.new()
	rec.player = lab.player
	var far: float = 8.0
	for i in range(520):
		far = clampf(far + (-5.0 if i < 260 else 5.0) / 60.0, 2.0, 9.0)
		foe.global_position = lab.player.global_position + Vector3(0, 0, -far)
		await process_frame
		rec.snap(foe)
		if opt["print"] == "1" and i > 1:
			var w: Dictionary = rec.worst(i - 1, i + 1)
			if w["jerk_move"] > 0.02 or w["jerk_turn"] > 1.0 or rec.rows[i]["fpp"] != rec.rows[i - 1]["fpp"]:
				print("%3d d=%.2f fpp=%s blend=%.2f at=%s move=%.3f jm=%.3f turn=%.2f jt=%.2f fov=%.1f seen=%s" % [i, rec.rows[i]["dist"], rec.rows[i]["fpp"], lab.player.fpp_blend, rec.rows[i]["at"].snapped(Vector3.ONE * 0.01), w["move"], w["jerk_move"], w["turn"], w["jerk_turn"], rec.rows[i]["fov"], rec.rows[i]["seen"]])
	print(rec.worst(), " switches ", rec.switches(), " lost ", rec.lost(), " ms ", Time.get_ticks_msec() - t0)
	quit()
