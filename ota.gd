extends RefCounted
# In-game OTA patches (debug builds only). A patch is a .pck with the files that changed since the APK it names as its
# base (tools/export_patch.sh), mounted over the APK's own pack with load_resource_pack(replace_files = true), so one sideloaded APK keeps taking new commits. Pure helpers: the
# boot scene (boot.gd), the Tab 8 row (dev_studio.gd) and the headless gate (ota_test.gd) all go through here.
#
# State file user://ota_state.json:
#   active    {commit, seq, file, sha256, size, base}   the pack mounted at boot ({} = the bundled build)
#   previous  {...}                          the last pack that was confirmed good before `active` was staged
#   unconfirmed  boots of `active` that did not reach 3 s of play; 2 = roll back to the bundled build
#   bad       commits that were rolled back (never offered again)

const MAIN_SCENE: String = "res://character_movement_test.tscn"
const BUILD_PATH: String = "res://build_id.json"
# Where the state and packs live; the headless gate points these at scratch paths.
static var state_path: String = "user://ota_state.json"
static var pack_dir: String = "user://ota"
# 30: more than are ever kept (3 patches, up to 5 APKs), because the list is not in date order and the newest could be the last one.
const RELEASES_API: String = "https://api.github.com/repos/Pinkypoopoo/sasti-sparkling-zero/releases?per_page=30"
const RELEASES_PAGE: String = "https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases"
const MANIFEST_ASSET: String = "manifest.json"
const MAX_UNCONFIRMED: int = 2
const CONFIRM_AFTER_S: float = 3.0

# What this APK was built from. boot.gd calls this before any pack is mounted and keeps the answer in Engine meta,
# because after a mount res://build_id.json shows the patch.
static func apk_build() -> Dictionary:
	if Engine.has_meta("ota_apk_build"):
		return Engine.get_meta("ota_apk_build") as Dictionary
	return read_build(BUILD_PATH)

static func remember_apk_build() -> void:
	if not Engine.has_meta("ota_apk_build"):
		var build: Dictionary = read_build(BUILD_PATH)
		# Desktop rehearsal of a phone: SSZ_OTA_APK / SSZ_OTA_SEQ say which APK and commit order this "install" is.
		if OS.get_environment("SSZ_OTA_APK") != "":
			build["apk"] = OS.get_environment("SSZ_OTA_APK")
			build["hash"] = OS.get_environment("SSZ_OTA_APK")
			build["seq"] = int(OS.get_environment("SSZ_OTA_SEQ"))
		Engine.set_meta("ota_apk_build", build)

static func read_build(path: String) -> Dictionary:
	var json := JSON.new()
	if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return json.data as Dictionary if json.data is Dictionary else {}

# Commit this APK identifies as (patches name their base by it).
static func apk_id(build: Dictionary) -> String:
	return str(build.get("apk", build.get("hash", "")))

static func enabled() -> bool:
	if OS.get_environment("SSZ_OTA") == "0":
		return false
	if not OS.is_debug_build():
		return false
	return OS.has_feature("android") or OS.get_environment("SSZ_OTA") == "1"

static func default_state() -> Dictionary:
	return {"active": {}, "previous": {}, "unconfirmed": 0, "bad": [], "auto": true}

static func load_state() -> Dictionary:
	var state: Dictionary = default_state()
	var json := JSON.new()
	var parsed: Variant = json.data if FileAccess.file_exists(state_path) and json.parse(FileAccess.get_file_as_string(state_path)) == OK else null
	if parsed is Dictionary:
		for k in state.keys():
			var value: Variant = (parsed as Dictionary).get(k)
			if state[k] is int and value is float:
				value = int(value) # JSON has no whole numbers: until this line the count of failed starts was always read as 0
			if typeof(value) == typeof(state[k]):
				state[k] = value
	return state

static func save_state(state: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(state_path).get_base_dir())
	var f: FileAccess = FileAccess.open(state_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(state, "\t"))
		f.close()

