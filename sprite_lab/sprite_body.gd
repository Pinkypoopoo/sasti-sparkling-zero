extends Node3D

# Shows a fighter as a flat picture while his 3D body goes on fighting unseen (it stays the truth for movement and contact).
#   SOLID   the 3D body as always
#   SPRITE  pictures from a fixed set of directions, as if photographed beforehand: `dirs` round him, `heights` above him. Swaps when the lens or he turns.
#   DRAWN   the hidden body is photographed from where the lens really is, once per drawing, and redrawn as a flat ink picture (draw_look.gdshader)
# Nothing in the game has to know about it: make one, call setup(), set `mode`.
enum { SOLID, SPRITE, DRAWN }
const REACH: float = 1.45           # metres round his middle that a fixed picture covers (blades included)
const FAR_CAM: float = 4.6          # the fixed pictures are taken from here
const GAIN: float = 2.0
const NEARER: float = 0.7

var mode: int = SOLID: set = set_mode
var dirs: int = 16
var heights: PackedFloat32Array = [0.0, 20.0, 45.0]
var size_px: int = 768
var turn_deg: float = 2.0           # DRAWN: a new picture also when the lens has moved this far, even inside one drawing
var look: Dictionary = {}           # overrides for draw_look.gdshader
var solid: PackedStringArray = []   # parts (start of the mesh name) that stay real 3D on a flat body: blades, arms with their plates
var photos: int = 0                 # how many pictures were taken
var swaps: int = 0                  # SPRITE: how often the direction jumped
var bakes: Dictionary = {}          # clip -> {"tex": Texture2DArray, "frames", "fps"}; a clip that is not here is photographed on the spot

var body: Node3D = null             # the moving body (its place is his middle)
var facing: Node3D = null           # its -Z is where he looks
var model: Node3D = null
var ap: AnimationPlayer = null
var lens: Callable                  # -> Camera3D
var bit: int = 0
var _shot: SubViewport = null
var _cam: Camera3D = null
var _draw: SubViewport = null
var _ink: ShaderMaterial = null
var _quad: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _was: Dictionary = {}           # mesh -> its own layers
var _key: String = ""
var _last_from := Vector3.ZERO
var _last_at := Vector3.ZERO
var _seed: int = 0
var rubber: RefCounted = null        # rubber.gd, when he has one
var _hit_at := Vector3.ZERO
var _hit_push := Vector3.ZERO
var _hit_power: float = 0.0
var _hit_radius: float = 0.16

func setup(p_body: Node3D, p_facing: Node3D, p_model: Node3D, p_lens: Callable, layer_no: int) -> void:
	body = p_body
	facing = p_facing
	model = p_model
	lens = p_lens
	bit = 1 << (layer_no - 1)
	ap = model.find_children("*", "AnimationPlayer", true, false)[0] if not model.find_children("*", "AnimationPlayer", true, false).is_empty() else null
	process_priority = 1000 # after everybody has moved
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_draw = SubViewport.new()
	_draw.disable_3d = true
	_draw.transparent_bg = true
	_draw.size = Vector2i(size_px, size_px)
	_draw.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_draw)
	_shot = SubViewport.new() # inside the other one: it is drawn first
	_shot.transparent_bg = true
	_shot.size = Vector2i(size_px, size_px)
	_shot.world_3d = get_viewport().find_world_3d()
	_shot.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_draw.add_child(_shot)
	_cam = Camera3D.new()
	_cam.cull_mask = bit
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0 / GAIN
	_cam.environment = env
	_shot.add_child(_cam)
	_cam.make_current()
	_ink = ShaderMaterial.new()
	_ink.shader = load("res://sprite_lab/draw_look.gdshader")
	var pic := TextureRect.new()
	pic.texture = _shot.get_texture()
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.material = _ink
	_draw.add_child(pic)
	_quad = MeshInstance3D.new()
	_quad.name = "Picture"
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_quad.mesh = q
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = 4.0
	_quad.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://sprite_lab/picture.gdshader")
	_mat.set_shader_parameter("gain", GAIN)
	_quad.material_override = _mat
	_quad.visible = false
	add_child(_quad)

