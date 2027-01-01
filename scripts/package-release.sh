#!/bin/sh
# Final packaging pass: cross-platform archives, macOS app zips and a complete SHA-256 manifest.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DIST="$ROOT/dist"

"$ROOT/scripts/package-cross.sh"

rm -f "$DIST/BloodZip-macos-universal.zip" "$DIST/BloodZipServices-macos-universal.zip"
ditto -c -k --sequesterRsrc --keepParent "$DIST/BloodZip.app" "$DIST/BloodZip-macos-universal.zip"
ditto -c -k --sequesterRsrc --keepParent "$DIST/BloodZipServices.app" "$DIST/BloodZipServices-macos-universal.zip"

(
  cd "$DIST"
  shasum -a 256 \
    bloodzip-macos-arm64 bloodzip-macos-x64 bloodzip-linux-x64 bloodzip-windows-x64.exe \
    bloodzip-gui-macos-arm64 bloodzip-gui-macos-x64 bloodzip-gui-windows-x64.exe \
    BloodZip-windows-x64.zip BloodZip-linux-x64.tar.gz \
    BloodZip-macos-universal.zip BloodZipServices-macos-universal.zip \
    > SHA256SUMS
  shasum -a 256 -c SHA256SUMS
)
"$ROOT/scripts/verify-artifacts.sh"
echo "Release packages and checksums are ready in $DIST"
