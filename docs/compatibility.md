# Compatibility and verification

## Feature matrix

| Capability | bloodZip 0.6.0 | Notes |
|---|---|---|
| Create `.7z` | Yes | Plain header by default, one solid folder, LZMA2 for `-mx=1..9`, Copy for `-mx=0`; optional AES-256 data encryption, optional encrypted header (`--encrypt-header` / `-mhe=on`) and `.001` split volumes |
| Multi-threaded 7z compression/decoding | Yes | LZMA2 input is split into independent dictionary-reset segments; Blood task pool compresses/decodes in parallel. `BLOOD_THREADS=N` limits the pool. Archives remain one 7z folder |
| Multi-threaded ZIP / TAR / XZ / gzip | Yes, per format stage | ZIP entries compress/decode in parallel; TAR entry packing and CRC verification run in parallel; XZ compression creates multiple blocks in parallel and multi-block decoding is parallel (with sequential fallback); gzip compression emits parallel concatenated standard members. gzip decompression and TAR extraction writes remain sequential |
| List/test/extract `.7z` | Yes | Plain and encoded headers; linear chains of Copy/LZMA1/LZMA2/Deflate/BCJ/Delta |
| Add/update/delete inside an existing 7z | No | `a` always creates a new archive; `-y` replaces an existing path |
| 7z solid archives with multiple substreams | Yes | Splits the decoded folder by SubStreamsInfo sizes |
| 7z empty files and directories | Yes | EmptyStream/EmptyFile and WinAttributes |
| 7z UTF-16LE names | Yes | UTF-8 ↔ UTF-16 including surrogate pairs |
| 7z compressed headers | Read | Official 26.07 LZMA1 encoded headers decoded with bounded known-size mode |
| 7z encrypted headers (`-mhe=on`) | Read and write | Official AES-256 encrypted headers decode with a password; BloodZip writes an `EncodedHeader` protected by its own fresh salt/IV and AES-256 header stream, verified by official 7-Zip |
| 7z folder/pack/substream CRCs | Yes | Every defined CRC is verified |
| 7z AES-256 data encryption | Yes | 7zAES (`06 F1 07 01`) AES-256-CBC; random 16-byte salt and IV; cycles power 19; SHA-256 KDF over UTF-16LE passwords. Official 7-Zip reads and writes interoperable archives |
| Split volumes (all formats) | Yes | 7z, ZIP, TAR, XZ and gzip write `.001`, `.002`, ... parts without a base file; readers accept `.001` or any later numbered part and resolve from `.001`. 7z sets remain compatible with official 7-Zip `-v` volumes; split ZIP sets are accepted by official 7-Zip; tested split XZ/gzip/TAR round-trip and split `.tar.gz.001` naming |
| Right-click extraction of split volumes | Yes | CLI/GUI recognise any supported archive's numbered parts and resolve from `.001`; macOS Finder Services and Windows `.001` verbs expose Extract Here/Extract to Folder for `.zip.001`, `.tar.gz.001`, `.xz.001`, `.gz.001`, `.7z.001` and later parts; Linux helper accepts all such numbered parts |
| Right-click overwrite handling | Confirm | Extraction tries without `-y`; on an existing-file conflict, the helper asks for confirmation and retries with `-y` only after approval. Decline keeps existing files; files already extracted before the conflict remain |
| 7z BCJ (x86, ARM, ARMThumb, ARM64, PPC, IA64, SPARC, RISC-V) | Read | Linear chains such as BCJ+LZMA2 (official default for x86 executables) and BCJ+Deflate verified |
| 7z Delta | Read | Official Delta+LZMA2 chain verified byte-for-byte |
| 7z BCJ2 and other multi-input codecs | No | Complex folders are rejected; no silent misdecode |
| 7z LZMA coder with known size | Read | Tested with 7-Zip `-m0=LZMA` |
| 7z Deflate coder | Read | Tested with 7-Zip `-m0=Deflate` |
| ZIP stored/deflated, ZIP64, CRC checks | Yes | Pure-Blood `zip`; parallel per-entry compression and decoding through the added public `zip.decode_payload`; size limits shown below |
| TAR USTAR/PAX/GNU | Yes | Pure-Blood `tar`; parallel entry packing and CRC verification; symlink/hardlink entries rejected by CLI |
| XZ and raw LZMA2/LZMA1 | Yes through Blood `xz` | Presets 0–9; parallel multi-block XZ creation using public `xz.encode_block`/stream trailer APIs, and parallel multi-block decoding via inspected block boundaries with sequential fallback |
| gzip | Yes | Through `std.compress.gzip`; levels 0–9; large compression input emits concatenated standard gzip members (multi-threaded), decompression supports single or concatenated members sequentially |
| 7-Zip File Manager-style GUI | Yes | macOS universal app tested live; Windows GUI cross-built; Linux GUI built natively in GitHub Actions with wgpu-native and bundled in the release archive |
| In-window menus, toolbar, address bar, file/archive list | Yes | Blood UI; selection, navigation, archive virtual folders |
| GUI Add / Extract / Test / New Folder / Rename / Delete / Info / Options | Yes | Calls the verified BloodZip CLI or filesystem primitives |
| GUI archive jobs and completion feedback | Yes | Add/Extract/Test start a detached CLI with temporary output files and a status marker, animate a responsive progress dialog, then show the create/extract/test result or error dialog; selftest drives all three async paths |
| GUI column sorting, Cmd/Ctrl multi-select, Shift ranges, in-window row context menu | Yes | Header buttons sort by name/size/kind/modified (directory-first); Cmd/Ctrl toggles, Shift selects a range, double-click opens, right-click opens the row menu; selftest covers the state transitions |
| GUI drag/drop, copy/move, favorites, tabbed/multi-window interface, column resizing | No | See [gui.md](gui.md) |
| OS right-click integration | Partial | macOS Finder Services installed/tested; Windows classic registry verbs packaged; Linux Nautilus/Dolphin/Nemo helpers packaged |
| RAR, ISO, ZIP encryption, Unix permissions, xattrs, ACLs | No | Outside this implementation |
| Symlinks/hardlinks on create or extract | No | Refused to avoid escaping the extraction root |

