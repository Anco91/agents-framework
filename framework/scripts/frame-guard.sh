#!/usr/bin/env bash
# PreToolUse tripwire (DD12): while the active frame is `executing`, block Edit/Write outside the
# Frame and on locked tests (exit 2). Bash can bypass it; the guarantee is gate.sh's block check.
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
state_dir=${AGENTS_FW_STATE_DIR:-.agents-fw/.state}

input=$(cat | tr '\r\n' '  ')
[ -z "${CLAUDE_PROJECT_DIR:-}" ] || cd "$CLAUDE_PROJECT_DIR"
if [ "${1:-}" = --stop ]; then # Stop: an executing frame must reach review or blocked first
  case "$input" in *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) exit 0 ;; esac
  [ -f "$state_dir/active-frame" ] || exit 0
  frame=$(head -n 1 "$state_dir/active-frame")
  [ -f "$frame" ] || exit 0
  [ "$(bash "$script_dir/phase.sh" status "$frame")" = executing ] || exit 0
  printf 'Frame %s is still executing (WF-10). Run phase.sh run-tests, then phase.sh advance %s review (or blocked); commits need a Spec: trailer.\n' "$frame" "$frame" >&2
  exit 2
fi
tool=$(printf '%s' "$input" | sed -n 's/.*"tool_name"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_]*\)".*/\1/p')
case "$tool" in Edit | Write | MultiEdit | NotebookEdit) ;; *) exit 0 ;; esac
[ -f "$state_dir/active-frame" ] || exit 0
frame=$(head -n 1 "$state_dir/active-frame")
[ -f "$frame" ] || exit 0
[ "$(bash "$script_dir/phase.sh" status "$frame")" = executing ] || exit 0

path=$(printf '%s' "$input" | sed -n 's/.*"file_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
[ -n "$path" ] || path=$(printf '%s' "$input" | sed -n 's/.*"notebook_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
root=$(pwd -P)
case "$path" in "$root"/*) path=${path#"$root"/} ;; esac

block() {
  printf 'frame-guard: %s (ROLE-2). Stop and write the request in the handoff.\n' "$1" >&2
  exit 2
}
case "$path" in
  /* | .. | ../* | */../* | */..) block "$path is outside the project and the Frame of $frame" ;;
esac
if bash "$script_dir/phase.sh" locked "$frame" | grep -qxF "$path"; then
  block "$path is a locked test; write a test change request (ROLE-4)"
fi
bash "$script_dir/phase.sh" allowed "$frame" | while IFS= read -r a; do
  case "$a" in
    */) case "$path" in "$a"*) echo ok ;; esac ;;
    *) [ "$path" != "$a" ] || echo ok ;;
  esac
done | grep -q ok || block "$path is outside the Frame of $frame"
