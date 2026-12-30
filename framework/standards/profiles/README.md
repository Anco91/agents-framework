# Technology profiles

Profiles are optional design guidance, never auto-installed dependencies. The approved project
design selects and adapts one. Project-native formatting, testing and build tools win.

| Profile | Native shape | Example checks |
|---|---|---|
| Django + React | Django apps, DRF ModelViewSets/serializers/permissions, django-filter, Python domain package; React SPA features | pytest with test DB and API client; frontend typecheck/build |
| Laravel | Eloquent, Form Requests, policies, resource controllers; pure domain functions/value objects | Pest/PHPUnit feature tests and PHPStan |
| Rust | Cargo workspace, domain crate separate from adapter crates; native Result/errors | cargo test, cargo fmt --check, cargo clippy |
| TypeScript | Resource/feature modules, shared pure domain, schema contracts | native package manager, typecheck, Vitest |
| Other | Existing ecosystem conventions; thin boundaries and explicit dependency direction | native test, lint, build and architecture commands |

Django + React: a Django app owns models, migrations, permissions, serializers and ViewSets.
A Python domain package owns authoritative pure business rules. A TypeScript library owns
client-only previews and generated API clients/types, plus Zod schemas when needed. Publish
an OpenAPI contract and generate clients with Orval if selected; run shared golden fixtures
in both languages when a calculation must exist on both sides. Prefer Vite, TanStack Router
and Query for an authenticated SPA; add a server runtime only for a justified need.
Do not add a separate service layer over native CRUD unless a use case needs orchestration.
Test tenant isolation, rejected writes and cross-feature outcomes via the real DRF API client.

Local or remote agents use the same factory role command contract; this choice is independent
of a project profile.

Optional detailed legacy TS/Next guidance: [architecture](typescript-architecture.md),
[backend](typescript-backend.md), [React/Next](react-next.md). Its examples are not universal rules.
