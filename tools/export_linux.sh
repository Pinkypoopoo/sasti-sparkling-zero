#!/usr/bin/env bash
# Builds the game for a Linux PC: build/linux/sasti-sparkling-zero.x86_64 (one file, nothing to install) and the same packed as .tar.gz.
#   bash tools/export_linux.sh
# Needs linux_release.x86_64 of the official Godot 4.7.1 export templates. Nothing is published. The save lies where Godot always puts it:
# ~/.local/share/godot/app_userdata/<name of the project>. Updates: a new file; the patches of the phones are for Android only (ota.gd).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
OUT="build/linux/sasti-sparkling-zero.x86_64"
LOG="$(mktemp)"
HOME_DIR="$(mktemp -d)" # an empty user folder: the first start of a new player
trap 'rm -f "$LOG"; rm -r -- "$HOME_DIR"' EXIT
fail() { grep -E 'ERROR|error' "$LOG" | head -20; echo "LINUX_EXPORT_FAILED: $*"; exit 1; }
mkdir -p build/linux
HASH="$(git rev-parse --short HEAD)"
printf '{"hash": "%s", "apk": "%s", "seq": %s, "native_fp": "%s", "subject": "%s"}\n' "$HASH" "$HASH" "$(git rev-list --count HEAD)" "$(bash tools/native_fp.sh)" "$(git log -1 --format=%s | tr -d '"\134')" > build_id.json
"$GODOT_BIN" --headless --path . --import >"$LOG" 2>&1 || fail "asset import"
rm -f "$OUT"
"$GODOT_BIN" --headless --path . --export-release "Linux PC" "$OUT" >"$LOG" 2>&1
[ -s "$OUT" ] || fail "no file was written"
chmod +x "$OUT"
(cd "$HOME_DIR" && XDG_DATA_HOME="$HOME_DIR" timeout 180 "$OLDPWD/$OUT" --headless --quit-after 600 >"$LOG" 2>&1) || fail "it does not start"
grep -qE 'SCRIPT ERROR|^ERROR: (Failed|Cannot|Resource file not found|No loader)' "$LOG" && fail "it does not start cleanly"
echo "  ok   it starts from another folder with an empty save"
tar -C build/linux -czf "build/linux/sasti-sparkling-zero-$HASH-linux.tar.gz" "$(basename "$OUT")" || fail "packing"
echo "LINUX_EXPORT_OK: $OUT ($(du -h "$OUT" | cut -f1)), packed $(du -h "build/linux/sasti-sparkling-zero-$HASH-linux.tar.gz" | cut -f1)"
