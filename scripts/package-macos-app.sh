#!/bin/sh
# Assemble a universal BloodZip.app from the arm64 and x86-64 builds.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DIST="$ROOT/dist"
APP="$DIST/BloodZip.app"

for bin in bloodzip-macos-arm64 bloodzip-macos-x64 bloodzip-gui-macos-arm64 bloodzip-gui-macos-x64; do
  [ -x "$DIST/$bin" ] || { echo "package-macos-app.sh: missing dist/$bin" >&2; exit 1; }
done

case "$APP" in
  "$ROOT"/dist/BloodZip.app) ;;
  *) echo "package-macos-app.sh: refusing unexpected target $APP" >&2; exit 1 ;;
esac
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

lipo -create "$DIST/bloodzip-gui-macos-arm64" "$DIST/bloodzip-gui-macos-x64" \
  -output "$APP/Contents/MacOS/bloodzip-gui"
lipo -create "$DIST/bloodzip-macos-arm64" "$DIST/bloodzip-macos-x64" \
  -output "$APP/Contents/MacOS/bloodzip"
chmod +x "$APP/Contents/MacOS/bloodzip-gui" "$APP/Contents/MacOS/bloodzip"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleDisplayName</key><string>BloodZip</string>
    <key>CFBundleExecutable</key><string>bloodzip-gui</string>
    <key>CFBundleIdentifier</key><string>org.bloodzip.desktop</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>BloodZip</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.3.0</string>
    <key>CFBundleVersion</key><string>3</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"
cp "$ROOT/README.md" "$APP/Contents/Resources/README.md"
cp "$ROOT/docs/compatibility.md" "$APP/Contents/Resources/COMPATIBILITY.md"

codesign --force --deep --sign - "$APP" >/dev/null
printf 'Packaged %s\n' "$APP"
