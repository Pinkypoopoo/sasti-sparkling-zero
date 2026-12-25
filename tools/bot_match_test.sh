#!/usr/bin/env bash
# Gate [35]: two copies of the game fight each other over the local relay to a KO and agree on it (tools/bot_match.sh), and the
# comparison that says so is no yes-man: falsified logs are refused, a phone whose clock runs 40 minutes ahead is not.
#   bash tools/bot_match_test.sh [output-dir]
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
OUT="${1:-$(mktemp -d)}"
mkdir -p "$OUT"
rc=0
# A port of its own: a match between two phones may be running on this PC.
RELAY_PORT="${RELAY_PORT:-8791}" bash tools/bot_match.sh pc pc --rounds 1 --hp 0.3 --seconds 90 --slots 4,8 --out "$OUT" > "$OUT/match.txt" 2>&1
if ! grep -q "^MATCH_AGREES" "$OUT/match.txt" || grep -q "^BOT_MATCH" "$OUT/match.txt"; then
	echo "BOT_MATCH_TEST_FAILED: the match itself"
	tail -8 "$OUT/match.txt"
	exit 1
fi
for side in host join; do # the test match may not leave a trace in the save
	SAVE="$OUT/$side/godot/app_userdata/sasti sparkling zero/dev_profile.json"
	if [ -f "$SAVE" ] && grep -qE '"pvp_online": *true|"vrm_model": *(4|8)' "$SAVE"; then echo "BOT_MATCH_TEST_FAILED: the test match reached the save of the $side"; rc=1; fi
done

python3 -I - "$OUT/host.log" "$OUT/join.log" "$OUT/false" <<'EOF'
import json, os, re, sys
host, join, out = open(sys.argv[1]).read(), open(sys.argv[2]).read(), sys.argv[3]
os.makedirs(out, exist_ok=True)
AHEAD = 2400123
def put(name, text):
    open(os.path.join(out, name), "w").write(text)
def row(change):
    return re.sub(r"SSZ_MATCH t=\S+ clock=.*", lambda m: change(m[0]), join)
def done(change):
    m = re.search(r"SSZ_MATCH_DONE (\{.*\})", join)
    d = json.loads(m[1])
    change(d)
    return join[:m.start(1)] + json.dumps(d) + join[m.end(1):]
def flip(d): d["rounds"][-1]["won"] = not d["rounds"][-1]["won"]
def late(d): d["rounds"][-1]["clock"] += 2500
def error(d): d["errors"] = 3
def lost(d): d["links_lost"] = 1
put("place", row(lambda s: re.sub(r"(rival=)([-\d.]+)", lambda m: "%s%.2f" % (m[1], float(m[2]) + 1.0), s)))
put("health", row(lambda s: re.sub(r"(his=)([\d.]+)", lambda m: "%s%.3f" % (m[1], min(1.0, float(m[2]) + 0.1)), s)))
for name, change in (("both_won", flip), ("late_ko", late), ("script_errors", error), ("lost", lost)):
    put(name, done(change))
put("cut_off", join[: join.index("SSZ_MATCH_DONE")])
put("other_game", "nothing of a match in here\n")
move = lambda m: m[1] + str(int(m[2]) + AHEAD)
put("ahead_join", re.sub(r'("clock":)(\d+)', move, re.sub(r"(clock=)(\d+)", move, join)))
put("ahead_host", re.sub(r"(peer=)(\d+)", lambda m: m[1] + str((int(m[2]) + AHEAD) % 1000000), host))
EOF
for name in place health both_won late_ko script_errors lost cut_off other_game; do
	if python3 -I tools/match_compare.py "$OUT/host.log" "$OUT/false/$name" > "$OUT/false/$name.txt" 2>&1; then echo "BOT_MATCH_TEST_FAILED: a falsified log passed ($name)"; rc=1; fi
done
python3 -I tools/match_compare.py "$OUT/false/ahead_host" "$OUT/false/ahead_join" > "$OUT/false/ahead.txt" 2>&1 \
	|| { echo "BOT_MATCH_TEST_FAILED: a phone switched on earlier is taken for a disagreement: $(tail -1 "$OUT/false/ahead.txt")"; rc=1; }
grep -E "^round|ping" "$OUT/match.txt"
[ $rc -eq 0 ] && echo BOT_MATCH_TEST_PASS
exit $rc
