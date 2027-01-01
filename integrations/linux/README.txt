bloodZip for Linux x64
======================

This package contains:
  bloodzip                 command-line archiver (7z, zip, tar, xz, gzip)
  bloodzip-gui             native 7-Zip File Manager-style GUI (Simplified Chinese)
  lib/libwgpu_native.so    wgpu-native v29 renderer library used by the GUI
  install-context.sh       per-user installer for binaries and file-manager menus
  uninstall-context.sh     removes the per-user install
  bloodzip-context.sh      shared helper used by the right-click actions

The GUI requires an x86-64 Linux system with glibc 2.27+, a working Vulkan driver
(Mesa, Intel, AMD or NVIDIA), and Wayland or X11 (XWayland is fine). A CJK font such
as Noto Sans CJK SC is needed to display the Chinese interface. The bundled
libwgpu_native.so is found through the executable's $ORIGIN/lib rpath; keep the lib/
directory next to the GUI binary.

Quick start
-----------
  chmod +x bloodzip bloodzip-gui
  ./bloodzip-gui
  ./bloodzip-gui /path/to/archive.7z
  ./bloodzip a backup.7z documents/ -mx=6
  ./bloodzip x backup.7z -o restored/ -y

Install the CLI, GUI and right-click actions
--------------------------------------------
  chmod +x install-context.sh
  ./install-context.sh

The installer copies the application to:
  ~/.local/share/bloodzip/

and adds a desktop entry when the GUI is present:
  ~/.local/share/applications/bloodzip.desktop

File-manager entry points:
  * GNOME Files (Nautilus): right-click > Scripts > "BloodZip - Extract Here" etc.
  * KDE Dolphin: right-click > BloodZip > Extract Here / Extract to Folder / Compress to 7z / ZIP
  * Nemo: right-click > Extract Here with BloodZip / Compress to 7z with BloodZip
  * Split volumes: right-click Extract Here / Extract to Folder on a .001 file for any
    supported archive (.zip.001, .tar.gz.001, .xz.001, .gz.001 and .7z.001; Dolphin also
    accepts generic binary MIME files such as later parts). BloodZip locates .001 and joins
    the complete .001, .002, ... set before extracting.
  * Add to Archive (when the GUI is installed): "BloodZip - 添加到压缩包…" in Nautilus,
    BloodZip > "添加到压缩包…" in Dolphin, or "添加到压缩包… (BloodZip)" in Nemo.
    It opens the GUI Add dialog with the selected items, where the archive format,
    optional 7z AES-256 password, encrypted filenames (7z encrypted header) and split
    volume size (MiB, any format) can be chosen.

The menu scripts call the bundled CLI and never shell out to 7-Zip.

Notes and limitations
---------------------
  * The GUI is built and its operation-level selftest is run in GitHub Actions; the
    macOS-built artifacts also undergo live-window testing. Desktop menus differ by
    file manager and may require a re-login or file-manager restart after install.
  * Existing output files are never silently overwritten by the context-menu helper:
    extraction first runs without -y and, on a conflict, asks for confirmation through
    zenity, kdialog or yad before retrying with -y. Choosing No stops extraction and keeps
    the existing files; files already extracted before the conflict remain. Without a
    supported dialog tool the refusal is reported as an error. Archive creation never
    passes -y.
  * The GUI supports 7z/ZIP/TAR/XZ/gzip and runs Add/Extract/Test as detached background
    jobs with a progress dialog. Archive update/delete inside an existing archive, RAR,
    ISO, drag-and-drop, copy/move and tabs are not implemented.
  * Password encryption is 7z-only. AES-256 encrypts the file data; checking "encrypt file
    names" (or using --encrypt-header / -mhe=on in the CLI) also encrypts the 7z header and
    hides member names. Split archives work for every format (7z, ZIP, TAR, XZ, gzip) and
    use .001, .002, ... suffixes. The CLI reads encrypted archives with -pPASSWORD or the
    BLOODZIP_PASSWORD environment variable.
  * Default parallel paths: 7z LZMA2, ZIP entries, TAR packing/CRC, multi-block XZ and
    multi-member gzip compression. Gzip decompression and TAR file writes stay sequential.
    BLOOD_THREADS=N limits the task pool.
  * If Vulkan initialization fails, run the CLI or install/enable a Vulkan driver.
    Mesa's software Vulkan driver (lavapipe) is sufficient for headless rendering.

Uninstall:
  ./uninstall-context.sh
