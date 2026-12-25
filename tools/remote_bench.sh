#!/usr/bin/env bash
# Runs the game's own benchmark on a phone over Wi-Fi ADB and writes a one-screen summary.
#   bash tools/remote_bench.sh --connect 192.168.1.50:37123 [--tier LOW] [--ab]   (default: the ~1 min three-region bench)
#   bash tools/remote_bench.sh --pair 192.168.1.50:41000 --code 123456 --connect 192.168.1.50:37123
#   bash tools/remote_bench.sh --serial redmi                 (a name, USB serial or Wi-Fi address: tools/find_phone.sh)
# Options: --apk FILE (default build/ssz-debug.apk) | --no-install | --seconds N (window length)
#          --stay-awake (switches the phone's stay-awake-on-charge on, and OFF again at the end: not for a rig that keeps it on)
#          --only a,b (A/B: price just these features, five rounds each; keys = AB_FEATURES in perf_hud.gd)
#          --seed N (A/B order) | --timeout S (default 300, or 2400 with --ab) | --commit (git add + commit the result)
#          --set key:value+key:value (Tab 8 values for this run only, e.g. ink_v2:1) | --cap N (frame limit, 0 = the screen's rate)
#          --passes N (every arena N times in one go, without a restart: for tools/stutter_report.py)
#          --label NAME (goes into the file name; tools/bench_looks.sh runs several labelled benches back to back)
# Setup once per phone: docs/REMOTE_BENCH.md. Nothing is typed on the phone after that.
# Output: bench/<device>/<date>.md (+ .json and a git-ignored .log).
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

PKG="com.pinkypoopoo.sastisparklingzero"
ADB="${ADB:-$(command -v adb || echo "$HOME/Android/Sdk/platform-tools/adb")}"
APK="build/ssz-debug.apk"
TIER="LOW"; MODE="bench"; SECONDS_ARG=""; SEED_ARG=""; ONLY_ARG=""; TIMEOUT=""
SERIAL=""; CONNECT=""; PAIR=""; CODE=""; INSTALL=1; COMMIT=0; STAY_AWAKE=0; SET_ARG=""; CAP_ARG=""; PASSES_ARG=""; LABEL=""

die() { echo "REMOTE_BENCH_FAILED: $*" >&2; exit 1; }
while [ $# -gt 0 ]; do
	case "$1" in
		--serial) SERIAL="$2"; shift 2 ;;
		--connect) CONNECT="$2"; shift 2 ;;
		--pair) PAIR="$2"; shift 2 ;;
		--code) CODE="$2"; shift 2 ;;
		--apk) APK="$2"; shift 2 ;;
		--tier) TIER="$2"; shift 2 ;;
		--mode) MODE="$2"; shift 2 ;;
		--ab) MODE="ab"; shift ;;
		--seconds) SECONDS_ARG="$2"; shift 2 ;;
		--seed) SEED_ARG="$2"; shift 2 ;;
		--only) ONLY_ARG="$2"; MODE="ab"; shift 2 ;;
		--timeout) TIMEOUT="$2"; shift 2 ;;
		--no-install) INSTALL=0; shift ;;
		--commit) COMMIT=1; shift ;;
		--stay-awake) STAY_AWAKE=1; shift ;;
		--set) SET_ARG="$2"; shift 2 ;;
		--cap) CAP_ARG="$2"; shift 2 ;;
		--passes) PASSES_ARG="$2"; shift 2 ;;
		--label) LABEL="$2"; shift 2 ;;
		-h|--help) sed -n 2,17p "$0"; exit 0 ;;
		*) die "unknown option $1" ;;
	esac
done
[ -x "$ADB" ] || die "adb not found (set ADB=/path/to/adb)"
case "$MODE" in ab|bench) ;; *) die "--mode must be ab or bench" ;; esac
[ -n "$TIMEOUT" ] || { [ "$MODE" = ab ] && TIMEOUT=2400 || TIMEOUT=300; }

"$ADB" start-server >/dev/null 2>&1
# Android 11+: pairing is a one-time step with the six-digit code from the phone.
if [ -n "$PAIR" ]; then
	[ -n "$CODE" ] || die "--pair needs --code <six digits from the phone's pairing dialog>"
	"$ADB" pair "$PAIR" "$CODE" || die "pairing failed (code expired? phone and PC on the same Wi-Fi?)"
