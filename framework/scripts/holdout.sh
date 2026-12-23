#!/usr/bin/env bash
# Held-out acceptance tests (DD14): written by the Advisor outside the working tree, pinned by a
# digest in the Frame, run by script, published at review. Defense in depth, not secrecy.
# usage: holdout.sh seal|publish <frame> | holdout.sh run <frame> -- <command...>
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
root_dir=${AGENTS_FW_HOLDOUT_DIR:-.agents-fw/holdout}
phases_dir=${AGENTS_FW_PHASES_DIR:-docs/phases}

die() {
  printf 'holdout: %s\n' "$*" >&2
  exit 1
}
usage() {
  printf 'usage: holdout.sh seal|publish <frame> | run <frame> -- <command...>\n' >&2
  exit 2
}
sha() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d ' ' -f 1; else shasum -a 256 | cut -d ' ' -f 1; fi
}
front() {
  awk -v k="$1" 'NR == 1 && $0 == "---" { f = 1; next } f && $0 == "---" { exit }
    f && index($0, k ":") == 1 { v = substr($0, length(k) + 2); gsub(/^[ \t]+|[ \t]+$/, "", v); print v; exit }' "$2"
}
frame_id() {
  id=$(front id "$1")
  case "$id" in '' | *[!A-Za-z0-9_-]*) die "frame has no valid id: $1" ;; esac
  printf '%s' "$id"
}
digest() { # digest <dir>: sha256 of the sorted "sha  path" list of its files
  [ -d "$1" ] || die "no holdout directory: $1"
  [ ! -L "$1" ] || die "refusing symlinked holdout directory: $1"
  list=$(cd "$1" && find . -type f ! -name .gitignore | LC_ALL=C sort | while IFS= read -r f; do
    printf '%s  %s\n' "$(sha <"$f")" "$f"
  done)
  [ -n "$list" ] || die "holdout directory is empty: $1"
  printf '%s\n' "$list" | sha
}
set_front() { # set_front <frame> <key> <value>
  tmp="$1.tmp.$$"
  awk -v k="$2" -v v="$3" 'NR == 1 && $0 == "---" { f = 1; print; next }
    f && index($0, k ":") == 1 { print k ": " v; set = 1; next }
    f && $0 == "---" { if (!set) print k ": " v; f = 0; print; next }
    { print }' "$1" >"$tmp"
  mv "$tmp" "$1"
}

[ "$#" -ge 2 ] || usage
command=$1
frame=$2
shift 2
[ -f "$frame" ] || die "no frame: $frame"
id=$(frame_id "$frame")
dir="$root_dir/$id"

case "$command" in
  seal)
    [ "$#" -eq 0 ] || usage
    mkdir -p "$root_dir"
    [ -f "$root_dir/.gitignore" ] || printf '*\n' >"$root_dir/.gitignore"
    value=$(digest "$dir")
    set_front "$frame" holdout_sha "$value"
    printf '%s\n' "$value"
    ;;
  run)
    [ "$#" -ge 2 ] && [ "$1" = -- ] || usage
    shift
    expected=$(front holdout_sha "$frame")
    [ -n "$expected" ] || die "frame has no holdout_sha; run holdout.sh seal first"
    actual=$(digest "$dir")
    [ "$actual" = "$expected" ] || die "holdout digest mismatch: holdouts changed after seal"
    code=0
    HOLDOUT_DIR=$(CDPATH='' cd -- "$dir" && pwd -P) "$@" || code=$?
    head=$(git rev-parse --verify -q HEAD 2>/dev/null || printf none)
    AGENTS_FW_RUNS_DIR=$phases_dir AGENTS_FW_LEDGER_COMMIT=1 bash "$script_dir/ledger.sh" append "$id" \
      "{\"agents_fw\":\"holdout\",\"exit\":$code,\"sha\":\"$actual\",\"head\":\"$head\"}"
    exit "$code"
    ;;
  publish)
    [ "$#" -eq 0 ] || usage
    [ "$(digest "$dir")" = "$(front holdout_sha "$frame")" ] || die "holdout digest mismatch"
    case "$frame" in # a plain sub-spec publishes to its own folder, never to the shared specs/
      */frame.md | frame.md) target="$(dirname "$frame")/holdout" ;;
      *) target="${frame%.md}/holdout" ;;
    esac
    [ ! -L "$target" ] || die "refusing symlinked target: $target"
    mkdir -p "$target"
    (cd "$dir" && find . -type f ! -name .gitignore) | while IFS= read -r f; do
      mkdir -p "$target/$(dirname "$f")"
      cp "$dir/$f" "$target/$f"
    done
    printf '%s\n' "$target"
    ;;
  *) usage ;;
esac
