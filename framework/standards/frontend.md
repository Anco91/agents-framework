# Frontend standard (FE)

These rules apply only to projects with a UI. Select an ecosystem profile in ARCHITECTURE.md.

- **FE-1 MUST** — One owner for remote state; centralize cache keys/invalidation if applicable.
- **FE-2 MUST** — Separate routing, layout, data loading and presentation; use native mechanisms.
- **FE-3 MUST** — Derive values rather than synchronize copies; use effects only for external sync.
- **FE-4 MUST** — Place shareable navigation/filter state in the URL when supported; local state
  stays local. Do not duplicate server state in a global store.
- **FE-5 MUST** — Prefer composition and native component conventions; reuse common structures.
- **FE-6 MUST** — Choose one form/validation strategy; use contract-derived types and schemas
  where feasible. Server validation remains authoritative.
- **FE-7 MUST** — Reuse consistent screen layouts, error/empty/loading states and actions.
- **FE-8 MUST** — Centralize visual primitives/design tokens; business components compose them.
- **FE-9 MUST** — Extract repeated meaningful UI structures; avoid speculative components.
- **FE-10 SHOULD** — Choose SPA, SSR or native rendering according to product needs, not fashion.
- **FE-11 SHOULD** — Use the native mutation/invalidation mechanism; optimism needs rollback.
- **FE-12 MUST** — Isolate presentation calculations as pure functions; test business behaviour
  without rendering where possible.
