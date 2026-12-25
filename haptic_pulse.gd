extends RefCounted

# The phone's vibration. vibrate() in character_body_3d.gd is the only caller and this is the only file that vibrates.
# One pulse at a time: while one runs, an equal or weaker hit stays silent and a stronger one takes over, so fast hits never
# melt into one long buzz. Real time: neither hitstop nor the KO slow motion stretches a pattern.
# Lengths and strength are Tab 8 sliders (haptic_* in combat_data.gd); haptics_enabled is the player's VIBRATION switch.
# Android only: iPads have no motor, so on iOS nothing is asked of the system at all.

const StallLog := preload("res://stall_log.gd")
const Device := preload("res://device.gd")
const RANK: Dictionary = {"light": 1, "heavy": 2, "parry": 3, "ko": 4}
const EVENTS: Dictionary = {"light": "light_hit", "heavy": "heavy_hit", "parry": "parry", "ko": "ko"}
const PARRY_GAP_MS: int = 45
const KO_GAP_MS: int = 60
const LATE_MS: int = 100 # a second beat that a pause or a hitch held up for longer is dropped

var vibrate: Callable = Input.vibrate_handheld # the gate listens here
var _beats: Array[Vector2i] = [] # (start, length) in ms
var _strength: float = 1.0
var _rank: int = 0
var _ends_ms: int = 0

# Light and heavy are one beat, a parry is two equal ticks, a KO is short then long.
static func pattern(kind: String, ms: int) -> Array[Vector2i]:
	if kind == "parry":
		return [Vector2i(0, ms), Vector2i(ms + PARRY_GAP_MS, ms)]
	if kind == "ko":
		return [Vector2i(0, ms >> 1), Vector2i((ms >> 1) + KO_GAP_MS, ms)]
	return [Vector2i(0, ms)]

func play(kind: String, data: Node, now: int = Time.get_ticks_msec()) -> void:
	if Device.ios() or not RANK.has(kind) or not data.tuning_bool("haptics_enabled", true):
		return
	var rank: int = RANK[kind]
	if now < _ends_ms and rank <= _rank:
		return
	var ms: int = int(data.tuning_get("haptic_%s_ms" % kind, 18.0))
	if ms <= 0:
		return
	var event: Dictionary = CombatData.get_feel_event(EVENTS[kind])
	_strength = clampf(float(event["haptic_strength"]) * data.tuning_get("haptic_strength", 1.0), 0.0, 1.0)
	_rank = rank
	_beats = pattern(kind, ms)
	for i in range(_beats.size()):
		_beats[i].x += now
	_ends_ms = _beats[-1].x + _beats[-1].y
	tick(now)

func tick(now: int = Time.get_ticks_msec()) -> void:
	while not _beats.is_empty() and now >= _beats[0].x:
		var beat: Vector2i = _beats.pop_front()
		if now - beat.x <= LATE_MS:
			var t0: int = Time.get_ticks_usec()
			vibrate.call(beat.y, _strength)
			if StallLog.on:
				StallLog.add("vibration", t0)
				StallLog.note("vibration")