The project is a functional core reimplementation, not feature parity with all of 7-Zip.
7-Zip 26.07 contains 291,347 lines of C++ under `CPP`; this repository implements a
well-tested subset and documents the remaining boundary rather than claiming a complete
port.

## Interoperability verified against 7-Zip 26.07

The official macOS arm64 `7zz` binary from the 26.07 release was used as an oracle:

- BloodZip LZMA2 and Copy `.7z` archives: `7zz t` reports `Everything is Ok`; `7zz l -slt`
  shows the expected solid block, LZMA2/Copy methods, member names, sizes, modification
  times and per-file CRC32 values. A 1.23 MB test input (including a 70 KB incompressible
  file) passed both implementations at levels 0 and 6.
- Official 7-Zip `.7z` archives made with default LZMA2 (compressed LZMA1 header, solid
  block), explicit LZMA, Deflate, and multi-folder Copy were read, fully decoded,
  CRC-checked and extracted by BloodZip. Extracted trees compared byte-for-byte with the
  inputs.
- Official archives of x86 Linux/Windows executables using the automatic `BCJ+LZMA2`
  filter chain were fully decoded by BloodZip; the extracted Linux and Windows binaries
  compared byte-for-byte with their originals. Forced `BCJ+Deflate`, all eight BCJ
  architectures with LZMA2, and `Delta+LZMA2` passed too.
- ZIP and TAR created by BloodZip passed `7zz t`; gzip output passed `7zz t`.
- Archives from BloodZip round-trip through its own list/test/extract paths for 7z, ZIP,
  TAR, XZ and gzip.
- BloodZip parallel ZIP and TAR outputs pass `7zz t`; multi-block XZ outputs pass `7zz t` and
  `xz -t` (the clean test also lists multiple blocks); multi-member gzip outputs pass `gzip -t`
  and `7zz t`. The test suite covers extraction and byte comparison for these paths.
- BloodZip AES-256 archives (both LZMA2 and Copy data folders) pass `7zz t -p...`; official
  `7zz x` reproduces the input tree byte-for-byte. The same holds for encrypted split volumes.
