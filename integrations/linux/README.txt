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

The menu scripts call the bundled CLI and never shell out to 7-Zip.

Notes and limitations
---------------------
  * The GUI is built and its operation-level selftest is run in GitHub Actions; the
    macOS-built artifacts also undergo live-window testing. Desktop menus differ by
    file manager and may require a re-login or file-manager restart after install.
  * Existing output files are never silently overwritten by the context-menu helper;
    it runs the CLI without -y and reports refusal as an error.
  * The GUI uses one synchronous worker and supports 7z/ZIP/TAR/XZ/gzip. Archive
    update/delete inside an existing archive, encryption, RAR and ISO are not
    implemented.
  * If Vulkan initialization fails, run the CLI or install/enable a Vulkan driver.
    Mesa's software Vulkan driver (lavapipe) is sufficient for headless rendering.

Uninstall:
  ./uninstall-context.sh
