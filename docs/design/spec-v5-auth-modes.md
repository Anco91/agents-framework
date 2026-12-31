# M9 — Modes d'authentification et suspension fournisseur

## Besoin et décision

Le choix de l'agent, du modèle et du mode de facturation appartient à l'opérateur.
Le moteur n'intègre aucun client LLM. Le benchmark public ne doit jamais recevoir une
session personnelle ChatGPT. L'adaptateur Codex sait réutiliser une session locale
déjà authentifiée sans lire, exporter ni copier ses tokens.

## Contrat et critères d'acceptation

- A1 : `AGENTS_FW_CODEX_AUTH_MODE=configured|chatgpt_subscription|api_key` ;
  configured conserve le comportement précédent, sans garantie de facturation.
  Les deux modes explicites forcent le fournisseur OpenAI natif et la méthode
  d'authentification correspondante. Aucun basculement automatique.
- A2 : abonnement : retirer les variables de clés et vérifier le statut CLI
  ChatGPT avant tout appel. Un statut absent, inconnu ou API est refusé.
  CI interdite par défaut ; seul un runner GitHub privé auto-hébergé et explicitement
  attesté par une configuration de confiance est accepté. Cette attestation
  n'est pas une barrière contre un runner compromis.
- A3 : API : clé explicitement fournie et CODEX_HOME distinct configuré par
  l'opérateur ; aucune connexion, copie des identifiants ou modification de compte
  implicite. Ne jamais transmettre de secret en argument, prompt ou diagnostic.
- A4 : quota ou authentification refusée en mode abonnement : code réservé 75
  de l'adaptateur (classification conservatrice des erreurs CLI). La factory
  journalise, annule les changements de la session interrompue dans le clone,
  conserve les budgets et s'arrête avec 7. Le superviseur ne relance pas 7.
  En parallèle, collecter tous les workers déjà lancés avant de suspendre.
- A5 : reprendre avec le même work-dir après remise à disposition du quota ;
  aucune estimation du moment de renouvellement ni relance aveugle.
  Un autre fournisseur reste un choix explicite par rôle, jamais une conséquence
  automatique du quota. Le planificateur externe peut relancer sur un événement
  fiable de disponibilité, sous les mêmes plafonds persistants.
- A6 : tests avec CLI simulés, sans réseau ni vrai identifiant ; vérifier
  l'absence de bascule, l'authentification erronée, le runner public refusé,
  le journal et l'arrêt du superviseur. Pas de changement du contrat Claude/OpenCode.

## Limites

L'adaptateur n'isole pas des processus exécutés avec le même UID. Les configurations
CLI, hooks, outils MCP, work-dir et runner doivent être de confiance. La classification
est heuristique et peut suspendre par excès de prudence ; l'inférence réelle avec
un compte abonné reste un test distinct.
