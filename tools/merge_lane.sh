#!/usr/bin/env bash
# "merge lane X": bash tools/merge_lane.sh <name>     (name = f6-import-tool | story-content | roster-data)
# Run by Claude Code on Pinkypoopoo-patch-1. Fetches, checks that the lane only touched its
# allowed files, merges without committing, runs verify.sh on the merged tree, then commits.
# Any problem: the merge is undone and the reason is printed.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
LANE="${1:-}"
BASE="Pinkypoopoo-patch-1"
ALLOW="tools/lanes/$LANE.allow"
die() { echo "MERGE_LANE_REFUSED: $*"; exit 1; }

[ -n "$LANE" ] && [ -f "$ALLOW" ] || die "usage: merge_lane.sh <f6-import-tool|story-content|roster-data>"
[ "$(git rev-parse --abbrev-ref HEAD)" = "$BASE" ] || die "run it on $BASE"
[ -z "$(git status --porcelain)" ] || die "the working tree is not clean; commit or stash first"
git fetch -q origin || die "git fetch failed"
git rev-parse -q --verify "origin/lane/$LANE" >/dev/null || die "origin/lane/$LANE does not exist (nothing pushed yet)"
git merge-base --is-ancestor "$BASE" "origin/lane/$LANE" 2>/dev/null \
	|| echo "note: the lane is behind $BASE; the merge may conflict"

mapfile -t files < <(git diff --name-only "$BASE...origin/lane/$LANE")
[ "${#files[@]}" -gt 0 ] || die "the lane changes nothing relative to $BASE"
mapfile -t patterns < <(grep -vE '^\s*(#|$)' "$ALLOW")
bad=()
for f in "${files[@]}"; do
	hit=0
	for p in "${patterns[@]}"; do
		# shellcheck disable=SC2053  # the pattern is meant to glob
		[[ "$f" == $p ]] && { hit=1; break; }
	done
	[ "$hit" -eq 1 ] || bad+=("$f")
done
if [ "${#bad[@]}" -gt 0 ]; then
	echo "Files outside the lane's allowed list ($ALLOW):"
	printf '  %s\n' "${bad[@]}"
	die "the lane touches ${#bad[@]} file(s) it may not"
fi
echo "ok: ${#files[@]} file(s), all inside the allowed list"

git merge --no-ff --no-commit "origin/lane/$LANE" >/dev/null 2>&1 \
	|| { git merge --abort 2>/dev/null; die "merge conflict with $BASE; the lane needs to merge $BASE and push again"; }
if ! bash verify.sh >"${TMPDIR:-/tmp}/merge_lane_verify.log" 2>&1; then
	tail -15 "${TMPDIR:-/tmp}/merge_lane_verify.log"
	git merge --abort
	die "verify.sh failed on the merged tree (log: ${TMPDIR:-/tmp}/merge_lane_verify.log)"
fi
# verify.sh just passed on exactly this tree, so the commit hook would only repeat it.
git commit --no-edit --no-verify -q || die "commit failed"
echo "MERGE_LANE_DONE: lane/$LANE merged into $BASE at $(git rev-parse --short HEAD) (not pushed)"
