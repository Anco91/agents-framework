#!/usr/bin/env bash
# Optional Docker execution of a built-in adapter. The caller supplies a trusted local image.
set -efu
die() { printf 'agent-container: %s\n' "$*" >&2; exit 2; }
[ "$#" -eq 1 ] || die 'usage: agent-container.sh <codex|claude|opencode>'
host=$1
case "$host" in codex|claude|opencode) ;; *) die "unknown host: $host" ;; esac
image=${AGENTS_FW_CONTAINER_IMAGE:-}
case "$image" in ''|-*|*[[:space:]]*) die 'set AGENTS_FW_CONTAINER_IMAGE to a trusted local image' ;; esac
network=${AGENTS_FW_CONTAINER_NETWORK:-none}
case "$network" in host|''|-*|*[!A-Za-z0-9_.-]*) die 'choose none, bridge or a dedicated Docker network' ;; esac
root=$(git rev-parse --show-toplevel 2>/dev/null) || die 'not a git repository'
cwd=$(pwd -P)
[ "$cwd" = "$root" ] && [ -d .git ] && [ ! -L .git ] || die 'run from the root of a standalone clone'
case "$root" in *','*|*$'\n'*) die 'unsupported clone path' ;; esac
uid=$(id -u)
gid=$(id -g)
[ "$uid" != 0 ] || die 'run the factory as an unprivileged user'
command -v docker >/dev/null 2>&1 || die 'Docker is required'
# Docker receives only explicit environment names, not values on its argument list.
set -- run --rm --interactive --pull never --init --read-only --cap-drop ALL \
  --security-opt no-new-privileges --user "$uid:$gid" --network "$network" \
  --pids-limit "${AGENTS_FW_CONTAINER_PIDS:-256}" --memory "${AGENTS_FW_CONTAINER_MEMORY:-4g}" \
  --cpus "${AGENTS_FW_CONTAINER_CPUS:-2}" --tmpfs /tmp:rw,nosuid,nodev \
  --mount "type=bind,src=$root,dst=/workspace" --workdir /workspace \
  --env HOME=/tmp/agent-home --env AGENTS_FW_MODEL --env AGENTS_FW_ROLE \
  --env AGENTS_FW_SLICE_ID --env AGENTS_FW_ORCHESTRATED --env AGENTS_FW_TOOL_LIMIT
# The operator explicitly enables provider credentials/endpoint variables. No wildcard env import.
# shellcheck disable=SC2086 # a space-separated list of names; globbing is disabled
for name in ${AGENTS_FW_CONTAINER_ENV:-}; do
  case "$name" in
    ''|[0-9]*|*[!A-Za-z0-9_]*) die "invalid environment name: $name" ;;
    GH_*|GITHUB_*|GIT_*|SSH_*|DOCKER_*|AWS_*|AZURE_*|GOOGLE_APPLICATION_CREDENTIALS)
      die "publication/cloud credential not allowed: $name" ;;
    *_API_KEY|*_API_TOKEN|*_BASE_URL|*_API_BASE|*_HOST) set -- "$@" --env "$name" ;;
    *) die "not a provider variable: $name" ;;
  esac
done
exec docker "$@" --entrypoint /bin/bash "$image" -c \
  'mkdir -p "$HOME"; exec bash .agents-fw/scripts/agent-run.sh "$1"' _ "$host"