func set_mode(to: int) -> void:
	if to == mode:
		return
	mode = to
	_key = ""
	if to == SOLID:
		_show_body()
	_quad.visible = to != SOLID
	for v in [_shot, _draw]:
		(v as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED

func resize(px: int) -> void:
	size_px = px
	_shot.size = Vector2i(px, px)
	_draw.size = Vector2i(px, px)
	_key = ""

# A blow on him, in the world: the drawing bends round `at`, along `push`. strength 0..1. Call with 0 to let go.
func strike(at: Vector3, push: Vector3, strength: float, radius: float = 0.16) -> void:
	_hit_at = at
	_hit_push = push
	_hit_power = strength
	_hit_radius = radius
	_key = ""

func picture() -> Texture2D:
	return _shot.get_texture() if mode == SPRITE else _draw.get_texture()

func photo() -> SubViewport:
	return _shot

func middle() -> Vector3:
	return body.get_global_transform_interpolated().origin

# Everything he wears is seen by his own small camera only. Layers the game sets itself (first person hides head and chest) are kept.
func _hide_body(eye: Camera3D) -> void:
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		var stays: bool = false
		for part in solid:
			stays = stays or str(mi.name).begins_with(part)
		if stays:
			if _was.has(mi):
				mi.layers = _was[mi]
				_was.erase(mi)
			continue
		if mi.layers & (0xFFFFF ^ bit) != 0: # new, or the game has just set it again
			_was[mi] = mi.layers
		var own: int = _was.get(mi, 1)
		mi.layers = bit if own & eye.cull_mask != 0 else 0
	eye.cull_mask &= ~bit

func _show_body() -> void:
	for mi in _was:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).layers = _was[mi]
	_was.clear()

func _drawing() -> String:
	return _pose() + ("" if rubber == null or not rubber.busy() else ":%d" % rubber._step)

func _pose() -> String:
	if ap == null or ap.assigned_animation == "" or not ap.has_animation(ap.assigned_animation):
		return str(int(Engine.get_process_frames() / 5.0))
	var anim: Animation = ap.get_animation(ap.assigned_animation)
	var at: float = ap.current_animation_position if ap.is_playing() else 0.0
	return "%s:%d" % [ap.assigned_animation, int(at * 24.0 / float(anim.get_meta("hold", 2)) + 0.01)]

func _process(_delta: float) -> void:
	if mode == SOLID or body == null or not is_instance_valid(model):
		return
	var eye: Camera3D = lens.call()
	if eye == null:
		return
	_hide_body(eye)
	if mode == SPRITE:
		_sprite(eye)
	else:
		_drawn(eye)

# --- SPRITE ---------------------------------------------------------------------------------------------------------------
# Which picture of the set belongs to this look at him: [turn index, height index].
func pick(from: Vector3) -> Vector2i:
	var ahead: Vector3 = -facing.global_transform.basis.z
	var yaw: float = atan2(ahead.x, ahead.z)
	var round_him: float = wrapf(atan2(from.x, from.z) - yaw, 0.0, TAU)
	var up: float = rad_to_deg(asin(clampf(from.normalized().y, -1.0, 1.0)))
	var best: int = 0
	for i in range(heights.size()):
		if absf(heights[i] - up) < absf(heights[best] - up):
			best = i
	return Vector2i(int(round(round_him / TAU * dirs)) % dirs, best)

func way(turn: int, height: int) -> Vector3:
	var ahead: Vector3 = -facing.global_transform.basis.z
	var yaw: float = atan2(ahead.x, ahead.z) + TAU * float(turn) / float(dirs)
	var up: float = deg_to_rad(heights[height])
	return Vector3(sin(yaw) * cos(up), sin(up), cos(yaw) * cos(up))

func aim_fixed(turn: int, height: int, c: Vector3) -> void:
	var from: Vector3 = way(turn, height)
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = rad_to_deg(2.0 * atan(REACH / FAR_CAM))
	_cam.near = 0.5
	_cam.far = 12.0
	_cam.global_position = c + from * FAR_CAM
	_cam.look_at(c)

func _sprite(eye: Camera3D) -> void:
	var c: Vector3 = middle()
	var from: Vector3 = eye.global_position - c
	var p: Vector2i = pick(from)
	var turned: String = "%d/%d" % [p.x, p.y]
	if _key.get_slice("|", 1) != turned and _key != "":
		swaps += 1
	var near_k: float = maxf(from.length() - NEARER, 0.4) / from.length()
	# The picture always looks at the lens.
	var b: Basis = Basis.looking_at(-from.normalized(), Vector3.UP)
	_quad.global_transform = Transform3D(b.scaled_local(Vector3.ONE * REACH * 2.0 * near_k), eye.global_position - from * near_k)
	var clip: String = str(ap.assigned_animation) if ap != null else ""
	if bakes.has(clip):
		var bake: Dictionary = bakes[clip]
		var f: int = clampi(int(ap.current_animation_position * float(bake["fps"]) + 0.01), 0, int(bake["frames"]) - 1)
		_mat.set_shader_parameter("baked", bake["tex"])
		_mat.set_shader_parameter("layer", float((f * heights.size() + p.y) * dirs + p.x))
		_key = "baked|" + turned
		return
	_mat.set_shader_parameter("layer", -1.0)
	_mat.set_shader_parameter("tex", _shot.get_texture())
	var key: String = _drawing() + "|" + turned
	if key != _key:
		_key = key
		aim_fixed(p.x, p.y, c)
		snap()

