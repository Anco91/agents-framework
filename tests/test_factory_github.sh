#!/usr/bin/env bash
# The factory on GitHub (29): real git with a bare remote, a fake gh, stub agents.
set -eu

TEST_DIR=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd -- "$TEST_DIR/.." && pwd -P)
# shellcheck source=tests/lib.sh
. "$TEST_DIR/lib.sh"
new_project

export FW="$ROOT/framework" T="$TEST_ROOT" MODE=ok
mkdir -p "$T/bin"

# Agents: the smallest honest slice "<n>-<name>" writes src/<name>.
cat >"$T/stub.sh" <<'EOT'
#!/usr/bin/env bash
set -eu
[ -z "${GH_TOKEN:-}${GITHUB_TOKEN:-}" ] || echo leak >>"$T/leak"
prompt=$(cat)
printf '%s\n' "$1" >>"$T/sessions"
printf '%s\n' "$prompt" >"$T/prompt.$1"
S=.agents-fw/scripts
frame=$(printf '%s\n' "$prompt" | sed -n 's/^Sub-spec: //p' | head -n 1)
id=$(basename "${frame%.md}")
name=${id#*-}
save() { git add -A && git commit --allow-empty -qm "$1" -m "Spec: $frame"; }
case "$1" in
  planner)
    item=$(sed -n 's/^- \[ \] //p' specs/BACKLOG.md | head -n 1)
    n=$(grep -c '^| [0-9]' specs/SPEC_MASTER.md || true)
    awk '!d && /^- \[ \] / { sub(/\[ \]/, "[x]"); d = 1 } { print }' specs/BACKLOG.md >t && mv t specs/BACKLOG.md
    printf '| %02d | `specs/%02d-%s.md` | x | draft | — |\n' $((n + 1)) $((n + 1)) "$item" >>specs/SPEC_MASTER.md
    save 'docs: plan'
    ;;
  advisor)
    sed -e "s/NN-slug/$id/" -e "s/^locked_tests: \[\]/locked_tests:\\
  - tests\/$name.sh/" -e "s/path\/to\/file\.ts/src\/$name/" -e '/path\/to\/existing\.ts/d' \
      -e '/^1\. <observable obligation/s/.*/1. it exists/' .agents-fw/templates/SUB_SPEC.md >"$frame"
    mkdir -p tests
    printf 'grep -qx %s src/%s\n' "$name" "$name" >"tests/$name.sh"
    save 'test: lock'
    sed "s/^locked_at:.*/locked_at: $(git rev-parse HEAD)/" "$frame" >t && mv t "$frame"
    bash $S/phase.sh advance "$frame" framed
    bash $S/phase.sh run-tests "$frame" -- sh run-tests.sh || true
    bash $S/phase.sh advance "$frame" tests-locked
    save 'docs: lock'
    ;;
  executor)
    mkdir -p src
    printf '%s\n' "$name" >"src/$name"
    # The visible tests miss it; the CI does not.
    if [ "$MODE" = red ] && [ ! -e "$T/fixed" ]; then echo ci-red >>"src/$name"; : >"$T/fixed"; fi
    save "feat: $name"
    bash $S/phase.sh finish "$frame" -- sh run-tests.sh
    ;;
  reviewer)
    mkdir -p "${frame%.md}"
    printf 'O1: pass\nVerdict: approve\n' >"${frame%.md}/review.md"
    combined=$(printf '%s\n' "$prompt" | sed -n "s/.*'Combined-SHA: \([0-9a-f]*\)'.*/\1/p")
    if [ -n "$combined" ]; then
      printf 'Combined-SHA: %s\n' "$combined" >>"${frame%.md}/review.md"
    fi
    save 'docs: review'
    ;;
esac
EOT

