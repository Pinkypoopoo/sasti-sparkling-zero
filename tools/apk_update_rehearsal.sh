#!/usr/bin/env bash
# Before a new base APK goes out: can it be installed over the published one, and what happens on that phone? Rehearsed on this PC with
# what tools/export_android.sh has just put into build/ (it calls this before it publishes; a FAILED here publishes nothing).
#   bash tools/apk_update_rehearsal.sh
# 1. Same package, same signing key, no lower version code than the published APK: otherwise Android wants the old one removed, and the
#    save would go with it.
# 2. The packs of both APKs boot one after the other, each with its OWN boot code, in one throwaway user folder (Android keeps that
#    folder when an APK is updated in place) and without any network. The old one really runs its newest patch and has a save; the new one
#    drops that patch and its file, runs its own build without errors and keeps the save.
# The published APK, its pack and its newest patch come from the GitHub releases (kept in build/base/).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
ROOT="$PWD"
GODOT_BIN="${GODOT_BIN:-godot}"
BASE="build/base"
RESULT=0
mkdir -p "$BASE"
bad() { echo "  FAIL $*"; RESULT=1; }
stop() { echo "UPDATE_REHEARSAL_FAILED: $*"; exit 1; }
field() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$1" "$2"; }
sum() { sha256sum "$1" | cut -d' ' -f1; }
manifest() { rm -f "$BASE/$1.json"; gh release download "$1" -p manifest.json -O "$BASE/$1.json" >/dev/null 2>&1; } # <tag>
fetch() { # <tag> <file on the release> <where to> <sha256>: downloaded only when it is not there yet
	[ -f "$3" ] && [ "$(sum "$3")" = "$4" ] && return 0
	gh release download "$1" -p "$2" -O "$3" --clobber >/dev/null 2>&1 && [ "$(sum "$3")" = "$4" ]
}
tags() { gh release list --limit 50 --json tagName,createdAt --jq "[.[] | select(.tagName | startswith(\"$1-\"))] | sort_by(.createdAt) | reverse | .[].tagName"; }

[ -f build/ota/manifest.json ] && [ -f build/ssz-debug.apk ] || stop "nothing in build/ (run tools/export_android.sh)"
command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1 || { echo "UPDATE_REHEARSAL_SKIPPED: gh is not logged in, so there is no published APK to compare with"; exit 0; }
unshare -rn true 2>/dev/null || stop "this system cannot run a program without network (unshare -rn)"
NEW_ID="$(field build/ota/manifest.json commit)"
[ "$(field build/ota/manifest.json base_apk)" = "$NEW_ID" ] || stop "build/ota holds a patch ($NEW_ID), not an APK's own pack"
NEW="$(realpath "build/ota/ssz-patch-$NEW_ID.pck")"

# --- the published APK and its newest patch
# A list or a file that cannot be read is a failure, never "there is none".
APKS="$(tags apk)" || stop "cannot read the list of releases"
PATCHES="$(tags patch)" || stop "cannot read the list of releases"
OLD_TAG="$(grep -vx "apk-$NEW_ID" <<<"$APKS" | sed -n 1p)"
[ -n "$OLD_TAG" ] || { echo "UPDATE_REHEARSAL_SKIPPED: no older APK is published"; exit 0; }
manifest "$OLD_TAG" || stop "cannot read the manifest of $OLD_TAG"
OLD_ID="${OLD_TAG#apk-}"
OLD="$BASE/ssz-patch-$OLD_ID.pck"
OLD_APK="$BASE/ssz-debug-$OLD_ID.apk"
fetch "$OLD_TAG" "ssz-patch-$OLD_ID.pck" "$OLD" "$(field "$BASE/$OLD_TAG.json" sha256)" || stop "cannot get the pack of $OLD_TAG"
APK_SHA="$(gh release view "$OLD_TAG" --json assets --jq '.assets[] | select(.name == "ssz-debug.apk") | .digest' | sed 's/^sha256://')"
fetch "$OLD_TAG" ssz-debug.apk "$OLD_APK" "$APK_SHA" || stop "cannot get the APK of $OLD_TAG"
PATCH=""
for t in $PATCHES; do
	manifest "$t" || stop "cannot read the manifest of $t"
	[ "$(field "$BASE/$t.json" base_apk)" = "$OLD_ID" ] || continue
	PATCH_ID="${t#patch-}"
	PATCH="$BASE/ssz-patch-$PATCH_ID.pck"
	fetch "$t" "ssz-patch-$PATCH_ID.pck" "$PATCH" "$(field "$BASE/$t.json" sha256)" || stop "cannot get the patch of $t"
	break
done

