extends RefCounted

# Keeps one fighter in the drawn look of sprite_lab/gear.gd while the game goes on: the game puts its own materials back when he draws his blades, changes
# the view or the tier, and then he is dressed again. In his own eyes he wears the plain build, because the hero's shoulders would stand in the picture.
const Gear := preload("res://sprite_lab/gear.gd")
var on: bool = false
var _who: Node3D = null
var _gear: RefCounted = null
var _model: Node3D = null
var _worn: int = 0
var _own_eyes: bool = false
var _wait: int = 0

func _init(who: Node3D) -> void:
	_who = who

func tick(eye: Camera3D, own_eyes: bool) -> void:
	_wait = maxi(0, _wait - 1)
	if _gear != null and (not on or own_eyes != _own_eyes or not is_instance_valid(_model)):
		_off()
	if on and _gear == null and _wait == 0:
		_own_eyes = own_eyes
		_put_on()
	elif _gear != null and _wait == 0 and Engine.get_process_frames() % 6 == 0 and _seen() != _worn:
		_off()
		_wait = 2
	if _gear != null and eye != null:
		_gear.light(eye, _model)

func _put_on() -> void:
	_model = _find_model()
	if _model == null:
		_wait = 30
		return
	_gear = Gear.new()
	_gear.hero = 0.0 if _own_eyes else 1.0
	_gear.dress(_model)
	_worn = _seen()
	_wait = 10

func _off() -> void:
	if is_instance_valid(_model):
		_gear.undress()
	_gear = null

func _find_model() -> Node3D:
	for n in _who.find_children("*", "Node3D", true, false):
		if n.has_meta("vrm_fighter") and (n as Node3D).is_visible_in_tree():
			return n as Node3D
	return null

# A number that changes when somebody else gives him another mesh or material.
func _seen() -> int:
	var all: Array = []
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			all.append(mi.mesh.get_instance_id())
			for s in range(mi.mesh.get_surface_count()):
				var m: Material = mi.get_surface_override_material(s)
				all.append(m.get_instance_id() if m != null else 0)
	return all.hash()
