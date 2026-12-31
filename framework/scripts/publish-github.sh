#!/usr/bin/env bash
# GitHub side of factory.sh (AUTO-8): push a factory/ branch, keep one PR for it, wait for every check
# of the exact commit, merge with a merge commit (locked_at must stay reachable). Run in the trunk's
# repository, with the human's own git and `gh` credentials.
# usage: publish-github.sh preflight | checks <sha>
#        publish-github.sh check <branch> <sha> <title> | merge <branch> <sha> <title> <trunk sha>
# exit: 0 done, 1 refused (report on stdout), 2 configuration, 3 trunk moved, 4 no verdict, 5 network
set -eu

remote=${AGENTS_FW_REMOTE:-origin}
trunk=${AGENTS_FW_TRUNK:-main}
timeout=${AGENTS_FW_CI_TIMEOUT:-3600}
poll=${AGENTS_FW_CI_POLL:-20}
grace=${AGENTS_FW_CI_GRACE:-180}
rerun_cancelled_enabled=${AGENTS_FW_CI_RERUN_CANCELLED:-1}
pushed_dir=${AGENTS_FW_PUSHED_DIR:-.git/agents-fw-pushed}
tab=$(printf '\t')

stop() { # stop <code> <message>
  printf '%s\n' "$2"
  exit "$1"
}

