---
id: 22-graphify-spike
status: done
branch: docs/22-graphify-spike
tier: small
---

# 22 — Measured graphify spike on mbongo

Master: `specs/SPEC_MASTER.md` · Rules: SKL-4, CTX-2, CTX-9

## Goal

Measure whether a code-only graphify graph helps before admitting it. Results:
`docs/design/graphify-spike.md`.

## Acceptance criteria

1. Graph built by a human-run command on a throwaway clone; the source repository is unchanged.
2. Size of `GRAPH_REPORT.md` compared with `ARCHITECTURE.md`.
3. Targeted queries compared with `grep` on five real symbols (recall, output size).
4. Decision recorded; SKL-4 updated to match it.

## Outcome

Step 2 (measured agent sessions) is deferred: the only gain is transitive impact analysis.
graphify stays experimental; SKL-4 allows `explain` and seeded, budgeted `query` only.
