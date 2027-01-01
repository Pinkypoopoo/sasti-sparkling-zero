extends RefCounted

# A studio fighter: a body of its own (studio/<who>.res, made by tools/studio) worn on the game's own skeleton, so every move, blow and flinch stays as it is.
# wear(model) hides what the model shows and puts the new body on; off() gives everything back. Picture only.
const PARTS: Dictionary = {"armour": 0, "skin": 1, "eyes": 2, "cloth": 3, "hair": 4, "sword": 5}
const WEAVE: Dictionary = {"armour": "steel", "sword": "steel", "hair": "hair", "cloth": "rag"} # her own shaders, one for each stuff
const LOOK: Dictionary = {"scribe": "ember"} # whose shaders he is drawn with; "ink" otherwise
const Band := preload("res://studio/band.gd")
const Bearing := preload("res://studio/bearing.gd")
# How they stand (x = sword hand side, y ahead, z up; pose_solver.gd)
const STANDS: Dictionary = {
	"thorn": {
		"bare": {"hips": Vector3(0.055, 0.0, -0.045), "pelvis": Vector3(-3.0, 8.0, 20.0), "chest": Vector3(-6.0, -7.0, 6.0), "look": Vector3(-5.0, -5.0, 0.0),
			"ll": Vector3(0.115, 0.07, 0.0), "yl": 14.0, "kl": Vector3(0.25, 1.0, 0.0), "lr": Vector3(-0.17, -0.13, 0.0), "yr": 30.0, "kr": Vector3(-0.5, 1.0, 0.0), "tr": -8.0,
			"al": Vector3(0.40, 0.16, -0.82), "el": Vector3(0.9, -0.7, 0.0), "pl": Vector3(-0.8, -0.2, 0.0), "ar": Vector3(-0.46, 0.02, -0.80), "er": Vector3(-0.9, -0.7, 0.0), "pr": Vector3(0.8, 0.0, 0.0)},
		"armed": {"hips": Vector3(0.05, -0.02, -0.07), "pelvis": Vector3(0.0, 7.0, -14.0), "chest": Vector3(-3.0, -5.0, -10.0), "look": Vector3(-2.0, -4.0, 0.0),
			"ll": Vector3(0.17, -0.12, 0.0), "yl": 28.0, "kl": Vector3(0.45, 1.0, 0.0), "lr": Vector3(-0.13, 0.16, 0.0), "yr": 10.0, "kr": Vector3(-0.2, 1.0, 0.0),
			"al": Vector3(0.52, 0.10, -0.74), "el": Vector3(0.7, -1.0, 0.0), "pl": Vector3(-1.0, 0.0, 0.0), "fl": Vector3(0.25, -0.75, -0.75), "ar": Vector3(-0.44, 0.20, -0.72), "er": Vector3(-1.0, -0.5, 0.0), "pr": Vector3(0.7, 0.0, -0.5)},
		"planted": {"hips": Vector3(-0.05, 0.0, -0.05), "pelvis": Vector3(-4.0, -6.0, -8.0), "chest": Vector3(-7.0, 5.0, -4.0), "look": Vector3(-9.0, 5.0, 4.0),
			"ll": Vector3(0.15, -0.06, 0.0), "yl": 22.0, "kl": Vector3(0.35, 1.0, 0.0), "lr": Vector3(-0.17, 0.16, 0.0), "yr": 16.0, "kr": Vector3(-0.4, 1.0, 0.0),
			"al": Vector3(0.12, 0.70, -0.42), "el": Vector3(1.0, -0.5, -0.2), "pl": Vector3(-1.0, 0.1, 0.0), "ar": Vector3(-0.36, 0.0, -0.88), "er": Vector3(-1.0, -0.5, 0.0), "pr": Vector3(0.8, 0.2, 0.0)}},
	"scribe": {
		"open": {}, # his free hand is a claw
		"bare": {"hips": Vector3(0.02, 0.0, -0.03), "pelvis": Vector3(-2.0, 0.0, 12.0), "chest": Vector3(-6.0, 4.0, 8.0), "look": Vector3(6.0, 6.0, -4.0),
			"ll": Vector3(0.14, 0.05, 0.0), "yl": 18.0, "kl": Vector3(0.3, 1.0, 0.0), "lr": Vector3(-0.15, -0.08, 0.0), "yr": 24.0, "kr": Vector3(-0.4, 1.0, 0.0),
			"al": Vector3(0.40, 0.05, -0.84), "el": Vector3(0.9, -0.8, 0.0), "pl": Vector3(-0.8, 0.0, 0.0), "ar": Vector3(-0.50, 0.30, 0.46), "er": Vector3(-0.9, -0.1, -0.7), "pr": Vector3(0.5, 0.6, 0.4), "fr": Vector3(0.25, 0.35, 1.0)},
		"armed": {"hips": Vector3(0.02, -0.02, -0.08), "pelvis": Vector3(2.0, 0.0, -16.0), "chest": Vector3(2.0, 0.0, -10.0), "look": Vector3(4.0, 0.0, 0.0),
			"ll": Vector3(0.18, -0.16, 0.0), "yl": 30.0, "kl": Vector3(0.5, 1.0, 0.0), "lr": Vector3(-0.14, 0.20, 0.0), "yr": 8.0, "kr": Vector3(-0.2, 1.0, 0.0),
			"al": Vector3(0.50, 0.12, -0.72), "el": Vector3(0.8, -1.0, 0.0), "pl": Vector3(-1.0, 0.0, 0.0), "fl": Vector3(0.25, -0.75, -0.75), "ar": Vector3(-0.42, 0.60, 0.10), "er": Vector3(-1.0, -0.4, -0.6), "pr": Vector3(0.0, 1.0, 0.2), "fr": Vector3(0.1, 0.3, 1.0)}},
}
const PLANT := Vector3(-0.27, 1.10, 0.40) # where the grip is while the sword stands in the ground
static var _cache: Dictionary = {}
var who: String = ""
var model: Node3D = null
var skel: Skeleton3D = null
var body: MeshInstance3D = null
var head: MeshInstance3D = null # skin with the shapes of the face
var mats: Array[ShaderMaterial] = []
var _hidden: Array = []
var _moved: Array = []
var bearing: SkeletonModifier3D = null
var band: Node3D = null
var _springs: SpringBoneSimulator3D = null

