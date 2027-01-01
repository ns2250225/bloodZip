# Architecture

The archive engine, CLI and GUI logic are Blood source. The CLI and 7z container codec have
no C/FFI of their own; the GUI depends on Blood's native UI package (which compiles its own
platform host sources), and the macOS Finder Services integration includes a small
Objective-C pasteboard/menu helper.

```text
bloodzip/app/main.blood      CLI, argument parsing, recursive input walk, safe extraction,
                             ZIP/TAR/XZ/gzip adapters, unified list/test/extract, password and
                             split-volume handling
bloodzip/app/sevenz.blood    7z container writer and reader, CRC checks, filename codec,
                             AES coder chain for encrypted data/headers
bloodzip/app/aes7z.blood     pure-Blood AES-256-CBC and the 7z SHA-256 password KDF
bloodzip/gui/main.blood      Blood GUI: menus, toolbar, address bar, file/archive views,
                             dialogs, operations and keyboard shortcuts
bloodzip/gui/selftest.blood  GUI operation-level regression harness
bloodzip/vendor/xz/          pure-Blood XZ, raw LZMA1/LZMA2, segmented parallel decode,
                             range/range-coder state
bloodzip/vendor/zip/         pure-Blood ZIP/ZIP64 reader and deterministic writer (with a local
                             public payload-decode helper for parallel entry decoding)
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
| 7z AES encryption | `Crypto/7zAes.cpp`, `Crypto/MyAes.cpp` | `aes7z.blood` (AES-256-CBC, 7z KDF and property encoding) and the AES coder chain in `sevenz.blood` |
| Deflate codec | `C/DeflateDec.c` | `std.compress.deflate.inflate_raw` |
| ZIP / TAR adapters | `Archive/Zip`, `Archive/Tar` | Blood `pkg/zip`, `pkg/tar` |
| XZ / gzip streams | external XZ/gzip formats | Blood `pkg/xz` and `std.compress.gzip` |
| Console UI | `UI/Console/Main.cpp` | `bloodzip/app/main.blood` (smaller command surface) |
| File manager GUI | original 7-Zip Win32 `7zFM` (not part of the downloaded source tree) | `bloodzip/gui/main.blood`, a Blood UI reimplementation of the main file-manager layout and common operations |

## 7z write path

`sevenz.create(sources, level)` and `sevenz.create_encrypted(sources, level, password, salt, iv)`:

1. Validates names and rejects duplicate entries.
2. Concatenates all non-empty regular files in entry order into one solid buffer. Empty
   files and directories carry no substream.
3. For level 1–9, splits the solid buffer into up to one segment per task-pool worker
   (minimum 1 MiB per segment when the input is large enough), encodes each segment with
   raw LZMA2 using the Blood `xz` preset in parallel through `std.tasks.par_map`, and
   concatenates the segments into one LZMA2 stream. Each segment starts with a dictionary
   reset; intermediate LZMA2 end markers are stripped and a single final end marker is kept.
   Level 0, or an all-empty input, uses Copy (method `00`).
4. With a password, encodes the packed stream through the chain AES-256 → LZMA2 (or AES-256 → Copy
   at level 0). The AES coder uses the 7zAES id `06 F1 07 01`, 16-byte salt, 16-byte IV and
   cycles power 19; its properties encode those values. The AES coder is the packed input and the
   compression coder is bonded to feed into it.
5. Builds a plain `kHeader` with one folder, one packed stream, per-file substream sizes,
   all-defined CRC32s, UTF-16LE NUL-terminated names, optional FILETIME mtimes, and
   WinAttributes.
6. Writes the 32-byte signature, packed data, plain header, start-header CRC32 and
   next-header CRC32.

Writing a plain header is legal 7z and keeps the writer simple. It avoids any dependency
on the 7z LZMA1 header coder when creating archives. 7-Zip 26.07 accepts these archives;
it displays `Solid = +` and the expected per-file CRC values. Parallel segments trade some
cross-segment match opportunities for throughput, so a default multithreaded archive can be
slightly larger than the same input compressed with one thread (or by 7-Zip).

The CLI's `-vSIZE` option splits the completed archive byte stream into `name.001`, `name.002`,
... for every output format (for example `archive.zip.001` or `disk.img.tar.gz.001`) and does not
write the un-split base file. Each part is written with
`write_atomic`; overwriting with `-y` removes older numbered parts for that base name. The `.001`
reader concatenates consecutive parts in memory before the 7z parser runs. Passing any later
numbered part as the archive path resolves to the same base and starts at `.001`. Format inference
strips the numeric part and checks the base name against the normal archive extensions. Only 7z
output can be encrypted; split volumes are available for every format.

## Parallel paths for non-7z formats

All parallel work uses `std.tasks.par_map`, so the task pool width (all cores by default, or
`BLOOD_THREADS=N`) is shared with the 7z LZMA2 path. Result order is always input order.

- **ZIP**: `create_zip` compresses each entry independently (Stored copies or raw Deflate) on the
  task pool, then installs the resulting `zip.Entry` records in directory order with
  `zip.Archive.put_entry`. Reading consumes `zip.Archive.into_entries` and decodes independent
  entries in parallel through the added public `zip.decode_payload`, retaining the package's
  declared-size, inflation and CRC validation. Final serialization/central-directory assembly is
  sequential. Parallelizing entries does not change ZIP's independent-entry compression format.
- **TAR**: `create_tar` builds each complete header+data+padding entry buffer in parallel with a
  fresh `tar.Writer`, concatenates the buffers in source order and appends the end-of-archive
  blocks. The reader parses the uncompressed member stream sequentially, then computes per-member
  CRC32 values in parallel. Extraction writes remain sequential.
- **XZ**: for large inputs `encode_xz_parallel` plans up to one block per worker (1 MiB minimum
  block), encodes blocks in parallel with public `xz.encode_block`, and assembles a normal
  multi-block XZ stream with `xz.encode_stream_header` and `xz.encode_stream_trailer`. The
  decoder calls `xz.inspect`, converts each indexed block's exact compressed bytes into a
  one-block XZ stream and decodes those blocks in parallel with `xz.decompress`. If inspection,
  an unsupported check, single-block input or any wrapper step fails, it falls back to the
  ordinary sequential `xz.decompress`, so the fast path cannot change correctness.
- **gzip**: for large inputs `encode_gzip_parallel` compresses ordered chunks into independent
  standard gzip members in parallel and concatenates them. Gzip decoders (Blood's, GNU gzip,
  7-Zip) treat this as one logical stream. Gzip decompression remains sequential because gzip
  carries no block index from which parallel member boundaries can be discovered safely.

The envelope overhead and lost cross-block/cross-member history are the tradeoff for parallel
XZ/gzip throughput; ZIP's format already compresses entries independently. TAR has no compressed
payload, so parallel packing mainly overlaps header construction and CRC work.

## 7z read path

`sevenz.from_bytes(data)` and `sevenz.from_bytes_with_password(data, password)`:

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
   after the decompressor, as well as the 7zAES (`06 F1 07 01`) AES-256-CBC coder. The password is
   converted to UTF-16LE, and the 7z KDF hashes `salt || password || u64le(counter)` with SHA-256.
   Every stage's output is bounded and must match its declared
   coder output size. The final folder output must match substream sizes and is checked
   against all defined folder, packed-stream and substream CRCs before members become
   available.
5. For LZMA2 folders, scans chunk headers for dictionary-reset boundaries. When more than
   one independent segment exists, the segments are decoded in parallel with
   `std.tasks.par_map` and concatenated in stream order; single-segment streams use the
   ordinary sequential decoder. Both paths verify decoded lengths.
6. Encrypted headers (`kEncodedHeader`, including official `-mhe=on` archives) are decoded through
   the same folder/AES chain with the supplied password. Our writer creates this form when
   requested: the plain metadata header is AES-256 encrypted with its own fresh 16-byte salt/IV,
   wrapped in an `EncodedHeader` folder described by `AES + Copy` coders, appended after the data
   stream, and referenced by a later `NextHeaderOffset`. The metadata header's CRC is still
   validated after decryption, and the `StartHeaderCRC` covers the adjusted offsets/sizes.
7. Maps non-empty stream-bearing files to flattened substreams in file order. Empty-file
   and directory bitsets are indexed separately exactly as the format specifies.

Missing passwords fail with `PasswordRequired`. A wrong password that survives AES-CBC padding
checks but corrupts the following compressed/Copy stream is reported as `WrongPassword` with a
"wrong password or corrupted encrypted data" message at the CLI.

## CLI path

- `a` recursively walks inputs with `std.sys.Fs.lstat`/`list`, capturing file bytes,
  modification times and explicit directories. Symlinks and special files are refused.
- `-pPASSWORD`, `--password=PASSWORD` and the `BLOODZIP_PASSWORD` environment variable feed the
  password to create/list/test/extract (7z only). `--encrypt-header` and 7-Zip-compatible
  `-mhe=on` request an encrypted 7z header; `-mhe=off` keeps the plain-header default. `-vSIZE`
  (suffixes k/m/g, minimum 64 KiB) requests split output for any format. Non-7z formats reject
  password encryption and encrypted-header requests but accept volumes.
- Archive format inference and the GUI's archive-name check recognise any numbered part whose base
  is a supported archive (`.zip.001`, `.tar.gz.001`, `.xz.002`, ...). File-manager helpers pass the
  selected volume path to the same CLI, which resolves the first part; it is never necessary to
  rename or manually concatenate the volumes.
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
- Confirming Add, Extract or Test starts the CLI detached (stdout/stderr redirected to temporary
  files and an internal `--status-file=PATH` argument requested), stores no linear process handle
  in UI state, and returns to the event loop. `Cmds.after` polls the atomic status file every
  100 ms, animates a progress bar, then consumes the output files and shows the corresponding
  completion or failure result dialog. The hidden status option is implemented in `main()` so
  every CLI failure path still publishes `1`; success publishes `0`. Only one archive job is
  active at a time. New Folder, Rename, Delete, Refresh and archive listing remain synchronous.
- The Add dialog can set a split size for every format, a 7z password, and a checkbox for an
  encrypted 7z header (passes `--encrypt-header` only when 7z and a password are present). When the
  CLI reports that an archive needs a password, the GUI opens a password dialog and retries. Child
  processes receive the password via `BLOODZIP_PASSWORD` in their environment, not in argv.
  `--add-to-archive PATH...` starts the GUI with the selection already loaded in the Add dialog
  for the file-manager integration.
- Row input uses `View.on_input_masked` for the Down event: Cmd/Ctrl sends a toggle-selection
  message, Shift sends a range message, a double-click sends Open, and modified keys are consumed
  before the plain-click handler. The row message carries pointer coordinates from the event's
  node rect (with small local `Rect.left`/`Rect.top` accessors added to the vendored UI package),
  which positions the in-window context-menu overlay. Column headers send a sort column message;
  `sort_rows_now` applies a directory-first comparator and remaps selected flags by row name.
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
- The 7z reader rejects symlink/reparse attributes, unsupported encryption properties,
  multi-input/complex folders such as BCJ2, external FilesInfo streams, anti-items, and
  unknown codecs rather than mis-decoding them. Copy, LZMA1, LZMA2, Deflate, Delta and
  the eight simple BCJ filters plus the 7zAES AES-256-CBC decoder are the supported 7z coders.
- Metadata beyond names and directories is not restored on extraction: permission bits,
  ownership, timestamps, and executable bits are not applied. Times are retained in the
  7z writer/reader model and shown through the API, but extraction uses default file modes.
- No original 7-Zip Win32 GUI clone with full feature parity, archive update
  inside an existing archive, encrypted-header creation, recovery records,
  RAR/CAB/ISO/NSIS/UDF/WIM, or the four-input BCJ2 filter are implemented. The
  BloodZip GUI is documented in [gui.md](gui.md); shell integration is documented in
  [integrations.md](integrations.md).
- Encryption is deliberately limited to 7z; split volumes are available for all formats. AES-256-CBC
  encrypts the packed data stream only; the header stays plain, so names remain visible. There is
  no integrity MAC: failure is detected by decoding and CRC checks. The AES/KDF code is
  project-local pure Blood code validated with FIPS-197 vectors and official 7-Zip
  interoperability, not audited crypto. Parallel XZ/gzip output loses compression history across
  blocks/members, so high thread counts can enlarge archives; gzip decompression remains
  sequential.
