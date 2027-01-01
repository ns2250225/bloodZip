#!/bin/sh
# Assemble the natively built Linux GUI/CLI, bundled wgpu-native library, docs and menu helpers.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DIST="$ROOT/dist"
STAGE="$DIST/.package-linux"

for file in bloodzip-linux-x64 bloodzip-gui-linux-x64 lib/libwgpu_native.so; do
  [ -f "$DIST/$file" ] || { echo "package-linux.sh: missing dist/$file" >&2; exit 1; }
done
[ -x "$DIST/bloodzip-gui-linux-x64" ] || {
  echo "package-linux.sh: dist/bloodzip-gui-linux-x64 is not executable" >&2
  exit 1
}
case "$STAGE" in "$ROOT"/dist/.package-linux) ;; *) exit 1 ;; esac
rm -rf "$STAGE"
mkdir -p "$STAGE/BloodZip/lib"

cp "$DIST/bloodzip-linux-x64" "$STAGE/BloodZip/bloodzip"
cp "$DIST/bloodzip-gui-linux-x64" "$STAGE/BloodZip/bloodzip-gui"
cp "$DIST/lib/libwgpu_native.so" "$STAGE/BloodZip/lib/libwgpu_native.so"
chmod 755 "$STAGE/BloodZip/bloodzip" "$STAGE/BloodZip/bloodzip-gui"
chmod 644 "$STAGE/BloodZip/lib/libwgpu_native.so"

cp "$ROOT/integrations/linux/install.sh" "$STAGE/BloodZip/install-context.sh"
cp "$ROOT/integrations/linux/uninstall.sh" "$STAGE/BloodZip/uninstall-context.sh"
cp "$ROOT/integrations/linux/bloodzip-context.sh" "$STAGE/BloodZip/bloodzip-context.sh"
chmod 755 "$STAGE/BloodZip/install-context.sh" "$STAGE/BloodZip/uninstall-context.sh" \
  "$STAGE/BloodZip/bloodzip-context.sh"
cp "$ROOT/integrations/linux/README.txt" "$STAGE/BloodZip/README.txt"
cp "$ROOT/README.md" "$STAGE/BloodZip/README.md"
cp "$ROOT/LICENSE" "$STAGE/BloodZip/LICENSE"
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$STAGE/BloodZip/THIRD_PARTY_NOTICES.md"
chmod 644 "$STAGE/BloodZip/README.txt" "$STAGE/BloodZip/README.md" \
  "$STAGE/BloodZip/LICENSE" "$STAGE/BloodZip/THIRD_PARTY_NOTICES.md"

(
  cd "$STAGE"
  rm -f "$DIST/BloodZip-linux-x64.tar.gz"
  tar -czf "$DIST/BloodZip-linux-x64.tar.gz" BloodZip
)
rm -rf "$STAGE"
printf 'Packaged %s\n' "$DIST/BloodZip-linux-x64.tar.gz"