static func load_mesh(name: String) -> ArrayMesh:
	if not _cache.has(name):
		_cache[name] = load("res://studio/%s.res" % name)
	return _cache[name]

func wear(on: Node3D, name: String) -> void:
	who = name
	model = on
	skel = on.find_children("*", "Skeleton3D", true, false)[0]
	var mesh: ArrayMesh = load_mesh(name)
	var base: String = name.trim_suffix("_full") # another outfit, the same person
	for n in on.find_children("*", "MeshInstance3D", true, false):
		if _his(n) and not str(n.name).begins_with("Prop_Blade_"):
			_hidden.append([n, (n as MeshInstance3D).layers])
			(n as MeshInstance3D).layers = 0
	# joints this skeleton does not have (coat, hair, blade)
	var stand: Dictionary = {}
	for b in mesh.get_meta("rest"):
		var o: Array = mesh.get_meta("rest")[b]
		stand[b] = Vector3(o[0], o[1], o[2])
	for b in mesh.get_meta("bones"):
		if stand.has(b):
			_joint(b, mesh.get_meta("above")[b], stand[b], stand)
	for b in mesh.get_meta("extra"):
		stand[b["name"]] = Vector3(b["at"][0], b["at"][1], b["at"][2])
		_joint(b["name"], b["parent"], stand[b["name"]], stand)
	# shoulders stand where this body has them
	var shift: Dictionary = {}
	var move: Dictionary = mesh.get_meta("move")
	for b in move:
		var i: int = skel.find_bone(b)
		var d := Vector3(move[b][0], move[b][1], move[b][2])
		_moved.append([i, skel.get_bone_pose_position(i)])
		skel.set_bone_pose_position(i, skel.get_bone_pose_position(i) + skel.get_bone_global_rest(skel.get_bone_parent(i)).basis.inverse() * d)
		shift[i] = d
	var skin := Skin.new()
	for name_ in mesh.get_meta("bones"):
		var i: int = skel.find_bone(name_)
		var d := Vector3.ZERO
		var k: int = i
		while k >= 0 and not name_.begins_with("Lock"):
			d += shift.get(k, Vector3.ZERO)
			k = skel.get_bone_parent(k)
		skin.add_named_bind(name_, Transform3D(skel.get_bone_global_rest(i).basis, stand[name_] + d).affine_inverse())
	bearing = null
	if STANDS.has(base):
		bearing = Bearing.new()
		bearing.setup(skel, _player(), STANDS[base])
		skel.add_child(bearing)
	_hair_swings(mesh)
	body = MeshInstance3D.new()
	body.name = "Studio_" + name
	body.mesh = mesh
	body.skin = skin
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.custom_aabb = AABB(Vector3(-1.6, -0.6, -1.6), Vector3(3.2, 3.4, 3.2))
	skel.add_child(body)
	body.skeleton = NodePath("..")
	if mesh.has_meta("face"):
		head = body.duplicate() as MeshInstance3D
		head.name = "StudioFace_" + name
		head.mesh = mesh.get_meta("face")
		skel.add_child(head)
	if name == "scribe":
		band = Band.new()
		skel.add_child(band)
		band.setup(skel, _player())
	var line := ShaderMaterial.new()
	line.shader = load("res://studio/ink_line.gdshader")
	for one in [body, head]:
		if one != null:
			_dress(one, name, base, line)

