# Vendored Blood packages

The `xz`, `zip`, and `tar` directories are unmodified source subsets of the
[anomalyco/blood](https://github.com/anomalyco/blood) repository, fetched from its
`dev` branch when this project was created. The observed `dev` HEAD was
`0a6ad41685f01c20a4543c9a595fdf0ed2c957b5`. Test files and test fixtures were
omitted; each package's `README.md`, `package.blood`, and runtime `.blood` sources
are present.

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
source edit beyond the manifest pruning above.
