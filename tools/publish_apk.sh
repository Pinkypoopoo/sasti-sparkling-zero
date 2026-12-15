#!/usr/bin/env bash
# Publishes build/ssz-debug.apk as a GitHub pre-release asset (tag apk-<build hash>, notes = the
# commit subject) and keeps only the newest 3 apk-* pre-releases. Touches no branch.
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

if gh release view "$TAG" >/dev/null 2>&1; then
	gh release upload "$TAG" "$APK" --clobber || { echo "PUBLISH_FAILED: upload"; exit 1; }
else
	gh release create "$TAG" "$APK" --prerelease --target "$SHA" --title "APK $HASH" --notes "$SUBJECT" \
		|| { echo "PUBLISH_FAILED: create release"; exit 1; }
fi

# Keep the newest $KEEP apk-* pre-releases, delete the rest (and their apk-* tags).
gh release list --limit 100 --json tagName,isPrerelease,createdAt \
	--jq '[.[] | select(.isPrerelease and (.tagName | startswith("apk-")))] | sort_by(.createdAt) | reverse | .['"$KEEP"':][].tagName' \
	| while read -r old; do
		[ -n "$old" ] && gh release delete "$old" --yes --cleanup-tag && echo "deleted old pre-release $old"
	done

URL="$(gh release view "$TAG" --json url -q .url)"
echo "PUBLISHED: $URL"
