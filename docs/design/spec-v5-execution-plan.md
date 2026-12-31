# Contrat de production Advisor → Executor

Le modèle de production doit pouvoir être faible et économique. Le choix du
modèle reste celui du host, jamais une dépendance du noyau.

- Le Frame comprend un plan ordonné : chemins, implémentation, justification,
  vérification. Il couvre chaque chemin de production et tranche les choix
  de design, de réutilisation et de conventions.
- `phase.sh plan-check` vérifie la structure de 1 à 30 lignes consécutives,
  non vides et sans placeholders. Ce contrôle ne juge pas la qualité du plan.
- En mode `AGENTS_FW_REQUIRE_EXECUTION_PLAN=1`, le coordinateur refuse le
  candidat Advisor incomplet avant l'Executor (retry/parking existants).
  Mode désactivé par défaut pour les anciens Frames / hosts.
- Les sections de conception du Frame, signatures et plan sont comparées à
  la base d'exécution. Les propositions de tests et handoffs restent éditables.
- Aucun changement des tests rouges, du holdout, du budget ou des permissions.
  La qualification du weak model est un essai du host et non une promesse.

Acceptation : test sans plan, plan incomplet ou non séquentiel, plan valide,
tentative de réécrire signature ou plan, compatibilité anciens Frames.
