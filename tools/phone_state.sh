#!/usr/bin/env bash
# A phone's battery and heat in one line. Only reads, changes nothing.
#   bash tools/phone_state.sh <name|serial>      52 % 31.4 C charging saver:OFF heat:none
#   bash tools/phone_state.sh <serial> --ready   the same, and exit 1 with the reason when it must not be benched now:
#                                                40 % or less, warmer than 36 C, battery saver on, or Android already slowing it down
# The numbers for the limits: SSZ_MIN_LEVEL (40), SSZ_MAX_TEMP (36).
set -uo pipefail
SERIAL="${1:-}"
[ -n "$SERIAL" ] || { sed -n 2,6p "$0"; exit 2; }
ADB="${ADB:-$(command -v adb || echo "$HOME/Android/Sdk/platform-tools/adb")}"
WHERE="$(ADB="$ADB" bash "$(dirname "$0")/find_phone.sh" "$SERIAL")" || { echo "$WHERE"; exit 1; } # a name, a USB serial or a Wi-Fi address
SERIAL="${WHERE##* }"
RAW="$("$ADB" -s "$SERIAL" shell "dumpsys battery; dumpsys power 2>/dev/null | grep -m1 'Battery Saver is currently'; dumpsys thermalservice 2>/dev/null | grep -m1 'Thermal Status'" 2>/dev/null < /dev/null | tr -d '\r')"
value() { sed -n "s/^ *$1: *//p" <<< "$RAW" | head -1; }
LEVEL="$(value level)"
TEMP="$(value temperature)"
[ -n "$LEVEL" ] && [ -n "$TEMP" ] || { echo "no answer from $SERIAL"; exit 1; }
STATES=(? unknown charging discharging full-on-battery full)
STATE="${STATES[$(value status)]:-?}"
SAVER="$(value 'Battery Saver is currently')"
HEATS=(none light moderate severe critical emergency shutdown)
HEAT="${HEATS[$(value 'Thermal Status')]:-?}"
echo "$LEVEL % $((TEMP / 10)).$((TEMP % 10)) C $STATE saver:${SAVER:-?} heat:$HEAT"
[ "${2:-}" = --ready ] || exit 0
[ "$LEVEL" -gt "${SSZ_MIN_LEVEL:-40}" ] || { echo "NOT_READY: battery at $LEVEL %, it needs more than ${SSZ_MIN_LEVEL:-40} %"; exit 1; }
[ "$TEMP" -le "$((${SSZ_MAX_TEMP:-36} * 10))" ] || { echo "NOT_READY: $((TEMP / 10)) C, let it cool to ${SSZ_MAX_TEMP:-36} C"; exit 1; }
[ "$SAVER" != ON ] || { echo "NOT_READY: battery saver is on"; exit 1; }
[ "$HEAT" = none ] || { echo "NOT_READY: Android is already slowing it down ($HEAT)"; exit 1; }
echo READY
