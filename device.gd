extends RefCounted

# Is this an iPad or iPhone? What exists for Android only (vibration, APK updates, leaving the app) asks here first and does nothing there.
# Two do not ask: display_refresh.gd looks for Android's own runtime, and ota.gd checks for itself, because it runs before a patch is
# mounted and phones would keep an old copy of this file. SSZ_PRETEND_OS=iOS lets a PC and the gate (ios_test.gd) act as an iPad.

static func ios() -> bool:
	return OS.get_name() == "iOS" or OS.get_environment("SSZ_PRETEND_OS") == "iOS"
