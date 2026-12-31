#!/usr/bin/env bash
set -eu
TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project
TEST_ROOT=$(cd "$TEST_ROOT" && pwd -P)
mkdir -p "$TEST_ROOT/bin" "$TEST_ROOT/clone"
export PATH="$TEST_ROOT/bin:$PATH" CAPTURE="$TEST_ROOT/args"
export AGENTS_FW_CONTAINER_IMAGE='agent-test:local' AGENTS_FW_MODEL='example/model'
export AGENTS_FW_ROLE=executor AGENTS_FW_SLICE_ID=a AGENTS_FW_ORCHESTRATED=1
export GH_TOKEN='must-not-leak' OPENAI_API_KEY='test-secret'
unset AGENTS_FW_CONTAINER_NETWORK AGENTS_FW_CONTAINER_ENV
cat >"$TEST_ROOT/bin/docker" <<'STUB'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$@" >"$CAPTURE"
cat >"$CAPTURE.prompt"
exit "${STUB_EXIT:-0}"
STUB
chmod +x "$TEST_ROOT/bin/docker"
git_init "$TEST_ROOT/clone"
cd "$TEST_ROOT/clone"
S="$ROOT/framework/scripts/agent-container.sh"
printf 'task\n' >"$TEST_ROOT/prompt"
bash "$S" opencode <"$TEST_ROOT/prompt"
for arg in --read-only --cap-drop ALL no-new-privileges --pull never none --pids-limit --memory --cpus; do
  grep -Fx -- "$arg" "$CAPTURE" >/dev/null || fail "missing $arg"
done
assert_file_contains "$CAPTURE" "type=bind,src=$TEST_ROOT/clone,dst=/workspace"
cmp "$TEST_ROOT/prompt" "$CAPTURE.prompt"
if grep -E 'GH_TOKEN|must-not-leak|OPENAI_API_KEY|test-secret|docker.sock' "$CAPTURE"; then fail 'secret or socket exposed'; fi
AGENTS_FW_CONTAINER_ENV=OPENAI_API_KEY AGENTS_FW_CONTAINER_NETWORK=agent-net bash "$S" codex <"$TEST_ROOT/prompt"
assert_file_contains "$CAPTURE" 'OPENAI_API_KEY'
assert_file_contains "$CAPTURE" 'agent-net'
if grep -q 'test-secret' "$CAPTURE"; then fail 'secret value on argv'; fi
code=0
STUB_EXIT=17 bash "$S" claude <"$TEST_ROOT/prompt" || code=$?
assert_eq 17 "$code"
rm "$CAPTURE"
for net in host container:abc --privileged; do
  if AGENTS_FW_CONTAINER_NETWORK="$net" bash "$S" codex <"$TEST_ROOT/prompt"; then fail "accepted $net"; fi
done
if AGENTS_FW_CONTAINER_ENV=GH_TOKEN bash "$S" codex <"$TEST_ROOT/prompt"; then fail 'accepted GitHub token'; fi
if AGENTS_FW_CONTAINER_IMAGE='' bash "$S" codex <"$TEST_ROOT/prompt"; then fail 'accepted missing image'; fi
mkdir sub
if (cd sub && bash "$S" codex <"$TEST_ROOT/prompt"); then fail 'accepted non-root cwd'; fi
assert_no_file "$CAPTURE"
