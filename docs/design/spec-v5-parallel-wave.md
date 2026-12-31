# M8.2 — Première vague parallèle d'Executors

## Portée

Le mode séquentiel reste la valeur par défaut. `factory.sh run --jobs N` (1 à 8)
prépare les tranches et leurs tests en séquence, réserve un batch indépendant et lance
au plus une session Executor par clone en parallèle. Reviews et intégrations restent
sérialisées. Les budgets temporels/monétaires ou un meter configuré imposent jobs=1
tant qu'une allocation fiable par session n'existe pas.

## Acceptation

- P1/P2 : seules les tranches prêtes sélectionnées par le scheduler sont lancées ; aucune
  concurrence pour un Frame non déclaré, une dépendance ou un chevauchement.
- P3/P6 : réserve les slots de session du run et du journal persistant avant tout dispatch.
  Un worker n'effectue pas de retry host dans le batch. Journal par worker puis consolidation
  par le coordinateur dans l'ordre du plan. Si un résultat manque, coût inconnu et parking.
- P4/P5 : une seule integration ; si trunk a bougé, revalider tests et holdouts sur la
  combinaison, exiger une nouvelle revue indépendante et obligations avant livraison.
- P7/P8 : leases écrits avant launch, PID après launch, collecte seulement après wait.
  STOP ne déclenche pas d'autre worker. Crash ambigu bloque le prochain run, aucune reprise
  automatique du lease. Isolation du processus et des credentials dépend de l'adaptateur.
- P9/P10 : les workers ne fusionnent jamais ; les contrôles existants demeurent.
  Les holdouts externes nécessitent le wrapper Docker ou un mécanisme d'isolation réel.

## Limites

Pas de parallélisme du Planner, Advisor ou Reviewer. Pas de récupération automatique
après crash ambigu, ni de quota financier réservé par agent. Revue de combinaison
additionnelle et parking en cas de revalidation négative. Ne pas activer par défaut.
