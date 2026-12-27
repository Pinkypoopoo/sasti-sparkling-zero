extends "res://tools/blow_film.gd"

# The new blows one after the other, seen from beside, as a movie with the game's sound. Runs in a copy whose clock is the picture count:
#   bash tools/clip_copy.sh <copy>; godot --path <copy> --resolution 854x480 --fixed-fps 60 --write-movie raw.avi -s res://tools/blow_clip.gd -- <dir> [set=new_hits:0] [blow=string,heavy]
# Prints CLIP_FROM and CLIP_TO, the pictures to keep.

func _main() -> void:
	opt["set"] = "vrm_rival_model:1+%s" % str(opt["set"])
	await _ready_scene()
	player.data_store.tuning["rival_hp_mult"] = 40.0
	for pair in str(opt["set"]).split("+", false):
		if CombatData.TUNING_BOOLS.has(pair.get_slice(":", 0)):
			player.data_store.tuning[pair.get_slice(":", 0)] = pair.get_slice(":", 1) == "1"
	var first: bool = true
	for blow in str(opt.get("blow", "string,heavy,spin,answer")).split(","):
		opt["blow"] = blow
		combat.ai_mode = combat.AIMode.STATIC_BAG
		await _marks(2.2)
		if first:
			print("CLIP_FROM %d" % Engine.get_process_frames())
		first = false
		if blow == "string":
			for i in range(3):
				_go("light%d" % (i + 1))
				await _watch(20)
			await _watch(35)
		else:
			_go(blow)
			await _watch(80)
	print("CLIP_TO %d" % Engine.get_process_frames())
	quit()

func _watch(frames: int) -> void:
	var mid: Vector3 = (player.global_position + rival.global_position) * 0.5 + Vector3.UP * 0.35
	var way: Vector3 = ((player.global_position - rival.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	for _i in range(frames):
		_look_from(mid + way.rotated(Vector3.UP, deg_to_rad(78.0)) * 3.0 + Vector3.UP * 0.15, mid, 42.0, 0.0)
		await process_frame
