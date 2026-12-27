extends SkeletonModifier3D

# Cloth and hair of the TARGET tier's own fighter: coat panels, front flap, belt ends, tail and the big clumps hang on bone chains
# (tools/roster/build_varkhen.py, head_varkhen.py) and are swung here. Points in the world, so a dash leaves them behind by itself; a heavy blow
# throws them (whip); they fall back and settle. Legs, floor and lens push them away. Nothing here is a body and nothing touches the fight.

# pull = how hard a chain goes back to its drawn shape, air = how much speed it loses, fall = weight, swing = how far it may leave its shape (degrees)
const KINDS: Dictionary = {
	"CoatSkirt": {"pull": 20.0, "air": 15.0, "fall": 9.0, "swing": 36.0, "legs": true, "whip": 1.0},
	"Flap": {"pull": 18.0, "air": 14.0, "fall": 9.0, "swing": 40.0, "legs": true, "whip": 0.9},
	"Strap": {"pull": 11.0, "air": 8.0, "fall": 10.0, "swing": 50.0, "legs": true, "whip": 1.5},
	"HairTail": {"pull": 11.0, "air": 9.0, "fall": 7.0, "swing": 46.0, "legs": false, "whip": 1.6},
	"HairTop": {"pull": 90.0, "air": 16.0, "fall": 0.5, "swing": 24.0, "legs": false, "whip": 1.4},
	"HairLock": {"pull": 110.0, "air": 18.0, "fall": 0.5, "swing": 20.0, "legs": false, "whip": 0.8},
}
const LEGS: Array = [["Hip_L", "Knee_L", 0.105], ["Knee_L", "Foot_L", 0.085], ["Hip_R", "Knee_R", 0.105], ["Knee_R", "Foot_R", 0.085]]
const STEP: float = 1.0 / 120.0
const JUMP: float = 1.6      # metres in one picture: that was a teleport, the cloth comes along
const LENS: float = 0.8      # metres kept free round the camera
const DRAWN: float = 1.0 / 12.0
const Motion := preload("res://motion.gd")

class Chain:
	var kind: Dictionary
	var bones: PackedInt32Array
	var parent: int
	var axis: PackedVector3Array # joint -> next joint, in the bone's own frame
	var cur: PackedVector3Array
	var old: PackedVector3Array
	var out: Array[Quaternion]
	var shown: Array[Quaternion]
	var was := Transform3D.IDENTITY
	var beside: Chain = null     # the chain whose swing it shares, so a panel stays one cloth
	var follow: float = 0.0
	var spot: PackedVector3Array  # where the drawn shape would have each point now
	var ready: bool = false

var chains: Array[Chain] = []
var data_store: Node = null
var updraft: float = 0.0           # metres per second squared the air pulls cloth and hair up (a held blast)
var _left: float = 0.0
var _hold: float = 0.0
var _legs: Array = []

func setup(skel: Skeleton3D, ds: Node) -> void:
	name = "TargetCloth"
	data_store = ds
	add_to_group("target_cloth")
	var by_name: Dictionary = {}
	for b in range(skel.get_bone_count()):
		var bone_name: String = skel.get_bone_name(b)
		if not bone_name.ends_with("_0"):
			continue
		for key in KINDS:
			if bone_name.begins_with(key):
				var c := Chain.new()
				c.kind = KINDS[key]
				c.parent = skel.get_bone_parent(b)
				var stem: String = bone_name.trim_suffix("0")
				var i: int = 0
				while skel.find_bone(stem + str(i)) >= 0:
					c.bones.append(skel.find_bone(stem + str(i)))
					i += 1
				for k in range(c.bones.size()):
					c.axis.append(skel.get_bone_rest(c.bones[k + 1]).origin if k + 1 < c.bones.size() else c.axis[k - 1])
				c.cur.resize(c.bones.size())
				c.old.resize(c.bones.size())
				c.spot.resize(c.bones.size())
				for k in range(c.bones.size()):
					c.out.append(skel.get_bone_rest(c.bones[k]).basis.get_rotation_quaternion())
				c.shown = c.out.duplicate()
				chains.append(c)
				by_name[stem.trim_suffix("_")] = c
				break
	for stem in by_name: # CoatSkirt_La | Lb | Lc: the outer two go with the middle one, the side panels a little with the back
		var last: String = String(stem).right(1)
		if String(stem).begins_with("CoatSkirt"):
			(by_name[stem] as Chain).beside = by_name.get(String(stem).left(-1) + "b") if last != "b" else (by_name.get("CoatSkirt_Bb") if stem != "CoatSkirt_Bb" else null)
			(by_name[stem] as Chain).follow = 0.10 if last != "b" else 0.03
	chains.sort_custom(func(a: Chain, b: Chain) -> bool: return a.follow < b.follow) # leaders first
	for leg in LEGS:
		var a: int = skel.find_bone(leg[0])
		var z: int = skel.find_bone(leg[1])
		if a >= 0 and z >= 0:
			_legs.append([a, z, leg[2], Vector3.ZERO, Vector3.ZERO, 0.0])

func joints() -> int:
	var n: int = 0
	for c in chains:
		n += c.bones.size()
	return n

func rest() -> void:
	for c in chains:
		c.ready = false

# A blow: everything flies along `way` (world, metres per second), the ends the most.
func whip(way: Vector3) -> void:
	var share: float = _tune("target_cloth_whip", 1.0)
	for n in range(chains.size()):
		var c: Chain = chains[n]
		for k in range(c.cur.size()):
			var up: float = 0.35 + 0.25 * sin(float(n) * 2.4)
			c.old[k] -= (way + Vector3.UP * way.length() * up) * STEP * share * float(c.kind["whip"]) * (0.45 + 0.55 * float(k + 1) / float(c.cur.size()))

