extends RefCounted

# Asks Android for a screen refresh rate. It goes through the game's own drawing
# surface (Surface.setFrameRate, Android 11+) because that needs method calls only.
# It is only a request: callers read the screen's rate afterwards to see whether
# Android actually switched. Off Android it does nothing.

# Higher than any phone panel, so Android picks the fastest mode it has.
const HIGHEST: float = 165.0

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
	var apply := func() -> void:
		var window: Object = activity.call("getWindow")
		if window != null:
			_apply_to(window.call("getDecorView"), hz, 0)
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
			surface.call("setFrameRate", hz, 0)
	elif kind.ends_with("Layout") or kind.ends_with("DecorView"):
		for i in range(int(view.call("getChildCount"))):
			_apply_to(view.call("getChildAt", i), hz, depth + 1)
