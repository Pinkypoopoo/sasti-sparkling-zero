extends RefCounted

# The other fighters on the TARGET tier (switch "moves_for_all"): Varkhen's drawn movement (models/moves/target_varkhen.res) laid over their own bodies, so
# they step, fake, grab, throw, fall, get up and fight in the air like him. What makes each of them himself stays his own (data/roster/<id>.json "moves"):
# how he stands, how he guards, his string of three, his heavy blow, his cleave, how he wakes and how he wins.
# A pose is carried over as the turn of each bone against its own rest, the way of the hips by the length of the legs.
const LIB: String = "res://models/moves/target_varkhen.res"
const ContactSync := preload("res://contact_sync.gd")
const OWN: Dictionary = {"idle": "fist_idle", "guard": "guard_sway", "light_1": "jab_l", "light_2": "cross_r", "light_3": "light_3", "heavy": "hook_heavy", "cleave": "cleave_arc", "awaken": "awaken_roar", "win": "win_pose"} # drawn name: his own clip
const PLANTED: Array[String] = ["idle", "guard"]
static var _tables: Dictionary = {}

static func wanted(player: Node, meta: Dictionary) -> bool:
	var ds: Node = player.data_store
	var id: String = str(meta.get("roster", ""))
	return ds != null and id != "" and not id.begins_with("target/") and ds.quality_tier_index() == ds.TARGET_TIER and ds.tuning_bool("moves_for_all", true)

# `lib` = the shared clips and his own, already on his skeleton. names = the game's names for the drawn clips (VrmFighter.LIBRARY_NAMES).
static func lay(lib: AnimationLibrary, skel: Skeleton3D, skel_path: String, moves: Dictionary, names: Dictionary) -> void:
	var drawn: AnimationLibrary = load(LIB) as AnimationLibrary
	var rest: Dictionary = drawn.get_meta("rest", {})
	var bones: Dictionary = _bones(rest, skel)
	var own: Dictionary = moves.get("clips", {})
	for clip in drawn.get_animation_list():
		var word: String = str(clip)
		if word.begins_with("w_"): # blades of their own are still to be drawn
			continue
		var anim: Animation = null
		var his: String = str(OWN.get(word, ""))
		if his != "" and own.has(his) and lib.has_animation(his):
			anim = lib.get_animation(his)
			_tell(anim, word, his, own[his])
		else:
			anim = _carry(drawn.get_animation(clip), skel, skel_path, bones)
		_put(lib, word, anim)
	for game in names: # the names the game asks for
		for end in ["", "_fpp"]:
			if lib.has_animation(str(names[game]) + end) and not (own.has(game) and OWN.values().has(game) and lib.has_animation(game + end)):
				_put(lib, game + end, lib.get_animation(str(names[game]) + end))

	# Through his own eyes there are only two arms: those are drawn for that view, his own clip without a trunk would strike short of the rival.
	for word: String in OWN:
		var seen: String = word + "_fpp"
		if own.has(OWN[word]) and lib.has_animation(seen) and lib.get_animation(seen).has_meta("in"):
			_put(lib, OWN[word] + "_fpp", lib.get_animation(seen))

static func _put(lib: AnimationLibrary, clip: String, anim: Animation) -> void:
	if lib.has_animation(clip):
		if lib.get_animation(clip) == anim:
			return
		lib.remove_animation(clip)
	lib.add_animation(clip, anim)

# What the drawn body has to know about a clip of his own.
static func _tell(anim: Animation, word: String, his: String, entry: Dictionary) -> void:
	anim.set_meta("hold", entry.get("hold", 2))
	anim.set_meta("in", 0.10 if word in PLANTED else 0.05)
	anim.set_meta("feet", 1.0 if word in PLANTED else 0.0)
	if entry.has("limb"):
		anim.set_meta("limb", entry["limb"])
		anim.set_meta("contact", ContactSync.contact_of(his, false, entry) * 24.0)

