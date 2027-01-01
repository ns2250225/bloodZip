#!/bin/sh
# Install wgpu-native v29 and write the Clang wrapper required by Blood's Linux UI host.
set -eu

[ "$(uname -s)-$(uname -m)" = "Linux-x86_64" ] || {
  echo "install-wgpu-native.sh: this helper expects Linux x86-64" >&2
  exit 1
}

VERSION=29.0.1.1
ASSET=wgpu-linux-x86_64-release.zip
SHA=95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a
URL="https://github.com/gfx-rs/wgpu-native/releases/download/v${VERSION}/${ASSET}"
prefix=${WGPU_NATIVE_PREFIX:-"$HOME/.local/wgpu-native"}
clang=${CLANG:-clang-19}
command -v "$clang" >/dev/null 2>&1 || {
  echo "install-wgpu-native.sh: $clang not found on PATH" >&2
  exit 1
}
command -v unzip >/dev/null 2>&1 || { echo "install-wgpu-native.sh: unzip not found" >&2; exit 1; }

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

tmp=$(mktemp -d "${TMPDIR:-/tmp}/wgpu-install.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
echo "Downloading $URL"
curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors "$URL" -o "$tmp/$ASSET"
got=$(sha256_of "$tmp/$ASSET")
if [ "$got" != "$SHA" ]; then
  echo "install-wgpu-native.sh: SHA-256 mismatch for wgpu-native" >&2
  echo "expected $SHA" >&2
  echo "got      $got" >&2
  exit 1
fi

rm -rf "$prefix"
mkdir -p "$prefix"
unzip -q "$tmp/$ASSET" -d "$prefix"
test -f "$prefix/include/webgpu/webgpu.h"
test -f "$prefix/include/webgpu/wgpu.h"
test -f "$prefix/lib/libwgpu_native.so"

mkdir -p "$prefix/bin"
cat > "$prefix/bin/wgpu-clang" <<EOF
#!/bin/sh
exec $clang -DUI_LINUX_HAS_WGPU=1 -I"$prefix/include" -L"$prefix/lib" -Wl,-rpath,'\$ORIGIN/lib' "\$@"
EOF
chmod +x "$prefix/bin/wgpu-clang"
printf 'wgpu-native %s installed at %s\n' "$VERSION" "$prefix"
printf 'BLOOD_CC=%s\n' "$prefix/bin/wgpu-clang"
