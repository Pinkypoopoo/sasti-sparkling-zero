extends RefCounted
# A3 "Strive method" item 2: a key light per fighter. The cel shader reads the instance uniform
# `fighter_key` (xyz = direction toward the light, w = 1) instead of the global arena key, so a
# fighter can be lit from its own angle with zero extra real lights. Default offset 0 = the arena
# key, unchanged. Offsets come from sliders plus a short per-shot animation (specials, finishers).

# Rotates the arena key by a yaw about world up, then tilts its elevation. Pure, unit tested.
static func offset_key(key: Vector3, yaw_deg: float, pitch_deg: float) -> Vector3:
	var k: Vector3 = key.normalized()
	if absf(yaw_deg) > 0.001:
		k = k.rotated(Vector3.UP, deg_to_rad(yaw_deg))
	if absf(pitch_deg) > 0.001:
		var flat: Vector3 = Vector3(k.x, 0.0, k.z)
		var elev: float = asin(clampf(k.y, -1.0, 1.0)) + deg_to_rad(pitch_deg)
		elev = clampf(elev, deg_to_rad(-80.0), deg_to_rad(85.0))
		var dir: Vector3 = flat.normalized() if flat.length() > 0.0001 else Vector3.FORWARD
		k = (dir * cos(elev) + Vector3.UP * sin(elev)).normalized()
	return k

# A shot offset peaks in the middle of its duration (hard 12 Hz steps come from the rig's own tick).
static func shot_weight(age: float, duration: float) -> float:
	if duration <= 0.0 or age < 0.0 or age >= duration:
		return 0.0
	return sin(PI * age / duration)

static func mesh_nodes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root == null or not is_instance_valid(root):
		return out
	for n in root.find_children("*", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out

# Writes the key to every mesh of a fighter. `cache` maps instance id -> [last key, mesh count].
static func push(root: Node, key: Vector3, on: bool, cache: Dictionary, ramp_set: int = 0) -> void:
	if root == null or not is_instance_valid(root):
		return
	var meshes: Array[MeshInstance3D] = mesh_nodes(root)
	var value: Vector4 = Vector4(key.x, key.y, key.z, 1.0 if on else 0.0)
	var id: int = root.get_instance_id()
	var last: Array = cache.get(id, [Vector4.ZERO, -1, -1])
	if (last[0] as Vector4).is_equal_approx(value) and int(last[1]) == meshes.size() and int(last[2]) == ramp_set:
		return
	cache[id] = [value, meshes.size(), ramp_set]
	for mi in meshes:
		mi.set_instance_shader_parameter("fighter_key", value)
		mi.set_instance_shader_parameter("fighter_ramp", float(ramp_set))
		# A3 item 1: no fighter mesh ever shadows itself or others; the ground shadow is the pooled blob quad (fx_rig).
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
