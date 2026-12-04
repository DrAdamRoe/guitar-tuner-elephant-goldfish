#!/usr/bin/env bash
# Runs the package tests.
#   scripts/test.sh          fast tier: debug build, full-tier tests skipped
#   scripts/test.sh --full   full tier: every test in a release build, then
#                            the performance tests again in a debug build
#                            (checks that TunerCore is optimised in Debug)
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/swift-env.sh

case "${1:-}" in
  "")
    unset TUNER_FULL
    "$SWIFT" build
    "$SWIFT" test
    ;;
  --full)
    export TUNER_FULL=1
    "$SWIFT" test -c release
    # Performance tests have "Performance" in their name. Until one exists,
    # there is nothing to run here.
    if grep -rqs "Performance" Tests/; then
      "$SWIFT" test --filter Performance
    fi
    ;;
  *)
    echo "usage: scripts/test.sh [--full]" >&2
    exit 2
    ;;
esac
