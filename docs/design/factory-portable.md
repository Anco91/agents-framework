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

Les commandes personnalisées restent disponibles. Trois adaptateurs CLI sont également livrés
dans `framework/scripts/agent-run.sh` (installé dans `.agents-fw/scripts/`) :

```sh
export AGENTS_FW_ADVISOR_CMD='bash .agents-fw/scripts/agent-run.sh claude'
export AGENTS_FW_EXECUTOR_CMD='bash .agents-fw/scripts/agent-run.sh opencode'
export AGENTS_FW_REVIEWER_CMD='bash .agents-fw/scripts/agent-run.sh opencode'
export AGENTS_FW_ESCALATION_CMD='bash .agents-fw/scripts/agent-run.sh codex'
```

Associer chaque rôle à son identifiant de modèle explicite (pas de fallback automatique).
Chaque wrapper reçoit AGENTS_FW_ROLE, AGENTS_FW_SLICE_ID et AGENTS_FW_MODEL ; il travaille
dans le clone courant et propage le statut du CLI. Les CLI et credentials sont installés
et configurés par l'opérateur. Aucun trafic d'inférence ni SDK LLM dans le harness.

OpenCode permet de choisir des modèles distants (GLM, Kimi, etc. selon les providers configurés)
ou locaux quantifiés via Ollama, LM Studio, vLLM ou un endpoint compatible OpenAI.
Choisir l'identifiant exact dans la liste du client, par exemple via `opencode models`.
Un serveur d'inférence seul ne constitue pas un agent. Le modèle doit suivre les consignes,
utiliser les outils et produire des changements testables : tester avant de déléguer un rôle.

Permissions : Codex utilise workspace-write avec refus des demandes d'élévation ;
Claude Code utilise dontAsk (configurer les opérations autorisées dans la configuration
de confiance, y compris les commits et les tests) ; OpenCode utilise une instance standalone
et sa politique de permissions native. Aucun mode bypass/YOLO n'est activé par le wrapper.
OpenCode reçoit le prompt en argument : ne jamais y placer de secret.
Tous les rôles doivent pouvoir commiter leurs seuls fichiers autorisés.
L'isolation et l'autorisation de chaque CLI restent à la charge de l'opérateur.

