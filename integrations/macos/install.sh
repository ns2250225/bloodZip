#!/bin/sh
# Install BloodZip.app and the Finder Services provider for the current user, then register them
# with LaunchServices. No administrator privileges are required.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../.." && pwd)
DEST=${BLOODZIP_APP_DIR:-"$HOME/Applications"}

for app in BloodZip.app BloodZipServices.app; do
  [ -d "$ROOT/dist/$app" ] || {
    echo "Missing dist/$app. Run ./scripts/build-macos.sh and ./scripts/build-macos-services.sh first." >&2
    exit 1
  }
done
mkdir -p "$DEST"

for app in BloodZip.app BloodZipServices.app; do
  if [ -e "$DEST/$app" ]; then rm -rf "$DEST/$app"; fi
  ditto "$ROOT/dist/$app" "$DEST/$app"
done

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREGISTER" ]; then
  "$LSREGISTER" -f "$DEST/BloodZip.app"
  "$LSREGISTER" -f "$DEST/BloodZipServices.app"
fi

# Launching the accessory app once makes macOS publish its NSServices. It has no dock icon and no
# normal window; it stays resident to handle the Finder context-menu actions.
open -g "$DEST/BloodZipServices.app"

cat <<EOF
Installed:
  $DEST/BloodZip.app
  $DEST/BloodZipServices.app

Finder context menu:
  Right-click a file/folder in Finder and open Services (or Quick Actions).
  Look for "Extract Here with BloodZip", "Extract to Folder with BloodZip",
  "Compress to 7z with BloodZip", "Compress to ZIP with BloodZip" and
  "Open with BloodZip". For configurable split volumes (any format), 7z AES-256 encryption
  or encrypted filenames (7z encrypted header), choose "添加到压缩包… (BloodZip)" to open
  the Add dialog with the selection.

If no entries appear, enable them once in System Settings > Keyboard > Keyboard Shortcuts >
Services (or restart Finder). macOS exposes third-party Finder actions under the system
Services/Quick Actions area, not as top-level items like the Windows shell extension.
EOF
