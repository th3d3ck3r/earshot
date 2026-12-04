#!/usr/bin/env bash
# Build libchiaki only: no Qt GUI, no CLI, no video decoder. arm64.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/Vendor/chiaki-ng"
BUILD="$ROOT/build/chiaki"
PREFIX="$ROOT/build/chiaki-install"
OPENSSL="$(brew --prefix openssl@3)"

[[ -d "$SRC" ]] || { echo "Run ./scripts/bootstrap.sh first" >&2; exit 1; }

cmake -S "$SRC" -B "$BUILD" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DOPENSSL_ROOT_DIR="$OPENSSL" \
  -DCHIAKI_ENABLE_GUI=OFF \
  -DCHIAKI_ENABLE_CLI=OFF \
  -DCHIAKI_ENABLE_TESTS=OFF \
  -DCHIAKI_ENABLE_FFMPEG_DECODER=OFF \
  -DCHIAKI_ENABLE_PI_DECODER=OFF \
  -DCHIAKI_ENABLE_STEAMDECK_NATIVE=OFF \
  -DCHIAKI_ENABLE_STEAM_SHORTCUT=OFF \
  -DCHIAKI_ENABLE_SETSU=OFF \
  -DCHIAKI_LIB_ENABLE_OPUS=ON \
  -DCHIAKI_ENABLE_SPEEX=OFF

cmake --build "$BUILD"

# Collect headers and static libs where project.yml expects them.
mkdir -p "$PREFIX/include" "$PREFIX/lib"
cp -R "$SRC/lib/include/chiaki" "$PREFIX/include/"
find "$BUILD" -name "*.a" -exec cp {} "$PREFIX/lib/" \;
# Generated headers (e.g. protobuf) live in the build tree.
find "$BUILD" -path "*include*" -name "*.h" -newer "$SRC/CMakeLists.txt" -exec cp {} "$PREFIX/include/" \; 2>/dev/null || true

echo "libchiaki installed to $PREFIX"
ls "$PREFIX/lib"
