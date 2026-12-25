#!/usr/bin/env bash
# The iPad / iPhone test build: build/ios/ssz-ios-unsigned.ipa. UNSIGNED: no Apple account, no certificate, no secret is involved; whoever
# installs it signs it with an account of their own (docs/IPAD.md).
#   bash tools/export_ios.sh             on a Mac with Xcode (the GitHub job .github/workflows/ios_ipa.yml): project, then the IPA
#   bash tools/export_ios.sh --project   anywhere: only the Xcode project and its checks, the rehearsal on this PC
# SSZ_IOS_OUT=<folder> writes somewhere else. Needs Godot 4.7.1 and its iOS export template. A Mac has bash 3.2 and BSD tools: keep it plain.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
PRESET="iOS 120Hz ProMotion"
NAME="sasti_sparkling_zero"
OUT="${SSZ_IOS_OUT:-build/ios}"
IPA="ssz-ios-unsigned.ipa"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
LOG="$OUT/export.log"

fail() { grep -E 'ERROR|error:' "$LOG" 2>/dev/null | sort -u | head -30; tail -n 25 "$LOG" 2>/dev/null; echo "IOS_EXPORT_FAILED: $*"; exit 1; }

[ ! -e "$OUT/$NAME.xcodeproj" ] || { echo "IOS_EXPORT_FAILED: $OUT still holds an older project, use an empty folder"; exit 1; }
: > "$OUT/.gdignore" # else Godot takes the project's icons for pictures of the game, and the next APK carries them

# The label in the corner of the game, and the name of its benchmark file.
HASH="$(git rev-parse --short HEAD)"
printf '{"hash": "%s", "apk": "%s", "seq": %s, "subject": "%s"}\n' "$HASH" "$HASH" "$(git rev-list --count HEAD)" "$(git log -1 --format=%s | tr -d '"\134')" > build_id.json

# What counts is what Godot leaves behind (checked below, and the pack has to boot), not the number it exits with.
"$GODOT_BIN" --headless --path . --import > "$LOG" 2>&1 || echo "  note: the import ended with code $?"
# A debug build like the Android one. The preset stops at the Xcode project: Godot itself could only build a signed app.
"$GODOT_BIN" --headless --path . --export-debug "$PRESET" "$OUT/$NAME.ipa" > "$LOG" 2>&1 || echo "  note: the export ended with code $?"
[ -d "$OUT/$NAME.xcodeproj" ] && [ -s "$OUT/$NAME.pck" ] || fail "Godot wrote no Xcode project"
BROKEN='SCRIPT ERROR|Parse Error|^ERROR: (Failed|Cannot|Resource file not found|No loader)'
if grep -qE "$BROKEN" "$LOG"; then fail "Godot reported errors"; fi
python3 -I tools/ipa_check.py project "$OUT" "$NAME" || fail "the Xcode project is not what we want"
# The pack boots from somewhere else, as an iPad: a file that only works in the editor would show here.
EMPTY="$(mktemp -d)"
(cd "$EMPTY" && XDG_DATA_HOME="$EMPTY" SSZ_PRETEND_OS=iOS "$GODOT_BIN" --headless --main-pack "$OUT/$NAME.pck" --quit-after 600 > "$LOG" 2>&1)
if grep -qE "$BROKEN" "$LOG"; then fail "the pack does not boot cleanly"; fi
grep -q "OTA_BOOT check: disabled" "$LOG" || fail "the pack did not reach the boot scene, or asks for Android patches"
echo "  ok   the pack boots, and asks for no patch"
if [ "${1:-}" = --project ]; then echo "IOS_PROJECT_OK $OUT/$NAME.xcodeproj"; exit 0; fi

command -v xcodebuild > /dev/null || fail "an IPA can only be built on a Mac with Xcode (use --project here)"
xcodebuild -version
DERIVED="$(mktemp -d)" # not beside the project: it looks for libraries in every folder below its own
xcodebuild -project "$OUT/$NAME.xcodeproj" -scheme "$NAME" -configuration Release -sdk iphoneos -destination "generic/platform=iOS" \
	-derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
	ENABLE_DEBUG_DYLIB=NO COMPILER_INDEX_STORE_ENABLE=NO build > "$LOG" 2>&1 || fail "xcodebuild"
APP="$DERIVED/Build/Products/Release-iphoneos/$NAME.app"
[ -d "$APP" ] || fail "xcodebuild wrote no $NAME.app"
xcrun strip -S -x "$APP/$NAME" || fail "strip" # names of functions inside the engine: tens of MB nobody needs

rm -f "$OUT/$IPA"
mkdir -p "$OUT/ipa/Payload"
mv "$APP" "$OUT/ipa/Payload/" || fail "packing"
(cd "$OUT/ipa" && zip -q -r -y -9 "$OUT/$IPA" Payload) || fail "packing"
python3 -I tools/ipa_check.py ipa "$OUT/$IPA" || fail "the IPA is not what we want"
echo "IOS_IPA_OK $OUT/$IPA"
