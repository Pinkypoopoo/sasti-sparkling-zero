#!/usr/bin/env bash
# After a patch is published: for every phone on adb, cold-start it, confirm the label shows the new patch, run the
# remote bench (LOW on a Redmi, HIGH on an iQOO/vivo) and print one summary line per phone.
#   bash tools/post_patch_check.sh <commit> [--record]       (export_patch.sh calls it; SSZ_NO_POST=1 skips it)
# Env: SSZ_POST_TIER=LOW|HIGH forces the tier | SSZ_POST_RECORD=1 same as --record (scrcpy, 20 s clip into bench/<device>/)
# Output per phone: OTA_BOOT lines, bench/<device>/<stamp>.md|.json, optional .mp4, and a line:
#   device | patch | tier | avg fps | 1% low | GPU ms | vs previous run on the same device and tier
# Exit 0 = every phone had the patch mounted and benched (or no phone / skipped); 1 = a phone failed a step.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
COMMIT="${1:-}"; [ -n "$COMMIT" ] || { echo "usage: post_patch_check.sh <commit> [--record]" >&2; exit 2; }
COMMIT="${COMMIT:0:7}"
RECORD="${SSZ_POST_RECORD:-0}"; [ "${2:-}" = "--record" ] && RECORD=1
[ "${SSZ_NO_POST:-0}" = 1 ] && { echo "POST_PATCH: skipped (SSZ_NO_POST=1)"; exit 0; }
PKG="com.pinkypoopoo.sastisparklingzero"
ADB="${ADB:-$(command -v adb || echo "$HOME/Android/Sdk/platform-tools/adb")}"
[ -x "$ADB" ] || { echo "POST_PATCH: adb not found, skipped"; exit 0; }
mapfile -t DEVS < <("$ADB" devices | awk 'NR>1 && $2=="device" {print $1}')
[ "${#DEVS[@]}" -gt 0 ] || { echo "POST_PATCH: no phone on adb, skipped"; exit 0; }

# Before each phase: adb still there, screen awake, keyguard gone. One try to wake/dismiss, no retry loops; a lost adb or a
# PIN/pattern lock is reported (ADB_LOST / PHONE_LOCKED) and that phone is skipped.
phone_ready() {
	local step="$1"
	[ "$(A get-state 2>/dev/null | tr -d '\r')" = "device" ] || { echo "ADB_LOST: $MODEL ($S) is not reachable $step; skipping it (no retries)"; return 1; }
	local awake locked
	# Capture first, then grep: with pipefail a `grep -q` that exits early makes the upstream command fail (SIGPIPE).
	awake() { local out; out="$(A shell dumpsys power 2>/dev/null | tr -d '\r')"; [[ "$out" == *"mWakefulness=Awake"* ]]; }
	locked() { local out; out="$(A shell dumpsys window 2>/dev/null | tr -d '\r')"; [[ "$out" == *"isKeyguardShowing=true"* ]]; }
	if ! awake; then
		A shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1; sleep 1
		awake || { echo "PHONE_ASLEEP: $MODEL ($S) did not wake $step; skipping it"; return 1; }
	fi
	if locked; then
		A shell wm dismiss-keyguard >/dev/null 2>&1; A shell input swipe 540 1800 540 600 >/dev/null 2>&1; sleep 1
		locked && { echo "PHONE_LOCKED: $MODEL ($S) shows a lock screen $step (PIN/pattern?); skipping it"; return 1; }
	fi
	return 0
}

