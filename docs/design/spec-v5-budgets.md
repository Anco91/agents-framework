# M7 — Budgets persistants et télémétrie

## Critères d'acceptation

- Conserver le journal TSV historique. Ajouter l'identifiant de modèle et un coût en
  micro-unités monétaires (ou unknown) à chaque session, y compris les tentatives échouées.
- Plafonds facultatifs du nombre total de sessions, temps agent cumulé et coût cumulé,
  persistants sur les relances. Les valeurs sont des entiers non négatifs (0 = illimité).
  Vérifier avant une nouvelle session. Un dépassement arrête proprement avec code 4.
- Un compteur monétaire exige une commande de mesure externe de confiance. Elle reçoit
  les métadonnées et le chemin du log, retourne un entier de micro-unités ou unknown.
  Sans preuve de coûts, budget monétaire fermé ; jamais d'estimation inventée.
- Rapport par rôle/modèle : sessions, temps, échecs et coût connu/inconnu. Les anciens
  journaux restent lisibles. Le rapport n'est pas une preuve de qualité de livraison.
- Aucun budget d'argent dur en cours de requête : la dernière session peut dépasser le
  plafond. Les limites fournisseur et les quotas d'inférence restent nécessaires.
