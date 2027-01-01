#!/bin/sh
# Remove the per-user BloodZip and Services applications and unregister them from LaunchServices.
set -eu

DEST=${BLOODZIP_APP_DIR:-"$HOME/Applications"}
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

for app in BloodZip.app BloodZipServices.app; do
  target="$DEST/$app"
  case "$target" in
    */Applications/BloodZip.app|*/Applications/BloodZipServices.app) ;;
    *) echo "Refusing unexpected uninstall target: $target" >&2; exit 1 ;;
  esac
  if [ -d "$target" ]; then
    if [ -x "$LSREGISTER" ]; then "$LSREGISTER" -u "$target" >/dev/null 2>&1 || true; fi
  fi
done

pkill -x bloodzip-services >/dev/null 2>&1 || true
rm -rf "$DEST/BloodZip.app" "$DEST/BloodZipServices.app"
echo "Removed BloodZip and BloodZip Services from $DEST."
