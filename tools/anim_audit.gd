extends SceneTree

# Every pose of a fighter, measured: joints past their limit, hands inside the body, wrists, feet that slide or sink, jumps between two pictures.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --fixed-fps 60 -s res://tools/anim_audit.gd -- [slot=1] [tier=4] [clips=a,b] [full=1]
# Prints one line per finding (AUDIT <clip> <seconds> <what> <value>) and a table with the worst value of each clip.
const Limits := preload("res://pose_limits.gd")
const RATE: float = 48.0

var opt: Dictionary = {"slot": "1", "tier": "4", "clips": "", "full": "0"}
var player: Node3D = null

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _main() -> void:
	for _i in range(40):
		await process_frame
	var studio: Control = root.find_child("DevStudio", true, false)
	player = studio.player
	var ds: Node = player.data_store
	for kv in [["fighter_model", 1.0], ["vrm_model", float(opt["slot"])], ["auto_quality", false], ["quality_tier", float(opt["tier"])], ["perf_auto_bench", false]]:
		ds.tuning[kv[0]] = kv[1]
	player.apply_quality_tier()
	player.swap_custom_model("res://models/hero.glb")
	for _i in range(20):
		await process_frame
	player.p5_camera_override = true
	var skel: Skeleton3D = player.active_skeleton
	var ap: AnimationPlayer = player.active_anim_player
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var body := Limits.new()
	body.setup(skel)
	print("RIG %s: %s" % [player.active_model_path, body.sizes()])
	var names: PackedStringArray = str(opt["clips"]).split(",", false)
	if names.is_empty():
		names = ap.get_animation_list()
	for clip in names:
		if not ap.has_animation(clip) or clip.ends_with("_fpp") and opt["full"] == "0":
			continue
		_clip(ap, skel, body, clip)
	print("ANIM_AUDIT_DONE")
	quit()

func _clip(ap: AnimationPlayer, skel: Skeleton3D, body: RefCounted, clip: String) -> void:
	var length: float = ap.get_animation(clip).length
	var worst: Dictionary = {}
	var before: Dictionary = {}
	var n: int = int(ceilf(length * RATE))
	ap.play(clip)
	for i in range(n + 1):
		var t: float = minf(length - 0.0005, float(i) / RATE)
		ap.seek(t, true)
		for f in body.check(skel):
			var key: String = f["what"]
			if not worst.has(key) or float(f["by"]) > float(worst[key]["by"]):
				worst[key] = {"by": f["by"], "is": f["is"], "t": t}
		var now: Dictionary = body.joints(skel)
		if not before.is_empty():
			for foot in ["Foot_L", "Foot_R"]:
				var a: Vector3 = before[foot]
				var b: Vector3 = now[foot]
				if minf(a.y, b.y) < body.ankle + 0.025 and maxf(a.y, b.y) < body.ankle + 0.04:
					var slid: float = Vector2(a.x - b.x, a.z - b.z).length()
					var key: String = "slide " + foot
					worst[key] = {"by": slid + float(worst.get(key, {"by": 0.0})["by"]), "is": 0.0, "t": t}
				var sunk: float = body.ankle - b.y
				if sunk > 0.03 and (not worst.has("sunk " + foot) or sunk > float(worst["sunk " + foot]["by"])):
					worst["sunk " + foot] = {"by": sunk, "is": b.y, "t": t}
		before = now
	ap.stop()
	var parts := PackedStringArray()
	for key in worst:
		if key.begins_with("slide") and float(worst[key]["by"]) < 0.08:
			continue
		parts.append("%s %+.2f (%.2f) @%.2f" % [key, worst[key]["by"], worst[key]["is"], worst[key]["t"]])
	print("CLIP %-20s %.2fs %s" % [clip, length, "clean" if parts.is_empty() else " | ".join(parts)])
