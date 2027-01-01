BloodZip for Windows x64
=======================

Files in this folder:
  bloodzip.exe              command-line archiver (7z, zip, tar, xz, gzip)
  bloodzip-gui.exe          BloodZip graphical file manager (7-Zip-style layout)
  install.ps1               installs per-user Explorer context-menu entries
  bloodzip-context.ps1      helper invoked by the context-menu entries
  uninstall.ps1             removes the context-menu entries and installed files

Run the GUI by double-clicking bloodzip-gui.exe. It can also be started with a folder or archive
path:  bloodzip-gui.exe "C:\path\to\archive.7z"

This cross-built executable uses Blood's console PE subsystem, so Windows may briefly show a
console window for the GUI. It uses the MinGW-w64/UCRT runtime supplied by Zig, not MSVC.

Install the right-click menu
----------------------------
Open PowerShell in this folder and run:

  powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1

Optional file-association ProgID/Open With registration:

  powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Associate

The installer writes only under HKCU and copies the program to:
  %LOCALAPPDATA%\Programs\BloodZip

Registered menu actions:
  * Extract Here / Extract to Folder for .7z, .zip, .tar, .xz, .gz files, plus .001 files
    (selecting a supported archive's .001 split volume shows these actions and BloodZip
    joins the volumes from .001 automatically; .zip.001, .tar.001, .xz.001 and .gz.001
    work the same way, and later numbered parts can also be passed to the CLI/GUI)
  * Compress to 7z / Compress to ZIP for a file, a folder, or the current folder background
  * Add to Archive with BloodZip... opens the Add dialog for a file, folder, or the current
    folder, where a 7z password (AES-256), encrypted filenames (7z encrypted header), split
    volume size and format can be chosen
  * Open with BloodZip

Limitations:
  * These are classic registry verbs. Windows 11 shows them under "Show more options".
  * Extracting onto existing files first runs without -y and shows a Yes/No overwrite prompt on
    a conflict. Only Yes retries with -y; No keeps existing files. Files already extracted before
    the conflict remain. Creating a new archive refuses an existing output destination.
  * Password encryption is 7z-only. The Add dialog encrypts filenames by default via a 7z
    encrypted header; uncheck it to leave the header plain. Split volumes work for every
    format (7z, ZIP, TAR, XZ, gzip) and use .001, .002, ... suffixes; they are read
    automatically from the first volume.
  * Default parallel paths: 7z LZMA2, ZIP entries, TAR packing/CRC, multi-block XZ and
    multi-member gzip compression. Gzip decompression and TAR file writes stay sequential.
    Set BLOOD_THREADS=N to limit the task pool.
  * The verbs are single-selection verbs. A multi-file top-level Explorer command needs a signed
    COM IExplorerCommand shell extension, which this package does not install.
  * Context-menu registration itself was not executed on this macOS build host; the scripts and
    cross-compiled executables are included for validation on Windows.

Uninstall:
  powershell -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\BloodZip\uninstall.ps1"