url=$(git remote get-url "$remote" 2>/dev/null) || stop 2 "no git remote '$remote'"
repo=${AGENTS_FW_GITHUB_REPO:-$(printf '%s' "$url" | sed -E 's#^([a-z]+://)?([^/@]+@)?[^/:]+[:/]([0-9]+/)?##; s#/$##; s#\.git$##')}
case "$repo" in */*/* | /* | */ | '') stop 2 "not a GitHub repository: $url" ;; */*) ;; *) stop 2 "not a GitHub repository: $url" ;; esac
case "$rerun_cancelled_enabled" in 0|1) ;; *) stop 2 'AGENTS_FW_CI_RERUN_CANCELLED must be 0 or 1' ;; esac
command -v gh >/dev/null 2>&1 || stop 2 'the gh command is required (https://cli.github.com), then: gh auth login'

api() { # api <args...>: answer in $answer; a refusal by GitHub stops with 1, anything else is network
  if answer=$(gh api "$@" 2>&1); then return 0; fi
  why=$(printf '%s' "$answer" | tail -c 500)
  case "$why" in
    *'rate limit'* | *'HTTP 429'*) stop 5 "GitHub: $why" ;;
    *'HTTP 4'*) stop 1 "GitHub refused: $why" ;;
    *) stop 5 "GitHub unreachable: $why" ;;
  esac
}

marker() { printf '%s/%s' "$pushed_dir" "$(printf '%s' "$1" | tr / _)"; } # last commit we pushed there

push() { # push <branch> <sha>: overwrite only what the factory itself pushed
  mkdir -p "$pushed_dir"
  if out=$(git push -q --force-with-lease="refs/heads/$1:$(cat "$(marker "$1")" 2>/dev/null || true)" "$remote" "$2:refs/heads/$1" 2>&1); then
    printf '%s\n' "$2" >"$(marker "$1")"
    return 0
  fi
  there=$(git ls-remote "$remote" "refs/heads/$1" 2>/dev/null) || stop 5 "push failed: $out"
  if [ "${there%%"$tab"*}" = "$2" ]; then
    printf '%s\n' "$2" >"$(marker "$1")"
    return 0
  fi
  case "$out" in
    *'stale info'* | *rejected* | *denied* | *declined*) stop 1 "cannot push $1 (someone else changed it, or it is protected): $out" ;;
    *) stop 5 "push failed: $out" ;;
  esac
}

pull_request() { # pull_request <branch> <title>: its number in $number
  api "repos/$repo/pulls?state=open&base=$trunk&head=${repo%%/*}:$1" --jq '.[].number'
  number=$(printf '%s\n' "$answer" | head -n 1)
  [ -z "$number" ] || return 0
  api -X POST "repos/$repo/pulls" -f "title=$2" -f "head=$1" -f "base=$trunk" \
    -f 'body=Delivered by factory.sh: gate, all tests on a fresh clone, held-out tests, then review.' --jq .number
  number=$answer
}

rerun_cancelled() { # only completed runs with canceled jobs and no code failure
  [ "$rerun_cancelled_enabled" = 1 ] && [ ! -e .agents-fw/STOP ] || return 0
  printf '%s\n' "$workflows" | awk -F '\t' '$1 == "completed" && ($2 == "failure" || $2 == "cancelled") {print $3}' |
    while IFS= read -r run_id; do
      case "$run_id" in ''|*[!0-9]*) continue ;; esac
      # Don't turn a permission or connectivity failure on this optional API into red CI.
      run_jobs=$(gh api --paginate "repos/$repo/actions/runs/$run_id/jobs?filter=latest&per_page=100" --jq '.jobs[] | "\(.status)\t\(.conclusion)"' 2>/dev/null) || continue
      printf '%s\n' "$run_jobs" | awk -F '\t' '
        NF != 2 || $1 != "completed" || $2 !~ /^(success|neutral|skipped|cancelled)$/ {bad=1}
        $2 == "cancelled" {cancelled=1}
        END {exit (bad || !cancelled)}' || continue
      [ ! -e .agents-fw/STOP ] || break
      if gh api -X POST "repos/$repo/actions/runs/$run_id/rerun-failed-jobs" >/dev/null 2>&1; then
        printf 'Requested rerun of canceled jobs for workflow %s\n' "$run_id"
      else
        printf 'Could not request rerun of canceled jobs for workflow %s\n' "$run_id"
      fi
    done
}

checks() { # checks <sha>: return only when everything is green
  start=$(date +%s)
  while :; do
    [ ! -e .agents-fw/STOP ] || stop 4 'STOP requested'
    api --paginate "repos/$repo/actions/runs?head_sha=$1&per_page=100" --jq '.workflow_runs[] | "\(.status)\t\(.conclusion)\t\(.id)\t\(.name)"'
    workflows=$answer
    all=$workflows
    api --paginate "repos/$repo/commits/$1/check-runs?per_page=100" --jq '.check_runs[] | "\(.status)\t\(.conclusion)\t\(.id)\t\(.name)"'
    jobs=$answer
    api "repos/$repo/commits/$1/status" --jq '.statuses[] | (if .state == "pending" then "pending" else "completed" end) + "\t\(.state)\t0\t\(.context)"'
    real=$(printf '%s\n%s\n' "$jobs" "$answer" | sed '/^$/d')
    all=$(printf '%s\n%s\n' "$all" "$real" | sed '/^$/d')
    waited=$(($(date +%s) - start))
    if [ -z "$all" ]; then
      [ -n "$(git ls-tree -r --name-only "$1" .github/workflows 2>/dev/null)" ] || return 0 # no CI here
      [ "$waited" -lt "$grace" ] || stop 4 'the repository has workflows but no check started for this commit'
    elif ! printf '%s\n' "$all" | cut -f 1 | grep -qv '^completed$'; then
      break
    fi
    [ "$waited" -lt "$timeout" ] || stop 4 "checks still running after ${timeout}s"
    sleep "$poll"
  done
  bad=$(printf '%s\n' "$all" | awk -F'\t' '$2 !~ /^(success|neutral|skipped)$/ { print $4 ": " $2 }' | sort -u)
  [ ! -e .agents-fw/STOP ] || stop 4 'STOP requested'
  [ -n "$bad" ] || return 0
  # A workflow whose job was cancelled (no runner) says "failure": only a job tells a real failure.
  if ! printf '%s\n' "$real" | cut -f 2 | grep -qvE '^(success|neutral|skipped|cancelled|stale|null)?$'; then
    rerun_cancelled
    stop 4 "checks without a verdict: $bad"
  fi
  printf 'CI is red:\n%s\n' "$bad"
  printf '%s\n' "$jobs" | awk -F'\t' '$2 == "failure" || $2 == "timed_out" { print $3 }' | head -n 3 | while read -r job; do
    gh api "repos/$repo/actions/jobs/$job/logs" 2>/dev/null | tail -n 30 | cut -c 1-300 || true
  done
  exit 1
}

deliver() { # deliver <branch> <sha> <title>
  [ ! -e .agents-fw/STOP ] || stop 4 'STOP requested'
  push "$1" "$2"
  pull_request "$1" "$3"
  checks "$2"
}

trunk_now() { git fetch -q "$remote" "$trunk" 2>/dev/null || stop 5 "cannot fetch $remote/$trunk"; }

usage='usage: publish-github.sh preflight | checks <sha> | check <branch> <sha> <title> | merge <branch> <sha> <title> <trunk sha>'
case "${1:-} $#" in
  'preflight 1')
    api "repos/$repo" --jq '"\(.permissions.push) \(.allow_merge_commit)"'
    [ "${answer%% *}" = true ] || stop 2 "no push right on $repo: gh auth login"
    [ "${answer##* }" = true ] || stop 2 "$repo must allow merge commits (Settings > General > Pull Requests): a squash would lose the locked commits"
    ;;
  'checks 2') checks "$2" ;;
  'check 4') deliver "$2" "$3" "$4" ;;
  'merge 5')
    trunk_now
    if ! git merge-base --is-ancestor "$3" FETCH_HEAD; then # else merged before an interruption
      deliver "$2" "$3" "$4"
      trunk_now # what was tested must be what gets merged
      [ "$(git rev-parse FETCH_HEAD)" = "$5" ] || stop 3 'the trunk moved'
      [ ! -e .agents-fw/STOP ] || stop 4 'STOP requested'
      api -X PUT "repos/$repo/pulls/$number/merge" -f merge_method=merge -f "sha=$3" --jq .merged
    fi
    git push -q "$remote" --delete "$2" >/dev/null 2>&1 || true # GitHub may have removed it already
    [ ! -f "$(marker "$2")" ] || : >"$(marker "$2")"
    ;;
  *) stop 2 "$usage" ;;
esac
