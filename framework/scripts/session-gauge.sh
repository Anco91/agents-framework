#!/usr/bin/env bash
# SES-2 gauge. Warns at the context-token limit (or the tool-call limit as fallback) and enforces a
# hard cap where a hook can block (DD13).
# usage: session-gauge.sh            count one call, print HANDOFF NOW at the limit
#        session-gauge.sh --hook     PostToolUse: same, answer in hook JSON (never blocks)
#        session-gauge.sh --pre      PreToolUse: exit 2 above limit + 20 %, except handoff work
#        session-gauge.sh --stop     Stop: exit 2 after a warning until a newer handoff exists
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
limit=${AGENTS_FW_TOOL_LIMIT:-40}
token_limit=${AGENTS_FW_TOKEN_LIMIT:-100000}
state_dir=${AGENTS_FW_STATE_DIR:-.agents-fw/.state}
mode=${1:-}

session=default
input=''
if [ -n "$mode" ]; then
  input=$(cat | tr '\r\n' '  ')
  [ -z "${CLAUDE_PROJECT_DIR:-}" ] || cd "$CLAUDE_PROJECT_DIR"
  found=$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9_-]*\)".*/\1/p' | head -n 1)
  [ -z "$found" ] || session=$found
fi
mkdir -p "$state_dir"
warned="$state_dir/warned-$session"

json_value() { # json_value <key>: first string value
  printf '%s' "$input" | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\\([^\"]*\\)\".*/\\1/p" | head -n 1
}

context_tokens() { # context size from the transcript, or empty when unknown
  transcript=$(json_value transcript_path)
  [ -n "$transcript" ] || return 0
  value=$(bash "$script_dir/usage.sh" --field context "$transcript")
  case "$value" in '' | *[!0-9]*) ;; *) printf '%s' "$value" ;; esac
}

handoff_work() { # true for tool calls that write or commit the handoff
  tool=$(json_value tool_name)
  case "$tool" in
    Write | Edit | MultiEdit) case "$(json_value file_path)" in */docs/handoffs/* | docs/handoffs/*) return 0 ;; esac ;;
    Bash)
      case "$(json_value command)" in
        *new-handoff.sh* | *ledger.sh* | *phase.sh* | *gate.sh* | git\ * | *' git '*) return 0 ;;
      esac
      ;;
  esac
  return 1
}

case "$mode" in
  --pre)
    tokens=$(context_tokens)
    [ -n "$tokens" ] || exit 0
    cap=$((token_limit + token_limit / 5))
    [ "$tokens" -ge "$cap" ] || exit 0
    handoff_work && exit 0
    printf 'HARD CAP (SES-2): context %s tokens >= cap %s. Only write and commit the handoff now.\n' "$tokens" "$cap" >&2
    exit 2
    ;;
  --stop)
    case "$input" in *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) exit 0 ;; esac
    [ -f "$warned" ] || exit 0
    newer=$(find docs/handoffs -type f -newer "$warned" -name '*.md' 2>/dev/null | head -n 1)
    [ -z "$newer" ] || exit 0
    printf 'HANDOFF NOW (SES-2) was raised: write the handoff (new-handoff.sh) before stopping.\n' >&2
    exit 2
    ;;
  '' | --hook) ;;
  *) echo 'usage: session-gauge.sh [--hook|--pre|--stop]' >&2; exit 2 ;;
esac

counter="$state_dir/calls-$session"
count=0
[ ! -f "$counter" ] || count=$(cat "$counter")
count=$((count + 1))
printf '%s\n' "$count" >"$counter"

tokens=$(context_tokens)
if [ -n "$tokens" ] && [ "$tokens" -ge "$token_limit" ]; then
  message="HANDOFF NOW (SES-2): context $tokens tokens, limit $token_limit. Write the handoff and end with the NEXT SESSION block."
elif [ "$count" -ge "$limit" ]; then
  message="HANDOFF NOW (SES-2): $count tool calls, limit $limit. Write the handoff and end with the NEXT SESSION block."
else
  exit 0
fi
[ -f "$warned" ] || : >"$warned"
if [ "$mode" = --hook ]; then
  printf '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"%s"}}\n' "$message"
else
  printf '%s\n' "$message"
fi
