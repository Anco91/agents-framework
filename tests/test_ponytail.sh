#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

# The managed block loads the host ponytail skill and points to its precedence rule.
assert_file_contains "$ROOT/framework/core.md" 'ponytail'
assert_file_contains "$ROOT/framework/core.md" 'ROLE-12'

# ROLE-12: Frame, locked tests and sub-spec win; ultra is Advisor-only; review is additive.
assert_file_contains "$ROOT/framework/rules/roles.md" 'ROLE-12 MUST'
rule=$(awk '/^- \*\*ROLE-12 /{f=1} f&&/^$/{exit} f{print}' "$ROOT/framework/rules/roles.md")
assert_contains "$rule" 'Frame'
assert_contains "$rule" 'locked test'
assert_contains "$rule" 'ultra'
assert_contains "$rule" 'ponytail-review'
assert_contains "$rule" 'shortcut:'

# Claude adapter loads it; no vendored copy of the skill in the framework.
assert_file_contains "$ROOT/adapters/claude/CLAUDE.md" 'ponytail'
if find "$ROOT/framework" "$ROOT/adapters" -name SKILL.md -path '*ponytail*' | grep . >/dev/null; then
  fail "ponytail skill must not be vendored"
fi

# A fresh install delivers the managed block with the ponytail line.
proj="$TEST_ROOT/proj"
mkdir -p "$proj"
bash "$ROOT/init.sh" install "$proj" >/dev/null
assert_file_contains "$proj/AGENTS.md" 'ponytail'
