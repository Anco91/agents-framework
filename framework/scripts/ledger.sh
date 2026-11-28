#!/usr/bin/env bash
# Hash-chained event ledger written by host hooks, never by the model (DD8, GIT-1).
# AGENTS_FW_LEDGER_COMMIT=1: no .gitignore (framework-only events, such as the phase ledger).
# usage: ledger.sh hook                      (hook JSON on stdin; never exits 2)
#        ledger.sh append <session> <json-object>
#        ledger.sh verify|head|seal <session>
set -eu

runs=${AGENTS_FW_RUNS_DIR:-.agents-fw/runs}
seal_dir=${AGENTS_FW_SEAL_DIR:-docs/runs}
max=${AGENTS_FW_LEDGER_MAX:-65536}
zeros=0000000000000000000000000000000000000000000000000000000000000000

lock_file=''

die() {
  printf 'ledger: %s\n' "$*" >&2
  unlock
  exit 1
}

usage() {
  printf 'usage: ledger.sh hook | append <session> <json> | verify|head|seal <session>\n' >&2
  exit 2
}

sha() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -d ' ' -f 1
  else
    shasum -a 256 | cut -d ' ' -f 1
  fi
}

valid_session() {
  case "$1" in
    '' | *[!A-Za-z0-9_-]*) return 1 ;;
  esac
  return 0
}

field() { # field <name> <json>: first string value of "name", restricted charset
  printf '%s' "$2" | awk -v k="\"$1\"" '{
    i = index($0, k); if (!i) exit
    s = substr($0, i + length(k)); sub(/^[ \t]*:[ \t]*"/, "", s)
    if (match(s, /^[A-Za-z0-9_.-]+"/)) print substr(s, 1, RLENGTH - 1)
    exit }'
}

json_string() {
  printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/	/\\t/g')"
}

safe_dir() { # refuse symlinks on the directory and its parent, then create it
  dir=$1
  parent=$(dirname "$dir")
  [ ! -L "$dir" ] && [ ! -L "$parent" ] || die "refusing symlinked directory: $dir"
  mkdir -p "$dir"
}

run_file() {
  valid_session "$1" || die "invalid session id: $1"
  printf '%s/%s.jsonl' "$runs" "$1"
}

# Lock = a file created by bash itself with O_EXCL (noclobber), not `mkdir`: some coreutils
# (uutils on Ubuntu 26.04) do not fail atomically on an existing directory. Released explicitly,
# never from an EXIT trap, which may fire in command substitutions on some bash versions.
lock() {
  tries=0
  until (set -C; : >"$1.lock") 2>/dev/null; do
    tries=$((tries + 1))
    [ "$tries" -lt 600 ] || die "lock timeout: $1.lock"
    sleep 0.05
  done
  lock_file="$1.lock"
  trap 'unlock; exit 1' INT TERM
}

unlock() {
  [ -z "$lock_file" ] || rm -f "$lock_file"
  lock_file=''
}

write_event() { # write_event <session> <payload-json>
  safe_dir "$runs"
  [ "${AGENTS_FW_LEDGER_COMMIT:-0}" = 1 ] || [ -f "$runs/.gitignore" ] || printf '*\n' >"$runs/.gitignore"
  file=$(run_file "$1")
  [ ! -L "$file" ] || die "refusing symlinked ledger: $file"
  lock "$file"
  seq=1
  prev=$zeros
  if [ -s "$file" ]; then
    seq=$(($(awk 'END { print NR }' "$file") + 1))
    prev=$(tail -n 1 "$file" | tr -d '\n' | sha)
  fi
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  printf '{"seq":%s,"ts":"%s","prev":"%s","ev":%s}\n' "$seq" "$ts" "$prev" "$2" >>"$file"
  unlock
}

cmd_hook() {
  input=$(cat | tr '\r\n' '  ')
  [ -z "${CLAUDE_PROJECT_DIR:-}" ] || cd "$CLAUDE_PROJECT_DIR" || die "cannot enter CLAUDE_PROJECT_DIR"
  session=$(field session_id "$input")
  valid_session "$session" || session=default
  trimmed=$(printf '%s' "$input" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
  case "$trimmed" in
    '{'*'}') payload=$trimmed ;;
    *) payload=$(json_string "$trimmed") ;;
  esac
  bytes=$(printf '%s' "$payload" | wc -c | tr -d ' ')
  if [ "$bytes" -gt "$max" ]; then
    digest=$(printf '%s' "$payload" | sha)
    extra=''
    name=$(field hook_event_name "$payload")
    [ -z "$name" ] || extra="$extra,\"hook_event_name\":\"$name\""
    tool=$(field tool_name "$payload")
    [ -z "$tool" ] || extra="$extra,\"tool_name\":\"$tool\""
    payload="{\"truncated\":true,\"bytes\":$bytes,\"sha256\":\"$digest\"$extra}"
  fi
  write_event "$session" "$payload"
}

cmd_append() {
  [ "$#" -eq 2 ] || usage
  case "$2" in
    '{'*'}') ;;
    *) die "append needs a JSON object" ;;
  esac
  write_event "$1" "$(printf '%s' "$2" | tr '\r\n' '  ')"
}

