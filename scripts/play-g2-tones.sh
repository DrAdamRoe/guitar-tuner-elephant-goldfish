#!/usr/bin/env bash
# Mac-only, G2 (design doc, Goals; checklist "G2 procedure"): writes the
# twelve test tones (a sine and a pluck per string, 4 s each) into
# debug-captures/tones/ and plays them one at a time through the built-in
# speakers. Before each tone it waits for Return, so you can get the phone
# ready; press Capture on the phone while the tone plays (the capture keeps
# the last 5 s).
#   scripts/play-g2-tones.sh [name ...]     e.g. sine-E2 pluck-A2
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "$(uname -s)" != "Darwin" ]; then
  echo "play-g2-tones.sh runs on the Mac only (it uses afplay)." >&2
  exit 2
fi
source scripts/swift-env.sh

dir=debug-captures/tones
if [ ! -f "$dir/pluck-E4.wav" ]; then
  echo "Writing the tones into $dir/ ..."
  mkdir -p "$dir"
  "$SWIFT" run -c release tuner-synth tones "$dir/"
fi

if [ "$#" -gt 0 ]; then
  names=("$@")
else
  names=()
  for s in E2 A2 D3 G3 B3 E4; do names+=("sine-$s" "pluck-$s"); done
fi

echo "Set the Mac's volume to 100 %, built-in speakers, phone about 30 cm away."
for n in "${names[@]}"; do
  f="$dir/$n.wav"
  [ -f "$f" ] || { echo "no such tone: $f" >&2; exit 1; }
  read -r -p "Return to play $n (4 s), or Ctrl-C to stop: " _
  afplay "$f"
done
echo "Done."
