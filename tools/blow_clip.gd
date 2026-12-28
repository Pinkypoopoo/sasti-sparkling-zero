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
		var began: int = Engine.get_process_frames()
		_mid = Vector3.INF
		_beside = ((player.global_position - rival.global_position) * Vector3(1.0, 0.0, 1.0)).normalized().rotated(Vector3.UP, deg_to_rad(72.0))
		await _watch(12)
		if blow == "string":
			for i in range(3):
				_go("light%d" % (i + 1))
				await _watch(20)
			await _watch(35)
		else:
			_go(blow)
			await _watch(110 if blow.begins_with("grab") else 80)
		print("CLIP_BLOW %s %d %d" % [blow, began, Engine.get_process_frames()])
	print("CLIP_TO %d" % Engine.get_process_frames())
	quit()

var _mid := Vector3.INF
var _beside := Vector3.RIGHT
var _back: float = 2.7

# The lens goes with the two and steps back when they come apart; it stands still where a hand would hold it still.
func _watch(frames: int) -> void:
	for _i in range(frames):
		if combat.close.holds() and combat.close.t > 0.35 and str(opt["blow"]).begins_with("grab_"):
			combat.close.gesture(combat, {"grab_side": Vector2.RIGHT, "grab_side_b": Vector2.LEFT, "grab_down": Vector2.DOWN, "grab_up": Vector2.UP, "grab_knee": Vector2.ZERO}[str(opt["blow"])])
		var mid: Vector3 = (player.global_position + rival.global_position) * 0.5 + Vector3.UP * 0.15
		var apart: float = 2.0 + 0.62 * player.global_position.distance_to(rival.global_position)
		_back = lerpf(_back, apart, 0.10) if _mid.is_finite() else apart
		_mid = Vector3(lerpf(_mid.x, mid.x, 0.16), lerpf(_mid.y, mid.y, 0.4), lerpf(_mid.z, mid.z, 0.16)) if _mid.is_finite() else mid # they rise faster than they walk
		_look_from(_mid + _beside * _back + Vector3.UP * 0.35, _mid, 44.0, 0.0)
		await process_frame
