# Factory portable : conception, rôles et exécution

## Une seule collaboration humaine initiale

La découverte produit aboutit à PROJECT_DESIGN.md (besoins, MVP/V1, parcours, MCD/MLD,
bounded contexts, contrats d'API, architecture, conventions, tests et sécurité), ARCHITECTURE.md
(registre évolutif), et BACKLOG.md. Les décisions structurelles et la politique de livraison
figurent dans la conception scellée. Les agents ne doivent pas élargir le périmètre.

```sh
bash .agents-fw/scripts/design-gate.sh approve --confirm
git add specs/PROJECT_DESIGN.md specs/BACKLOG.md specs/DESIGN_APPROVAL ARCHITECTURE.md
git commit -m 'docs: approve project design'
```

Le sceau SHA-256 est un garde-fou de processus, pas une signature humaine cryptographique.
Les anciens projets peuvent temporairement exporter AGENTS_FW_LEGACY_UNAPPROVED=1,
mais cela ne dispense jamais de vérifier un sceau déjà présent.

## Rôles interchangeables

Chaque commande est configurée hors du dépôt, reçoit le prompt sur stdin, travaille dans
le clone courant, et écrit ses diagnostics sur stdout/stderr. Elle doit exécuter des outils,
éditer et commiter le travail du rôle. L'identifiant de modèle est une variable fournie
au wrapper, non un moteur de sélection dans la factory.

```sh
export AGENTS_FW_PLANNER_CMD="$HOME/bin/factory-agent"
export AGENTS_FW_ADVISOR_CMD="$HOME/bin/factory-agent"
export AGENTS_FW_EXECUTOR_CMD="$HOME/bin/factory-local-agent"
export AGENTS_FW_REVIEWER_CMD="$HOME/bin/factory-review-agent"
export AGENTS_FW_ESCALATION_CMD="$HOME/bin/factory-agent"

# Valeurs choisies localement, pas de noms ni de secrets dans le dépôt.
export AGENTS_FW_ADVISOR_MODEL="$MY_ADVISOR_MODEL"
export AGENTS_FW_EXECUTOR_MODEL="$MY_LOCAL_QUANTIZED_MODEL"
export AGENTS_FW_REVIEWER_MODEL="$MY_REVIEWER_MODEL"
export AGENTS_FW_ESCALATION_MODEL="$MY_STRONGER_MODEL"

export AGENTS_FW_SETUP_CMD='your-native-install-command'
export AGENTS_FW_TEST_CMD='your-native-test-command'
export AGENTS_FW_CHECK_CMD='your-native-lint-build-architecture-command'
export AGENTS_FW_PUBLISH=local
bash .agents-fw/scripts/factory.sh run --max 40
```

Les chemins et variables ci-dessus sont des exemples à configurer, pas des exécutables livrés.
Chaque wrapper reçoit AGENTS_FW_ROLE, AGENTS_FW_SLICE_ID et AGENTS_FW_MODEL ; il peut appeler
un CLI indépendant, un agent connecté à une API, Ollama ou LM Studio via un client compatible,
ou un agent local sur GPU/CPU. Un serveur d'inférence seul ne constitue pas un agent.
Le modèle quantifié doit être capable de suivre des consignes, utiliser les outils et produire
des changements testables. Pas de garantie d'équivalence de qualité entre quantifications.
Tester un modèle sur les mêmes scénarios avant de lui déléguer un rôle ; escalader après
les tentatives prévues. Aucun trafic réseau ni SDK LLM ajouté par cette version du harness.

## Ordonnancement et preuves

La colonne facultative Depends on dans SPEC_MASTER.md contient des IDs séparés par des virgules
(ex. 01, 03). Les prédécesseurs doivent être done ; les cycles et liens inconnus bloquent le run.
Les dépendances ne sont pas un ordonnanceur parallèle : les tranches restent séquentielles.

Planner → Advisor (Frame, tests rouges, holdouts) → Executor → contrôles dans un clone neuf
→ Reviewer → intégration. Le Reviewer ne modifie pas le code. En échec, budget de tentatives,
escalade éventuelle, puis parking et poursuite des tranches indépendantes.
Les validations sont des programmes : verrous de tests, diff, tests complets, contrôles natifs,
holdouts et CI. La pertinence sémantique du plan et des tests reste faillible.

## Sécurité et limites

Un clone Git ne protège ni l'hôte ni les fichiers hors clone d'une commande agent. Exécuter
les wrappers dans un conteneur ou une VM à privilèges minimaux, avec accès réseau et secrets
limités, et garder les identifiants de publication hors de l'environnement des agents.
Le sceau ne remplace pas l'isolation. Les portes GIT-7 existantes restent valides ; une action
imprévue et dangereuse doit être parquée, pas approuvée par un autre LLM. Cette version ne
fournit pas de sandbox, de mesure de coût par modèle, de connecteurs fournisseurs prêts à l'emploi,
ni de déploiement autonome en production.
