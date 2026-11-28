#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

# --hooks creates .claude/settings.json from the example when absent.
fresh="$TEST_ROOT/fresh"
mkdir -p "$fresh"
bash "$ROOT/init.sh" install "$fresh" --host claude --hooks >"$TEST_ROOT/out"
assert_file "$fresh/.claude/settings.json"
assert_file_contains "$fresh/.claude/settings.json" 'ledger.sh hook'
assert_file_contains "$fresh/.claude/settings.json" 'frame-guard.sh'
assert_file_contains "$fresh/.claude/settings.json" 'session-gauge.sh --pre'
assert_file_contains "$fresh/.claude/settings.json" 'session-gauge.sh --stop'
assert_file_contains "$TEST_ROOT/out" 'created  .claude/settings.json'

# An existing settings file is never edited.
own="$TEST_ROOT/own"
mkdir -p "$own/.claude"
printf '{"permissions":{"allow":["Bash(npm test)"]}}\n' >"$own/.claude/settings.json"
bash "$ROOT/init.sh" install "$own" --host claude --hooks >"$TEST_ROOT/out2"
assert_eq '{"permissions":{"allow":["Bash(npm test)"]}}' "$(cat "$own/.claude/settings.json")" "settings untouched"
assert_file_contains "$TEST_ROOT/out2" 'settings.example.json'

# Without --hooks nothing is created; --hooks needs the claude host.
plain="$TEST_ROOT/plain"
mkdir -p "$plain"
bash "$ROOT/init.sh" install "$plain" --host claude >/dev/null
assert_no_file "$plain/.claude/settings.json"
other="$TEST_ROOT/other"
mkdir -p "$other"
if bash "$ROOT/init.sh" install "$other" --host aider --hooks >/dev/null 2>&1; then
  fail "--hooks accepted without the claude host"
fi

# The hooked scripts are delivered and executable.
for s in ledger.sh frame-guard.sh session-gauge.sh usage.sh phase.sh gate.sh; do
  [ -x "$fresh/.agents-fw/scripts/$s" ] || fail "missing executable $s"
done
