extends SceneTree

# Solves a fighter's own key drawings on his own skeleton and writes them as an animation library.
#   godot --headless --path . -s res://tools/bake_moves.gd -- [check]
# Source: varkhen_moves.gd (poses) + pose_solver.gd. Result: models/moves/target_varkhen.res. Every clip carries what the game needs to know as metadata:
# contact, hold, in, feet, face, speed, limb, hands. Prints each drawing that breaks a limit; "check" writes nothing.
# First person: every clip gets a <name>_fpp sister, the same drawings with a quiet trunk and the hands brought before the eyes.
const Moves := preload("res://varkhen_moves.gd")
const Blasts := preload("res://varkhen_blasts.gd")
const Blades := preload("res://varkhen_blades.gd")
const Signs := preload("res://varkhen_signs.gd")
const Solver := preload("res://pose_solver.gd")
const MODEL: String = "res://models/vrm/target/Varkhen_B.fighter.scn"
const OUT: String = "res://models/moves/target_varkhen.res"
const FPS: float = 24.0

func _init() -> void:
	_main.call_deferred()

func _main() -> void:
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	root.add_child(model)
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for c in skel.get_children():
		if c is SkeletonModifier3D:
			(c as SkeletonModifier3D).active = false
	var ap: AnimationPlayer = model.get_node("AnimationPlayer")
	var skel_path: String = str(ap.get_node(ap.root_node).get_path_to(skel))
	var solver := Solver.new()
	solver.setup(skel)
	var lib := AnimationLibrary.new()
	var clips: Dictionary = Moves.clips()
	clips.merge(Blasts.clips())
	clips.merge(Blades.clips())
	clips.merge(Signs.clips())
	var wrong: int = 0
	var drawings: int = 0
	for name in clips:
		for eyes in [false, true]:
			var clip: Dictionary = clips[name]
			var keys: Array = clip.get("eyes", clip["keys"]) if eyes else clip["keys"] # "eyes" = drawings of its own for first person
			var last: int = int(keys[keys.size() - 1][0])
			var anim := Animation.new()
			anim.length = float(last) / FPS
			anim.loop_mode = Animation.LOOP_LINEAR if bool(clip.get("loop", false)) and not clip.has("loop_from") else Animation.LOOP_NONE
			anim.step = 1.0 / FPS
			var turn: Dictionary = {}
			for b in solver.driven:
				turn[b] = anim.add_track(Animation.TYPE_ROTATION_3D)
				anim.track_set_path(turn[b], NodePath("%s:%s" % [skel_path, skel.get_bone_name(b)]))
			var hips: int = skel.find_bone("Hips")
			var shift: Dictionary = {}
			for b in [hips] + Array(solver.stretched):
				shift[b] = anim.add_track(Animation.TYPE_POSITION_3D)
				anim.track_set_path(shift[b], NodePath("%s:%s" % [skel_path, skel.get_bone_name(b)]))
			for i in range(last + 1):
				var pose: Dictionary = Solver.pose_at(keys, float(i))
				if eyes and clip.has("eyes_own"):
					pose = _still_trunk(pose)
				elif eyes:
					if clip.has("eyes_down"): # hands that would stand above the picture
						pose = pose.duplicate()
						for hand: String in ["al", "ar"]:
							pose[hand] = (pose[hand] as Vector3) - Vector3(0.0, 0.0, float(clip["eyes_down"]))
					pose = _beside(_for_eyes(pose)) if String(name) == "parry" else _for_eyes(pose) if clip.has("limb") or String(name) in OWN_ARMS or String(name).begins_with("ki_") or String(name).begins_with("sign_") or String(name).begins_with("cast") else _at_the_sides(pose, String(name))
				var bad: Array = solver.apply(pose)
				drawings += 1
				if not eyes:
					for f in bad:
						wrong += 1
						print("LIMIT %s @%d %s %.1f (by %.1f)" % [name, i, f["what"], f["is"], f["by"]])
				var t: float = float(i) / FPS
				for b in turn:
					anim.rotation_track_insert_key(turn[b], t, skel.get_bone_pose_rotation(b))
				for b in shift:
					anim.position_track_insert_key(shift[b], t, skel.get_bone_pose_position(b))
			for key in clip:
				if key != "keys" and key != "eyes" and key != "eyes_limb" and key != "eyes_own":
					anim.set_meta(key, clip["eyes_limb"] if key == "limb" and eyes and clip.has("eyes_limb") else clip[key])
			lib.add_animation(name + ("_fpp" if eyes else ""), anim)
	var rest: Dictionary = {} # for the others who borrow it (borrowed_moves.gd)
	for b in solver.driven:
		rest[skel.get_bone_name(b)] = [skel.get_bone_rest(b), skel.get_bone_global_rest(b)]
	lib.set_meta("rest", rest)
	print("MOVES %d clips, %d drawings, %d limits broken" % [lib.get_animation_list().size(), drawings, wrong])
	if not OS.get_cmdline_user_args().has("check"):
		var err: int = ResourceSaver.save(lib, OUT, ResourceSaver.FLAG_COMPRESS)
		print("BAKED %s %s %d bytes" % [OUT, error_string(err), FileAccess.get_file_as_bytes(OUT).size()])
	model.free()
	quit(0 if wrong == 0 else 1)