func _dress(on: MeshInstance3D, name: String, base: String, line: ShaderMaterial) -> void:
	var mesh: ArrayMesh = on.mesh
	for s in range(mesh.get_surface_count()):
		var part: String = mesh.surface_get_name(s)
		var m := ShaderMaterial.new()
		var own: String = "" if LOOK.has(name) else str(WEAVE.get(part, ""))
		m.shader = load("res://studio/%s.gdshader" % own) if own != "" else load("res://studio/%s_%s.gdshader" % [LOOK.get(name, "ink"), "cloth" if part == "cloth" else "body"])
		match own:
			"steel":
				m.set_shader_parameter("ball", load("res://studio/art/steel_ball.png"))
				m.set_shader_parameter("marks", load("res://studio/art/steel.png"))
			"hair":
				m.set_shader_parameter("strands", load("res://studio/art/hair.png"))
			"rag":
				m.set_shader_parameter("cloth", load("res://studio/art/cloth.png"))
		m.set_shader_parameter("part", PARTS[part])
		m.set_shader_parameter("gnarl", load("res://studio/art/gnarl.png"))
		m.set_shader_parameter("ink", load("res://studio/art/ink.png"))
		if part == "skin" and ResourceLoader.exists("res://studio/art/%s_face.png" % base):
			m.set_shader_parameter("face", load("res://studio/art/%s_face.png" % base))
		if part == "eyes" and ResourceLoader.exists("res://studio/art/%s_lids.png" % base):
			m.set_shader_parameter("lids", load("res://studio/art/%s_lids.png" % base))
		if part == "skin" and ResourceLoader.exists("res://studio/art/%s_chest.png" % base):
			m.set_shader_parameter("chest", load("res://studio/art/%s_chest.png" % base))
		if part != "eyes" and part != "cloth":
			m.next_pass = line
			if part == "skin":
				var calm: ShaderMaterial = line.duplicate()
				calm.set_shader_parameter("behind", 0.012) # the pen goes round the face, never into it
				m.next_pass = calm
			if part == "hair" and own == "hair":
				m.next_pass = null # hair is drawn hair by hair, no pen goes round it
			elif part == "hair":
				var soft: ShaderMaterial = line.duplicate()
				soft.set_shader_parameter("behind", 0.07)
				soft.set_shader_parameter("line_col", Color(0.09, 0.085, 0.10))
				m.next_pass = soft
		on.set_surface_override_material(s, m)
		mats.append(m)

func _joint(b: String, above: String, at: Vector3, stand: Dictionary) -> void:
	if skel.find_bone(b) >= 0:
		return
	var i: int = skel.add_bone(b)
	var p: int = skel.find_bone(above)
	skel.set_bone_parent(i, p)
	skel.set_bone_rest(i, Transform3D(skel.get_bone_global_rest(p).basis.inverse(), skel.get_bone_global_rest(p).basis.inverse() * (at - stand[above])))
	skel.reset_bone_pose(i)

