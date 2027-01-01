extends SceneTree

# Gate [36]: the TARGET tier. It is all there when it is chosen, and on every other tier nothing of it exists: no pass, no layer, no glow, no line in
# a shader, no model, no camera value. It never chooses itself, blocks nobody and takes no control away.
const TargetLook := preload("res://target_look.gd")
var fails: int = 0
var studio: Control = null
var player: Node3D = null
var combat: Node = null
var ds: Node = null
var _files: Dictionary = {}
var _look4: Node = null

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if FileAccess.file_exists(path):
			_files[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _tier(t: int) -> void:
	ds.tuning["quality_tier"] = float(t)
	ds.tuning["render_scale"] = 1.0
	player.apply_quality_tier()
	await _frames(6)

func _env() -> Environment:
	return (player.get_node("../WorldEnvironment") as WorldEnvironment).environment

func _bare() -> Array:
	var t: Node = studio.target_tier
	return [t.sheet == null, t.layer == null, t.debris == null, t.strokes == null, t.ki == null and not combat.magic.own_pictures and (combat.projectiles[0]["mesh"] as MeshInstance3D).layers == 1, not _env().glow_enabled, not player.anime_mat.shader.code.contains("tg_rim"), not str(player.active_model_path).contains("/target/"),
		player.target_push == 0.0, is_equal_approx(ds.tuning_get("cam_tpp_dist"), float(ds.tuning.get("cam_tpp_dist", 3.0)))]

# A ki blast: a tap goes off at once, a hold climbs three stages, the hit flashes for a moment and the rival gives way by strength.
func _ki() -> void:
	var ki: Node3D = studio.target_tier.ki
	var rival: Node3D = combat.primary_rival()
	ds.tuning["rival_hp_mult"] = 40.0
	combat.reset_duel()
	await _frames(4)
	check((combat.projectiles[0]["mesh"] as MeshInstance3D).layers == 0 and combat.magic._orb.layers == 0, "the old ball and orb are out of sight")
	for i in range(3):
		var wanted: float = [0.05, 0.5, 1.0][i]
		var before: int = combat.magic.stage_for(wanted)
		player.global_position = Vector3(0.0, 1.0, 5.0)
		player.velocity = Vector3.ZERO
		rival.global_position = Vector3(0.0, 1.0, -5.0)
		player.is_locked_on = true
		player.lock_target = rival
		player.mana = player.max_mana
		ki.last_hit = {}
		var stood: Vector3 = rival.global_position
		combat.magic.cast("fire", wanted)
		var flew: bool = false
		var flash: float = 0.0
		for _k in range(90):
			await physics_frame
			await process_frame
			flew = flew or not ki._flying.is_empty()
			flash = maxf(flash, ki.flash)
		check(flew and int(ki.last_hit.get("stage", -1)) == before and int(ki.last_hit.get("kind", -1)) == clampi(before - 1, 0, 2), "charge %.2f = stage %d: it flies, hits, and he gives way in kind %d" % [wanted, before, int(ki.last_hit.get("kind", -1))])
		check(flash <= 0.0501 and (flash > 0.0) == (before > 0), "the white picture stands %.2f s" % flash)
		if before == 3:
			check(rival.global_position.distance_to(stood) > 1.5, "a full blast throws him %.1f m" % rival.global_position.distance_to(stood))
	await _frames(120)
	check(ki.shapes.is_empty() and ki._dark.is_empty(), "nothing of it is left behind (%d)" % ki.shapes.size())
	ds.tuning["rival_hp_mult"] = 1.0
	combat.reset_duel()

# A dash: he stays in the picture, the strokes run in the direction he takes and are gone within a quarter of a second.
func _dash() -> void:
	var t4: Node = studio.target_tier
	player.is_locked_on = false
	player.trigger_dash(Vector3.RIGHT)
	var seen: bool = true
	var drawn: bool = false
	var after: float = 0.0
	for _i in range(240):
		await physics_frame
		await process_frame
		if player.state == player.MoveState.DASH:
			seen = seen and player.visual_root.visible
			drawn = drawn or t4.strokes.visible
		elif t4.strokes.visible:
			after += 1.0 / 60.0
		elif drawn:
			break
	check(drawn and seen, "a dash is drawn over the picture and he stays visible in it")
	check(t4._dash_way.dot(Vector3.RIGHT) > 0.8, "the strokes run the way he goes")
	check(after <= 0.27 and not t4.strokes.visible, "they are gone %.2f s after it" % after)

# A heavy hit is drawn: two pictures of a twentieth of a second each, lines, dust that stays until the round ends. A light one gets nothing of it, the
# switch against flashing takes the pictures away and leaves the rest.
func _drawn_hit() -> void:
	var hit: Node = studio.target_tier.impact
	var mat: ShaderMaterial = studio.target_tier._scene
	await _frames(40)
	player.current_anim_clip = "hook_heavy"
	ds.tuning["trick_director"] = false # the drawing itself; whose turn it is belongs to hits_test.gd
	var before: int = hit.shown
	player.heavy_contact.emit(player.global_position + Vector3(0.0, 0.4, -1.0))
	var kinds: Array[int] = []
	var seconds: float = 0.0
	for _i in range(40):
		hit.tick(1.0 / 60.0, mat, studio.target_tier._finish, 2)
		if hit.drawing > 0:
			seconds += 1.0 / 60.0
			if not kinds.has(hit.drawing):
				kinds.append(hit.drawing)
	check(hit.shown == before + 1 and kinds == ([1, 2] as Array[int]) and seconds < 0.14, "a heavy hit stands as two drawings for %.2f s %s" % [seconds, str(kinds)])
	var pair: int = hit.shown
	hit.strike(player.global_position, 1.0)
	hit.strike(player.global_position, 1.0)
	check(hit.shown == pair + 1, "two blows at once are one drawing, never two within half a second")
	for _i in range(60):
		hit.tick(1.0 / 60.0, mat, studio.target_tier._finish, 2)
	var count: int = hit.shown
	player.current_anim_clip = "light_3"
	player.heavy_contact.emit(player.global_position)
	check(hit.shown == count and hit._lines_left > 0.05, "the third light blow gets lines and dust, no drawing")
	player.punch_fx.contact(player.global_position, false)
	check(hit.shown == count, "a jab gets nothing of it")
	ds.tuning["reduce_flash"] = true
	player.current_anim_clip = "hook_heavy"
	for _i in range(60):
		hit.tick(1.0 / 60.0, mat, studio.target_tier._finish, 2)
	player.heavy_contact.emit(player.global_position)
	hit.tick(1.0 / 60.0, mat, studio.target_tier._finish, 2)
	check(hit.shown == count and hit.drawing == 0 and hit.lines > 0.1 and hit.lines <= 0.5, "REDUCE FLASHING: no drawing, softer lines (%.2f)" % hit.lines)
	ds.tuning["reduce_flash"] = false
	for _i in range(300):
		hit.tick(1.0 / 60.0, mat, studio.target_tier._finish, 2)
	var lying: int = hit.stains.filter(func(s: Dictionary) -> bool: return (s["mi"] as Node3D).visible).size()
	check(lying >= 3 and hit.stains.size() <= hit.STAINS, "the dust of %d blows still lies there five seconds later" % lying)
	player.current_anim_clip = ""

# The throw must not cost the player: thrown, the rival neither answers mashing from the air nor steps aside into his next blow when the player misses.
func _thrown(rival: Node3D) -> void:
	combat.reset_duel()
	player.revive(Vector3(0.0, 1.0, 1.1))
	rival.global_position = Vector3(0.0, 1.0, -1.1)
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	await _frames(2)
	var s: Dictionary = combat.target_stats[rival]
	s["ai_state"] = combat.AIState.LAUNCHED
	s["state_timer"] = 0.75
	s["evade_cd"] = 0.0
	combat.ai_pending_punish = "HYPER_ARMOR_SWING"
	combat.ai_counter_glint_timer = 0.28
	player.current_anim_clip = "hook_heavy"
	var health: float = player.hp
	player.heavy_contact.emit(rival.global_position)
	player.hitstop_timer = 0.0
	await _frames(12)
	combat._on_player_whiff()
	await _frames(12)
	for k in range(4):
		combat._note_mashed_strike(Time.get_ticks_msec() + 100 * k)
	check(not combat.is_ai_counter_glinting(), "thrown, he reads no mashing")
	var state: int = int(s["ai_state"])
	check(is_equal_approx(player.hp, health) and state == combat.AIState.LAUNCHED and float(s["state_timer"]) > 0.45, "thrown, he strikes nobody and lies %.2f s longer (state %d)" % [float(s["state_timer"]), state])
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.reset_duel()
	await _frames(2)
	player.heavy_contact.emit(rival.global_position)
	await _frames(2)
	check(int(combat.target_stats[rival]["ai_state"]) != combat.AIState.LAUNCHED, "a training dummy is pushed, not thrown for ever: its clock stands still")
	combat.reset_duel()
	await _frames(2)

# What the filmed fight showed (tools/anime_fight.gd): the heavy throws him, he rises over a crouch, no dots, no bar across the feet, and the knock-out has the
# picture to itself before any card comes.
func _five() -> void:
	var rival: Node3D = combat.primary_rival()
	var s: Dictionary = combat.target_stats[rival]
	ds.tuning["rival_hp_mult"] = 40.0
	combat.ai_mode = combat.AIMode.STATIC_BAG
	var far: Array[float] = []
	for linked in [false, true]:
		combat.reset_duel()
		player.revive(Vector3(0.0, 1.0, 1.1))
		rival.global_position = Vector3(0.0, 1.0, -1.1)
		player.is_locked_on = true
		player.lock_target = rival
		await _frames(30)
		s = combat.target_stats[rival]
		player.pvp_rules = linked
		player.current_anim_clip = "hook_heavy"
		var from: Vector3 = rival.global_position
		s["vel"] = Vector3.ZERO
		player.heavy_contact.emit(rival.global_position)
		player.hitstop_timer = 0.0
		await _frames(60)
		far.append(rival.global_position.distance_to(from))
	player.pvp_rules = false
	check(far[0] > 2.5 and far[1] < 0.3, "a heavy throws the rival %.1f m, in a linked match the picture moves nobody (%.1f m)" % far)
	await _thrown(rival)
	s = combat.target_stats[rival]
	var model: Node3D = combat._rival_model_root(rival)
	var stood: Transform3D = model.transform
	s["drop_s"] = 0.0
	s["react_way"] = Vector3.FORWARD
	var lowest: float = 0.0
	var most: float = 0.0
	var tip_was: float = 0.0
	for _i in range(110):
		await process_frame
		var tip: float = rad_to_deg(model.basis.orthonormalized().y.angle_to(stood.basis.orthonormalized().y))
		if s.has("rise_s"):
			most = maxf(most, tip_was - tip)
			lowest = minf(lowest, model.position.y - stood.origin.y)
		tip_was = tip
	check(lowest < -0.2 and most < 9.0, "he gets up over a crouch (%.2f m lower), at most %.1f degrees a picture" % [lowest, most])
	check(not s.has("drop_s") and not s.has("rise_s") and model.position.distance_to(stood.origin) < 0.02, "and stands as he stood before")
	var fx: Node = root.find_child("A5Motes", true, false)
	check(fx != null and is_equal_approx(float((fx.material_override as ShaderMaterial).get_shader_parameter("flake")), 1.0), "what floats in the air is torn ash, no round dot")
	combat.magic.cancel()
	player.mana = player.max_mana
	await _frames(130)
	var hidden: float = studio.mana_shown
	player.mana = player.max_mana * 0.6
	await _frames(20)
	check(hidden < 0.05 and studio.mana_shown > 0.9, "the mana bar comes only when he spends some (%.1f, then %.1f)" % [hidden, studio.mana_shown])
	combat.reset_duel()
	await _frames(10)
	s = combat.target_stats[combat.primary_rival()]
	combat.apply_damage(combat.primary_rival(), 99999.0, 0.0, Vector3.FORWARD, true, "HEAVY")
	await _frames(3)
	var early: bool = studio.result_visible or player.posing_win()
	for _i in range(400):
		await process_frame
		if studio.result_visible:
			break
	check(combat.result_state == "VICTORY" and not early and studio.result_visible and player.ko_s >= 1.4, "the knock-out has the picture to itself for %.1f s, then the card comes" % player.ko_s)
	combat.reset_duel()
	ds.tuning["rival_hp_mult"] = 1.0
	player.revive(Vector3(0.0, 1.0, 5.0))
	player.current_anim_clip = ""
	await _frames(20)
	check(player.ko_s == 0.0, "a new round starts from the beginning")

# Cloth and hair: they hang on many joints, a blow throws them, they come to rest again, never inside a leg.
func _cloth() -> void:
	var cloth: SkeletonModifier3D = player.active_skeleton.get_node("TargetCloth")
	check(cloth.joints() >= 45, "coat, flap, belt ends and hair hang on %d joints" % cloth.joints())
	player.data_store.tuning["target_taunt_s"] = 0.0 # he only breathes: a rolled shoulder would move the coat on its own
	await _frames(150)
	var still: Array = _points(cloth)
	cloth.whip(Vector3(0.0, 0.0, 9.0))
	var most: float = 0.0
	var deepest: float = 9.0
	for i in range(150):
		await process_frame
		if i < 45:
			most = maxf(most, _apart(still, _points(cloth)))
		for c in cloth.chains:
			if bool(c.kind["legs"]):
				for k in range(1, c.cur.size()):
					for leg in cloth._legs:
						deepest = minf(deepest, c.cur[k].distance_to(Geometry3D.get_closest_point_to_segment(c.cur[k], leg[3], leg[4])) - float(leg[5]))
	var left: float = _apart(still, _points(cloth))
	player.data_store.tuning.erase("target_taunt_s")
	check(most > 0.15 and left < 0.12, "a blow throws the cloth %.2f m and it settles (%.2f m off)" % [most, left])
	check(deepest > -0.04, "no joint lies inside a leg (deepest %.3f m)" % deepest)

# The clumps of his hair: their tips give a little in a dash and under a blow, never like cloth, and stand again at once.
func _hair() -> void:
	var cloth: SkeletonModifier3D = player.active_skeleton.get_node("TargetCloth")
	var tops: Array = cloth.chains.filter(func(c: Object) -> bool: return player.active_skeleton.get_bone_name(c.bones[0]).begins_with("HairTop"))
	check(tops.size() == 4, "the crown of his hair hangs on %d chains" % tops.size())
	for what in ["dash", "blow"]:
		await _frames(60)
		if what == "dash":
			player.trigger_dash(Vector3.RIGHT)
		else:
			cloth.whip(Vector3(0.0, 0.0, 9.0))
		var most: float = 0.0
		var left: float = 0.0
		for i in range(80):
			await process_frame
			left = 0.0
			for c in tops:
				left = maxf(left, c.cur[c.cur.size() - 1].distance_to(c.spot[c.spot.size() - 1]))
			most = maxf(most, left)
		check(most > 0.01 and most < 0.10 and left < 0.01, "%s: the tips of his hair give %.1f cm and stand again (%.1f cm off)" % [what, most * 100.0, left * 100.0])

# On the way to a wall and at it: whatever is drawn on that wall between the lens and one of the two fighters is dissolved there.
func _uncovered(region: int) -> void:
	var wall: Node3D = studio.look_director.skyline
	var faces: PackedVector3Array = wall.mesh.get_faces()
	var ring: float = player.arena_radius()
	var rival: Node3D = combat.primary_rival()
	var hidden: int = 0
	var left: int = 0
	var worst: String = ""
	for k in range(24):
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(k) / 24.0 + 0.04)
		var along: Vector3 = out.cross(Vector3.UP)
		var near: Array[int] = []
		for f in range(0, faces.size(), 3):
			var mid: Vector3 = (faces[f] + faces[f + 1] + faces[f + 2]) / 3.0
			var flat := Vector3(mid.x, 0.0, mid.z)
			if minf(faces[f].y, minf(faces[f + 1].y, faces[f + 2].y)) < 6.0 and flat.length() < ring + 3.0 and (flat - out * ring).length() < 26.0:
				near.append(f)
		for row in [[0.8, 3.0], [0.8, -3.0], [3.0, 0.0]]:
			player.global_position = out * (ring - float(row[0])) + Vector3.UP
			rival.global_position = out * (ring - 0.9) + along * float(row[1]) + Vector3.UP if float(row[1]) != 0.0 else out * (ring - 9.0) + Vector3.UP
			player.velocity = Vector3.ZERO
			await _frames(9)
			var cam: Camera3D = player.get_viewport().get_camera_3d()
			_look4._uncover(wall)
			var mat := wall.material_override as ShaderMaterial
			var view: Vector2 = cam.get_viewport().get_visible_rect().size
			for who: Node3D in [player, rival]:
				for up in [-0.6, 0.1, 0.7]:
					var to: Vector3 = who.global_position + Vector3.UP * float(up)
					if not cam.is_position_in_frustum(to):
						continue
					var first: float = INF
					for f in near:
						var hit: Variant = Geometry3D.segment_intersects_triangle(cam.global_position, to, faces[f], faces[f + 1], faces[f + 2])
						if hit != null:
							first = maxf(first if first < INF else 0.0, -(cam.global_transform.affine_inverse() * (hit as Vector3)).z)
					if first > -(cam.global_transform.affine_inverse() * to).z - 0.12: # nothing, or the wall he touches
						continue
					hidden += 1
					var uv: Vector2 = cam.unproject_position(to) / view
					var gone: float = 0.0
					for key in ["cover_a", "cover_b"]:
						gone = maxf(gone, wall.gone_at(mat.get_shader_parameter(key), uv, first, view.x / view.y))
					if gone < 0.8:
						left += 1
						worst = "%s at %d, %.1f m before him" % ["player" if who == player else "rival", k * 15, -(cam.global_transform.affine_inverse() * to).z - first]
	check(left == 0, "arena %d: the drawn wall stands before a fighter in %d of 432 looks, dissolved in all but %d %s" % [region, hidden, left, worst])

