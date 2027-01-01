# Build and toolchain notes

## GitHub Actions (canonical release build)

`.github/workflows/release.yml` builds and publishes the three platform packages. It is the
authoritative build for release artifacts; the local cross-compilation notes below document how
this repository was originally developed on an Apple silicon Mac.

| Job | Runner | Toolchain and result |
|---|---|---|
| `macos` | `macos-15` (Apple Silicon) | Downloads Blood 0.0.30, installs Homebrew LLVM, runs `scripts/build-macos.sh` and `scripts/build-macos-services.sh`, tests the CLI/GUI and uploads the two universal app zips. |
| `linux` | `ubuntu-24.04` | Installs Clang 19, lld 19 and the Wayland/XCB/xkbcommon/FreeType/HarfBuzz/Fontconfig/Vulkan headers, downloads Blood 0.0.30 and wgpu-native v29.0.1.1, then natively builds the GUI and CLI, runs the selftest, produces an offscreen Vulkan render and packages `BloodZip-linux-x64.tar.gz`. |
| `windows` | `ubuntu-24.04` | Installs Blood 0.0.30, Zig 0.17.1 and the pinned blood-zig adapter, cross-compiles Windows x64 CLI and GUI, validates the PE headers and packages `BloodZip-windows-x64.zip`. |
| `release` | `ubuntu-24.04` | Waits for all three builds, writes `SHA256SUMS` and publishes a versioned Release for `v*` tags or updates the rolling `continuous` pre-release for pushes to `main`. |

The installation helpers are under [`scripts/ci/`](../scripts/ci):

- `install-blood.sh` downloads the pinned Blood archive (macOS arm64 or Linux x86-64) and verifies
  its hard-coded SHA-256 before extraction.
- `install-wgpu-native.sh` downloads wgpu-native v29.0.1.1, verifies its SHA-256 and writes the
  `wgpu-clang` wrapper required by Blood's Linux UI host. The wrapper adds `-Wl,-rpath,'$ORIGIN/lib'`
  so the packaged GUI finds the bundled `lib/libwgpu_native.so`.
