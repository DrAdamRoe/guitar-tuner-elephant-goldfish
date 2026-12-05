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
    # Performance tests have "Performance" in their name. They are timed on
    # their own: beside the goal suites, on the VM's two shared cores, they
    # would measure the other tests. Then again in a debug build, which
    # checks that TunerCore is optimised in Debug.
    if grep -rqs "Performance" Tests/; then
      "$SWIFT" test -c release --skip Performance
      "$SWIFT" test -c release --filter Performance
      "$SWIFT" test --filter Performance
    else
      "$SWIFT" test -c release
    fi
    ;;
  *)
    echo "usage: scripts/test.sh [--full]" >&2
    exit 2
    ;;
esac
