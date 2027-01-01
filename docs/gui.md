# BloodZip GUI

The graphical application is a native Blood `pkg/ui` desktop app modelled on the 7-Zip File
Manager layout: an in-window menu strip, a compact toolbar, an editable address bar, a multi-column
file list and a status bar. The interface is Simplified Chinese (including the macOS system
application menu); the CLI keeps its English output. It uses a light classic palette rather than
the dark sample theme.

On macOS the Blood UI host uses a transparent titlebar with `fullSizeContentView`, so content is
drawn from the window's top edge. The GUI reserves a 28 pt titlebar strip first, then draws the
menu bar beneath it. Native traffic lights occupy the first 22 pt at the top-left, so no menu
button can overlap them. The packaged app's accessibility tree was checked live: the titlebar
group spans the first 28 pt and the 文件 button starts at 28 pt from the window top.

![BloodZip GUI main window](screenshots/main-window.png)

| Archive view | Extract dialog |
|---|---|
| ![Archive view](screenshots/archive-view.png) | ![Extract dialog](screenshots/extract-dialog.png) |
| ![File menu](screenshots/file-menu.png) | ![Add to archive dialog](screenshots/add-dialog.png) |
| ![Password dialog](screenshots/password-dialog.png) | ![Options dialog](screenshots/options-dialog.png) |
| ![Create progress dialog](screenshots/progress-dialog.png) | ![Extract progress dialog](screenshots/extract-progress.png) |
| ![In-window context menu](screenshots/context-menu.png) | ![About dialog](screenshots/about-dialog.png) |

All screenshots are real offscreen Metal renders of `BloodZip.app`, generated with Blood UI's
`--headless-render <png> --frames 2` support, not mockups.

## Capabilities

- **Browse folders** with 7-Zip-style columns (名称, 大小, 类型, 修改时间), directory-first ordering,
  folder/file/archive/link icons and a blue selection row.
- **Sortable columns and multi-selection**: click a column header to sort by name, size, kind or
  modification time; clicking the active header again toggles ascending/descending while keeping
  directories first. A plain click selects only that row; double-click opens a folder/archive.
  Cmd-click on macOS or Ctrl-click on Windows/Linux toggles individual rows without opening them,
  Shift-click selects the contiguous range from the last selected anchor, and right-click opens an
  in-window context menu for the clicked row (preserving an existing multi-selection). Selected rows
  can be used together by Add and Delete.
- **Open archives**: single-click to select, double-click a folder/archive, press Enter/Cmd+O, or
  type a path into the address bar. `.7z`, `.zip`, `.tar`, `.xz`,
  `.gz`, `.tgz`, `.txz` and numbered volumes such as `.7z.001`, `.zip.001`, `.tar.gz.001`,
  `.xz.001` or `.gz.002` use the same archive engine as the CLI. Archive folders are virtual
  folders and can be entered/left with Up. Multi-volume archives always start loading from `.001`.
- **添加到压缩包** dialog: 7z, ZIP, TAR, XZ and GZ output, level 0–9, full output path, and a note
  showing how many items are included. The split volume size in MiB applies to every format
  (0 = no split; minimum 64 KiB when given to the CLI). For 7z, the dialog also accepts an optional
  AES-256 password and a **同时加密文件名** checkbox (checked by default) that adds the encrypted
  header, hiding file and directory names. Selected rows are added; with no selection the whole
  current folder is added. Archive creation goes through the BloodZip CLI.
- **Async archive jobs and completion**: after confirming Add, Extract or Test, the GUI switches to
  a responsive progress panel with an animated bar, the target path or archive name, and running
  status. BloodZip starts the CLI as a detached background process, redirects its output to
  temporary files and polls an atomic completion-status file. Creation shows **创建完成** with the
  output path, item count, format, compression level, split-volume size and encryption note;
  extraction shows **解压完成**; Test shows **测试压缩包** with CRC results. Failures show explicit
  errors. The progress panel cannot be dismissed by clicking its backdrop or pressing Esc.
- **加密归档**: opening a password-protected 7z shows a password dialog. The password is used for
  the list, test and extract actions of that archive during the current GUI session and is never
  written to disk. A wrong password opens the password dialog again. The password fields (Add
  dialog and password dialog) are plain text, not masked. This applies to both data-only encryption
  and encrypted headers; the latter hides names until the password is supplied.
- **解压** dialog: destination path, overwrite-without-asking, extract-without-paths and
  open-destination-after-extraction options. The default destination is a sibling folder named
  after the archive, like 7-Zip's "Extract to <name>".
- **测试压缩包** action: runs the CLI's full decode/CRC verification and displays the result.
- **新建文件夹**, **重命名** and **删除** (with a confirmation dialog), **详细信息** (for the
  current selection or location), **选项** (default level and extraction defaults) and
  **关于 BloodZip**.
- **全选 / 取消选择 / 反向选择** via the 编辑 menu, toolbar-free shortcuts or
  menu actions.
- **In-window context menu**: right-clicking a row selects it if it was not already selected and
  opens Open / Extract / Add / Rename / Delete / Test / Information entries as appropriate.
  Clicking outside or pressing Escape closes the menu.

## Menus and shortcuts

The menu strip contains **文件**, **编辑**, **视图**, **工具** and **帮助**. Shortcut labels use
`Cmd` on macOS and `Ctrl` on Windows/Linux. The `cmd` modifier in Blood UI maps to the platform's
primary modifier.

