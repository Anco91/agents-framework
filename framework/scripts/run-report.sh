#!/usr/bin/env bash
# Measure process determinism over N runs of the same sub-spec (one clone per run): agreement on
# the final decision, the tool set and the tool sequence, and billed tokens per accepted run.
# usage: run-report.sh <run-dir>...   (each holds .agents-fw/runs/*.jsonl and docs/phases/*.jsonl)
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
[ "$#" -ge 1 ] || { echo 'usage: run-report.sh <run-dir>...' >&2; exit 2; }

rows=''
broken=0
for dir in "$@"; do
  name=$(basename "$dir")
  [ -d "$dir/.agents-fw/runs" ] || { echo "$name: no run ledger" >&2; broken=1; continue; }
  sequence=''
  calls=0
  tokens=0
  known=0
  for ledger_file in "$dir"/.agents-fw/runs/*.jsonl; do
    [ -f "$ledger_file" ] || continue
    session=$(basename "$ledger_file" .jsonl)
    out=$(cd "$dir" && bash "$script_dir/ledger.sh" verify "$session") || { echo "$name: $out" >&2; broken=1; continue 2; }
    tools=$(grep -F '"hook_event_name":"PreToolUse"' "$ledger_file" |
      sed -n 's/.*"tool_name":"\([A-Za-z0-9_]*\)".*/\1/p' | paste -sd '>' -)
    [ -z "$tools" ] || sequence="$sequence${sequence:+>}$tools"
    calls=$((calls + $(grep -cF '"hook_event_name":"PreToolUse"' "$ledger_file" || true)))
    transcript=$(grep -o '"transcript_path":"[^"]*"' "$ledger_file" | tail -n 1 | sed 's/.*:"//; s/"$//')
    if [ -n "$transcript" ]; then
      billed=$(bash "$script_dir/usage.sh" --field billed_total "$transcript")
      case "$billed" in '' | *[!0-9]*) ;; *) tokens=$((tokens + billed)); known=1 ;; esac
    fi
  done
  decision=$(cat "$dir"/docs/phases/*.jsonl 2>/dev/null | grep -F '"agents_fw":"phase"' | tail -n 1 |
    sed -n 's/.*"to":"\([a-z-]*\)".*/\1/p')
  [ "$known" -eq 1 ] || tokens=unknown
  rows="$rows$name	${decision:-none}	$calls	${sequence:-none}	$tokens
"
done
[ "$broken" -eq 0 ] || exit 1

printf '%s' "$rows" | awk -F '\t' '
  function modal(a,   k, best) { best = 0; for (k in a) if (a[k] > best) best = a[k]; return best }
  {
    n++; dec[$2]++; seq[$4]++
    split($4, t, ">"); delete u; set = ""
    for (i in t) u[t[i]] = 1
    m = 0; for (k in u) keys[++m] = k
    for (i = 1; i <= m; i++) for (j = i + 1; j <= m; j++) if (keys[j] < keys[i]) { x = keys[i]; keys[i] = keys[j]; keys[j] = x }
    for (i = 1; i <= m; i++) set = set (i > 1 ? "," : "") keys[i]
    sets[set]++
    if ($2 == "done") ok++
    if ($5 == "unknown") unknown = 1; else total += $5
    line[n] = $1 "\t" $2 "\t" $3 "\t" $4
  }
  END {
    printf "runs: %d\nsuccess: %d/%d\n", n, ok, n
    printf "decision_agreement: %.2f\ntool_set_agreement: %.2f\ntool_sequence_agreement: %.2f\n", modal(dec) / n, modal(sets) / n, modal(seq) / n
    if (unknown || !ok) print "billed_tokens_per_success: unknown"
    else printf "billed_tokens_per_success: %d\n", total / ok
    print "run\tdecision\tcalls\tsequence"
    for (i = 1; i <= n; i++) print line[i]
  }'
