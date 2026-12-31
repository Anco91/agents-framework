# M9 — Pilote proposé : portail de collecte documentaire

Statut : fixture technique proposée, non-validation d'un produit commercial.
Le métier humain et la conception doivent être approuvés avant la factory ; pas de
lancement automatique de providers ni de déploiement de ce pilote.

## Pourquoi ce fixture

Un SaaS B2B CRUD/workflow est un meilleur test de la factory que des fonctions isolées.
Il teste tenant isolation, états, relations, calculs transversaux, contrats et régressions.

## MVP et frontière

- MUST : organisation, membres, dossiers, demandes de pièces, dépôt de documents fictifs,
  statut, compteurs de dossier ; auth de session et autorisation par tenant ; API et admin.
- SHOULD : interface React de création/liste/détail, formulaires, refresh des compteurs.
- WON'T : paiements, OCR, vrais documents personnels, email externe, déploiement Internet,
  intégration à un système métier réel. Ne pas traiter de vraies données.

## Stack proposée

Django 5.2 LTS, DRF REST, django-filter, PostgreSQL, pytest, Django admin ;
React/Vite/TanStack Router/Query, Shadcn/Tailwind, RHF/Zod, Orval depuis OpenAPI.
Monolithe modulaire Django : apps accounts et collection, domaine pur pour les états
et compteurs métier ; services dédiés uniquement pour un dépôt transactionnel. Contrats
générés, pas de duplication des calculs autoritaires dans le navigateur.
Le client affiche, le serveur garantit les invariants. Pas de moteur de workflow.

## Modèle conceptuel et logique

Organisation 1—N Membership N—1 User ; Organisation 1—N Dossier ;
Dossier 1—N Request ; Request 1—N Submission (versions fictives).
Membership : role; Dossier : organisation_id, title, created_at;
Request : dossier_id, label, status (pending/submitted/accepted/rejected);
Submission : request_id, version, metadata fictive, created_at.
FK et contraintes d'unicité sur membership (organisation_id, user_id), version
(request_id, version). Tous les querysets sont limités par l'organisation autorisée,
y compris la traversée de relations et les filtres. Un statut est une valeur contrôlée ;
transitions explicites et atomicité pour dépôt/validation/rejet.

## Contrats et scénarios publics

| ID | Point d'entrée / interactions | Résultat et invariant |
|---|---|---|
| S1 | POST dossier, GET liste, GET détail | Dossier visible uniquement par son tenant |
| S2 | Deux organisations ; A crée une demande ; B tente GET/PATCH/DELETE | B ne lit ni ne modifie les données de A |
| S3 | POST demande puis soumission | pending → submitted, compteur actualisé, version unique |
| S4 | Valider une soumission autorisée | submitted → accepted, dossier et liste présentent le même état |
| S5 | Rejeter puis re-déposer | rejected → submitted, ancienne version conservée |
| S6 | Tenter une transition invalide ou un doublon concurrent | Refus explicite ; transaction et compteurs inchangés |
| S7 | Modifier/supprimer une demande selon la politique approuvée | Relire dossier, filtres et compteurs, pas d'incohérence |
| S8 | Client non authentifié ou session expirée | Aucun accès aux données ni action autorisée |
| S9 | Filtre combiné et pagination avec deux tenants | Résultat borné ; impossible d'injecter une portée inter-tenant |

Tests subcutaneous via client API DRF et base PostgreSQL de test. Chaque scénario fixe
préconditions, acteurs, état initial, séquence, effets persistés, invariants et échec.
Unité sur transitions et règles pures. Contrat OpenAPI vérifié et client généré, typecheck,
build frontend ; smoke UI seulement pour parcours à risque. Holdouts indépendants du worker.

## Jalons du pilote

- P0 : cadrage et design lock, versions/outils, schémas et évaluation externe.
- P1 : squelette et auth/organisation.
- P2 : dossiers et filtres (dépend P1).
- P3 : demandes et transitions (dépend P2).
- P4 : soumissions atomiques et régressions (dépend P3).
- P5 : interface React (dépend P2 et P4 pour le parcours complet).
- P6 : comparaison de modèles sur les mêmes slices, puis tests d'intégration et bilan.

Comparer les modèles sur taux de livraison correcte, régressions, tentatives, coût mesuré
et durée. Aucune conclusion de qualité avant exécution sur un environnement réel.

## P0 — Fixture reproductible et évaluateur indépendant

- Un script prépare un nouveau dépôt Git isolé, sans remote, à partir de la conception
  et du DAG préétablis. Aucun fournisseur, Docker, installation de dépendances ou appel
  réseau n'est déclenché par cette préparation. Le sceau exige `--approve` explicite.
- Le DAG fixe six tranches (auth, dossiers, demandes, soumissions, React, contrats) :
  le backlog est déjà planifié pour que les comparaisons des modèles partent du même
  travail. Le rôle Planner sera évalué séparément, sans confondre les variables.
- Un bootstrap Django minimal rend possible la phase rouge avant P1. PostgreSQL est
  obligatoire ; aucune bascule silencieuse vers SQLite. Les versions résolues et
  l'environnement d'exécution sont à figer par l'opérateur avant les essais comparatifs.
- Le contrat API, les contraintes métier, les parcours et les règles de régression sont
  scellés dans PROJECT_DESIGN. L'évaluateur pytest, hors clone agent, vérifie le contrat
  final sur PostgreSQL, indépendamment des tests écrits par l'Advisor.
- Test de préparation hors réseau : état Git initial, fichier scellé uniquement sur
  demande, DAG valide, refus d'écraser une cible. Sans PostgreSQL ni fournisseur
  configuré, la préparation ne constitue pas un résultat empirique de livraison.
