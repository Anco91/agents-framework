# Libraries standard (LIB)

Delegate to proven libraries and framework facilities; the project registry is authoritative.
See profiles/README.md for optional ecosystem starting points.

- **LIB-1 MUST** — Check native facilities, then the project registry, before building a utility.
- **LIB-2 MUST** — Do not reimplement validation, date/time arithmetic, forms, UI primitives,
  data caches or cryptography when standard facilities meet the need. Use exact money units
  or decimal arithmetic for monetary invariants.
- **LIB-3 MUST** — A new dependency needs a documented reason and alternatives in ARCHITECTURE.md,
  approved by the Advisor within the approved delivery policy.
- **LIB-4 SHOULD** — Pin dependencies with native lockfiles; consult official API docs.
- **LIB-5 SHOULD** — Prefer maintained libraries with minimal dependency/supply-chain risk.
- **LIB-6 MUST** — Wrap only for a real uniform contract or boundary, never just in case.
