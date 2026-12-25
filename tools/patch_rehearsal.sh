#!/usr/bin/env bash
# Boots the base APK's pack on this PC with a patch staged, exactly as the phone does (boot.gd -> Ota.mount_active), in a
# throwaway user folder, and checks that the patched build runs without script or load errors.
#   bash tools/patch_rehearsal.sh <base.pck> <patch.pck> <base commit> <patch commit>
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
BASE="$(realpath "$1")"; PATCH="$(realpath "$2")"; BASE_ID="$3"; PATCH_ID="$4"
APP="$(sed -n 's/^config\/name="\(.*\)"$/\1/p' project.godot)"
HOME_DIR="$(mktemp -d)"
LOG="$HOME_DIR/boot.log"
USER_DIR="$HOME_DIR/godot/app_userdata/$APP"
mkdir -p "$USER_DIR/ota" "$HOME_DIR/run"
cp "$PATCH" "$USER_DIR/ota/rehearsal.pck"
python3 -I - "$PATCH" "$USER_DIR/ota_state.json" "$PATCH_ID" "$BASE_ID" <<'PY'
import hashlib, json, sys
data = open(sys.argv[1], "rb").read()
# One newer than the APK below: a patch that is not newer than its APK is dropped (Ota.drop_stale), and nothing online is newer than either.
json.dump({"active": {"commit": sys.argv[3], "seq": 1000000, "file": "rehearsal.pck", "sha256": hashlib.sha256(data).hexdigest(),
    "size": len(data), "base": sys.argv[4]}, "previous": {}, "unconfirmed": 0, "bad": [], "auto": True}, open(sys.argv[2], "w"))
PY
(cd "$HOME_DIR/run" && XDG_DATA_HOME="$HOME_DIR" SSZ_OTA=1 SSZ_OTA_APK="$BASE_ID" SSZ_OTA_SEQ=999999 timeout 180 "$GODOT_BIN" --headless --main-pack "$BASE" --quit-after 900 >"$LOG" 2>&1)
RESULT=0
if ! grep -q "OTA_BOOT mounted=true .*build=$PATCH_ID" "$LOG"; then
	echo "REHEARSAL_FAILED: the patch did not mount"; grep "OTA_BOOT" "$LOG"; RESULT=1
elif grep -E 'SCRIPT ERROR|Parse Error|^ERROR: (Failed|Cannot|Resource file not found|No loader)' "$LOG" | head -5 | grep .; then
	echo "REHEARSAL_FAILED: errors with the patch mounted"; RESULT=1
else
	echo "  ok   rehearsal: base $BASE_ID boots with patch $PATCH_ID mounted, no errors"
fi
case "$HOME_DIR" in /tmp/*) rm -r -- "$HOME_DIR" ;; esac
exit $RESULT