func _points(cloth: SkeletonModifier3D) -> Array:
	var out: Array = []
	for c in cloth.chains:
		out.append(c.cur[c.cur.size() - 1])
	return out

func _apart(a: Array, b: Array) -> float:
	var far: float = 0.0
	for i in range(a.size()):
		far = maxf(far, (a[i] as Vector3).distance_to(b[i]))
	return far

func _main() -> void:
	await _frames(40)
	studio = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	ds = player.data_store
	ds.tuning["studio_me"] = 0.0 # his own clothes are looked at here; the studio bodies have studio/studio_test.gd
	ds.tuning["studio_rival"] = 0.0
	combat.ai_mode = combat.AIMode.STATIC_BAG
	for kv in [["fighter_model", 1.0], ["vrm_model", 1.0], ["auto_quality", false], ["ink_v2", false]]:
		ds.tuning[kv[0]] = kv[1]
	player.swap_custom_model("res://models/hero.glb")
	studio.travel_to_region(2)
	await _frames(20)
	for t in range(4):
		await _tier(t)
		check(not _bare().has(false) and not ds.tuning_bool("ink_v2"), "%s: nothing of the target look exists %s" % [ds.tier_label(t), str(_bare())])
	check(ds.detect_quality_tier() < 4 and TargetLook.wanted(ds) == false, "no device chooses it by itself")
	await _tier(4)
	var t4: Node = studio.target_tier
	_look4 = t4
	check(t4.on and t4.sheet != null and t4.layer != null and t4.layer.layer < 0 and _env().glow_enabled, "TARGET: both passes stand, the finish under the HUD, glow on")
	studio.travel_to_region(2)
	for i in range(40):
		await process_frame
	var life: Node3D = root.find_child("TargetLife", true, false)
	check(life != null and life.visible and life.parts.size() == 6 and life.triangles() < 9000, "TARGET: the Gothic Eclipse lives (%d kinds, %d triangles)" % [life.parts.size(), life.triangles()])
	player.note_heavy_contact(player.global_position)
	await process_frame
	check(life.stir > 0.8, "TARGET: a heavy blow stirs it (%.2f)" % life.stir)
	var scene_mat: ShaderMaterial = studio.target_tier._scene
	var stand: Array = scene_mat.get_shader_parameter("stand")
	check((scene_mat.get_shader_parameter("edge_col") as Color).a > 0.5 and (scene_mat.get_shader_parameter("pool_col") as Color).a > 0.5 and (stand[0] as Vector4).w > 0.5 and Vector2(stand[0].x - player.global_position.x, stand[0].z - player.global_position.z).length() < 0.5,
		"TARGET: a thin light on his outline and a lighter floor under him (tools/readable_still.py measures it)")
	var marked: int = 0
	var plates: int = 0
	for mi: MeshInstance3D in player.custom_model_root.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("vrm_slot") or String(mi.name).begins_with("Prop_"):
			plates += 1
			marked += 1 if (mi.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0 else 0
	check(plates > 0 and marked == plates and player.anime_mat.shader.code.contains("tg_wear"), "TARGET: every part of him carries the marks his metal needs (%d of %d; tools/roster/mark_metal.gd)" % [marked, plates])
	check(player.anime_mat.shader.code.contains("tg_rim") and player.anime_mat.shader.code.contains("ic2_shape") and ds.tuning_bool("ink_v2"), "TARGET: fighters have a key and a rim of their own, on Ink v2")
	check(str(player.active_model_path).contains("/target/Varkhen_B"), "TARGET: Varkhen wears his own model (%s)" % player.active_model_path)
	check(studio.look_director.skyline != null and studio.look_director.skyline.get_child_count() == 1, "TARGET: light falls through the arches")
	check(is_equal_approx(ds.tuning_get("cam_tpp_dist"), ds.tuning_get("target_cam_dist")) and ds.tuning_get("cam_tpp_dist") < 3.0, "TARGET: the camera stands closer")
	var strike: Animation = player.active_anim_player.get_animation("hook_heavy")
	var eyes: Dictionary = (player.custom_model_root.get_meta("vrm_fighter") as Dictionary)["eyes"]
	check(strike != null and strike.has_meta("contact") and eyes.has("own_head") and is_equal_approx(player.active_skeleton.get_bone_global_rest(player.active_skeleton.find_bone("HairTail_0")).origin.x, -0.0), "his head is a modelled one, his hair hangs on bones, he strikes with his own movement")
	await _frames(4)
	await _cloth()
	await _hair()
	await _dash()
	await _ki()
	await _drawn_hit()
	await _five()
	# Debris: many pieces, no body, they lie still, and a new round sweeps them away.
	var bodies: int = root.find_children("*", "CollisionObject3D", true, false).size()
	combat.duel_elapsed = 9.0
	await _frames(2)
	player.heavy_contact.emit(player.global_position + Vector3(0.0, 0.4, -2.0))
	check(t4.debris.live.size() >= 10 and root.find_children("*", "CollisionObject3D", true, false).size() == bodies, "a heavy blow breaks the floor into %d pieces, none of them a body" % t4.debris.live.size())
	var pushed: float = 0.0
	var gone_after: int = 0
	for i in range(60):
		await process_frame
		t4._feel(1.0 / 60.0)
		pushed = maxf(pushed, player.target_push)
		if player.target_push > 0.0:
			gone_after = i
	check(pushed > 1.0 and gone_after <= 18, "the camera pushes in and is back within 0.3 s (%.1f deg, %d frames)" % [pushed, gone_after])
	for _i in range(400):
		t4.debris._process(1.0 / 60.0)
	var still: bool = true
	var lowest: float = 9.0
	for p in t4.debris.live:
		still = still and p.settle >= 1.0
		lowest = minf(lowest, p.node.global_position.y)
	check(still and lowest > -0.3, "the pieces come to rest and stay (%d)" % t4.debris.live.size())
	for _i in range(20):
		t4.debris.burst(Vector3.ZERO, Vector3.FORWARD, 1.0)
	check(t4.debris.live.size() <= t4.debris.MAX_PIECES, "never more than %d of them" % t4.debris.MAX_PIECES)
	combat.reset_duel()
	await _frames(3)
	check(t4.debris.live.is_empty() and t4.impact.stains.all(func(s: Dictionary) -> bool: return not (s["mi"] as Node3D).visible), "a new round starts on a whole, clean floor")
	combat.combo_hits = 3
	combat.combo_timer = 1.0
	for _i in range(30):
		t4._feel(1.0 / 60.0)
	check(is_equal_approx(studio.self_modulate.a, ds.tuning_get("target_hud")), "the HUD steps back during a string")
	combat.combo_hits = 0
	for _i in range(60):
		t4._feel(1.0 / 60.0)
	check(is_equal_approx(studio.self_modulate.a, 1.0), "and comes back")
	player.hp = player.max_hp * 0.15
	var top: float = 0.0
	for _i in range(60):
		top = maxf(top, t4._heartbeat(1.0 / 60.0))
	player.hp = player.max_hp
	check(top > 0.4 and t4._heartbeat(0.1) == 0.0, "a heartbeat at low health, none when he is well")
	for arena in [[0, 1], [1, 2], [2, 0]]:
		studio.travel_to_region(arena[0])
		await _frames(12)
		await _uncovered(arena[0])
		check(t4._finish_now == arena[1] and studio.look_director.skyline.region == arena[0] and studio.look_director.skyline.get_child_count() == 1, "arena %d has a finish and light of its own (%d)" % [arena[0], t4._finish_now])
	await _tier(2)
	check(not _bare().has(false) and is_equal_approx(studio.self_modulate.a, 1.0) and not ds.tuning_bool("ink_v2"), "back on HIGH everything is as it was %s" % str(_bare()))
	for path in ["user://dev_profile.json", "user://dev_profile.json.bak"]:
		if _files.has(path):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_files[path])
			f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("TARGET_TEST_PASS" if fails == 0 else "TARGET_TEST_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