fi
if [ -n "$CONNECT" ]; then
	"$ADB" connect "$CONNECT" | tee /dev/stderr | grep -qE "connected to|already connected" || die "could not connect to $CONNECT (Wireless debugging on? the connect port differs from the pairing port)"
	[ -n "$SERIAL" ] || SERIAL="$CONNECT"
fi
if [ -z "$SERIAL" ]; then
	mapfile -t DEVS < <("$ADB" devices | awk 'NR>1 && $2=="device" {print $1}')
	[ "${#DEVS[@]}" -eq 1 ] || die "give --serial: ${#DEVS[@]} devices connected (${DEVS[*]:-none})"
	SERIAL="${DEVS[0]}"
fi
WHERE="$(ADB="$ADB" bash tools/find_phone.sh "$SERIAL")" || die "$WHERE"
SERIAL="${WHERE##* }" # over USB or Wi-Fi, whichever is there
A() { "$ADB" -s "$SERIAL" "$@"; }
A get-state >/dev/null 2>&1 || die "device $SERIAL is not reachable"

MODEL="$(A shell getprop ro.product.model | tr -d '\r')"
DEVICE="$(printf '%s' "${MODEL:-unknown}" | tr -c 'A-Za-z0-9._-' '-' | sed 's/-*$//')"
DATE="$(date +%Y-%m-%d_%H%M)"
OUT="bench/$DEVICE"; mkdir -p "$OUT"
BASE="$OUT/$DATE${LABEL:+_$LABEL}"
echo "device: $MODEL ($SERIAL)  tier: $TIER  mode: $MODE"

thermal() { ADB="$ADB" bash tools/phone_state.sh "$SERIAL"; }
THERMAL_BEFORE="$(thermal)"
echo "phone: $THERMAL_BEFORE"

if [ "$INSTALL" = 1 ]; then
	if [ ! -f "$APK" ]; then
		# No local build: take the newest published pre-release.
		TAG="$(gh release list --limit 10 2>/dev/null | awk '/apk-/ {print $1; exit}')"
		[ -n "$TAG" ] || die "no $APK and no apk-* release found (run tools/export_android.sh)"
		mkdir -p build && gh release download "$TAG" --pattern 'ssz-debug.apk' --dir build --clobber || die "download of $TAG failed"
	fi
	A install -r -g "$APK" >/dev/null || die "install failed (signature differs from the installed copy? never uninstall for it: the save would be lost)"
	echo "installed $APK"
fi

# Wake and unlock for the run. The stay-awake setting is the phone owner's: touched only when asked.
[ "$STAY_AWAKE" = 1 ] && A shell svc power stayon true >/dev/null 2>&1
A shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1
A shell wm dismiss-keyguard >/dev/null 2>&1
[ "$STAY_AWAKE" = 1 ] && trap 'A shell svc power stayon false >/dev/null 2>&1' EXIT

WORDS="ssz_bench tier=$TIER mode=$MODE"
[ -n "$SECONDS_ARG" ] && WORDS="$WORDS seconds=$SECONDS_ARG"
[ -n "$SEED_ARG" ] && WORDS="$WORDS seed=$SEED_ARG"
[ -n "$ONLY_ARG" ] && WORDS="$WORDS only=$(echo "$ONLY_ARG" | tr "," "+")"
[ -n "$SET_ARG" ] && WORDS="$WORDS set=$SET_ARG"
[ -n "$CAP_ARG" ] && WORDS="$WORDS cap=$CAP_ARG"
[ -n "$PASSES_ARG" ] && WORDS="$WORDS passes=$PASSES_ARG"
A shell am force-stop "$PKG" >/dev/null 2>&1
# Nothing on the phone is deleted, its log neither: only lines from here on count, and only the game's own (and those of a crash).
FROM="$(A shell "date '+%m-%d %H:%M:%S.000'" | tr -d '\r')"
logs() { A logcat -d -T "$FROM" -s 'godot:*' 'AndroidRuntime:*' 'DEBUG:*' 'libc:*' 2>/dev/null; }
# The same words go in two ways: a launch extra (command line) and a file the game reads (and deletes) on start.
A shell "run-as $PKG sh -c 'echo \"$WORDS\" > files/remote_bench.args'" >/dev/null 2>&1
ACT="$(A shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$PKG" 2>/dev/null | tr -d '\r' | tail -1)"
[ -n "$ACT" ] || ACT="$PKG/com.godot.game.GodotApp"
CMD="--,$(echo "$WORDS" | tr ' ' ',')"
A shell am start -n "$ACT" --esa command_line_params "$CMD" >/dev/null || die "could not launch $ACT"
echo "launched: $WORDS  (waiting up to ${TIMEOUT}s, no hands needed)"

