extends "res://tools/look_shots.gd"

# Baseline: the game's own benchmark on one quality tier in every arena, always third person, Varkhen against Ismere, no frame cap, and one still.
#   XDG_DATA_HOME=$(mktemp -d) godot --path . --resolution 2400x1080 --audio-driver Dummy -s res://tools/tier_bench.gd -- <out dir> tier=<0-3> [seconds=30] [look=2]
# Prints one TIER line per arena. tools/tier_bench.sh runs all tiers with breaks and writes the table.

func _main() -> void:
	await _frames(60)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	var ds: Node = player.data_store
	var tier: int = int(opt["tier"])
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", 15.0], ["ink_v2", opt["look"] == "2"], ["auto_quality", false], ["quality_tier", float(tier)], ["cam_view_lock", 1.0], ["perf_auto_bench", false]]:
		ds.tuning[kv[0]] = kv[1]
	for pair in str(opt["set"]).split("+", false):
		ds.tuning[pair.get_slice(":", 0)] = float(pair.get_slice(":", 1))
	player.apply_quality_tier()
	ds.tuning["render_scale"] = float(opt["scale"]) if opt.has("scale") else float(ds.tier_profile(tier)["scale"])
	player.apply_quality_tier()
	studio.look_director.apply()
	player.swap_custom_model("res://models/hero.glb")
	combat.seat_rival_slot(-1)
	await _frames(60)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var hud: Node = studio.perf_hud
	hud.bench_cap = 2000
	hud.start_benchmark(float(opt.get("seconds", "30")), 2.0)
	while hud.bench_running:
		await process_frame
	for row in hud.bench_results["regions"]:
		print("TIER %d %s" % [tier, JSON.stringify(row)])
	hud.card_visible = false
	studio.travel_to_region(int(opt["arena"]))
	studio.visible = false
	Engine.max_fps = 60 # without a cap a hundred frames are 0.4 s and the camera is still on its way
	combat.ai_mode = combat.AIMode.STATIC_BAG
	await _frames(120)
	rival = combat.primary_rival()
	await _marks(4.4)
	await _save("tier%d" % tier)
	quit()
