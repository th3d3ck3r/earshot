#!/bin/bash
# Compile Earshot.app with swiftc. Needs only Apple's Command Line Tools
# (no Xcode, no XcodeGen). Output: build/Earshot.app, ad-hoc signed.
# Skips the compile when sources and libraries are unchanged.
#
# Lines starting with "::step::" are progress markers for the one-click builder.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
LIBS="$BUILD/chiaki-install"
APP="$BUILD/Earshot.app"
OBJ="$BUILD/app-obj"
MIN_OS=15.0
VERSION="$(cat "$ROOT/VERSION" 2>/dev/null || echo 0.0.0)"
BUILD_NUMBER="$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 1)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"

[ -f "$LIBS/lib/libchiaki.a" ] || { echo "error: libchiaki.a missing. Run scripts/build-chiaki.sh first." >&2; exit 1; }

SOURCES=$(find "$ROOT/App" "$ROOT/Core" "$ROOT/Audio" "$ROOT/Input" "$ROOT/Feedback" "$ROOT/Stats" "$ROOT/Settings" -name "*.swift" | sort)

# Fingerprint of everything that affects the binary.
STAMP_FILE="$OBJ/.fingerprint"
FINGERPRINT=$( { echo "$VERSION $BUILD_NUMBER"; cat $SOURCES "$ROOT/Core/Earshot-Bridging-Header.h"; ls -l "$LIBS/lib"; } | shasum -a 256 | cut -d' ' -f1)
if [ -x "$APP/Contents/MacOS/Earshot" ] && [ -f "$STAMP_FILE" ] && [ "$(cat "$STAMP_FILE")" = "$FINGERPRINT" ]; then
  echo "::step::App is up to date"
  echo "Nothing changed since the last build."
  exit 0
fi

echo "::step::Compiling Swift sources"
mkdir -p "$OBJ"
LINK_LIBS=""
for lib in "$LIBS"/lib/*.a; do LINK_LIBS="$LINK_LIBS $lib"; done

# shellcheck disable=SC2086
xcrun swiftc \
  -target "arm64-apple-macos$MIN_OS" \
  -sdk "$SDK" \
  -swift-version 5 \
  -O \
  -module-name Earshot \
  -parse-as-library \
  -import-objc-header "$ROOT/Core/Earshot-Bridging-Header.h" \
  -I "$LIBS/include" \
  -Xcc "-I$LIBS/include" \
  $SOURCES \
  $LINK_LIBS \
  -lz \
  -framework CoreFoundation -framework Security -framework SystemConfiguration \
  -framework CoreAudio -framework AudioToolbox -framework AVFoundation \
  -framework GameController -framework CoreHaptics \
  -framework SwiftUI -framework Charts -framework AppKit \
  -o "$OBJ/Earshot"

echo "::step::Assembling app bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$OBJ/Earshot" "$APP/Contents/MacOS/Earshot"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Earshot</string>
  <key>CFBundleIdentifier</key><string>app.earshot.Earshot</string>
  <key>CFBundleName</key><string>Earshot</string>
  <key>CFBundleDisplayName</key><string>Earshot</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>GCSupportsGameMode</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>Earshot sends your voice to party chat when the microphone is turned on.</string>
  <key>NSLocalNetworkUsageDescription</key><string>Earshot finds and connects to your PlayStation on the local network.</string>
</dict>
</plist>
PLIST
cat > "$OBJ/Earshot.entitlements" <<'ENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.app-sandbox</key><true/>
  <key>com.apple.security.network.client</key><true/>
  <key>com.apple.security.network.server</key><true/>
  <key>com.apple.security.device.audio-input</key><true/>
  <key>com.apple.security.device.usb</key><true/>
  <key>com.apple.security.device.bluetooth</key><true/>
</dict>
</plist>
ENT

echo "::step::Signing (ad-hoc)"
codesign --force --sign - --entitlements "$OBJ/Earshot.entitlements" --options runtime "$APP"

echo "$FINGERPRINT" > "$STAMP_FILE"
echo "Built $APP"
