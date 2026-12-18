extends Node
# Network half of the OTA patch (see ota.gd). Used by the boot scene and the Tab 8 row. Plain HTTPS GETs to the project's
# GitHub releases; nothing about the player or device is sent (generic client name).

const Ota := preload("res://ota.gd")
const TIMEOUT_S: float = 8.0
const USER_AGENT: String = "ssz-ota"

signal progress(downloaded: int, total: int)

# Resolves with {ok, release, manifest, error}.
func fetch_manifest() -> Dictionary:
	var out: Dictionary = {"ok": false, "error": ""}
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT_S
	req.max_redirects = 8
	add_child(req)
	if req.request(Ota.RELEASES_API, PackedStringArray(["User-Agent: " + USER_AGENT, "Accept: application/vnd.github+json"])) != OK:
		req.queue_free()
		out["error"] = "no network"
		return out
	var res: Array = await req.request_completed
	req.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS or int(res[1]) != 200:
		out["error"] = "releases: %d/%d" % [int(res[0]), int(res[1])]
		return out
	var list: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if not (list is Array):
		out["error"] = "releases: bad json"
		return out
	var pick: Dictionary = Ota.pick_release(list as Array)
	if pick.is_empty():
		out["error"] = "no patch published yet"
		return out
	var mreq := HTTPRequest.new()
	mreq.timeout = TIMEOUT_S
	mreq.max_redirects = 8
	add_child(mreq)
	if mreq.request(str(pick["manifest_url"]), PackedStringArray(["User-Agent: " + USER_AGENT])) != OK:
		mreq.queue_free()
		out["error"] = "manifest request"
		return out
	var mres: Array = await mreq.request_completed
	mreq.queue_free()
	if int(mres[0]) != HTTPRequest.RESULT_SUCCESS or int(mres[1]) != 200:
		out["error"] = "manifest: %d/%d" % [int(mres[0]), int(mres[1])]
		return out
	var manifest: Dictionary = Ota.parse_manifest((mres[3] as PackedByteArray).get_string_from_utf8())
	if manifest.is_empty():
		out["error"] = "manifest invalid"
		return out
	out["ok"] = true
	out["release"] = pick["release"]
	out["manifest"] = manifest
	return out

# Downloads the pack named by the manifest into user://ota and verifies size + sha256. Resolves with {ok, error}.
func download_pack(fetched: Dictionary) -> Dictionary:
	var manifest: Dictionary = fetched["manifest"]
	var url: String = Ota.asset_url(fetched["release"] as Dictionary, str(manifest["file"]))
	if url == "":
		return {"ok": false, "error": "pack asset missing"}
	var path: String = Ota.pack_path(str(manifest["file"]))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	var req := HTTPRequest.new()
	req.max_redirects = 8
	req.download_file = path + ".part"
	add_child(req)
	if req.request(url, PackedStringArray(["User-Agent: " + USER_AGENT])) != OK:
		req.queue_free()
		return {"ok": false, "error": "download request"}
	var total: int = int(manifest["size"])
	var done: Array = []
	req.request_completed.connect(func(r: int, code: int, _h: PackedStringArray, _b: PackedByteArray): done.append([r, code]))
	while done.is_empty():
		progress.emit(req.get_downloaded_bytes(), total)
		await get_tree().process_frame
	req.queue_free()
	var part: String = path + ".part"
	if int(done[0][0]) != HTTPRequest.RESULT_SUCCESS or int(done[0][1]) != 200:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
		return {"ok": false, "error": "download %d/%d" % [int(done[0][0]), int(done[0][1])]}
	DirAccess.rename_absolute(ProjectSettings.globalize_path(part), ProjectSettings.globalize_path(path))
	if not Ota.verify_file(path, manifest):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return {"ok": false, "error": "sha256 mismatch"}
	return {"ok": true}
