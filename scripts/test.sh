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
grep 'BloodZip 0.6.0' "$TMP/version.txt" >/dev/null
ok "prints version"
"$BIN" --help > "$TMP/help.txt" 2>&1
grep 'bloodzip a ARCHIVE' "$TMP/help.txt" >/dev/null
ok "prints help"

cd "$IN"

STATUS="$TMP/create.status"
"$BIN" a "$TMP/status-create.7z" hello.txt --status-file="$STATUS" -y >/dev/null
if [ "$(cat "$STATUS" 2>/dev/null)" != "0" ]; then
  fail "status-file did not report a successful creation"
fi
rm -f "$STATUS" "$TMP/status-create.7z"
if "$BIN" a "$TMP/status-fail.7z" "$TMP/missing-input" --status-file="$STATUS" >/dev/null 2>&1; then
  fail "status-file failure fixture unexpectedly succeeded"
fi
if [ "$(cat "$STATUS" 2>/dev/null)" != "1" ]; then
  fail "status-file did not report a failed creation"
fi
ok "hidden status-file option reports create success and failure for GUI jobs"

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
  ok "$fmt parallel round trip, list, integrity test and extraction"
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

# 7z AES-256 encryption: create, decrypt, list/test/extract and password failure paths.
ENC="$TMP/encrypted.7z"
PASSWORD='bloodzip-secret-密码'
"$BIN" a "$ENC" -mx=6 -p"$PASSWORD" hello.txt empty.txt 资料 big.txt raw.bin >/dev/null
"$BIN" l "$ENC" -p"$PASSWORD" >/dev/null
"$BIN" t "$ENC" -p"$PASSWORD" >/dev/null
mkdir -p "$TMP/out-encrypted"
"$BIN" x "$ENC" -o "$TMP/out-encrypted" -p"$PASSWORD" >/dev/null
diff -r "$IN" "$TMP/out-encrypted" >/dev/null
BLOODZIP_PASSWORD="$PASSWORD" "$BIN" t "$ENC" >/dev/null
"$BIN" t "$ENC" --password="$PASSWORD" >/dev/null
ok "7z AES-256 encrypted round trip with -p, --password and BLOODZIP_PASSWORD"
expect_fail "encrypted 7z requires a password" "$BIN" t "$ENC"
expect_fail "encrypted 7z rejects a wrong password" "$BIN" t "$ENC" -pwrong

"$BIN" a "$TMP/encrypted-copy.7z" -mx=0 -p"$PASSWORD" hello.txt big.txt >/dev/null
"$BIN" t "$TMP/encrypted-copy.7z" -p"$PASSWORD" >/dev/null
ok "encrypted Copy (level 0) archive round trip"
expect_fail "encrypted Copy archive rejects a wrong password" "$BIN" t "$TMP/encrypted-copy.7z" -pwrong

# 7z encrypted header: filenames and directory names are not readable without the password.
HDR="$TMP/encrypted-header.7z"
expect_fail "--encrypt-header requires a password" \
  "$BIN" a "$TMP/no-password-header.7z" --encrypt-header hello.txt
"$BIN" a "$HDR" -mx=6 -p"$PASSWORD" -mhe=on hello.txt empty.txt 资料 big.txt raw.bin >/dev/null
expect_fail "encrypted-header 7z cannot list names without a password" "$BIN" l "$HDR"
expect_fail "encrypted-header 7z rejects a wrong password" "$BIN" t "$HDR" -pwrong
"$BIN" l "$HDR" -p"$PASSWORD" >/dev/null
"$BIN" t "$HDR" -p"$PASSWORD" >/dev/null
mkdir -p "$TMP/out-encrypted-header"
"$BIN" x "$HDR" -o "$TMP/out-encrypted-header" -p"$PASSWORD" >/dev/null
diff -r "$IN" "$TMP/out-encrypted-header" >/dev/null
ok "7z encrypted-header round trip with -mhe=on and hidden filenames"

