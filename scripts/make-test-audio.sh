#!/usr/bin/env bash
# Writes the UI-test and stream-test clips (design doc, entry 24) into
# App/FreeAsInGuitarTestAudio/, then fails if the folder is 10 MB or more.
# Run it whenever a clip in entry 24's table changes, and commit the output.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/swift-env.sh

out=App/FreeAsInGuitarTestAudio
mkdir -p "$out"
"$SWIFT" run -c release tuner-synth ui-audio "$out/"

limit=10000000
bytes=$(find "$out" -type f -name '*.wav' -exec cat {} + | wc -c)
echo "$out: $bytes bytes"
if [ "$bytes" -ge "$limit" ]; then
  echo "error: test audio is $bytes bytes, over the $limit-byte limit" >&2
  exit 1
fi