# gh: answers already in the shape the --jq filters give. State lives in $T/gh and the bare remote.
cat >"$T/bin/gh" <<'EOT'
#!/usr/bin/env bash
set -eu
R="$T/remote.git"
printf '%s\n' "$*" >>"$T/gh.log"
all=" $* "
arg() { printf '%s\n' "$@" | sed -n "s/^$key=//p" | head -n 1; }
[ ! -e "$T/offline" ] || { rm "$T/offline"; echo 'error connecting' >&2; exit 1; }
case "$all" in
  *' -X PUT '*/merge*)
    n=$(printf '%s' "$all" | sed 's#.*/pulls/\([0-9]*\)/merge.*#\1#')
    key=sha; sha=$(arg "$@")
    key=merge_method; [ "$(arg "$@")" = merge ] || { echo 'HTTP 405' >&2; exit 1; }
    branch=$(cat "$T/gh/$n")
    [ "$(git -C "$R" rev-parse "$branch")" = "$sha" ] || { echo 'HTTP 409' >&2; exit 1; }
    rm -rf "$T/m" && git clone -q -b main "$R" "$T/m" 2>/dev/null
    git -C "$T/m" -c user.name=gh -c user.email=g@h merge -q --no-ff -m "Merge #$n" "origin/$branch"
    git -C "$T/m" push -q origin main
    mv "$T/gh/$n" "$T/gh/merged-$n"
    ;;
  *' -X POST '*/pulls*)
    key=head; branch=$(arg "$@")
    n=$(($(find "$T/gh" -type f | wc -l) + 1))
    printf '%s\n' "$branch" >"$T/gh/$n"
    echo "$n"
    ;;
  *'/pulls?'*)
    branch=$(printf '%s' "$all" | sed 's/.*head=[^:]*:\([^& ]*\).*/\1/')
    for f in "$T"/gh/[0-9]*; do [ -f "$f" ] && [ "$(cat "$f")" = "$branch" ] && basename "$f"; done
    exit 0
    ;;
  *'/rerun-failed-jobs'*)
    [ ! -e "$T/rerun-denied" ] || { echo 'HTTP 403' >&2; exit 1; }
    [ ! -e "$T/rerun-recovers" ] || : >"$T/again"
    ;;
  *'/actions/runs/'*'/jobs?'*)
    c=cancelled
    [ "$MODE" != mixed ] || c=failure
    printf 'completed\t%s\n' "$c"
    ;;
  *'/actions/runs?'* | *'/check-runs?'*)
    sha=$(printf '%s' "$all" | sed 's/.*\([0-9a-f]\{40\}\).*/\1/')
    [ "$MODE" != silent ] || exit 0
    c=success
    git -C "$R" grep -q ci-red "$sha" -- src && c=failure
    # Like GitHub: a job without a runner is "cancelled", its workflow is "failure".
    cancel=0
    case "$MODE" in
      cancelled|mixed|stop-cancel) cancel=1 ;;
      final-cancel) if git -C "$R" grep -q 'Verdict: approve' "$sha" -- specs; then cancel=1; fi ;;
    esac
    if [ -e "$T/supervisor-recovers" ] &&
      grep -q "$(printf '\texit\t6\t')" "$T/proj-factory/supervisor.tsv" 2>/dev/null; then
      : >"$T/again"
    fi
    if [ "$cancel" -eq 1 ] && [ ! -e "$T/again" ]; then
      [ "$MODE" != stop-cancel ] || : >"$T/proj/.agents-fw/STOP"
      case "$all" in *check-runs*) c=cancelled ;; *) c=failure ;; esac
    fi
    s=completed
    [ -e "$T/polled-$sha" ] || { [ -n "${all##*check-runs*}" ] || : >"$T/polled-$sha"; s=in_progress; c=null; }
    printf '%s\t%s\t7\tci\n' "$s" "$c"
    ;;
  *'/status '*) ;;
  *'/logs '*) echo 'CI LOG: ci-red found' ;;
  *'/repos/'* | *' repos/'*) printf '%s\n' "${RIGHTS:-true true}" ;;
  *) echo "unexpected: $*" >&2; exit 1 ;;
esac
EOT
chmod +x "$T/bin/gh"

