---
id: 14-harness-research
status: done
branch: feat/14-harness-research
tier: small
locked_at: ""
locked_tests: []
---

# 14 — Harness engineering research and spec v4.2

Master: `specs/SPEC_MASTER.md` · Rules: WF-1, WF-2, GIT-7 (spec change approved by Anco 2026-11-28)

## Goal

Ground the harness-engineering upgrade (rows 14b–19) in evidence. Write a critical review of 33 arXiv
papers, then amend the spec: DD8 revised, new DD11–DD14, and the orchestration non-goal narrowed.

## Acceptance criteria

1. `docs/design/harness-research.md` (French) gives method, findings by theme, counter-evidence, the
   gaps between abstract and body, and a rigor verdict for each paper.
2. `docs/design/spec-v4.md` is v4.2, with DD8 revised and DD11–DD14 added.
3. `docs/decisions-log.md` has a new entry, and `SPEC_MASTER.md` lists rows 14–19.
4. Docs only. `lint-docs.sh` and `tests/run.sh` stay green.

## Frame

### Create
`docs/design/harness-research.md`, `specs/14-harness-research.md`.

### Modify
`docs/design/spec-v4.md`, `docs/decisions-log.md`, `specs/SPEC_MASTER.md`, `AGENTS.md` (layout table).

### Forbidden
Any file under `framework/`, `adapters/`, `init.sh`, `tests/`.

## Tests
None (docs only).
