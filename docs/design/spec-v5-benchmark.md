# M6 — Benchmark de rôles et modèles

## Besoin

Choisir un modèle local quantifié ou distant sur des preuves, pas sur sa réputation.
Comparer un seul rôle à la fois, maintenir les autres rôles et la configuration identiques,
et évaluer le résultat final par des tests indépendants du candidat.

## Critères d'acceptation

- Exécuter chaque candidat sur le même commit de départ, dans un clone neuf par essai,
  sans publication distante. Nombre d'essais et sessions plafonnés, explicites.
- Utiliser la factory du fixture et les commandes de rôle de l'opérateur. Modifier uniquement
  la variable du modèle du rôle testé. Exiger une commande d'évaluation indépendante
  configurée hors du fixture.
- Journal TSV : commit de départ, rôle, modèle, numéro d'essai, code factory, code de
  l'évaluateur, durée et sessions. Les logs des essais restent séparés.
- Un succès nécessite factory et évaluateur verts ; classement déterministe par taux
  de réussite, puis temps moyen, puis ID de modèle. Aucune modification automatique de la
  configuration de production. Les candidats et l'évaluateur sont explicitement configurés.
- Les commandes ne contactent aucun service par elles-mêmes ; le modèle configuré peut
  entraîner des coûts réseau. Pas de promesse de reproductibilité bit à bit des LLM.
