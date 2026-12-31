# Documentary collection — P0 design baseline

## Product and scope
An organization collects fictional document metadata for dossiers. Owners manage requests
and decide on submissions; members read dossiers and upload metadata. Only seeded accounts
and memberships are needed; public registration, invitation, actual files, messages, external
email, payments, OCR, tax advice and production deployment are excluded. MVP is the API,
tenant isolation, admin and one React journey. No real personal data.

## Journeys and interactions
The public entrypoints are REST JSON URLs; no private service method is a substitute.
IDs are positive integers. Tenant scope appears in every resource URL. All lists use DRF
page-number pagination with `results` and `count`; unknown or unauthorized tenant/object
returns 404, non-owner mutation within the tenant returns 403. Input validation returns 400.
All unsafe session requests require CSRF; authenticated invalid transitions return 409.
Auth: GET /api/auth/csrf/ returns 200 and sets csrftoken cookie; POST /api/auth/login/ accepts
username/password and returns 200, invalid credentials 400 or 401; POST /api/auth/logout/
returns 204. Unauthenticated resource calls return 401 or 403. Login rotates the session. GET /api/organizations/ returns paginated authorized
organizations with id, name and current membership role; no unauthorized organization.
The following URLs are relative to /api/organizations/{organization_id}/:

| Scenario | Entrypoints and initial state | Sequence and observable result |
|---|---|---|
| S1 | Owner; empty tenant; dossiers/ | POST {title} 201; GET list and dossiers/{id}/ 200, PATCH title 200; no other tenant sees it. |
| S2 | Two tenants, owner A and owner B | B attempts list, GET, PATCH, DELETE under A's tenant path and guessed dossier ID under B's path: 404 or empty list as applicable. A rereads unchanged. |
| S3 | Owner-created dossier and member; dossiers/{id}/requests/ | POST {label} 201 (pending); member POST requests/{id}/submissions/ {filename,sha256} 201 -> submitted, version 1. GET dossier and requests confirms counters. |
| S4 | Submitted request | Owner POST requests/{id}/accept/ {} 200 -> accepted. Member denied. Repeating accept or submitting again 409; no effects. |
| S5 | Submitted request | Owner POST requests/{id}/reject/ {} 200 -> rejected; member resubmits -> submitted, version 2. GET submissions/ shows both. |
| S6 | Pending request, two simultaneous submissions | Exactly one 201 and one 409, one persisted version; reject pending returns 409. |
| S7 | Pending request | PATCH requests/{id}/ {label} 200; DELETE 204; reread dossier and lists. Submitted/decided requests cannot be deleted (409). |
| S8 | Anonymous or logged-out client | GET and mutation denied; password login and CSRF validated; logout invalidates access. |
| S9 | Two tenants with similarly named dossiers | GET dossiers/?title__contains=...&page=1 scoped to tenant; GET nested requests/?status=pending scoped to dossier. Unknown foreign parent fails. |

Dossier serializer: id, title, counters object with total, pending, submitted, accepted,
rejected; request serializer: id, label, status; submission serializer: id, version,
filename, sha256. Detail and list have identical domain values. GET requests/{id}/ and
GET requests/{id}/submissions/ are read-only for members except submission creation.
Owner has CRUD for dossiers and pending requests; member cannot mutate dossier/request,
accept or reject. Delete dossier is allowed only if empty (otherwise 409).
PATCH accepts title/label only, never status, organization, dossier or counter overrides;
reject attempts to supply these protected fields (400). Lists allow only declared filters.

## Domain and data
Conceptual: Organization 1:N Membership N:1 Django User; Organization 1:N Dossier;
Dossier 1:N DocumentRequest; DocumentRequest 1:N Submission.
Logical tables:
- accounts.Organization(id PK, name required).
- accounts.Membership(id PK, organization_id FK, user_id FK, role owner/member,
  unique(organization_id,user_id)).
- collection.Dossier(id PK, organization_id FK, title required, created_at).
- collection.DocumentRequest(id PK, dossier_id FK, label required, status enum
  pending/submitted/accepted/rejected, default pending).
- collection.Submission(id PK, request_id FK, version positive int, filename string,
  sha256 exactly 64 lowercase hex characters, created_at, unique(request_id,version)).
