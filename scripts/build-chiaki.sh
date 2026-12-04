#!/bin/bash
# Build the native libraries Earshot links, all as static arm64 libraries:
#   OpenSSL  (Vendor/openssl)  -> build/deps
#   Opus     (Vendor/opus)     -> build/deps
#   libevent (Vendor/libevent) -> build/deps
#   libchiaki (Vendor/chiaki-ng, lib only: no GUI, no CLI, no video decoder)
#     -> build/chiaki-install
# Incremental: OpenSSL and Opus rebuild only when their submodule commit changes;
# chiaki-ng is an incremental Ninja build.
#
# Lines starting with "::step::" are progress markers for the one-click builder.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="${EARSHOT_TOOLS_DIR:-$ROOT/.tools}"
export PATH="$TOOLS/venv/bin:$PATH"
BUILD="$ROOT/build"
DEPS="$BUILD/deps"
JOBS="$(sysctl -n hw.ncpu)"
export MACOSX_DEPLOYMENT_TARGET=15.0
SDK="$(xcrun --sdk macosx --show-sdk-path)"

command -v cmake >/dev/null || { echo "error: cmake not found. Run scripts/bootstrap.sh first." >&2; exit 1; }
[ -f "$ROOT/Vendor/chiaki-ng/CMakeLists.txt" ] || { echo "error: submodules missing. Run scripts/bootstrap.sh first." >&2; exit 1; }
mkdir -p "$DEPS"

commit_of() { git -C "$1" rev-parse HEAD; }

# Never pick up Homebrew / MacPorts / /usr/local libraries or headers: everything
# Earshot links is built here, pinned. (Without this, a Mac or CI runner with
# Homebrew can mix in a different OpenSSL and fail to compile.)
IGNORE_PREFIXES="/opt/homebrew;/usr/local;/opt/local"
CMAKE_COMMON="-DCMAKE_IGNORE_PREFIX_PATH=$IGNORE_PREFIXES -DCMAKE_SYSTEM_IGNORE_PREFIX_PATH=$IGNORE_PREFIXES -DCMAKE_FIND_FRAMEWORK=LAST"

# --- OpenSSL --------------------------------------------------------------
OPENSSL_SRC="$ROOT/Vendor/openssl"
OPENSSL_STAMP="$DEPS/.openssl-$(commit_of "$OPENSSL_SRC")"
if [ ! -f "$OPENSSL_STAMP" ]; then
  echo "::step::Building OpenSSL (first time only, a few minutes)"
  OBJ="$BUILD/openssl-obj"
  rm -rf "$OBJ"; mkdir -p "$OBJ"
  (
    cd "$OBJ"
    /usr/bin/perl "$OPENSSL_SRC/Configure" darwin64-arm64-cc no-shared no-tests no-docs \
      --prefix="$DEPS" --openssldir="$DEPS/ssl" --libdir=lib \
      "-mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET"
    make -j"$JOBS" build_libs
    make install_dev
  )
  rm -f "$DEPS"/.openssl-*
  touch "$OPENSSL_STAMP"
else
  echo "::step::OpenSSL up to date"
fi

# --- Opus -----------------------------------------------------------------
OPUS_SRC="$ROOT/Vendor/opus"
OPUS_STAMP="$DEPS/.opus-$(commit_of "$OPUS_SRC")"
if [ ! -f "$OPUS_STAMP" ]; then
  echo "::step::Building Opus"
  cmake -S "$OPUS_SRC" -B "$BUILD/opus-obj" -G Ninja $CMAKE_COMMON \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_SYSROOT="$SDK" \
    -DCMAKE_INSTALL_PREFIX="$DEPS" \
    -DBUILD_SHARED_LIBS=OFF \
    -DOPUS_BUILD_TESTING=OFF \
    -DOPUS_BUILD_PROGRAMS=OFF
  cmake --build "$BUILD/opus-obj"
  cmake --install "$BUILD/opus-obj"
  rm -f "$DEPS"/.opus-*
  touch "$OPUS_STAMP"
else
  echo "::step::Opus up to date"
fi