cmd_verify() { # prints OK <n> <head>, or BROKEN at seq <n>: <reason> and exits 1
  file=$(run_file "$1")
  [ -f "$file" ] || die "no ledger for session $1"
  n=0
  prev=$zeros
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    meta=$(printf '%s' "$line" | sed -n 's/^{"seq":\([0-9]*\),"ts":"[^"]*","prev":"\([0-9a-f]*\)","ev":.*}$/\1 \2/p')
    [ -n "$meta" ] || { printf 'BROKEN at seq %s: malformed line\n' "$n"; exit 1; }
    [ "${meta% *}" = "$n" ] || { printf 'BROKEN at seq %s: found seq %s\n' "$n" "${meta% *}"; exit 1; }
    [ "${meta#* }" = "$prev" ] || { printf 'BROKEN at seq %s: prev hash mismatch\n' "$n"; exit 1; }
    prev=$(printf '%s' "$line" | sha)
  done <"$file"
  [ "$n" -gt 0 ] || die "empty ledger for session $1"
  printf 'OK %s %s\n' "$n" "$prev"
}

count_by() { # count_by <field> <file>: "  value: count" lines, sorted
  awk -v k="\"$1\":\"" '{
    i = index($0, k); if (!i) next
    s = substr($0, i + length(k)); v = substr(s, 1, index(s, "\"") - 1)
    if (v != "") c[v]++ }
    END { for (v in c) printf "  %s: %d\n", v, c[v] }' "$2" | sort
}

cmd_seal() {
  session=$1
  result=$(cmd_verify "$session") || { printf '%s\n' "$result" >&2; exit 1; }
  file=$(run_file "$session")
  head=${result##* }
  safe_dir "$seal_dir"
  out="$seal_dir/$session.summary"
  [ ! -L "$out" ] || die "refusing symlinked summary: $out"
  tmp="$out.tmp.$$"
  {
    printf 'session: %s\n' "$session"
    printf 'events: %s\n' "$(awk 'END { print NR }' "$file")"
    printf 'head: %s\n' "$head"
    printf 'first: %s\n' "$(head -n 1 "$file" | sed 's/^{"seq":[0-9]*,"ts":"\([^"]*\)".*/\1/')"
    printf 'last: %s\n' "$(tail -n 1 "$file" | sed 's/^{"seq":[0-9]*,"ts":"\([^"]*\)".*/\1/')"
    printf 'hook events:\n'
    count_by hook_event_name "$file"
    printf 'tools:\n'
    count_by tool_name "$file"
    transcript=$(grep -o '"transcript_path":"[^"]*"' "$file" | tail -n 1 | sed 's/.*:"//; s/"$//')
    if [ -n "$transcript" ]; then
      printf 'tokens:\n'
      set -- "$transcript"
      for sub in "${transcript%.jsonl}"/subagents/*.jsonl; do [ ! -f "$sub" ] || set -- "$@" "$sub"; done
      agents=$(grep -o '"agent_transcript_path":"[^"]*"' "$file" | sed 's/.*:"//; s/"$//' | sort -u)
      while IFS= read -r sub; do
        [ -n "$sub" ] || continue
        case " $* " in *" $sub "*) ;; *) set -- "$@" "$sub" ;; esac
      done <<<"$agents"
      bash "$(dirname "$0")/usage.sh" "$@" | sed 's/^/  /'
    fi
  } >"$tmp"
  mv "$tmp" "$out"
  printf 'Run: %s@%s\n' "$session" "$(printf '%s' "$head" | cut -c 1-12)"
}

[ "$#" -ge 1 ] || usage
command=$1
shift
case "$command" in
  hook) cmd_hook ;;
  append) cmd_append "$@" ;;
  verify) [ "$#" -eq 1 ] || usage; cmd_verify "$1" ;;
  head) [ "$#" -eq 1 ] || usage; r=$(cmd_verify "$1") || { printf '%s\n' "$r" >&2; exit 1; }; printf '%s\n' "${r##* }" ;;
  seal) [ "$#" -eq 1 ] || usage; cmd_seal "$1" ;;
  *) usage ;;
esac
