---
id: 26-fallback-isolation
status: in-progress
branch: feat/26-fallback-isolation
tier: medium
locked_at: 154aa3d9f3c009cb30ee32f6597744458405b83a
locked_tests:
  - tests/test_fallback.sh
---

# 26 — Plain sub-specs get their own review, holdouts and allow-list

Master: `specs/SPEC_MASTER.md` · Rules: WF-9, WF-10, ROLE-2, TEST-9

## Goal

The controls assume an OpenSpec change folder. With the fallback `specs/<id>.md` (no node, no npm
access), `dirname <frame>` is `specs/`, shared by every sub-spec. Reproduced on 1.1.0: sub-spec
`02-b` reached `done` with the `review.md` written for `01-a`, and its Executor edited
`specs/01-a.md` with `check-diff: OK`.

## Acceptance criteria

1. For a frame not named `frame.md`, the evidence folder is `<frame without .md>/`:
   `phase.sh advance <frame> done` reads `specs/<id>/review.md`, and an approving `specs/review.md`
   is ignored. `holdout.sh publish` writes to `specs/<id>/holdout/`.
2. The block check then allows only the frame, its evidence folder, `specs/SPEC_MASTER.md` (SES-5)
   and the framework records. Another sub-spec is outside the Frame.
3. OpenSpec changes (`frame.md`) behave as before.
4. `templates/SUB_SPEC.md` has the fields the scripts read: `phase:`, `holdout_sha:`, `## Obligations`.
   A sub-spec made from it goes from `draft` to `done`.
5. `write-sub-spec.md` and `write-master-spec.md` no longer ask the human to validate (AUTO-1, WF-1).

## Frame

Modify: `framework/scripts/phase.sh`, `framework/scripts/holdout.sh`, `framework/templates/SUB_SPEC.md`,
`framework/procedures/{write-sub-spec,write-master-spec,review}.md`, `framework/rules/workflow.md`,
`docs/guide-utilisation.md`, `CHANGELOG.md`.

Forbidden: existing tests; the `frame.md` path; line budgets.

## Migration

A plain sub-spec still in `review` during the update must move `specs/review.md` to
`specs/<id>/review.md`. Sub-specs already `done` are not re-checked.

## Handoffs
