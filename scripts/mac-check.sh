#!/usr/bin/env bash
# Mac-only check (design doc, entry 68). Runs the package tests through the
# Darwin path, compiles the iOS app, runs the Simulator integration tests
# (and with --ui the UI tests), and writes mac-check.log for the agent.
#   scripts/mac-check.sh [--ui]
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/swift-env.sh

ui=0
case "${1:-}" in
  "") ;;
  --ui) ui=1 ;;
  *) echo "usage: scripts/mac-check.sh [--ui]" >&2; exit 2 ;;
esac

if [ "$(uname -s)" != "Darwin" ]; then
  echo "mac-check.sh runs on the Mac only." >&2
  exit 2
fi

full=$(mktemp -t mac-check)
status=0
step() {
  local name="$1"; shift
  echo "=== $name" | tee -a "$full"
  if "$@" >>"$full" 2>&1; then
    echo "--- $name: passed" | tee -a "$full"
  else
    echo "--- $name: FAILED" | tee -a "$full"
    status=1
  fi
}

project=App/FreeAsInGuitar.xcodeproj
step "core import check" scripts/check-core-imports.sh
step "package tests (fast tier)" scripts/test.sh
step "iOS compile" xcodebuild build -project "$project" -scheme FreeAsInGuitar \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -quiet

# An iPhone Simulator on the highest installed iOS runtime.
sim=$(xcrun simctl list -j devices available | /usr/bin/jq -r '
  .devices | to_entries
  | map(select(.key | test("SimRuntime\\.iOS-")))
  | map({v: (.key | capture("iOS-(?<v>[0-9-]+)").v | split("-") | map(tonumber)),
         d: (.value | map(select(.name | startswith("iPhone"))))})
  | map(select(.d | length > 0))
  | sort_by(.v) | last
  | if . == null then empty else (.d[0] | "\(.udid)\t\(.name)") end')
if [ -z "$sim" ]; then
  echo "No iOS Simulator runtime installed: install one in Xcode → Settings → Components." | tee -a "$full"
  status=1
  sim_desc="none"
else
  udid=${sim%%$'\t'*}
  sim_desc=${sim#*$'\t'}
  only=(-only-testing:FreeAsInGuitarTests)
  [ "$ui" = 1 ] && only+=(-only-testing:FreeAsInGuitarUITests)
  step "Simulator tests ($sim_desc)" xcodebuild test -project "$project" \
    -scheme FreeAsInGuitar -destination "id=$udid" "${only[@]}"
fi

{
  echo "# mac-check.log"
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "commit: $(git rev-parse HEAD) ($(git rev-parse --abbrev-ref HEAD))"
  echo "xcodebuild: $(xcodebuild -version | tr '\n' ' ')"
  echo "swift: $("$SWIFT" --version 2>&1 | head -1)"
  echo "simulator: $sim_desc"
  echo "ui tests: $([ "$ui" = 1 ] && echo yes || echo no)"
  echo "result: $([ "$status" = 0 ] && echo PASSED || echo FAILED)"
  echo
  echo "## Steps"
  grep -E "^(===|---) " "$full"
  echo
  echo "## Errors and warnings"
  grep -E "error:|warning:|failed" "$full" | sort -u | head -300
  echo
  echo "## Last 500 lines"
  tail -500 "$full"
} > mac-check.log

echo
echo "Wrote mac-check.log ($([ "$status" = 0 ] && echo passed || echo FAILED))."
echo "Commit and push it: git add mac-check.log && git commit -m 'mac-check' && git push"
exit "$status"
