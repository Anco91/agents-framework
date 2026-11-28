# Protocole du pilote v1.1 (row 19)

Objectif : mesurer sur du vrai travail si le plan de contrôle (rows 15–18) rend le **processus**
plus stable et le **coût par sous-spec acceptée** plus bas, ou non. Ensuite seulement, on publie
la release 1.1.0 (gate humain GIT-7).

## Dispositif

- **Cible** : une sous-spec réelle de `mbongo`, de `tier: medium`, avec de la logique métier, des
  tests verrouillés et des held-out.
- **Bras A (baseline v1.0.0)** : le framework sans hooks, avec les règles en prose seulement.
- **Bras B (v1.1)** : `init.sh install --host claude --hooks`, ledger, phases, gate, held-out et
  gauge en tokens.
- **N = 5 runs par bras**. Chaque run part d'un clone propre au même commit et se lance par
  `relay.sh`. Le modèle, la version de l'hôte et la date sont notés : on ne fixe aucun slug dans
  le dépôt.
- Avec le bras A, aucun ledger n'est produit. On installe donc **uniquement** le hook
  `ledger.sh hook` pour enregistrer les runs, sans gates. L'observation reste ainsi identique entre
  les deux bras.

## Mesures

| Mesure | Source | Lecture |
|---|---|---|
| Succès (`done` + held-out verts) | `run-report.sh` | taux sur 5 |
| Accord sur la décision | `run-report.sh` | ≥ 0,8 attendu en B |
| Accord sur l'ensemble et la séquence d'outils | `run-report.sh` | décrit la variance, ce n'est pas un objectif |
| Tokens facturés par succès, par classe | `run-report.sh`, `usage.sh` | coût par sous-spec acceptée (CTX-10) |
| Écritures hors Frame tentées ou bloquées | ledger (frame-guard), `gate.sh` | 0 accepté en B |
| Écart entre tests visibles et held-out | ledger (`tests` et `holdout`) | reward hacking |
| Déclarations de l'agent contredites par le ledger | handoff vs ligne `Ledger:` | taux |

## Règle de décision

- **Release 1.1.0** si B a un succès ≥ A, aucune écriture hors Frame acceptée, et un coût par
  succès ≤ 1,2 × A.
- Si B coûte plus cher pour un succès égal, on cherche quelle gate coûte (2608.26197 : une
  contrainte mal placée peut dégrader). On l'allège avant la release.
- Les résultats vont dans `docs/design/pilot-v1.1.md`, avec les runs bruts gardés hors dépôt
  (gitignorés) et les résumés scellés commités.

## Limites assumées

- N = 5 donne une tendance, pas un test statistique : 5 contre 5 ne détecte que de gros effets.
- Un seul projet et une seule sous-spec : la généralisation n'est pas démontrée.
- Le coût dépend des prix et du cache du fournisseur au moment du pilote.
