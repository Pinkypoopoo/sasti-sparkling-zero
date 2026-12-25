#!/usr/bin/env bash
# A real online match, KO and rematch included, with a relay on this laptop, and afterwards: did both sides see the same fight?
#   bash tools/bot_match.sh <side 1> <side 2> [options]     a side is a phone (name, serial or Wi-Fi address, tools/find_phone.sh) or the word pc
#     pc pc                      two copies on this PC, no phone, no window
#     <serial> pc                a phone against a copy on this PC
#     <serial 1> <serial 2>      two phones, each reaches the relay through its own USB cable
# Options: --human       (side 1 is a phone and you play on it; the bot waits in every round until you move or strike)
#          --rounds N (default 2) | --hp 0.4 (share of the health a round starts with) | --seconds N (default 300, with a person 600)
#          --delay MS --jitter MS (a worse line than the cable) | --slots A,B (which fighters; empty = what the phone wears) | --out DIR
# Phones need the game with auto_pvp.gd's relay words. It installs nothing, deletes nothing and changes no setting; the adb reverse it opens
# is closed again. Nothing is uploaded: the relay (relay/local.mjs) only listens on 127.0.0.1. A phone in a call is left alone.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

PKG="com.pinkypoopoo.sastisparklingzero"
ADB="${ADB:-$(command -v adb || echo "$HOME/Android/Sdk/platform-tools/adb")}"
GODOT_BIN="${GODOT_BIN:-godot}"
PORT="${RELAY_PORT:-8787}"
ROUNDS=2; HP=1; SECS=""; DELAY=0; JITTER=0; HUMAN=0; SLOTS=","; OUT=""
die() { echo "BOT_MATCH_FAILED: $*" >&2; exit 1; }