if [ -n "$ZZ" ]; then
  "$ZZ" t -p"$PASSWORD" "$ENC" >/dev/null
  ok "official 7-Zip verifies BloodZip AES-256 archive"
  "$ZZ" a -t7z -psecret -mhe=off "$TMP/official-encrypted.7z" \
    hello.txt empty.txt 资料 big.txt raw.bin >/dev/null
  "$BIN" t "$TMP/official-encrypted.7z" -psecret >/dev/null
  mkdir -p "$TMP/out-official-encrypted"
  "$BIN" x "$TMP/official-encrypted.7z" -o "$TMP/out-official-encrypted" -psecret >/dev/null
  diff -r "$IN" "$TMP/out-official-encrypted" >/dev/null
  ok "reads official 7-Zip AES-256 archive and reproduces contents"
  "$ZZ" a -t7z -psecret -mhe=on "$TMP/official-encrypted-header.7z" hello.txt 资料 >/dev/null
  "$BIN" l "$TMP/official-encrypted-header.7z" -psecret >/dev/null
  ok "reads official 7-Zip archive with encrypted header"
  "$ZZ" t "$HDR" -p"$PASSWORD" >/dev/null
  mkdir -p "$TMP/out-official-verify-header"
  "$ZZ" x "$HDR" -o"$TMP/out-official-verify-header" -p"$PASSWORD" -y >/dev/null
  diff -r "$IN" "$TMP/out-official-verify-header" >/dev/null
  ok "official 7-Zip verifies and extracts BloodZip encrypted-header archive"
fi

# 7z split volumes: 7-Zip naming, transparent join from .001, and encrypted + split.
SPLIT="$TMP/volumes.7z"
"$BIN" a "$SPLIT" -mx=0 -v64k hello.txt empty.txt 资料 big.txt raw.bin >/dev/null
if [ ! -f "$SPLIT.001" ] || [ ! -f "$SPLIT.002" ] || [ -e "$SPLIT" ]; then
  fail "split archive did not produce .001/.002 volumes without a base archive"
fi
"$BIN" t "$SPLIT.001" >/dev/null
"$BIN" t "$SPLIT.002" >/dev/null
mkdir -p "$TMP/out-volumes"
"$BIN" x "$SPLIT.001" -o "$TMP/out-volumes" >/dev/null
diff -r "$IN" "$TMP/out-volumes" >/dev/null
ok "7z split volumes round trip and resolve .7z.001 and later numbered parts"
expect_fail "split output refuses existing volumes without -y" "$BIN" a "$SPLIT" -mx=0 -v64k hello.txt
"$BIN" a "$SPLIT" -mx=0 -v1m -y hello.txt >/dev/null
if [ ! -f "$SPLIT.001" ] || [ -e "$SPLIT.002" ] || [ -e "$SPLIT" ]; then
  fail "rewriting a split archive with -y left stale volumes"
fi
"$BIN" t "$SPLIT.001" >/dev/null
ok "split overwrite with -y removes stale extra volumes"

ESPLIT="$TMP/encrypted-split.7z"
"$BIN" a "$ESPLIT" -mx=0 -p"$PASSWORD" -v64k hello.txt empty.txt 资料 big.txt raw.bin >/dev/null
"$BIN" t "$ESPLIT.001" -p"$PASSWORD" >/dev/null
mkdir -p "$TMP/out-encrypted-split"
"$BIN" x "$ESPLIT.001" -o "$TMP/out-encrypted-split" -p"$PASSWORD" >/dev/null
diff -r "$IN" "$TMP/out-encrypted-split" >/dev/null
ok "encrypted 7z split volumes round trip"
expect_fail "encrypted split rejects a wrong password" "$BIN" t "$ESPLIT.001" -pwrong

if [ -n "$ZZ" ]; then
  "$ZZ" t -p"$PASSWORD" "$ESPLIT.001" >/dev/null
  ok "official 7-Zip verifies BloodZip encrypted split volumes"
  "$ZZ" a -t7z -mx=0 -v64k "$TMP/official-split.7z" \
    hello.txt empty.txt 资料 big.txt raw.bin >/dev/null
  "$BIN" t "$TMP/official-split.7z.001" >/dev/null
  ok "reads official 7-Zip split volumes from .7z.001"
