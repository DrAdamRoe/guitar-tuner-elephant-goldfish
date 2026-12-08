#!/usr/bin/env bash
# Tags the build about to be installed on the iPhone (run on the Mac).
# Writes the tag into BuildInfo.swift, commits it, creates a lightweight
# tag device-YYYYMMDD (or -2, -3, … if that exists) and pushes both.
set -euo pipefail
cd "$(dirname "$0")/.."

git fetch --tags --quiet origin || true
base="device-$(date +%Y%m%d)"
tag="$base"
n=2
while git rev-parse -q --verify "refs/tags/$tag" >/dev/null; do
  tag="$base-$n"
  n=$((n + 1))
done

file=App/FreeAsInGuitar/BuildInfo.swift
cat > "$file" <<SWIFT
/// The build's tag. \`scripts/tag-device-build.sh\` rewrites this line before
/// each install, so every reading can be traced to a commit.
enum BuildInfo {
  static let tag = "$tag"
}
SWIFT

git add "$file"
git commit -m "Tag device build $tag"
git tag "$tag"
git push origin HEAD "refs/tags/$tag"
echo "Tagged $tag. Now run the app on the iPhone from Xcode."
