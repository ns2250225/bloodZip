#!/bin/sh
# Build the pinned blood-zig linker adapter from source against the installed Blood and Zig.
set -eu

REPO=https://github.com/blazee5/blood-zig.git
COMMIT=ebc1aa58379458cc7ea5bb49eac1c184dd539431
prefix=${BLOOD_ZIG_PREFIX:-"$HOME/.local/blood-zig"}
export PATH="$HOME/.blood/bin:$PATH"

cc=${BLOOD_NATIVE_CC:-}
if [ -z "$cc" ]; then
  for candidate in clang clang-19; do
    if command -v "$candidate" >/dev/null 2>&1; then cc=$candidate; break; fi
  done
fi
[ -n "$cc" ] || { echo "install-blood-zig.sh: no native clang found on PATH" >&2; exit 1; }
command -v zig >/dev/null 2>&1 || { echo "install-blood-zig.sh: zig not on PATH" >&2; exit 1; }
command -v blood >/dev/null 2>&1 || { echo "install-blood-zig.sh: blood not on PATH" >&2; exit 1; }

tmp=$(mktemp -d "${TMPDIR:-/tmp}/blood-zig.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
git clone --quiet "$REPO" "$tmp/src"
git -C "$tmp/src" checkout --quiet "$COMMIT"

mkdir -p "$prefix/bin"
(
  cd "$tmp/src"
  BLOOD_CC="$cc" blood build -o "$prefix/bin/blood-zig"
)

lib_dir=$(zig env | sed -nE 's/.*lib_dir"? *[:=] *"([^"]+)".*/\1/p')
[ -d "$lib_dir/libc/include" ] || {
  echo "install-blood-zig.sh: cannot find Zig libc headers in '$lib_dir'" >&2
  exit 1
}
if [ -e "$prefix/include" ] && [ ! -L "$prefix/include" ]; then
  rm -rf "$prefix/include"
fi
ln -sfn "$lib_dir" "$prefix/include"
"$prefix/bin/blood-zig" --help | head -n 2
if [ -n "${GITHUB_PATH:-}" ]; then
  printf '%s\n' "$prefix/bin" >> "$GITHUB_PATH"
fi