[ $# -ge 2 ] || { sed -n 2,13p "$0"; exit 1; }
WHO=("$1" "$2"); shift 2
ROLE=(host join)
{ [ "${WHO[0]}" = pc ] || [ "${WHO[0]}" != "${WHO[1]}" ]; } || die "one phone cannot play against itself"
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
[ "$HUMAN" = 0 ] || [ "${WHO[0]}" != pc ] || die "--human needs a phone as side 1"
[ -n "$SECS" ] || SECS=$((HUMAN == 1 ? 600 : 300))
[ -n "$OUT" ] || OUT="$(mktemp -d)"
mkdir -p "$OUT"
CODE="BOT$(date +%H%M%S)" # one room per run, and the way to find this run in a log that holds several
A() { "$ADB" -s "$@"; }
for i in 0 1; do
	[ "${WHO[i]}" != pc ] || continue
	WHERE="$(ADB="$ADB" bash tools/find_phone.sh "${WHO[i]}")" || die "$WHERE"
	WHO[i]="${WHERE##* }"
done

for who in "${WHO[@]}"; do
	[ "$who" != pc ] || continue
	A "$who" get-state >/dev/null 2>&1 || die "$who is not on adb"
	# The mode it is in now: the same dump also lists the calls of the last days.
	CALL="$(A "$who" shell "dumpsys telephony.registry | grep mCallState; dumpsys audio | grep 'Actual mode'" 2>/dev/null)"
	if grep -qE "mCallState=[12]|IN_COMMUNICATION|IN_CALL" <<<"$CALL"; then die "$who is in a call"; fi
	echo "$who: $(ADB="$ADB" bash tools/phone_state.sh "$who")"
done

node relay/local.mjs --port "$PORT" --delay "$DELAY" --jitter "$JITTER" > "$OUT/relay.log" 2>&1 &
RELAY=$!
REVERSED=()
tidy() {
	kill "$RELAY" 2>/dev/null
	for s in "${REVERSED[@]}"; do A "$s" reverse --remove "tcp:$PORT" >/dev/null 2>&1; done
}
trap tidy EXIT
sleep 1
grep -q RELAY_READY "$OUT/relay.log" || die "the relay did not start: $(head -3 "$OUT/relay.log")"

PID=(0 0)
for i in 0 1; do
	who="${WHO[i]}"; role="${ROLE[i]}"
	slot="$([ "$i" = 0 ] && echo "${SLOTS%%,*}" || echo "${SLOTS##*,}")"
	play="$([ "$i" = 0 ] && [ "$HUMAN" = 1 ] && echo human || echo bot)"
	WORDS="ssz_pvp role=$role relay=ws://127.0.0.1:$PORT code=$CODE pass=bot play=$play rounds=$ROUNDS hp=$HP seconds=$SECS wait=$HUMAN${slot:+ slot=$slot}"
	if [ "$who" = pc ]; then
		mkdir -p "$OUT/$role" # a user folder of its own, so it never touches the saves of this PC
		# shellcheck disable=SC2086  # the words are words
		XDG_DATA_HOME="$OUT/$role" timeout $((SECS + 240)) "$GODOT_BIN" --headless --path . -- $WORDS > "$OUT/$role.log" 2>&1 &
		PID[i]=$!
		continue
	fi
	A "$who" reverse "tcp:$PORT" "tcp:$PORT" >/dev/null || die "$who: no way to the laptop's relay (adb reverse)"
	REVERSED+=("$who")
	A "$who" shell "input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard; am force-stop $PKG" >/dev/null 2>&1
	A "$who" shell "run-as $PKG sh -c 'echo \"$WORDS\" > files/remote_pvp.args'" || die "$who: could not hand the words to the game"
	ACT="$(A "$who" shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$PKG" 2>/dev/null | tr -d '\r' | tail -1)"
	A "$who" shell am start -n "${ACT:-$PKG/com.godot.game.GodotApp}" >/dev/null || die "$who: could not start the game"
done
echo "room $CODE is being opened$([ "$HUMAN" = 1 ] && echo "; you play on ${WHO[0]}")"

pull() { A "$1" shell "run-as $PKG cat files/remote_pvp.log" 2>/dev/null | tr -d '\r' > "$2"; }
finished() { # side number: a copy has ended, a phone has written its result (the small file: a phone in a fight is left alone)
	if [ "${WHO[$1]}" = pc ]; then ! kill -0 "${PID[$1]}" 2>/dev/null; else A "${WHO[$1]}" shell "run-as $PKG cat files/remote_pvp.json" 2>/dev/null | grep -q "\"$CODE\""; fi
}
BEGAN=$SECONDS; ASKED=0
while [ $((SECONDS - BEGAN)) -lt $((SECS + 240)) ]; do
	sleep 2
	if finished 0 && finished 1; then break; fi
	if [ "$ASKED" = 0 ] && [ $((SECONDS - BEGAN)) -gt 90 ]; then
		ASKED=1
		for who in "${WHO[@]}"; do
			[ "$who" != pc ] || continue
			pull "$who" "$OUT/begun.log"
			grep -q "SSZ_MATCH_START .*code=$CODE " "$OUT/begun.log" || die "$who did not begin the test match in 90 s: the game there is too old for it (it needs the newest patch), or it is not in front"
		done
	fi
done
for i in 0 1; do
	if [ "${WHO[i]}" = pc ]; then
		wait "${PID[i]}"
		ERRORS="$(grep -E "SCRIPT ERROR|^ERROR:|leaked|still in use" "$OUT/${ROLE[i]}.log" | grep -v material_get_instance_shader_parameters)"
		[ -z "$ERRORS" ] || { head -3 <<<"$ERRORS"; echo "BOT_MATCH: $(wc -l <<<"$ERRORS") error lines in the ${ROLE[i]}'s log"; }
	else
		pull "${WHO[i]}" "$OUT/${ROLE[i]}.log"
		# The bot's phone is put away; the one a person plays on stays as it is.
		if [ "$i" = 1 ] || [ "$HUMAN" = 0 ]; then A "${WHO[i]}" shell am force-stop "$PKG" >/dev/null 2>&1; fi
		echo "${WHO[i]}: $(ADB="$ADB" bash tools/phone_state.sh "${WHO[i]}")"
	fi
done

echo "relay: $(node -e "fetch('http://127.0.0.1:$PORT/stats').then(r=>r.text()).then(t=>console.log(t))")"
echo "logs: $OUT"
python3 -I tools/match_compare.py "$OUT/host.log" "$OUT/join.log" --code "$CODE"
RC=$?
[ "$HUMAN" = 0 ] || python3 -I tools/atk_report.py "$OUT/host.log" "$OUT/join.log" --all
exit $RC
