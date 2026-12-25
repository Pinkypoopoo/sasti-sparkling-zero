#!/usr/bin/env bash
# Gate [21] driver: two headless game processes, host and client, over loopback.
#   bash tools/pvp_net_test.sh [output-dir]
# Each side runs pvp_net_test.gd and checks its half of a scripted round. Exit 0 only when
# both print PVP_NET_PASS and neither log shows a script error or a leak.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
OUT="${1:-$(mktemp -d)}"
mkdir -p "$OUT"
HOST_PORT=7778
CLIENT_PORT=7779

rc=0
# Two rounds: the host taps REMATCH first, then the client does (the handshake must not care).
for FIRST in host client; do
	echo "-- rematch asked first by the $FIRST --"
	PVP_FIRST=$FIRST PVP_ROLE=host PVP_PORT=$HOST_PORT PVP_PEER_PORT=$CLIENT_PORT \
		timeout 150 "$GODOT_BIN" --headless --path . --script res://pvp_net_test.gd > "$OUT/host_$FIRST.log" 2>&1 &
	HP=$!
	sleep 2
	PVP_FIRST=$FIRST PVP_ROLE=client PVP_PORT=$CLIENT_PORT PVP_PEER_PORT=$HOST_PORT \
		timeout 150 "$GODOT_BIN" --headless --path . --script res://pvp_net_test.gd > "$OUT/client_$FIRST.log" 2>&1 &
	CP=$!
	wait $HP; HRC=$?
	wait $CP; CRC=$?
	for side in host client; do
		LOG="$OUT/${side}_$FIRST.log"
		grep -E "^  FAIL |PVP_NET_" "$LOG"
		grep -q "PVP_NET_PASS $side" "$LOG" || { echo "PVP_NET_FAILED: $side did not pass (see $LOG)"; rc=1; }
		# Captured first: `| head -3 | grep -q .` under pipefail came out false as soon as there were MANY errors (the greps before it die
		# of the closed pipe), so a log with 1,600 script errors passed (seen 2026-12-25).
		ERRORS="$(grep -E "SCRIPT ERROR|^ERROR:|leaked|still in use" "$LOG" | grep -v "material_get_instance_shader_parameters")"
		if [ -n "$ERRORS" ]; then
			head -3 <<<"$ERRORS"
			echo "PVP_NET_FAILED: $side logged errors or leaks ($(wc -l <<<"$ERRORS") lines)"; rc=1
		fi
	done
	echo "host exit $HRC, client exit $CRC"
done
[ $rc -eq 0 ] && echo "PVP_NET_ALL_PASS"
exit $rc