func snap() -> void:
	_shot.render_target_update_mode = SubViewport.UPDATE_ONCE
	photos += 1

# --- DRAWN ----------------------------------------------------------------------------------------------------------------
# The photograph is the part of the game's own picture that he fills, so a close-up is as sharp as a wide shot and the fist is where the 3D fist is.
func _drawn(eye: Camera3D) -> void:
	var c: Vector3 = middle()
	var from: Vector3 = eye.global_position - c
	var key: String = _drawing()
	var moved: bool = rad_to_deg(from.angle_to(_last_from)) > turn_deg or absf(from.length() - _last_from.length()) > 0.02 * from.length()
	if key == _key and not moved:
		_quad.global_position += c - _last_at # between two drawings he only slides
		_last_at = c
		return
	if key != _key:
		_seed = (_seed + 1) % 97
	_key = key
	_last_from = from
	_last_at = c
	var view: Transform3D = eye.global_transform.affine_inverse()
	var screen: Vector2 = eye.get_viewport().get_visible_rect().size
	var high: float = tan(deg_to_rad(eye.fov) * 0.5)
	var wide: float = high * screen.x / screen.y
	var near: float = 0.05
	var box := Rect2()
	var none: bool = true
	var room: float = 0.45 if rubber == null or not rubber.busy() else 0.45 + maxf(rubber.now.x, 0.0) * 0.8 + rubber.now.y * 1.1
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in range(skel.get_bone_count()): # round every bone a hand's breadth or two; whatever is behind the lens counts as the whole picture
		var at: Vector3 = view * (skel.global_transform * skel.get_bone_global_pose(i)).origin
		if -at.z < 0.12:
			box = Rect2(-wide, -high, wide * 2.0, high * 2.0)
			none = false
			break
		var spot := Vector2(at.x, at.y) / -at.z
		var r: Vector2 = Vector2.ONE * room / maxf(-at.z, 0.35)
		var one := Rect2(spot - r, r * 2.0)
		box = one if none else box.merge(one)
		none = false
	box = box.intersection(Rect2(-wide * 1.06, -high * 1.06, wide * 2.12, high * 2.12))
	if box.size.x <= 0.001 or box.size.y <= 0.001:
		_quad.visible = false
		return
	_quad.visible = true
	var side: float = maxf(box.size.x, box.size.y)
	var mid: Vector2 = box.get_center()
	_cam.projection = Camera3D.PROJECTION_FRUSTUM
	_cam.near = near
	_cam.far = 60.0
	_cam.size = side * near
	_cam.frustum_offset = mid * near
	_cam.global_transform = eye.global_transform
	# The flat picture stands where he stands, never nearer than arm's length to the lens.
	# A little nearer than he is, and as much smaller: the same picture, but his feet do not sink into the floor where a flat sheet would cut it.
	var depth: float = maxf(-(view * c).z - NEARER, 0.45)
	var b: Basis = eye.global_transform.basis.orthonormalized()
	_quad.global_transform = Transform3D(b.scaled_local(Vector3(side * depth, side * depth, 1.0)), eye.global_transform * Vector3(mid.x * depth, mid.y * depth, -depth))
	_ink.set_shader_parameter("px", Vector2.ONE / float(size_px))
	# Ink as thick as on a page where he is 900 lines tall; thinner when he is small, never fat in a close-up.
	var tall: float = 1.8 / maxf(depth + NEARER, 0.4) / side * float(size_px)
	_ink.set_shader_parameter("scale", clampf(tall / 620.0, 0.45, 2.2))
	_ink.set_shader_parameter("seed", float(_seed) * 0.37)
	for k in look:
		_ink.set_shader_parameter(k, look[k])
	if _hit_power > 0.0:
		var h: Vector3 = view * _hit_at
		var far: Vector3 = view.basis * _hit_push
		var uv := (Vector2(h.x, h.y) / maxf(-h.z, 0.05) - mid) / side
		_ink.set_shader_parameter("hit", Vector4(0.5 + uv.x, 0.5 - uv.y, _hit_power, _hit_radius / maxf(-h.z, 0.05) / side))
		_ink.set_shader_parameter("hit_push", Vector2(far.x, -far.y).normalized())
	else:
		_ink.set_shader_parameter("hit", Vector4(0.5, 0.5, 0.0, 0.1))
	_mat.set_shader_parameter("layer", -1.0)
	_mat.set_shader_parameter("tex", _draw.get_texture())
	_shot.render_target_update_mode = SubViewport.UPDATE_ONCE
	_draw.render_target_update_mode = SubViewport.UPDATE_ONCE
	photos += 1
