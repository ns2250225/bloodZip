# Third-party components

The root [LICENSE](LICENSE) covers BloodZip's original Blood and documentation files. The
following components retain their own licenses and are not relicensed by the root MIT
license.

| Component | Where | License / notes |
|---|---|---|
| Blood compiler, standard library, and official `xz`, `zip`, `tar` and UI packages | `~/.blood`, `bloodzip/vendor/`, `vendor/blood-release/` | MIT for the Blood project; see the upstream [repository](https://github.com/anomalyco/blood) and `LICENSE` in the distribution. The UI package includes its native platform host sources. The vendored `xz/lzma2.blood` has a local parallel segmented-decode addition and `zip/zip.blood` adds a public payload-decode helper for parallel entries; both are documented in `bloodzip/vendor/PROVENANCE.md`. |
| blood-zig adapter | `~/.local/src/blood-zig`, `~/.local/blood-zig` | MIT; commit `ebc1aa58379458cc7ea5bb49eac1c184dd539431`. |
| Zig | `~/.local/toolchains/zig-0.17.1` | MIT; official 0.17.1 distribution. |
| 7-Zip 26.07 source code | `vendor/7zip-src/` | Predominantly GNU LGPL 2.1+, with the unRAR restriction on some RAR files and BSD/public-domain files as stated there. Read `vendor/7zip-src/DOC/License.txt`. Downloaded as reference material; BloodZip neither links nor compiles this C++ tree. |
| Official 7-Zip 26.07 macOS binary `7zz` | `vendor/7zip-bin/` | Same upstream license terms as 7-Zip; read `vendor/7zip-bin/License.txt`. Used only as an interoperability test oracle; it is not embedded in or invoked by BloodZip executables. |
| Homebrew LLVM / Clang 22.1.8 | `/opt/homebrew/opt/llvm` | Apache-2.0 with LLVM exceptions; used as the host C compiler driver for Blood's generated code. |

No 7-Zip C++ code, `7zz` binary, or external compression library is linked into the
BloodZip application binaries. The native 7z implementation is Blood source.

The BloodZip GUI's state, layout, menus and dialogs are Blood source in `bloodzip/gui`. The
macOS Services provider (`integrations/macos/BloodZipServices.m`) and the Windows/Linux shell
helpers are original BloodZip integration adapters covered by the root MIT license; they relay
actions to the bundled BloodZip CLI or GUI.
