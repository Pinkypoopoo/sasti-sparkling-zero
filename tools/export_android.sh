#!/usr/bin/env bash
# Builds the debug APK: build/ssz-debug.apk
#   bash tools/export_android.sh                      build, rehearse the update of the published APK, publish
#   SSZ_NO_PUBLISH=1 bash tools/export_android.sh     the same without publishing
# Needs the Godot 4.7.1 Android export templates, the Android SDK and JDK 17
# (paths are set in Godot's editor settings).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
ROOT="$PWD"
GODOT_BIN="${GODOT_BIN:-godot}"
PRESET="Android 144Hz Standalone"
APK="build/ssz-debug.apk"
PACK="build/check.pck"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
mkdir -p build

fail() { grep -E 'ERROR|error' "$LOG" | head -20; echo "EXPORT_FAILED: $*"; exit 1; }

# The build id the game uses to name its auto benchmark file.
# apk = the commit this APK is built from (OTA patches name it as their base); seq orders commits; native_fp = what a patch cannot change.
printf '{"hash": "%s", "apk": "%s", "seq": %s, "native_fp": "%s", "subject": "%s"}\n' "$(git rev-parse --short HEAD)" "$(git rev-parse --short HEAD)" "$(git rev-list --count HEAD)" "$(bash tools/native_fp.sh)" "$(git log -1 --format=%s | tr -d '"\134')" > build_id.json

"$GODOT_BIN" --headless --path . --import >"$LOG" 2>&1 || fail "asset import"

# A pack boots from somewhere else, so a file that only works in the editor shows.
"$GODOT_BIN" --headless --path . --export-pack "$PRESET" "$PACK" >"$LOG" 2>&1 || fail "pack export"
# The reconverted fighter scene must be inside the pack (it is committed; no step on the phone).
grep -aq "AvatarSample_D_Darkness.fighter.scn" "$PACK" || fail "the pack does not contain the converted VRM fighter scene"
EMPTY="$(mktemp -d)"
(cd "$EMPTY" && timeout 180 "$GODOT_BIN" --headless --main-pack "$ROOT/$PACK" --quit-after 600 >"$LOG" 2>&1)
rmdir "$EMPTY" 2>/dev/null || true
if grep -qE 'SCRIPT ERROR|^ERROR: (Failed|Cannot|Resource file not found|No loader)' "$LOG"; then
	fail "the exported pack does not boot cleanly"
fi
echo "  ok   the exported pack boots"
# The same pack is the OTA patch for this APK (full project pack, mounted over the APK's own).
bash tools/make_patch.sh "$PACK" build/ota || fail "patch manifest"

rm -f "$APK"
"$GODOT_BIN" --headless --path . --export-debug "$PRESET" "$APK" >"$LOG" 2>&1
[ -s "$APK" ] || fail "no APK was written"
echo "  ok   $APK ($(du -h "$APK" | cut -f1))"
AAPT="$(ls "$HOME"/Android/Sdk/build-tools/*/aapt 2>/dev/null | tail -1)"
if [ -n "$AAPT" ]; then
	PERMS="$("$AAPT" dump permissions "$APK" 2>/dev/null)"
	for P in INTERNET ACCESS_WIFI_STATE CHANGE_WIFI_MULTICAST_STATE ACCESS_NETWORK_STATE; do
		echo "$PERMS" | grep -q "android.permission.$P" || fail "the APK lacks android.permission.$P (LAN PvP cannot work)"
	done
	echo "  ok   APK network permissions: INTERNET, ACCESS_NETWORK_STATE, ACCESS_WIFI_STATE, CHANGE_WIFI_MULTICAST_STATE"
fi
# On a phone it goes over the published APK: same key, the old patch goes, the save stays. Anything else must not be published.
bash tools/apk_update_rehearsal.sh || fail "this APK does not update the published one cleanly"
echo "Install: adb install -r $APK   (or copy it to the phone and tap it)"

[ "${SSZ_NO_PUBLISH:-0}" != 1 ] || { echo "Not published (SSZ_NO_PUBLISH=1)."; exit 0; }
# Every rebuilt APK also goes to a GitHub pre-release (newest 3 kept); a failure here never fails the build.
bash tools/publish_apk.sh || echo "  note: publishing the pre-release failed, the APK is still in $APK"