fi

expect_fail "password encryption is refused for non-7z archives" \
  "$BIN" a "$TMP/refused.zip" -psecret hello.txt
if [ -e "$TMP/refused.zip" ]; then
  fail "unsupported encryption options created an output"
fi
ok "non-7z encryption refusal leaves no output"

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

# Parallel XZ: a >3 MiB file becomes multiple independent XZ blocks. Both compression and
# extraction use the task pool; a BLOOD_THREADS=1 run still exercises the sequential path.
BLOOD_THREADS=4 "$BIN" a "$TMP/parallel.xz" "$TMP/parallel-in/big.txt" -mx=6 -y >/dev/null
BLOOD_THREADS=4 "$BIN" t "$TMP/parallel.xz" >/dev/null
mkdir -p "$TMP/parallel-xz-out"
BLOOD_THREADS=4 "$BIN" x "$TMP/parallel.xz" -o "$TMP/parallel-xz-out" -y >/dev/null
cmp "$TMP/parallel-in/big.txt" "$TMP/parallel-xz-out/parallel"
BLOOD_THREADS=1 "$BIN" a "$TMP/parallel-one.xz" "$TMP/parallel-in/big.txt" -mx=6 -y >/dev/null
"$BIN" t "$TMP/parallel-one.xz" >/dev/null
if [ -n "$ZZ" ]; then
  "$ZZ" t "$TMP/parallel.xz" >/dev/null
fi
ok "multi-block XZ parallel compression and parallel extraction round trip"

# Parallel gzip: large input becomes concatenated gzip members, all standard decoders accept it.
BLOOD_THREADS=4 "$BIN" a "$TMP/parallel.gz" "$TMP/parallel-in/big.txt" -mx=6 -y >/dev/null
BLOOD_THREADS=4 "$BIN" t "$TMP/parallel.gz" >/dev/null
mkdir -p "$TMP/parallel-gzip-out"
BLOOD_THREADS=4 "$BIN" x "$TMP/parallel.gz" -o "$TMP/parallel-gzip-out" -y >/dev/null
cmp "$TMP/parallel-in/big.txt" "$TMP/parallel-gzip-out/parallel"
if command -v gzip >/dev/null 2>&1; then
  gzip -t "$TMP/parallel.gz"
fi
if [ -n "$ZZ" ]; then
  "$ZZ" t "$TMP/parallel.gz" >/dev/null
fi
ok "multi-member gzip parallel compression and round trip extraction"

# Split volumes for every archive format: create, detect from .001/.002 and extract.
head -c 400000 /dev/urandom > "$TMP/volume-in.bin"
for fmt in zip tar xz gz; do
  base="$TMP/vol-$fmt.$fmt"
  BLOOD_THREADS=4 "$BIN" a "$base" "$TMP/volume-in.bin" "-t$fmt" -mx=6 -v64k -y >/dev/null
  if [ ! -f "$base.001" ] || [ ! -f "$base.002" ] || [ -e "$base" ]; then
    fail "$fmt split output did not create .001/.002 parts without a base archive"
  fi
  "$BIN" t "$base.001" >/dev/null
  "$BIN" t "$base.002" >/dev/null
  mkdir -p "$TMP/vol-$fmt-out"
  "$BIN" x "$base.002" -o "$TMP/vol-$fmt-out" -y >/dev/null
  case "$fmt" in
    zip|tar) cmp "$TMP/volume-in.bin" "$TMP/vol-$fmt-out/volume-in.bin" ;;
    *) cmp "$TMP/volume-in.bin" "$TMP/vol-$fmt-out/vol-$fmt" ;;
  esac
  if [ "$fmt" = zip ] && [ -n "$ZZ" ]; then
    "$ZZ" t "$base.001" >/dev/null
  fi
  if [ "$fmt" = gz ]; then
    ok "gzip split volumes round trip from .001 and .002"
  else
    ok "$fmt split volumes round trip from .001 and .002"
  fi
done

printf '\nPASS %d checks\n' "$PASS"