- `install-zig.sh` downloads and verifies Zig 0.17.1.
- `install-blood-zig.sh` builds the MIT-licensed
  [blood-zig](https://github.com/blazee5/blood-zig) adapter at commit
  `ebc1aa58379458cc7ea5bb49eac1c184dd539431` against Blood and Zig.

No credential or repository secret is required. The release job uses the workflow's built-in
`GITHUB_TOKEN` with `contents: write`. Pull requests build and test but never publish.

## Installed local toolchain

This machine is macOS 26.1 on Apple silicon. The following were installed for this project:

| Component | Version / revision | Location |
|---|---|---|
| Blood | `0.0.30` (`#76630ce8`, macOS arm64 official release) | `~/.blood/bin/blood` → `~/.blood/toolchains/v0.0.30` |
| Blood package archive | `blood-0.0.30-macos-arm64.tar.gz`, SHA-256 `302e8fa1c7cdf15822870f8c4577eb7fd1f4796f06beedba6f545f2ac55007ed` | `vendor/blood-release/` |
| C compiler | Homebrew Clang `22.1.8` | `/opt/homebrew/opt/llvm/bin/clang` |
| Zig | `0.17.1`, SHA-256 `75f1bc7a1e9852f17ec9a0c1895f767c4ec56d46bc8a834920eece1d0359dd8d` | `~/.local/toolchains/zig-0.17.1` |
| blood-zig adapter | commit `ebc1aa58379458cc7ea5bb49eac1c184dd539431` | `~/.local/blood-zig/bin/blood-zig` |
| Blood UI dependencies | official `v0.0.30` tag, 256 runtime files vendored | `bloodzip/vendor/blood-ui/` |

Blood's own `blood doctor` verb does not exist in v0.0.30; `blood --version` and real builds were
used instead. Apple Clang 16 is below Blood's arm64 floor and is deliberately not used; `BLOOD_CC`
selects Homebrew Clang 22.

The 130 MB Blood release package was fetched in eight verified HTTP range parts, reassembled,
checked against the release's official `SHA256SUMS.txt`, then installed with the official
installer:

```sh
sh tools/install/install.sh --version 0.0.30 \
  --archive vendor/blood-release/blood-0.0.30-macos-arm64.tar.gz \
  --checksums vendor/blood-release/SHA256SUMS.txt
```

## Vendored UI packages

The GUI uses Blood's own UI stack at the `v0.0.30` tag: `ui`, `ui.app`, `ui.desktop`, `ui.tokens` and
their `abi`, `color`, `gpu`, `motion`, `ui.authority`, `ui.doc`, `ui.handoff`, `ui.render_plan`
dependencies. They are copied into `bloodzip/vendor/blood-ui/` and listed in the workspace. Test
sources/fixtures are omitted; the UI manifest's test-only `verify` dependency was removed because
those tests are not vendored. The GUI manifest uses `.Path` dependencies with `allow_ffi: true`.
Blood only accepts `allow_callbacks` on `.Blood`/`.Git` dependencies, so the optional live-relayout
callback grant is not enabled for this local workspace copy.

On macOS the UI builds AppKit/Metal Objective-C sources that ship in that package. No external
Homebrew GPU library is required. The Windows builder produces D3D12/DirectWrite/DComp imports.
The Linux target needs Wayland, XCB, xkbcommon, FreeType, HarfBuzz, Fontconfig and wgpu-native
development files at build time; they are not present on this macOS cross host. The GitHub Actions
Linux job installs them and builds the real GUI.

## Native macOS build

```sh
export PATH="$HOME/.blood/bin:$PATH"
export BLOOD_CC=/opt/homebrew/opt/llvm/bin/clang
./scripts/build-macos.sh
./scripts/build-macos-services.sh
```

`scripts/build-macos.sh` builds:

- `dist/bloodzip-macos-arm64` and `dist/bloodzip-macos-x64` (CLI),
- `dist/bloodzip-gui-macos-arm64` and `dist/bloodzip-gui-macos-x64` (GUI),
- `dist/BloodZip.app`, a universal AppKit app with both the GUI and CLI inside `Contents/MacOS`.

It finishes by invoking `scripts/package-macos-app.sh`, which lipo-merges both architectures,
writes `Info.plist`, copies the license/readme, and ad-hoc signs the bundle. Both CLI slices passed
the 67-check suite; both GUI slices produced headless Metal renders (x86-64 through Rosetta 2).

`scripts/build-macos-services.sh` compiles `integrations/macos/BloodZipServices.m` as a universal
Objective-C helper, embeds universal BloodZip CLI and GUI binaries, writes `Info.plist` with six
`NSServices` declarations, and ad-hoc signs `dist/BloodZipServices.app`.

## Tests

```sh
./scripts/test.sh dist/bloodzip-macos-arm64
./scripts/test-gui.sh
./scripts/verify-artifacts.sh
```

- `test.sh` runs 67 CLI/end-to-end checks (7z/ZIP/TAR/XZ/gzip, official 7-Zip interop, AES-256
  encryption and encrypted headers, all-format split volumes, parallel ZIP/TAR/XZ/gzip paths,
  corruption, traversal and symlink safety; checks using the official oracle are skipped when it
  is unavailable). Set `BLOODZIP_7ZZ=/path/to/7zz` to choose the official oracle.
- `test-gui.sh` runs the GUI state-machine operation test (`BLOODZIP_GUI_SELFTEST=1`) and six
  offscreen Metal renders. The operation test creates 7z/ZIP/TAR/XZ/gzip archives, creates `.001`
  split volumes for all five formats, creates encrypted-header and data-only AES-256 7z archives,
  exercises the asynchronous create/test/extract progress and completion paths, sorts columns,
  toggles/ranges multi-selection, opens/closes the context menu, double-click-opens a folder, and
  exercises correct/wrong-password GUI flows, CRC checks, extraction byte comparisons and
  new folder/rename/delete.
- `verify-artifacts.sh` prints container formats and Linux/Windows imports; this is structural
  inspection, not a runtime test.

Blood-level checks:

```sh
cd bloodzip/app
BLOOD_CC=/opt/homebrew/opt/llvm/bin/clang blood check
BLOOD_CC=/opt/homebrew/opt/llvm/bin/clang blood test
```

To exercise macOS Services after installing them, a native `NSPerformService` caller was compiled
and run against the registered names. All six actions were verified on this Mac; see
[integrations.md](integrations.md).

## Cross-linking Linux and Windows from macOS

Blood v0.0.30 compiles Linux x86-64 and Windows x86-64 targets, but linking needs each target's
startup code and C library. This project uses the MIT-licensed
[blood-zig](https://github.com/blazee5/blood-zig) adapter pinned to
`ebc1aa58379458cc7ea5bb49eac1c184dd539431` and Zig 0.17.1 to supply those libraries. This local
path involves no Docker, Microsoft SDK or Visual Studio installation; the Windows CI job uses the
same adapter on Ubuntu.

```sh
export PATH="$HOME/.blood/bin:$HOME/.local/toolchains/zig-0.17.1:/opt/homebrew/opt/llvm/bin:$PATH"
# One-time adapter build:
cd ~/.local/src/blood-zig
env -u BLOOD_CC ./install.sh "$HOME/.local/blood-zig"
cd /Users/mac/Desktop/bloodZip
./scripts/build-cross.sh
./scripts/package-cross.sh
```

`scripts/build-cross.sh` sets `BLOOD_CPU=generic` and separate Blood caches per target. It builds:

```sh
BLOOD_CC="$HOME/.local/blood-zig/bin/blood-zig" blood build bloodzip.main \
  --target linux-x64 -o dist/bloodzip-linux-x64
BLOOD_CC="$HOME/.local/blood-zig/bin/blood-zig" blood build bloodzip.main \
  --target windows-x64 -o dist/bloodzip-windows-x64.exe
BLOOD_CC="$HOME/.local/blood-zig/bin/blood-zig" blood build bloodzipgui.main \
  --target windows-x64 -o dist/bloodzip-gui-windows-x64.exe
```

The Windows GUI cross-build succeeds and imports `d3d12.dll`, `dwrite.dll`, `dcomp.dll`, `dxgi.dll`,
`USER32.dll`, `GDI32.dll`, `IMM32.dll` and the common runtime libraries. It uses Blood's console PE
subsystem and has not been launched on Windows from this host. The Windows package uses the
MinGW-w64/UCRT runtime (blood-zig translates the Windows target to `x86_64-windows-gnu`), not
Microsoft's MSVC linker.

`scripts/package-cross.sh` creates:

- `dist/BloodZip-windows-x64.zip` with `bloodzip.exe`, `bloodzip-gui.exe`, the context-menu
  PowerShell helper/installer/uninstaller and a README.
- `dist/BloodZip-linux-x64.tar.gz` with the Linux CLI and Nautilus/Dolphin/Nemo context helpers.

Linux GUI limitation of the local cross-build: Blood's Linux UI C sources compile to a
headless-only binary when the Wayland/XCB/xkbcommon/wgpu headers are absent. Such a binary is not
a usable GUI and is therefore not packaged by `scripts/package-cross.sh`. A real Linux GUI needs
Clang 19+, Wayland/XCB/xkbcommon, FreeType, HarfBuzz, Fontconfig, wgpu-native v29 and a
Vulkan-capable driver. The GitHub Actions `linux` job has all of these and builds/packages the
real GUI; the source itself is platform-neutral Blood.

Large downloaded archives (`vendor/blood-release/`, `vendor/7z2607-*.tar.xz`), `dist/` and `logs/`
are ignored by git; the checksum manifest for the local Blood download is retained. CI downloads
its inputs from the pinned URLs and verifies them itself.

## macOS right-click installation

```sh
./integrations/macos/install.sh
./integrations/macos/uninstall.sh
```

The installer copies both universal apps to `~/Applications`, runs LaunchServices registration,
and launches the accessory Services app once. Finder exposes the actions under **Services/Quick
Actions**, because third-party top-level Finder context menus require a signed Finder extension.
No administrator privileges are needed.

## Reference sources

- 7-Zip 26.07 source: `7z2607-src.tar.xz`, SHA-256
  `f1ed25ecc098873afa6de38ebc19c796920f43b28521cd93019a4141da9bebe7`, in `vendor/7zip-src`.
- Official 7-Zip 26.07 macOS arm64 `7zz`, test oracle only, in `vendor/7zip-bin`.
- Official pure-Blood `xz`, `zip`, `tar` and UI packages from `anomalyco/blood` `v0.0.30`.
  The archive-codec package provenance is in `bloodzip/vendor/PROVENANCE.md`; see
  [integrations.md](integrations.md) for the native shell helper sources.
