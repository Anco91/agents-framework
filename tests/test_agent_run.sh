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
if [ "${1:-}" = login ] && [ "${2:-}" = status ]; then
  [ -z "${OPENAI_API_KEY:-}${CODEX_API_KEY:-}${CODEX_ACCESS_TOKEN:-}" ]
  printf '%s\n' "${STUB_STATUS:-Logged in using ChatGPT}" >&2
  exit "${STUB_STATUS_EXIT:-0}"
fi
if [ "${AGENTS_FW_CODEX_AUTH_MODE:-}" = chatgpt_subscription ]; then
  [ -z "${OPENAI_API_KEY:-}${CODEX_API_KEY:-}${CODEX_ACCESS_TOKEN:-}${OPENAI_BASE_URL:-}" ]
fi
if [ "${AGENTS_FW_CODEX_AUTH_MODE:-}" = api_key ]; then
  [ "${CODEX_API_KEY:-}" = fake-test-key ]
fi
printf '%s\n' "$(basename "$0")" "$PWD" "$AGENTS_FW_ROLE" "$AGENTS_FW_SLICE_ID" "$@" >"$CAPTURE"
if [ "$(basename "$0")" != opencode ]; then cat >"$CAPTURE.prompt"; fi
[ -z "${STUB_ERROR:-}" ] || printf '%s\n' "$STUB_ERROR" >&2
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


# Subscription authentication never runs inference with API keys or an unknown identity.
(
  unset CI GITHUB_ACTIONS RUNNER_ENVIRONMENT
  # shellcheck disable=SC2030 # intentionally isolate the subscription test
  export AGENTS_FW_CODEX_AUTH_MODE=chatgpt_subscription
  export OPENAI_API_KEY=fake-test-key CODEX_API_KEY=fake-test-key CODEX_ACCESS_TOKEN=fake-test-token OPENAI_BASE_URL=fake-url
  bash "$S" codex <prompt
  assert_file_contains "$CAPTURE" 'forced_login_method="chatgpt"'
  assert_file_contains "$CAPTURE" 'model_provider="openai"'
  cmp prompt "$CAPTURE.prompt"
  rm "$CAPTURE"
  code=0
  STUB_STATUS='API key configured - ***' bash "$S" codex <prompt || code=$?
  assert_eq 75 "$code"
  assert_no_file "$CAPTURE"
  code=0
  STUB_STATUS_EXIT=1 bash "$S" codex <prompt || code=$?
  assert_eq 75 "$code"
  assert_no_file "$CAPTURE"
  code=0
  CI=true GITHUB_ACTIONS=true RUNNER_ENVIRONMENT=github-hosted AGENTS_FW_TRUST_PRIVATE_RUNNER=1 AGENTS_FW_REPOSITORY_PRIVATE=true bash "$S" codex <prompt || code=$?
  assert_eq 2 "$code"
  assert_no_file "$CAPTURE"
  code=0
  CI=true GITHUB_ACTIONS=true RUNNER_ENVIRONMENT=self-hosted AGENTS_FW_TRUST_PRIVATE_RUNNER=1 AGENTS_FW_REPOSITORY_PRIVATE=false bash "$S" codex <prompt || code=$?
  assert_eq 2 "$code"
  assert_no_file "$CAPTURE"
  CI=true GITHUB_ACTIONS=true RUNNER_ENVIRONMENT=self-hosted AGENTS_FW_TRUST_PRIVATE_RUNNER=1 AGENTS_FW_REPOSITORY_PRIVATE=true bash "$S" codex <prompt
  assert_file "$CAPTURE"
  code=0
  STUB_EXIT=1 STUB_ERROR=usage_limit_reached bash "$S" codex <prompt || code=$?
  assert_eq 75 "$code"
  code=0
  STUB_EXIT=19 STUB_ERROR='other failure' bash "$S" codex <prompt || code=$?
  assert_eq 19 "$code"
)
(
  unset CODEX_API_KEY OPENAI_API_KEY CODEX_HOME
  # shellcheck disable=SC2031 # independent API-mode test
  export AGENTS_FW_CODEX_AUTH_MODE=api_key CODEX_HOME="$TEST_ROOT/api-home"
  rm -f "$CAPTURE"
  if bash "$S" codex <prompt; then fail 'API mode accepted no explicit key'; fi
  assert_no_file "$CAPTURE"
  OPENAI_API_KEY=fake-test-key bash "$S" codex <prompt
  assert_file_contains "$CAPTURE" 'forced_login_method="api"'
  if grep -q fake-test-key "$CAPTURE"; then fail 'credential leaked to argv'; fi
)
