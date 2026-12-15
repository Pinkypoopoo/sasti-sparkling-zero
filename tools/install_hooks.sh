#!/usr/bin/env bash
# Installs the repo's git hooks into this clone: bash tools/install_hooks.sh
set -euo pipefail
cd "$(dirname "$0")/.."
hooks="$(git rev-parse --git-path hooks)"
mkdir -p "$hooks"
cp tools/hooks/pre-push "$hooks/pre-push"
chmod +x "$hooks/pre-push"
echo "installed: $hooks/pre-push (main blocked; patch-1 and lane/* need a verify.sh pass on the exact tree)"
