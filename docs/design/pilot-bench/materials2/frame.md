---
id: next-income-month
status: draft
phase: draft
branch: feat/next-income-month
tier: small
locked_at:
locked_tests:
  - apps/web/__tests__/next-income-month.test.ts
holdout_sha:
---

# Frame — next-income-month

Goal: `nextIncomeMonth(income, fromMonthKey)` returns the first month key `"YYYY-MM"` strictly
after `fromMonthKey` in which the income is due, or `null`.

## Obligations

1. The result is strictly after `fromMonthKey`, never the month itself.
2. Returns `null` when no due month exists within the next 120 months (inactive, ended, too far).
3. A `fromMonthKey` that is not `YYYY-MM` throws a `RangeError`.
4. Due-ness is decided by the existing `isIncomeDueForMonth`, not re-implemented.
5. The function is importable from `@mbongo/shared`.

## Frame

### Create

| Path | Role | Exports |
|---|---|---|

### Modify

| Path | Change |
|---|---|
| `packages/shared/src/domain/income.ts` | add `export function nextIncomeMonth(income: Income, fromMonthKey: string): string \| null` |

### Read (allow-list)

- `ARCHITECTURE.md`
- `packages/shared/src/domain/income.ts`

### Reuse (from the registry)

- `isIncomeDueForMonth` in `packages/shared/src/domain/income.ts`

### Forbidden

- Any file not listed above. Editing files listed in `locked_tests`.

## Tests

### Locked

- `apps/web/__tests__/next-income-month.test.ts`

Run: `cd apps/web && npx jest __tests__/next-income-month.test.ts`
