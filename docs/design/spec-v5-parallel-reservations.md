# M8.1 — Sélection et réservation déterministes des batches

Ce premier incrément ne lance pas un worker et ne change pas la factory séquentielle.
Il construit la frontière de coordination sur laquelle le prochain incrément s'appuiera.

- Le planificateur lit uniquement les tranches prêtes du DAG, avec des clones déjà préparés,
  un Frame à la phase tests-locked, un historique vérifiable, des tests verrouillés et une base
  identique au HEAD du coordinateur.
- Les Frames opt-in déclarent des ressources métier sous `## Parallel resources` :
  une ligne `- read <resource>` ou `- write <resource>`. Les chemins Create/Modify,
  tests verrouillés, Read/Reuse/Style et le diff de préparation sont réservés automatiquement.
  Un dossier et un descendant se chevauchent ; read/read ne bloque pas.
- Si une réservation manque ou est invalide, le clone est exclu du batch parallèle.
  L'ordre des tranches éligibles est celui du master, avec une limite explicite.
- Le lease du batch est créé sous verrou atomique (mkdir), durable avant dispatch,
  et le nombre de candidats ne peut pas excéder les slots autorisés par le coordinateur.
  Une réservation existante ne peut pas être écrasée ; une sortie ambiguë bloque la reprise.
- L'inscription d'un PID de worker est unique. Une clôture exige que le PID ne soit plus
  vivant ; un lease non démarré peut être annulé explicitement. Les workers non identifiés
  après un crash ne sont jamais réattribués automatiquement.
- Aucun merge, appel fournisseur ou exécuteur lancé dans ce jalon. Les réservations ne
  constituent pas une preuve d'indépendance sémantique ; le contrôle de dépendances,
  tests complets et revue sur le nouveau trunk demeurent obligatoires.
