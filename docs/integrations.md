# Right-click integration

The BloodZip shell integrations use each operating system's own extension points. They are native
glue around the BloodZip GUI/CLI, not a Windows-only shell extension ported everywhere.

| Platform | Integration | Status on this build host |
|---|---|---|
| macOS 15+ | `BloodZip.app` + `BloodZipServices.app` with five `NSServices` entries | Built, installed to `~/Applications`, registered with LaunchServices, and all actions exercised through Apple's `NSPerformService` API. |
| Windows 10/11 x64 | Per-user PowerShell installer writing Explorer registry verbs | Scripts and cross-built GUI/CLI are packaged; this macOS host has no PowerShell/Windows Explorer, so registration was not executed here. |
| Linux x64 | Nautilus scripts, Dolphin service menus and Nemo actions + helper | Shell helpers exercised locally using the BloodZip CLI; desktop menu installation was not run in a Linux desktop session. |

## macOS: installed Finder Services

Install/update:

```sh
./scripts/build-macos.sh
./scripts/build-macos-services.sh
./integrations/macos/install.sh
```

This copies `BloodZip.app` and `BloodZipServices.app` into `~/Applications`, registers both with
LaunchServices and launches the accessory Services app once so macOS publishes its menu entries.
No administrator password is required.

In Finder, right-click a file/folder and open **Services** (also shown in the Quick Actions area
depending on macOS version). The five services are:

- **Extract Here with BloodZip** — archives into the archive's current folder.
- **Extract to Folder with BloodZip** — archives into a sibling folder named after the archive.
- **Compress to 7z with BloodZip** — compresses one selected file/folder, or multiple selected
  items into `Archive.7z` in the first item's folder.
- **Compress to ZIP with BloodZip** — the ZIP equivalent.
- **Open with BloodZip** — launches the BloodZip GUI with the selected archive.

The menu entries are deliberately exposed under the system **Services/Quick Actions** area. A
top-level Finder context-menu item directly beside "Get Info" requires a Finder Sync/Share
extension with a signed app-extension bundle and entitlements; that is not installed here. The
Services provider is a small universal Objective-C helper whose only job is pasteboard/menu
handling; extraction/compression/test/open still use BloodZip's Blood binaries.

What was verified:

- LaunchServices lists the app with the `services` flag and all five service IDs
  (`Extract Here with BloodZip`, etc.).
- A small native `NSPerformService` caller sent real file URLs through a pasteboard to the
  registered provider. Extract Here, Extract to Folder, Compress to 7z, Compress to ZIP and Open
  with BloodZip all produced the expected files/window on this Mac.
- The helper avoids `-y`: it refuses to silently overwrite an existing output archive, and
  extraction conflicts are reported instead of overwritten. The CLI may have written earlier
  members before a later conflict; resolve conflicts in Finder or use the GUI.

Uninstall:

```sh
./integrations/macos/uninstall.sh
```

## Windows: Explorer registry verbs

Extract `dist/BloodZip-windows-x64.zip`. The folder contains:

- `bloodzip.exe` — BloodZip CLI (Blood, independent 7z implementation)
- `bloodzip-gui.exe` — BloodZip GUI (cross-built via Blood + blood-zig/Zig)
- `install.ps1`, `uninstall.ps1`, `bloodzip-context.ps1`, `README.txt`

Install in a normal PowerShell window:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

The installer copies the files to `%LOCALAPPDATA%\Programs\BloodZip` and writes only under
`HKCU\Software\Classes`:

- Extract Here / Extract to Folder for `.7z`, `.zip`, `.tar`, `.xz`, `.gz`
- Compress to 7z / Compress to ZIP for a file, a folder, or a folder background
- Open with BloodZip

`-Associate` additionally registers the `BloodZip.Archive` ProgID and `OpenWithProgids` entries,
but does not force Windows' protected default-app choice. The helper uses PowerShell and shows a
message box on failure. It never passes `-y`; existing output archives are refused.

Limitations:

- Static registry verbs are single-selection. Windows' top-level multi-file context menu needs a
  signed COM `IExplorerCommand` shell extension (normally C++/Rust), which is not included.
- On Windows 11 these classic verbs appear under **Show more options**.
- The cross-built GUI uses Blood's console PE subsystem, so a console window may appear beside the
  GUI; it uses a MinGW-w64/UCRT runtime and has not been run on Windows in this session.
- No Windows PowerShell or Explorer was available on this macOS host; these scripts were not
  executed. They are supplied for installation/testing on Windows.

Uninstall:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\BloodZip\uninstall.ps1"
```

## Linux: per-file-manager menus

Extract `dist/BloodZip-linux-x64.tar.gz` and run:

```sh
cd BloodZip
chmod +x install-context.sh
./install-context.sh
```

This installs the CLI and shared helper under `~/.local/share/bloodzip` and provides:

- **GNOME Files/Nautilus** — right-click → **Scripts** → `BloodZip - Extract Here`,
  `Extract to Folder`, `Compress to 7z`, `Compress to ZIP`.
- **KDE Dolphin** — right-click → **BloodZip** submenu with Extract Here/Extract to Folder and
  Compress to 7z/ZIP actions.
- **Nemo** — right-click actions **Extract Here with BloodZip** and **Compress to 7z with
  BloodZip**.
- **MIME desktop entry** — installed only if a real Linux GUI binary is present. The GitHub
  Actions Linux artifact contains the native GUI, CLI and bundled `lib/libwgpu_native.so`;
  `install-context.sh` copies the GUI and library into `~/.local/share/bloodzip/` and creates
  `~/.local/share/applications/bloodzip.desktop`. The macOS local cross-build script still
  produces a CLI-only tarball because that host lacks the Linux UI development libraries.

The helper was run on macOS with the same BloodZip CLI and exercised Extract Here, Extract to
Folder and Compress to 7z/ZIP; installed archives passed BloodZip's CRC test. The desktop menu
files themselves were syntax-checked only, not loaded in a Linux desktop session. The GitHub
Actions `linux` job validates the package layout and runs `install-context.sh` under a temporary
`HOME`.

Linux desktop context menus are file-manager specific; there is no single API shared by Nautilus,
Dolphin, Nemo, Thunar, etc. This package supplies native extensions for the three major file
managers rather than claiming a universal shell extension. Existing outputs are refused, never
silently overwritten.

Uninstall with `./uninstall-context.sh` from the extracted package folder. It removes only the
files and menu entries created by this installer.
