#!/usr/bin/env bash
# Run once on each machine. Git then runs the hooks straight from
# scripts/hooks/, so edits take effect at once. Hooks in .git/hooks stop
# running.
set -euo pipefail
cd "$(dirname "$0")/.."
git config core.hooksPath scripts/hooks
echo "Git hooks now run from scripts/hooks/."
