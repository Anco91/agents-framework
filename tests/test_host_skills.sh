#!/usr/bin/env bash
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

reg="$ROOT/framework/standards/skills.md"
rule() { awk -v id="$1" 'index($0, "- **" id " ") == 1 { f = 1 } f && /^$/ { exit } f { print }' "$reg"; }

# The registry exists and is the only door for host skills.
assert_file "$reg"
r=$(rule SKL-1)
assert_contains "$r" 'MUST'
assert_contains "$r" 'Frame'
assert_contains "$r" 'locked test'

# agent-browser: project UI checks only, no credentials, no cloud browser, not a research tool.
r=$(rule SKL-2)
assert_contains "$r" 'agent-browser'
assert_contains "$r" 'localhost'
assert_contains "$r" 'auth'
assert_contains "$r" 'cloud'
assert_contains "$r" 'CTX-7'

# DESIGN.md: one token system (shadcn variables), inspiration without brand copying, no fetch.
r=$(rule SKL-3)
assert_contains "$r" 'DESIGN.md'
assert_contains "$r" 'shadcn'
assert_contains "$r" 'awesome-design-md'
assert_contains "$r" 'brand'
template="$ROOT/framework/templates/DESIGN.md"
assert_file "$template"
for section in 'Visual Theme' 'Color Palette' 'Typography' 'Component Stylings' 'Layout' 'Depth' "Do's and Don'ts" 'Responsive' 'Agent Prompt Guide'; do
  assert_file_contains "$template" "$section"
done

# graphify: experimental until the spike, code-only, no hooks, never replaces the registry.
r=$(rule SKL-4)
assert_contains "$r" 'graphify'
assert_contains "$r" 'experimental'
assert_contains "$r" 'hooks'
assert_contains "$r" 'ARCHITECTURE.md'
assert_contains "$r" 'CTX-2'

# The managed block points to the registry; personal skills never beat the Frame.
assert_file_contains "$ROOT/framework/core.md" 'standards/skills.md'
assert_file_contains "$ROOT/framework/core.md" 'never over the Frame'

# Skills that were reviewed and rejected are not wired anywhere in the delivered framework.
for rejected in napkin hallmark impeccable skill-creator; do
  if grep -rli "$rejected" "$ROOT/framework" "$ROOT/adapters" >/dev/null 2>&1; then
    hits=$(grep -rli "$rejected" "$ROOT/framework" "$ROOT/adapters")
    case "$hits" in *skills.md) grep -q "Rejected" "$reg" || fail "$rejected wired: $hits" ;; *) fail "$rejected wired: $hits" ;; esac
  fi
done
