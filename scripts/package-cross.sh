#!/bin/sh
# Package the cross-built Windows GUI/CLI with its context-menu installer, and the Linux CLI with
# its file-manager integration scripts.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DIST="$ROOT/dist"
STAGE="$DIST/.package-cross"

[ -x "$DIST/bloodzip-windows-x64.exe" ] || { echo "missing Windows CLI" >&2; exit 1; }
[ -x "$DIST/bloodzip-gui-windows-x64.exe" ] || { echo "missing Windows GUI" >&2; exit 1; }
[ -x "$DIST/bloodzip-linux-x64" ] || { echo "missing Linux CLI" >&2; exit 1; }

case "$STAGE" in "$ROOT"/dist/.package-cross) ;; *) exit 1 ;; esac
rm -rf "$STAGE"
mkdir -p "$STAGE/windows/BloodZip" "$STAGE/linux/BloodZip"

# Windows: all names expected by install.ps1 and the context helper.
cp "$DIST/bloodzip-windows-x64.exe" "$STAGE/windows/BloodZip/bloodzip.exe"
cp "$DIST/bloodzip-gui-windows-x64.exe" "$STAGE/windows/BloodZip/bloodzip-gui.exe"
cp "$ROOT/integrations/windows/bloodzip-context.ps1" "$STAGE/windows/BloodZip/"
cp "$ROOT/integrations/windows/install.ps1" "$STAGE/windows/BloodZip/"
cp "$ROOT/integrations/windows/uninstall.ps1" "$STAGE/windows/BloodZip/"
cp "$ROOT/integrations/windows/README.txt" "$STAGE/windows/BloodZip/README.txt"

# Linux: CLI plus context helpers and a README. A real Linux GUI binary is only included when it
# was built against the target's Wayland/XCB/wgpu libraries.
cp "$DIST/bloodzip-linux-x64" "$STAGE/linux/BloodZip/bloodzip"
chmod +x "$STAGE/linux/BloodZip/bloodzip"
cp "$ROOT/integrations/linux/install.sh" "$STAGE/linux/BloodZip/install-context.sh"
cp "$ROOT/integrations/linux/uninstall.sh" "$STAGE/linux/BloodZip/uninstall-context.sh"
cp "$ROOT/integrations/linux/bloodzip-context.sh" "$STAGE/linux/BloodZip/bloodzip-context.sh"
chmod 755 "$STAGE/linux/BloodZip/install-context.sh" "$STAGE/linux/BloodZip/uninstall-context.sh" \
  "$STAGE/linux/BloodZip/bloodzip-context.sh"
cp "$ROOT/integrations/linux/README.txt" "$STAGE/linux/BloodZip/README.txt"
chmod 644 "$STAGE/linux/BloodZip/README.txt"

(
  cd "$STAGE/windows"
  rm -f "$DIST/BloodZip-windows-x64.zip"
  zip -qr "$DIST/BloodZip-windows-x64.zip" BloodZip
)
(
  cd "$STAGE/linux"
  tar -czf "$DIST/BloodZip-linux-x64.tar.gz" BloodZip
)
rm -rf "$STAGE"
printf 'Packaged %s and %s\n' "$DIST/BloodZip-windows-x64.zip" "$DIST/BloodZip-linux-x64.tar.gz"
