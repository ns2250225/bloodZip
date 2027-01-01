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

confirm_overwrite() {
  question="The destination already contains the same file names. Overwrite existing files with the archive contents? Choose No to keep existing files and stop extracting."
  if command -v zenity >/dev/null 2>&1; then
    if zenity --question --title=BloodZip --text="$question" >/dev/null 2>&1; then return 0; fi
    return 1
  fi
  if command -v kdialog >/dev/null 2>&1; then
    if kdialog --title BloodZip --yesno "$question" >/dev/null 2>&1; then return 0; fi
    return 1
  fi
  if command -v yad >/dev/null 2>&1; then
    if yad --question --title=BloodZip --text="$question" >/dev/null 2>&1; then return 0; fi
    return 1
  fi
  notify_error "Cannot show an overwrite confirmation dialog. Install zenity, kdialog or yad."
  return 2
}

run_extract() {
  extract_archive=$1
  extract_dest=$2
  extract_log=$(mktemp "${TMPDIR:-/tmp}/bloodzip-context.XXXXXX") || extract_log=/dev/null
  if "$CLI" x "$extract_archive" -o "$extract_dest" >"$extract_log" 2>&1; then
    [ "$extract_log" = /dev/null ] || rm -f -- "$extract_log"
    return 0
  fi
  if [ "$extract_log" != /dev/null ] && grep -q 'refusing to overwrite existing path' "$extract_log"; then
    if confirm_overwrite; then
      rm -f -- "$extract_log"
      run_cli x "$extract_archive" -o "$extract_dest" -y || exit 1
      return 0
    fi
    rm -f -- "$extract_log"
    return 1
  fi
  if [ -s "$extract_log" ]; then extract_message=$(cat -- "$extract_log"); else extract_message="The BloodZip operation failed."; fi
  [ "$extract_log" = /dev/null ] || rm -f -- "$extract_log"
  notify_error "$extract_message"
  return 1
}

is_archive_name() {
  case "$1" in
    *.7z|*.7Z|*.zip|*.ZIP|*.tar|*.TAR|*.xz|*.XZ|*.gz|*.GZ|*.tgz|*.TGZ|*.txz|*.TXZ) return 0 ;;
  esac
  return 1
}

is_volume_part() {
  leaf=$(basename -- "$1")
  case "$leaf" in *.*) ;; *) return 1 ;; esac
  digits=${leaf##*.}
  [ "${#digits}" -ge 3 ] || return 1
  case "$digits" in
    *[!0-9]*) return 1 ;;
  esac
  base=${leaf%."$digits"}
  [ -n "$base" ] || return 1
  is_archive_name "$base"
}

is_archive() {
  is_archive_name "$1" || is_volume_part "$1"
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
      run_extract "$path" "$parent" || exit 1
    done
    ;;
  extract-to-folder)
    for path in "$@"; do
      is_archive "$path" || continue
      parent=$(dirname -- "$path")
      leaf=$(basename -- "$path")
      if is_volume_part "$path"; then
        stem=${leaf%.*}
        stem=${stem%.*}
      else
        stem=${leaf%.*}
      fi
      [ -n "$stem" ] || stem=extracted
      run_extract "$path" "$parent/$stem" || exit 1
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
