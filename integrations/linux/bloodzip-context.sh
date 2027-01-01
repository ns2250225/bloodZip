#!/bin/sh
# Shared Linux context-menu helper invoked by Nautilus scripts, Dolphin service menus and Nemo actions.
set -eu

if [ "${1:-}" = "" ]; then
  echo "usage: bloodzip-context.sh ACTION PATH..." >&2
  exit 2
fi
action=$1
shift

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
CLI=${BLOODZIP_CLI:-"$HERE/bloodzip"}
[ -x "$CLI" ] || CLI="$HOME/.local/share/bloodzip/bloodzip"

notify_error() {
  message=$1
  printf '%s\n' "$message" >&2
  if command -v zenity >/dev/null 2>&1; then
    zenity --error --title=BloodZip --text="$message" >/dev/null 2>&1 || true
  elif command -v kdialog >/dev/null 2>&1; then
    kdialog --title BloodZip --error "$message" >/dev/null 2>&1 || true
  elif command -v notify-send >/dev/null 2>&1; then
    notify-send -i dialog-error BloodZip "$message" >/dev/null 2>&1 || true
  fi
}

if [ ! -x "$CLI" ]; then
  notify_error "The bloodzip command was not found at $CLI"
  exit 1
fi

run_cli() {
  log=$(mktemp "${TMPDIR:-/tmp}/bloodzip-context.XXXXXX") || log=/dev/null
  if "$CLI" "$@" >"$log" 2>&1; then
    [ "$log" = /dev/null ] || rm -f -- "$log"
    return 0
  fi
  if [ -s "$log" ]; then message=$(cat -- "$log"); else message="The BloodZip operation failed."; fi
  [ "$log" = /dev/null ] || rm -f -- "$log"
  notify_error "$message"
  return 1
}

is_7z_volume() {
  leaf=$(basename -- "$1")
  case "$leaf" in
    *.7[zZ].*) ;;
    *) return 1 ;;
  esac
  digits=${leaf##*.}
  [ "${#digits}" -ge 3 ] || return 1
  case "$digits" in
    *[!0-9]*) return 1 ;;
  esac
  stem=${leaf%."$digits"}
  case "$stem" in
    *.7[zZ]) return 0 ;;
    *) return 1 ;;
  esac
}

is_archive() {
  case "$1" in
    *.7z|*.7Z|*.zip|*.ZIP|*.tar|*.TAR|*.xz|*.XZ|*.gz|*.GZ|*.tgz|*.TGZ|*.txz|*.TXZ) return 0 ;;
  esac
  is_7z_volume "$1"
}

if [ "$#" -eq 0 ]; then
  notify_error "No files or folders were selected."
  exit 1
fi

case "$action" in
  extract-here)
    for path in "$@"; do
      is_archive "$path" || continue
      parent=$(dirname -- "$path")
      run_cli x "$path" -o "$parent" || exit 1
    done
    ;;
  extract-to-folder)
    for path in "$@"; do
      is_archive "$path" || continue
      parent=$(dirname -- "$path")
      leaf=$(basename -- "$path")
      if is_7z_volume "$path"; then
        stem=${leaf%.*}
        stem=${stem%.*}
      else
        stem=${leaf%.*}
      fi
      [ -n "$stem" ] || stem=extracted
      run_cli x "$path" -o "$parent/$stem" || exit 1
    done
    ;;
  compress-7z|compress-zip)
    if [ "$action" = compress-7z ]; then
      extension=.7z
      flavor=7z
    else
      extension=.zip
      flavor=zip
    fi
    first=$1
    parent=$(dirname -- "$first")
    leaf=$(basename -- "$first")
    if [ -d "$first" ]; then
      stem=$leaf
    else
      stem=${leaf%.*}
    fi
    [ -n "$stem" ] || stem=Archive
    destination="$parent/$stem$extension"
    if [ "$destination" = "$first" ]; then
      destination="$parent/$stem-archive$extension"
    fi
    if [ -e "$destination" ]; then
      notify_error "The output archive already exists: $destination"
      exit 1
    fi
    run_cli a "$destination" "$@" "-t$flavor" -mx=6 || exit 1
    ;;
  *)
    notify_error "Unknown BloodZip context action: $action"
    exit 2
    ;;
esac
