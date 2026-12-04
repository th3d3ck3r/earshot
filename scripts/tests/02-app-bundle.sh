#!/bin/bash
# The app bundle is well-formed, arm64-only and correctly signed.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP="$ROOT/build/Earshot.app"
BIN="$APP/Contents/MacOS/Earshot"
[ -x "$BIN" ] || { echo "error: $BIN not found" >&2; exit 1; }
plutil -lint "$APP/Contents/Info.plist"
ARCHS=$(lipo -archs "$BIN")
[ "$ARCHS" = "arm64" ] || { echo "error: expected arm64, got: $ARCHS" >&2; exit 1; }
echo "architecture: $ARCHS"
codesign --verify --strict --verbose=2 "$APP" 2>&1
