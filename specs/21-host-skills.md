---
id: 21-host-skills
status: in-progress
branch: feat/21-host-skills
tier: small
locked_at: ""
locked_tests:
  - tests/test_host_skills.sh
---

# 21 — Host skills registry: agent-browser, DESIGN.md, graphify (experimental)

Master: `specs/SPEC_MASTER.md` · Rules: SKL-1..5 (new), ROLE-10, ROLE-12, CTX-2, CTX-7

## Goal

There is one place that says which host skills the team uses, for what, and within which limits.
The Frame and the rules always win. Anco kept `agent-browser`, `awesome-design-md` and `graphify`.
`napkin`, `skill-creator`, `impeccable` and `hallmark` were reviewed and rejected. Reasons are in
the registry.

## Acceptance criteria

1. `framework/standards/skills.md` (≤ 200 lines) holds the following rules:
   - SKL-1: the registry is the only door for a host skill, and its precedence is below the Frame
     and the locked tests.
   - SKL-2: agent-browser.
   - SKL-3: DESIGN.md and awesome-design-md.
   - SKL-4: graphify, experimental until row 22.
   - SKL-5: caveman and ponytail.
   - A "Rejected" table.
2. `framework/templates/DESIGN.md` gives the nine-section skeleton, with tokens mapped to the
   shadcn CSS variables.
3. `core.md` points to the registry. Its precedence line says a personal skill never wins over the
   Frame, the locked tests or a MUST rule.
4. Short hooks in `procedures/review.md` (UI check with agent-browser against DESIGN.md) and in
   `templates/ARCHITECTURE.md` (House style → DESIGN.md).
5. Nothing is vendored. Install commands are in the guide only.

## Frame

### Create
`framework/standards/skills.md`, `framework/templates/DESIGN.md`.

### Modify
`framework/core.md`, `framework/procedures/review.md`, `framework/templates/ARCHITECTURE.md`,
`docs/guide-utilisation.md`, `CHANGELOG.md`, `specs/SPEC_MASTER.md`.

### Forbidden
Vendored skill files, hooks for graphify, network in scripts, budget raises.

## Tests
Locked: `tests/test_host_skills.sh`.
