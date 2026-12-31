# Spec master — Documentary collection

## Vision
A disposable B2B SaaS proving a software factory can deliver a real CRUD workflow with isolation and regression tests.

## Invariants
- PROJECT_DESIGN is the approved source of truth.
- Every resource is scoped by authorized organization, across nested relationships.
- Status transitions and version allocation are atomic, counters derived.

## Sub-specs
| # | Sub-spec | Outcome | Status | Last handoff | Depends on |
|---|---|---|---|---|---|
| 01 | specs/01-accounts.md | Session authentication, memberships, owner/member roles and admin | draft | — | — |
| 02 | specs/02-dossiers.md | Tenant-scoped dossier CRUD, filters and pagination | draft | — | 01 |
| 03 | specs/03-requests.md | Pending request CRUD, status rules and derived counters | draft | — | 02 |
| 04 | specs/04-submissions.md | Atomic versioned submission and decisions | draft | — | 03 |
| 05 | specs/05-react.md | React authenticated journey using typed API | draft | — | 04 |
| 06 | specs/06-contracts.md | Schema, generation drift check, typecheck and build | draft | — | 05 |
