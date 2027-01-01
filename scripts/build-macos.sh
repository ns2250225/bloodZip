#!/bin/sh
# Build the native macOS arm64 release of BloodZip.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export PATH="$HOME/.blood/bin:$PATH"

if [ -z "${BLOOD_CC:-}" ]; then
  for candidate in \
    /opt/homebrew/opt/llvm/bin/clang \
    /usr/local/opt/llvm/bin/clang
  do
    if [ -x "$candidate" ]; then
      BLOOD_CC=$candidate
      break
    fi
  done
fi
[ -n "${BLOOD_CC:-}" ] && [ -x "$BLOOD_CC" ] || {
  echo "build-macos.sh: set BLOOD_CC to upstream Clang 18+ (Apple Clang 17+ also works)" >&2
  exit 1
}
export BLOOD_CC

mkdir -p "$ROOT/dist"
OUT="$ROOT/dist/bloodzip-macos-arm64"
OUT_X64="$ROOT/dist/bloodzip-macos-x64"
GUI_ARM="$ROOT/dist/bloodzip-gui-macos-arm64"
GUI_X64="$ROOT/dist/bloodzip-gui-macos-x64"
(
  cd "$ROOT/bloodzip/app"
  blood build bloodzip.main -o "$OUT"
  blood build bloodzip.main --target macos-x64 -o "$OUT_X64"
  cd "$ROOT/bloodzip"
  blood build bloodzipgui.main -o "$GUI_ARM"
  blood build bloodzipgui.main --target macos-x64 -o "$GUI_X64"
)
printf 'Built %s, %s, %s and %s\n' "$OUT" "$OUT_X64" "$GUI_ARM" "$GUI_X64"
"$ROOT/scripts/package-macos-app.sh"
