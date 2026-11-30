#!/bin/bash
# Builds a universal (Apple Silicon + Intel) "My Battery.app" and a .dmg in dist/.
# Run from this folder:  bash release.sh
set -euo pipefail
cd "$(dirname "$0")"

NAME="My Battery"
EXEC="MyBattery"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)"
OUT="dist"
APP="$OUT/$NAME.app"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

for ARCH in arm64 x86_64; do
  echo "Compiling $ARCH..."
  xcrun swiftc -parse-as-library -O -target "$ARCH-apple-macos13.0" -sdk "$SDK" \
    Sources/*.swift -o "$TMP/$EXEC-$ARCH"
done
lipo -create "$TMP/$EXEC-arm64" "$TMP/$EXEC-x86_64" -output "$APP/Contents/MacOS/$EXEC"
codesign --force --sign - "$APP"

echo "Creating disk image..."
STAGE="$TMP/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "$NAME $VERSION" -srcfolder "$STAGE" -ov -format UDZO \
  "$OUT/MyBattery-$VERSION.dmg" >/dev/null
DMG="MyBattery-$VERSION.dmg"
( cd "$OUT" && shasum -a 256 "$DMG" > "$DMG.sha256" )
echo "Done: $OUT/$DMG"
echo "      $OUT/$DMG.sha256 (upload both to the GitHub release; the in-app updater requires it)"
