# Architecture

The archive engine, CLI and GUI logic are Blood source. The CLI and 7z container codec have
no C/FFI of their own; the GUI depends on Blood's native UI package (which compiles its own
platform host sources), and the macOS Finder Services integration includes a small
Objective-C pasteboard/menu helper.

```text
bloodzip/app/main.blood      CLI, argument parsing, recursive input walk, safe extraction,
                             ZIP/TAR/XZ/gzip adapters, unified list/test/extract
bloodzip/app/sevenz.blood    7z container writer and reader, CRC checks, filename codec
bloodzip/gui/main.blood      Blood GUI: menus, toolbar, address bar, file/archive views,
                             dialogs, operations and keyboard shortcuts
bloodzip/gui/selftest.blood  GUI operation-level regression harness
bloodzip/vendor/xz/          pure-Blood XZ, raw LZMA1/LZMA2, segmented parallel decode,
                             range/range-coder state
bloodzip/vendor/zip/         pure-Blood ZIP/ZIP64 reader and deterministic writer
bloodzip/vendor/tar/         pure-Blood streaming USTAR/PAX/GNU tar reader and writer
bloodzip/vendor/blood-ui/    official Blood UI toolkit and its UI/GPU support packages
integrations/macos/          native Finder Services provider (Objective-C) and installer
integrations/windows/        PowerShell Explorer context-menu installer/helper
integrations/linux/          Nautilus/Dolphin/Nemo context-menu helper and installers
```

`bloodzip/workspace.blood` groups the app, GUI and local packages. All dependencies are
workspace-local `.Path`/member references, so checking and building the GUI do not fetch
packages from a registry. The UI packages were copied from the Blood `v0.0.30` tag.

## 7-Zip source mapping

The complete 7-Zip 26.07 C++ tree (869 `.cpp`/`.h` files, 291,347 lines under `CPP/`) is
present under `vendor/7zip-src` as the reference implementation. BloodZip is a clean-room,
behavior-driven reimplementation of selected core behavior; it is not a line-by-line
translation of that tree.

| 7-Zip area | Reference files | BloodZip counterpart |
|---|---|---|
| Signature/start header, varints, digests, archived properties | `DOC/7zFormat.txt`, `Archive/7z/7zHeader.h`, `7zIn.cpp` | `sevenz.write_varint`, `sevenz.varint_at`, `sevenz.read_digests`, `sevenz.from_bytes` |
| Pack/Unpack/SubStreams/FilesInfo | `Archive/7z/7zIn.cpp`, `7zOut.cpp` | `sevenz.read_streams`, `sevenz.read_files`, `sevenz.create` |
| 7z folder decoding | `Archive/7z/7zDecode.cpp` | `sevenz.decode_blob`, `sevenz.decode_streams` |
| LZMA/LZMA2 codecs | `C/LzmaDec.c`, `C/Lzma2Dec.c`, `C/LzmaEnc.c` | Blood `pkg/xz` raw LZMA1/LZMA2 and multithreaded segment helpers (`xz.encode_lzma2_raw`, `xz.decode_lzma2_raw_segmented`) |
| Deflate codec | `C/DeflateDec.c` | `std.compress.deflate.inflate_raw` |
| ZIP / TAR adapters | `Archive/Zip`, `Archive/Tar` | Blood `pkg/zip`, `pkg/tar` |
| XZ / gzip streams | external XZ/gzip formats | Blood `pkg/xz` and `std.compress.gzip` |
| Console UI | `UI/Console/Main.cpp` | `bloodzip/app/main.blood` (smaller command surface) |
| File manager GUI | original 7-Zip Win32 `7zFM` (not part of the downloaded source tree) | `bloodzip/gui/main.blood`, a Blood UI reimplementation of the main file-manager layout and common operations |

## 7z write path

`sevenz.create(sources, level)`:

1. Validates names and rejects duplicate entries.
2. Concatenates all non-empty regular files in entry order into one solid buffer. Empty
   files and directories carry no substream.
3. For level 1–9, splits the solid buffer into up to one segment per task-pool worker
   (minimum 1 MiB per segment when the input is large enough), encodes each segment with
   raw LZMA2 using the Blood `xz` preset in parallel through `std.tasks.par_map`, and
   concatenates the segments into one LZMA2 stream. Each segment starts with a dictionary
   reset; intermediate LZMA2 end markers are stripped and a single final end marker is kept.
   Level 0, or an all-empty input, uses Copy (method `00`).
4. Builds a plain `kHeader` with one folder, one packed stream, per-file substream sizes,
   all-defined CRC32s, UTF-16LE NUL-terminated names, optional FILETIME mtimes, and
   WinAttributes.
5. Writes the 32-byte signature, packed data, plain header, start-header CRC32 and
   next-header CRC32.