# --- libevent ---------------------------------------------------------------
LIBEVENT_SRC="$ROOT/Vendor/libevent"
LIBEVENT_STAMP="$DEPS/.libevent-$(commit_of "$LIBEVENT_SRC")"
if [ ! -f "$LIBEVENT_STAMP" ]; then
  echo "::step::Building libevent"
  cmake -S "$LIBEVENT_SRC" -B "$BUILD/libevent-obj" -G Ninja $CMAKE_COMMON \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_SYSROOT="$SDK" \
    -DCMAKE_INSTALL_PREFIX="$DEPS" \
    -DEVENT__LIBRARY_TYPE=STATIC \
    -DEVENT__DISABLE_OPENSSL=ON \
    -DEVENT__DISABLE_MBEDTLS=ON \
    -DEVENT__DISABLE_TESTS=ON \
    -DEVENT__DISABLE_SAMPLES=ON \
    -DEVENT__DISABLE_BENCHMARK=ON \
    -DEVENT__DISABLE_REGRESS=ON
  cmake --build "$BUILD/libevent-obj"
  cmake --install "$BUILD/libevent-obj"
  # chiaki-ng asks for "libevent"; the package ships "LibeventConfig.cmake".
  # Add lowercase aliases so it is found on case-sensitive disks too.
  LE_CFG="$DEPS/lib/cmake/libevent"
  printf 'include("${CMAKE_CURRENT_LIST_DIR}/LibeventConfig.cmake")\n' > "$LE_CFG/libeventConfig.cmake.tmp"
  printf 'include("${CMAKE_CURRENT_LIST_DIR}/LibeventConfigVersion.cmake")\n' > "$LE_CFG/libeventConfigVersion.cmake.tmp"
  [ -e "$LE_CFG/libeventConfig.cmake" ] || mv "$LE_CFG/libeventConfig.cmake.tmp" "$LE_CFG/libeventConfig.cmake"
  [ -e "$LE_CFG/libeventConfigVersion.cmake" ] || mv "$LE_CFG/libeventConfigVersion.cmake.tmp" "$LE_CFG/libeventConfigVersion.cmake"
  rm -f "$LE_CFG"/*.tmp
  rm -f "$DEPS"/.libevent-*
  touch "$LIBEVENT_STAMP"
else
  echo "::step::libevent up to date"
fi

# --- libchiaki --------------------------------------------------------------
echo "::step::Configuring chiaki-ng"
CHIAKI_OBJ="$BUILD/chiaki"
PREFIX="$BUILD/chiaki-install"
cmake -S "$ROOT/Vendor/chiaki-ng" -B "$CHIAKI_OBJ" -G Ninja $CMAKE_COMMON \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_SYSROOT="$SDK" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOSX_DEPLOYMENT_TARGET" \
  -DCMAKE_PREFIX_PATH="$DEPS" \
  -DOPENSSL_ROOT_DIR="$DEPS" \
  -DOPENSSL_USE_STATIC_LIBS=ON \
  -Dlibevent_DIR="$DEPS/lib/cmake/libevent" \
  -DPROTOC="$TOOLS/venv/bin/protoc" \
  -DPKG_CONFIG_EXECUTABLE=IGNORE \
  -DPython3_EXECUTABLE="$TOOLS/venv/bin/python3" \
  -DPYTHON_EXECUTABLE="$TOOLS/venv/bin/python3" \
  -DCHIAKI_ENABLE_GUI=OFF \
  -DCHIAKI_ENABLE_CLI=OFF \
  -DCHIAKI_ENABLE_TESTS=OFF \
  -DCHIAKI_ENABLE_FFMPEG_DECODER=OFF \
  -DCHIAKI_ENABLE_PI_DECODER=OFF \
  -DCHIAKI_ENABLE_STEAMDECK_NATIVE=OFF \
  -DCHIAKI_ENABLE_STEAM_SHORTCUT=OFF \
  -DCHIAKI_ENABLE_SETSU=OFF \
  -DCHIAKI_ENABLE_SPEEX=OFF \
  -DCHIAKI_LIB_ENABLE_OPUS=ON \
  -DCHIAKI_LIB_JSONC_EXTERNAL_PROJECT=ON \
  -DCHIAKI_LIB_MINIUPNPC_EXTERNAL_PROJECT=ON

echo "::step::Compiling chiaki-ng"
cmake --build "$CHIAKI_OBJ" -- -j"$JOBS"

echo "::step::Collecting libraries"
rm -rf "$PREFIX"
mkdir -p "$PREFIX/include" "$PREFIX/lib"
cp -R "$ROOT/Vendor/chiaki-ng/lib/include/chiaki" "$PREFIX/include/"
# Static libraries produced by the chiaki-ng build (libchiaki plus bundled third-party libs).
find "$CHIAKI_OBJ" -name "*.a" -not -path "*/test*" -exec cp {} "$PREFIX/lib/" \;
# libevent.a duplicates libevent_core.a + libevent_extra.a; link only the split ones.
for a in "$DEPS"/lib/*.a; do
  [ "$(basename "$a")" = "libevent.a" ] || cp "$a" "$PREFIX/lib/"
done
# Headers generated during the build (protobuf) and third-party headers chiaki's headers include.
find "$CHIAKI_OBJ" -name "*.pb.h" -exec cp {} "$PREFIX/include/" \;
for d in $(find "$CHIAKI_OBJ" -type d -name include -not -path "*/test*"); do
  cp -R "$d"/. "$PREFIX/include/" 2>/dev/null || true
done
cp -R "$DEPS/include"/. "$PREFIX/include/"

[ -f "$PREFIX/lib/libchiaki.a" ] || { echo "error: libchiaki.a was not produced" >&2; exit 1; }
echo "Libraries in $PREFIX/lib:"
ls "$PREFIX/lib"
