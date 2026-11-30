#!/bin/bash
# Builds "My Battery.app" and installs it into ~/Applications.
# Run from this folder:  ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

NAME="My Battery"
EXEC="MyBattery"
APP="build/$NAME.app"
ARCH="$(uname -m)"

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

echo "Compiling for $ARCH..."
xcrun swiftc -parse-as-library -O \
  -target "$ARCH-apple-macos13.0" \
  -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/$EXEC"

codesign --force --sign - "$APP"

mkdir -p "$HOME/Applications"
pkill -x "$EXEC" 2>/dev/null || true
rm -rf "$HOME/Applications/$NAME.app"
cp -R "$APP" "$HOME/Applications/"
echo "Done: ~/Applications/$NAME.app"
open "$HOME/Applications/$NAME.app"
