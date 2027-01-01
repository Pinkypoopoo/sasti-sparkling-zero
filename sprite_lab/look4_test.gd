extends SceneTree

# The switch "look4" in the running game, without pictures (about 20 s):
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --fixed-fps 60 -s res://sprite_lab/look4_test.gd
# Off by default; on, both fighters are dressed, through his own eyes he has the plain build, drawn blades wear the same clothes, the clips have no frozen
# holds; off again every mesh, material, shader and key is the very same as before.
const Gear := preload("res://sprite_lab/gear.gd")
var fails: int = 0
var player: Node3D = null
var combat: Node = null
var rival: Node3D = null
var tune: Dictionary = {}

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _until(what: Callable, most: int = 400) -> bool:
	var from: int = Time.get_ticks_msec() # clothes are sewn beside the game: on a busy machine that takes longer than the pictures of a headless run
	var i: int = 0
	while i < most or Time.get_ticks_msec() - from < 25000:
		if what.call():
			return true
		i += 1
		await process_frame
	return false

# Everything the look could leave behind: meshes, materials, shaders, their text, the shoulder joints, the light.
func _state(model: Node) -> Dictionary:
	var out: Dictionary = {}
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		out[str(mi.name)] = mi.mesh.get_instance_id()
		for s in range(mi.get_surface_override_material_count()):
			var m: Material = mi.get_surface_override_material(s)
			var row: Array = []
			while m != null:
				row.append(m.get_instance_id())
				if m is ShaderMaterial:
					row.append([(m as ShaderMaterial).shader.get_instance_id(), (m as ShaderMaterial).shader.code.hash()])
				m = m.next_pass
			out["%s/%d" % [mi.name, s]] = row
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	out["joint"] = skel.get_bone_pose_position(skel.find_bone("Arm_L")).snappedf(0.0001)
	out["angles"] = skel.has_node("FaceAngles")
	return out

func _keys() -> int:
	var h: int = 0
	var lib: AnimationLibrary = player.active_anim_player.get_animation_library("")
	for clip in lib.get_animation_list():
		var a: Animation = lib.get_animation(clip)
		for t in range(a.get_track_count()):
			for k in range(a.track_get_key_count(t)):
				h = hash([h, a.track_get_key_value(t, k)])
	return h

func _differs(a: Dictionary, b: Dictionary) -> Array:
	return b.keys().filter(func(k: String) -> bool: return a.get(k) != b[k])

