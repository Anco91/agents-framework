# M8.3 — Déduplication de la CI

## Besoin

Les push et les PR déclenchent actuellement deux workflows pour le même SHA.
Un incident de disponibilité des runners a montré le coût de cette duplication.

## Critères d'acceptation

- Un push sur main déclenche la CI ; un push de feature sans PR ne la déclenche pas.
- Une ouverture ou une actualisation de PR déclenche les mêmes trois jobs.
- Une nouvelle révision annule uniquement les exécutions obsolètes du même workflow/ref.
- Un déclenchement manuel est disponible.
- Les contrôles Ubuntu, macOS et ShellCheck conservent leurs noms et commandes.
- Une branche n'annule jamais les contrôles d'une autre branche.
- Les permissions du workflow restent en lecture seule sur le dépôt.

Le script de publication crée la PR avant d'attendre les checks ; il ne dépend donc
pas d'un workflow de push sur les branches de feature. La CI distante reste obligatoire.
Cette optimisation ne supprime pas les pannes de runners ni leurs délais.
