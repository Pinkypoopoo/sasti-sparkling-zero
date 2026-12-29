extends RefCounted

# What the robot asks Android: how warm the phone is, whether a volume key was pressed, and to start the app again. Method calls only, no permission needed.
# On a PC every answer is "do not know" (-1).
const STREAM_MUSIC: int = 3
const TRYING: String = "user://robot/asking_android" # it stands only while the first questions are asked: if the app died of them, it never asks again
static var _audio: Object = null
static var _power: Object = null
static var _battery: Object = null
static var _asked: bool = false

static func _ask() -> void:
	if _asked:
		return
	_asked = true
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return
	if FileAccess.file_exists(TRYING):
		print("ROBOT_PHONE_SIDE off: the app died here once")
		return
	DirAccess.make_dir_recursive_absolute("user://robot")
	FileAccess.open(TRYING, FileAccess.WRITE).store_string("1")
	var app: Object = Engine.get_singleton("AndroidRuntime").call("getApplicationContext")
	if app != null:
		_audio = app.call("getSystemService", "audio")
		_power = app.call("getSystemService", "power")
		_battery = app.call("getSystemService", "batterymanager")
	print("ROBOT_PHONE_SIDE volume %d, heat %s" % [volume(), heat()])
	DirAccess.remove_absolute(TRYING)

static func volume() -> int:
	_ask()
	return int(_audio.call("getStreamVolume", STREAM_MUSIC)) if _audio != null else -1

# status: 0 cool, 1 light, 2 moderate, 3 severe (Android slows the phone down) ... room: 1.0 = the point where it gets slowed down. charge in %.
static func heat() -> Dictionary:
	_ask()
	var out: Dictionary = {"status": -1, "room": -1.0, "charge": -1, "charging": -1}
	if _power != null:
		out["status"] = int(_power.call("getCurrentThermalStatus"))
		var room: Variant = _power.call("getThermalHeadroom", 0)
		out["room"] = snappedf(float(room), 0.01) if room != null and not is_nan(float(room)) else -1.0
	if _battery != null:
		out["charge"] = int(_battery.call("getIntProperty", 4))
		out["charging"] = 1 if bool(_battery.call("isCharging")) else 0
	return out

# True when Android was asked; the app is gone a moment later.
static func start_again() -> bool:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return false
	var phoenix: JavaClass = JavaClassWrapper.wrap("org.godotengine.godot.utils.ProcessPhoenix")
	if phoenix == null:
		return false
	phoenix.triggerRebirth(Engine.get_singleton("AndroidRuntime").getActivity())
	return true
