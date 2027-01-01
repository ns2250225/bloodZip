#!/bin/sh
# Structural verification of the four release executables (no target-OS runtime required).
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DIST="$ROOT/dist"
READOBJ=${LLVM_READOBJ:-/opt/homebrew/opt/llvm/bin/llvm-readobj}
[ -x "$READOBJ" ] || READOBJ=$(command -v llvm-readobj 2>/dev/null || true)
OBJDUMP=${LLVM_OBJDUMP:-/opt/homebrew/opt/llvm/bin/llvm-objdump}
[ -x "$OBJDUMP" ] || OBJDUMP=$(command -v llvm-objdump 2>/dev/null || true)

check_type() {
  file=$1
  pattern=$2
  file -b "$DIST/$file" | grep -q "$pattern" || {
    echo "verify-artifacts.sh: unexpected type for $file" >&2
    file "$DIST/$file" >&2
    exit 1
  }
  printf 'ok - %s is a %s\n' "$file" "$pattern"
}

check_type bloodzip-macos-arm64 'Mach-O 64-bit executable arm64'
check_type bloodzip-macos-x64 'Mach-O 64-bit executable x86_64'
check_type bloodzip-linux-x64 'ELF 64-bit LSB executable, x86-64'
check_type bloodzip-windows-x64.exe 'PE32+ executable (console) x86-64'
check_type bloodzip-gui-macos-arm64 'Mach-O 64-bit executable arm64'
check_type bloodzip-gui-macos-x64 'Mach-O 64-bit executable x86_64'
check_type bloodzip-gui-windows-x64.exe 'PE32+ executable (console) x86-64'

if [ -n "$READOBJ" ]; then
  echo
  echo "Linux ELF interpreter and needed libraries:"
  if [ -n "$OBJDUMP" ]; then
    "$OBJDUMP" -p "$DIST/bloodzip-linux-x64" | grep -E 'INTERP|NEEDED' || true
  else
    echo "llvm-objdump not available; skipped"
  fi
  echo
  echo "Windows PE machine, subsystem and imports:"
  "$READOBJ" --file-headers --coff-imports "$DIST/bloodzip-windows-x64.exe" |
    grep -E 'Format:|Arch:|Machine:|Subsystem:|Name: ' | sort -u || true
fi

echo
echo "Note: structural checks do not replace running the Linux and Windows binaries on their target systems."
