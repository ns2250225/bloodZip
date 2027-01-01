#!/bin/sh
# Build the native macOS Finder Services provider and embed the universal BloodZip CLI and GUI.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DIST="$ROOT/dist"
APP="$DIST/BloodZipServices.app"

for bin in bloodzip-macos-arm64 bloodzip-macos-x64 bloodzip-gui-macos-arm64 bloodzip-gui-macos-x64; do
  [ -x "$DIST/$bin" ] || { echo "build-macos-services.sh: missing dist/$bin" >&2; exit 1; }
done
case "$APP" in
  "$ROOT"/dist/BloodZipServices.app) ;;
  *) echo "build-macos-services.sh: refusing unexpected target $APP" >&2; exit 1 ;;
esac
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SDK=$(xcrun --sdk macosx --show-sdk-path)
/usr/bin/clang -arch arm64 -arch x86_64 -fobjc-arc -isysroot "$SDK" \
  -mmacosx-version-min=15.0 -framework Cocoa -framework Foundation \
  "$ROOT/integrations/macos/BloodZipServices.m" \
  -o "$APP/Contents/MacOS/bloodzip-services"

lipo -create "$DIST/bloodzip-macos-arm64" "$DIST/bloodzip-macos-x64" \
  -output "$APP/Contents/Resources/bloodzip"
lipo -create "$DIST/bloodzip-gui-macos-arm64" "$DIST/bloodzip-gui-macos-x64" \
  -output "$APP/Contents/Resources/bloodzip-gui"
chmod +x "$APP/Contents/MacOS/bloodzip-services" \
  "$APP/Contents/Resources/bloodzip" "$APP/Contents/Resources/bloodzip-gui"
cp "$ROOT/integrations/macos/Info.plist" "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
codesign --force --deep --sign - "$APP" >/dev/null
printf 'Built %s\n' "$APP"
