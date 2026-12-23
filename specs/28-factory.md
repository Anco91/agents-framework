---
id: 28-factory
status: in-progress
branch: feat/28-factory
tier: medium
locked_at:
locked_tests:
  - tests/test_factory.sh
---

# 28 — Software factory: one command, no session to open by hand

Master: `specs/SPEC_MASTER.md` · Rules: AUTO-7, AUTO-8, SES-4, SES-9, GIT-7, TEST-9

## Goal

A running session cannot replace itself, so the program that opens sessions lives outside them. The
human writes features in `specs/BACKLOG.md`, runs `factory.sh run` once and gets merged slices.

## Acceptance criteria

1. An empty master and one backlog line end as a `done` row merged in the trunk, with one fresh
   session per role and no input. A second line is delivered without breaking the first.
2. Sessions run in a throw-away clone. The trunk moves only after the factory itself has run the
   gate, the full tests and the sealed holdouts. An agent's claim is never enough.
3. A slice that touches an integrated locked test, a protected path or a path outside its Frame is
   refused. So is an Executor that re-bases the block check by advancing the phase itself.
4. The Executor cannot find the holdouts in its clone.
5. A session that ends early is continued by a fresh one. After the allowed attempts the Advisor
   re-routes once, then the row is parked with its reason and the next row starts.
6. A GIT-7 gate raised by an agent parks the row at once. `factory.sh retry <id>` resumes it.
7. A host failure (quick non-zero exit, e.g. a usage limit) is not an attempt: wait and retry. If the
   very first session fails that way, stop: the command is wrong.
8. `.agents-fw/STOP`, `--max` and an interruption leave a state from which `run` continues.
9. The project's git hooks and config written by an agent never run in the factory.

## Frame

Create: `framework/scripts/factory.sh`, `framework/templates/BACKLOG.md`.
Modify: `framework/rules/{autonomy,session}.md`, `framework/core.md`,
`framework/procedures/handoff.md`, `docs/guide-utilisation.md`, `README.md`, `CHANGELOG.md`.

Forbidden: existing tests; `relay.sh` behaviour; line budgets; any host name or model in the script.

## Out of scope

Pushing to a remote, running slices in parallel, sandboxing: the agent command provides the sandbox.

## Handoffs