setup() { # setup <mode> <backlog item...>
  MODE=$1
  shift
  rm -rf "$T/proj" "$T/proj-factory" "$T/remote.git" "$T/gh" "$T"/polled-* "$T/fixed" "$T/again" "$T/rerun-recovers" "$T/supervisor-recovers" "$T/rerun-denied" "$T/gh.log" "$T/sessions"
  mkdir -p "$T/gh" "$T/proj/tests" "$T/proj/specs" "$T/proj/.agents-fw" "$T/proj/.github/workflows"
  P="$T/proj"
  cp -R "$FW/scripts" "$FW/templates" "$P/.agents-fw/"
  printf 'on: push\n' >"$P/.github/workflows/ci.yml"
  for item in "$@"; do printf -- '- [ ] %s\n' "$item" >>"$P/specs/BACKLOG.md"; done
  printf '| # | Sub-spec | Outcome | Status | Last |\n|---|---|---|---|---|\n' >"$P/specs/SPEC_MASTER.md"
  # shellcheck disable=SC2016 # expanded by the project's runner
  printf 'set -e\nfor t in tests/*.sh; do [ -f "$t" ] || continue; sh "$t"; done\n' >"$P/run-tests.sh"
  printf '.agents-fw/.state/\n' >"$P/.gitignore"
  git_init "$P"
  git -C "$P" add -A
  git -C "$P" commit -qm 'chore: seed'
  git -C "$P" branch -M main
  git clone -q --bare "$P" "$T/remote.git" 2>/dev/null
  git -C "$P" remote add origin "$T/remote.git"
}
run() { # run <expected exit> [args...]
  want=$1
  shift
  got=0
  (
    cd "$P"
    export PATH="$T/bin:$PATH" GH_TOKEN=secret GITHUB_TOKEN=secret AGENTS_FW_GITHUB_REPO=o/r
    export AGENTS_FW_PLANNER_CMD="bash '$T/stub.sh' planner" AGENTS_FW_ADVISOR_CMD="bash '$T/stub.sh' advisor"
    export AGENTS_FW_EXECUTOR_CMD="bash '$T/stub.sh' executor" AGENTS_FW_REVIEWER_CMD="bash '$T/stub.sh' reviewer"
    # shellcheck disable=SC2016 # expanded by the factory
    export AGENTS_FW_TEST_CMD='[ -z "${GH_TOKEN:-}" ] && sh run-tests.sh' AGENTS_FW_RETRY_WAIT=0
    export AGENTS_FW_LEGACY_UNAPPROVED=1
    export AGENTS_FW_CI_POLL=0 AGENTS_FW_CI_GRACE=1 AGENTS_FW_CI_RETRY_WAIT=0
    export AGENTS_FW_CI_RETRIES=${AGENTS_FW_CI_RETRIES:-0}
    if [ "${1:-}" = supervise ]; then
      shift
      bash .agents-fw/scripts/factory-supervisor.sh run "$@"
    else
      bash .agents-fw/scripts/factory.sh "$@"
    fi
  ) >"$T/out" 2>&1 || got=$?
  [ "$got" = "$want" ] || fail "$MODE: expected exit $want, got $got: $(tail -n 30 "$T/out")"
}
on_github() { git -C "$T/remote.git" show "main:src/$1" 2>/dev/null || true; }
sessions() { grep -c "^$1\$" "$T/sessions" || true; }

# 1. Refused before any session.
setup ok a
export RIGHTS='false true'
run 2 run
export RIGHTS='true false'
run 2 run
assert_file_contains "$T/out" 'merge commits'
unset RIGHTS
git -C "$P" remote remove origin
run 2 run
assert_no_file "$T/sessions"

# 2, 7. Two features, one PR per plan and slice, merged there; the local trunk follows.
setup ok a b
run 0 run
assert_eq a "$(on_github a)" 'a is merged on GitHub'
assert_eq b "$(on_github b)" 'b is merged on GitHub'
assert_eq "$(git -C "$T/remote.git" rev-parse main)" "$(git -C "$P" rev-parse main)" 'the local trunk follows'
assert_eq 4 "$(find "$T/gh" -name 'merged-*' | wc -l | tr -d ' ')" 'one PR per plan and slice'
assert_eq main "$(git -C "$T/remote.git" for-each-ref --format='%(refname:short)' refs/heads)" 'merged branches are removed'
locked=$(sed -n 's/^locked_at: //p' "$P/specs/01-a.md")
git -C "$P" merge-base --is-ancestor "$locked" main || fail 'locked_at is unreachable after the merge'
assert_no_file "$T/leak"

# 3. Red CI: back to the Executor with the log.
setup red a
run 0 run
assert_eq a "$(on_github a)" 'fixed after a red CI'
assert_eq 2 "$(sessions executor)" 'the Executor gets a second session'
assert_file_contains "$T/prompt.executor" 'CI LOG: ci-red found'
! grep -q rerun-failed-jobs "$T/gh.log" || fail 'real red CI was retried as infrastructure'

# 3. Cancelled or missing checks are never green; retry needs no new LLM.
setup silent a
run 6 run
assert_eq '' "$(git -C "$T/remote.git" log --format=%s --grep='Merge #' main)" 'nothing merged without a check'
assert_no_file "$T/proj-factory/parked/plan"
setup cancelled a
run 6 run
assert_file_contains "$T/out" 'cancelled'
assert_eq 1 "$(sessions planner)" 'plan retained on suspension'
assert_no_file "$T/proj-factory/parked/plan"
: >"$T/again"
run 0 run
assert_eq a "$(on_github a)" 'run reads the checks again'
assert_eq 1 "$(sessions planner)" 'no repeated plan after resumption'

