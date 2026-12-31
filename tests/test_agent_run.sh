#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
cd "$TEST_ROOT"
mkdir bin
export PATH="$TEST_ROOT/bin:$PATH"
export CAPTURE="$TEST_ROOT/capture" AGENTS_FW_ROLE=executor AGENTS_FW_SLICE_ID=01-a
export AGENTS_FW_MODEL='provider/model with spaces'
export AGENTS_FW_ORCHESTRATED=1
S="$ROOT/framework/scripts/agent-run.sh"
cat >bin/cli <<'STUB'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$(basename "$0")" "$PWD" "$AGENTS_FW_ROLE" "$AGENTS_FW_SLICE_ID" "$@" >"$CAPTURE"
if [ "$(basename "$0")" != opencode ]; then cat >"$CAPTURE.prompt"; fi
exit "${STUB_EXIT:-0}"
STUB
chmod +x bin/cli
for host in codex claude opencode; do ln -s cli "bin/$host"; done
printf '%s\n' 'literal $(touch SHOULD_NOT_EXIST) `echo hi` "quoted"' 'line 2' >prompt
bash "$S" codex <prompt
assert_file_contains "$CAPTURE" 'workspace-write'
assert_file_contains "$CAPTURE" 'never'
assert_file_contains "$CAPTURE" "$AGENTS_FW_MODEL"
assert_file_contains "$CAPTURE" "$TEST_ROOT"
cmp prompt "$CAPTURE.prompt"
bash "$S" claude <prompt
assert_file_contains "$CAPTURE" 'dontAsk'
assert_file_contains "$CAPTURE" "$AGENTS_FW_MODEL"
cmp prompt "$CAPTURE.prompt"
bash "$S" opencode <prompt
assert_file_contains "$CAPTURE" 'standalone'
assert_file_contains "$CAPTURE" "$AGENTS_FW_MODEL"
assert_file_contains "$CAPTURE" 'literal $(touch SHOULD_NOT_EXIST)'
assert_no_file SHOULD_NOT_EXIST
code=0
STUB_EXIT=19 bash "$S" codex <prompt || code=$?
assert_eq 19 "$code"
rm "$CAPTURE"
if AGENTS_FW_MODEL='' bash "$S" codex <prompt; then fail 'missing model accepted'; fi
if AGENTS_FW_MODEL='--dangerous' bash "$S" codex <prompt; then fail 'option-like model accepted'; fi
if bash "$S" unknown <prompt; then fail 'unknown host accepted'; fi
assert_no_file "$CAPTURE"
