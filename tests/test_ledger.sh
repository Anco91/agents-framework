#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

ledger="$ROOT/framework/scripts/ledger.sh"
proj="$TEST_ROOT/proj"
mkdir -p "$proj"
cd "$proj"
zeros=0000000000000000000000000000000000000000000000000000000000000000

event() { # event <session> <event-name> [tool]
  printf '{"session_id":"%s","hook_event_name":"%s","tool_name":"%s",\n "tool_input":{"file_path":"a.txt"}}' \
    "$1" "$2" "${3:-Read}"
}

# 1. Append three events; multi-line input is minified; first prev is zeros.
event s1 PreToolUse | bash "$ledger" hook
event s1 PostToolUse | bash "$ledger" hook
event s1 Stop | bash "$ledger" hook
run=.agents-fw/runs/s1.jsonl
assert_file "$run"
assert_eq 3 "$(awk 'END { print NR }' "$run")" "one line per event"
assert_file_contains "$run" "\"seq\":1,"
assert_file_contains "$run" "\"prev\":\"$zeros\""
assert_file_contains "$run" '"ev":{"session_id":"s1","hook_event_name":"Stop"'
assert_file .agents-fw/runs/.gitignore
assert_file_contains .agents-fw/runs/.gitignore '*'

# 2. Verify an intact chain; head matches.
out=$(bash "$ledger" verify s1)
head=$(bash "$ledger" head s1)
assert_eq "OK 3 $head" "$out" "verify output"
assert_eq 64 "${#head}" "head is a sha256"

# 3. Tamper, delete and reorder are detected.
cp "$run" "$TEST_ROOT/orig"
sed -n 1p "$TEST_ROOT/orig" >"$run.tmp"; sed -n 2p "$TEST_ROOT/orig" | sed 's/a\.txt/b.txt/' >>"$run.tmp"; sed -n 3p "$TEST_ROOT/orig" >>"$run.tmp"; mv "$run.tmp" "$run"
if bash "$ledger" verify s1 >"$TEST_ROOT/v.out" 2>&1; then fail "tampered line accepted"; fi
assert_file_contains "$TEST_ROOT/v.out" 'seq 3'
sed 2d "$TEST_ROOT/orig" >"$run"
if bash "$ledger" verify s1 >/dev/null 2>&1; then fail "deleted line accepted"; fi
{ sed -n 2p "$TEST_ROOT/orig"; sed -n 1p "$TEST_ROOT/orig"; sed -n 3p "$TEST_ROOT/orig"; } >"$run"
if bash "$ledger" verify s1 >/dev/null 2>&1; then fail "reordered lines accepted"; fi
cp "$TEST_ROOT/orig" "$run"
bash "$ledger" verify s1 >/dev/null

# 4. Large payload is truncated but keeps its hash and event names.
big=$(awk 'BEGIN { for (i = 0; i < 300; i++) printf "xxxxxxxxxx" }')
printf '{"session_id":"s2","hook_event_name":"PostToolUse","tool_name":"Read","tool_response":"%s"}' "$big" |
  AGENTS_FW_LEDGER_MAX=1000 bash "$ledger" hook
assert_file_contains .agents-fw/runs/s2.jsonl '"truncated":true'
assert_file_contains .agents-fw/runs/s2.jsonl '"hook_event_name":"PostToolUse"'
assert_file_contains .agents-fw/runs/s2.jsonl '"tool_name":"Read"'
if grep -F xxxxxxxxxxxxxxxxxxxx .agents-fw/runs/s2.jsonl >/dev/null; then fail "payload not truncated"; fi

# 5. Missing or unsafe session id falls back to default; non-object payload becomes a string.
printf '{"hook_event_name":"Stop"}' | bash "$ledger" hook
printf '{"session_id":"../x","hook_event_name":"Stop"}' | bash "$ledger" hook
assert_eq 2 "$(awk 'END { print NR }' .agents-fw/runs/default.jsonl)" "default session"
printf 'not "json"' | bash "$ledger" hook
assert_file_contains .agents-fw/runs/default.jsonl '"ev":"not \"json\""'
bash "$ledger" verify default >/dev/null

# 6. Framework events via append; invalid object refused.
bash "$ledger" append s1 '{"agents_fw":"phase","to":"framed"}'
assert_file_contains "$run" '"ev":{"agents_fw":"phase","to":"framed"}'
if bash "$ledger" append s1 'oops' 2>/dev/null; then fail "append accepted a non-object"; fi
bash "$ledger" verify s1 >/dev/null

# 7. Concurrent hooks are serialized.
i=0
while [ "$i" -lt 12 ]; do
  event s3 PostToolUse | bash "$ledger" hook &
  i=$((i + 1))
done
wait
assert_eq 12 "$(awk 'END { print NR }' .agents-fw/runs/s3.jsonl)" "parallel appends"
bash "$ledger" verify s3 >/dev/null

# 8. Seal writes a summary and prints the Run trailer.
trailer=$(bash "$ledger" seal s1)
head=$(bash "$ledger" head s1)
short=$(printf '%s' "$head" | cut -c1-12)
assert_eq "Run: s1@$short" "$trailer" "seal trailer"
summary=docs/runs/s1.summary
assert_file "$summary"
assert_file_contains "$summary" "head: $head"
assert_file_contains "$summary" 'events: 4'
assert_file_contains "$summary" 'PostToolUse: 1'
assert_file_contains "$summary" 'Read: 3'
cp "$run" "$TEST_ROOT/sealed"
sed '1s/Read/Grep/' "$TEST_ROOT/sealed" >"$run"
if bash "$ledger" seal s1 >/dev/null 2>&1; then fail "seal accepted a broken chain"; fi
cp "$TEST_ROOT/sealed" "$run"

# 9. Symlinked runs directory is refused; hook mode never exits 2.
other="$TEST_ROOT/other"
mkdir -p "$other/.agents-fw" "$TEST_ROOT/elsewhere"
ln -s "$TEST_ROOT/elsewhere" "$other/.agents-fw/runs"
cd "$other"
status=0
event s4 Stop | bash "$ledger" hook 2>/dev/null || status=$?
assert_eq 1 "$status" "symlinked runs dir refused with exit 1"
assert_no_file "$TEST_ROOT/elsewhere/s4.jsonl"

# 10. Usage error.
if bash "$ledger" bogus >/dev/null 2>&1; then fail "unknown command accepted"; fi
