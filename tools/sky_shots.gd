extends "res://tools/target_clips.gd"

# The whole sky of every arena, to count what is round in it (the world has exactly two moons):
#   godot --path . --resolution 960x540 --fixed-fps 60 -s res://tools/sky_shots.gd -- <dir> [tier=4]
# Writes a<arena>_<light|back|moons|play>.png: towards the arena's light, away from it, at the moons, and the game's own view.
func _main() -> void:
	await _ready_scene()
	player.data_store.tuning["quality_tier"] = float(str(opt.get("tier", "4"))) if str(opt.get("tier", "0")) != "0" else 4.0
	player.apply_quality_tier()
	for arena in range(3):
		studio.travel_to_region(arena)
		await _marks(5.0)
		await _save("a%d_play" % arena)
		var eye := Vector3(0.0, 2.0, 0.0)
		var light: Vector3 = studio.look_director.sun_direction()
		for shot in [["light", light], ["back", Vector3(-light.x, absf(light.y) * 0.6 + 0.25, -light.z)], ["moons", Vector3(0.05, 0.42, -1.0)]]:
			_look_from(eye, eye + (shot[1] as Vector3).normalized() * 10.0, 75.0, 0.0)
			await _wait(0.2)
			await _save("a%d_%s" % [arena, shot[0]])
		_own_cam_off()
	quit()
