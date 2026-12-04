#!/usr/bin/env bash
# Fails if any file in Sources/TunerCore imports a module, except Darwin or
# Glibc in Math.swift. Keeps the core free of Foundation and Apple
# frameworks, so it builds the same on Linux and iOS.
set -euo pipefail
cd "$(dirname "$0")/.."

bad=$(grep -rnE '^[[:space:]]*(@[A-Za-z_]+[[:space:]]+)*import[[:space:]]' Sources/TunerCore \
  | grep -vE '^Sources/TunerCore/Math\.swift:[0-9]+:[[:space:]]*import (Darwin|Glibc)[[:space:]]*$' \
  || true)

if [ -n "$bad" ]; then
  echo "TunerCore may only import Darwin or Glibc, and only in Math.swift:" >&2
  echo "$bad" >&2
  exit 1
fi