Use Django migrations and relational constraints. Tenant identity derives from the parent
relation, not request payload. Querysets must scope every traversal by authenticated
membership. Submission rows are immutable. Status transitions are pure domain functions;
authorized services lock request row using select_for_update within atomic transaction.
Only pending or rejected permits submission; only submitted permits accept/reject.
Counter values are derived from persisted requests, not stored or submitted by the client.

## Architecture and contracts
Django modular monolith; framework conventions first; no generic repository over ORM,
workflow engine or DI framework. Python backend/config settings/urls; accounts models,
serializers, permissions, views and urls; collection models, serializers, filters,
views, urls and transaction services; backend/libs/collection_domain pure functions
and types; backend/tests for pytest, subcutaneous APIClient and actual PostgreSQL.
Pure business rules must not import Django; API adapter enforces auth, scope and
server-authoritative invariants; CRUD via DRF generic ViewSets + django-filter first.
Dedicated actions only for submit, accept, reject and session entrypoints.
React SPA with Vite, TanStack Router/Query, Shadcn/Tailwind, RHF/Zod; no SSR runtime.
frontend/src/features/{accounts,collection}, frontend/src/lib client and schemas,
frontend/src/api/generated via Orval + OpenAPI schema via drf-spectacular. Do not edit
generated client manually. Shared TS libs own UI transformations, not authoritative
status, authorization or persisted counters. Snake case Python, camelCase TS,
named exports, functional components, composition, no unnecessary state.
Dependency ranges in requirements.txt; freeze resolved versions before comparison.
P5 uses pnpm lockfile and same-origin API proxied in local Vite dev. Generate the
initial client in P5; P6 verifies regeneration. Commit frontend/openapi.yaml and generated
client under frontend/src/api/generated/. Commit frontend/orval.config.ts pointing at that
schema, frontend/tsconfig.app.json and the pnpm lockfile. package.json exposes
generate:api, typecheck and build; the external evaluator calls the underlying CLIs.

## Quality and regression
TDD backend and pure libraries; Advisor locks behavioural tests before code.
Every scenario above maps to a test with actor, fixtures, initial state, ordered public
calls, responses, persisted effects, invariants and failures. PostgreSQL required for
transaction and concurrency semantics. Use pytest-django APIClient (no bypass of scope
or CSRF in authentication scenarios). Test role permissions, foreign IDs and payload
injection. Test invalid transition and parallel version allocation using independent
database connections. Verify list/detail consistency after each mutation. Frontend
typecheck/build and component smoke only if necessary; no compulsory frontend TDD.
OpenAPI + Orval regeneration checked for drift. Final external evaluator outside agent
clone runs independently of the visible suite. No network or provider dependency
inside tests; only disposable local PostgreSQL. At each slice all previously locked
tests must remain green.

## Security and operations
Local sandbox only; no real user data, email, file uploads, secrets or production.
Django session cookie HttpOnly, SameSite=Lax, CSRF, password hashing from Django.
No CORS wildcard, no bypass of CSRF, no trust in tenant parameter without membership.
Local-only development settings; production TLS, MFA and operational hardening excluded.
Use a fresh disposable PostgreSQL instance per trial, dedicated non-production role,
no access to other databases or host secrets. Run agents with least privilege; keep
external evaluator and GitHub credentials outside agent mounts. Stop on ambiguous
execution or journal state. No publication or deployment in pilot.

## Delivery policy
Fixed DAG in SPEC_MASTER and already planned BACKLOG for controlled experiments.
P1 accounts/auth/admin; P2 dossiers; P3 requests/status/counters; P4 submissions and
decisions; P5 React; P6 OpenAPI and regeneration/build verification. P2 depends on P1,
P3 on P2, P4 on P3, P5 on P4, P6 on P5. The MVP's end-to-end UI is login, dossier
list/create/detail, request creation and submit/review with refreshed counters.
No edits to locked design, protected seed dependencies, external evaluator or prior
locked tests. Branch merge only after deterministic gates. Limits and role/model
selection belong to the operator; no model may self-authorize. Compare candidates on
identical seed SHA, dependencies, budgets and PostgreSQL state. Report pass rate,
sessions, measured cost, elapsed time and failure classes; no fabricated measurements.
