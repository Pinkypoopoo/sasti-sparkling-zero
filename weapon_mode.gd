extends Node

# Weapon mode, for any fighter whose stats carry a "weapon" block (data/fighter_stats.json) and whose model wears the piece: he draws it, fights with
# other numbers and other clips ("w_" + the usual name), and puts it back. One node per model, a child of its skeleton.
#   rules   toggle / tick: when he may, and the moment the weapon counts (the drawing on which the hands close on it, clip meta "grab")
#   picture the worn piece is taken apart once: the harness stays on the back, each blade goes from there into a hand and back
# In a linked match drawing and sheathing are numbered moves (FighterStats.Move.DRAW / SHEATH), so the other phone counts the same numbers.
const FighterStats := preload("res://fighter_stats.gd")
const NODE: String = "WeaponMode"

var armed: bool = false
var held: float = 0.0           # 0 on the back .. 1 in the hands
var blades: Array[Dictionary] = []
var grown: float = 1.25          # in the hands a little larger than on the back
var tilt: float = 52.0          # degrees between the forearm's square and the blade: 0 = straight up out of the fist, 90 = along the arm
var _skel: Skeleton3D = null
var _worn: MeshInstance3D = null
var _whole: Mesh = null
var _t: float = -1.0            # seconds into drawing or sheathing, -1 = neither
var _to: bool = false
var _switch_s: float = 0.2
var _all_s: float = 0.5

static func of(model: Node, build: bool = false) -> Node:
	if model == null or not is_instance_valid(model):
		return null
	var skels: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return null
	var have: Node = skels[0].get_node_or_null(NODE)
	if have != null or not build:
		return have
	var made: Node = (load("res://weapon_mode.gd") as GDScript).new()
	made.name = NODE
	skels[0].add_child(made)
	if not made._take_apart(skels[0]):
		made.free()
		return null
	return made

# --- the rules (the player's own fighter) ---------------------------------------------------------------------------------------------

static func offered(p: Node) -> bool:
	return p != null and p.stats.has("weapon") and p.has_own_library() and p.active_anim_player.has_animation("w_draw")

func busy() -> bool:
	return _t >= 0.0

func toggle(p: Node) -> bool:
	if busy() or p.is_defeated or p.is_wall_running or p.slash_anim_lock > 0.0 or not (p.state in [p.MoveState.GROUND, p.MoveState.AIR, p.MoveState.GUARD]):
		return false
	if p.combat != null and (p.combat.strike_pending() or (p.combat.magic != null and p.combat.magic.charging())):
		return false
	_to = not armed
	var clip: String = "w_draw" if _to else "w_sheath"
	var anim: Animation = p.active_anim_player.get_animation(clip)
	_switch_s = float(anim.get_meta("grab", 4)) / 24.0
	_all_s = anim.length
	_t = 0.0
	p.play_combat_clip(clip, "", _all_s)
	if p.dash_vfx != null:
		p.dash_vfx.play_sfx("guard")
	return true

func tick(p: Node, delta: float) -> void:
	grown = p.tune_f("weapon_size", 1.25)
	tilt = p.tune_f("weapon_tilt", 52.0)
	if _t < 0.0:
		return
	_t += delta
	if p.state == p.MoveState.HITSTUN or p.is_defeated: # struck in the middle of it: what his hands had not closed on stays where it was
		_t = -1.0
		return
	if armed != _to and _t >= _switch_s:
		arm(p, _to)
		p.vibrate("light")
	if _t >= _all_s:
		_t = -1.0

func arm(p: Node, on: bool) -> void:
	show_armed(on)
	p.refresh_stats()
	if p.combat != null:
		p.combat.blow_landed.emit(FighterStats.Move.DRAW if on else FighterStats.Move.SHEATH)

# At once and without a word to the other phone: a new round, another fighter.
func put_away(p: Node) -> void:
	_t = -1.0
	if armed:
		show_armed(false)
		held = 0.0
		p.refresh_stats()

# --- the picture (his own fighter and the stand-in of the other phone) ----------------------------------------------------------------

func show_armed(on: bool) -> void:
	armed = on
	var model: Node = _skel
	while model != null and not model.has_meta("vrm_fighter"):
		model = model.get_parent()
	if model != null:
		model.set_meta("armed", on)

