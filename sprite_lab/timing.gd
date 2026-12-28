extends RefCounted

# Uneven timing for clips that were drawn with frozen holds. At 60 poses a second a pose that stands for five drawings looks like a stuck film; a drawn fighter
# never stops, he settles: a little past the pose, back, and slowly on towards the next one. The clip keeps its length, its drawings and its contact: only the
# drawings inside a hold are changed, and never one up to the contact. Feet and hips stay, so nobody slides. The keys are changed in place and put back by undo().
const LEAST: int = 2                 # a hold of fewer drawings is left alone
const PAST: float = 0.055            # how far past the pose, as a share of the way he came
const PAST_MAX: float = 7.0          # degrees
const ON: float = 0.16               # how far towards the next pose at the end of the hold, as a share of that way
const ON_MAX: float = 9.0
const WEIGHT: Dictionary = {"Spine": 0.5, "ChestLow": 0.6, "Chest": 0.7, "Neck": 0.9, "Head": 1.0, "LeftShoulder": 0.8, "RightShoulder": 0.8, "Arm_L": 1.0, "Arm_R": 1.0, "Elbow_L": 1.0, "Elbow_R": 1.0, "Hand_L": 1.15, "Hand_R": 1.15}
var _was: Array = []                 # [animation, track, key, value]
var _done: Dictionary = {}
var changed: Dictionary = {}         # clip -> drawings that no longer stand

func apply(lib: AnimationLibrary, much: float = 1.0) -> void: # several fighters may share one library: call undo() first, then this once for each
	if much <= 0.0:
		return
	for clip in lib.get_animation_list():
		if not str(clip).ends_with("_fpp") and not str(clip).begins_with("grab") and not str(clip).begins_with("held"):
			_clip(str(clip), lib.get_animation(clip), much)

func undo() -> void:
	for w in _was:
		(w[0] as Animation).track_set_key_value(w[1], w[2], w[3])
	_was.clear()
	_done.clear()
	changed.clear()

func _clip(clip: String, a: Animation, much: float) -> void:
	if _done.has(a): # two libraries may hold the same clip
		return
	_done[a] = true
	var tracks: Array = []           # [track, weight]
	var body: Array = []
	var n: int = 0
	for t in range(a.get_track_count()):
		if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone: String = str(a.track_get_path(t)).get_slice(":", 1)
		n = maxi(n, a.track_get_key_count(t))
		body.append(t)
		if WEIGHT.has(bone):
			tracks.append([t, float(WEIGHT[bone])])
	if n < 4 or tracks.is_empty():
		return
	for t in body:
		if a.track_get_key_count(t) != n:
			return # not one key a drawing: not one of these clips
	var moves := PackedFloat32Array() # how much the whole body turns from drawing i to i + 1, in degrees
	for i in range(n - 1):
		var most: float = 0.0
		for t in body:
			most = maxf(most, rad_to_deg((a.track_get_key_value(t, i) as Quaternion).angle_to(a.track_get_key_value(t, i + 1))))
		moves.append(most)
	var first: int = int(a.get_meta("contact", -1)) + 1
	var i: int = maxi(first, 0)
	while i < n - 1:
		if moves[i] > 0.6:
			i += 1
			continue
		var j: int = i
		while j < n - 1 and moves[j] <= 0.6:
			j += 1
		if j - i >= LEAST:
			for pair in tracks:
				_hold(a, pair[0], i, j, n, float(pair[1]) * much)
			changed[clip] = int(changed.get(clip, 0)) + j - i
		i = j + 1

# Drawings i..j show one pose. i stays as drawn (he arrives), then past it, back, and on.
func _hold(a: Animation, t: int, i: int, j: int, n: int, much: float) -> void:
	var pose: Quaternion = a.track_get_key_value(t, i)
	var came := Quaternion.IDENTITY
	if i > 0:
		came = pose * (a.track_get_key_value(t, i - 1) as Quaternion).inverse()
	var next: Quaternion = pose
	for k in range(j + 1, mini(j + 9, n)): # a third of a second ahead at most
		next = a.track_get_key_value(t, k)
		if rad_to_deg(pose.angle_to(next)) > 4.0:
			break
	var goes: Quaternion = next * pose.inverse()
	for k in range(i + 1, j + 1):
		var s: float = float(k - i)
		var u: float = s / float(j - i)
		var past: float = sin(minf(s / 3.0, 1.0) * PI) * PAST + (0.35 * PAST * exp(-s * 0.6))
		var on: float = ON * u * u
		_was.append([a, t, k, a.track_get_key_value(t, k)])
		a.track_set_key_value(t, k, (_part(goes, on * much, ON_MAX * much) * _part(came, past * much, PAST_MAX * much) * pose).normalized())

static func _part(q: Quaternion, share: float, most: float) -> Quaternion:
	if q.w < 0.0:
		q = -q
	var axis := Vector3(q.x, q.y, q.z)
	if axis.length() < 0.0003:
		return Quaternion.IDENTITY
	return Quaternion(axis.normalized(), clampf(2.0 * atan2(axis.length(), q.w) * share, -deg_to_rad(most), deg_to_rad(most)))