# The long hair hangs on springs and rests on neck, chest and shoulders.
func _hair_swings(mesh: ArrayMesh) -> void:
	var ends: Dictionary = {}
	for b in mesh.get_meta("extra"):
		if str(b["name"]).begins_with("Lock_"):
			ends[str(b["name"]).get_slice("_", 1)] = b["name"]
	if ends.is_empty():
		return
	_springs = SpringBoneSimulator3D.new()
	_springs.name = "StudioHair"
	_springs.setting_count = ends.size()
	var i: int = 0
	for c in ends:
		_springs.set_root_bone_name(i, "Lock_%s_0" % c)
		_springs.set_end_bone_name(i, ends[c])
		_springs.set_radius(i, 0.022)
		var cape: bool = who == "scribe" # heavy cloth: it falls and swings, hair keeps its line
		_springs.set_stiffness(i, 0.22 if cape else 0.7)
		_springs.set_drag(i, 0.30 if cape else 0.45)
		_springs.set_gravity(i, 5.5 if cape else 3.2)
		_springs.set_enable_all_child_collisions(i, true)
		i += 1
	skel.add_child(_springs)
	for ball in [["Chest", Vector3(0.0, 0.03, 0.03), 0.128], ["Chest", Vector3(0.0, -0.07, 0.03), 0.128], ["ChestLow", Vector3(0.0, -0.03, 0.0), 0.120], ["Neck", Vector3(0.0, 0.03, 0.0), 0.058], ["LeftShoulder", Vector3(0.10, 0.02, 0.0), 0.075], ["RightShoulder", Vector3(-0.10, 0.02, 0.0), 0.075]]:
		var s := SpringBoneCollisionSphere3D.new()
		s.radius = ball[2]
		s.bone_name = ball[0]
		s.position_offset = skel.get_bone_global_rest(skel.find_bone(ball[0])).basis.inverse() * (ball[1] as Vector3)
		_springs.add_child(s)

# The great sword in the fist, or slanting over the back.
func armed(yes: bool) -> void:
	if bearing != null:
		bearing.armed = yes
	var at: Array = []
	for b in body.mesh.get_meta("extra"):
		if b["name"] == "Blade":
			at = b["at"]
	if at.is_empty():
		return
	var i: int = (body.mesh.get_meta("bones") as Array).find("Blade")
	var skin: Skin = body.skin
	if yes and bearing != null and bearing.planted: # it stands in the ground before her, the hand rests on it
		skin.set_bind_name(i, skel.get_bone_name(0))
		skin.set_bind_pose(i, skel.get_bone_global_rest(0).affine_inverse() * Transform3D(Basis(Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 0.0), Vector3(0.0, -1.0, 0.0)), PLANT) * Transform3D(Basis.IDENTITY, -Vector3(at[0], at[1], at[2])))
		return
	if yes:
		skin.set_bind_name(i, "Blade")
		skin.set_bind_pose(i, skel.get_bone_global_rest(skel.find_bone("Blade")).affine_inverse())
		return
	var down := Vector3(0.50, -0.86, 0.0).normalized() # the blade runs +z in the fist's rest, its flat looks along x
	var to := Transform3D(Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, 1.0).cross(-down) * -1.0, down), Vector3(-0.27, 1.63, -0.185))
	to.basis = Basis(Vector3(0.0, 0.0, 1.0), down.cross(Vector3(0.0, 0.0, 1.0)), down)
	skin.set_bind_name(i, "Chest")
	skin.set_bind_pose(i, skel.get_bone_global_rest(skel.find_bone("Chest")).affine_inverse() * to * Transform3D(Basis.IDENTITY, -Vector3(at[0], at[1], at[2])))

func _player() -> AnimationPlayer:
	var all: Array = model.find_children("*", "AnimationPlayer", true, false)
	return all[0] if not all.is_empty() else null

func tune(key: String, value: Variant) -> void:
	for m in mats:
		m.set_shader_parameter(key, value)

# Eyes and lips to choose: 0 grey, 1 ice, 2 violet, 3 red, 4 gold, 5 green; lips 0 as drawn, 1 mauve
const EYES: Array = [[Color(0.13, 0.135, 0.15), Color(0.74, 0.76, 0.79)], [Color(0.10, 0.20, 0.34), Color(0.60, 0.86, 0.98)], [Color(0.16, 0.09, 0.30), Color(0.74, 0.58, 0.98)], [Color(0.26, 0.02, 0.04), Color(0.96, 0.28, 0.24)], [Color(0.28, 0.15, 0.03), Color(0.98, 0.78, 0.34)], [Color(0.05, 0.20, 0.13), Color(0.50, 0.90, 0.66)]]
var _face: Vector2i = Vector2i(-1, -1)
func face(eyes_: int, lips: int) -> void:
	if LOOK.has(who) or _face == Vector2i(eyes_, lips):
		return
	_face = Vector2i(eyes_, lips)
	var two: Array = EYES[clampi(eyes_, 0, EYES.size() - 1)]
	tune("eye_dark", two[0])
	tune("eye_light", two[1])
	tune("lip_own", float(lips))

