#!/bin/sh
# Install Zig 0.17.1 for Linux x86-64 (used by blood-zig to link Windows targets).
set -eu

VERSION=0.17.1
ASSET="zig-x86_64-linux-${VERSION}.tar.xz"
SHA=3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a
URL="https://ziglang.org/download/${VERSION}/${ASSET}"

[ "$(uname -s)-$(uname -m)" = "Linux-x86_64" ] || {
  echo "install-zig.sh: this helper expects Linux x86-64" >&2
  exit 1
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

base=${RUNNER_TEMP:-"${TMPDIR:-/tmp}"}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/zig-install.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
echo "Downloading $URL"
curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors "$URL" -o "$tmp/$ASSET"
got=$(sha256_of "$tmp/$ASSET")
if [ "$got" != "$SHA" ]; then
  echo "install-zig.sh: SHA-256 mismatch for Zig" >&2
  echo "expected $SHA" >&2
  echo "got      $got" >&2
  exit 1
fi

rm -rf "$base/zig-$VERSION"
mkdir -p "$base/zig-$VERSION"
tar -xJf "$tmp/$ASSET" -C "$base/zig-$VERSION" --strip-components=1
[ -x "$base/zig-$VERSION/zig" ] || { echo "install-zig.sh: Zig binary missing" >&2; exit 1; }
"$base/zig-$VERSION/zig" version
if [ -n "${GITHUB_PATH:-}" ]; then
  printf '%s\n' "$base/zig-$VERSION" >> "$GITHUB_PATH"
fi
