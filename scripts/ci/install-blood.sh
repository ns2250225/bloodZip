#!/bin/sh
# Install the pinned Blood compiler for the current CI host (macOS arm64 or Linux x86-64).
set -eu

VERSION=0.0.30

case "$(uname -s)-$(uname -m)" in
  Darwin-arm64)
    asset=blood-0.0.30-macos-arm64.tar.gz
    sha=302e8fa1c7cdf15822870f8c4577eb7fd1f4796f06beedba6f545f2ac55007ed
    ;;
  Linux-x86_64)
    asset=blood-0.0.30-linux-x86_64.tar.gz
    sha=634709a5df3dcea0b6922ad6d48c426cfe92987f1457c4a13e678ab4915cf1ab
    ;;
  *)
    echo "install-blood.sh: unsupported host $(uname -s)-$(uname -m); need macOS arm64 or Linux x86-64" >&2
    exit 1
    ;;
esac

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

dest=${BLOOD_HOME:-"$HOME/.blood"}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/blood-install.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
url="https://github.com/anomalyco/blood/releases/download/v${VERSION}/${asset}"

echo "Downloading $url"
curl -fsSL --retry 5 --retry-delay 2 --retry-all-errors "$url" -o "$tmp/$asset"
got=$(sha256_of "$tmp/$asset")
if [ "$got" != "$sha" ]; then
  echo "install-blood.sh: SHA-256 mismatch for $asset" >&2
  echo "expected $sha" >&2
  echo "got      $got" >&2
  exit 1
fi

toolchain="$dest/toolchains/v$VERSION"
rm -rf "$toolchain"
mkdir -p "$toolchain" "$dest/bin"
tar -xzf "$tmp/$asset" -C "$toolchain"
[ -x "$toolchain/blood" ] || { echo "install-blood.sh: archive has no blood executable" >&2; exit 1; }

ln -sfn "toolchains/v$VERSION" "$dest/default"
ln -sfn "../default/blood" "$dest/bin/blood"
if [ -f "$toolchain/blood-dev" ]; then
  ln -sfn "../default/blood-dev" "$dest/bin/blood-dev"
fi

"$dest/bin/blood" --version
if [ -n "${GITHUB_PATH:-}" ]; then
  printf '%s\n' "$dest/bin" >> "$GITHUB_PATH"
fi