Writing a plain header is legal 7z and keeps the writer simple. It avoids any dependency
on the 7z LZMA1 header coder when creating archives. 7-Zip 26.07 accepts these archives;
it displays `Solid = +` and the expected per-file CRC values. Parallel segments trade some
cross-segment match opportunities for throughput, so a default multithreaded archive can be
slightly larger than the same input compressed with one thread (or by 7-Zip).

## 7z read path

`sevenz.from_bytes(data)`:

1. Bounds-checks the archive, validates magic/version, start-header CRC32, next-header
   bounds and next-header CRC32.
2. Parses a plain `kHeader`, or decodes a `kEncodedHeader` first. Encoded headers observed
   from 7-Zip 26.07 contain one raw LZMA1 folder with no end-of-stream marker; decoding is
   bounded to the folder's declared unpack size and accepts that form.
3. Parses PackInfo sizes/optional CRCs, Folder coder descriptors, CoderUnpackSizes,
   optional folder CRCs, optional SubStreamsInfo counts/sizes/CRCs, and FilesInfo
   properties. Unsupported or out-of-bounds metadata fails closed.
4. Supports linear folders of one-input/one-output coders: Copy, LZMA1, LZMA2, Deflate,
   x86/ARM/ARMThumb/ARM64/PPC/IA64/SPARC/RISC-V BCJ, and Delta filters applied in reverse
   after the decompressor. Every stage's output is bounded and must match its declared
   coder output size. The final folder output must match substream sizes and is checked
   against all defined folder, packed-stream and substream CRCs before members become
   available.
5. For LZMA2 folders, scans chunk headers for dictionary-reset boundaries. When more than
   one independent segment exists, the segments are decoded in parallel with
   `std.tasks.par_map` and concatenated in stream order; single-segment streams use the
   ordinary sequential decoder. Both paths verify decoded lengths.
6. Maps non-empty stream-bearing files to flattened substreams in file order. Empty-file
   and directory bitsets are indexed separately exactly as the format specifies.

## CLI path

- `a` recursively walks inputs with `std.sys.Fs.lstat`/`list`, capturing file bytes,
  modification times and explicit directories. Symlinks and special files are refused.
- `l`, `t`, and `x`/`e` normalize every backend into decoded entries plus CRC metadata.
  `t` therefore performs full decompression and integrity verification; `l` does too,
  which is slower than a metadata-only listing but gives one strict validation path.
- Extraction canonicalizes separators, strips trailing slashes, rejects absolute paths,
  drive prefixes, `.`/`..`, empty segments and backslash-normalized traversal, then writes
  through `std.sys.Fs.write_atomic`. Existing files require `-y`; a file never replaces a
  directory.

## GUI path

- `bloodzip/gui/main.blood` keeps a `State` value: current mode (local folder or archive),
  location, rows, selection, dialog state, options and pending delete/rename context.
- Local browsers list directories through `std.sys.Fs`; archive browsers call the BloodZip CLI's
  `l --json` command and feed the machine-readable member list into a virtual-folder view.
- Add/Extract/Test run the sibling BloodZip CLI with argv arrays (no shell). The GUI never calls
  7-Zip. Its own selftest drives the same state-machine operations and checks created/extracted
  bytes and folder lifecycle.
- The main window is a Blood `ui` scene with a menu bar, toolbar, address field and a scrolling
  file list. Dropdown menus and modal dialogs are overlay stacks; native FFI belongs to Blood's
  UI package, not to this application.
- macOS `BloodZipServices.app` reads selected file URLs from an `NSPasteboard` and runs the bundled
  universal BloodZip CLI or GUI. Windows/Linux context helpers do the equivalent through
  PowerShell and POSIX shell. These OS adapters do not implement archive logic themselves.

## Limits and trust boundary

- The whole archive and all decoded members are held in memory. The reader caps archive
  input at 1 GiB, entries at 100,000, 7z decoded output at roughly 4 GiB, and compressed
  dictionaries at 1.5 GiB. ZIP uses a 1 GiB budget and TAR is bounded by the tar package's
  index and per-entry limits. These are not streaming implementations.
- The 7z reader deliberately rejects encrypted folders, symlink/reparse attributes,
  multi-input/complex folders such as BCJ2, external FilesInfo streams, anti-items, and
  unknown codecs rather than mis-decoding them. Copy, LZMA1, LZMA2, Deflate, Delta and
  the eight simple BCJ filters are the supported 7z coders.
- Metadata beyond names and directories is not restored on extraction: permission bits,
  ownership, timestamps, and executable bits are not applied. Times are retained in the
  7z writer/reader model and shown through the API, but extraction uses default file modes.
- No original 7-Zip Win32 GUI clone with full feature parity, archive update
  inside an existing archive, encryption, recovery records, multi-volume sets,
  RAR/CAB/ISO/NSIS/UDF/WIM, or the four-input BCJ2 filter are implemented. The
  BloodZip GUI is documented in [gui.md](gui.md); shell integration is documented in
  [integrations.md](integrations.md).