# The light goes with the lens in steps, high from the side, and a second one stands behind: one clear black side in every view.
func light(eye: Camera3D) -> void:
	var yaw: float = snappedf(eye.global_rotation.y, deg_to_rad(15.0))
	tune("key_dir", Vector3(-0.52, 0.84, 0.06).normalized().rotated(Vector3.UP, yaw))
	tune("back_dir", Vector3(0.62, 0.40, -0.68).normalized().rotated(Vector3.UP, yaw))

# What the game hangs on him later (blades, another tier's clothes) stays hidden too.
func _his(mi: MeshInstance3D) -> bool:
	return mi != body and mi != head and (str(mi.name).begins_with("Prop_") or str(mi.name).begins_with("Outline") or mi.mesh is ArrayMesh and mi.mesh.get_surface_count() > 0 and mi.mesh.surface_get_name(0).begins_with("Vrm"))

static func _nothing(surfaces: int) -> ArrayMesh: # as many surfaces, nothing to see: others go on setting materials on it
	var m := ArrayMesh.new()
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	for _i in range(surfaces):
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.set_meta("nothing", true)
	return m

func keep() -> void:
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if str(mi.name).begins_with("Prop_Blade_"): # the weapon mode sets its layers itself
			if mi.mesh != null and not mi.mesh.has_meta("nothing"):
				_hidden.append([mi, mi.layers, mi.mesh])
				mi.mesh = _nothing(mi.mesh.get_surface_count())
		elif mi.layers != 0 and _his(mi):
			_hidden.append([mi, mi.layers])
			mi.layers = 0

func off() -> void:
	for n in _hidden:
		if is_instance_valid(n[0]):
			(n[0] as MeshInstance3D).layers = n[1]
			if n.size() > 2:
				(n[0] as MeshInstance3D).mesh = n[2]
	for m in _moved:
		if is_instance_valid(skel):
			skel.set_bone_pose_position(m[0], m[1])
	if is_instance_valid(bearing):
		bearing.queue_free()
	if is_instance_valid(band):
		band.queue_free()
	if is_instance_valid(_springs):
		_springs.queue_free()
	for one in [body, head]:
		if is_instance_valid(one):
			(one as MeshInstance3D).mesh = null # lets go of its materials before they are gone
			one.queue_free()
	_hidden.clear()
	_moved.clear()
	mats.clear()

var _armed: int = -1
var _own: int = -1
var _clock: float = 0.0
var _blink: float = 2.0
const LID: float = 0.12

func draw_blade(yes: bool) -> void:
	var how: int = int(yes) + int(yes and bearing != null and bearing.planted)
	if how != _armed:
		_armed = how
		armed(yes)

func eyes(own: bool) -> void:
	if int(own) != _own:
		_own = int(own)
		tune("own_eyes", float(own))
		for m in mats:
			if m.next_pass is ShaderMaterial:
				(m.next_pass as ShaderMaterial).set_shader_parameter("own_eyes", float(own))

# Lids, breath through the mouth on a blow, pain when struck: read out of the clip he plays.
func live(delta: float) -> void:
	if band != null:
		band.live(delta, _own == 1)
	if head == null:
		return
	_clock += delta
	if _clock > _blink + 0.16:
		_clock = 0.0
		_blink = randf_range(1.6, 4.5)
	var ap: AnimationPlayer = _player()
	var clip: String = str(ap.current_animation) if ap != null else ""
	var want: Dictionary = {"blink": 1.0 if _clock > _blink else LID, "shout": 0.0, "pain": 0.0}
	if clip.begins_with("heavy") or clip.begins_with("kick") or clip.contains("cast"):
		want["shout"] = 0.75
	elif clip.begins_with("hurt") or clip.begins_with("knock") or clip.begins_with("launch"):
		want["pain"] = 1.0
		want["blink"] = 0.0
	for k in want:
		var i: int = head.find_blend_shape_by_name(k)
		if i >= 0:
			head.set_blend_shape_value(i, move_toward(head.get_blend_shape_value(i), want[k], delta * (14.0 if k == "blink" else 9.0)))
