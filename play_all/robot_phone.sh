#!/usr/bin/env bash
# Runs the robot of the phone app (MEASURE THE SPEED) from the laptop, films the screen and fetches the results. USB or Wi-Fi debugging, whichever is connected.
#   bash play_all/robot_phone.sh --serial <name from adb devices> [--apk build/ssz.apk] [--no-film] [--force]
# It starts only when the phone is on the charger and its screen is off, so nobody is using it (--force = the owner said so and is looking).
# It touches only this one app: installs it, wakes the screen, opens it, films, closes it and lets the screen sleep.
# No setting of the phone is changed. If a false touch swipes the app away, it is opened again and goes on.
# It never unlocks a phone: with a code on the lock screen the app is shown only after the owner has unlocked it, and the script says so.
#   -> build/robot/<time>/  film_01.mp4 ..., robot.json, result.png, pictures, heat.txt, log.txt
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
PKG=com.pinkypoopoo.sastisparklingzero.tests
ADB="${ADB:-adb}"; SERIAL=""; APK=""; FILM=1; FORCE=0; LIMIT_S="${LIMIT_S:-1500}"; PIECE_S="${PIECE_S:-170}"
while [ $# -gt 0 ]; do case "$1" in
	--serial) SERIAL="$2"; shift 2;; --apk) APK="$2"; shift 2;; --no-film) FILM=0; shift;; --force) FORCE=1; shift;;
	*) echo "ROBOT_PHONE_FAILED: unknown word $1"; exit 1;; esac; done
die() { echo "ROBOT_PHONE_FAILED: $*"; exit 1; }
[ -n "$SERIAL" ] || die "--serial is missing ($("$ADB" devices | sed 1d | tr '\n' ' '))"
sh_() { "$ADB" -s "$SERIAL" shell "$@" </dev/null | tr -d '\r'; }
[ "$("$ADB" -s "$SERIAL" get-state 2>/dev/null | tr -d '\r')" = device ] || die "$SERIAL does not answer"

if [ "$FORCE" = 0 ]; then
	sh_ dumpsys power | grep -q 'mWakefulness=Awake' && die "the screen is on, somebody may be using the phone"
	sh_ dumpsys battery | grep -Eq '(AC|USB|Wireless|Dock) powered: true' || die "the phone is not on the charger"
fi
OUT="build/robot/$(date +%Y-%m-%d_%H%M%S)"; mkdir -p "$OUT"
[ -z "$APK" ] || "$ADB" -s "$SERIAL" install -r "$APK" >"$OUT/log.txt" 2>&1 || die "the app could not be installed, see $OUT/log.txt"
sh_ pm path "$PKG" | grep -q package: || die "the app is not on the phone, give --apk"

FILMER=""; DONE=0
# The app opens its start page, unless this file says that the robot goes on (robot.gd, GO_ON).
open_robot() {
	sh_ run-as "$PKG" sh -c "'mkdir -p files/robot; echo 1 >files/robot/go_on'"
	sh_ monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
}
restore() {
	[ "$DONE" = 1 ] && return; DONE=1
	[ -n "$FILMER" ] && { touch "$OUT/.stop"; sh_ pkill -INT screenrecord; wait "$FILMER" 2>/dev/null; rm -f "$OUT/.stop"; }
	sh_ am force-stop "$PKG"
	sh_ input keyevent KEYCODE_SLEEP
}
trap restore EXIT
trap 'exit 1' INT TERM

sh_ input keyevent KEYCODE_WAKEUP
sh_ wm dismiss-keyguard >/dev/null 2>&1
sleep "${NAP:-2}"
sh_ dumpsys window | grep -Eq 'mDreamingLockscreen=true|isKeyguardShowing=true' && die "the phone is locked with a code: unlock it once and start again with --force"
sh_ am force-stop "$PKG"
since="$(sh_ date "'+%m-%d %H:%M:%S.000'")"
open_robot
sleep "${NAP:-2}"
[ -n "$(sh_ pidof "$PKG")" ] || die "the app did not start"

film() { # Android films three minutes at most, so one piece after the other
	local n=0 at
	while [ ! -e "$OUT/.stop" ]; do
		n=$((n + 1)); at="/sdcard/Movies/ssz_robot_$(printf %02d $n).mp4"
		sh_ screenrecord --time-limit "$PIECE_S" --bit-rate 12000000 --size 1600x720 "$at" >/dev/null 2>&1
		sleep "${NAP:-1}"
		"$ADB" -s "$SERIAL" pull "$at" "$OUT/film_$(printf %02d $n).mp4" </dev/null >/dev/null 2>&1 && sh_ rm -f "$at"
		[ "$n" -ge 20 ] && break
	done
}
if [ "$FILM" = 1 ]; then film & FILMER=$!; fi

began=$(date +%s); gone=0; where=""
while :; do
	sleep "${POLL:-5}"
	log="$("$ADB" -s "$SERIAL" logcat -d -s godot -t "$since" </dev/null | tr -d '\r')"
	where="$(printf '%s\n' "$log" | sed -n 's/.*ROBOT_DONE //p' | tail -1)"
	[ -n "$where" ] && break
	echo "$(date +%T) $(sh_ dumpsys battery | awk '/temperature:/ {printf "battery %.1f C", $2 / 10}') $(sh_ dumpsys thermalservice | grep -m1 'Thermal Status')" >>"$OUT/heat.txt"
	if sh_ dumpsys activity activities | grep -i resumedactivity | grep -q "$PKG"; then gone=0; else gone=$((gone + 1)); fi # between two tests it is away for a moment
	[ "$gone" -ge 4 ] && { open_robot; gone=0; echo "opened again" >>"$OUT/heat.txt"; }
	[ $(($(date +%s) - began)) -gt "$LIMIT_S" ] && { printf '%s\n' "$log" >"$OUT/log.txt"; die "not finished after $LIMIT_S s, see $OUT"; }
done
printf '%s\n' "$log" >"$OUT/log.txt"
sleep "${NAP:-2}"
"$ADB" -s "$SERIAL" pull "$where/." "$OUT/" </dev/null >/dev/null 2>&1 || die "the results could not be fetched from $where"
restore
echo "ROBOT_PHONE_OK $OUT"; ls "$OUT"
