#!/bin/sh
# Cross-link Linux x86-64 and Windows x86-64 executables from macOS arm64 using blood-zig + Zig.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BLOOD=${BLOOD:-"$HOME/.blood/bin/blood"}
ZIG_HOME=${ZIG_HOME:-"$HOME/.local/toolchains/zig-0.17.1"}
ADAPTER=${BLOOD_ZIG:-"$HOME/.local/blood-zig/bin/blood-zig"}
CLANG_DIR=${CLANG_DIR:-/opt/homebrew/opt/llvm/bin}

[ -x "$BLOOD" ] || { echo "build-cross.sh: Blood not found at $BLOOD" >&2; exit 1; }
[ -x "$ZIG_HOME/zig" ] || { echo "build-cross.sh: Zig not found at $ZIG_HOME/zig" >&2; exit 1; }
[ -x "$ADAPTER" ] || { echo "build-cross.sh: blood-zig not found at $ADAPTER" >&2; exit 1; }

export PATH="$ZIG_HOME:$CLANG_DIR:$PATH"
export BLOOD_CPU=generic
mkdir -p "$ROOT/dist"

(
  cd "$ROOT/bloodzip/app"
  BLOOD_CC="$ADAPTER" BLOOD_CACHE_DIR="${BLOOD_CACHE_DIR:-$HOME/.cache/blood-cross-linux}" \
    "$BLOOD" build bloodzip.main --target linux-x64 -o "$ROOT/dist/bloodzip-linux-x64"
  BLOOD_CC="$ADAPTER" BLOOD_CACHE_DIR="${BLOOD_CACHE_DIR:-$HOME/.cache/blood-cross-windows}" \
    "$BLOOD" build bloodzip.main --target windows-x64 -o "$ROOT/dist/bloodzip-windows-x64.exe"
  BLOOD_CC="$ADAPTER" BLOOD_CACHE_DIR="${BLOOD_CACHE_DIR:-$HOME/.cache/blood-cross-windows}" \
    "$BLOOD" build bloodzipgui.main --target windows-x64 -o "$ROOT/dist/bloodzip-gui-windows-x64.exe"
)
printf 'Built %s, %s and %s\n' "$ROOT/dist/bloodzip-linux-x64" "$ROOT/dist/bloodzip-windows-x64.exe" "$ROOT/dist/bloodzip-gui-windows-x64.exe"
