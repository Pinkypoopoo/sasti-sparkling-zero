extends RefCounted

# Asks Android for a screen refresh rate. It goes through the game's own drawing
# surface (Surface.setFrameRate, Android 11+) because that needs method calls only.
# It is only a request: callers read the screen's rate afterwards to see whether
# Android actually switched. Off Android it does nothing.

# Higher than any phone panel, so Android picks the fastest mode it has.
const HIGHEST: float = 165.0

# What the last request did, for the benchmark card and the log: "asked 165 Hz (3-arg), screen 60 Hz".
static var last_note: String = "no request yet"
static var asked_hz: float = 0.0

static func current_hz() -> float:
	var hz: float = DisplayServer.screen_get_refresh_rate()
	return hz if hz > 1.0 else 60.0

static func request(hz: float) -> bool:
	if not Engine.has_singleton("AndroidRuntime"):
		return false
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	var activity: Object = runtime.call("getActivity")
	if activity == null:
		return false
	asked_hz = hz
	var apply := func() -> void:
		var window: Object = activity.call("getWindow")
		if window != null:
			_apply_to(window.call("getDecorView"), hz, 0)
		last_note = "asked %.0f Hz (%s)" % [hz, "3-arg, change always" if _api_level() >= 31 else "2-arg"]
		print("REFRESH_REQUEST ", last_note)
	activity.call("runOnUiThread", runtime.call("createRunnableFromGodotCallable", apply))
	return true

# Only layouts are searched: calling a child method on a plain view is an error.
static func _apply_to(view: Object, hz: float, depth: int) -> void:
	if view == null or depth > 8:
		return
	var kind: String = str((view.call("getClass") as Object).call("getName"))
	if kind.contains("RenderView") or kind.ends_with("SurfaceView"):
		var holder: Object = view.call("getHolder")
		var surface: Object = holder.call("getSurface") if holder != null else null
		if surface != null and bool(surface.call("isValid")):
			# Android 12+: the third argument lets the system change modes even when it
			# would have to leave the current mode group (CHANGE_FRAME_RATE_ALWAYS = 1);
			# MIUI ignores the two-argument form on many panels.
			if _api_level() >= 31:
				surface.call("setFrameRate", hz, 0, 1)
			else:
				surface.call("setFrameRate", hz, 0)
	elif kind.ends_with("Layout") or kind.ends_with("DecorView"):
		for i in range(int(view.call("getChildCount"))):
			_apply_to(view.call("getChildAt", i), hz, depth + 1)

# Android release number from OS.get_version() ("12", "13", "14"...) mapped to its API level.
static func _api_level() -> int:
	var major: int = int(OS.get_version().get_slice(".", 0))
	if major <= 0:
		return 0
	return major + 19 if major >= 12 else 30

# One line for the benchmark card: what was asked and what the screen reports now.
static func report() -> String:
	return "%s; screen now %.0f Hz (panel max %.0f)" % [last_note, current_hz(), maxf(current_hz(), DisplayServer.screen_get_refresh_rate())]
