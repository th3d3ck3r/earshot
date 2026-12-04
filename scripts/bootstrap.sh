#!/bin/bash
# Prepare build tools in a private folder (no Homebrew, nothing system-wide)
# and fetch the pinned submodules (chiaki-ng, Opus, OpenSSL).
#
# Needs only Apple's Command Line Tools (xcode-select --install).
# Tools go to $EARSHOT_TOOLS_DIR (default: <repo>/.tools). Safe to re-run.
#
# Lines starting with "::step::" are progress markers for the one-click builder.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="${EARSHOT_TOOLS_DIR:-$ROOT/.tools}"
VENV="$TOOLS/venv"
# Pins: CMake 4 drops support for projects declaring very old minimum versions.
# grpcio-tools bundles protoc (the protobuf compiler chiaki-ng needs); nanopb 0.4.9
# works with current protobuf, so no upper bound there.
PY_PACKAGES="cmake>=3.25,<4 ninja>=1.11,<2 protobuf>=4.21 grpcio-tools>=1.62"
STAMP="$VENV/.earshot-packages"

if [ "$(uname -m)" != "arm64" ]; then
  echo "error: Earshot targets Apple Silicon (arm64) only." >&2
  exit 1
fi

echo "::step::Fetching submodules"
cd "$ROOT"
git submodule sync --recursive
git submodule update --init --recursive --depth 1 || git submodule update --init --recursive

# Fail early and clearly if any pinned submodule didn't arrive.
missing=""
[ -f "$ROOT/Vendor/chiaki-ng/CMakeLists.txt" ] || missing="$missing chiaki-ng"
[ -f "$ROOT/Vendor/opus/CMakeLists.txt" ]      || missing="$missing opus"
[ -f "$ROOT/Vendor/openssl/Configure" ]        || missing="$missing openssl"
[ -f "$ROOT/Vendor/libevent/CMakeLists.txt" ]  || missing="$missing libevent"
if [ -n "$missing" ]; then
  echo "error: submodules missing after update:$missing" >&2
  git submodule status >&2 || true
  exit 1
fi
echo "Submodules present: chiaki-ng, opus, openssl, libevent"

echo "::step::Preparing private build tools"
if [ ! -x "$VENV/bin/python3" ]; then
  /usr/bin/python3 -m venv "$VENV"
fi
if [ ! -f "$STAMP" ] || [ "$(cat "$STAMP")" != "$PY_PACKAGES" ]; then
  "$VENV/bin/python3" -m pip install --quiet --upgrade pip
  # shellcheck disable=SC2086
  "$VENV/bin/python3" -m pip install --quiet $PY_PACKAGES
  echo "$PY_PACKAGES" > "$STAMP"
else
  echo "Build tools already installed."
fi

# protoc as a normal command, backed by the bundled compiler in grpcio-tools.
cat > "$VENV/bin/protoc" <<'WRAP'
#!/bin/sh
exec "$(dirname "$0")/python3" -m grpc_tools.protoc "$@"
WRAP
chmod +x "$VENV/bin/protoc"

"$VENV/bin/cmake" --version | head -1
"$VENV/bin/protoc" --version
"$VENV/bin/ninja" --version
echo "Tools ready in $TOOLS"
