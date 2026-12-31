# Pilote M9 — collecte documentaire fictive

Ce matériel de benchmark est hors du framework distribué. Il crée un dépôt jetable,
sans remote ni code métier préécrit. P0 ne sollicite aucun LLM. La fixture fixe la
conception, les interactions, le modèle, les contrats et six tranches préplanifiées.
Le rôle Planner n'est donc pas mesuré dans ce premier essai, pour isoler les variables.

## Préparer puis approuver

Depuis le checkout du framework :

```bash
bash docs/design/pilot-django/prepare.sh /absolute/path/to/new-pilot
cd /absolute/path/to/new-pilot
# Lire specs/PROJECT_DESIGN.md, BACKLOG.md et SPEC_MASTER.md.
bash .agents-fw/scripts/design-gate.sh approve --confirm
git add specs/DESIGN_APPROVAL
git commit -m 'docs: approve pilot design'
```

Alternativement, après validation préalable, ajouter `--approve` à prepare.sh pour
inclure le sceau au commit initial. Un répertoire existant est refusé.

## Préconditions sur l'hôte de test

Python 3.12, pnpm, instance PostgreSQL jetable dédiée avec rôle autorisé à créer
sa base de test, hôtes d'agents configurés et identifiants sélectionnés explicitement.
Ne jamais réutiliser une base réelle. Pour chaque candidat et chaque essai, même
interpréteur, mêmes versions résolues, même fixture, base isolée et vide.
Un environnement virtuel externe au clone est recommandé ; installer les dépendances
de requirements.txt puis conserver le résultat de pip freeze et les versions d'outils
à côté du rapport (pas de credentials). La résolution n'est pas figée dans ce jalon.

Démarrer PostgreSQL sur l'hôte de test et fournir les variables
`PILOT_DB_NAME`, `PILOT_DB_USER`, `PILOT_DB_PASSWORD`, `PILOT_DB_HOST`,
`PILOT_DB_PORT` (facultative) et `PILOT_SECRET_KEY` (aléatoire, dédiée au test).
`python -m pytest` doit être vert avant toute session. Le bootstrap ne contient
aucun compte ni donnée réelle.

## Exécuter un cycle local

Environnement privé de l'opérateur (exemple, noms de modèles à renseigner) :

```bash
export AGENTS_FW_ADVISOR_CMD='bash .agents-fw/scripts/agent-run.sh codex'
export AGENTS_FW_EXECUTOR_CMD='bash .agents-fw/scripts/agent-run.sh opencode'
export AGENTS_FW_REVIEWER_CMD='bash .agents-fw/scripts/agent-run.sh claude'
# AGENTS_FW_ADVISOR_MODEL, AGENTS_FW_EXECUTOR_MODEL, AGENTS_FW_REVIEWER_MODEL
# doivent être renseignés selon les hôtes configurés.
export AGENTS_FW_PUBLISH=local
export AGENTS_FW_PROTECTED='requirements.txt pytest.ini backend/tests/test_environment.py'
export AGENTS_FW_SETUP_CMD='if [ -f frontend/pnpm-lock.yaml ]; then pnpm --dir frontend install --frozen-lockfile; fi'
export AGENTS_FW_TEST_CMD='python -m pytest'
export AGENTS_FW_CHECK_CMD='python backend/manage.py check && if [ -f frontend/pnpm-lock.yaml ]; then pnpm --dir frontend typecheck && pnpm --dir frontend build; fi'
export AGENTS_FW_HOLDOUT_CMD='python -m pytest -c pytest.ini "$HOLDOUT_DIR"'
bash .agents-fw/scripts/factory-supervisor.sh run --max 40 --jobs 1
```

Ces commandes supposent un environnement dédié déjà provisionné. Isoler les agents
avec un wrapper approprié et limiter leurs accès ; un clone Git seul ne protège
pas les tests externes ni les credentials. Les instructions et le code du candidat
restent non fiables ; lancer ses tests dans un environnement isolé sans secrets.
Ne pas monter le répertoire d'évaluation dans les conteneurs agents.

## Verdict externe

Dans le clone final (avec dépendances frontend installées), exécuter depuis l'hôte
de confiance, à l'aide du chemin absolu vers ce checkout du framework :

```bash
bash /absolute/framework/docs/design/pilot-django/evaluation/evaluate.sh
```

Les tests couvrent les sessions et CSRF, la séparation tenants, rôles, CRUD,
filtres, versions immuables, transitions, compteurs et soumissions concurrentes.
Le verdict inclut aussi le contrat OpenAPI, la génération sans drift, le typecheck
et le build. Le code de retour est le verdict ; aucune note subjective du LLM.
Les tests ne prouvent pas toutes les propriétés de sécurité, ni la qualité UX.

Pour comparer un rôle à la fois, utiliser le benchmark existant avec
`AGENTS_FW_BENCH_ASSERT_CMD` pointant sur evaluate.sh (chemin absolu), puis
`benchmark.sh run executor ...`. Pour plusieurs essais, prévoir des bases jetables
isolées et les nettoyer entre runs ; le benchmark exécute les essais séquentiellement.
Mesurer le coût à partir d'une source de facturation fiable, jamais d'un prix
inventé. Un résultat n'est valide que si l'environnement, la version des outils,
les modèles et le SHA initial sont documentés.
