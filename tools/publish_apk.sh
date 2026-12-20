#!/usr/bin/env bash
# Publishes build/ssz-debug.apk as a GitHub pre-release asset (tag apk-<build hash>, notes = the
# commit subject) and keeps only the newest 3 apk-* pre-releases (plus the newest one with a compat asset). Touches no branch.
#   bash tools/publish_apk.sh
# Run automatically at the end of tools/export_android.sh. Needs `gh` logged in.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
APK="build/ssz-debug.apk"
KEEP=3
[ -f "$APK" ] || { echo "PUBLISH_FAILED: $APK missing (run tools/export_android.sh)"; exit 1; }
command -v gh >/dev/null 2>&1 || { echo "PUBLISH_SKIPPED: gh is not installed"; exit 0; }
gh auth status >/dev/null 2>&1 || { echo "PUBLISH_SKIPPED: gh is not logged in"; exit 0; }

# The build id the export script wrote next to the APK: what this APK was built from.
HASH="$(python3 -I -c 'import json;print(json.load(open("build_id.json"))["hash"])' 2>/dev/null)"
[ -n "$HASH" ] || { echo "PUBLISH_FAILED: build_id.json has no hash"; exit 1; }
SHA="$(git rev-parse "$HASH^{commit}" 2>/dev/null)" || { echo "PUBLISH_FAILED: unknown commit $HASH"; exit 1; }
SUBJECT="$(git log -1 --format=%s "$SHA")"
TAG="apk-$HASH"

# The OTA patch + manifest (tools/make_patch.sh) ride on the same pre-release.
OTA_FILES=()
[ -f build/ota/manifest.json ] && OTA_FILES=(build/ota/manifest.json build/ota/ssz-patch-"$HASH".pck)
if gh release view "$TAG" >/dev/null 2>&1; then
	gh release upload "$TAG" "$APK" "${OTA_FILES[@]}" --clobber || { echo "PUBLISH_FAILED: upload"; exit 1; }
else
	gh release create "$TAG" "$APK" "${OTA_FILES[@]}" --prerelease --target "$SHA" --title "APK $HASH" --notes "$SUBJECT" \
		|| { echo "PUBLISH_FAILED: create release"; exit 1; }
fi

# The newest APK is the repo's "Latest" release (a full release, so /releases/latest/download/ssz-debug.apk always serves it).
# Older apk-* go back to pre-release first so the pruning below still sees them. Patches stay pre-releases (never Latest).
while read -r old_latest; do
	[ -n "$old_latest" ] && [ "$old_latest" != "$TAG" ] && gh release edit "$old_latest" --prerelease >/dev/null 2>&1
done < <(gh release list --limit 100 --json tagName,isPrerelease --jq '.[] | select((.tagName | startswith("apk-")) and (.isPrerelease | not)) | .tagName')
gh release edit "$TAG" --prerelease=false --latest >/dev/null || { echo "PUBLISH_FAILED: mark $TAG as Latest"; exit 1; }

# Keep the newest $KEEP apk-* pre-releases, delete the rest (and their apk-* tags), except the newest
# release that carries an ssz-compat.apk asset (the Compatibility experiment build): it stays until a newer one replaces it.
mapfile -t ALL < <(gh release list --limit 100 --json tagName,isPrerelease,createdAt \
	--jq '[.[] | select(.isPrerelease and (.tagName | startswith("apk-")))] | sort_by(.createdAt) | reverse | .[].tagName')
COMPAT_KEEP=""
for t in "${ALL[@]}"; do
	if gh release view "$t" --json assets -q '.assets[].name' 2>/dev/null | grep -qx 'ssz-compat.apk'; then COMPAT_KEEP="$t"; break; fi
done
for i in "${!ALL[@]}"; do
	[ "$i" -ge "$KEEP" ] || continue
	old="${ALL[$i]}"
	[ "$old" != "$COMPAT_KEEP" ] || { echo "kept $old (newest release with the compat APK)"; continue; }
	gh release delete "$old" --yes --cleanup-tag && echo "deleted old pre-release $old"
done

URL="$(gh release view "$TAG" --json url -q .url)"
echo "PUBLISHED: $URL (Latest)"
echo "APK_DIRECT: https://github.com/$(gh repo view --json nameWithOwner -q .nameWithOwner)/releases/download/$TAG/ssz-debug.apk"
