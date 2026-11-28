#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

proj="$TEST_ROOT/proj"
mkdir -p "$proj"
git_init "$proj"
bash "$ROOT/init.sh" install "$proj" --host claude >/dev/null
cd "$proj"
S=.agents-fw/scripts
frame=openspec/changes/c1/frame.md
mkdir -p openspec/changes/c1 src tests
commit() { git add -A && git commit -qm "$1" -m 'Spec: openspec/changes/c1/frame.md'; }
must_fail() { # must_fail <needle> <cmd...>
  needle=$1
  shift
  if "$@" >"$TEST_ROOT/out" 2>&1; then fail "accepted: $*"; fi
  assert_file_contains "$TEST_ROOT/out" "$needle"
}
{
  printf -- '---\nid: c1\nstatus: draft\nphase: draft\ntier: small\nlocked_at:\n'
  printf 'locked_tests:\n  - tests/c1_test.sh\n---\n\n## Obligations\n\n1. a prints a.\n2. a exits 0.\n\n'
  printf '## Frame\n\n### Create\n\n`src/a.sh`.\n\n### Forbidden\n\n- Anything else.\n'
} >"$frame"
printf '[ -f src/a.sh ]\n' >tests/c1_test.sh
commit 'chore: seed'
git branch -q -M main
git checkout -q -b feat/c1
bash $S/phase.sh advance "$frame" framed >/dev/null
sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
bash $S/phase.sh run-tests "$frame" -- sh tests/c1_test.sh >/dev/null 2>&1 || true
bash $S/phase.sh advance "$frame" tests-locked >/dev/null
commit 'test: lock'
base=$(git rev-parse HEAD)
bash $S/phase.sh advance "$frame" executing >/dev/null
printf 'echo a\n' >src/a.sh
commit 'feat: a'
bash $S/phase.sh check-diff "$frame" >/dev/null
bash $S/gate.sh "$frame" --base "$base" >/dev/null

# 1. The Executor cannot widen the Frame, re-lock tests or drop obligations.
sed 's/^`src\/a.sh`\.$/`src\/a.sh`, `src\/evil.sh`./' "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
printf 'x\n' >src/evil.sh
commit 'feat: widen'
must_fail 'Frame contract' bash $S/phase.sh check-diff "$frame"
must_fail 'Frame contract' bash $S/gate.sh "$frame" --base "$base"
git reset -q --hard HEAD~1

printf '# weakened\n' >>tests/c1_test.sh
commit 'test: weaken'
sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
commit 'chore: relock'
must_fail 'Frame contract' bash $S/phase.sh check-diff "$frame"
git reset -q --hard HEAD~2

sed '/^2\. a exits 0\.$/d' "$frame" >"$frame.tmp" && mv "$frame.tmp" "$frame"
commit 'chore: drop obligation'
must_fail 'Frame contract' bash $S/phase.sh check-diff "$frame"
git reset -q --hard HEAD~1

# 2. Framework files are not exempt from the block check; MANIFEST pins them.
printf '\n# patched\n' >>.agents-fw/scripts/test-lock.sh
commit 'chore: patch guard'
must_fail '.agents-fw/scripts/test-lock.sh' bash $S/phase.sh check-diff "$frame"
must_fail 'MANIFEST' bash $S/gate.sh "$frame" --base "$base"
git reset -q --hard HEAD~1
mkdir -p .agents-fw/.state .agents-fw/runs
printf 'x\n' >.agents-fw/.state/scratch
bash $S/phase.sh check-diff "$frame" >/dev/null

# 3. Hooks resolve the project from CLAUDE_PROJECT_DIR, not the hook's cwd.
mkdir -p "$TEST_ROOT/elsewhere"
(cd "$TEST_ROOT/elsewhere" && printf '{"session_id":"h1","hook_event_name":"Stop"}' |
  CLAUDE_PROJECT_DIR="$proj" bash "$proj/$S/ledger.sh" hook)
assert_file "$proj/.agents-fw/runs/h1.jsonl"
assert_no_file "$TEST_ROOT/elsewhere/.agents-fw/runs/h1.jsonl"
assert_file_contains .agents-fw/adapters/claude/settings.example.json '$CLAUDE_PROJECT_DIR'

# 4. usage.sh finds the message id anywhere, sums several transcripts, context from the first.
out=$(bash $S/usage.sh "$TEST_DIR/fixtures/transcript.jsonl" "$TEST_DIR/fixtures/subagent.jsonl")
assert_contains "$out" 'messages: 3'
assert_contains "$out" 'billed_total: 2818'
assert_contains "$out" 'context: 1205'

# 5. seal counts subagent transcripts next to the main one, and SubagentStop paths.
t="$TEST_ROOT/t"
mkdir -p "$t/main/subagents"
cp "$TEST_DIR/fixtures/transcript.jsonl" "$t/main.jsonl"
cp "$TEST_DIR/fixtures/subagent.jsonl" "$t/main/subagents/agent-1.jsonl"
printf '{"session_id":"s5","transcript_path":"%s","hook_event_name":"Stop"}' "$t/main.jsonl" | bash $S/ledger.sh hook
trailer=$(bash $S/ledger.sh seal s5)
case "$trailer" in "Run: s5@"????????????) ;; *) fail "seal trailer names the session: $trailer" ;; esac
assert_file_contains docs/runs/s5.summary 'session: s5'
assert_file_contains docs/runs/s5.summary 'billed_total: 2818'
assert_file_contains .agents-fw/adapters/claude/settings.example.json 'SubagentStop'