# bone name -> [turn into his frame (left, right), his resting turn, his resting place, how much longer]
static func _bones(rest: Dictionary, skel: Skeleton3D) -> Dictionary:
	var out: Dictionary = {}
	for bone: String in rest:
		var b: int = skel.find_bone(bone)
		if b < 0:
			continue
		var from: Transform3D = rest[bone][0]
		var from_all: Transform3D = rest[bone][1]
		var to: Transform3D = skel.get_bone_rest(b)
		var to_all: Transform3D = skel.get_bone_global_rest(b)
		var over: Quaternion = to_all.basis.get_rotation_quaternion().inverse() * from_all.basis.get_rotation_quaternion()
		var above: int = skel.get_bone_parent(b)
		var up: Quaternion = (skel.get_bone_global_rest(above).basis.get_rotation_quaternion().inverse() if above >= 0 else Quaternion.IDENTITY) * (from_all.basis.get_rotation_quaternion() * from.basis.get_rotation_quaternion().inverse())
		out[bone] = {"turn": over, "back": over.inverse(), "from": from.basis.get_rotation_quaternion().inverse(), "to": to.basis.get_rotation_quaternion(), "at": to.origin, "was": from.origin, "up": up,
			"long": to_all.origin.y / maxf(0.01, from_all.origin.y) if bone == "Hips" else to.origin.length() / maxf(0.001, from.origin.length())}
	return out

static func _carry(src: Animation, _skel: Skeleton3D, skel_path: String, bones: Dictionary) -> Animation:
	var out := Animation.new()
	out.length = src.length
	out.loop_mode = src.loop_mode
	out.step = src.step
	for key in src.get_meta_list():
		if key != "reach": # his arms are not Varkhen's: measured anew
			out.set_meta(key, src.get_meta(key))
	for t in range(src.get_track_count()):
		var bone: String = src.track_get_path(t).get_subname(0)
		if not bones.has(bone):
			continue
		var e: Dictionary = bones[bone]
		var type: int = src.track_get_type(t)
		var to: int = out.add_track(type)
		out.track_set_path(to, NodePath("%s:%s" % [skel_path, bone]))
		out.track_set_interpolation_type(to, src.track_get_interpolation_type(t))
		var turn: Quaternion = e["turn"]
		var back: Quaternion = e["back"]
		var from: Quaternion = e["from"]
		var rests: Quaternion = e["to"]
		for k in range(src.track_get_key_count(t)):
			var at: float = src.track_get_key_time(t, k)
			if type == Animation.TYPE_ROTATION_3D:
				out.rotation_track_insert_key(to, at, (rests * (turn * (from * (src.track_get_key_value(t, k) as Quaternion)) * back)).normalized())
			elif bone == "Hips":
				out.position_track_insert_key(to, at, (e["at"] as Vector3) + (e["up"] as Quaternion) * ((src.track_get_key_value(t, k) as Vector3) - (e["was"] as Vector3)) * float(e["long"]))
			else:
				out.position_track_insert_key(to, at, (e["at"] as Vector3) * ((src.track_get_key_value(t, k) as Vector3).length() / maxf(0.001, (e["was"] as Vector3).length())))
	return out

# The "moves" table the game reads: his own string and heavy blow, the drawn library for all the rest.
static func table(id: String, moves: Dictionary, drawn: Dictionary) -> Dictionary:
	if not _tables.has(id):
		var clips: Dictionary = (drawn["clips"] as Dictionary).duplicate()
		var own: Dictionary = moves.get("clips", {})
		for word: String in OWN:
			var his: String = OWN[word]
			if own.has(his):
				var e: Dictionary = (own[his] as Dictionary).duplicate()
				e.merge({"overlay": 0.0, "authored": true}, true)
				if e.has("limb") and not e.has("contact"):
					e["contact"] = ContactSync.contact_of(his)
				clips[word] = e
				clips[his] = e
		_tables[id] = {"tap": moves.get("tap", drawn["tap"]), "heavy": moves.get("heavy", drawn["heavy"]), "clips": clips}
	return _tables[id]
