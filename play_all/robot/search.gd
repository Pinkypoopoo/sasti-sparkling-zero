extends Node

# Some phones refuse a shader ("Couldn't create Vulkan graphics pipelines"), and then a part of the picture is missing without a word about which one. Android's log does
# not name it either. So whenever a refusal was heard while a test loaded, everything the test draws with is shown once more, one shader at a time and freshly made, and
# the one that is refused again is the culprit. The answer comes from another thread, so the last three are then asked again with more time.
# Materials the engine writes itself (StandardMaterial3D) cannot be made afresh and are only counted.
const SHOWN_MS: int = 300
const SURE_MS: int = 1500
const SMALL: float = 0.02
const AWAY: float = 3.0            # m before the lens

class Ear extends Logger:
	var heard: int = 0
	var _lock := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if (code + rationale).contains("create Vulkan graphics pipelines"):
			_lock.lock()
			heard += 1
			_lock.unlock()

	func count() -> int:
		_lock.lock()
		var n: int = heard
		_lock.unlock()
		return n

var ear := Ear.new()
var tried: int = 0
var engine_made: int = 0           # materials that could not be asked

func _init() -> void:
	OS.add_logger(ear)

func _exit_tree() -> void:
	OS.remove_logger(ear)

# [{"shader", "on", "code"}], what is refused. pretend = part of a name that is taken as refused (for trying this on a PC).
func find(studio: Control, pretend: String = "") -> Array[Dictionary]:
	var player: Node3D = studio.player
	var all: Array[Dictionary] = _everything(player)
	tried = all.size()
	var out: Array[Dictionary] = []
	var last: Array[Dictionary] = []
	for one in all:
		last.append(one)
		if last.size() > 3:
			last.pop_front()
		if not await _refused(one, player, SHOWN_MS, pretend):
			continue
		for suspect: Dictionary in last:
			if not out.has(suspect) and await _refused(suspect, player, SURE_MS, pretend):
				out.append(suspect)
	var said: Array[Dictionary] = []
	for one in out:
		said.append({"shader": one["name"], "on": one["on"], "code": one["code"]})
	return said

func _refused(one: Dictionary, player: Node3D, ms: int, pretend: String) -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or not cam.is_inside_tree():
		return false
	var before: int = ear.count()
	var fresh := Shader.new()
	fresh.code = one["shader"].code
	var mat := ShaderMaterial.new()
	mat.shader = fresh
	var copy: GeometryInstance3D
	if one["many"] != null:
		copy = MultiMeshInstance3D.new()
		(copy as MultiMeshInstance3D).multimesh = one["many"]
	else:
		copy = MeshInstance3D.new()
		(copy as MeshInstance3D).mesh = one["mesh"]
	copy.material_override = mat
	copy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.get_parent().add_child(copy)
	copy.global_transform = Transform3D(Basis().scaled(Vector3.ONE * SMALL), cam.global_transform * Vector3(0.0, 0.0, -AWAY))
	var until: int = Time.get_ticks_msec() + ms
	var frames: int = 0
	while Time.get_ticks_msec() < until or frames < 4:
		frames += 1
		if frames == 3 and pretend != "" and str(one["name"] + " " + one["on"]).contains(pretend):
			ear._log_error("", "", 0, "", "Couldn't create Vulkan graphics pipelines (pretended)", false, 0, [])
		await get_tree().process_frame
		if not is_instance_valid(copy):
			return false
	copy.queue_free()
	return ear.count() > before

# Every pair of shader and kind of mesh once: what stands in the world, what is only made in a fight, and every next pass.
func _everything(player: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	engine_made = 0
	for node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		_take(node as GeometryInstance3D, _where(node), out, seen)
	for maker in get_tree().get_nodes_in_group("made_late"):
		for extra: GeometryInstance3D in maker.warm_meshes():
			_take(extra, "made by " + str(maker.name), out, seen)
			extra.free()
	for extra: GeometryInstance3D in player.near_cut_proxies():
		_take(extra, "first person", out, seen)
		extra.free()
	return out

func _where(node: Node) -> String:
	var words: PackedStringArray = []
	var at: Node = node
	while at != null and words.size() < 2:
		if not str(at.name).begins_with("@"):
			words.append(str(at.name))
		at = at.get_parent()
	return " in ".join(words)

func _take(node: GeometryInstance3D, where: String, out: Array[Dictionary], seen: Dictionary) -> void:
	var many: MultiMesh = null
	var mesh: Mesh = null
	if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		many = (node as MultiMeshInstance3D).multimesh
		mesh = many.mesh
	elif node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
	if mesh == null or mesh.get_surface_count() == 0:
		return
	for s in range(mesh.get_surface_count()):
		var mats: Array[Material] = [node.material_overlay]
		if node.material_override != null:
			mats.append(node.material_override)
		elif node is MeshInstance3D:
			mats.append((node as MeshInstance3D).get_active_material(s))
		else:
			mats.append(mesh.surface_get_material(s))
		for first in mats:
			var mat: Material = first
			while mat != null:
				if not (mat is ShaderMaterial):
					engine_made += 1
				elif (mat as ShaderMaterial).shader != null:
					var shader: Shader = (mat as ShaderMaterial).shader
					var key: Array = [shader.code.hash(), many != null, _format(mesh, s)]
					if not seen.has(key):
						seen[key] = true
						out.append({"shader": shader, "name": _name_of(shader), "on": where, "code": "%08x" % shader.code.hash(), "mesh": mesh, "many": _one_of(many)})
				mat = mat.next_pass

func _format(mesh: Mesh, s: int) -> int:
	return int((mesh as ArrayMesh).surface_get_format(s)) if mesh is ArrayMesh else -1

static func _one_of(many: MultiMesh) -> MultiMesh:
	return (load("res://shader_warmup.gd") as GDScript)._one_instance(many) if many != null else null

# A copy that was changed while the game runs has no file: then its first line of comment tells whose child it is.
func _name_of(shader: Shader) -> String:
	if shader.resource_path != "":
		return shader.resource_path.get_file()
	for line in shader.code.split("\n"):
		if line.strip_edges().begins_with("//"):
			return "a changed copy, \"%s\"" % line.strip_edges().trim_prefix("//").strip_edges().left(60)
	return "a copy without a name"