FAILED=0
for S in "${DEVS[@]}"; do
	A() { "$ADB" -s "$S" "$@"; }
	MODEL="$(A shell getprop ro.product.model | tr -d '\r')"
	MAKER="$(A shell getprop ro.product.manufacturer | tr -d '\r' | tr 'A-Z' 'a-z')"
	case "$MAKER" in vivo|iqoo) TIER="HIGH" ;; *) TIER="LOW" ;; esac
	[ -n "${SSZ_POST_TIER:-}" ] && TIER="$SSZ_POST_TIER"
	DEVICE="$(printf '%s' "${MODEL:-unknown}" | tr -c 'A-Za-z0-9._-' '-' | sed 's/-*$//')"
	echo "== $MODEL ($S) tier $TIER, patch $COMMIT =="
	phone_ready "before the cold start" || { FAILED=1; continue; }

	# 1. cold start, wait for the boot line (the patch downloads and mounts in the same boot). GitHub may still hand the phone
	# a cached release list without the new patch: one more start a minute later settles it.
	for TRY in 1 2; do
	[ "$TRY" = 1 ] || { echo "  the phone still saw the previous patch; starting it once more in 60 s"; sleep 60; }
	A shell am force-stop "$PKG" >/dev/null 2>&1
	FROM="$(A shell "date '+%m-%d %H:%M:%S.000'" | tr -d '\r')" # only the game's lines from here on count: the phone's log is not wiped
	A shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1
	A shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
	BOOT=""
	for _ in $(seq 1 75); do
		BOOT="$(A logcat -d -T "$FROM" -s 'godot:*' 2>/dev/null | tr -d '\r' | grep -a "OTA_BOOT mounted=" | tail -1)"
		[ -n "$BOOT" ] && break
		sleep 2
	done
	echo "$BOOT" | grep "patch $COMMIT" >/dev/null && break
	done
	CHECK="$(A logcat -d -T "$FROM" -s 'godot:*' 2>/dev/null | tr -d '\r' | grep -a "OTA_BOOT check" | tail -1 | sed 's/.*OTA_BOOT/OTA_BOOT/')"
	echo "${CHECK:-OTA_BOOT check: (no line)}"
	echo "$(echo "${BOOT:-OTA_BOOT mounted: (no line after 150 s)}" | sed 's/.*OTA_BOOT/OTA_BOOT/')"
	if echo "$BOOT" | grep -q "patch $COMMIT"; then
		echo "LABEL_OK: patch $COMMIT is mounted on $MODEL"
	else
		echo "LABEL_FAIL: the label on $MODEL does not show patch $COMMIT"
		FAILED=1
	fi

	# 2. remote bench (no install: the phone keeps the APK + the patch it just mounted)
	phone_ready "before the bench" || { FAILED=1; continue; }
	if ! STATE="$(ADB="$ADB" bash tools/phone_state.sh "$S" --ready)"; then # a low, warm or saving phone gives numbers that mean nothing
		echo "NOT_BENCHED on $MODEL: $(tr '\n' ' ' <<< "$STATE")"
		continue
	fi
	STAMP="$(date +%Y-%m-%d_%H%M)"
	mkdir -p "bench/$DEVICE"
	if [ "$RECORD" = 1 ]; then
		if command -v scrcpy >/dev/null 2>&1; then
			( sleep 14; scrcpy -s "$S" --no-window --no-playback --time-limit=20 --record "bench/$DEVICE/${STAMP}_patch-$COMMIT.mp4" >/dev/null 2>&1 ) &
		else
			echo "POST_PATCH: --record asked but scrcpy is not installed"
		fi
	fi
	OUTLOG="$(mktemp)"
	bash tools/remote_bench.sh --serial "$S" --tier "$TIER" --no-install --timeout 420 > "$OUTLOG" 2>&1
	RC=$?
	wait 2>/dev/null
	JSON="$(sed -n 's/^saved \(.*\)\.md$/\1.json/p' "$OUTLOG" | tail -1)"
	if [ "$RC" -ne 0 ] || [ -z "$JSON" ] || [ ! -s "$JSON" ]; then
		echo "BENCH_FAIL on $MODEL: $(grep -a REMOTE_BENCH_FAILED "$OUTLOG" | tail -1)"
		FAILED=1
		rm -f "$OUTLOG"
		continue
	fi
	rm -f "$OUTLOG"
	python3 -I tools/bench_line.py "$JSON" --patch "$COMMIT" | sed 's/^/BENCH_LINE: /'
done
[ "$FAILED" = 0 ] && echo "POST_PATCH_OK" || echo "POST_PATCH_FAILED"
exit "$FAILED"
