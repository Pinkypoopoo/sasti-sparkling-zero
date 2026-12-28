extends "res://tools/blow_film.gd"

# The four steps of the slider "gore" on the rival after the same five blows: his face, the whole of him, and lying after a slam.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 720x540 --fixed-fps 60 --audio-driver Dummy -s res://tools/gore_shots.gd -- <dir>
# Writes gore_<step>_<face|body|floor>.png.

func _main() -> void:
	opt["set"] = "vrm_rival_model:1"
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	player.data_store.tuning["vrm_blink_s"] = 60.0
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var gore: RefCounted = player.fight_director.gore
	var fx: Node3D = player.fight_director.impacts
	for step in range(gore.STEPS.size()):
		player.data_store.tuning["gore"] = gore.STEPS[step]
		await _marks(3.0)
		gore.wipe()
		fx.clear()
		var root_of: Node3D = combat._rival_model_root(rival)
		var to_me: Vector3 = (player.global_position - rival.global_position).normalized()
		var right: Vector3 = to_me.cross(Vector3.UP)
		for blow in [[0.3, 0.1, 1], [0.15, -0.12, 9], [0.45, 0.16, 9], [0.0, 0.05, 9], [0.3, 0.0, -1]]:
			var at: Vector3 = rival.global_position + Vector3.UP * float(blow[0]) + right * float(blow[1]) + to_me * 0.17
			gore.struck(root_of, at, true, int(blow[2]))
			fx.hit(at, -to_me, true)
		for shot in [["face", 14.0, 0.9, 0.0, 34.0], ["body", 24.0, 2.4, -0.62, 46.0]]:
			for _i in range(6):
				await process_frame
				var head: Vector3 = _head_of(rival) + Vector3.UP * float(shot[3])
				_look_from(head + to_me.rotated(Vector3.UP, deg_to_rad(float(shot[1]))) * float(shot[2]) + Vector3.UP * 0.05, head, float(shot[4]), 0.0)
			await _save("gore_%s_%s" % [gore.NAMES[step].to_lower(), shot[0]])
		player.global_position = rival.global_position + to_me * 1.4
		combat.close.said = ""
		combat.close.luck = 0.99
		combat.close.reach(combat)
		for _i in range(80):
			await process_frame
			if combat.close.holds():
				combat.close.gesture(combat, Vector2.DOWN)
			if combat.close.said == "threw down":
				break
		for _i in range(26):
			await process_frame
			var chest: Vector3 = rival.global_position + Vector3.DOWN * 0.5
			_look_from(chest + to_me.rotated(Vector3.UP, 1.2) * 2.6 + Vector3.UP * 1.9, chest, 44.0, 0.0)
		await _save("gore_%s_floor" % gore.NAMES[step].to_lower())
	quit()
