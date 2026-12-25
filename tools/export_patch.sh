#!/usr/bin/env bash
# Patch-only release: no APK, no sideloading. Exports ONLY the files that differ from the base APK's own pack (Godot
# --export-patch; the phone mounts it over the APK, which has the rest), rehearses that boot here, and checks that nothing a patch cannot change moved
# (engine, export preset, project settings: tools/native_fp.sh) against the newest APK release, and publishes a
# `patch-<commit>` pre-release with ssz-patch-<commit>.pck + manifest.json. The phone picks it up at the next boot.
#   bash tools/export_patch.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
PRESET="Android 144Hz Standalone"
PACK="build/patch.pck"
LOG="$(mktemp)"; trap 'rm -f "$LOG"' EXIT
mkdir -p build
fail() { grep -E 'ERROR|error' "$LOG" | head -10; echo "PATCH_FAILED: $*"; exit 1; }

git diff --quiet HEAD -- . || fail "uncommitted changes: commit first (the patch is named after HEAD)"
command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1 || fail "gh is not installed or logged in"

# Base: the newest release that carries a manifest with this APK's id (apk-<hash> releases built after OTA landed).
BASE_JSON="$(mktemp)"
BASE_TAG="$(gh release list --limit 30 --json tagName,isPrerelease,createdAt --jq '[.[] | select(.tagName | startswith("apk-"))] | sort_by(.createdAt) | reverse | .[].tagName' | while read -r t; do
	gh release view "$t" --json assets -q '.assets[].name' 2>/dev/null | grep -qx manifest.json && { echo "$t"; break; }
done)"
[ -n "$BASE_TAG" ] || fail "no APK release with an OTA manifest yet: run tools/export_android.sh once and sideload that APK"
gh release download "$BASE_TAG" -p manifest.json -O "$BASE_JSON" --clobber >/dev/null 2>&1 || fail "cannot read the base manifest of $BASE_TAG"
BASE_APK="$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["base_apk"])' "$BASE_JSON")"
BASE_FP="$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["native_fp"])' "$BASE_JSON")"
FP="$(bash tools/native_fp.sh)"
# The APKs up to bdaa38d noted a fingerprint over every preset, the iPad's too. Such a base still fits when its own commit gives that old
# number again (so it is the same engine) and its Android half is ours.
fits_base() {
	[ "$FP" = "$BASE_FP" ] && return 0
	[ "$(bash tools/native_fp.sh --old "$BASE_APK" 2>/dev/null)" = "$BASE_FP" ] && [ "$(bash tools/native_fp.sh --at "$BASE_APK" 2>/dev/null)" = "$FP" ]
}
if ! fits_base; then
	echo "NEW_APK_NEEDED: engine / export preset / project settings changed since apk-$BASE_APK. Run tools/export_android.sh and sideload it."
	exit 2
fi

HASH="$(git rev-parse --short HEAD)"
printf '{"hash": "%s", "apk": "%s", "seq": %s, "native_fp": "%s", "subject": "%s"}\n' "$HASH" "$BASE_APK" "$(git rev-list --count HEAD)" "$FP" "$(git log -1 --format=%s | tr -d '"\134')" > build_id.json
"$GODOT_BIN" --headless --path . --import >"$LOG" 2>&1 || fail "asset import"
# The base APK's full pack rides on its release as ssz-patch-<base>.pck; kept in build/base/ after the first download.
BASE_PACK="build/base/ssz-patch-$BASE_APK.pck"
mkdir -p build/base
base_ok() { [ -f "$BASE_PACK" ] && [ "$(sha256sum "$BASE_PACK" | cut -d' ' -f1)" = "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["sha256"])' "$BASE_JSON")" ]; }
if ! base_ok; then
	gh release download "$BASE_TAG" -p "ssz-patch-$BASE_APK.pck" -O "$BASE_PACK" --clobber >/dev/null 2>&1
	base_ok || fail "cannot get the base pack of $BASE_TAG (missing or wrong checksum)"
fi
rm -f "$PACK"
"$GODOT_BIN" --headless --path . --export-patch "$PRESET" "$PACK" --patches "$BASE_PACK" >"$LOG" 2>&1 || fail "patch export"
[ -s "$PACK" ] || fail "no patch pack was written"
# Every patch carries all that changed since its base APK, so patches only grow until there is a new base.
echo "  patch: $(python3 -I tools/pack_list.py "$PACK" --short)"
[ "$(stat -c %s "$PACK")" -lt 15000000 ] || echo "  NOTE: that is a big download for every phone, and every later patch carries it again. A new base APK (bash tools/export_android.sh) makes patches small."
bash tools/patch_rehearsal.sh "$BASE_PACK" "$PACK" "$BASE_APK" "$HASH" || fail "the base build does not boot with this patch"
bash tools/make_patch.sh "$PACK" build/ota || fail "manifest"
git checkout -- build_id.json 2>/dev/null || true

TAG="patch-$HASH"
SUBJECT="$(git log -1 --format=%s)"
gh release view "$TAG" >/dev/null 2>&1 && gh release delete "$TAG" --yes --cleanup-tag >/dev/null 2>&1
gh release create "$TAG" build/ota/manifest.json "build/ota/ssz-patch-$HASH.pck" --prerelease --target "$(git rev-parse HEAD)" --title "Patch $HASH (base apk-$BASE_APK)" --notes "$SUBJECT" \
	|| fail "create release"
# Keep the newest 3 patch-* pre-releases.
mapfile -t OLD < <(gh release list --limit 50 --json tagName,createdAt --jq '[.[] | select(.tagName | startswith("patch-"))] | sort_by(.createdAt) | reverse | .[3:][].tagName')
for t in "${OLD[@]}"; do gh release delete "$t" --yes --cleanup-tag >/dev/null 2>&1 && echo "deleted old $t"; done
echo "PATCH_PUBLISHED: $(gh release view "$TAG" --json url -q .url)"
# GitHub's public list lags a few seconds behind a new release; a phone started before that only sees the previous patch.
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
for _ in $(seq 1 24); do
	LIST="$(curl -fsS "https://api.github.com/repos/$REPO/releases?per_page=30" 2>/dev/null)" # captured first: grep -q under pipefail fails the pipe
	[[ "$LIST" == *"\"$TAG\""* ]] && { echo "  ok   $TAG is on the public list"; break; }
	sleep 5
done
# Phone on adb? Cold-start it, confirm the label shows this patch, bench it (tools/post_patch_check.sh; SSZ_NO_POST=1 skips).
bash tools/post_patch_check.sh "$HASH" || echo "POST_PATCH_FAILED (the patch itself is published)"
