# Vendored Blood packages

The `tar` directory is an unmodified source subset of the
[anomalyco/blood](https://github.com/anomalyco/blood) repository, fetched from its
`dev` branch when this project was created. The observed `dev` HEAD was
`0a6ad41685f01c20a4543c9a595fdf0ed2c957b5`. Test files and test fixtures were
omitted; each package's `README.md`, `package.blood`, and runtime `.blood` sources
are present.

The `zip` and `xz` directories are subsets from the same revision with the local optimizations
documented below.

Local optimization in the `xz` package: `xz/lzma2.blood` adds
`lzma2_segments`, `lzma2_decode_segment` and the public
`decode_lzma2_raw_segmented` helper. They recognise dictionary-reset boundaries in a raw
LZMA2 stream and decode the independent segments through Blood's task pool, concatenating
the results in order. Existing sequential codec functions and the XZ/LZMA encoder are
unchanged. The 7z writer in `bloodzip/app/sevenz.blood` uses the public
`xz.encode_lzma2_raw` entry point per independent segment and concatenates their streams.

Local optimization in the `zip` package: `zip/zip.blood` factors the existing ZIP entry decoder
into a private `zip_decode_fields` helper and adds the public `decode_payload(method, raw, size,
crc, options)` entry point. `Archive.bytes_at`/`bytes` now route through the same helper and keep
their validation and errors unchanged. The new entry point lets the BloodZip CLI decode independent
ZIP entries through the task pool without holding the whole `Archive` in each worker.

These packages are distributed under Blood's MIT license. They are pure Blood with
no C/FFI dependency. The project pins them as workspace-local `.Path` dependencies so
builds do not require a package-registry download.

## GUI packages

`blood-ui/` contains runtime files from the same `anomalyco/blood` tag `v0.0.30` for the
native UI stack and its dependencies:

- `ui` (including nested `app`, `desktop`, `authority`, `doc`, `handoff`, `render_plan`, `tokens`)
- `abi`, `color`, `gpu`, `motion`

The `ui` package includes the AppKit/Metal Objective-C host for macOS, Win32/D3D12/DirectWrite C
host for Windows, and Wayland/XCB/wgpu C host for Linux. Test sources, test fixtures and the
optional web/iOS/Android/terminal/examples UI subpackages were omitted. The UI manifest's
test-only `verify` dependency was removed because those tests are not vendored. The `ui`, `ui.app`
and `ui.desktop` local dependencies allow FFI because their host sources use the platform C APIs.

The GUI's `.Path` dependencies are not eligible for Blood's `allow_callbacks` manifest field;
the optional live-relayout callback grant is therefore not enabled in this local workspace copy.

Localization edit: `blood-ui/ui/mac/shell_mac.m` labels the host-installed standard macOS
application menu items in Simplified Chinese (hide/show, quit, edit, full screen, window and
close). Actions, selectors and key equivalents are unchanged. This is the only UI runtime
source edit beyond the following local API addition and the manifest pruning above.

UI API addition: `blood-ui/ui/ui.blood` adds public `Rect.left` and `Rect.top` accessors that
return `r.x` and `r.y`. They expose the existing leading/top edges alongside upstream
`Rect.right`/`Rect.bottom`, allowing BloodZip's context-menu code to anchor an overlay at the
pointer inside a row's event rect. Layout, hit testing and rendering behavior are unchanged.
