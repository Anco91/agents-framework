# Backend standard (BE)

CRUD first; use native framework primitives and explicit transactions for exceptional cases.

- **BE-1 MUST** — Prefer generic CRUD and typed filtering. Transport validates, authorizes,
  delegates, and maps errors; it does not contain business calculations.
- **BE-2 MUST** — Use native filter/query libraries, allowlisted fields/operators, bounded
  pagination and tested translation. Implement a shared translator only if native facilities
  do not fit. Scope every query to the authorized actor/tenant before user filters.
- **BE-3 MUST** — Put pure rules and calculations in a domain library/module. Clients may
  calculate previews, but server-owned outcomes cannot depend on untrusted client calculations.
  For different languages, share contracts and golden test vectors, not imaginary shared code.
- **BE-4 MUST** — The server validates input and enforces authorization, tenant isolation
  and all persistence invariants, including authoritative amounts and state transitions.
- **BE-5 SHOULD** — Reuse native generic CRUD; dedicated operations require a transactional
  or otherwise documented reason. Do not write generic wrappers over generic framework APIs.
- **BE-6 MUST** — Bound list sizes; choose stable pagination compatible with the native API.
- **BE-7 MUST** — Standardize errors at the boundary, with stable machine-readable codes.
- **BE-8 SHOULD** — Atomic writes spanning resources use a database transaction; test rollback.
- **BE-9 MUST** — Clients use the declared API contract. In-process callers may use the same
  application entrypoint, preserving validation and authorization.
