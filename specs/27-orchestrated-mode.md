---
id: 27-orchestrated-mode
status: in-progress
branch: feat/27-orchestrated-mode
tier: small
locked_at: 74c4cf022ff990a30df07579c963f0ccccb734e0
locked_tests:
  - tests/test_orchestrated.sh
---

# 27 — A program may play the PM

Master: `specs/SPEC_MASTER.md` · Rules: AUTO-2, ROLE-11, GIT-7, SES-9, WF-3

## Goal

A software factory runs one role per session and merges after its own gate. Today a headless session
is told to push, open a PR, merge and dispatch agents (GIT-7, ROLE-11), so two pilots compete.

## Acceptance criteria

1. AUTO-7: with `AGENTS_FW_ORCHESTRATED=1`, a session plays only the role and sub-spec it is given,
   commits, and stops. It never pushes, opens a PR, merges, dispatches agents or starts the relay.
2. `relay.sh` exits 2 with a message when the variable is `1`, and starts no session.
3. `core.md` names the mode, within its line budget.
4. WF-3 says when not to split: each slice pays again for reading, framing and review.

## Frame

Modify: `framework/scripts/relay.sh`, `framework/rules/{autonomy,workflow}.md`, `framework/core.md`,
`docs/guide-utilisation.md`, `CHANGELOG.md`.

Forbidden: existing tests; behaviour when the variable is unset; line budgets.

## Handoffs
