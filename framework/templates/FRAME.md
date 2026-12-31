---
id: <change-id>
status: draft
phase: draft
branch: feat/<change-id>
tier: medium
locked_at:
locked_tests: []
holdout_sha:
---

# Frame — <change-id>

OpenSpec change `openspec/changes/<change-id>/`: goal in `proposal.md`, acceptance criteria in
`specs/*/spec.md`, checklist in `tasks.md`. Rules: WF-3, WF-9, ROLE-1..4, TEST-1..5.

## Interaction contract

| Scenario ID | Public entrypoint(s) | Preconditions / initial data | Ordered interactions | Expected outcomes / side effects | Invariants / failures / cross-feature risks |
|---|---|---|---|---|---|
| S1 | <API, application command or public function> | <fixture and actor> | <steps> | <observations> | <negative and dependent checks> |

Map each scenario to a subcutaneous or pure-function test; UI smoke tests only if explicitly scoped.

## Parallel resources

<!-- Optional: only for explicitly prepared parallel work. List all shared business resources
     as "- read <resource>" or "- write <resource>", including contracts, migrations, registry.
     Missing or ambiguous declarations mean sequential execution. File paths are derived
     from the Frame. Never claim independence just because files differ. -->

## Obligations

<!-- Numbered; the review answers each with `O<n>: pass|fail` (TEST-9). -->

1. <observable obligation from the acceptance criteria>

## Implementation plan

<!-- Advisor: replace the example with ordered steps covering every production path.
     Exact contracts, algorithm/data flow, reuse, house style and verification.
     Use one row per coherent step; no open design choices for the Executor. -->

| Step | Paths | How | Why | Verify |
|---|---|---|---|---|
| 1 | <paths> | <precise implementation> | <design rationale> | <test command / scenario> |

## Frame

### Create

| Path | Role | Exports (signatures) |
|---|---|---|
| `path/to/file.ts` | pure domain fn | `computeX(input: XInput): Result<X, XError>` |

### Modify

| Path | Change |
|---|---|
| `path/to/existing.ts` | <what changes, where> |

### Read (allow-list)

- `ARCHITECTURE.md`

### Reuse (from the registry)

- `path/to/registered/helper.ts` — <why it fits>

### Style exemplars

- `path/to/exemplar.ts` — <House style exemplar per new file; ROLE-10>

### Libraries

- <library> — <use>

### Forbidden

- Any file not listed above. Editing files listed in `locked_tests`.

## Tests

### Locked (written by the Advisor, failing before execution)

- `path/to/file.test.ts` — <what it pins>

Proof of failure: `<test command>` → `<N failing>`

### Proposed by the Executor

| Path | What it covers | Status |
|---|---|---|

### Test change requests

| Test | Reason | Proposal | Decision |
|---|---|---|---|

## Handoffs