# Whole arms before the lens only while he does something with them. Else the hands rest low at both sides, where they hide nobody; a guard is held
# a little higher, the rival between the fists. What the clip does with the hands is still felt, a third of it.
const OWN_ARMS: Array = ["parry", "riposte", "cleave", "slam", "feint", "cast", "awaken", "win", "seize", "got_him", "pushed_off", "has_him", "knee_him", "throw_side", "throw_side_b", "throw_down", "throw_up", "caught", "break_free"]

func _at_the_sides(pose: Dictionary, name: String) -> Dictionary:
	var out: Dictionary = _for_eyes(pose)
	var calm: Dictionary = Moves.stance()
	var guard: bool = name.begins_with("guard")
	for s in ["l", "r"]:
		var way: float = 1.0 if s == "l" else -1.0
		var rest := Vector3(way * 0.40, 0.66, -0.20) if guard else Vector3(way * 0.50, 0.64, -0.44)
		if name.begins_with("w_"): # blades stand up at both edges of the picture
			rest = Vector3(way * 0.76, 0.52, -0.42)
		var own: Vector3 = (pose.get("a" + s, calm["a" + s]) as Vector3) - (calm["a" + s] as Vector3)
		out["a" + s] = (rest + own * (0.12 if guard or name.begins_with("w_") or name in ["fly", "down", "getup"] or name.begins_with("flung") or name.begins_with("thrown") or name == "seized" else 0.30)).limit_length(1.0)
		out["e" + s] = Vector3(way * 0.8, -0.3, -0.8)
		out["p" + s] = Vector3(-way, 0.0, -0.2)
		if name.begins_with("w_"):
			out["e" + s] = Vector3(way * 0.15, -0.6, -0.8)
			out["p" + s] = Vector3(-way * 0.75, 0.0, 0.65)
	return out

# Drawings made for the lens ("eyes" with "eyes_own"): the hands are where they are drawn, the trunk hardly moves.
func _still_trunk(pose: Dictionary) -> Dictionary:
	var out: Dictionary = pose.duplicate()
	out["hips"] = Vector3(0.0, 0.02, -0.14)
	out["pelvis"] = Vector3(6.0, 0.0, 0.0)
	out["chest"] = Vector3(4.0, 0.0, 0.0)
	out["look"] = Vector3.ZERO
	return out

# Out of the middle: the arm that knocks a blow away must not hide who struck.
func _beside(pose: Dictionary) -> Dictionary:
	var hand: Vector3 = pose["al"]
	pose["al"] = Vector3(hand.x + 0.42, hand.y - 0.05, hand.z - 0.16).limit_length(1.0)
	return pose

# The lens sits in his head: the trunk stays under it, and the hands come up into the picture.
func _for_eyes(pose: Dictionary) -> Dictionary:
	var out: Dictionary = pose.duplicate()
	var hips: Vector3 = out.get("hips", Solver.BASE["hips"])
	var pelvis: Vector3 = out.get("pelvis", Vector3.ZERO)
	var chest: Vector3 = out.get("chest", Solver.BASE["chest"])
	out["hips"] = Vector3(hips.x * 0.3, clampf(hips.y * 0.25, -0.05, 0.08), hips.z * 0.6)
	out["pelvis"] = Vector3(clampf(pelvis.x, -10.0, 14.0), pelvis.y * 0.2, pelvis.z * 0.5)
	out["chest"] = Vector3(clampf(chest.x, -8.0, 10.0), chest.y * 0.2, chest.z * 0.6)
	out["look"] = Vector3.ZERO
	out["roll"] = 0.0 # nobody turns his eyes over
	# The chest turns less, so what was ahead of him is turned back by the difference; low hands are lifted, all of them pushed ahead.
	var less: float = deg_to_rad(pelvis.z * 0.5 + chest.z * 0.4)
	for s in ["l", "r"]:
		var hand: Vector3 = out.get("a" + s, Solver.BASE["a" + s])
		hand = hand.rotated(Vector3(0.0, 0.0, 1.0), less)
		hand.z += 0.16 if hand.z > -0.3 else 0.16 + (-0.3 - hand.z) * 0.6
		hand.y = maxf(hand.y + 0.06, 0.24)
		out["a" + s] = hand.limit_length(1.0)
		out["e" + s] = (out.get("e" + s, Solver.BASE["e" + s]) as Vector3).rotated(Vector3(0.0, 0.0, 1.0), less) + Vector3(0.0, 0.0, -0.4)
	if out.has("orb"): # what he holds comes up to where he can see round it
		var orb: Vector4 = out["orb"]
		out["orb"] = Vector4(orb.x, maxf(orb.y, 0.80), orb.z + 0.34, orb.w)
	return out
