#!/usr/bin/env bash
# Factory command adapter. The caller configures authentication, tool permissions and isolation.
# Usage: AGENTS_FW_MODEL=<id> agent-run.sh <codex|claude|opencode> <prompt.txt
set -eu
die() { printf 'agent-run: %s\n' "$*" >&2; exit 2; }
[ "$#" -eq 1 ] || die 'usage: agent-run.sh <codex|claude|opencode>'
host=$1
case "$host" in codex|claude|opencode) ;; *) die "unknown host: $host" ;; esac
model=${AGENTS_FW_MODEL:-}
case "$model" in ''|-*) die 'set AGENTS_FW_MODEL to an explicit model identifier' ;; esac
case "$model" in *$'\n'*|*$'\r'*) die 'invalid model identifier' ;; esac
command -v "$host" >/dev/null 2>&1 || die "$host is not installed or not on PATH"
case "$host" in
  codex)
    exec codex -a never exec --sandbox workspace-write --model "$model" -
    ;;
  claude)
    # dontAsk rejects unapproved operations instead of prompting. Configure narrowly scoped
    # allowed tools in the trusted host configuration; do not bypass the permission system.
    exec claude -p --permission-mode dontAsk --model "$model" 'Follow the task supplied on stdin.'
    ;;
  opencode)
    # Use a private service: no reused shared session, model or workspace.
    # OpenCode accepts a positional message; keep it a single argument, never shell code.
    prompt=$(cat)
    [ -n "$prompt" ] || die 'empty prompt'
    exec opencode run --standalone --model "$model" -- "$prompt"
    ;;
esac
