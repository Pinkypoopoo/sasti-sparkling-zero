#!/usr/bin/env bash
# EXPERIMENT (P2 step 6): the same game built for the Compatibility (GLES3) renderer, to
# time on the Redmi against the Mobile (Vulkan) build. It is a separate app
# ("SSZ Compat", package ...sastisparklingzero.compat) so both can sit on the phone, and
# it is never the default and never published as the main APK.
#   bash tools/export_compat.sh        -> build/ssz-compat.apk
# The project is copied to a scratch folder and only that copy is patched.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
ROOT="$PWD"
GODOT_BIN="${GODOT_BIN:-godot}"
PRESET="Android 144Hz Standalone"
OUT="$ROOT/build/ssz-compat.apk"
WORK="$(mktemp -d)"
LOG="$(mktemp)"
trap 'rm -rf "$WORK"; rm -f "$LOG"' EXIT
mkdir -p build

fail() { grep -E 'ERROR|error' "$LOG" | head -20; echo "COMPAT_EXPORT_FAILED: $*"; exit 1; }

# art/reference stays out of the copy (private study frames); .git and build are not needed.
tar --exclude=.git --exclude=build --exclude=art/reference --exclude=.godot -cf - . | (cd "$WORK" && tar -xf -)
printf '{"hash": "%s-compat", "subject": "Compatibility renderer experiment"}\n' "$(git rev-parse --short HEAD)" > "$WORK/build_id.json"

cd "$WORK" || exit 1
sed -i 's|^renderer/rendering_method="mobile"|renderer/rendering_method="gl_compatibility"|' project.godot
grep -q '^renderer/rendering_method.mobile' project.godot \
	|| sed -i 's|^renderer/rendering_method="gl_compatibility"|renderer/rendering_method="gl_compatibility"\nrenderer/rendering_method.mobile="gl_compatibility"|' project.godot
sed -i 's|^package/unique_name=.*|package/unique_name="com.pinkypoopoo.sastisparklingzero.compat"|; s|^package/name=.*|package/name="SSZ Compat"|' export_presets.cfg
grep -q 'gl_compatibility' project.godot || fail "could not switch the renderer in the copy"

"$GODOT_BIN" --headless --path . --import >"$LOG" 2>&1 || fail "asset import"
rm -f "$OUT"
"$GODOT_BIN" --headless --path . --export-debug "$PRESET" "$OUT" >"$LOG" 2>&1
[ -s "$OUT" ] || fail "no APK was written"
echo "  ok   $OUT ($(du -h "$OUT" | cut -f1))  renderer: gl_compatibility"
echo "Install: adb install -r build/ssz-compat.apk   (a separate app, 'SSZ Compat')"