# A manifest is trusted only with every field present and sane.
static func parse_manifest(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var m: Dictionary = json.data
	for k in ["commit", "base_apk", "sha256", "size", "file", "seq"]:
		if not m.has(k):
			return {}
	if str(m["sha256"]).length() != 64 or int(m["size"]) <= 0 or not str(m["file"]).ends_with(".pck") or "/" in str(m["file"]):
		return {}
	return m

# "update" | "new_apk" | "current" | "skip" (rolled back before)
static func decide(manifest: Dictionary, build: Dictionary, state: Dictionary) -> String:
	if manifest.is_empty():
		return "current"
	# Not newer than the APK itself: nothing in it for us, whichever APK it was made for.
	if int(manifest["seq"]) <= int(build.get("seq", 0)):
		return "current"
	if str(manifest["base_apk"]) != apk_id(build):
		return "new_apk"
	if (state["bad"] as Array).has(str(manifest["commit"])):
		return "skip"
	if int(manifest["seq"]) > current_seq(build, state):
		return "update"
	return "current"

# One log line for every boot check, so no path is silent: fetch error (network / releases / manifest), the verdict
# (update / current / new_apk / skip) and the numbers it was decided from.
static func check_summary(fetched: Dictionary, verdict: String, build: Dictionary, state: Dictionary) -> String:
	var head: String = "OTA_BOOT check: apk=%s apk_seq=%d active_seq=%d" % [apk_id(build), int(build.get("seq", 0)), current_seq(build, state)]
	if not bool(fetched.get("ok", false)):
		return "%s fetch=FAILED error=%s verdict=%s" % [head, str(fetched.get("error", "?")), verdict]
	var m: Dictionary = fetched["manifest"]
	var release: String = str((fetched.get("release", {}) as Dictionary).get("tag_name", "?"))
	var why: String = ""
	match verdict:
		"current":
			why = " (manifest seq not newer than ours)"
		"new_apk":
			why = " (manifest base_apk %s differs from ours)" % str(m.get("base_apk", "?"))
		"skip":
			why = " (commit is on the bad list)"
	return "%s fetch=ok release=%s manifest=%s manifest_seq=%d base_apk=%s verdict=%s%s" % [head, release, str(m.get("commit", "?")), int(m.get("seq", 0)), str(m.get("base_apk", "?")), verdict, why]

static func current_seq(build: Dictionary, state: Dictionary) -> int:
	var active: Dictionary = state["active"]
	return int(active.get("seq", 0)) if not active.is_empty() else int(build.get("seq", 0))

static func pack_path(file: String) -> String:
	return "%s/%s" % [pack_dir, file]

static func verify_file(path: String, manifest: Dictionary) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var length: int = f.get_length()
	f.close()
	return length == int(manifest["size"]) and FileAccess.get_sha256(path) == str(manifest["sha256"])

# Makes a downloaded and verified pack the active one. The pack that was active and confirmed becomes `previous`.
static func stage(state: Dictionary, manifest: Dictionary) -> void:
	var old: Dictionary = state["active"]
	if not old.is_empty() and int(state["unconfirmed"]) == 0:
		state["previous"] = old
	state["active"] = {"commit": str(manifest["commit"]), "seq": int(manifest["seq"]), "file": str(manifest["file"]), "sha256": str(manifest["sha256"]), "size": int(manifest["size"]), "base": str(manifest["base_apk"])}
	state["unconfirmed"] = 0
	prune(state)

# Keeps only the packs the state refers to; what a cut-off download left behind goes too.
static func prune(state: Dictionary) -> void:
	var keep: Array = []
	for k in ["active", "previous"]:
		if not (state[k] as Dictionary).is_empty():
			keep.append(str((state[k] as Dictionary)["file"]))
	var dir: DirAccess = DirAccess.open(pack_dir)
	if dir == null:
		return
	for fname in dir.get_files():
		if (fname.ends_with(".pck") or fname.ends_with(".pck.part")) and not keep.has(fname):
			dir.remove(fname)

# Boot guard, before anything is mounted: two boots in a row that never reached 3 s of play drop the active pack.
static func boot_guard(state: Dictionary) -> bool:
	if (state["active"] as Dictionary).is_empty() or int(state["unconfirmed"]) < MAX_UNCONFIRMED:
		return false
	(state["bad"] as Array).append(str((state["active"] as Dictionary)["commit"]))
	state["active"] = {}
	state["unconfirmed"] = 0
	save_state(state)
	return true

# A patch holds only the files that changed since its base APK, so it fits that APK alone. After a newer APK was sideloaded a
# stored patch of the old one must not mount. Entries saved before "base" existed were full packs: they still may.
static func fits(entry: Dictionary, build: Dictionary) -> bool:
	return str(entry.get("base", "")) in ["", apk_id(build)]

# A newer APK was installed over an older one: the old one's patches go, and the space they take. The APKs up to b2da901 saved no "base"
# with a patch, so the order number tells: a patch is always newer than the APK it was made for. Returns the commits dropped.
static func drop_stale(state: Dictionary, build: Dictionary) -> PackedStringArray:
	var gone := PackedStringArray()
	for k in ["active", "previous"]:
		var entry: Dictionary = state[k]
		if entry.is_empty() or (fits(entry, build) and int(entry.get("seq", 0)) > int(build.get("seq", 0))):
			continue
		gone.append(str(entry.get("commit", "?")))
		state[k] = {}
		if k == "active":
			state["unconfirmed"] = 0
	if not gone.is_empty():
		save_state(state)
		prune(state)
	return gone

# Mounts the active pack (counting the boot as unconfirmed until the game has run for a while).
static func mount_active(state: Dictionary) -> bool:
	var active: Dictionary = state["active"]
	if active.is_empty():
		return false
	if not fits(active, apk_build()):
		print("OTA_BOOT dropped patch %s: made for apk %s" % [str(active["commit"]), str(active["base"])])
		state["active"] = {}
		save_state(state)
		return false
	var path: String = pack_path(str(active["file"]))
	if not verify_file(path, active):
		state["active"] = {}
		save_state(state)
		return false
	state["unconfirmed"] = int(state["unconfirmed"]) + 1
	save_state(state)
	return ProjectSettings.load_resource_pack(path, true)

static func confirm() -> void:
	var state: Dictionary = load_state()
	if int(state["unconfirmed"]) != 0:
		state["unconfirmed"] = 0
		save_state(state)

# Tab 8 Roll back: to the previous good pack when there is one, otherwise to the bundled build. Takes effect on the next start.
static func roll_back(state: Dictionary, build: Dictionary = apk_build()) -> String:
	var active: Dictionary = state["active"]
	if not active.is_empty():
		(state["bad"] as Array).append(str(active["commit"]))
	var prev: Dictionary = state["previous"] if fits(state["previous"] as Dictionary, build) else {}
	state["active"] = prev
	state["previous"] = {}
	state["unconfirmed"] = 0
	save_state(state)
	prune(state)
	return str(prev["commit"]) if not prev.is_empty() else "bundled"

static func build_label(build: Dictionary, state: Dictionary) -> String:
	if OS.get_name() == "iOS" or OS.get_environment("SSZ_PRETEND_OS") == "iOS": # never patched there: enabled() is for Android
		return "ipa %s" % apk_id(build).left(7)
	var patch: String = str((state["active"] as Dictionary).get("commit", "")) if not (state["active"] as Dictionary).is_empty() else ""
	return "apk %s%s" % [apk_id(build).left(7), (" + patch " + patch.left(7)) if patch != "" else " (no patch)"]

static func megabytes(bytes: int) -> String:
	return "%.1f MB" % (float(bytes) / 1048576.0)

# Picks the newest release that carries a manifest asset out of the GitHub releases list.
# The GitHub list is not in date order (an old patch can come first), so take the manifest release with the newest
# published_at (ISO strings sort), the first one winning a tie.
static func pick_release(releases: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_time: String = ""
	for r in releases:
		if not (r is Dictionary):
			continue
		var when: String = str((r as Dictionary).get("published_at", (r as Dictionary).get("created_at", "")))
		for a in ((r as Dictionary).get("assets", []) as Array):
			if str((a as Dictionary).get("name", "")) == MANIFEST_ASSET:
				if best.is_empty() or when > best_time:
					best = {"release": r, "manifest_url": str((a as Dictionary).get("browser_download_url", ""))}
					best_time = when
				break
	return best

# Where the APK a patch was made for can be downloaded (the patch's own release page has no APK).
static func apk_page(manifest: Dictionary) -> String:
	return "%s/tag/apk-%s" % [RELEASES_PAGE, str(manifest.get("base_apk", ""))]

static func asset_url(release: Dictionary, file: String) -> String:
	for a in (release.get("assets", []) as Array):
		if str((a as Dictionary).get("name", "")) == file:
			return str((a as Dictionary).get("browser_download_url", ""))
	return ""

# OTA-2: the Tab 8 "auto_update" switch lives in the OTA state file too, because boot runs before the profile loads.
static func auto_update(state: Dictionary) -> bool:
	return bool(state.get("auto", true))

static func set_auto_update(on: bool) -> void:
	var state: Dictionary = load_state()
	state["auto"] = on
	save_state(state)