# Muscles, torn clothes, cuts that close (flesh.gd).
func _body(look: Node, his: Node3D) -> void:
	var one: Dictionary = look.worn[his.get_instance_id()]
	var body: RefCounted = one["flesh"]
	var gore: RefCounted = player.fight_director.gore
	var skel: Skeleton3D = his.find_children("*", "Skeleton3D", true, false)[0]
	var least: float = 9.0
	var most: float = 0.0
	player.active_anim_player.play("heavy")
	player.current_anim_clip = "heavy"
	player.slash_anim_lock = 2.0
	for i in range(50):
		await _frames(1)
		for k in range(4):
			least = minf(least, body.flex[k])
			most = maxf(most, body.flex[k])
	check(most > 0.6 and least < 0.35 and most <= 1.25, "in a heavy blow his muscles swell and loosen (%.2f to %.2f)" % [least, most])
	player.slash_anim_lock = 0.0
	var cloth: ShaderMaterial = one["gear"].flesh()[0]
	check(body.torn == 0.0 and float(cloth.get_shader_parameter("torn")) == 0.0, "his clothes are whole at the start")
	var hp: float = player.hp
	player.hp = player.max_hp * 0.4
	await _frames(3)
	var torn: float = body.torn
	player.hp = player.max_hp * 0.6
	await _frames(3)
	check(torn == 0.75 and body.torn == 0.75 and float(cloth.get_shader_parameter("torn")) == 0.75, "at 40 % health they are torn, and they do not grow together while he fights")
	tune["gore"] = 0.0
	await _frames(3)
	check(body.torn == 0.0, "gore CLEAN: nothing is torn")
	tune["gore"] = 0.35
	gore.struck(his, skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Arm_L")).origin, true)
	await _frames(3)
	check(int(cloth.get_shader_parameter("wounds")) == 1 and (cloth.get_shader_parameter("tg_blood") as Color).a == 0.0, "gore INK: a heavy blow cuts his clothes, without blood")
	body._age[0] = 0.99
	await _until(func() -> bool: return (cloth.get_shader_parameter("closed") as PackedFloat32Array)[0] == 1.0, 60)
	check((cloth.get_shader_parameter("closed") as PackedFloat32Array)[0] == 1.0, "with time the cut is a scar")
	player.hp = hp
	gore.wipe()
	await _frames(3)
	check(int(cloth.get_shader_parameter("wounds")) == 0 and body.torn == 0.0, "the next round: whole again")

func _main() -> void:
	await _frames(20)
	var studio: Node = root.find_child("DevStudio", true, false)
	player = studio.player
	combat = studio.combat
	tune = player.data_store.tuning
	tune["studio_me"] = 0.0 # his own clothes are looked at here; the studio bodies have studio/studio_test.gd
	tune["studio_rival"] = 0.0
	for kv: Array in [["fighter_model", 1.0], ["vrm_model", 1.0], ["vrm_rival_model", 1.0], ["ink_v2", true], ["auto_quality", false], ["quality_tier", 4.0], ["cam_view_lock", 1.0], ["perf_auto_bench", false], ["teach_seen", true]]:
		tune[kv[0]] = kv[1]
	player.apply_quality_tier()
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.seat_rival_slot(-1)
	await _frames(60)
	rival = combat.primary_rival()
	player.is_locked_on = true
	player.lock_target = rival
	var look: Node = player.get_node_or_null("Look4")
	check(look != null, "the game carries the switch")
	check(look != null and not player.data_store.tuning_bool("look4", false) and look.worn.is_empty(), "off by default, nobody is dressed")
	var land := Node.new()
	land.name = "DrownedNave"
	player.get_parent().add_child(land)
	check(look != null and look.on(), "in the living drawn map it is on by itself")
	land.free()
	check(look != null and not look.on(), "and only there")
	if look == null:
		quit(1)
		return
	var his: Node3D = player.custom_model_root
	var foe: Node3D = rival.get_node("BossVeilModel")
	var before: Array = [_state(his), _state(foe), _keys()]
	tune["look4"] = true
	check(await _until(func() -> bool: return look.worn.size() == 2), "on: both fighters are dressed")
	await _frames(20)
	check(his.find_children("*", "Skeleton3D", true, false)[0].has_node("FaceAngles") and foe.find_children("*", "Skeleton3D", true, false)[0].has_node("FaceAngles"), "both faces follow the lens")
	var skel: Skeleton3D = his.find_children("*", "Skeleton3D", true, false)[0]
	check(skel.has_node("LooseLocks") and skel.has_node("MoveShapes") and skel.has_node("MoveSmear"), "loose hair, bigger fist and smear are ready")
	var hair: MeshInstance3D = skel.get_node("LooseLocks")
	var head_mat: ShaderMaterial = look.worn[his.get_instance_id()]["gear"].head_mats[0]
	check(hair._rows == hair.TUFTS and float(head_mat.get_shader_parameter("cap_on")) == 1.0, "all his hair is drawn in %d tufts, the solid hair is only the ground" % hair._rows.size())
	tune["look4_tufts"] = 0.0
	await _frames(4)
	check(hair._rows == hair.LOCKS and float(head_mat.get_shader_parameter("cap_on")) == 0.0, "slider look4_tufts 0: solid hair with loose locks")
	tune["look4_tufts"] = 1.0
	var tails: MeshInstance3D = skel.get_node("CoatTails")
	var plain: Transform3D = skel.get_bone_global_pose(skel.find_bone("Head"))
	check(not tails.visible, "standing he wears his plain coat")
	player.active_anim_player.play("heavy")
	player.current_anim_clip = "heavy"
	player.slash_anim_lock = 1.0
	await _frames(8)
	check(tails.visible, "a heavy blow: the coat with the long tails")
	player.slash_anim_lock = 0.0
	check(await _until(func() -> bool: return not tails.visible), "and the plain one again")
	check(skel.get_bone_global_pose(skel.find_bone("Head")).basis.get_scale().is_equal_approx(plain.basis.get_scale()), "outside of the drawing his head is as big as ever")
	await _body(look, his)
	var hand: int = skel.find_bone("Hand_R")
	var reach: Array = []
	for much in [0.0, 1.0]: # the same punch without and with the bigger fist
		tune["look4_shapes"] = much
		await _frames(40)
		player.active_anim_player.play("light_1")
		player.current_anim_clip = "light_1"
		player.slash_anim_lock = 1.0
		var big: float = 1.0
		for i in range(24):
			await _frames(1)
			big = maxf(big, skel.get_bone_pose_scale(skel.find_bone(str(player.active_anim_player.get_animation("light_1").get_meta("limb")))).x)
		reach.append(big)
	check(is_equal_approx(reach[0], 1.0) and skel.get_bone_pose_scale(hand).is_equal_approx(Vector3.ONE), "the skeleton the fight measures with stays as it is")
	check(_keys() != before[2] and look.timing.changed.size() >= 30, "%d clips move where they stood still" % look.timing.changed.size())
	var row: Callable = studio.menu.act.bind("set_motion") # Settings, MOTION: one tap
	row.call()
	await _frames(20)
	check(tune["motion_fps"] == 24.0 and look.worn[his.get_instance_id()]["card"].step == 15.0 and _keys() == before[2], "MOTION HELD: 24 drawings a second, the drawing is held, clips stand as drawn")
	row.call()
	await _frames(20)
	check(tune["motion_fps"] == 60.0 and look.worn[his.get_instance_id()]["card"].step == 0.0 and _keys() != before[2], "MOTION SMOOTH: back again")
	var same: RefCounted = look.worn[his.get_instance_id()]["gear"]
	await _frames(60)
	check(look.worn[his.get_instance_id()]["gear"] == same, "he is dressed once, not again and again")
	if player.WeaponMode.offered(player):
		player.toggle_weapon()
		await _until(func() -> bool: return player.weapon_armed(), 120)
		await _frames(30)
		var bare: Array = []
		for n in his.find_children("Prop_*", "MeshInstance3D", true, false):
			var m: ShaderMaterial = (n as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
			if m == null or not m.shader.code.contains("own_hair"):
				bare.append(n.name)
		check(player.weapon_armed() and bare.is_empty(), "drawn blades wear the same look %s" % str(bare))
		player.toggle_weapon()
		await _until(func() -> bool: return not player.weapon_armed(), 120)
	tune["cam_view_lock"] = 2.0
	check(await _until(func() -> bool: return look.worn.has(his.get_instance_id()) and look.worn[his.get_instance_id()]["own_eyes"]), "first person: his own eyes see the plain build")
	check(player.fpp_lens_active() and look.worn[his.get_instance_id()]["gear"].hero == 0.0, "no hero shoulders at the lens")
	tune["cam_view_lock"] = 1.0
	var far: float = 0.0 # how far the lens is from his head in a picture that still cuts his body open for his own eyes
	var skin: MeshInstance3D = his.find_children("*", "MeshInstance3D", true, false)[0]
	for i in range(50):
		await _frames(1)
		var cut: Variant = skin.get_instance_shader_parameter("fpp_near")
		if cut != null and float(cut) != 0.0:
			far = maxf(far, player.camera.global_position.distance_to(player.camera_pivot.global_position))
	check(far < 0.9, "no picture shows a face and blades without a body (cut open up to %.2f m from the lens)" % far)
	check(await _until(func() -> bool: return look.worn.has(his.get_instance_id()) and not look.worn[his.get_instance_id()]["own_eyes"]), "back outside: the hero again")
	await _frames(20)
	tune["look4"] = false
	await _frames(30)
	check(look.worn.is_empty(), "off again")
	var left: Array = _differs(before[0], _state(his)).filter(func(k: String) -> bool: return not k.begins_with("Prop_") and not k.begins_with("TargetSmear"))
	check(left.is_empty(), "nothing is left on him %s" % str(left))
	left = _differs(before[1], _state(foe))
	check(left.is_empty(), "nothing is left on the rival %s" % str(left))
	for n in his.find_children("*", "MeshInstance3D", true, false):
		for s in range((n as MeshInstance3D).get_surface_override_material_count()):
			var m: ShaderMaterial = (n as MeshInstance3D).get_surface_override_material(s) as ShaderMaterial
			if m != null and m.shader.code.contains("rubber_at"):
				check(false, "%s still wears it" % n.name)
	check(_keys() == before[2], "every drawing of every clip is as it was")
	tune["look4"] = true
	await _until(func() -> bool: return look.worn.size() == 2)
	combat.seat_rival_slot(3)
	await _frames(30)
	check(await _until(func() -> bool: return look.worn.size() == 2), "another fighter without a TARGET model gets the drawn light as well")
	tune["quality_tier"] = 2.0
	player.apply_quality_tier()
	await _frames(30)
	check(look.worn.is_empty(), "below TARGET nobody wears it")
	print("LOOK4_TEST_%s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	quit(0 if fails == 0 else 1)
