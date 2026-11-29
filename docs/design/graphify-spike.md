# Spike graphify — mesures sur mbongo (row 22)

Date : 2026-11-29. graphify (`graphifyy`, installé via `uv tool install --python 3.11`).
Cible : clone jetable de `mbongo` au commit `b9d428b7`. Le dépôt source n'a pas été modifié.

## Étape 1 — construction du graphe (`graphify update .`, sans modèle)

| Mesure | Valeur |
|---|---|
| Durée | 6 s (7 workers) |
| Fichiers | 946 (dont docs, specs, handoffs, `.agents-fw/backup`) |
| Graphe | 7 389 nœuds · 12 455 arêtes · 634 communautés |
| Tokens modèle | 0 (92 % EXTRACTED, 8 % INFERRED par heuristique) |
| `GRAPH_REPORT.md` | 142 Ko, 2 685 lignes, ≈ 35 k tokens |
| `ARCHITECTURE.md` (référence) | 23 Ko, ≈ 6 k tokens |
| Manques | 9 `.sql` ignorés (`tree_sitter_sql` absent) ; 37 fichiers de test sans symbole |

Constat : `update` indexe aussi le Markdown (sections, références INFERRED) sans appel à un
modèle. Le graphe mélange donc code et documents archivés (bruit dans les requêtes).

**Verdict étape 1** : le rapport global coûte ~6× `ARCHITECTURE.md`. Il n'est pas une aide de
lecture acceptable (CTX-2, CTX-9). Seules les requêtes ciblées restent candidates.

## Étape 1b — requêtes ciblées vs `grep` (5 symboles réels)

Vérité terrain : `grep -rlw` sur `apps/` et `packages/` (`*.ts`, `*.tsx`).

| Symbole | Fichiers (grep) | Trouvés par `explain --all` | Octets graphify | Octets grep -n |
|---|---|---|---|---|
| `toErrorResponse` | 14 | 14 | 7 825 | 7 138 |
| `computeSankeyFlows` | 8 | 7 (manque `sankey-flows-chart.tsx`) | 3 493 | 2 798 |
| `formatAmount` | 20 | 20 | 5 903 | 7 611 |
| `useAccounts` | 20 | 20 | 5 749 | 4 168 |
| `HttpError` | 17 | 17 | 6 463 | 9 595 |

- **« Qui utilise X »** : rappel 98/99, coût équivalent à `grep -n`. Pas de gain.
- **Impact transitif** (`query --seed computeMonthExpectedIncome --context calls --context imports
  --budget 1500`, ≈ 5 Ko) : les 7 fichiers grep apparaissent en tête, plus le 2ᵉ niveau
  (`use-dashboard-data.ts`, hooks). C'est le seul cas où graphify apporte ce que `grep` ne donne
  pas en un appel.
- **Pièges** : `query` sans `--seed` part sur des mots-clés (« change » → `changeRecipientKind`)
  et remonte des docs archivées ; `path` est dirigé par défaut et, en `--undirected`, rend des
  chemins sans sens (via un import commun).

## Décision

- graphify reste **expérimental** (SKL-4). Pas de session agent mesurée (étape 2) pour l'instant :
  le gain se limite à l'analyse d'impact transitive, cas trop étroit pour justifier ≥ 6 sessions.
- Usage permis : `explain` et `query --seed … --context calls --budget N`, jamais la lecture de
  `GRAPH_REPORT.md` en entier.
- À rouvrir si un Executor bute sur une analyse d'impact (blocage ou test change request
  imputable à un appelant oublié) : l'étape 2 mesurera alors ce seul usage.
