extends "res://tools/target_clips.gd"

# Does the drawn look (look4) still build something for the first time in the middle of a fight? Plays through all it can show and prints the pipelines built
# in every step; right is 0 everywhere. Needs a picture, headless builds none (about a minute):
#   XDG_DATA_HOME=$(mktemp -d) xvfb-run -a godot --path . --resolution 480x270 --fixed-fps 60 --audio-driver Dummy -s res://sprite_lab/first_use.gd -- /tmp/x [late=1] [rival=1] [land=1]
#   land=1 = in the living drawn map, where he is drawn by himself (look4_land)
#   late=1 = without the warm-up (warm.gd), to see what it saves
const KINDS: Array = [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]
var _was: Array = []
var _all: int = 0

func _main() -> void:
	var ds: Node = root.find_child("DevStudio", true, false).player.data_store
	ds.tuning["look4"] = not opt.has("land")
	if opt.get("late", "0") == "1":
		root.find_child("Look4", true, false).remove_from_group("made_late")
	await _ready_scene()
	ds.tuning["vrm_rival_model"] = float(opt.get("rival", "1"))
	combat.seat_rival_slot(-1)
	studio.travel_to_region(int(opt["arena"]))
	if opt.has("land"):
		var guest: Node = (load("res://world_lab/guest.gd") as GDScript).new()
		root.add_child(guest)
		guest.move_in(studio)
		await guest.warm_both()
	await _still_loading()
	_count("loading", false)
	for clip in ["light_1", "light_2", "heavy", "hurt_heavy", "seize", "got_him", "throw", "awaken", "parry"]:
		if player.active_anim_player.has_animation(clip):
			player.active_anim_player.play(clip)
			player.current_anim_clip = clip
			player.slash_anim_lock = 1.0
			await _frames(16)
			_count("he plays " + clip)
	player.slash_anim_lock = 0.0
	for armed in [false, true]:
		if armed:
			player.WeaponMode.of(player.custom_model_root, true).toggle(player)
			await _frames(70)
			_count("blades drawn: %s" % player.WeaponMode.of(player.custom_model_root).armed)
		for view in [2.0, 1.0]:
			ds.tuning["cam_view_lock"] = view
			await _frames(70)
			_count("his own eyes: %s" % player.fpp_lens_active())
	print("FIRST_USE_%s %d" % ["PASS" if _all == 0 else "LATE", _all])
	quit()

func _still_loading() -> void:
	var look: Node = player.get_node("Look4")
	for i in range(600):
		await _frames(1)
		if i > 60 and studio.arena_batch.settled() and not studio.shader_warmup.busy() and look.worn.size() == 2:
			break
	await _frames(30)

func _count(what: String, counts: bool = true) -> void:
	var now: Array = KINDS.map(func(k: int) -> int: return int(Performance.get_monitor(k)))
	if _was.is_empty():
		_was = now.map(func(_x: int) -> int: return 0)
	var fresh: Array = range(now.size()).map(func(i: int) -> int: return now[i] - _was[i])
	_was = now
	print("FIRST_USE %-28s canvas/mesh/surface/draw/special %s" % [what, fresh])
	if counts:
		_all += fresh.reduce(func(a: int, b: int) -> int: return a + b)
