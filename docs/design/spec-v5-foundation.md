# Factory v5 — conception préalable et exécution portable

Date : 30 décembre 2026. Périmètre : socle autorisé par Anco.

## Objectif

Valider l'intention produit une fois, puis livrer les tranches indépendantes via la factory
existante, sans décision humaine de routine. Conserver Bash 3.2 et les adaptateurs existants.

## Critères d'acceptation

1. Refus avant tout agent sans conception et backlog scellés. Migration historique explicite.
   Cocher le backlog ne change pas son périmètre ; l'ajouter ou le modifier exige une approbation.
2. Dépendances facultatives entre lignes : identifiants absents, doublons et cycles refusés.
   Une tranche bloquée n'empêche pas les tranches indépendantes de progresser.
3. Chaque rôle a sa commande et son identifiant de modèle facultatif. Prompt sur stdin,
   répertoire courant = clone de travail, statut et journal enregistrés. Aucun fournisseur imposé.
4. Normes universelles indépendantes des langages. Profils natifs facultatifs ; références TS conservées.
5. Conception : besoin, périmètre, interactions, données, architecture, contrats, sécurité, tests,
   plan. Les Frames recensent points d'entrée publics, préconditions, état initial, étapes,
   résultats, effets, invariants, échecs et risques transversaux.
6. TDD du métier, tests subcutaneous à la frontière réelle, UI seulement selon risque et périmètre.
   Exécution des commandes de contrôle hors des agents ; aucune confiance dans une simple déclaration.

## Limites

Pas de nouveau client API LLM, moteur de sandbox ou déploiement de production automatique.
Les situations imprévues irréversibles, de sécurité ou insolubles restent bloquées, sans contourner
les protections. Le clonage Git n'est pas une isolation de sécurité. Le caractère déterministe
concerne les transitions et contrôles, pas le contenu produit par les LLM.

## Tranches

- Sceau de conception et ordonnanceur de dépendances, tests comportementaux.
- Contrat indépendant des fournisseurs et profils natifs.
- Intégration, documentation, tests de régression des hôtes et de la factory.
