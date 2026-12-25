#!/usr/bin/env bash
# Where is this phone right now? Looks for it by its USB serial, by the serial it announces over Wi-Fi, and by its Wi-Fi address. Only reads; it never
# stops, starts over or resets the adb server.
#   bash tools/find_phone.sh <name|serial|address>            one line: STATE  what to do   (exit 0 only when adb can use it)
#   bash tools/find_phone.sh <name|serial|address> --target   only what `adb -s` needs, nothing when adb cannot use it
# States:
#   READY                    adb can use it (over USB or Wi-Fi)
#   UNAUTHORIZED             plugged in, but the question on the phone's screen was not answered with Allow
#   PLUGGED_NOT_VISIBLE      Linux sees the phone on USB, adb does not (USB debugging off, or the phone is set to charging only)
#   WIFI_NO_ANSWER           it announces itself in the Wi-Fi but does not answer (asleep, or just gone)
#   USB_DATA_LOST            it was on USB, broke off with USB errors and never came back: it may well be charging, but cable, plug or hub carry no data
#   NOT_CONNECTED            no sign of it on USB or Wi-Fi. A phone that only gets power looks exactly like this
# Names live outside the repo, one phone per line: name serial wifi-address:port     in ${SSZ_PHONES:-~/.config/ssz/phones}
set -uo pipefail
WHO="${1:-}"
[ -n "$WHO" ] || { sed -n 2,14p "$0"; exit 2; }
ADB="${ADB:-$(command -v adb || echo "$HOME/Android/Sdk/platform-tools/adb")}"
BOOK="${SSZ_PHONES:-$HOME/.config/ssz/phones}"
SYS="${SSZ_USB_SYS:-/sys/bus/usb/devices}"
SERIAL="$WHO"; WIFI=""
if [ -f "$BOOK" ]; then
	while read -r name serial wifi _; do
		case "$name" in ''|'#'*) continue ;; esac
		if [ "$WHO" = "$name" ] || [ "$WHO" = "$serial" ] || [ "$WHO" = "$wifi" ]; then SERIAL="$serial"; WIFI="${wifi:-}"; fi
	done < "$BOOK"
fi
[[ "$SERIAL" != *:* ]] || { WIFI="$SERIAL"; }

say() { # state, target, text
	if [ "${MODE:-}" = --target ]; then [ -z "$2" ] || echo "$2"; else echo "$1  $3"; fi
	[ "$1" = READY ]; exit
}
MODE="${2:-}"

listed() { "$ADB" devices 2>/dev/null < /dev/null | tr -d '\r' | awk 'NR > 1 && NF >= 2 {print $1, $2}'; }
pick() { # a line of adb devices that is this phone: serial, Wi-Fi address, or its wireless-debugging name adb-<serial>-xxxx
	listed | awk -v s="$SERIAL" -v w="$WIFI" '($1 == s || (w != "" && $1 == w) || index($1, "adb-" s "-") == 1 || index($1, "adb-" s ".") == 1) {print ($2 == "device" ? 0 : 1), $1, $2}' | sort -n | head -1
}
judge() {
	read -r _ at state <<< "$(pick)"
	case "${state:-}" in
		device) say READY "$at" "adb -s $at" ;;
		unauthorized) say UNAUTHORIZED "" "plugged in: unlock the phone and tap Allow on the USB debugging question" ;;
	esac
}
judge

# Not in the list: is it announced over Wi-Fi? Then one try to connect, which only adds it to the running server.
SPOTS="$("$ADB" mdns services 2>/dev/null < /dev/null | tr -d '\r' | awk -v s="$SERIAL" 'index($1, "adb-" s) == 1 {print $NF}')"
for at in $SPOTS $WIFI; do
	ip="${at%:*}"
	ping -c 1 -W 1 "$ip" > /dev/null 2>&1 || ping -c 2 -W 1 "$ip" > /dev/null 2>&1 || continue
	if timeout 8 "$ADB" connect "$at" 2>/dev/null < /dev/null | grep -qE "^(connected to|already connected)"; then WIFI="$at"; judge; fi
done

for dev in "$SYS"/*; do
	[ -f "$dev/serial" ] && [ "$(cat "$dev/serial" 2>/dev/null)" = "$SERIAL" ] || continue
	say PLUGGED_NOT_VISIBLE "" "plugged in ($(cat "$dev/product" 2>/dev/null)) but not visible to adb: switch USB debugging on, and USB use to file transfer"
done
# The last thing the kernel said about it: gone for good reasons, or broken off?
LOG="$(${SSZ_KERNEL_LOG:-journalctl -k -b --no-pager -o short-iso} 2>/dev/null)"
NEARBY="it announces itself in the Wi-Fi at $(head -1 <<< "$SPOTS") but does not answer (asleep?)"
LAST="$(grep -n "SerialNumber: $SERIAL" <<< "$LOG" | tail -1)"
if [ -n "$LAST" ]; then
	port="$(sed -E 's/.* usb ([0-9.-]+): SerialNumber.*/\1/' <<< "$LAST")"
	after="$(tail -n "+${LAST%%:*}" <<< "$LOG" | grep -E "usb $port: ")"
	gone="$(grep "USB disconnect" <<< "$after" | tail -1 | awk '{print $1}')"
	if grep -qE "error -(32|71|110)|not accepting address|unable to enumerate" <<< "$after"; then
		say USB_DATA_LOST "" "${SPOTS:+$NEARBY; }last seen on USB port $port, broke off ${gone:-?} with USB errors: other cable, or straight into the laptop instead of the hub"
	fi
	[ -z "$SPOTS" ] || say WIFI_NO_ANSWER "" "$NEARBY; not on USB since ${gone:-?}"
	say NOT_CONNECTED "" "not on USB since ${gone:-?} and not in this Wi-Fi (a phone that only gets power looks the same)"
fi
[ -z "$SPOTS" ] || say WIFI_NO_ANSWER "" "$NEARBY"
say NOT_CONNECTED "" "no sign of it on USB or Wi-Fi (a phone that only gets power looks the same)"
