#!/usr/bin/env bash
# A real online match, KO and rematch included, with a relay on this laptop, and afterwards: did both sides see the same fight?
#   bash tools/bot_match.sh pc [options]                          two copies on this PC, no window
#   bash tools/bot_match.sh phones <serial 1> <serial 2> [options]   two phones on USB; each reaches the relay through its own cable
# Options: --human       (phones: the first phone is played by you, the second by the bot)
#          --rounds N (default 2) | --hp 0.4 (share of the health a round starts with) | --seconds N (default 300, with a person 600)
#          --delay MS --jitter MS (a worse line than the cable) | --slots A,B (pc: which fighters) | --out DIR
# Needs the game with auto_pvp.gd's relay words on both phones. It installs nothing, deletes nothing and changes no setting; the adb
# reverse it opens is closed again. Nothing is uploaded: the relay (relay/local.mjs) only listens on 127.0.0.1.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

PKG="com.pinkypoopoo.sastisparklingzero"
ADB="${ADB:-$(command -v adb || echo "$HOME/Android/Sdk/platform-tools/adb")}"
GODOT_BIN="${GODOT_BIN:-godot}"
PORT="${RELAY_PORT:-8787}"
ROUNDS=2; HP=1; SECS=""; DELAY=0; JITTER=0; HUMAN=0; SLOTS=","; OUT=""
die() { echo "BOT_MATCH_FAILED: $*" >&2; exit 1; }

WHERE="${1:-}"; shift || true
case "$WHERE" in
	pc) ;;
	phones) A="${1:-}"; B="${2:-}"; [ -n "$A" ] && [ -n "$B" ] && [ "$A" != "$B" ] || die "give two different serials (adb devices)"; shift 2 ;;
	*) sed -n 2,10p "$0"; exit 1 ;;
esac
while [ $# -gt 0 ]; do
	case "$1" in
		--human) HUMAN=1; shift ;;
		--rounds) ROUNDS="$2"; shift 2 ;;
		--hp) HP="$2"; shift 2 ;;
		--seconds) SECS="$2"; shift 2 ;;
		--delay) DELAY="$2"; shift 2 ;;
		--jitter) JITTER="$2"; shift 2 ;;
		--slots) SLOTS="$2"; shift 2 ;;
		--out) OUT="$2"; shift 2 ;;
		*) die "unknown option $1" ;;
	esac
done
[ "$WHERE" = phones ] || HUMAN=0
[ -n "$SECS" ] || SECS=$((HUMAN == 1 ? 600 : 300))
[ -n "$OUT" ] || OUT="$(mktemp -d)"
mkdir -p "$OUT"
CODE="BOT$(date +%H%M%S)" # one room per run, and the way to find this run in a log that holds several

node relay/local.mjs --port "$PORT" --delay "$DELAY" --jitter "$JITTER" > "$OUT/relay.log" 2>&1 &
RELAY=$!
REVERSED=()
tidy() {
	kill "$RELAY" 2>/dev/null
	for s in "${REVERSED[@]}"; do "$ADB" -s "$s" reverse --remove "tcp:$PORT" >/dev/null 2>&1; done
}
trap tidy EXIT
sleep 1
grep -q RELAY_READY "$OUT/relay.log" || die "the relay did not start: $(head -3 "$OUT/relay.log")"

words() { # role play slot
	echo "ssz_pvp role=$1 relay=ws://127.0.0.1:$PORT code=$CODE pass=bot play=$2 rounds=$ROUNDS hp=$HP seconds=$SECS${3:+ slot=$3}"
}