# World points along a blade, from the hand to its tip.
func edge(side: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for b in blades:
		if b["side"] == side:
			var place: Transform3D = (b["mi"] as MeshInstance3D).global_transform
			for k in range(9):
				out.append(place * (b["spine"] as Array)[k])
	return out

func _process(delta: float) -> void:
	held = move_toward(held, 1.0 if armed else 0.0, delta / 0.07)

# The triangles of the worn piece fall into loose parts: what lies on both sides of him is the harness, the rest belongs to the left or the right blade.
func _take_apart(skel: Skeleton3D) -> bool:
	_skel = skel
	for n in skel.get_children():
		if n is MeshInstance3D and (n as Node).has_meta("weapon_part") or String(n.name).ends_with("Prop_BackBlades"):
			_worn = n as MeshInstance3D
	if _worn == null or _worn.mesh == null or _worn.skin == null or _worn.mesh.get_surface_count() != 1:
		return false
	_whole = _worn.mesh
	var arrays: Array = _whole.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var up: PackedInt32Array = []
	up.resize(at.size())
	var same: Dictionary = {}
	for i in range(at.size()):
		var key := Vector3i((at[i] * 5000.0).round())
		up[i] = int(same.get(key, i))
		same[key] = up[i]
	for t in range(0, idx.size(), 3):
		var a: int = _top(up, idx[t])
		up[_top(up, idx[t + 1])] = a
		up[_top(up, idx[t + 2])] = a
	var low: Dictionary = {}
	var high: Dictionary = {}
	for i in range(at.size()):
		var r: int = _top(up, i)
		low[r] = minf(float(low.get(r, INF)), at[i].x)
		high[r] = maxf(float(high.get(r, -INF)), at[i].x)
	var groups: Dictionary = {0: [], 1: [], -1: []}
	for t in range(0, idx.size(), 3):
		var r: int = _top(up, idx[t])
		var side: int = 0 if float(low[r]) < -0.02 and float(high[r]) > 0.02 else (1 if float(high[r]) > 0.02 else -1)
		(groups[side] as Array).append_array([idx[t], idx[t + 1], idx[t + 2]])
	if (groups[1] as Array).is_empty() or (groups[-1] as Array).is_empty():
		return false
	var bind: int = (arrays[Mesh.ARRAY_BONES] as PackedInt32Array)[0]
	var bone: int = _worn.skin.get_bind_bone(bind)
	if _worn.skin.get_bind_name(bind) != StringName():
		bone = skel.find_bone(_worn.skin.get_bind_name(bind))
	var left_x: float = skel.get_bone_global_rest(skel.find_bone("Hand_L")).origin.x
	for side: int in [1, -1]:
		blades.append(_blade(arrays, groups[side], "L" if signf(left_x) == float(side) else "R", bone))
	var rest := ArrayMesh.new()
	var kept: Array = arrays.duplicate()
	kept[Mesh.ARRAY_INDEX] = PackedInt32Array(groups[0])
	rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, kept, [], {}, _flags(kept))
	rest.surface_set_material(0, _whole.surface_get_material(0))
	_worn.mesh = rest
	if _worn.has_meta("vrm_high_mesh"): # a change of tier or slider gives him this mesh again (vrm_fighter.gd apply_lod): with the whole one he had every blade twice
		_worn.set_meta("vrm_high_mesh", rest)
	skel.skeleton_updated.connect(_place)
	_place()
	return true

static func _flags(arrays: Array) -> int:
	return Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if arrays[Mesh.ARRAY_CUSTOM0] != null else 0

