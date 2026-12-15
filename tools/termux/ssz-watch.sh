#!/usr/bin/env bash
# Phone auto-sync (Termux): every 2 minutes fetch; on a new commit reset to origin/Pinkypoopoo-patch-1,
# write build_id.json (the game reads it to run its auto benchmark), notify, and upload new benchmark files.
#   bash tools/termux/ssz-watch.sh            run in the foreground
#   source tools/termux/ssz-aliases.sh        then: ssz-start / ssz-stop / ssz-status / ssz-log
set -uo pipefail
REPO="${SSZ_REPO:-$HOME/sasti-sparkling-zero}"
BRANCH="Pinkypoopoo-patch-1"
EVERY="${SSZ_EVERY:-120}"
LOG="$HOME/.ssz-watch.log"
STATE="$HOME/.ssz-watch.last"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$LOG"; }
notify() { command -v termux-notification >/dev/null && termux-notification --id ssz-build --title "SSZ" --content "$1"; }

command -v termux-wake-lock >/dev/null && termux-wake-lock
trap 'command -v termux-wake-unlock >/dev/null && termux-wake-unlock; log "stopped"; exit 0' INT TERM
cd "$REPO" || { echo "no repo at $REPO"; exit 1; }
log "watching $REPO every ${EVERY}s"

while true; do
	if git fetch -q origin "$BRANCH" 2>>"$LOG"; then
		remote="$(git rev-parse "origin/$BRANCH")"
		if [ "$remote" != "$(git rev-parse HEAD)" ] || [ "$remote" != "$(cat "$STATE" 2>/dev/null)" ]; then
			if git reset --hard -q "origin/$BRANCH" 2>>"$LOG"; then
				short="$(git rev-parse --short HEAD)"
				subject="$(git log -1 --format=%s | tr -d '"\134')"
				printf '{"hash": "%s", "subject": "%s"}\n' "$short" "$subject" >build_id.json
				echo "$remote" >"$STATE"
				log "build $short: $subject"
				notify "SSZ build $short ready: $subject"
			fi
		fi
	else
		log "fetch failed (offline?)"
	fi
	# A benchmark the game finished since last time goes to the bench-results branch.
	[ -x "$HERE/ssz-report.sh" ] && bash "$HERE/ssz-report.sh" >>"$LOG" 2>&1
	sleep "$EVERY"
done
