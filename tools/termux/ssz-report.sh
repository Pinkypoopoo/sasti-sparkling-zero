#!/usr/bin/env bash
# Uploads new benchmark JSON files to the orphan branch "bench-results" (never patch-1 or main).
#   bash tools/termux/ssz-report.sh
# Reads the token from ~/.ssz_token (chmod 600, never committed). Files come from
# Documents/ssz_bench (written by the game's auto benchmark). Safe to run any time:
# with nothing new, or without a token or network, it does nothing and exits 0.
set -uo pipefail
TOKEN_FILE="$HOME/.ssz_token"
REMOTE_URL="${SSZ_REMOTE:-https://github.com/Pinkypoopoo/sasti-sparkling-zero.git}"
BRANCH="bench-results"
WORK="$HOME/.ssz-bench-repo"
SRC="${SSZ_BENCH_DIR:-$HOME/storage/documents/ssz_bench}"
SENT="$HOME/.ssz-report.sent"

[ "$BRANCH" = "bench-results" ] || exit 1 # never any other branch
[ -d "$SRC" ] || exit 0
[ -f "$TOKEN_FILE" ] || { echo "ssz-report: no ~/.ssz_token, skipping"; exit 0; }
perm="$(stat -c %a "$TOKEN_FILE" 2>/dev/null)"
[ "$perm" = "600" ] || { echo "ssz-report: ~/.ssz_token must be chmod 600 (is $perm)"; exit 1; }
touch "$SENT"

new=()
for f in "$SRC"/*.json; do
	[ -e "$f" ] || continue
	grep -qxF "$(basename "$f")" "$SENT" || new+=("$f")
done
[ "${#new[@]}" -gt 0 ] || exit 0

# The token is handed to git through an askpass helper, never put in a URL or an argument.
ASK="$(mktemp)"
trap 'rm -f "$ASK"' EXIT
# shellcheck disable=SC2016  # the $1 belongs to the helper script
printf '#!/bin/sh\ncase "$1" in Username*) echo x-access-token;; *) cat "%s";; esac\n' "$TOKEN_FILE" >"$ASK"
chmod 700 "$ASK"
export GIT_ASKPASS="$ASK" GIT_TERMINAL_PROMPT=0

if [ ! -d "$WORK/.git" ]; then
	git init -q "$WORK" || exit 1
	git -C "$WORK" remote add origin "$REMOTE_URL"
fi
cd "$WORK" || exit 1
git config user.name "ssz-phone"
git config user.email "ssz-phone@users.noreply.github.com"
if git fetch -q origin "$BRANCH" 2>/dev/null; then
	git checkout -q -B "$BRANCH" "origin/$BRANCH"
else
	git checkout -q --orphan "$BRANCH" 2>/dev/null || git checkout -q -B "$BRANCH"
	git rm -rq --cached . 2>/dev/null
fi
mkdir -p results
for f in "${new[@]}"; do cp "$f" results/; done
git add results
if git diff --cached --quiet; then
	for f in "${new[@]}"; do basename "$f" >>"$SENT"; done
	exit 0
fi
git commit -q -m "bench: $(for f in "${new[@]}"; do basename "$f"; done | tr '\n' ' ')" || exit 1
if git push -q origin "HEAD:refs/heads/$BRANCH"; then
	for f in "${new[@]}"; do basename "$f" >>"$SENT"; done
	echo "ssz-report: uploaded ${#new[@]} file(s) to $BRANCH"
else
	echo "ssz-report: push failed; will retry next time"
	exit 1
fi