START=$SECONDS
RESULT_PATH=""
while [ $((SECONDS - START)) -lt "$TIMEOUT" ]; do
	LINES="$(logs | tr -d '\r' | grep -E "REMOTE_BENCH_|REFRESH_REQUEST")"
	if echo "$LINES" | grep -q REMOTE_BENCH_FAILED; then die "$(echo "$LINES" | grep REMOTE_BENCH_FAILED | tail -1)"; fi
	RESULT_PATH="$(echo "$LINES" | sed -n 's/.*REMOTE_BENCH_DONE //p' | tail -1)"
	[ -n "$RESULT_PATH" ] && break
	# The process can take a few seconds to appear after `am start` (slow phones): only call it dead after ~15 s without a pid.
	if [ -z "$(A shell pidof "$PKG" 2>/dev/null | tr -d '\r')" ]; then
		GONE=1
		for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
			sleep 1
			[ -n "$(A shell pidof "$PKG" 2>/dev/null | tr -d '\r')" ] && { GONE=0; break; }
		done
		if [ "$GONE" = 1 ]; then
			logs > "$BASE.log"
			die "the game is no longer running after 15 s without a process (crash? see $BASE.log)"
		fi
	fi
	printf '\r  running %ds ... ' $((SECONDS - START))
	sleep 10
done
echo
logs > "$BASE.log"
[ -n "$RESULT_PATH" ] || die "timed out after ${TIMEOUT}s; log: $BASE.log"

# Where the app's data lives differs by Android version: try a plain pull, then run-as.
if ! A pull "$RESULT_PATH" "$BASE.json" >/dev/null 2>&1; then
	A shell run-as "$PKG" cat "$RESULT_PATH" > "$BASE.json" 2>/dev/null || A shell run-as "$PKG" cat files/remote_bench.json > "$BASE.json" 2>/dev/null
fi
[ -s "$BASE.json" ] && python3 -I -c "import json,sys; json.load(open(sys.argv[1]))" "$BASE.json" 2>/dev/null || die "could not pull a valid result from $RESULT_PATH"
THERMAL_AFTER="$(thermal)"
# Battery and heat belong to the numbers: they go into the result file too (tools/bench_table.py shows them).
python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["phone"]={"before":sys.argv[2],"after":sys.argv[3]}; json.dump(d,open(p,"w"),indent="\t")' "$BASE.json" "$THERMAL_BEFORE" "$THERMAL_AFTER"
REFRESH_LINE="$(grep -h "REFRESH_REQUEST" "$BASE.log" | tail -1 | sed 's/.*REFRESH_REQUEST //')"
python3 -I tools/bench_summary.py "$BASE.json" --device "$MODEL" --serial "$SERIAL" \
	--thermal-before "$THERMAL_BEFORE" --thermal-after "$THERMAL_AFTER" --refresh-line "${REFRESH_LINE:-none in the log}" > "$BASE.md" || die "summary failed"
cat "$BASE.md"
echo "saved $BASE.md"
if [ "$COMMIT" = 1 ]; then
	git add "$BASE.md" "$BASE.json" && git commit -q -m "bench: $MODEL $DATE ($TIER, $MODE)" \
		-m "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>" -m "Claude-Session: https://claude.ai/code/session_011v51fCxGCTnQpjDjBUrEMT" && echo "committed"
fi
echo REMOTE_BENCH_OK
