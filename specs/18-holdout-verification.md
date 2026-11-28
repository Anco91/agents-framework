---
id: 18-holdout-verification
status: in-progress
branch: feat/18-holdout-verification
tier: medium
locked_at: ""
locked_tests:
  - tests/test_holdout.sh
---

# 18 — Held-out tests, obligations checklist, ledger-verified claims

Master: `specs/SPEC_MASTER.md` · Rules: TEST-6 (new), ROLE-5, SES-3 · Spec v4.2: DD14
Evidence: `docs/design/harness-research.md` §3.5, §3.6

## Goal

Agents saturate the tests they can see. The Advisor also writes acceptance tests that live outside
the working tree, pinned by a digest in the Frame. They are run by a script, published only at
review, and required for `done`. The Frame lists numbered obligations, and the reviewer returns a
verdict for each one. The handoff states the recorded test facts instead of the agent's claim.

## Acceptance criteria

1. `framework/scripts/holdout.sh`:
   - `seal <frame>`: digest of `.agents-fw/holdout/<id>/`, written as `holdout_sha:`. The holdout
     root gets a `.gitignore` with `*`.
   - `run <frame> -- <cmd>`: refuses to run (exit 1) when the digest differs. Otherwise it runs the
     command with `HOLDOUT_DIR` set and appends `{"agents_fw":"holdout","exit":N,"sha":…,"head":…}`
     to the phase ledger.
   - `publish <frame>`: copies the holdouts into `<frame dir>/holdout/` for the review commit.
2. `phase.sh advance … done` also requires:
   - when `holdout_sha` is set, a green holdout run with that digest at the current HEAD;
   - when the Frame has `## Obligations` (a numbered list), a `O<n>: pass` line in `review.md` for
     every item.
3. `new-handoff.sh` fills `{{LEDGER}}` in the Tests section from the phase ledger: the last test
   run and the last holdout run, or "no recorded run".
4. The Claude settings example denies `Read(./.agents-fw/holdout/**)`, and so does the Kilo
   executor. This is documented as defense in depth, not secrecy.
5. Rules: TEST-6, plus updates to the review, write-tests and execute procedures.

## Frame

### Create
`framework/scripts/holdout.sh`.

### Modify
`framework/scripts/phase.sh`, `framework/scripts/new-handoff.sh`, `framework/templates/HANDOFF.md`,
`framework/templates/FRAME.md`, `framework/rules/testing.md`, `framework/procedures/review.md`,
`framework/procedures/write-tests.md`, `framework/procedures/execute.md`,
`adapters/claude/settings.example.json`, `adapters/kilo/agents-fw-executor.md`,
`docs/guide-utilisation.md`, `ARCHITECTURE.md`, `CHANGELOG.md`, `specs/SPEC_MASTER.md`.

### Forbidden
The NEXT SESSION block (lint keeps it identical in two files), earlier locked tests, budget raises.

## Tests
Locked: `tests/test_holdout.sh`.