func _tune(key: String, fallback: float) -> float:
	return data_store.tuning_get(key, fallback) if data_store != null else fallback

func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or chains.is_empty():
		return
	var place: Transform3D = skel.global_transform
	var size_k: float = place.basis.get_scale().x
	for leg in _legs:
		leg[3] = place * skel.get_bone_global_pose(leg[0]).origin
		leg[4] = place * skel.get_bone_global_pose(leg[1]).origin
		leg[5] = float(leg[2]) * size_k
	var cam: Camera3D = get_viewport().get_camera_3d()
	var lens: Vector3 = cam.global_position if cam != null else Vector3(0.0, 1.0e6, 0.0)
	var now: Array[Transform3D] = []
	for c in chains:
		var at: Transform3D = place * skel.get_bone_global_pose(c.parent)
		if not c.ready or at.origin.distance_to(c.was.origin) > JUMP:
			_lay(skel, c, at)
		now.append(at)
	_left = minf(_left + delta, 0.1)
	var steps: int = int(_left / STEP)
	_left -= float(steps) * STEP
	for s in range(steps):
		var t: float = float(s + 1) / float(steps)
		for n in range(chains.size()):
			var c: Chain = chains[n]
			_swing(skel, c, c.was.interpolate_with(now[n], t), lens, place.origin.y)
	for n in range(chains.size()):
		if steps > 0:
			chains[n].was = now[n]
	# Drawn like the poses: a new picture of the cloth twelve times a second, or every frame.
	_hold += delta
	var fresh: bool = _tune("target_cloth_step", 1.0) < 0.5 or Motion.per_s > Motion.DRAWN
	if _hold >= DRAWN:
		_hold = fmod(_hold, DRAWN)
		fresh = true
	for c in chains:
		for k in range(c.bones.size()):
			if fresh:
				c.shown[k] = c.out[k]
			skel.set_bone_pose_rotation(c.bones[k], c.shown[k])

# Puts a chain where its drawn shape is, at rest.
func _lay(skel: Skeleton3D, c: Chain, at: Transform3D) -> void:
	var shift: Vector3 = at.origin - c.was.origin
	if c.ready: # a teleport: it comes along as it hangs
		for k in range(c.cur.size()):
			c.cur[k] += shift
			c.old[k] += shift
	else:
		var x: Transform3D = at
		for k in range(c.bones.size()):
			x = x * skel.get_bone_rest(c.bones[k])
			c.cur[k] = x * c.axis[k]
			c.old[k] = c.cur[k]
	c.was = at
	c.ready = true

func _swing(skel: Skeleton3D, c: Chain, at: Transform3D, lens: Vector3, ground: float) -> void:
	var keep: float = exp(-float(c.kind["air"]) * STEP)
	var pull: float = float(c.kind["pull"]) * STEP * _tune("target_cloth_pull", 1.0)
	var limit: float = deg_to_rad(float(c.kind["swing"]))
	var parent: Transform3D = at
	for k in range(c.bones.size()):
		var base: Transform3D = parent * skel.get_bone_rest(c.bones[k])
		var drawn: Vector3 = base.basis * c.axis[k]
		var reach: float = maxf(drawn.length(), 0.0001)
		var p: Vector3 = c.cur[k]
		c.spot[k] = base.origin + drawn
		var next: Vector3 = p + (p - c.old[k]) * keep + Vector3.UP * (updraft * (0.75 + 0.25 * sin(float(Engine.get_process_frames()) * 0.31 + float(k) * 1.3 + base.origin.x * 9.0)) - float(c.kind["fall"])) * STEP * STEP + (base.origin + drawn - p) * pull * 0.12
		if c.beside != null: # it shares the swing of its neighbour
			next += ((c.beside.cur[k] - c.beside.spot[k]) - (next - base.origin - drawn)) * c.follow
		var speed: Vector3 = next - p
		var touched: bool = false
		if bool(c.kind["legs"]):
			for leg in _legs:
				var q: Vector3 = Geometry3D.get_closest_point_to_segment(next, leg[3], leg[4])
				var off: Vector3 = next - q
				if off.length_squared() < float(leg[5]) * float(leg[5]):
					var way: Vector3 = off if off.length_squared() > 1.0e-6 else drawn
					way += (base.origin + drawn - q) * 0.4 # out on the side where the cloth belongs
					way = way.normalized()
					next = q + way * float(leg[5])
					speed -= way * speed.dot(way) # a leg stops the cloth, it does not throw it: the push out must not turn into speed
					touched = true
		var from_lens: Vector3 = next - lens
		if from_lens.length_squared() < LENS * LENS:
			next = lens + from_lens.normalized() * LENS
		next.y = maxf(next.y, ground + 0.03)
		var dir: Vector3 = (next - base.origin).normalized()
		var straight: Vector3 = drawn / reach
		var bend: float = straight.angle_to(dir)
		if bend > limit:
			dir = straight.slerp(dir, limit / bend).normalized() if bend < PI - 0.01 else straight
			speed = Vector3.ZERO
			touched = true
		c.cur[k] = base.origin + dir * reach
		c.old[k] = c.cur[k] - speed * 0.7 if touched else p
		var turned := Basis(Quaternion(straight, dir)) * base.basis
		c.out[k] = (parent.basis.orthonormalized().inverse() * turned.orthonormalized()).get_rotation_quaternion()
		parent = Transform3D(turned, base.origin)