- Official AES-256 archives with plain headers (`-mhe=off`) and encrypted headers (`-mhe=on`) are
  read, CRC-checked and extracted by BloodZip with the correct password. Missing and wrong
  passwords fail with explicit errors.
- BloodZip encrypted-header archives (`--encrypt-header` / `-mhe=on`) pass official
  `7zz t -p...` and extract byte-for-byte with official `7zz x -p...`; without a password,
  BloodZip's `l` command cannot read member names. The test suite also verifies the NextHeader
  begins with the EncodedHeader marker and a wrong password fails header decoding.
- Official and BloodZip split archives round-trip when opened from their `.7z.001` part.

## Safety checks in the automated suite

`scripts/test.sh` performs 67 checks on the full local fixture set:

- Corrupting a packed byte makes `bloodzip t` fail; the test expects a non-zero exit.
- Official `BCJ` (all eight supported architectures) and `Delta` filter chains with LZMA2
  are decoded and compared byte-for-byte against the original executable.
- A ZIP and a TAR with a `../` member are rejected and no escaped file appears.
- Extraction refuses to follow a pre-existing symlink directory inside the destination.
- Archiving a directory containing a symlink fails and leaves no output archive.
- Extraction refuses to overwrite an existing file unless `-y` is given.
- Flat extraction and positional output directories are exercised.
- A >3 MiB parallel LZMA2 7z archive is round-tripped and verified with official 7-Zip when available.
- A >3 MiB multi-block XZ archive is created/read with `BLOOD_THREADS=4`, round-tripped and
  checked with official `7zz` when available; a `BLOOD_THREADS=1` XZ copy covers the sequential path.
- A >3 MiB multi-member gzip archive is compressed and extracted with four threads, tested with
  GNU `gzip -t` and official `7zz t` when available.
- ZIP and TAR creation/extraction round trips exercise the parallel entry paths and official
  `7zz t` verifies the resulting archives.
- ZIP, TAR, XZ and gzip each create `.001`/`.002` volumes; both parts are listed/tested and the
  set is extracted from `.002` and compared byte-for-byte. Split ZIP is also checked by `7zz`.
- AES-256 archives are created at levels 0 and 6, listed, CRC-tested and extracted with the correct
  password; missing and wrong passwords fail. The same runs with `--password=` and
  `BLOODZIP_PASSWORD`. A FIPS-197 AES-256 test vector runs in the native Blood test suite.
- Official 7-Zip verifies BloodZip encrypted, encrypted-header and encrypted-split archives and
  extracts them; BloodZip reads official encrypted, encrypted-header and split archives.
- Creating an encrypted 7z header requires a password; its names cannot be listed without one,
  a wrong password fails, and the correct password lists/tests/extracts. Creating with the hidden
  status option reports both success and failure for the GUI's detached jobs.
- Split output is written as `.001`, `.002`, ... without a base file, refuses overwriting without
  `-y`, and removes stale higher-numbered parts after a `-y` rewrite with a different size.
- Password options are rejected for non-7z output and leave no file behind (split volumes are
  supported for every format now).
- Creating with the hidden `--status-file=PATH` option reports `0` on success and `1` on failure;
  the GUI selftest uses this to drive detached create/test/extract jobs, progress state and
  completion dialogs.
- The official `7zz` oracle is optional in the script; when unavailable, only the checks
  that invoke it are skipped.

`blood test` adds 13 native Blood tests covering varint boundaries (including 64-bit
values), UTF-16 surrogate pairs, FILETIME conversion, portable names, LZMA2/Copy and
directory-only archives, encrypted-header round-trip/hidden metadata, corruption, CLI
basename/format/output-name helpers, and an AES-256 FIPS-197 encryption/decryption vector.

## Platform artifacts

