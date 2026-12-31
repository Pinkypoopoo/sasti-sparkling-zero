extends "res://sprite_lab/world_shots.gd"

# Studio fighters in the real game (moves, camera, map): like sprite_lab/world_shots.gd, plus only=low (from the ground up), duel, blows; me=1 rival=2 armed=1
func _main() -> void:
	var ds: Node = root.find_child("DevStudio", true, false).player.data_store
	ds.tuning["studio_me"] = float(opt.get("me", "1"))
	ds.tuning["studio_rival"] = float(opt.get("rival", "2"))
	opt["look"] = "today"
	opt["only"] = opt.get("only", "round")
	await super._main()

func _marks(gap: float) -> void:
	await super._marks(gap)
	if opt.get("armed", "0") == "1":
		player.WeaponMode.of(player.custom_model_root, true).armed = true
	await _frames(20)

func _tell() -> void:
	for f in player.get_node("Studio").worn.values():
		print("STUDIO ", f.who, " ", f.bearing._w if f.bearing else -1.0, " ", f._player().assigned_animation, " ", f.skel.get_children().map(func(n): return str(n.name) + ":" + n.get_class()))

func _do_low() -> void:
	await _marks(14.0)
	_calm()
	for deg in [20, -35]:
		_ring(deg, 2.1, -0.75, float(opt.get("look_at", "0.15")), 48.0)
		await _frames(10)
		await _shot("low_%03d" % deg)
	_tell()

func _do_plant() -> void: # nobody comes: the sword goes into the ground
	await _marks(14.0)
	_calm()
	await _frames(int(opt.get("wait", "260")))
	for row in [[-20, 2.2, -0.80, 0.15, 46.0, "low"], [-20, 3.6, 0.05, 0.0, 40.0, "whole"], [-12, 1.35, 0.50, 0.55, 30.0, "face"]]:
		_ring(row[0], row[1], row[2], row[3], row[4])
		await _frames(12)
		await _shot("plant_" + str(row[5]))
	_tell()

func _do_duel() -> void:
	await _marks(3.0)
	_look_from(player.global_position + _ahead() * 1.4 + _ahead().cross(Vector3.UP) * 4.6 + Vector3(0.0, 0.1, 0.0), player.global_position + _ahead() * 1.5 + Vector3(0.0, 0.05, 0.0), 40.0, 0.0)
	await _frames(12)
	await _shot("duel")

func _do_face() -> void:
	await _marks(14.0)
	_calm()
	_ring(12, 1.5, 0.45, 0.42, 36.0)
	await _frames(30)
	await _shot("face")

func _do_fpp() -> void: # out of her own eyes: hands and blade, nothing before the lens
	await _marks(3.2)
	for _i in 3:
		if not player.fpp_view_active:
			player.cycle_camera_mode()
			await _frames(70)
	print("FPP ", player.fpp_view_active, " ", player.fpp_lens_active())
	await _shot("fpp")
