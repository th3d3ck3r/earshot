#!/bin/bash
# Unit tests for the audio jitter buffer.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$ROOT/build/tests"
mkdir -p "$OUT"
xcrun swiftc -O -swift-version 5 -target arm64-apple-macos15.0 \
  "$ROOT/Audio/JitterBuffer.swift" "$ROOT/Tests/JitterBufferTests/main.swift" \
  -o "$OUT/JitterBufferTests"
"$OUT/JitterBufferTests"
