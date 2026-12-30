extends Node

# Waves that are really there: a square of water round the lens is worked out on the graphics chip, one step a picture (ripples.gdshader). Two small pictures take
# turns, each made from the other. Whoever wades, falls, blasts or comes up out of the water presses it down with drop(); the rest follows by itself.
const CELLS: int = 256
var side: float = 48.0            # m, one side of the square
var speed: float = 3.2
var mid := Vector2.ZERO
var on: bool = false
var _views: Array[SubViewport] = []
var _mats: Array[ShaderMaterial] = []
var _now: int = 0
var _moved := Vector2.ZERO
var _at := PackedVector4Array()
var _to := PackedVector4Array()
var _awake: float = 0.0           # s until it sleeps: still water costs nothing
var _wipe: int = 2

func _init(p_side: float = 48.0, p_speed: float = 3.2, calm: float = 0.55, foam_s: float = 2.6) -> void:
	side = p_side
	speed = p_speed
	for i in range(2):
		var v := SubViewport.new()
		v.size = Vector2i(CELLS, CELLS)
		v.disable_3d = true
		v.use_hdr_2d = true
		v.transparent_bg = true # or the fourth number is always 1
		v.gui_disable_input = true
		v.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var rect := ColorRect.new()
		rect.size = Vector2(CELLS, CELLS)
		var m := ShaderMaterial.new()
		m.shader = preload("res://world_lab/ripples.gdshader")
		rect.material = m
		for kv in [["cells", CELLS], ["side_m", side], ["speed", speed], ["calm", calm], ["foam_s", foam_s]]:
			m.set_shader_parameter(kv[0], kv[1])
		v.add_child(rect)
		add_child(v)
		_views.append(v)
		_mats.append(m)

func _ready() -> void:
	for i in range(2):
		_mats[i].set_shader_parameter("before", _views[1 - i].get_texture())

func land(field: Texture2D, span: float, shade: Texture2D) -> void:
	for m in _mats:
		m.set_shader_parameter("field_tex", field)
		m.set_shader_parameter("field_m", span)
		m.set_shader_parameter("has_shade", 1.0 if shade != null else 0.0)
		if shade != null:
			m.set_shader_parameter("shade_tex", shade)

# Something presses on the water between here and there: reach in metres, push downward (m/s in a second), foam 0..1 in a second.
func drop(from: Vector2, to: Vector2, reach: float, push: float, foam: float = 0.0) -> void:
	var half: float = side * 0.5 + reach
	if _at.size() >= 16 or (absf(from.x - mid.x) > half and absf(to.x - mid.x) > half) or (absf(from.y - mid.y) > half and absf(to.y - mid.y) > half):
		return
	_at.append(Vector4(from.x, from.y, reach, -push))
	_to.append(Vector4(to.x, to.y, foam, 0.0))
	_awake = 9.0

func still() -> void: # another place: nothing of the old water is left
	_wipe = 2
	_awake = 0.0

func texture() -> ViewportTexture:
	return _views[_now].get_texture()

func window() -> Vector4: # what the shaders need: middle, side, 1 = something moves
	return Vector4(mid.x, mid.y, side, 1.0 if on else 0.0)

func step(delta: float, lens: Vector3) -> void:
	var cell: float = side / float(CELLS)
	var want := Vector2(roundf(lens.x / cell), roundf(lens.z / cell)) * cell
	_moved += (want - mid) / cell
	mid = want
	_awake -= delta
	on = _awake > 0.0
	_views[_now].render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not on and _wipe <= 0:
		if _moved.length() > 0.0:
			_wipe = 2 # it sleeps and is somewhere else by now: wiped before it wakes
			_moved = Vector2.ZERO
		_at.clear()
		_to.clear()
		return
	_now = 1 - _now
	var m: ShaderMaterial = _mats[_now]
	var go: Vector2 = _moved.round()
	m.set_shader_parameter("moved", Vector2(9999, 9999) if _wipe > 0 else go)
	_wipe -= 1
	_moved -= go
	m.set_shader_parameter("mid", mid)
	m.set_shader_parameter("dt", clampf(delta, 0.0, 0.033))
	m.set_shader_parameter("drops", _at.size())
	if not _at.is_empty():
		m.set_shader_parameter("drop_at", _at)
		m.set_shader_parameter("drop_to", _to)
	_at = PackedVector4Array() # new ones: the shader still holds the old
	_to = PackedVector4Array()
	_views[_now].render_target_update_mode = SubViewport.UPDATE_ONCE
