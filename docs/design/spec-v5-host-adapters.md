# M4 — Adaptateurs d'agents

## Besoin et décision

Le moteur Bash ne doit pas intégrer de clients LLM ni de boucle de tool calling.
Réutiliser les CLI d'agents existants : Codex, Claude Code et OpenCode (local ou distant).
Le choix du modèle appartient à la configuration privée du projet et non au framework.

## Critères d'acceptation

- Un point d'entrée `agent-run.sh <codex|claude|opencode>`, installé par init.sh, reçoit le
  prompt sur stdin, conserve le répertoire courant et les variables de rôle.
- Le modèle doit être explicitement sélectionné ; aucun modèle, secret ou adresse distante
  codés en dur. Une commande inconnue, un modèle absent ou un CLI manquant échoue avant l'appel.
- Le processus retourne le code de sortie réel du CLI. Aucun fallback silencieux ni reprise
  de session. Les arguments sont transmis sans eval ni expansion de commandes.
- Les adaptateurs utilisent les permissions natives ; aucune option de contournement globale.
  Codex utilise workspace-write, Claude Code dontAsk, OpenCode un serveur standalone.
  L'agent doit être préconfiguré avec les permissions nécessaires aux opérations Git et aux tests.
- OpenCode peut utiliser un serveur local Ollama, LM Studio ou vLLM ; il doit s'agir d'un
  modèle compatible avec les outils. Les tests ne contactent aucun service distant.
- Les commandes personnalisées déjà prises en charge ne changent pas.

## Vérification

Tests comportementaux avec des exécutables CLI simulés : prompt avec espaces et caractères
spéciaux, paramètres exacts, cwd, résultat non nul, modèle manquant et hôte inconnu.
Un test du véritable modèle nécessite l'installation du CLI, les credentials et/ou l'inférence
locale. Ce jalon ne garantit ni la qualité du modèle ni une isolation de sécurité globale.
