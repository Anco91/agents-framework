# Architecture standard (ARCH)

Choose the smallest architecture that enforces the product invariants; record the profile
and its boundaries in ARCHITECTURE.md before implementation.

- **ARCH-1 MUST** — Prefer a modular monolith, feature/resource modules, thin transport and
  persistence boundaries, and a framework-independent business core. Follow the selected
  ecosystem conventions; do not impose MVC, NestJS or hexagonal folders on every project.
- **ARCH-2 SHOULD** — Introduce tactical DDD for interlocked invariants, ports/adapters for
  external integrations and separate services only for independent scaling/security needs.
- **ARCH-3 MUST** — Use patterns only for a demonstrated need. No speculative abstraction.
- **ARCH-4 MUST** — Prefer pure functions, immutable values and composition; classes where
  the framework, identity or encapsulated state warrants them. Use native error conventions.
- **ARCH-5 MUST** — Document and follow the project's native naming, layout and signatures.
- **ARCH-6 MUST** — Plan reuse before implementation; register reusable code with the change.
- **ARCH-7 SHOULD** — Keep functions short, cohesive, and favour guard clauses.
- **ARCH-8 MUST** — Domain logic must not depend on transport, database, UI or framework.
  Application orchestration owns I/O and transactions; enforce dependency direction with
  native tools where practical. The registry check alone is not an import boundary checker.

## Profiles (opt-in)

See `profiles/README.md`. A profile is a starting point, not a mandatory stack.
