extends SceneTree
# Gate [23]: OTA patches. Usage: godot --headless --path . --script res://ota_test.gd -- <patch.pck> <expected build hash>
# The patch was exported by verify.sh with a different build id; mounting it must change what res://build_id.json says.

const Ota := preload("res://ota.gd")
var failures: int = 0

func check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1

func _initialize() -> void:
	_main.call_deferred()

func _manifest(commit: String, seq: int, base: String) -> Dictionary:
	return {"commit": commit, "seq": seq, "base_apk": base, "sha256": "0".repeat(64), "size": 10, "file": "ssz-patch-%s.pck" % commit}

func _main() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	Ota.state_path = "user://ota_gate_state.json"
	Ota.pack_dir = "user://ota_gate"
	var build: Dictionary = {"hash": "aaa1111", "apk": "aaa1111", "seq": 100}
	var state: Dictionary = Ota.default_state()

	# Manifest parsing and the update decision.
	var good: String = JSON.stringify(_manifest("bbb2222", 105, "aaa1111"))
	check(not Ota.parse_manifest(good).is_empty(), "a complete manifest parses")
	check(Ota.parse_manifest("{\"commit\": \"x\"}").is_empty() and Ota.parse_manifest("nope").is_empty(), "an incomplete or broken manifest is refused")
	var traversal: Dictionary = _manifest("ccc", 1, "aaa1111")
	traversal["file"] = "../evil.pck"
	check(Ota.parse_manifest(JSON.stringify(traversal)).is_empty(), "a manifest cannot point outside user://ota")
	check(Ota.decide(_manifest("bbb2222", 105, "aaa1111"), build, state) == "update", "newer commit, same APK: update")
	check(Ota.decide(_manifest("bbb2222", 100, "aaa1111"), build, state) == "current", "same sequence: nothing to do")
	check(Ota.decide(_manifest("bbb2222", 105, "zzz9999"), build, state) == "new_apk", "different base APK: New APK needed")
	check(Ota.decide(_manifest("bbb2222", 95, "zzz9999"), build, state) == "current", "a patch older than this APK, made for the one before: nothing to do")
	(state["bad"] as Array).append("bbb2222")
	check(Ota.decide(_manifest("bbb2222", 105, "aaa1111"), build, state) == "skip", "a rolled-back commit is not offered again")
	state = Ota.default_state()
	# Every boot path logs one OTA_BOOT check line (nothing silent): fetch errors, rejected releases, "current".
	var unordered: Array = [
		{"tag_name": "patch-old", "published_at": "2026-12-20T11:05:02Z", "assets": [{"name": "manifest.json", "browser_download_url": "old"}]},
		{"tag_name": "patch-new", "published_at": "2026-12-20T19:46:03Z", "assets": [{"name": "manifest.json", "browser_download_url": "new"}]},
		{"tag_name": "apk-x", "published_at": "2026-12-20T19:34:05Z", "assets": [{"name": "manifest.json", "browser_download_url": "apk"}]},
		{"tag_name": "no-manifest", "published_at": "2026-12-21T00:00:00Z", "assets": [{"name": "x.apk"}]}]
	check(Ota.pick_release(unordered).get("manifest_url", "") == "new", "releases out of date order: the newest published manifest wins, not the first listed")
	var fail_line: String = Ota.check_summary({"ok": false, "error": "releases: 3/403"}, "current", build, state)
	check(fail_line.begins_with("OTA_BOOT check:") and "fetch=FAILED" in fail_line and "releases: 3/403" in fail_line, "a failed fetch prints its error: %s" % fail_line)
	var cur_line: String = Ota.check_summary({"ok": true, "manifest": _manifest("bbb2222", 100, "aaa1111"), "release": {"tag_name": "patch-bbb2222"}}, "current", build, state)
	check("verdict=current" in cur_line and "not newer" in cur_line and "manifest_seq=100" in cur_line, "a 'current' verdict says why: %s" % cur_line)
	var apk_line: String = Ota.check_summary({"ok": true, "manifest": _manifest("bbb2222", 105, "zzz9999"), "release": {"tag_name": "patch-bbb2222"}}, "new_apk", build, state)
	check("verdict=new_apk" in apk_line and "zzz9999" in apk_line, "a rejected base APK names both: %s" % apk_line)
	var upd_line: String = Ota.check_summary({"ok": true, "manifest": _manifest("bbb2222", 105, "aaa1111"), "release": {"tag_name": "patch-bbb2222"}}, "update", build, state)
	check("verdict=update" in upd_line and "apk_seq=100" in upd_line, "an update verdict prints the seqs: %s" % upd_line)
	check(Ota.pick_release([{"assets": [{"name": "x.apk"}]}, {"assets": [{"name": "manifest.json", "browser_download_url": "u"}], "name": "r2"}]).get("manifest_url", "") == "u", "the newest release with a manifest is picked")

	# Stage, previous, prune, boot guard, roll back (scratch state, nothing of the real profile).
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Ota.pack_dir))
	for n in ["ssz-patch-bbb2222.pck", "ssz-patch-ccc3333.pck", "ssz-patch-old0000.pck"]:
		var f: FileAccess = FileAccess.open(Ota.pack_dir + "/" + n, FileAccess.WRITE)
		f.store_string("x")
		f.close()
	Ota.stage(state, _manifest("bbb2222", 105, "aaa1111"))
	Ota.stage(state, _manifest("ccc3333", 110, "aaa1111"))
	check(str((state["active"] as Dictionary)["commit"]) == "ccc3333" and str((state["previous"] as Dictionary)["commit"]) == "bbb2222", "a new patch keeps the last good one as previous")
	check(not FileAccess.file_exists(Ota.pack_dir + "/ssz-patch-old0000.pck") and FileAccess.file_exists(Ota.pack_dir + "/ssz-patch-bbb2222.pck"), "unreferenced packs are pruned, the previous one is kept")
	state["unconfirmed"] = 1
	check(not Ota.boot_guard(state), "one unconfirmed boot is tolerated")
	state["unconfirmed"] = 2
	check(Ota.boot_guard(state) and (state["active"] as Dictionary).is_empty() and (state["bad"] as Array).has("ccc3333"), "two unconfirmed boots roll back to the bundled build")
	# The same through the file, as between two real starts (from the first version until 2026-12-25 the count came back as 0).
	Ota.stage(state, _manifest("fff6666", 115, "aaa1111"))
	state["bad"] = []
	state["unconfirmed"] = 1
	Ota.save_state(state)
	check(int(Ota.load_state()["unconfirmed"]) == 1, "the count of failed starts survives the file")
	Ota.confirm()
	check(int(Ota.load_state()["unconfirmed"]) == 0 and not (Ota.load_state()["active"] as Dictionary).is_empty(), "three seconds of play set it back, the patch stays")
	state["unconfirmed"] = 2
	Ota.save_state(state)
	var crashed: Dictionary = Ota.load_state()
	check(Ota.boot_guard(crashed) and (Ota.load_state()["active"] as Dictionary).is_empty() and (Ota.load_state()["bad"] as Array).has("fff6666"), "two failed starts in a row, read from the file: back to the bundled build, for good")
	state["active"] = {}
	state["unconfirmed"] = 0
	check(Ota.build_label(build, state) == "apk aaa1111 (no patch)", "label without a patch")
	Ota.stage(state, _manifest("ddd4444", 120, "aaa1111"))
	check(Ota.build_label(build, state) == "apk aaa1111 + patch ddd4444", "label with apk + patch")
	check(Ota.roll_back(state, build) == "bbb2222" and str((state["active"] as Dictionary)["commit"]) == "bbb2222", "roll back goes to the previous good patch")
	check(Ota.roll_back(state, build) == "bundled" and (state["active"] as Dictionary).is_empty(), "roll back with no previous goes to the bundled build")
	# A patch fits only its own base APK (it carries changed files only).
	Ota.stage(state, _manifest("eee5555", 130, "zzz9999"))
	check(not Ota.fits(state["active"] as Dictionary, build) and Ota.fits({"commit": "old"}, build), "a patch for another APK does not fit; an entry from before the base was stored does")
	check(not Ota.mount_active(state) and (state["active"] as Dictionary).is_empty(), "a stored patch of an older APK is dropped at boot, not mounted")
	state["previous"] = {"commit": "eee5555", "file": "x.pck", "base": "zzz9999"}
	check(Ota.roll_back(state, build) == "bundled", "roll back skips a previous patch made for another APK")
	# A newer APK installed over an older one that had patches: they go at the first start, also those saved without a base (seq 90 < 100).
	for n in ["ssz-patch-old9999.pck", "ssz-patch-old8888.pck", "ssz-patch-cut7777.pck.part"]:
		var f2: FileAccess = FileAccess.open(Ota.pack_dir + "/" + n, FileAccess.WRITE)
		f2.store_string("x")
		f2.close()
	var over: Dictionary = Ota.default_state()
	over["active"] = {"commit": "old9999", "seq": 90, "file": "ssz-patch-old9999.pck"}
	over["previous"] = {"commit": "old8888", "seq": 80, "file": "ssz-patch-old8888.pck"}
	over["unconfirmed"] = 1
	(over["bad"] as Array).append("bad0000")
	check(Array(Ota.drop_stale(over, build)) == ["old9999", "old8888"] and (over["active"] as Dictionary).is_empty() and (over["previous"] as Dictionary).is_empty() and int(over["unconfirmed"]) == 0,
		"a newer APK over an older one: the old APK's patches are dropped, though nothing says which APK they were for")
	check(DirAccess.get_files_at(Ota.pack_dir).is_empty() and (Ota.load_state()["active"] as Dictionary).is_empty() and Ota.load_state()["bad"] == ["bad0000"], "... their files are gone too, the bad list stays")
	over["active"] = {"commit": "new1111", "seq": 105, "file": "x.pck", "base": "aaa1111"}
	over["previous"] = {"commit": "new0000", "seq": 104, "file": "y.pck"}
	check(Ota.drop_stale(over, build).is_empty() and str((over["active"] as Dictionary)["commit"]) == "new1111" and not (over["previous"] as Dictionary).is_empty(), "patches newer than this APK stay")
	over["active"] = {"commit": "eee5555", "seq": 130, "file": "x.pck", "base": "zzz9999"}
	check(Array(Ota.drop_stale(over, build)) == ["eee5555"], "a patch made for another APK is dropped whatever its number")
	check(Ota.apk_page(_manifest("bbb2222", 105, "zzz9999")).ends_with("/releases/tag/apk-zzz9999"), "New APK needed opens the release that has the APK")
	check(Ota.auto_update(Ota.default_state()), "auto update defaults ON")
	Ota.set_auto_update(false)
	check(not Ota.auto_update(Ota.load_state()), "auto update OFF survives a save and reload")
	Ota.set_auto_update(true)
	check(Ota.auto_update(Ota.load_state()), "auto update ON again")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Ota.state_path))
	var dir: DirAccess = DirAccess.open(Ota.pack_dir)
	if dir != null:
		for n in dir.get_files():
			dir.remove(n)

	# The real thing: verify the exported patch against its own manifest values, mount it, and see the build id change.
	if args.size() >= 2:
		var pack: String = args[0]
		var before: String = str(Ota.read_build(Ota.BUILD_PATH).get("hash", ""))
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(pack)
		var manifest: Dictionary = _manifest("otagate", 999, "aaa1111")
		manifest["size"] = bytes.size()
		manifest["sha256"] = FileAccess.get_sha256(pack)
		check(Ota.verify_file(pack, manifest), "sha256 and size of the exported patch verify")
		manifest["sha256"] = "f".repeat(64)
		check(not Ota.verify_file(pack, manifest), "a tampered hash is refused")
		check(ProjectSettings.load_resource_pack(pack, true), "the patch mounts")
		var after: String = str(Ota.read_build(Ota.BUILD_PATH).get("hash", ""))
		check(after == args[1] and after != before, "the build id changed after the mount (%s -> %s)" % [before, after])
		check(load("res://ota.gd") != null and ResourceLoader.exists(Ota.MAIN_SCENE), "the game scenes are still reachable through the pack")
	else:
		check(false, "gate needs <patch.pck> <hash> arguments")
	print("OTA_TEST_PASS" if failures == 0 else "OTA_TEST_FAIL %d" % failures)
	quit(0 if failures == 0 else 1)
