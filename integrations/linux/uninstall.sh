#!/bin/sh
# Remove only files and menu entries installed by integrations/linux/install.sh.
set -eu

INSTALL="$HOME/.local/share/bloodzip"
rm -rf "$INSTALL"

for name in \
  "BloodZip - Extract Here" \
  "BloodZip - Extract to Folder" \
  "BloodZip - Compress to 7z" \
  "BloodZip - Compress to ZIP" \
  "BloodZip - 添加到压缩包…"
do
  rm -f "$HOME/.local/share/nautilus/scripts/$name"
done
rm -f "$HOME/.local/share/kio/servicemenus/bloodzip-extract.desktop"
rm -f "$HOME/.local/share/kio/servicemenus/bloodzip-compress.desktop"
rm -f "$HOME/.local/share/kio/servicemenus/bloodzip-add.desktop"
rm -f "$HOME/.local/share/nemo/actions/bloodzip-extract.nemo_action"
rm -f "$HOME/.local/share/nemo/actions/bloodzip-compress.nemo_action"
rm -f "$HOME/.local/share/nemo/actions/bloodzip-add.nemo_action"
rm -f "$HOME/.local/share/applications/bloodzip.desktop"

command -v update-desktop-database >/dev/null 2>&1 && \
  update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
echo "Removed BloodZip Linux integrations installed by this project."