| Platform | Artifact | Build path | Runtime validation |
|---|---|---|---|
| macOS 15+ arm64 | `dist/bloodzip-macos-arm64` | Native Blood + Homebrew Clang 22 | Built and exercised with the 67-check suite on this Mac |
| macOS 15+ x86-64 | `dist/bloodzip-macos-x64` | Blood `macos-x64` target + Homebrew Clang 22 | Exercised with the 67-check suite under Rosetta 2 on this Mac |
| Linux x86-64 (glibc 2.27+) | `dist/bloodzip-linux-x64`, `dist/bloodzip-gui-linux-x64` | Blood target `linux-x64`; GUI built in Actions with Clang 19 + wgpu-native v29 | The Actions `linux` job runs the CLI test suite (the Windows-fixture BCJ branch is skipped there) and the GUI operation selftest; desktop menus were not loaded in a full desktop session |
| Windows 10+ x86-64 | `dist/bloodzip-windows-x64.exe`, `dist/bloodzip-gui-windows-x64.exe` | Blood target `windows-x64` + blood-zig + Zig 0.17.1 (MinGW-w64 ABI) | Built in Actions; PE structure checked; not run on Windows |
| macOS universal GUI | `dist/BloodZip.app` | Blood UI + Arm64/x86-64 lipo | Offscreen Metal renders on both slices, GUI operation selftest, live window launch; ad-hoc signed |
| macOS Finder Services | `dist/BloodZipServices.app` | Universal Objective-C helper + bundled Blood GUI/CLI | Registered and invoked through `NSPerformService` for all six actions |
| Windows GUI package | `dist/BloodZip-windows-x64.zip` | GitHub Actions artifact with GUI, CLI and context scripts | D3D12/DirectWrite/DComp imports inspected; not run on Windows |
| Linux package | `dist/BloodZip-linux-x64.tar.gz` | GitHub Actions artifact with GUI, CLI, bundled wgpu-native library and Nautilus/Dolphin/Nemo scripts | CLI suite and GUI selftest in the Actions job; helper actions were also exercised locally; menu files syntax-checked only |

The local Linux/Windows CLI cross artifacts are linked on this Apple silicon Mac with the
MIT-licensed `blood-zig` adapter. The Windows executable is **not** MSVC-linked; it uses
Zig's MinGW-w64 libraries. Blood marks Windows support experimental, and the adapter is
not part of Blood's upstream tested pipeline. GitHub Actions additionally runs Linux-native
CLI and GUI tests; it does not run the Windows executable. The Windows artifacts should be
smoke-tested on Windows before production use.

Structural results from `scripts/verify-artifacts.sh`:

- Linux: ELF64 x86-64 executable, interpreter `/lib64/ld-linux-x86-64.so.2`, needed
  libraries `libc.so.6`, `libpthread.so.0`, `libdl.so.2`; highest referenced glibc symbol
  version is `GLIBC_2.25`, below the documented glibc 2.27 target floor.
- Windows: COFF x86-64 PE32+ console executable, `IMAGE_FILE_MACHINE_AMD64`, subsystem
  `IMAGE_SUBSYSTEM_WINDOWS_CUI`; imports include `KERNEL32.dll`, `WS2_32.dll`, `bcrypt.dll`
  and the Universal CRT API sets.
- Both Linux and Windows cross artifacts contain the BloodZip usage strings, confirming
  the application code was compiled and linked rather than producing a stub.

## GUI and shell integration verification

- `scripts/test-gui.sh` drives the GUI state machine without a window: it creates 7z, ZIP, TAR, XZ
  and gzip archives, drives the asynchronous create/test/extract paths (progress state, detached
  CLI, status polling and completion dialogs), creates `.001` split archives for all five formats,
  creates encrypted-header and data-only AES-256 7z archives (including an encrypted split 7z),
  verifies correct- and wrong-password flows, sorts columns, toggles/ranges multi-selection,
  opens/closes the context menu, double-click-opens a folder, extracts and compares files, checks
  the CLI's Test result, then creates, renames and deletes a folder. All operations passed with
  the packaged Blood binaries.
- The packaged universal `BloodZip.app` rendered six real UI states offscreen through Metal:
  local folder, archive view, Extract dialog, File menu, in-window context menu and Extract
  progress dialog. The arm64 and Rosetta x86-64 slices were both rendered. Additional Add,
  password, Options and About screenshots are included in [docs/screenshots](screenshots).
