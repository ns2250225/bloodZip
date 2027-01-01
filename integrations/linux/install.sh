#!/bin/sh
# Install per-user BloodZip CLI/GUI and file-manager context-menu integrations on Linux.
# Supported entry points: GNOME Files/Nautilus (Scripts), Dolphin service menus, Nemo actions, and
# an optional desktop entry when a Linux BloodZip GUI binary is present.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
INSTALL="$HOME/.local/share/bloodzip"

CLI=${BLOODZIP_CLI:-}
if [ -z "$CLI" ]; then
  for candidate in \
    "$HERE/dist/bloodzip-linux-x64" \
    "$HERE/../../dist/bloodzip-linux-x64" \
    "$HERE/bloodzip" \
    "$HERE/bloodzip-linux-x64"
  do
    if [ -x "$candidate" ]; then CLI=$candidate; break; fi
  done
fi
[ -n "$CLI" ] && [ -x "$CLI" ] || {
  echo "bloodzip Linux CLI not found. Set BLOODZIP_CLI=/path/to/bloodzip-linux-x64." >&2
  exit 1
}

GUI=${BLOODZIP_GUI:-}
if [ -z "$GUI" ]; then
  for candidate in \
    "$HERE/bloodzip-gui" \
    "$HERE/bloodzip-gui-linux-x64" \
    "$HERE/../../dist/bloodzip-gui-linux-x64" \
    "$(dirname -- "$CLI")/bloodzip-gui-linux-x64"
  do
    if [ -x "$candidate" ]; then GUI=$candidate; break; fi
  done
fi

mkdir -p "$INSTALL"
cp "$CLI" "$INSTALL/bloodzip"
chmod +x "$INSTALL/bloodzip"
cp "$HERE/bloodzip-context.sh" "$INSTALL/bloodzip-context.sh"
chmod +x "$INSTALL/bloodzip-context.sh"
helper="$INSTALL/bloodzip-context.sh"

if [ -n "$GUI" ] && [ -x "$GUI" ]; then
  cp "$GUI" "$INSTALL/bloodzip-gui"
  chmod +x "$INSTALL/bloodzip-gui"
  # The Linux UI links against wgpu-native. Packages built by CI ship the v29 shared
  # library next to the binaries; keep it alongside the installed GUI.
  if [ -d "$HERE/lib" ]; then
    mkdir -p "$INSTALL/lib"
    cp -R "$HERE/lib/." "$INSTALL/lib/"
  fi
fi

