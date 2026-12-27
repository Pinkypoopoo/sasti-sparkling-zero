#!/usr/bin/env bash
# Bot runs of the five-fight mode, headless and in parallel: how far does the bot get on each level?
#   bash tools/bot_runs.sh [runs per level = 20] [seed = 1] [jobs = 10] [tier = 0, 4 = TARGET with its throw] ["slider=value ..."]
set -uo pipefail
cd "$(dirname "$0")/.."
N=${1:-20}; SEED=${2:-1}; JOBS=${3:-10}; export TIER=${4:-0} SLIDERS=${5:-}
# Real speed: the game reads mashing and parries on the real clock, so bots that play faster than life look like mashers (2026-12-27). FAST=1 = as before.
export PACE="--max-fps 60"; [ "${FAST:-0}" = 1 ] && PACE="--fixed-fps 60"
OUT=$(mktemp -d); trap 'rm -r -- "$OUT"' EXIT
for level in easy normal hard; do for k in $(seq 0 $((N - 1))); do echo "$level $((SEED + k))"; done; done |
	xargs -P "$JOBS" -L 1 bash -c 'H=$(mktemp -d); XDG_DATA_HOME=$H timeout 1500 godot --headless $PACE --path . -s res://tools/bot_run.gd -- "$0" 1 "$1" "$TIER" $SLIDERS 2>&1 | grep -E "^RUN|^THROWS|SCRIPT ERROR"; rm -r -- "$H"' > "$OUT/raw.txt"
sort "$OUT/raw.txt" -k2,2 -k4,4n | tee "${RUNS_OUT:-$OUT/runs.txt}" > /dev/null
python3 -I - "$OUT/raw.txt" "$N" <<'PY'
import re
import sys
rows = [re.match(r"RUN (\w+) seed (\d+) fighter (\d+) wins (\d+) time (\d+)", l) for l in open(sys.argv[1])]
rows = [r for r in rows if r]
for level in ("easy", "normal", "hard"):
    mine = [r for r in rows if r[1] == level]
    if not mine:
        print("RUNS %s none" % level)
        continue
    wins = [int(r[4]) for r in mine]
    print("RUNS %-6s %d runs  finished %3.0f %%  fights won %.1f of 5  ended in fight 1-5: %s  time %.0f s" % (
        level, len(mine), 100.0 * sum(w == 5 for w in wins) / len(wins), sum(wins) / len(wins),
        " ".join(str(sum(w == k for w in wins)) for k in range(5)), sum(int(r[5]) for r in mine) / len(mine)))
thrown = [int(l.split()[1]) for l in open(sys.argv[1]) if l.startswith("THROWS")]
print("THROWN by a heavy blow: %.1f times a run" % (sum(thrown) / max(1, len(thrown))))
bad = [l for l in open(sys.argv[1]) if "SCRIPT ERROR" in l]
print("RUNS_OK" if len(rows) == 3 * int(sys.argv[2]) and not bad else "RUNS_INCOMPLETE %d of %d, %d errors" % (len(rows), 3 * int(sys.argv[2]), len(bad)))
PY