| Action | Shortcut |
|---|---|
| Open selected folder/archive | `Cmd/Ctrl+O` or Enter |
| Add to archive | `Cmd/Ctrl+N` |
| Extract | `Cmd/Ctrl+E` |
| Test archive | `Cmd/Ctrl+T` |
| New folder | `Cmd/Ctrl+Shift+N` |
| Information | `Cmd/Ctrl+I` |
| Select all / Deselect all | `Cmd/Ctrl+A` / `Cmd/Ctrl+Shift+A` |
| Rename / Refresh | F2 / F5 |
| Up one level | Option/Alt+Up or Escape when no dialog/menu is open |
| Close menu/dialog | Escape |
| Exit | `Cmd/Ctrl+Q` |

Text fields consume their own editing keys while focused; global shortcuts are only installed when
no modal dialog or menu is open.

## Architecture and behavior

- `bloodzip/gui/main.blood` owns state, drawing, dialogs, keyboard shortcuts and the event handler.
- The password is handed to the CLI child process through the `BLOODZIP_PASSWORD` environment
  variable, so it does not appear in argv. The GUI builds the child environment from its own
  environment plus that one variable.
- The GUI depends on local vendored Blood UI packages `ui`, `ui.app`, `ui.tokens` and their
  `abi/color/gpu/motion` dependencies. No fetched package is needed at build time.
- Archive/file operations invoke **the BloodZip CLI binary** (sibling `bloodzip` on macOS/Linux or
  `bloodzip.exe` on Windows). Set `BLOODZIP_CLI` to override the executable path. The GUI's Add,
  Extract and Test actions therefore use the same verified 7z/ZIP/TAR/XZ/gzip implementation and
  never shell out to 7-Zip.
- The CLI's parallel archive paths use all available CPU cores by default: 7z LZMA2, ZIP entries,
  TAR packing/CRC, multi-block XZ and multi-member gzip compression (gzip decompression remains
  sequential). GUI archive operations benefit from the same paths. Add, Extract and Test are
  asynchronous (detached CLI, redirected output files and a polled completion marker) so the
  progress panel animates while the child runs. Only one detached archive job is active at a time;
  there is no general background queue. New Folder, Rename, Delete, Refresh and archive listing are
  still synchronous local/CLI calls.
- `l --json` is a small machine-readable archive listing mode added to the CLI for the GUI. It
  returns name, size, directory flag and CRC for each member.
- The GUI is a **functional 7-Zip File Manager-style interface**, not a pixel-identical Windows
  clone: it uses native Blood controls on all platforms and omits features listed below.

## Not implemented in the GUI

- No drag-and-drop, copy/move, favorites, add-to-existing-archive update, archive comments,
  benchmark tool, or multi-window/tabbed interface.
- Password encryption is 7z-only in the dialog; selecting another format with a password shows an
  error instead of silently dropping the option. Split volumes are available for every format.
  ZIP/RAR-style encryption is not implemented.
- No user-controlled column resizing/hiding. Column sorting is available, but sorting is not
  persisted between GUI launches and cannot be reversed beyond name/size/kind/modified time.
- The in-window context menu is row-scoped and appears at the pointer. Empty-space context menus,
  submenus and user-configurable menu items are not implemented. The separate OS-level Finder/
  Explorer/file-manager integrations are still native OS menus that run the CLI.
- No restore of permissions, timestamps, owners or extended attributes on extraction.

## Platform support and building

| Platform | GUI status |
|---|---|
| macOS arm64 / x86-64 | Universal `dist/BloodZip.app`; both slices rendered with Metal; notarization not performed (ad-hoc signed only). |
| Windows x86-64 | Cross-built `dist/bloodzip-gui-windows-x64.exe` using blood-zig + Zig, with D3D12/DirectWrite/DComp imports; not run on a Windows host. It uses the console PE subsystem. |
| Linux x86-64 | GitHub Actions builds the native GUI on `ubuntu-24.04` with Clang 19, the Wayland/XCB/xkbcommon/FreeType/HarfBuzz/Fontconfig development packages and wgpu-native v29.0.1.1. The release archive bundles `lib/libwgpu_native.so`; the CI Linux job runs the GUI operation selftest. |

Build the macOS app and its screenshots/test prerequisites with:

```sh
./scripts/build-macos.sh
./scripts/build-macos-services.sh
./scripts/test-gui.sh
```

The GUI test does two things:

1. Runs the GUI's operation-level state machine without a window
   (`BLOODZIP_GUI_SELFTEST=1`): creates 7z/ZIP/TAR/XZ/gzip archives, drives the real asynchronous
   create/test/extract paths (progress state, detached CLI, status-file polling, completion
   dialogs), exercises encrypted headers as well as plain-header AES-256, creates a `.001` split
   volume for every format and reopens/tests it, exercises the password prompt (correct and wrong
   password), tests CRCs, compares bytes after extraction, sorts columns, toggles/ranges
   multi-selection, opens/closes the context menu, opens a folder by double-click, and
   creates/renames/deletes a folder.
2. Launches the packaged arm64 GUI with `--headless-render` for the main view, archive view,
   extract dialog, File menu, in-window context menu and extract progress dialog, and verifies
   that non-trivial PNGs are written.

The packaged app was also launched and inspected through the macOS accessibility tree. It reports
a 1120×720 `BloodZip` window; the reserved titlebar group is 28 pt tall, the 文件/编辑/视图/工具/帮助
buttons start below it, and the system menu bar items are 编辑/视图/窗口. Visual checks use the
app's own Metal offscreen renderer because the automation helper lacks Screen Recording permission.

The GitHub Actions Linux job compiles the same GUI source against the real Wayland/X11 and
wgpu-native host, runs the operation selftest, and renders a 1120×720 view offscreen at 2x
(2240×1440 PNG) through wgpu-native Vulkan with the runner's software ICD (Mesa lavapipe). The
render step is required by the workflow. It validates the Linux GPU/UI host, but not interactive
window management or desktop context-menu integration in a Linux desktop session.