# GNOME Files / Nautilus user scripts: right-click > Scripts.
nautilus="$HOME/.local/share/nautilus/scripts"
if [ -d "$HOME/.local/share/nautilus" ] || command -v nautilus >/dev/null 2>&1; then
  mkdir -p "$nautilus"
  for spec in \
    "BloodZip - Extract Here:extract-here" \
    "BloodZip - Extract to Folder:extract-to-folder" \
    "BloodZip - Compress to 7z:compress-7z" \
    "BloodZip - Compress to ZIP:compress-zip"
  do
    name=${spec%%:*}
    action=${spec##*:}
    cat > "$nautilus/$name" <<EOF
#!/bin/sh
exec "$helper" $action "\$@"
EOF
    chmod +x "$nautilus/$name"
  done
  if [ -x "$INSTALL/bloodzip-gui" ]; then
    cat > "$nautilus/BloodZip - 添加到压缩包…" <<EOF
#!/bin/sh
exec "$INSTALL/bloodzip-gui" --add-to-archive "\$@"
EOF
    chmod +x "$nautilus/BloodZip - 添加到压缩包…"
  fi
fi

# KDE Dolphin service menus.
kde="$HOME/.local/share/kio/servicemenus"
mkdir -p "$kde"
cat > "$kde/bloodzip-extract.desktop" <<EOF
[Desktop Entry]
Type=Service
ServiceTypes=KonqPopupMenu/Plugin
MimeType=application/x-7z-compressed;application/zip;application/x-tar;application/x-xz;application/gzip;application/x-compressed-tar;application/octet-stream;
Actions=ExtractHere;ExtractToFolder;
X-KDE-Priority=TopLevel
X-KDE-Submenu=BloodZip

[Desktop Action ExtractHere]
Name=Extract Here with BloodZip
Exec="$helper" extract-here %F

[Desktop Action ExtractToFolder]
Name=Extract to Folder with BloodZip
Exec="$helper" extract-to-folder %F
EOF
cat > "$kde/bloodzip-compress.desktop" <<EOF
[Desktop Entry]
Type=Service
ServiceTypes=KonqPopupMenu/Plugin
MimeType=inode/directory;all/allfiles;
Actions=Compress7z;CompressZip;
X-KDE-Priority=TopLevel
X-KDE-Submenu=BloodZip

[Desktop Action Compress7z]
Name=Compress to 7z with BloodZip
Exec="$helper" compress-7z %F

[Desktop Action CompressZip]
Name=Compress to ZIP with BloodZip
Exec="$helper" compress-zip %F
EOF
if [ -x "$INSTALL/bloodzip-gui" ]; then
  cat > "$kde/bloodzip-add.desktop" <<EOF
[Desktop Entry]
Type=Service
ServiceTypes=KonqPopupMenu/Plugin
MimeType=inode/directory;all/allfiles;
Actions=AddToArchive;
X-KDE-Priority=TopLevel
X-KDE-Submenu=BloodZip

[Desktop Action AddToArchive]
Name=添加到压缩包… (BloodZip)
Exec="$INSTALL/bloodzip-gui" --add-to-archive %F
EOF
fi

# Nemo actions.
nemo="$HOME/.local/share/nemo/actions"
if [ -d "$HOME/.local/share/nemo" ] || command -v nemo >/dev/null 2>&1; then
  mkdir -p "$nemo"
  cat > "$nemo/bloodzip-extract.nemo_action" <<EOF
[Nemo Action]
Active=true
Name=Extract Here with BloodZip
Comment=Extract selected archives into their current folders
Exec="$helper" extract-here %F
Icon-Name=archive-extract
Selection=any
Extensions=7z;zip;tar;xz;gz;tgz;txz;001;
EOF
  cat > "$nemo/bloodzip-compress.nemo_action" <<EOF
[Nemo Action]
Active=true
Name=Compress to 7z with BloodZip
Comment=Compress the selected files or folders into a 7z archive
Exec="$helper" compress-7z %F
Icon-Name=archive-insert
Selection=any
Extensions=any;
EOF
  if [ -x "$INSTALL/bloodzip-gui" ]; then
    cat > "$nemo/bloodzip-add.nemo_action" <<EOF
[Nemo Action]
Active=true
Name=添加到压缩包… (BloodZip)
Comment=Open the BloodZip Add dialog for format, split volume, 7z password and filename-encryption options
Exec="$INSTALL/bloodzip-gui" --add-to-archive %F
Icon-Name=archive-insert
Selection=any
Extensions=any;
EOF
  fi
fi

# Desktop entry and MIME registration only when a real Linux GUI binary was packaged.
if [ -x "$INSTALL/bloodzip-gui" ]; then
  applications="$HOME/.local/share/applications"
  mkdir -p "$applications"
  cat > "$applications/bloodzip.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=BloodZip
Comment=7-Zip-style archive manager written in Blood
Exec="$INSTALL/bloodzip-gui" %f
Terminal=false
Categories=Utility;Archiving;
MimeType=application/x-7z-compressed;application/zip;application/x-tar;application/x-xz;application/gzip;application/x-compressed-tar;
EOF
  command -v update-desktop-database >/dev/null 2>&1 && \
    update-desktop-database "$applications" >/dev/null 2>&1 || true
fi
command -v kbuildsycoca6 >/dev/null 2>&1 && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
command -v kbuildsycoca5 >/dev/null 2>&1 && kbuildsycoca5 --noincremental >/dev/null 2>&1 || true

cat <<EOF
Installed BloodZip to $INSTALL.

Context menu entry points:
  GNOME Files/Nautilus: right-click > Scripts > BloodZip - ...
  Dolphin: right-click > BloodZip > Extract/Compress actions
  Nemo: right-click > Extract Here/Compress to 7z with BloodZip
  Add to Archive: "BloodZip - 添加到压缩包…" (Nautilus), BloodZip > "添加到压缩包…"
    (Dolphin), or "添加到压缩包… (BloodZip)" (Nemo); opens the GUI Add dialog for
    format, 7z AES-256 password/encrypted filenames and split volume size for any format. Requires the GUI to be installed.
  MIME association: registered when $INSTALL/bloodzip-gui is present

Desktop context menus differ between Linux file managers; this installer supplies native menus
for the major file managers instead of a single cross-desktop shell extension. Uninstall with
$HERE/uninstall.sh.
EOF
