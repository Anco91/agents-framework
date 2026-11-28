#!/usr/bin/env bash
# Token usage of a host transcript (DD13): billed tokens per class and the current context size.
# Assistant lines only, deduplicated by message.id (else requestId). Unknown, never invented.
# usage: usage.sh [--field <name>] <transcript.jsonl>...   (context from the first one)
# AGENTS_FW_PRICE="in,cache_write,cache_read,out" (per million tokens, user side) adds `cost`.
set -eu

field=''
if [ "${1:-}" = --field ]; then
  [ "$#" -eq 3 ] || { echo 'usage: usage.sh [--field <name>] <transcript.jsonl>' >&2; exit 2; }
  field=$2
  shift 2
fi
[ "$#" -ge 1 ] || { echo 'usage: usage.sh [--field <name>] <transcript.jsonl>...' >&2; exit 2; }

report() {
  count=$#
  for f in "$@"; do [ ! -f "$f" ] || set -- "$@" "$f"; done
  shift "$count"
  if [ "$#" -eq 0 ]; then
    for k in messages input cache_creation cache_read output billed_total context; do
      printf '%s: unknown\n' "$k"
    done
    return 0
  fi
  awk -v price="${AGENTS_FW_PRICE:-}" -v first="$1" '
    function num(s, k,   m) {
      if (!match(s, "\"" k "\":[0-9]+")) return 0
      m = substr(s, RSTART, RLENGTH); sub(/.*:/, "", m); return m + 0
    }
    index($0, "\"type\":\"assistant\"") && index($0, "\"usage\":{") {
      id = ""
      if (match($0, /"id":"msg_[^"]*"/)) id = substr($0, RSTART + 6, RLENGTH - 7)
      else if (match($0, /"requestId":"[^"]*"/)) id = substr($0, RSTART + 13, RLENGTH - 14)
      else id = "line" NR
      u = substr($0, index($0, "\"usage\":{"))
      if (!(id in seen)) { seen[id] = 1; n++ }
      i[id] = num(u, "input_tokens"); w[id] = num(u, "cache_creation_input_tokens")
      r[id] = num(u, "cache_read_input_tokens"); o[id] = num(u, "output_tokens")
      if (FILENAME == first) last = id
    }
    END {
      if (!n) {
        split("messages input cache_creation cache_read output billed_total context", k, " ")
        for (j = 1; j <= 7; j++) printf "%s: unknown\n", k[j]
        exit
      }
      for (id in seen) { ti += i[id]; tw += w[id]; tr += r[id]; to += o[id] }
      printf "messages: %d\ninput: %d\ncache_creation: %d\ncache_read: %d\noutput: %d\n", n, ti, tw, tr, to
      printf "billed_total: %d\ncontext: %d\n", ti + tw + tr + to, i[last] + w[last] + r[last]
      if (split(price, p, ",") == 4)
        printf "cost: %.6f\n", (ti * p[1] + tw * p[2] + tr * p[3] + to * p[4]) / 1000000
    }' "$@"
}

if [ -n "$field" ]; then
  value=$(report "$@" | sed -n "s/^$field: //p")
  printf '%s\n' "${value:-unknown}"
else
  report "$@"
fi