Références : [Codex](https://developers.openai.com/codex/cli/reference/),
[Claude Code](https://code.claude.com/docs/en/cli-reference),
[OpenCode CLI](https://opencode.ai/docs/cli/commands),
[modèles locaux OpenCode](https://opencode.ai/fr/docs/models/).

## Codex : abonnement ou API

Le mode historique `configured` conserve les réglages existants. Pour éviter
tout passage implicite en facturation API, utiliser le mode explicite.

Sur une machine de confiance, connecter le CLI une fois avec `codex login`
(ou `codex login --device-auth` si nécessaire). Vérifier `codex login status`.
Ne jamais copier les identifiants personnels dans un dépôt public, un artifact
ou les GitHub Secrets d'un dépôt public.

```sh
export AGENTS_FW_ADVISOR_CMD='AGENTS_FW_CODEX_AUTH_MODE=chatgpt_subscription bash .agents-fw/scripts/agent-run.sh codex'
export AGENTS_FW_EXECUTOR_CMD="$AGENTS_FW_ADVISOR_CMD"
export AGENTS_FW_REVIEWER_CMD="$AGENTS_FW_ADVISOR_CMD"
export AGENTS_FW_PUBLISH=local
export AGENTS_FW_MAX_TOTAL_SESSIONS=3
bash .agents-fw/scripts/factory-supervisor.sh run --max 3 --jobs 1
```

Configurer au préalable les modèles et les commandes natives de test/setup/check
comme ci-dessus. L'adaptateur retire les clés API de son environnement, exige un
statut ChatGPT et force la méthode de login correspondante. Un statut inconnu
échoue sans inference. Le mode `api_key` exige une clé explicitement fournie et
un CODEX_HOME dédié, préconfiguré par l'opérateur. Aucun changement de compte
ou login automatique. Ne pas exposer les clés aux commandes de test.

Un runner CI n'est autorisé en mode abonnement qu'avec GitHub Actions,
`RUNNER_ENVIRONMENT=self-hosted`, `AGENTS_FW_TRUST_PRIVATE_RUNNER=1` et
`AGENTS_FW_REPOSITORY_PRIVATE=true` (renseigné depuis le contexte repository privé
du workflow de confiance). Ne jamais utiliser un runner public ou partagé.
Ces variables sont des attestations d'exploitation, pas une frontière de sécurité.
Ne pas transmettre les identifiants personnels aux processus non fiables.

Un quota identifié ou un refus d'authentification donne le code adaptateur 75.
La factory journalise, annule les modifications de cette session et sort avec 7 ;
le superviseur ne relance pas cette sortie. Reprendre le même work-dir après
renouvellement confirmé ou déclenchement externe de confiance ; les plafonds
persistants restent en vigueur. Aucun délai fournisseur n'est inventé.
Le changement de fournisseur ou de mode de facturation reste explicite par rôle.
La classification des erreurs CLI est heuristique.

Documentation : [authentification](https://learn.chatgpt.com/docs/auth),
[mode non interactif](https://learn.chatgpt.com/docs/non-interactive-mode).

## Ordonnancement et preuves

La colonne facultative Depends on dans SPEC_MASTER.md contient des IDs séparés par des virgules
(ex. 01, 03). Les prédécesseurs doivent être done ; les cycles et liens inconnus bloquent le run.
Les dépendances ne sont pas un ordonnanceur parallèle : les tranches restent séquentielles.

Planner → Advisor (Frame, tests rouges, holdouts) → Executor → contrôles dans un clone neuf
→ Reviewer → intégration. Le Reviewer ne modifie pas le code. En échec, budget de tentatives,
escalade éventuelle, puis parking et poursuite des tranches indépendantes.
Les validations sont des programmes : verrous de tests, diff, tests complets, contrôles natifs,
holdouts et CI. La pertinence sémantique du plan et des tests reste faillible.

## Reprise après une CI indisponible

Une CI rouge renvoie le travail à l'Executor (avant la review) ; une CI sans
verdict suspend la publication, sans nouvelle session LLM. Les jobs annulés
peuvent être relancés si la liste des jobs du workflow ne révèle aucun échec réel.

```sh
export AGENTS_FW_CI_RETRIES=2        # tentatives supplémentaires
export AGENTS_FW_CI_RETRY_WAIT=60    # délai en secondes
export AGENTS_FW_CI_RERUN_CANCELLED=1 # 0 pour désactiver
```

Le plafond s'ajoute à CI_TIMEOUT/CI_GRACE (un délai par vérification). Une
permission Actions insuffisante empêche la relance automatique, pas la lecture
des résultats. Après épuisement, le code de sortie 6 signifie « CI suspendue » ;
relancer `factory.sh run` suffit, sans `retry <id>`. Un superviseur externe peut
gérer cette reprise. Les preuves de publication sont liées au SHA du clone et
du tronc : un changement déclenche les contrôles normaux, tandis qu'une reprise
à commits identiques ne paie pas une seconde review. Aucun merge sans CI verte.

## Isolation optionnelle des sessions

Le wrapper Docker est livré avec le framework. Préparer une image locale de confiance
contenant Bash, Git, le CLI choisi, les dépendances du projet et la configuration
non secrète du fournisseur. L'image n'est pas téléchargée automatiquement.

```sh
export AGENTS_FW_CONTAINER_IMAGE="$MY_TRUSTED_AGENT_IMAGE"
export AGENTS_FW_EXECUTOR_CMD='bash .agents-fw/scripts/agent-container.sh opencode'
# Pour accéder à un serveur d'inférence, choisir explicitement un réseau Docker dédié.
export AGENTS_FW_CONTAINER_NETWORK=agent-inference
# Pour les API distantes, transmettre uniquement les variables nécessaires.
export AGENTS_FW_CONTAINER_ENV='OPENAI_API_KEY OPENAI_BASE_URL'
```

Le réseau par défaut est none. Préférer un réseau dédié avec le serveur d'inférence,
et prévoir les restrictions d'egress de l'hôte pour les services distants.
La session est limitée par UID/GID, capabilities, rootfs en lecture seule, mémoire,
CPU, pids et montage du clone seul. Configurer les limites avec
AGENTS_FW_CONTAINER_MEMORY, AGENTS_FW_CONTAINER_CPUS et AGENTS_FW_CONTAINER_PIDS.
Le HOME temporaire ne reçoit pas les fichiers du home hôte : utiliser une configuration
dans l'image ou des variables API explicitement autorisées.
Pas de socket Docker, agent SSH ou identifiants GitHub transmis. Ne pas mettre de
secrets dans l'image, le dépôt, ni le prompt ; utiliser un daemon de confiance,
de préférence rootless. Le wrapper isole les sessions agent, pas les commandes SETUP/TEST/CHECK
qui restent exécutées par la factory : elles doivent aussi être des commandes de confiance
et être isolées si elles exécutent du code non fiable. Le runtime réel reste à éprouver.

## Comparer les modèles sur des preuves

Sur un fixture Git dédié et commité (cahier des charges approuvé, framework installé),
configurer les autres rôles comme d'habitude. Garder la commande d'évaluation de référence
hors du fixture, puis exécuter :

```sh
export AGENTS_FW_BENCH_ASSERT_CMD='/absolute/path/to/independent-acceptance-check'
export AGENTS_FW_BENCH_TRIALS=3
export AGENTS_FW_BENCH_MAX_SESSIONS=40
bash .agents-fw/scripts/benchmark.sh run executor /tmp/new-benchmark-dir "$MODEL_A" "$MODEL_B"
bash .agents-fw/scripts/benchmark.sh rank /tmp/new-benchmark-dir/results.tsv
```

Le dossier de sortie doit être neuf et extérieur au fixture. Chaque essai repart du même
commit, force la publication locale et conserve les journaux. Le classement priorise le
taux de réussite (factory + évaluateur), puis le temps moyen et l'identifiant du modèle.
Le résultat sert à configurer les rôles ; il ne modifie pas les paramètres de production.
Ne pas comparer directement des runs dont le fixture, le rôle ou les autres paramètres
diffèrent. Utiliser l'isolation des sessions pour protéger l'évaluateur externe. Le
coût fournisseur et les tokens ne sont pas estimés à partir des durées ; les appels des
CLI configurés peuvent être payants.

## Mesure et budgets persistants

Le journal externe journal.tsv conserve le rôle, modèle, durée, code de sortie et coût.
Les refus intermédiaires sont conservés dans `state/.refusals.tsv` du même
workdir, même si une tentative suivante réussit. Les six champs bornés sont
ID, rôle logique, compteur, motif de contrôle, action et indice déclaratif.
Ce journal n'est pas une preuve de livraison ; le statut d'arrêt reste distinct.
L'adaptateur doit interdire l'accès des agents et des tests à ce journal.
Voir [le contrat M10](spec-v5-refusal-events.md).

Les plafonds optionnels s'appliquent au même AGENTS_FW_WORK_DIR, même après relance :

```sh
export AGENTS_FW_MAX_TOTAL_SESSIONS=100
export AGENTS_FW_MAX_AGENT_SECONDS=3600
# Facultatif : mesure externe en micro-unités monétaires dans une devise unique.
export AGENTS_FW_METER_CMD='/absolute/path/to/trusted-meter'
export AGENTS_FW_MAX_COST_MICROS=5000000
bash .agents-fw/scripts/factory-budget.sh report /path/to/project-factory/journal.tsv
```

La commande de mesure s'exécute côté orchestrateur, avec AGENTS_FW_METER_LOG,
AGENTS_FW_METER_ROLE, AGENTS_FW_METER_MODEL et AGENTS_FW_METER_SLICE ; elle doit retourner
un entier (ou unknown) fondé sur une source de mesure fiable, pas sur une affirmation
de l'agent. Le plafond monétaire exige ce compteur et bloque si un coût antérieur est inconnu.
Les limites sont vérifiées avant de démarrer la session suivante ; elles ne peuvent pas
interrompre une requête en cours, ni reconstituer des sessions perdues par un crash.
Prévoir aussi les limites de crédit du fournisseur. Les anciens journaux sans mesure restent
lisibles ; ne pas effacer l'historique pour contourner un plafond.

## Exécution parallèle optionnelle

```sh
bash .agents-fw/scripts/factory.sh run --jobs 2
```

La valeur par défaut reste 1. L'Advisor prépare les tests et déclare explicitement
les ressources de chaque tranche dans le Frame (`## Parallel resources`).
Le coordinateur choisit, dans l'ordre du graphe, les tranches indépendantes sur
le même commit de départ, sans chevauchement lecture/écriture des fichiers ou
des ressources déclarées. Une ressource manquante exclut la tranche du lot.

Les Executors seuls peuvent s'exécuter simultanément (maximum 8). Les slots
sont réservés avant lancement, le journal est consolidé dans l'ordre du plan,
et les Reviews et fusions demeurent séquentielles. Si le tronc a avancé, tous
les tests et holdouts sont rejoués sur la combinaison et un nouveau verdict
lié au SHA de cette combinaison est exigé. Un budget temporel ou monétaire,
ou le compteur externe, impose le mode séquentiel.

Une interruption ambiguë conserve le dossier `parallel-batch` et bloque la
reprise. Vérifier l'état avec `parallel-leases.sh <work-dir> status` ; ne jamais
supprimer les réservations pour relancer des workers potentiellement actifs.
Les ressources déclarées ne constituent pas une sandbox : isoler répertoires,
credentials, services de test et ports via les adaptateurs d'exécution.

## Supervision autonome bornée

```sh
export AGENTS_FW_SUPERVISOR_RETRIES=3
export AGENTS_FW_SUPERVISOR_RETRY_WAIT=60
bash .agents-fw/scripts/factory-supervisor.sh run --max 40 --jobs 2
bash .agents-fw/scripts/factory-supervisor.sh status
```

Le superviseur relance uniquement les sorties hôte (5) et CI suspendue (6).
Le budget de sessions est commun aux invocations du cycle ; les plafonds
persistants restent applicables. STOP, budget épuisé, tranche parquée ou
configuration invalide ou fournisseur suspendu (7) terminent le cycle. Le journal `supervisor.tsv` se
trouve dans le répertoire de travail externe.

Une réservation complète jamais dispatchée peut être annulée et archivée.
Un lock abandonné, un lot ambigu, ou une intention `*.session-active` encore
présente exige une vérification extérieure avant toute reprise. Le mécanisme
ne tue aucun processus et ne réinitialise pas les budgets. Un crash machine
avec perte des écritures disque n'est pas couvert par ces marqueurs.

## Sécurité et limites

Un clone Git ne protège ni l'hôte ni les fichiers hors clone d'une commande agent. Exécuter
les wrappers dans un conteneur ou une VM à privilèges minimaux, avec accès réseau et secrets
limités, et garder les identifiants de publication hors de l'environnement des agents.
Le sceau ne remplace pas l'isolation. Les portes GIT-7 existantes restent valides ; une action
imprévue et dangereuse doit être parquée, pas approuvée par un autre LLM. Cette version ne
fournit pas de garantie de sandbox absolue, de mesure de coût fournisseur native, de clients API propriétaires,
ni de déploiement autonome en production.
