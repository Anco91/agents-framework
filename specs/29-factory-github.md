---
id: 29-factory-github
status: done
branch: feat/29-factory-github
tier: medium
locked_at: fede6bfd56c28d03f7bd362ed8ffce656a5dc019
locked_tests:
  - tests/test_factory.sh
  - tests/test_factory_github.sh
---

# 29 — The factory pushes and merges on GitHub

Master: `specs/SPEC_MASTER.md` · Rules: AUTO-7, AUTO-8, GIT-4, GIT-7

## Goal

A slice is delivered when it is merged on GitHub, not when it is merged on one machine.

## Acceptance criteria

1. Default mode is GitHub: without a remote or push rights, `run` stops before any session (exit 2).
   `AGENTS_FW_PUBLISH=local` keeps the previous behaviour.
2. Each plan and slice is pushed on a `factory/<id>` branch, gets one PR and is merged by GitHub once
   every check of its exact commit is green. The local trunk then follows. No direct push to the trunk.
3. Red CI before the review goes back to the Executor with the job log. A cancelled or missing run is
   inconclusive: the row is parked with its PR, never merged. `retry` reads the checks again.
4. Commits pushed to the trunk by others are pulled first, and tested together with the slice.
5. Merge commits only: `locked_at` must stay reachable.
6. A `factory/` branch is overwritten only when it still holds what the factory pushed.
7. `GH_TOKEN` and `GITHUB_TOKEN` never reach an agent or a test command.
8. A network failure waits and retries; an interruption resumes without a second PR.

## Frame

Create: `framework/scripts/publish-github.sh`, `tests/test_factory_github.sh`.
Modify: `framework/scripts/factory.sh`, `tests/test_factory.sh` (local mode, re-locked: the default
changed at the human's request), `framework/rules/autonomy.md`, `docs/guide-utilisation.md`,
`README.md`, `CHANGELOG.md`.

Forbidden: other tests; line budgets; force-push to the trunk; merging on anything but green.

## Handoffs
