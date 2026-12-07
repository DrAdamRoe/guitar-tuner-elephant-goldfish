#!/usr/bin/env bash
# Mac-only, milestone 3 speed check: is TunerCore compiled with -O in the
# app's Debug build? Package.swift adds -O after Xcode's Debug -Onone; the
# compiler uses the last flag. Builds into a temporary folder, so Xcode's
# own build files are untouched.
#   scripts/check-core-optimised.sh
set -uo pipefail
cd "$(dirname "$0")/.."

if [ "$(uname -s)" != "Darwin" ]; then
  echo "check-core-optimised.sh runs on the Mac only." >&2
  exit 2
fi

dd=$(mktemp -d -t fiag-check)
trap 'rm -rf "$dd"' EXIT

echo "Building the Debug app for iOS (a minute or two)..."
line=$(xcodebuild build -project App/FreeAsInGuitar.xcodeproj -scheme FreeAsInGuitar \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath "$dd" CODE_SIGNING_ALLOWED=NO 2>&1 \
  | grep -- '-module-name TunerCore ' | head -1)

if [ -z "$line" ]; then
  echo "FAILED: no TunerCore compile command found (did the build fail?)."
  exit 1
fi

flags=$(echo "$line" | grep -oE ' -O(none|size)?( |$)' | tr -d ' ' | tr '\n' ' ')
last=$(echo "$flags" | awk '{print $NF}')
echo "TunerCore optimisation flags, in order: $flags"
if [ "$last" = "-O" ]; then
  echo "PASSED: the last flag is -O, so TunerCore is optimised in Debug."
else
  echo "FAILED: the last flag is ${last:-none}, not -O (design doc, Alternative 30)."
  exit 1
fi
