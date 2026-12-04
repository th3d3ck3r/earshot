#!/bin/bash
# The app links only system libraries, so it runs on a Mac without Homebrew.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BIN="$ROOT/build/Earshot.app/Contents/MacOS/Earshot"
[ -x "$BIN" ] || { echo "error: $BIN not found" >&2; exit 1; }
BAD=$(otool -L "$BIN" | tail -n +2 | awk '{print $1}' | grep -v -E '^(/System/|/usr/lib/)' || true)
if [ -n "$BAD" ]; then
  echo "error: links non-system libraries:" >&2
  echo "$BAD" >&2
  exit 1
fi
echo "only system libraries linked"
