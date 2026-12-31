# M10 — Diagnostic des refus de la factory

Le journal externe des sessions ne prouve pas une livraison. Un rapport local de
refus peut être écrasé par la tentative suivante ou supprimé après livraison.
Le diagnostic doit survivre au budget, à une reprise et à une intégration.

## Contrat V1

- L'orchestrateur ajoute une ligne TSV à `state/.refusals.tsv` dans le workdir
  externe de confiance : slice (ID ASCII, max 80), rôle logique, compteur de
  refus (0 pour une mise de côté directe), code, action, indice agent.
- Actions : retry, route, park. Les motifs sont sélectionnés au point de
  contrôle, jamais extraits d'un rapport. Un contrôle composé qui échoue
  reçoit un code générique ; aucun diagnostic ne vaut autorisation.
- Indice agent : none, unclassified ou un code GATE_REASON autorisé (en
  minuscules), uniquement pour un policy_blocker. Indice déclaratif non vérifié.
- Pas de texte libre, de chemins, de logs, de prompts ni de contenu de tests ;
  le journal reste local. Une intégration ou un retry ne le tronque pas.
  Les workers parallèles émettent des lignes courtes avec append.
- Le workdir et son state sont hors accès de l'agent et des tests dans le host.
  Refuser un journal non régulier/symlink. Le format ne remplace pas une sandbox.
- Le consommateur privé vérifie les six champs, ignore les lignes invalides,
  plafonne lecture et export et n'affiche que les IDs du design scellé.
  Le statut d'arrêt (budget, provider, etc.) reste distinct des refus.

## Acceptation

Tests mock : refus avant budget, reprise conforme, routage puis parking,
indépendant livré, refus parallèle, absence de texte sensible, journal non
régulier. Les contrôles et les décisions d'intégration restent inchangés.
Le runner vérifie le format et les limites sans session LLM.
