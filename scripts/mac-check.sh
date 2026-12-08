#!/usr/bin/env bash
# Mac-only check (design doc, entry 68). Runs the package tests through the
# Darwin path, compiles the iOS app, runs the Simulator integration tests
# (and with --ui the UI tests), and writes debug-captures/mac-check.log for
# the agent. The folder is git-ignored: copy the log to the VM with
# `gcloud compute scp`.
# --clean builds into a new, temporary build folder instead of Xcode's own,
# so nothing from an earlier build is reused. Use it when a link error
# names a function that no longer exists in the source (a stale build).
#   scripts/mac-check.sh [--ui] [--clean]
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/swift-env.sh

ui=0
clean=0
for arg in "$@"; do
  case "$arg" in
    --ui) ui=1 ;;
    --clean) clean=1 ;;
    *) echo "usage: scripts/mac-check.sh [--ui] [--clean]" >&2; exit 2 ;;
  esac
done

if [ "$(uname -s)" != "Darwin" ]; then
  echo "mac-check.sh runs on the Mac only." >&2
  exit 2
fi

log=debug-captures/mac-check.log
full=$(mktemp -t mac-check)
# With --clean, both xcodebuild steps share one new build folder, removed on
# exit. Xcode's own build folder is untouched.
dd_args=()
if [ "$clean" = 1 ]; then
  dd=$(mktemp -d -t mac-check-build)
  trap 'rm -rf "$dd"' EXIT
  dd_args=(-derivedDataPath "$dd")
  echo "Clean build: a new build folder, so this takes a few minutes longer."
fi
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
  -destination 'generic/platform=iOS' ${dd_args[@]+"${dd_args[@]}"} CODE_SIGNING_ALLOWED=NO -quiet

# An iPhone Simulator on the highest installed iOS runtime. Runtime keys look
# like "...SimRuntime.iOS-27-2", or with a device suffix such as
# "...SimRuntime.iOS-27-2-iPhone19-4"; at the same version the plain runtime
# is preferred.
sim_query='
  .devices | to_entries
  | map(select(.key | test("SimRuntime\\.iOS-[0-9]")))
  | map({v: (.key | capture("iOS-(?<v>[0-9]+(-[0-9]+)*)").v | split("-") | map(tonumber)),
         plain: (.key | test("iOS-[0-9]+(-[0-9]+)*$")),
         d: (.value | map(select(.name | startswith("iPhone"))))})
  | map(select(.d | length > 0))
  | sort_by([.v, (if .plain then 1 else 0 end)]) | last
  | if . == null then empty else (.d[0] | "\(.udid)\t\(.name)") end'
sim_error=""
if ! sim=$(xcrun simctl list -j devices available 2>/dev/null | /usr/bin/jq -r "$sim_query" 2>&1); then
  sim_error="could not read the Simulator list: $sim"
  sim=""
fi
if [ -z "$sim" ]; then
  if [ -n "$sim_error" ]; then
    echo "$sim_error" | tee -a "$full"
  else
    echo "No iPhone Simulator found: check Xcode → Settings → Components for an iOS Simulator runtime, and 'xcrun simctl list devices available' for an iPhone." | tee -a "$full"
  fi
  status=1
  sim_desc="none"
else
  udid=${sim%%$'\t'*}
  sim_desc=${sim#*$'\t'}
  only=(-only-testing:FreeAsInGuitarTests)
  [ "$ui" = 1 ] && only+=(-only-testing:FreeAsInGuitarUITests)
  step "Simulator tests ($sim_desc)" xcodebuild test -project "$project" \
    -scheme FreeAsInGuitar -destination "id=$udid" ${dd_args[@]+"${dd_args[@]}"} "${only[@]}"
fi

# The log leaves the Mac and the repository is public, so nothing personal
# goes in:
# paths inside the repository become relative ("./App/..."), keeping file
# and line numbers in errors; then any line that still has a home or temp
# folder path, the username, a signing identity, a team ID or an email
# address is removed.
redact() {
  REPO="$(pwd -P)" REPO_L="$(pwd -L)" HOME_DIR="$HOME" USER_NAME="$(id -un)" perl -ne '
    BEGIN { $removed = 0 }
    s/\Q$ENV{REPO}\E/./g;
    s/\Q$ENV{REPO_L}\E/./g;
    my $u = $ENV{USER_NAME};
    if (index($_, $ENV{HOME_DIR}) >= 0
        || m{/Users/|/var/folders/|/private/var/}
        || (length($u) >= 3 && /\b\Q$u\E\b/i)
        || /Signing Identity|Apple Development|Apple Distribution|DEVELOPMENT_TEAM|[Dd]evelopment[Tt]eam|Provisioning Profile|TeamIdentifier|[\w.%+-]+@[\w-]+\.[\w.]{2,}/) {
      $removed++;
      next;
    }
    print;
    END { print "\n($removed lines removed: personal paths, username or signing details)\n" }'
}

{
  echo "# mac-check.log"
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "commit: $(git rev-parse HEAD) ($(git rev-parse --abbrev-ref HEAD))"
  echo "xcodebuild: $(xcodebuild -version | tr '\n' ' ')"
  echo "swift: $("$SWIFT" --version 2>&1 | head -1)"
  echo "simulator: $sim_desc"
  echo "ui tests: $([ "$ui" = 1 ] && echo yes || echo no)"
  echo "clean build: $([ "$clean" = 1 ] && echo yes || echo no)"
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
} | redact > "$log"

echo
echo "Wrote $log ($([ "$status" = 0 ] && echo passed || echo FAILED))."
if [ "$status" != 0 ] && [ "$clean" = 0 ] && grep -q "Undefined symbol" "$full"; then
  echo "The link failed on a missing symbol. If the source no longer uses it, the"
  echo "build reused old files: run scripts/mac-check.sh --clean, and in Xcode use"
  echo "Product → Clean Build Folder (⇧⌘K) before running on the phone."
fi
cat <<'EOF'
Copy it (and, if the agent asked, the project file) to the VM:
  gcloud compute scp debug-captures/mac-check.log App/FreeAsInGuitar.xcodeproj/project.xcproj \
    <user>@<instance>:~/from-mac/ --zone <zone>
<user> is your username on the VM; for <instance> and <zone>, run:
  gcloud compute instances list
EOF
exit "$status"
