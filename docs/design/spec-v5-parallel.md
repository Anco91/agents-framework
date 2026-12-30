# M8 — Parallélisation contrôlée (spécification)

Statut : proposition d'évolution, pas une fonctionnalité livrée.

## Objectif

Exécuter des tranches indépendantes en parallèle sans changer l'autorité de validation.
Conserver le chemin séquentiel comme comportement par défaut. Ne pas paralléliser les merges.

## Architecture proposée

- Le scheduler est un programme. Il lit le DAG validé, le SHA de trunk, les tranches prêtes,
  et le budget disponible. Il fixe un batch immuable ordonné par ID de master.
- La planification et les Advisors restent séquentiels dans le premier incrément :
  les Frames et les tests verrouillés doivent être établis avant de réserver une tranche.
- Chaque worker a son clone, état, logs, vérification, holdouts et compteur. Pas de partage de
  variables globales, de répertoire verify ou d'identifiants de publication entre workers.
- Une réservation explicite de lectures/écritures (fichiers, ressources métier, migrations,
  contrats publics, registre) détecte les conflits de chemin exact, de préfixe et de domaine.
  Une réservation manquante ou ambiguë force la voie séquentielle. Le DAG seul ne prouve
  pas l'indépendance des tranches.
- Une tranche ne devient mergeable qu'après contrôle complet, revue et rapport associé
  à son SHA. Le coordinateur sérialise l'intégration : revalide le design, les dépendances,
  les tests et holdouts sur la combinaison avec le trunk courant, puis applique la politique
  GitHub et la CI de ce SHA. Une révision obsolète est invalidée.
- Réserver le nombre de sessions/budget avant dispatch (pas un test check-then-act non atomique).
  Le journal de suivi et les états de lease s'écrivent par le coordinateur ; chaque worker
  retourne une preuve et un rapport, jamais un changement dans le master ou le trunk.
- STOP empêche de nouvelles réservations ; une interruption conserve les leases et leur état.
  Un lease n'est réattribué qu'après vérification de la fin du processus précédent.

## Découpage et critères d'acceptation

| ID | Interaction subcutaneous | Invariant |
|---|---|---|
| P1 | 3 tranches dont B dépend de A ; jobs=2 | A et C éligibles, B attend A intégré |
| P2 | Deux Frames écrivent le même fichier ou une racine/descendant | Aucun lancement simultané |
| P3 | Un worker échoue, un autre indépendant réussit | Le succès est conservé ; le dépendant reste bloqué |
| P4 | Deux workers terminent simultanément, trunk a changé | Une seule intégration à la fois, tests complets sur chaque nouveau SHA |
| P5 | Tranche A change un contrat lu par B | B est replanifiée ou revalidée avec nouvelle revue |
| P6 | Budget de 2 sessions disponibles pour 3 workers | 2 réservations maximum, compteur jamais perdu |
| P7 | Crash du coordinateur pendant une intégration | Reprise idempotente ; aucun double merge ni lease fantôme |
| P8 | STOP et reprise | Aucune nouvelle session après STOP ; lignes et locks cohérents |
| P9 | Un worker tente d'accéder au holdout d'un autre | Absent du montage et des credentials du worker |
| P10 | CI rouge ou sans verdict | Aucune intégration malgré le succès local |

## Ordre d'implémentation

1. Extraire une frontière de session sans modifier la sémantique actuelle ; ajouter les tests
   de caractérisation du chemin séquentiel.
2. Implémenter réservations et leases durables, testés sans LLM.
3. Détacher préparation/livraison et créer la file d'intégration mono-worker.
4. Activer deux workers en option et exécuter les scénarios P1–P10 sur de vrais clones.
5. Mesurer coût et bénéfice sur le pilote. Pas de concurrence par défaut sans preuve.
