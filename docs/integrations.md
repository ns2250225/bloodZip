# Right-click integration

The BloodZip shell integrations use each operating system's own extension points. They are native
glue around the BloodZip GUI/CLI, not a Windows-only shell extension ported everywhere.

| Platform | Integration | Status on this build host |
|---|---|---|
| macOS 15+ | `BloodZip.app` + `BloodZipServices.app` with six `NSServices` entries | Built, installed to `~/Applications`, registered with LaunchServices, and all actions exercised through Apple's `NSPerformService` API. |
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

The provider calls `NSUpdateDynamicServices()` on launch so a newly installed version can publish
updated service entries without logging out. macOS still caches the Services menu; if a new entry
does not appear immediately, start `BloodZipServices.app` once more or enable it under System
Settings → Keyboard → Keyboard Shortcuts → Services.

In Finder, right-click a file/folder and open **Services** (also shown in the Quick Actions area
depending on macOS version). The six services are:

- **Extract Here with BloodZip** — archives into the archive's current folder.
- **Extract to Folder with BloodZip** — archives into a sibling folder named after the archive.
- **Compress to 7z with BloodZip** — compresses one selected file/folder, or multiple selected
  items into `Archive.7z` in the first item's folder.
- **Compress to ZIP with BloodZip** — the ZIP equivalent.
- **Open with BloodZip** — launches the BloodZip GUI with the selected archive.
- **添加到压缩包… (BloodZip)** — launches the BloodZip GUI with the selected files/folders already
  selected in the Add dialog. From there the user can choose the archive name and format, a 7z
  AES-256 password (7z only), whether to encrypt filenames with a 7z encrypted header (7z with
  password only; checked by default), a split volume size in MiB (all formats), and the
  compression level. This is the entry point for multi-volume archives of any format and for
  password-protected 7z archives from the right-click menu. After pressing 添加, the GUI shows an
  asynchronous progress dialog with an animated bar and then a completion result dialog
  summarizing the output path, item count, format, level, split size and encryption, so the
  right-click flow always gives visible feedback instead of silently returning to the file list.
  Extract and Test inside the GUI use the same asynchronous progress/completion flow.

The Add dialog selects items from one folder. If a single Services call carries items from several
folders, only those in the first item's folder are preselected; the status bar reports how many
other-folder items were ignored. Select items in one folder at a time for this action.

**Split-volume extraction:** the extraction services now accept `public.data`, so Finder offers
them for `.zip.001`, `.tar.gz.001`, `.xz.001`, `.gz.001`, `.7z.001` and later numbered parts as
well as the usual archive UTIs. `IsArchive` recognises any numbered suffix whose base has a
supported archive extension; the CLI resolves the set from its `.001` part, and `Extract to Folder`
removes the volume suffix and then the archive extension (for example `backup.zip.001` →
`backup/`, `backup.tar.gz.001` → `backup.tar/`).

The menu entries are deliberately exposed under the system **Services/Quick Actions** area. A
top-level Finder context-menu item directly beside "Get Info" requires a Finder Sync/Share
extension with a signed app-extension bundle and entitlements; that is not installed here. The
Services provider is a small universal Objective-C helper whose only job is pasteboard/menu
handling; extraction/compression/test/open still use BloodZip's Blood binaries.

What was verified:

- LaunchServices lists the app with the `services` flag and all six service IDs
  (`Extract Here with BloodZip`, etc.).
- A small native `NSPerformService` caller sent real file URLs through a pasteboard to the
  registered provider. Extract Here, Extract to Folder, Compress to 7z, Compress to ZIP, Open
  with BloodZip and 添加到压缩包… (BloodZip) all produced the expected files/window on this Mac.
  The new action opened the GUI Add dialog with the selected paths and the `--add-to-archive`
  argument; the GUI was also driven headlessly to confirm that the requested rows are selected and
  that password/split fields render.
- Extraction first runs without `-y`. If a destination file already exists, the provider asks
  “目标位置已有同名文件 … 是否用压缩包中的内容覆盖” with **覆盖 / 不覆盖**; only after the user
  chooses 覆盖 does it retry with `-y`. Choosing 不覆盖 stops extraction and leaves existing files
  untouched. Members extracted before the conflict are not rolled back, and other CLI failures are
  still reported in an alert. Creating a new archive never uses `-y` and refuses to replace an
  existing output archive.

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

- Extract Here / Extract to Folder for `.7z`, `.zip`, `.tar`, `.xz`, `.gz` and `.001` (used by
  `.001` split volumes of every supported archive; BloodZip itself resolves later numbered parts
  from the CLI/GUI)
- Compress to 7z / Compress to ZIP for a file, a folder, or a folder background
- Add to Archive with BloodZip... for a file, folder or folder background; opens the GUI Add
  dialog with 7z encryption and split volume controls
- Open with BloodZip

`-Associate` additionally registers the `BloodZip.Archive` ProgID and `OpenWithProgids` entries,
but does not force Windows' protected default-app choice. The helper uses PowerShell and shows a
message box on failure. Extraction retries with `-y` only after the user confirms an overwrite
prompt for existing files; if the user declines, the existing files remain. Archive creation still
refuses to replace an existing output archive.

Limitations:

- Static registry verbs are single-selection. Windows' top-level multi-file context menu needs a
  signed COM `IExplorerCommand` shell extension (normally C++/Rust), which is not included.
- The Add to Archive action opens the cross-built GUI, which has not been exercised on a Windows
  host in this project; the registry scripts were not executed on Windows either. Password
  encryption is 7z-only; split volumes support all formats and are documented in the GUI package
  README.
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
  `Extract to Folder`, `Compress to 7z`, `Compress to ZIP`, and `BloodZip - 添加到压缩包…`
  (when the GUI is installed).
- **KDE Dolphin** — right-click → **BloodZip** submenu with Extract Here/Extract to Folder and
  Compress to 7z/ZIP actions, plus **添加到压缩包…** (when the GUI is installed).
- **Nemo** — right-click actions **Extract Here with BloodZip** and **Compress to 7z with
  BloodZip**, plus **添加到压缩包… (BloodZip)** when the GUI is installed.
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

The Linux helper's archive check also recognises numbered volume parts for every supported archive
and resolves them through the CLI. Nautilus passes every selected file to the helper; Dolphin's
extraction service also matches `application/octet-stream`, and the Nemo extraction action accepts
the `001` extension. The Nemo action therefore guarantees discovery for the canonical `.001` first
part of any format; later parts remain readable by the CLI and by opening them explicitly in the
GUI.

The new "添加到压缩包…" entries launch the installed BloodZip GUI directly with
`--add-to-archive`, so they only appear when the GUI and its `lib/libwgpu_native.so` have been
installed. They open the Add dialog for archive name, format, 7z AES-256 password and split
volume size; they do not add any new shell-specific archive logic beyond the shared GUI dialog.

Linux desktop context menus are file-manager specific; there is no single API shared by Nautilus,
Dolphin, Nemo, Thunar, etc. This package supplies native extensions for the three major file
managers rather than claiming a universal shell extension. Extraction that hits an existing file
asks for confirmation through zenity, kdialog or yad before retrying with `-y`; without any of
those dialog tools it reports the refusal as an error. Existing outputs are never overwritten
silently, and archive creation still refuses existing destinations.

Uninstall with `./uninstall-context.sh` from the extracted package folder. It removes only the
files and menu entries created by this installer.