static func _top(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i

# One blade as a mesh of its own: its root at the origin, its tip up +Y, its belly towards +X.
func _blade(arrays: Array, tris: Array, side: String, bone: int) -> Dictionary:
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var root: Vector3 = at[tris[0]]
	var tip: Vector3 = root
	var middle := Vector3.ZERO
	for i: int in tris:
		root = at[i] if at[i].y < root.y else root
		tip = at[i] if at[i].y > tip.y else tip
		middle += at[i] / float(tris.size())
	var y: Vector3 = (tip - root).normalized()
	var x: Vector3 = middle - (root + tip) * 0.5
	x = (x - y * x.dot(y)).normalized()
	var frame := Transform3D(Basis(x, y, x.cross(y)), root)
	var back: Transform3D = frame.affine_inverse()
	var order: Dictionary = {}
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	var pick: PackedInt32Array = []
	var now: PackedInt32Array = []
	for i: int in tris:
		if not order.has(i):
			order[i] = pick.size()
			pick.append(i)
		now.append(order[i])
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_TANGENT, Mesh.ARRAY_CUSTOM0]:
		if arrays[k] == null:
			continue
		var from: Variant = arrays[k]
		var to: Variant = from.duplicate()
		var wide: int = 4 if k == Mesh.ARRAY_TANGENT or k == Mesh.ARRAY_CUSTOM0 else 1
		to.resize(pick.size() * wide)
		for i in range(pick.size()):
			if k == Mesh.ARRAY_TANGENT:
				var tangent: Vector3 = back.basis * Vector3(from[pick[i] * 4], from[pick[i] * 4 + 1], from[pick[i] * 4 + 2])
				for c in range(3):
					to[i * 4 + c] = tangent[c]
				to[i * 4 + 3] = from[pick[i] * 4 + 3]
			elif k == Mesh.ARRAY_CUSTOM0: # his marks (tools/roster/mark_metal.gd)
				for c in range(4):
					to[i * 4 + c] = from[pick[i] * 4 + c]
			elif k == Mesh.ARRAY_VERTEX:
				to[i] = back * (from[pick[i]] as Vector3)
			elif k == Mesh.ARRAY_NORMAL:
				to[i] = back.basis * (from[pick[i]] as Vector3)
			elif k == Mesh.ARRAY_TEX_UV2:
				to[i] = Vector2((from[pick[i]] as Vector2).x, 1.0) # like a hand: first person never cuts it away
			else:
				to[i] = from[pick[i]]
		out[k] = to
	out[Mesh.ARRAY_INDEX] = now
	var long: float = root.distance_to(tip)
	var spine: Array = [] # points down its middle, for what it touches
	for k in range(9):
		var h: float = long * float(k) / 8.0
		var sum := Vector3.ZERO
		var n: int = 0
		for v: Vector3 in out[Mesh.ARRAY_VERTEX]:
			if absf(v.y - h) < long * 0.08:
				sum += v
				n += 1
		spine.append(sum / float(n) if n > 0 else Vector3(0.0, h, 0.0))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, _flags(out))
	mesh.surface_set_material(0, _whole.surface_get_material(0))
	var mi := MeshInstance3D.new()
	mi.name = "Prop_Blade_" + side
	mi.mesh = mesh
	mi.set_surface_override_material(0, _worn.get_surface_override_material(0))
	mi.material_override = _worn.material_override
	mi.material_overlay = _worn.material_overlay
	mi.layers = _worn.layers
	mi.cast_shadow = _worn.cast_shadow
	mi.physics_interpolation_mode = _worn.physics_interpolation_mode
	_skel.add_child(mi)
	for q in RenderingServer.instance_geometry_get_shader_parameter_list(_worn.get_instance()):
		var v: Variant = _worn.get_instance_shader_parameter(q["name"])
		if v != null:
			mi.set_instance_shader_parameter(q["name"], v)
	return {"mi": mi, "side": side, "frame": frame, "bone": bone, "hand": _skel.find_bone("Hand_" + side), "elbow": _skel.find_bone("Elbow_" + side), "spine": spine}

# Where a blade is in his fist in the pose of this moment, in the skeleton's space.
func _in_hand(b: Dictionary) -> Transform3D:
	var hand: Transform3D = _skel.get_bone_global_rest(b["hand"])
	var out: Vector3 = (hand.origin - _skel.get_bone_global_rest(b["elbow"]).origin).normalized()
	var thumb: Vector3 = (Vector3.BACK - out * Vector3.BACK.dot(out)).normalized() # he looks towards +Z, his palms are down
	var a: float = deg_to_rad(tilt) # through the hand towards the thumb, leaning along the forearm; the belly leads
	var y: Vector3 = thumb * cos(a) + out * sin(a)
	var x: Vector3 = out * cos(a) - thumb * sin(a)
	var grip := Transform3D(Basis(x, y, x.cross(y)), hand.origin + out * 0.075 - y * 0.03)
	var now: Transform3D = _skel.get_bone_global_pose(b["hand"]) * hand.affine_inverse() * grip
	now.basis = now.basis.scaled_local(Vector3.ONE * grown)
	return now

# The front half of a blade in the world, from the pose that is just being made (target_body.gd brings it to the rival).
func cutting(side: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for b in blades:
		if b["side"] == side:
			var place: Transform3D = _skel.global_transform * _in_hand(b)
			for k in range(4, 9):
				out.append(place * (b["spine"] as Array)[k])
	return out

func _place() -> void:
	if _skel == null or not is_instance_valid(_worn):
		return
	var body: Node = _skel.get_node_or_null("TargetBody")
	var own_eyes: bool = body != null and bool(body.eyes) and held <= 0.0 # on his back they are behind his eyes: a deep turn swung one before the lens
	var coat := _skel.get_node_or_null("Slot_UpperGarb_HERO") as VisualInstance3D
	var back: int = coat.layers if coat != null else _worn.layers # seen and unseen in the same picture as the back they hang on
	for b in blades:
		var mi: MeshInstance3D = b["mi"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if own_eyes else _worn.cast_shadow
		mi.visible = _worn.visible or held > 0.0
		mi.layers = back if held <= 0.0 else 1 # the back is hidden from his own eyes, his hands are not
		var on_back: Transform3D = _skel.get_bone_global_pose(b["bone"]) * _skel.get_bone_global_rest(b["bone"]).affine_inverse() * (b["frame"] as Transform3D)
		if held <= 0.0:
			mi.transform = on_back
			continue
		var in_hand: Transform3D = _in_hand(b)
		mi.transform = in_hand if held >= 1.0 else Transform3D(Basis(on_back.basis.get_rotation_quaternion().slerp(in_hand.basis.get_rotation_quaternion(), held)).scaled_local(Vector3.ONE * lerpf(1.0, grown, held)), on_back.origin.lerp(in_hand.origin, held))
