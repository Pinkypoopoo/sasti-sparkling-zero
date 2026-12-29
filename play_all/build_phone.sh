#!/usr/bin/env bash
# Builds the phone app "SSZ Tests": every test of the start menu in one APK for Android. A separate app with a save of its own (package ...sastisparklingzero.tests),
# so the normal game on the phone stays as it is. It never asks for game updates.
#   KEY=/path/ssz-tests.keystore bash play_all/build_phone.sh      -> build/ssz-tests.apk
#   ROBOT=1 KEY=... bash play_all/build_phone.sh             -> build/ssz-robot.apk, the app "SSZ Robot" (robot/), which plays and measures every test by itself
# KEY has the alias ssztests and the password ssztests. Always the same key, or the phone refuses to put a new version over the old one.
# Needs the Godot 4.7 Android export templates, and Java and the Android SDK set in Godot's editor settings.
# The project is copied and only the copy is changed.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
ROOT="$PWD"
GODOT="${GODOT:-godot}"
PRESET="Android 144Hz Standalone"
ID=tests; TITLE="SSZ Tests"; FIRST=play_all/phone.tscn
[ -n "${ROBOT:-}" ] && { ID=robot; TITLE="SSZ Robot"; FIRST=play_all/robot/robot.tscn; }
OUT="$ROOT/build/ssz-$ID.apk"
WORK="${WORK:-$(mktemp -d)}"
LOG="$WORK.log"
fail() { grep -E 'ERROR|error' "$LOG" 2>/dev/null | head -20; echo "PHONE_BUILD_FAILED: $*"; exit 1; }
[ -f "${KEY:-}" ] || fail "KEY=<keystore> is missing"
mkdir -p build "$WORK"
exec 9>"${TMPDIR:-/tmp}/ssz-apk.lock"; flock 9 # two Godot exports at once spoil each other's APK without a word
tar --exclude=./.git --exclude=./build --exclude=./download --exclude=./art/reference -cf - . | tar -xf - -C "$WORK" || fail "copy"
cd "$WORK" || exit 1

HASH="${VERSION:-$(git -C "$ROOT" rev-parse --short HEAD)}"
CODE="$(( $(date -u +%s) / 60 - 29000000 ))" # goes up with every build
printf '{"hash": "%s", "apk": "%s", "seq": 0, "made": "%s", "subject": "%s"}\n' "$HASH" "$HASH" "$(date -u +'%d %b %Y')" "$TITLE" > build_id.json
sed -i 's|^run/main_scene=.*|run/main_scene="res://'"$FIRST"'"|; s|^config/name=.*|config/name="'"$TITLE"'"|' project.godot
# This app is never patched: the patches on GitHub belong to the normal game.
sed -i 's|^static func enabled() -> bool:$|&\n\tif OS.has_feature("ssztests"):\n\t\treturn false|' ota.gd
grep -q ssztests ota.gd || fail "the update check could not be switched off in the copy"
rm -f play_all/pictures/.gdignore
awk -v code="$CODE" -v name="$HASH" -v id="$ID" -v title="$TITLE" '
	/^\[preset\./ { inside = ($0 ~ /^\[preset\.0/) }
	inside && /^custom_features=/ { print "custom_features=\"mobile,144hz,ssztests\""; next }
	inside && /^package\/unique_name=/ { print "package/unique_name=\"com.pinkypoopoo.sastisparklingzero." id "\""; next }
	inside && /^package\/name=/ { print "package/name=\"" title "\""; print "version/code=" code; print "version/name=\"" name "\""; next }
	{ print }' export_presets.cfg > presets.new && mv presets.new export_presets.cfg

"$GODOT" --headless --path . --import >"$LOG" 2>&1 || fail "import"
rm -f "$OUT"
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEY" GODOT_ANDROID_KEYSTORE_DEBUG_USER=ssztests GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=ssztests
"$GODOT" --headless --path . --export-debug "$PRESET" "$OUT" >"$LOG" 2>&1
[ -s "$OUT" ] || fail "no APK was written"
echo "PHONE_BUILD_OK $OUT ($(du -h "$OUT" | cut -f1)), version $HASH"
