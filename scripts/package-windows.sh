#!/bin/sh
# Assemble the cross-built Windows GUI/CLI, docs and per-user context-menu scripts.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DIST="$ROOT/dist"
STAGE="$DIST/.package-windows"

for file in bloodzip-windows-x64.exe bloodzip-gui-windows-x64.exe; do
  [ -f "$DIST/$file" ] || { echo "package-windows.sh: missing dist/$file" >&2; exit 1; }
done
case "$STAGE" in "$ROOT"/dist/.package-windows) ;; *) exit 1 ;; esac
rm -rf "$STAGE"
mkdir -p "$STAGE/BloodZip"

cp "$DIST/bloodzip-windows-x64.exe" "$STAGE/BloodZip/bloodzip.exe"
cp "$DIST/bloodzip-gui-windows-x64.exe" "$STAGE/BloodZip/bloodzip-gui.exe"
cp "$ROOT/integrations/windows/bloodzip-context.ps1" "$STAGE/BloodZip/"
cp "$ROOT/integrations/windows/install.ps1" "$STAGE/BloodZip/"
cp "$ROOT/integrations/windows/uninstall.ps1" "$STAGE/BloodZip/"
cp "$ROOT/integrations/windows/README.txt" "$STAGE/BloodZip/README.txt"
cp "$ROOT/README.md" "$STAGE/BloodZip/README.md"
cp "$ROOT/LICENSE" "$STAGE/BloodZip/LICENSE"
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$STAGE/BloodZip/THIRD_PARTY_NOTICES.md"

(
  cd "$STAGE"
  rm -f "$DIST/BloodZip-windows-x64.zip"
  zip -qr -X "$DIST/BloodZip-windows-x64.zip" BloodZip
)
rm -rf "$STAGE"
printf 'Packaged %s\n' "$DIST/BloodZip-windows-x64.zip"
