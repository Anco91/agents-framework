#!/usr/bin/env bash
# Factory command adapter. The caller configures authentication, tool permissions and isolation.
# Usage: AGENTS_FW_MODEL=<id> agent-run.sh <codex|claude|opencode> <prompt.txt
# Reserved exit 75: authentication/quota pause; never select another provider automatically.
set -eu
die() { printf 'agent-run: %s\n' "$*" >&2; exit 2; }
[ "$#" -eq 1 ] || die 'usage: agent-run.sh <codex|claude|opencode>'
host=$1
case "$host" in codex|claude|opencode) ;; *) die "unknown host: $host" ;; esac
model=${AGENTS_FW_MODEL:-}
case "$model" in ''|-*) die 'set AGENTS_FW_MODEL to an explicit model identifier' ;; esac
case "$model" in *$'\n'*|*$'\r'*) die 'invalid model identifier' ;; esac
command -v "$host" >/dev/null 2>&1 || die "$host is not installed or not on PATH"
pause() { printf 'agent-run: provider paused (%s)\n' "$1" >&2; exit 75; }
codex_subscription() {
  # Only an explicitly trusted private self-hosted GitHub runner can opt in to CI.
  if [ "${CI:-}" != "" ] || [ "${GITHUB_ACTIONS:-}" = true ]; then
    [ "${GITHUB_ACTIONS:-}" = true ] && [ "${RUNNER_ENVIRONMENT:-}" = self-hosted ] &&
      [ "${AGENTS_FW_TRUST_PRIVATE_RUNNER:-}" = 1 ] && [ "${AGENTS_FW_REPOSITORY_PRIVATE:-}" = true ] ||
      die 'subscription authentication requires a trusted local or private self-hosted runner'
  fi
  unset OPENAI_API_KEY CODEX_API_KEY CODEX_ACCESS_TOKEN OPENAI_BASE_URL
  # Only accept a verified subscription identity; never read auth.json.
  status=$(codex login status 2>&1) || pause authentication
  printf '%s\n' "$status" | grep -qx 'Logged in using ChatGPT' || pause authentication
  log=$(mktemp "${TMPDIR:-/tmp}/agents-fw-codex.XXXXXX")
  trap 'rm -f -- "$log"' EXIT
  code=0
  codex -a never exec --sandbox workspace-write -c 'model_provider="openai"' \
    -c 'forced_login_method="chatgpt"' --model "$model" - 2>"$log" || code=$?
  cat "$log" >&2
  if [ "$code" -ne 0 ] && grep -Eiq 'usage_limit_reached|insufficient_quota|credit_balance_exhausted|quota exceeded|hit your usage limit|usage limit reached|not logged in|401 Unauthorized|authentication failed|invalid_api_key' "$log"; then
    pause quota_or_authentication
  fi
  exit "$code"
}
case "$host" in
  codex)
    case "${AGENTS_FW_CODEX_AUTH_MODE:-configured}" in
      configured) exec codex -a never exec --sandbox workspace-write --model "$model" - ;;
      chatgpt_subscription) codex_subscription ;;
      api_key)
        [ -n "${CODEX_HOME:-}" ] || die 'set a dedicated CODEX_HOME for API authentication'
        key=${CODEX_API_KEY:-${OPENAI_API_KEY:-}}
        [ -n "$key" ] || die 'API authentication requires an explicit key'
        unset CODEX_ACCESS_TOKEN OPENAI_BASE_URL OPENAI_API_KEY
        export CODEX_API_KEY="$key"
        exec codex -a never exec --sandbox workspace-write -c 'model_provider="openai"' \
          -c 'forced_login_method="api"' --model "$model" -
        ;;
      *) die 'unknown Codex authentication mode' ;;
    esac
    ;;
  claude)
    # dontAsk rejects unapproved operations instead of prompting. Configure narrowly scoped
    # allowed tools in the trusted host configuration; do not bypass the permission system.
    exec claude -p --permission-mode dontAsk --model "$model" 'Follow the task supplied on stdin.'
    ;;
  opencode)
    # Use a private service: no reused shared session, model or workspace.
    # OpenCode accepts a positional message; keep it a single argument, never shell code.
    prompt=$(cat)
    [ -n "$prompt" ] || die 'empty prompt'
    exec opencode run --standalone --model "$model" -- "$prompt"
    ;;
esac
