#!/bin/sh
# Verify the packaged macOS GUI: operation-level selftest plus headless Metal renders of key views.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP=${1:-"$ROOT/dist/BloodZip.app"}
GUI="$APP/Contents/MacOS/bloodzip-gui"
CLI="$APP/Contents/MacOS/bloodzip"
[ -x "$GUI" ] && [ -x "$CLI" ] || {
  echo "test-gui.sh: app not found at $APP; run ./scripts/build-macos.sh first" >&2
  exit 1
}

TMP=$(mktemp -d "${TMPDIR:-/tmp}/bloodzip-gui-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/src/sub" "$TMP/scratch"
printf 'hello from the GUI test\n' > "$TMP/src/hello.txt"
: > "$TMP/src/empty.txt"
printf 'nested payload\n' > "$TMP/src/sub/nested.txt"

echo "== GUI operation selftest =="
BLOODZIP_GUI_SELFTEST=1 "$GUI" "$CLI" "$TMP" > "$TMP/selftest.log" 2>&1
grep 'PASS GUI operation selftest' "$TMP/selftest.log"

echo "== Headless Metal renders =="
env BLOODZIP_GUI_PATH="$TMP/src" "$GUI" --headless-render "$TMP/main.png" --frames 2 \
  > "$TMP/main.log" 2>&1
grep 'saved PNG' "$TMP/main.log"
env BLOODZIP_GUI_PATH="$TMP/selftest.7z" "$GUI" --headless-render "$TMP/archive.png" --frames 2 \
  > "$TMP/archive.log" 2>&1
grep 'saved PNG' "$TMP/archive.log"
env BLOODZIP_GUI_PATH="$TMP/selftest.7z" BLOODZIP_GUI_STATE=extract \
  "$GUI" --headless-render "$TMP/extract.png" --frames 2 > "$TMP/extract.log" 2>&1
grep 'saved PNG' "$TMP/extract.log"
env BLOODZIP_GUI_PATH="$TMP/src" BLOODZIP_GUI_STATE=menu-file \
  "$GUI" --headless-render "$TMP/menu.png" --frames 2 > "$TMP/menu.log" 2>&1
grep 'saved PNG' "$TMP/menu.log"
env BLOODZIP_GUI_PATH="$TMP/selftest.7z" BLOODZIP_GUI_STATE=context \
  "$GUI" --headless-render "$TMP/context.png" --frames 2 > "$TMP/context.log" 2>&1
grep 'saved PNG' "$TMP/context.log"
env BLOODZIP_GUI_PATH="$TMP/selftest.7z" BLOODZIP_GUI_STATE=progress-extract \
  "$GUI" --headless-render "$TMP/extract-progress.png" --frames 2 > "$TMP/extract-progress.log" 2>&1
grep 'saved PNG' "$TMP/extract-progress.log"

for image in main archive extract menu context extract-progress; do
  file "$TMP/$image.png" | grep -q 'PNG image data'
  size=$(wc -c < "$TMP/$image.png")
  [ "$size" -gt 20000 ] || { echo "test-gui.sh: $image.png looks empty" >&2; exit 1; }
  printf 'ok - %s.png (%s bytes)\n' "$image" "$size"
done

echo "PASS GUI selftest and headless rendering"