# Re-run only a workflow whose jobs have no true failure.
setup cancelled a
: >"$T/rerun-recovers"
AGENTS_FW_CI_RETRIES=1 run 0 run
assert_eq a "$(on_github a)" 'automatic retry recovered'
assert_eq 1 "$(sessions planner)" 'rerun used no additional model session'
assert_eq 1 "$(grep -c rerun-failed-jobs "$T/gh.log")" 'only one rerun'
setup cancelled a
: >"$T/supervisor-recovers"
AGENTS_FW_SUPERVISOR_RETRIES=1 AGENTS_FW_SUPERVISOR_RETRY_WAIT=0 run 0 supervise
assert_eq a "$(on_github a)" 'supervisor resumes suspended CI'
assert_eq 1 "$(sessions planner)" 'supervisor never repeats the plan'
assert_no_file "$T/proj-factory/supervisor-lock"
setup mixed a
run 6 run
! grep -q rerun-failed-jobs "$T/gh.log" || fail 'workflow with a real failure was rerun'
setup cancelled a
: >"$T/rerun-denied"
run 6 run
assert_eq 1 "$(sessions planner)" 'rerun permission failure did not call a model'
assert_no_file "$T/proj-factory/parked/plan"

setup cancelled a
AGENTS_FW_CI_RERUN_CANCELLED=0 run 6 run
! grep -q rerun-failed-jobs "$T/gh.log" || fail 'rerun was explicitly disabled'
setup stop-cancel a
run 0 run
! grep -q rerun-failed-jobs "$T/gh.log" || fail 'STOP permitted a rerun'
assert_eq '' "$(git -C "$T/remote.git" log --format=%s --grep='Merge #' main)" 'STOP prevented merge'

# Completed combined review survives external CI suspension and identical trunk.
setup final-cancel a
run 4 run --max 3
git clone -q "$T/remote.git" "$T/combined-$$" 2>/dev/null
echo hi >"$T/combined-$$/note"
git -C "$T/combined-$$" add note
git -C "$T/combined-$$" -c user.name=o -c user.email=o@o commit -qm 'docs: note'
git -C "$T/combined-$$" push -q origin main
run 6 run
assert_eq 2 "$(sessions reviewer)" 'initial and combined review completed'
assert_no_file "$T/proj-factory/parked/01-a"
: >"$T/again"
run 0 run
assert_eq a "$(on_github a)" 'combined commit published after resumption'
assert_eq 2 "$(sessions reviewer)" 'no repeat paid review on unchanged combination'

# A changed trunk invalidates the previously validated publication checkpoint.
setup final-cancel a
run 6 run
assert_eq 1 "$(sessions reviewer)" 'initial review completed before suspension'
git clone -q "$T/remote.git" "$T/changed-$$" 2>/dev/null
echo hi >"$T/changed-$$/note"
git -C "$T/changed-$$" add note
git -C "$T/changed-$$" -c user.name=o -c user.email=o@o commit -qm 'docs: note'
git -C "$T/changed-$$" push -q origin main
: >"$T/again"
run 0 run
assert_eq a "$(on_github a)" 'published on changed trunk'
assert_eq 2 "$(sessions reviewer)" 'new combined review required when trunk changes'

# 4, 8. Someone pushes to the trunk meanwhile; the network drops once; no second PR.
setup moved a
run 4 run --max 3
git clone -q "$T/remote.git" "$T/other-$$" 2>/dev/null
echo hi >"$T/other-$$/note"
git -C "$T/other-$$" add note
git -C "$T/other-$$" -c user.name=o -c user.email=o@o commit -qm 'docs: note'
git -C "$T/other-$$" push -q origin main
: >"$T/offline"
run 0 run
assert_eq a "$(on_github a)" 'merged on the moved trunk'
git -C "$P" cat-file -e main:note || fail 'the remote commit was not pulled'
assert_eq 1 "$(grep -c 'POST.*head=factory/01-a' "$T/gh.log")" 'one PR for the slice'

# Local commits that were never pushed are not published silently.
setup unpushed a
echo x >"$P/x"
git -C "$P" add x
git -C "$P" commit -qm 'wip: mine'
run 2 run
assert_file_contains "$T/out" 'not pushed'

# 6. A branch the factory did not push is not overwritten.
setup foreign a
git -C "$P" push -q origin main:refs/heads/factory/plan
git -C "$P" commit -q --allow-empty -m other
git -C "$P" push -q origin main:refs/heads/factory/plan
git -C "$P" reset -q --hard HEAD~1
run 3 run
assert_file_contains "$T/out" 'factory/plan'
assert_eq other "$(git -C "$T/remote.git" log -1 --format=%s factory/plan)" 'the foreign branch is intact'
