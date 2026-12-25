#!/usr/bin/env bash
# Gate [28] driver: the relay's own rules, then two headless games through a local relay with 100 ms delay, 40 ms jitter and one
# cut line.   bash tools/pvp_online_test.sh [output-dir]     Needs node (no packages).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
OUT="${1:-$(mktemp -d)}"
mkdir -p "$OUT"
PORT="${RELAY_PORT:-8787}"
rc=0
node relay/test.mjs > "$OUT/relay.log" 2>&1 || { grep FAIL "$OUT/relay.log"; echo "PVP_ONLINE_FAILED: relay rules"; rc=1; }
node relay/local.mjs --port "$PORT" --delay 100 --jitter 40 --drop-join-after 9500 > "$OUT/local.log" 2>&1 &
RELAY=$!
trap 'kill $RELAY 2>/dev/null' EXIT
sleep 1
for side in host client; do
	PVP_ROLE=$side PVP_RELAY="ws://127.0.0.1:$PORT" timeout 120 "$GODOT_BIN" --headless --path . --script res://pvp_online_test.gd > "$OUT/$side.log" 2>&1 &
	eval "PID_$side=$!"
done
wait "$PID_host"; wait "$PID_client"
for side in host client; do
	grep -E "^  FAIL " "$OUT/$side.log"
	grep -q "PVP_ONLINE_PASS $side" "$OUT/$side.log" || { echo "PVP_ONLINE_FAILED: $side (see $OUT/$side.log)"; rc=1; }
	# Captured first: with `| head -3 | grep .` under pipefail a log with very many errors passed (see tools/pvp_net_test.sh).
	ERRORS="$(grep -E "SCRIPT ERROR|^ERROR:|leaked|still in use" "$OUT/$side.log" | grep -v "material_get_instance_shader_parameters")"
	if [ -n "$ERRORS" ]; then
		head -3 <<<"$ERRORS"
		echo "PVP_ONLINE_FAILED: $side logged errors ($(wc -l <<<"$ERRORS") lines)"; rc=1
	fi
done
STATS=$(node -e "fetch('http://127.0.0.1:$PORT/stats').then(r=>r.text()).then(t=>console.log(t))")
echo "relay: $STATS"
node -e "const s=$STATS; process.exit(s.cuts===1 && s.peakPerSecond<=31 ? 0 : 1)" || { echo "PVP_ONLINE_FAILED: cuts or packets a second out of bounds"; rc=1; }
[ $rc -eq 0 ] && echo "PVP_ONLINE_ALL_PASS"
exit $rc
