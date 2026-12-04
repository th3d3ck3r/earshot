#!/usr/bin/env bash
# Fetch chiaki-ng at a pinned tag and install build dependencies.
set -euo pipefail

CHIAKI_TAG="${CHIAKI_TAG:-v1.10.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENDOR="$ROOT/Vendor/chiaki-ng"

if [[ "$(uname -m)" != "arm64" ]]; then
  echo "Earshot targets Apple Silicon only." >&2
  exit 1
fi

if ! command -v brew >/dev/null; then
  echo "Homebrew is required: https://brew.sh" >&2
  exit 1
fi

brew install cmake ninja pkg-config openssl@3 opus json-c miniupnpc python@3 xcodegen
python3 -m pip install --user --break-system-packages protobuf

if [[ ! -d "$VENDOR" ]]; then
  git clone --branch "$CHIAKI_TAG" --depth 1 --recurse-submodules \
    https://github.com/streetpea/chiaki-ng.git "$VENDOR"
else
  echo "chiaki-ng already present at $VENDOR"
fi

echo "Done. Next: ./scripts/build-chiaki.sh"
