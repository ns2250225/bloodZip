#!/bin/sh
# End-to-end checks for a built BloodZip executable.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BIN=${1:-"$ROOT/dist/bloodzip-macos-arm64"}
case "$BIN" in
  /*) ;;
  *) BIN="$PWD/$BIN" ;;
esac
[ -x "$BIN" ] || { echo "test.sh: executable not found: $BIN" >&2; exit 1; }

ZZ=${BLOODZIP_7ZZ:-"$ROOT/vendor/7zip-bin/7zz"}
[ -x "$ZZ" ] || ZZ=$(command -v 7zz 2>/dev/null || command -v 7z 2>/dev/null || true)

TMP=$(mktemp -d "${TMPDIR:-/tmp}/bloodzip-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
PASS=0

ok() { PASS=$((PASS + 1)); printf 'ok %02d - %s\n' "$PASS" "$1"; }
fail() { printf 'FAIL - %s\n' "$1" >&2; exit 1; }
expect_fail() {
  name=$1
  shift
  if "$@" >"$TMP/negative.log" 2>&1; then
    cat "$TMP/negative.log" >&2
    fail "$name unexpectedly succeeded"
  fi
  ok "$name"
}

IN="$TMP/in"
mkdir -p "$IN/资料/sub"
printf 'hello world\n' > "$IN/hello.txt"
: > "$IN/empty.txt"
printf 'alpha\n' > "$IN/资料/a.txt"
printf 'beta\n' > "$IN/资料/sub/b.txt"
i=0
while [ "$i" -lt 3000 ]; do
  printf 'bloodzip native archive line %05d with unicode 资料\n' "$i"
  i=$((i + 1))
done > "$IN/big.txt"
printf '\000\001\002\003\004\005\006\007' > "$IN/raw.bin"

"$BIN" --version > "$TMP/version.txt"
grep 'BloodZip 0.2.0' "$TMP/version.txt" >/dev/null
ok "prints version"
"$BIN" --help > "$TMP/help.txt" 2>&1
grep 'bloodzip a ARCHIVE' "$TMP/help.txt" >/dev/null
ok "prints help"

cd "$IN"

for level in 6 0; do
  ARC="$TMP/roundtrip-$level.7z"
  "$BIN" a "$ARC" -mx="$level" hello.txt empty.txt 资料 big.txt raw.bin >/dev/null
  "$BIN" l "$ARC" > "$TMP/list.txt"
  grep '资料/sub/b.txt' "$TMP/list.txt" >/dev/null
  "$BIN" t "$ARC" >/dev/null
  mkdir -p "$TMP/out-$level"
  "$BIN" x "$ARC" -o "$TMP/out-$level" >/dev/null
  diff -r "$IN" "$TMP/out-$level" >/dev/null
  ok "7z level $level round trip, list, CRC test and extraction"
  if [ -n "$ZZ" ]; then
    "$ZZ" t "$ARC" >/dev/null
    ok "official 7-Zip accepts BloodZip level $level 7z archive"
  fi
done

if [ -n "$ZZ" ]; then
  cp "$TMP/roundtrip-6.7z" "$IN/blood-for-official.7z"
  mkdir -p "$TMP/official-work"
  cp "$IN/hello.txt" "$IN/big.txt" "$TMP/official-work/"
  cp -R "$IN/资料" "$TMP/official-work/"
  (
    cd "$TMP/official-work"
    "$ZZ" a -t7z "$TMP/official-lzma2.7z" . >/dev/null
    "$ZZ" a -t7z -m0=LZMA "$TMP/official-lzma.7z" hello.txt >/dev/null
    "$ZZ" a -t7z -m0=Deflate "$TMP/official-deflate.7z" big.txt >/dev/null
  )
  for arc in official-lzma2 official-lzma official-deflate; do
    "$BIN" t "$TMP/$arc.7z" >/dev/null
    mkdir -p "$TMP/extract-$arc"
    "$BIN" x "$TMP/$arc.7z" -o "$TMP/extract-$arc" >/dev/null
    ok "reads official $arc 7z archive"
  done
  diff -r "$TMP/official-work" "$TMP/extract-official-lzma2" >/dev/null
  cmp "$IN/big.txt" "$TMP/extract-official-deflate/big.txt"
  ok "official 7z contents match after BloodZip extraction"
  if [ -f "$ROOT/dist/bloodzip-windows-x64.exe" ]; then
    cp "$ROOT/dist/bloodzip-windows-x64.exe" "$TMP/official-work/"
    for filter in BCJ Delta PPC IA64 ARM ARMT SPARC ARM64 RISCV; do
      (
        cd "$TMP/official-work"
        "$ZZ" a -t7z -m0="$filter" -m1=LZMA2 "$TMP/official-$filter.7z" \
          bloodzip-windows-x64.exe >/dev/null
      )
      "$BIN" t "$TMP/official-$filter.7z" >/dev/null
      mkdir -p "$TMP/extract-official-$filter"
      "$BIN" x "$TMP/official-$filter.7z" -o "$TMP/extract-official-$filter" >/dev/null
      cmp "$ROOT/dist/bloodzip-windows-x64.exe" \
        "$TMP/extract-official-$filter/bloodzip-windows-x64.exe"
      ok "reads official $filter+LZMA2 chain and reproduces the executable"
    done
  fi
  rm -f "$IN/blood-for-official.7z"
fi

for spec in "zip:zip" "tar:tar"; do
  fmt=${spec%%:*}
  ext=${spec##*:}
  ARC="$TMP/roundtrip.$ext"
  "$BIN" a "$ARC" hello.txt empty.txt 资料 big.txt raw.bin >/dev/null
  "$BIN" l "$ARC" >/dev/null
  "$BIN" t "$ARC" >/dev/null
  mkdir -p "$TMP/out-$fmt"
  "$BIN" x "$ARC" -o "$TMP/out-$fmt" >/dev/null
  diff -r "$IN" "$TMP/out-$fmt" >/dev/null
  ok "$fmt round trip, list, integrity test and extraction"
  if [ -n "$ZZ" ]; then
    "$ZZ" t "$ARC" >/dev/null
    ok "official 7-Zip accepts BloodZip $fmt archive"
  fi
done

"$BIN" a "$TMP/roundtrip.gz" -mx=6 big.txt >/dev/null
"$BIN" l "$TMP/roundtrip.gz" >/dev/null
"$BIN" t "$TMP/roundtrip.gz" >/dev/null
mkdir -p "$TMP/out-gzip"
"$BIN" x "$TMP/roundtrip.gz" -o "$TMP/out-gzip" >/dev/null
cmp "$IN/big.txt" "$TMP/out-gzip/roundtrip"
ok "gzip round trip, list, integrity test and extraction"
if [ -n "$ZZ" ]; then
  "$ZZ" t "$TMP/roundtrip.gz" >/dev/null
  ok "official 7-Zip accepts BloodZip gzip stream"
fi

"$BIN" a "$TMP/roundtrip.xz" -mx=3 big.txt >/dev/null
"$BIN" t "$TMP/roundtrip.xz" >/dev/null
mkdir -p "$TMP/out-xz"
"$BIN" x "$TMP/roundtrip.xz" -o "$TMP/out-xz" >/dev/null
cmp "$IN/big.txt" "$TMP/out-xz/roundtrip"
ok "xz round trip with preset selection"

expect_fail "overwrite without -y is refused" "$BIN" x "$TMP/roundtrip-6.7z" -o "$TMP/out-6"
"$BIN" x "$TMP/roundtrip-6.7z" -o "$TMP/out-6" -y >/dev/null
ok "overwrite with -y succeeds"
mkdir -p "$TMP/flat"
"$BIN" e "$TMP/roundtrip-6.7z" "$TMP/flat" >/dev/null
[ -f "$TMP/flat/b.txt" ] && [ -f "$TMP/flat/hello.txt" ]
ok "flat extraction with positional destination"

cp "$TMP/roundtrip-6.7z" "$TMP/corrupt.7z"
printf '\377' | dd of="$TMP/corrupt.7z" bs=1 seek=40 count=1 conv=notrunc 2>/dev/null
expect_fail "corrupted payload is rejected" "$BIN" t "$TMP/corrupt.7z"

python3 - "$TMP" <<'PY'
import io, sys, tarfile, zipfile
root = sys.argv[1]
with tarfile.open(root + "/evil.tar", "w") as tf:
    data = b"escaped\n"
    ti = tarfile.TarInfo("../escaped-by-tar")
    ti.size = len(data)
    tf.addfile(ti, io.BytesIO(data))
with zipfile.ZipFile(root + "/evil.zip", "w") as zf:
    zf.writestr("../escaped-by-zip", b"escaped\n")
PY
mkdir -p "$TMP/safe-tar" "$TMP/safe-zip"
expect_fail "tar traversal member is rejected" "$BIN" t "$TMP/evil.tar"
expect_fail "zip traversal member is rejected" "$BIN" t "$TMP/evil.zip"
[ ! -e "$TMP/escaped-by-tar" ] && [ ! -e "$TMP/escaped-by-zip" ]
ok "traversal attempts leave no escaped files"

mkdir -p "$TMP/link-dest" "$TMP/outside"
ln -s "$TMP/outside" "$TMP/link-dest/资料"
expect_fail "extraction does not follow a pre-existing symlink directory" \
  "$BIN" x "$TMP/roundtrip-6.7z" -o "$TMP/link-dest"
[ ! -e "$TMP/outside/a.txt" ]
ok "symlink destination escape leaves outside directory untouched"

mkdir -p "$TMP/link-input"
printf 'target data\n' > "$TMP/link-input/file.txt"
ln -s file.txt "$TMP/link-input/link.txt"
expect_fail "symlinks are refused when archiving" "$BIN" a "$TMP/link.7z" "$TMP/link-input"
[ ! -e "$TMP/link.7z" ]
ok "failed symlink archival leaves no output archive"

# Multi-segment LZMA2 path: a >3 MiB solid stream is split across the task pool. Verify
# both the native reader and the official 7-Zip oracle on the resulting archive.
mkdir -p "$TMP/parallel-in"
: > "$TMP/parallel-in/big.txt"
i=0
while [ "$i" -lt 20 ]; do
  cat "$IN/big.txt" >> "$TMP/parallel-in/big.txt"
  i=$((i + 1))
done
(
  cd "$TMP"
  "$BIN" a parallel.7z parallel-in -mx=6 >/dev/null
)
"$BIN" t "$TMP/parallel.7z" >/dev/null
mkdir -p "$TMP/parallel-out"
"$BIN" x "$TMP/parallel.7z" -o "$TMP/parallel-out" >/dev/null
diff -r "$TMP/parallel-in" "$TMP/parallel-out/parallel-in" >/dev/null
if [ -n "$ZZ" ]; then
  "$ZZ" t "$TMP/parallel.7z" >/dev/null
fi
ok "parallel LZMA2 segments round trip and official 7-Zip test"

printf '\nPASS %d checks\n' "$PASS"
