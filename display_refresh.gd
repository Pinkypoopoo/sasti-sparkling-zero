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
static var surfaces: int = 0                       # how many drawing surfaces the last request reached; 0 = it went nowhere, ask again
static var rates := PackedFloat32Array()           # what the panel itself can do, whatever Android gives this app at the moment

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
		surfaces = 0
		if window != null:
			_apply_to(window.call("getDecorView"), hz, 0)
		last_note = "asked %.0f Hz (%s)%s" % [asked_hz, "3-arg, change always" if _api_level() >= 31 else "2-arg", "" if surfaces > 0 else ", no surface yet"]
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
		_read_rates(view)
		if hz >= HIGHEST and not rates.is_empty(): # the panel's own fastest rate, not a number it does not have
			hz = highest_rate()
			asked_hz = hz
		if surface != null and bool(surface.call("isValid")):
			surfaces += 1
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

static func _read_rates(view: Object) -> void:
	var display: Object = view.call("getDisplay")
	var got: Variant = display.call("getSupportedRefreshRates") if display != null else null
	if got is PackedFloat32Array:
		rates = got

static func highest_rate() -> float:
	var best: float = 0.0
	for one in rates:
		best = maxf(best, one)
	return best

# Android release number from OS.get_version() ("12", "13", "14"...) mapped to its API level.
static func _api_level() -> int:
	var major: int = int(OS.get_version().get_slice(".", 0))
	if major <= 0:
		return 0
	return major + 19 if major >= 12 else 30

# One line for the benchmark card: what was asked and what the screen reports now.
static func report() -> String:
	var able: Array = Array(rates).map(func(r: float) -> int: return roundi(r))
	able.sort()
	return "%s; Android gives this app %.0f Hz (panel: %s)" % [last_note, current_hz(), "not known" if able.is_empty() else ", ".join(able.map(func(r: int) -> String: return str(r)))]
