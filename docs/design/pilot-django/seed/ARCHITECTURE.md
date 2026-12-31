# Architecture — Documentary collection
Source of truth: specs/PROJECT_DESIGN.md.

## Stack
- Python 3.12, Django 5.2, DRF, django-filter, drf-spectacular, PostgreSQL, pytest-django.
- React, Vite, TanStack Router and Query, TypeScript, pnpm, shadcn, Tailwind, RHF, Zod, Orval.

## Profile and boundaries
Django modular monolith; pure domain library, REST adapters, no cross-tenant access.
React feature composition, generated API client, no server-authoritative rules in UI.

## Module map
- backend/config/ — Django settings and URL routing.
- backend/accounts/ — identity and membership (planned).
- backend/collection/ — dossiers, requests and submissions (planned).
- backend/libs/collection_domain/ — pure rules (planned).
- frontend/ — React SPA (planned).

## Declared folders

## Reuse registry
| Path | Kind | Purpose |
|---|---|---|
| backend/config/settings.py | configuration | local-only PostgreSQL bootstrap |

## House style
| Layer | Exemplar | What it shows |
|---|---|---|
| Configuration | backend/config/settings.py | Django native settings |
Add one representative exemplar per new layer; follow framework conventions.

## Libraries
| Need | Library |
|---|---|
| ORM/auth/session | Django |
| REST and filtering | DRF, django-filter |
| API schema/client | drf-spectacular, Orval |
| Tests | pytest, pytest-django |
| PostgreSQL adapter | psycopg |

## Decisions
| Date | Decision | Reason |
|---|---|---|
| P0 | Native Django apps, thin CRUD, pure domain libs | Avoid redundant abstractions |
| P0 | Real PostgreSQL, external oracle | Exercise transaction semantics and regressions |