# --- 1. will Android take it as an update?
TOOLS="$(find "$HOME/Android/Sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)"
key() { "$TOOLS/apksigner" verify --print-certs "$1" 2>/dev/null | sed -n 's/^Signer #1 certificate SHA-256 digest: //p'; }
badge() { "$TOOLS/aapt2" dump badging "$1" 2>/dev/null | sed -n "s/^package: name='\([^']*\)' versionCode='\([^']*\)'.*/\1 \2/p"; }
KEY_OLD="$(key "$OLD_APK")"; KEY_NEW="$(key build/ssz-debug.apk)"
read -r NAME_OLD CODE_OLD < <(badge "$OLD_APK")
read -r NAME_NEW CODE_NEW < <(badge build/ssz-debug.apk)
if [ -n "$KEY_OLD" ] && [ "$KEY_OLD" = "$KEY_NEW" ]; then
	echo "  ok   same signing key as apk $OLD_ID (${KEY_NEW:0:16}...)"
else
	bad "another signing key: published '${KEY_OLD:0:16}', new '${KEY_NEW:0:16}'"
fi
if [ -n "${CODE_OLD:-}" ] && [ "$NAME_OLD" = "${NAME_NEW:-}" ] && [ "${CODE_NEW:-0}" -ge "$CODE_OLD" ]; then
	echo "  ok   same package, version code $CODE_OLD -> $CODE_NEW: installs over the old one"
else
	bad "package or version code: ${NAME_OLD:-?} ${CODE_OLD:-?} -> ${NAME_NEW:-?} ${CODE_NEW:-?}"
fi

# --- 2. the two starts
APP="$(sed -n 's/^config\/name="\(.*\)"$/\1/p' project.godot)"
HOME_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ssz-rehearsal.XXXXXX")"
USER_DIR="$HOME_DIR/godot/app_userdata/$APP"
SAVE="$USER_DIR/dev_profile.json"
mkdir -p "$USER_DIR/ota" "$HOME_DIR/run"
if [ -n "$PATCH" ]; then
	cp "$PATCH" "$USER_DIR/ota/"
	# As the APKs up to b2da901 wrote it: without the APK the patch belongs to. That is the hard case, only the order number tells.
	python3 -I - "$BASE/patch-$PATCH_ID.json" "$USER_DIR/ota_state.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
json.dump({"active": {k: m[k] for k in ("commit", "seq", "file", "sha256", "size")}, "previous": {}, "unconfirmed": 0, "bad": ["0ldbad0"], "auto": True}, open(sys.argv[2], "w"))
PY
fi
boot() { # <pack> <log> write|read (tools/apk_update_probe.gd)
	(cd "$HOME_DIR/run" && XDG_DATA_HOME="$HOME_DIR" SSZ_OTA=1 timeout 240 unshare -rn "$GODOT_BIN" --headless --main-pack "$1" -s "$ROOT/tools/apk_update_probe.gd" -- "$3" >"$2" 2>&1)
}
errors() { grep -E 'SCRIPT ERROR|Parse Error|^ERROR: (Failed|Cannot|Resource file not found|No loader)' "$1" | sort | uniq -c | head -5; }

boot "$(realpath "$OLD")" "$HOME_DIR/old.log" write
if grep -q "OTA_BOOT mounted=$([ -n "$PATCH" ] && echo true || echo false) .*build=${PATCH_ID:-$OLD_ID}" "$HOME_DIR/old.log"; then
	echo "  ok   before: apk $OLD_ID${PATCH:+ runs patch $PATCH_ID}"
else
	bad "the published APK does not start as it does on the phone: $(grep 'OTA_BOOT mounted' "$HOME_DIR/old.log")"
fi
# The player changed things and that build saved them: they must survive.
grep -q "REHEARSAL_WROTE ok" "$HOME_DIR/old.log" && [ -f "$SAVE" ] || bad "the published build wrote no save: $(grep REHEARSAL "$HOME_DIR/old.log")"

boot "$NEW" "$HOME_DIR/new.log" read
if grep -q "OTA_BOOT mounted=false .*build=$NEW_ID" "$HOME_DIR/new.log"; then
	echo "  ok   after: apk $NEW_ID runs its own build$(sed -n 's/^OTA_BOOT dropped/, dropped/p' "$HOME_DIR/new.log" | head -1)"
else
	bad "the new APK does not run its own build: $(grep 'OTA_BOOT mounted' "$HOME_DIR/new.log")"
fi
E="$(errors "$HOME_DIR/new.log")"
[ -z "$E" ] || bad "errors in the new build: $E"
LEFT="$(find "$USER_DIR/ota" -name '*.pck*')"
[ -z "$LEFT" ] || bad "the old patch still takes up space on the phone"
if grep -q "REHEARSAL_READ ok" "$HOME_DIR/new.log"; then
	echo "  ok   the save of the old build is loaded and saved again: changed sliders, fighter, volume, vibration and a story flag are as they were"
else
	bad "the save did not survive: $(grep REHEARSAL "$HOME_DIR/new.log")"
fi
if [ $RESULT -eq 0 ]; then
	echo "UPDATE_REHEARSAL_PASS: apk $OLD_ID -> apk $NEW_ID"
	case "$HOME_DIR" in */ssz-rehearsal.*) rm -r -- "$HOME_DIR" ;; esac
else
	echo "UPDATE_REHEARSAL_FAILED: apk $OLD_ID -> apk $NEW_ID (logs in $HOME_DIR)"
fi
exit $RESULT