- A live `open dist/BloodZip.app --args <archive>` launch produced a 1120×720 window titled
  `BloodZip`, confirmed through native window enumeration. The automation host lacked macOS
  Screen Recording/Accessibility permission, so visual verification used the app's own headless
  Metal screenshots.
- A live 0.6.0 window check through the accessibility API exercised the new pointer paths:
  invoking the 大小 header twice changed its label to 大小 ▲/▼ and reordered files, Cmd-clicks
  selected multiple rows, Shift-click extended to all three, right-click opened the row context
  menu, the 详细信息 item opened the result dialog, double-click entered a subfolder, and the
  toolbar 解压 action produced the asynchronous 解压完成 dialog and loaded the extracted folder.
- macOS Finder Services: LaunchServices shows the provider with its service list; a native
  `NSPerformService` caller exercised Extract Here, Extract to Folder, Compress to 7z,
  Compress to ZIP, Open with BloodZip and the new 添加到压缩包… (BloodZip) action with real file
  URLs. All produced the expected files or GUI window. The OS service menu itself sits under
  Finder's system Services/Quick Actions area.
- Windows GUI: cross-build produced a PE32+ x86-64 console executable importing D3D12, DirectWrite,
  DComp, DXGI, USER32, GDI32 and IMM32. The context-menu PowerShell scripts are included but were
  not executed on this macOS host. Windows classic verbs are single-selection and appear under
  "Show more options" on Windows 11.
- Linux: the GitHub Actions job installs the Wayland/XCB/xkbcommon/FreeType/HarfBuzz/Fontconfig
  headers and wgpu-native v29, builds the GUI, runs its operation selftest and renders the main
  view offscreen through wgpu-native Vulkan + Mesa lavapipe (2240×1440 PNG); the local macOS
  cross-build still produces only a headless-only Linux GUI and therefore does not package it.
  The shared POSIX context helper passed extract-here, extract-to-folder, compress-to-7z and
  compress-to-zip tests using the BloodZip CLI. Linux file-manager menus were not loaded in a
  desktop session.

## 7z writer details

- Signature: `37 7A BC AF 27 1C`, version 0.4, CRC32-protected start header.
- Next header: plain `kHeader` by default. With `--encrypt-header` / `-mhe=on` (GUI: encrypted
  filenames checkbox), the writer emits `kEncodedHeader` describing an AES-256-encrypted header
  stream with a fresh 16-byte salt/IV; the start header's offset covers both packed regions.
- Main streams: one folder, one packed stream, Copy or LZMA2.
- With a password, the folder's coder chain is AES-256-CBC → LZMA2 (or AES-256-CBC → Copy for
  `-mx=0`), with 16-byte random salt/IV, cycles power 19, and 7-Zip KDF pack-size/padding rules.
- Multi-volume output (for every format) is produced by splitting the finished archive bytes;
  it does not change the container or its header.
- Files: all non-empty regular files are concatenated into one solid folder; each gets a
  substream size and CRC32. Empty files/directories use EmptyStream plus optional
  EmptyFile.
- Names are NUL-terminated UTF-16LE; all files get WinAttributes (`0x10` directory,
  `0x20` archive), and mtimes are stored when at least one input has a positive time.

## 7z reader details

- Verifies magic/version, start-header CRC32, next-header CRC32, pack bounds, folder and
  substream sizes, all defined digest CRCs, and final file mapping counts.
- Accepts LZMA1 header streams without an end marker by decoding to the known folder
  output size.
- Decodes linear folders whose coders each have one input and one output (Copy, LZMA1,
  LZMA2, Deflate, Delta, eight simple BCJ filters, 7zAES AES-256-CBC) and rejects complex/multi-input
  folders, unknown codecs, external name/time streams, anti-items, and symlink/reparse
  attributes.
- Encrypted packed streams and encoded headers both use the supplied password. Password-required
  and wrong-password conditions are reported distinctly; password-integrity failure is detected
  by the following decoder or CRC check.

## Reproducing the comparisons

```sh
./scripts/test.sh dist/bloodzip-macos-arm64
/path/to/7zz t /tmp/some.7z
```

The fixed test inputs and expected checks are in [scripts/test.sh](../scripts/test.sh).
Reference downloads and their hashes are listed in [build.md](build.md).