if [ "$WHERE" = pc ]; then
	for side in host join; do
		slot="$([ "$side" = host ] && echo "${SLOTS%%,*}" || echo "${SLOTS##*,}")"
		mkdir -p "$OUT/$side" # each copy has its own user folder, so neither touches the saves of this PC
		# shellcheck disable=SC2046  # the words are words
		XDG_DATA_HOME="$OUT/$side" timeout $((SECS + 240)) "$GODOT_BIN" --headless --path . -- $(words "$side" bot "$slot") > "$OUT/$side.log" 2>&1 &
		eval "PID_$side=$!"
	done
	wait "$PID_host"; wait "$PID_join"
	ERRORS="$(cat "$OUT/host.log" "$OUT/join.log" | grep -E "SCRIPT ERROR|^ERROR:|leaked|still in use" | grep -v material_get_instance_shader_parameters)"
	[ -z "$ERRORS" ] || { head -3 <<<"$ERRORS"; echo "BOT_MATCH: $(wc -l <<<"$ERRORS") error lines in the logs"; }
else
	for s in "$A" "$B"; do
		"$ADB" -s "$s" get-state >/dev/null 2>&1 || die "$s is not on adb"
		"$ADB" -s "$s" reverse "tcp:$PORT" "tcp:$PORT" >/dev/null || die "$s: no way to the laptop's relay (adb reverse)"
		REVERSED+=("$s")
		echo "$s: $(ADB="$ADB" bash tools/phone_state.sh "$s")"
	done
	start() { # serial, words
		"$ADB" -s "$1" shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1
		"$ADB" -s "$1" shell wm dismiss-keyguard >/dev/null 2>&1
		"$ADB" -s "$1" shell am force-stop "$PKG" >/dev/null 2>&1
		"$ADB" -s "$1" shell "run-as $PKG sh -c 'echo \"$2\" > files/remote_pvp.args'" || die "$1: could not hand the words to the game"
		local act
		act="$("$ADB" -s "$1" shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$PKG" 2>/dev/null | tr -d '\r' | tail -1)"
		"$ADB" -s "$1" shell am start -n "${act:-$PKG/com.godot.game.GodotApp}" >/dev/null || die "$1: could not start the game"
	}
	pull() { "$ADB" -s "$1" shell "run-as $PKG cat files/remote_pvp.log" 2>/dev/null | tr -d '\r' > "$2"; }
	start "$A" "$(words host "$([ "$HUMAN" = 1 ] && echo human || echo bot)" "")"
	start "$B" "$(words join bot "")"
	echo "both games are starting, room $CODE$([ "$HUMAN" = 1 ] && echo "; you play on $A")"
	BEGAN=$SECONDS
	ASKED=0
	while [ $((SECONDS - BEGAN)) -lt $((SECS + 240)) ]; do
		sleep 5
		DONE=0
		for s in "$A" "$B"; do # the small result file, not the log: a phone in a fight is left alone
			if "$ADB" -s "$s" shell "run-as $PKG cat files/remote_pvp.json" 2>/dev/null | grep -q "\"$CODE\""; then DONE=$((DONE + 1)); fi
		done
		printf '\r  %4d s, %d of 2 sides finished ' $((SECONDS - BEGAN)) "$DONE"
		[ "$DONE" -eq 2 ] && break
		if [ "$ASKED" = 0 ] && [ $((SECONDS - BEGAN)) -gt 90 ]; then
			ASKED=1
			for s in "$A" "$B"; do
				pull "$s" "$OUT/begun.log"
				grep -q "SSZ_MATCH_START .*code=$CODE " "$OUT/begun.log" || die "$s did not begin the test match in 90 s: the game there is too old for it (it needs the newest patch), or it is not in front"
			done
		fi
	done
	echo
	pull "$A" "$OUT/host.log"; pull "$B" "$OUT/join.log"
	# The bot's phone is put away; the one a person plays on stays as it is.
	for s in "$B" $([ "$HUMAN" = 1 ] || echo "$A"); do "$ADB" -s "$s" shell am force-stop "$PKG" >/dev/null 2>&1; done
fi

echo "relay: $(node -e "fetch('http://127.0.0.1:$PORT/stats').then(r=>r.text()).then(t=>console.log(t))")"
echo "logs: $OUT"
python3 -I tools/match_compare.py "$OUT/host.log" "$OUT/join.log" --code "$CODE"
