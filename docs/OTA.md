# In-game OTA patches (debug builds only)

**Existed before:** nothing (no update checker, no `load_resource_pack`, no HTTPRequest). `build_id.json` + `auto_bench.gd` carried a build id; the APK already had INTERNET.

## What a patch is
A pack with the files that changed since its base APK (`ssz-patch-<commit>.pck`), mounted over the APK's own pack with `load_resource_pack(path, true)`. Scripts, scenes, data and imported
resources change; the engine, the export preset and project settings read at engine start do not, and neither does the boot code (`boot.gd`, `ota.gd`, `ota_client.gd` run from the APK before anything is mounted).
`manifest.json`: `commit, seq, subject, base_apk, native_fp, file, sha256, size`.

**Size.** Every patch is made against the base APK, not against the patch before it, so what was once added since the APK is in every later patch again: eleven fighters (67 MB) and the
recordings (5 MB) made each one 74 MB on base `b2da901`. A new base APK makes patches small again. `export_patch.sh` prints what a patch carries and says so from 15 MB on;
`python3 -I tools/pack_list.py <pack> [base pack]` shows the content of any pack.

## Flow on the phone (`boot.tscn` is now the main scene; the game scene loads after it)
1. Read the APK's own build id (`build_id.json` before any mount). A patch stored for an older APK is dropped with its file (`Ota.drop_stale`: another base, or a `seq` not newer than the APK's own; the APKs up to `b2da901` saved
no base). 2. Roll back if the active patch had 2 boots in a row that never reached 3 s of play (bad commit remembered, bundled build runs).
3. GitHub releases API -> newest release with a `manifest.json`. `seq` not newer than the APK's own -> nothing to do. `base_apk` differs -> **New APK needed** (release link). Newer `seq` for this APK -> **Update <commit> (X MB)** with UPDATE / LATER.
4. Download to `user://ota/`, check size + sha256, stage (the previously confirmed patch stays as `previous`), mount, start the game. No network, a timeout or a bad file never blocks the game.
Only debug builds on Android check (`SSZ_OTA=1` forces it on a PC, `SSZ_OTA=0` off); on an iPad nothing asks, offers or mounts a patch (docs/IPAD.md). Tab 8 (top): build id, CHECK NOW (downloads and stages; close and reopen to start it), ROLL BACK (previous patch, else the bundled build).
Bottom-left label: `apk <commit> + patch <commit>`.

## OTA-2: auto update (default ON)
- Tab 8 checkbox `auto_update` (default ON; stored in `user://ota_state.json` as `auto` because boot runs before the profile loads).
- ON: a newer patch for this base APK downloads, sha256-checks, stages and mounts with no prompt. The screen shows only a thin bar and "Updating... X%", then the game starts. Offline, a failed download or a bad hash boots the current build silently.
- OFF: the old UPDATE / LATER prompt.
- Unchanged: 2-unconfirmed-boot rollback to the bundled build, the native fingerprint refusal ("New APK needed" screen still has a button, it is never silent because a patch cannot fix that).

## Publishing
- `bash tools/export_android.sh`: APK + `ssz-patch-<commit>.pck` + `manifest.json` on the same `apk-<commit>` pre-release (the patch of the APK's own commit is a no-op; later patches use it as base).
- Before an APK is published `tools/apk_update_rehearsal.sh` installs it "over" the published one on the PC: same signing key, package and version code; the published pack boots with its newest patch and a changed save,
  then the new pack boots in the same user folder without network: the old patch and its file are gone, its own build runs without errors, the save is as it was. A failure publishes nothing. On the phone: `adb install -r`, never uninstall (the save is in the app's folder).
- `bash tools/export_patch.sh`: no APK. Needs a clean committed tree. Compares `tools/native_fp.sh` (engine version, the Android preset, project.godot outside `[application]`, gdextensions; what only iOS reads does not count) with the newest APK release;
  equal -> publishes `patch-<commit>` (newest 3 kept); different -> prints NEW_APK_NEEDED and stops (global shader uniforms, input map, physics/rendering settings are read once at engine start).
- Gate [23] in `verify.sh`: exports a pack with a different build id, `ota_test.gd` verifies sha256, mounts it headless, checks the build id changed, plus decision / rollback / previous-pack rules.
- Desktop rehearsal: `SSZ_OTA=1 SSZ_OTA_APK=<apk commit> SSZ_OTA_SEQ=<its seq> SSZ_OTA_AUTO=1 godot --headless --path . --quit-after 900` (AUTO presses UPDATE).
