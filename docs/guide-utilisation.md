# Guide d'utilisation

> Mise à jour du socle : pour un nouveau projet, le design doit être scellé avant la factory.
> Les profils de langage et les commandes de modèles sont configurables. Voir [Factory portable](design/factory-portable.md).


Ce guide explique comment installer et utiliser `agents-framework` sur un projet, du premier
`init.sh` jusqu'à la première sous-spec livrée. Pour le pourquoi et la vue d'ensemble, voir le
[`README`](../README.md). Pour les décisions de conception, voir
[`docs/decisions-log.md`](decisions-log.md).

## 1. Prérequis

- `bash` (macOS 3.2 ou Linux), `git`.
- Un hôte agent : Kilo Code, Claude Code, Aider, Codex, OpenCode, etc.
- Aucune dépendance runtime : pas de `jq`, pas de Python, pas de réseau.

Vérifier :

```bash
bash --version
git --version
```

## 2. Installer le cadre dans un projet

Cloner le cadre une fois :

```bash
git clone https://github.com/Anco91/agents-framework.git ~/agents-framework
```

Puis l'installer dans le projet cible, neuf ou existant :

```bash
~/agents-framework/init.sh install /chemin/du/projet --host kilo,claude,skills
```

Choisir les hôtes utiles :

| Hôte | Fichiers créés |
|---|---|
| `claude` | `CLAUDE.md` |
| `kilo` | `.kilo/agents/agents-fw-advisor.md`, `agents-fw-executor.md`, exemple `kilo.jsonc` |
| `aider` | `.aider.conf.yml` |
| `skills` | `.agents/skills/agents-fw-<procédure>/SKILL.md` |

Sans `--host`, seuls le bloc géré et `.agents-fw/` sont installés. `init.sh hosts` liste les
fichiers de chaque hôte.

Ce que l'installation fait :

- ajoute un bloc géré dans `AGENTS.md`, entre `<!-- agents-fw:start -->` et `<!-- agents-fw:end -->` ;
- copie règles, standards, procédures, templates et scripts dans `.agents-fw/` ;
- crée `ARCHITECTURE.md`, `specs/SPEC_MASTER.md` et `docs/handoffs/` s'ils manquent ;
- ne touche pas au reste de `AGENTS.md`, ni à `openspec/`, ni à `skills/`.

## Adopter dans un projet existant

Un projet qui a déjà des règles d'agent (Claude, Cursor, Kilo, Copilot, Aider) passe au cadre sans rien perdre.

```bash
./init.sh adopt /chemin/vers/projet --host claude          # simulation : ne change aucun fichier
./init.sh adopt /chemin/vers/projet --host claude --apply  # sauvegarde puis installe
```

La simulation affiche `would move <chemin>` pour chaque élément, `left alone` pour `.claude/settings.json` et
`.mcp.json`, puis le contenu des fichiers concernés : l'Advisor y reprend les faits du projet (build, stack,
domaine) dans `ARCHITECTURE.md`. Avec `--apply`, chaque élément est déplacé (jamais supprimé) vers
`.agents-fw/backup/<horodatage>/` avec le même chemin relatif, puis l'installation habituelle s'exécute.
Un second `--apply` n'a rien à déplacer : `nothing to adopt`.

Éléments déplacés : `CLAUDE.md`, le contenu de `.claude/rules`, `.claude/agents` et `.claude/skills`,
`.cursorrules`, le contenu de `.cursor/rules` et `.kilocode/rules`, `.github/copilot-instructions.md`,
`CONVENTIONS.md`. Les noms en `agents-fw-` et un `CLAUDE.md` identique à celui du cadre sont ignorés.

### Étapes manuelles (jamais touchées par `adopt`)

- `.claude/settings.json` : ouvrir le fichier et y ajouter à la main les hooks de
  `adapters/claude/settings.example.json` (clé `hooks` : ledger et gauge), sans écraser vos
  permissions. Pas de `jq` requis.
- `.mcp.json` : conservé tel quel ; vérifier simplement que les serveurs MCP restent valides.
- `~/.claude` (règles globales) : non modifié. Ces règles ne remplacent pas TEST-1..3 ni la séparation des rôles
  (voir `core.md`) ; retirez celles qui les contredisent.

### Nouveau projet

Pas de fichiers existants : `./init.sh install /chemin/vers/projet`, puis la section 2.

### Restaurer

La sauvegarde est faite de fichiers ordinaires : `mv .agents-fw/backup/<horodatage>/<chemin> <chemin>` pour
remettre un fichier à sa place d'origine.

## 3. Vérifier l'installation

```bash
cd /chemin/du/projet
bash .agents-fw/scripts/arch-check.sh ARCHITECTURE.md
bash .agents-fw/scripts/lint-docs.sh .agents-fw
```

Les deux commandes doivent sortir avec le code 0. `arch-check` échoue tant que le registre de
`ARCHITECTURE.md` ne couvre pas les dossiers déclarés : c'est normal au premier lancement.

## 4. Remplir `ARCHITECTURE.md`

C'est la carte que lit l'agent avant toute recherche. Trois sections comptent :

1. **Module map** : une ligne par module, son rôle, ses collaborateurs.
2. **Declared folders** : les dossiers de code réutilisable, un par ligne, terminés par `/`.
3. **Reuse registry** : chaque fichier ou dossier déclaré, avec son type et son usage.

Exemple minimal :

```markdown
## Declared folders

- `src/domain/`
- `src/server/`

## Reuse registry

| Path | Kind | Purpose |
|---|---|---|
| `src/domain/` | folder | Règles métier pures |
| `src/server/` | folder | Services et accès base |
```

Puis :

```bash
bash .agents-fw/scripts/arch-check.sh ARCHITECTURE.md
```

Un fichier non déclaré dans un dossier déclaré fait échouer la commande. Le registre reste vrai
dans le même commit que le code.

## 5. Écrire la première sous-spec (rôle Advisor)

Utiliser un modèle fort, en session courte. Le prompt type :

```text
Rôle : Advisor.
Lis AGENTS.md, ARCHITECTURE.md, specs/SPEC_MASTER.md.
Écris specs/01-<slug>.md à partir de .agents-fw/templates/SUB_SPEC.md.
Une seule livraison observable. Cadre complet : créer, modifier, lire, réutiliser,
librairies, interdits. Écris les tests verrouillés et prouve qu'ils échouent.
Ne touche à aucun fichier hors de la sous-spec et des tests.
```

Le **Cadre** doit permettre à un Executor peu cher de coder sans ouvrir un fichier hors de la
liste de lecture, sans choisir un nom, un chemin ou une librairie.

Règles utiles :

- une sous-spec = une branche = une PR ;
- une sous-spec ≤ ~150 lignes et ≤ ~8 fichiers de production ;
- seulement la prochaine sous-spec est détaillée ; les suivantes restent des lignes d'index.

## 6. Verrouiller les tests

L'Advisor écrit les tests avant le code. Ils doivent échouer. Puis il renseigne l'en-tête :

```yaml
status: ready
locked_at: <sha du commit qui contient les tests>
locked_tests:
  - tests/test_<slug>.sh
```

Vérifier :

```bash
bash .agents-fw/scripts/test-lock.sh specs/01-<slug>.md
```

Le script échoue si un test verrouillé a changé depuis `locked_at`.

## 7. Valider la sous-spec

Plus d'étape humaine : le **PM** valide après le kickoff (`procedures/kickoff.md`). Trois voix
(Produit, Architecte, Sceptique) écrivent quelques lignes dans `design.md`, le PM tranche en
choisissant l'option recommandée (AUTO-1, AUTO-6). Tu n'es sollicité que pour les portes GIT-7
(test verrouillé modifié, auth/secrets/CI, migration, suppression de fichier étranger, release).

Lancer l'équipe : `claude --agent agents-fw-pm`, puis donner l'objectif. Le PM enchaîne
explorer → proposer → kickoff → tests → Executor → revue → merge (`procedures/pm-loop.md`).
Pour lancer l'Executor à la main, créer un handoff :

```bash
bash .agents-fw/scripts/new-handoff.sh openspec/changes/<id>/frame.md
```

Remplir le fichier produit dans `docs/handoffs/`, puis coller le bloc final dans une session
neuve :

```text
NEXT SESSION
Role: executor
Read: AGENTS.md, ARCHITECTURE.md, docs/handoffs/<date>-<id>.md
Sub-spec: openspec/changes/<id>/frame.md (master: specs/SPEC_MASTER.md)
First action: <une phrase>
```

## 8. Exécuter (rôle Executor)

Modèle Flash, session neuve, aucune conversation précédente. Prompt type :

```text
Rôle : Executor.
Lis uniquement le handoff, la sous-spec et les fichiers de sa section Read.
Implémente le Cadre. Ne modifie aucun test verrouillé.
Lance les tests. Si le Cadre est ambigu, arrête-toi et signale-le.
```

Contrôles après exécution :

```bash
bash .agents-fw/scripts/test-lock.sh specs/01-<slug>.md
bash .agents-fw/scripts/arch-check.sh ARCHITECTURE.md
```

L'Executor peut proposer de nouveaux tests, jamais modifier un test verrouillé. Un test qui semble
faux se traite dans la section « Test change requests » de la sous-spec : seul l'Advisor le corrige,
puis le reverrouille.

## 9. Revue et livraison

Faire relire par une autre famille de modèle :

```text
Rôle : Reviewer.
Vérifie le diff contre le Cadre, les critères d'acceptation et les standards.
Lance test-lock, arch-check et les tests. Une ligne par écart, avec correctif.
```

Puis :

1. mettre à jour `ARCHITECTURE.md` si le code ajoute un module ou une réutilisation ;
2. mettre à jour la ligne de la sous-spec dans `specs/SPEC_MASTER.md` ;
3. ouvrir la PR avec le trailer `Spec: specs/01-<slug>.md` ;
4. écrire le handoff de livraison et terminer la session par le bloc `NEXT SESSION`.

## 10. Mettre à jour le cadre

```bash
cd ~/agents-framework && git pull
./init.sh update /chemin/du/projet
```

- Un fichier du cadre modifié localement est conservé ; la nouvelle version arrive en `.new`.
- `--force` remplace les fichiers modifiés.
- Les fichiers retirés en amont sont supprimés seulement s'ils n'ont pas été modifiés localement.

## 11. Petite correction sans spec

Pour ≤ 3 fichiers, sans nouveau module ni règle métier :

```bash
git commit -m "fix: <résumé>" -m "Track: fast"
```

Retrouver ces commits :

```bash
git log --grep "Track: fast"
```

Tout le reste passe par une sous-spec.

## Politique d'outils

Ordre de choix (CTX-8) : registre de `ARCHITECTURE.md`, puis lecture par plage ou LSP/Serena, puis
recherche limitée à un dossier déclaré, puis Context7 ou la doc officielle pour les API de
bibliothèques.

Avec l'hôte `claude`, `init.sh` copie deux exemples dans `.agents-fw/adapters/claude/` :
`settings.example.json` (clé `permissions.deny`) et `mcp.example.json` (serveur Context7). Le cadre
ne crée ni ne modifie jamais `.claude/settings.json` ni `.mcp.json`. Fusion à la main, sans `jq` :

1. Ouvrir `.claude/settings.json` (le créer s'il n'existe pas).
2. Copier le tableau `deny` de l'exemple dans `permissions.deny`, en gardant vos entrées existantes.
3. Copier l'entrée `context7` de `mcp.example.json` dans `mcpServers` de `.mcp.json`.
4. Vérifier que chaque fichier reste du JSON valide (virgules, accolades).

Kilo et Aider ne sont pas couverts par cette politique.

## Coexister avec OpenSpec

OpenSpec est le format de spec **par défaut** (WF-9). Une sous-spec est un *change* OpenSpec :
`openspec/changes/<id>/` contient `proposal.md`, les deltas `specs/`, `design.md` et `tasks.md`, plus un
`frame.md` du cadre (en-tête `id`, `tier`, `locked_at`, `locked_tests`, Cadre, tests). Les scripts
(`test-lock.sh`, `new-handoff.sh`) prennent le chemin de ce `frame.md`.

Le flux ne s'arrête pas : explorer, proposer, dérouler `tasks.md`, archiver
(`.agents-fw/procedures/openspec-flow.md`). Les skills `openspec-*` viennent d'OpenSpec lui-même.

`init.sh` ne touche jamais au dossier `openspec/` et ne lance jamais `npx` : `install` et `update` le
laissent identique, octet par octet. C'est l'agent (ou toi) qui initialise OpenSpec une fois par projet.

Marche à suivre :

1. Dans le projet : `openspec init --tools claude` (ou `npx -y @fission-ai/openspec@latest init --tools claude`).
   Sans node, le cadre retombe sur le gabarit `SUB_SPEC.md` dans `specs/`. Chaque
   sous-spec a alors son dossier `specs/<id>/` pour `review.md` et les tests cachés publiés.
2. Dans `specs/SPEC_MASTER.md`, la colonne Sous-spec pointe vers `openspec/changes/<id>/frame.md`.
3. Après `archive`, OpenSpec déplace le dossier vers `openspec/changes/archive/<date>-<id>/` : mettre à
   jour le chemin du master dans le même commit. L'`id` ne change jamais.

## Enchaîner les sessions sans toi

Une session ne peut pas se « /new » elle-même : aucun script lancé depuis la session ne remplace
l'écran en cours. Ce qui marche : une boucle **extérieure**, lancée une fois par toi, qui démarre un
`claude -p` neuf pour chaque session, avec le bloc `NEXT SESSION` du dernier handoff.

```bash
export AGENTS_FW_RELAY_CMD='claude -p --permission-mode acceptEdits --allowedTools "Bash(git:*) Bash(gh:*) Bash(bash:*) Bash(openspec:*) Edit Write Read"'
bash .agents-fw/scripts/relay.sh --max 10
```

Pas de `--dangerously-skip-permissions` : liste les outils autorisés. Ajuster les outils au projet.
La boucle s'arrête quand le bloc contient `Stop: done` ou `Stop: human-gate: <raison>`, que tout le
master est `done`, qu'une session n'a écrit aucun nouveau handoff, que `.agents-fw/STOP` existe ou
après `--max` sessions. Code de sortie : 0 fini ou en attente de toi, 3 pas de progrès, 4 max atteint,
5 commande en échec.

Pour livrer un backlog entier, utilise plutôt l'usine ci-dessous.

### L'usine : une commande, aucune session à ouvrir

Copie `.agents-fw/templates/BACKLOG.md` vers `specs/BACKLOG.md`, écris une feature par ligne, commite,
puis lance **dans un terminal, hors de Claude** :

```bash
export AGENTS_FW_TEST_CMD='npm test'          # tous les tests, obligatoire
export AGENTS_FW_SETUP_CMD='npm ci'           # dépendances, pour chaque clone neuf
export AGENTS_FW_HOLDOUT_CMD='npx vitest run --dir "$HOLDOUT_DIR"'   # à adapter au projet
export AGENTS_FW_ADVISOR_CMD='claude -p --model opus --permission-mode acceptEdits --allowedTools "Bash(git:*) Bash(bash:*) Bash(npm:*) Edit Write Read"'
export AGENTS_FW_EXECUTOR_CMD='claude -p --model sonnet --permission-mode acceptEdits --allowedTools "Bash(git:*) Bash(bash:*) Bash(npm:*) Edit Write Read"'
export AGENTS_FW_REVIEWER_CMD="$AGENTS_FW_ADVISOR_CMD"
bash .agents-fw/scripts/factory.sh run --max 8
```

Pour chaque ligne : planification, cadrage et tests verrouillés, exécution, contrôles, PR et
CI, review, puis fusion sur GitHub. Une session neuve par rôle. La branche locale suit.

- **GitHub** : il faut un dépôt distant `origin`, la commande `gh` connectée (`gh auth login`), le droit de
  pousser et les « merge commits » autorisés (un squash perdrait les commits de tests verrouillés). C'est
  vérifié avant la première session. Pousse ton backlog avant de lancer : des commits locaux non poussés
  arrêtent l'usine au lieu d'être publiés sans te le dire.
- **CI** : tout doit être vert sur le commit exact. Rouge : retour à l'Executor avec les logs. Annulée,
  absente ou trop longue (`AGENTS_FW_CI_TIMEOUT`, 1 h) : la ligne est mise de côté avec sa PR ouverte,
  `retry` relit la CI. Sans workflow dans le dépôt, seuls les contrôles de l'usine décident.
- **Jetons** : `GH_TOKEN` et `GITHUB_TOKEN` sont retirés de l'environnement des agents et des tests. La CI,
  elle, exécute le code des agents : ne lui donne pas de secrets de production.
- **Sans GitHub** : `AGENTS_FW_PUBLISH=local` fusionne seulement en local.

- **Contrôles** : l'usine les refait elle-même, avec ses propres scripts et tous les tests sur un clone
  neuf. Elle refuse une tranche qui touche un test déjà intégré, un chemin protégé ou un fichier hors
  Frame. Les tests cachés sont sortis du clone avant l'Executor.
- **Échec** : 3 essais, chacun dans une session neuve, puis l'Advisor recadre une fois, puis la ligne est
  mise de côté et la suivante démarre. `factory.sh status` les liste, `factory.sh retry <id>` reprend.
- **Arrêt** : `touch .agents-fw/STOP`, ou `--max` sessions (40 par défaut). `run` reprend au même point.
- **Limite d'abonnement** : un échec rapide de l'hôte ne compte pas ; nouvel essai toutes les 15 minutes.
- **À régler** : `AGENTS_FW_PROTECTED="package.json migrations/"` protège d'autres chemins. Sans cela, un
  agent dont le Frame contient la configuration des tests peut les affaiblir.
- **Isolement** : le clone n'est pas une sandbox. Pour tourner sans surveillance, les commandes
  `AGENTS_FW_*_CMD`, tests compris, doivent lancer un conteneur qui ne monte que le dossier courant.
- Codes de sortie : 0 fini, 2 configuration, 3 fini avec des lignes de côté, 4 max atteint, 5 hôte en échec.

« Zéro régression » vaut pour ce que les tests intégrés vérifient, pas au-delà.

### Quand un programme pilote les agents

Une usine logicielle qui lance elle-même chaque session et fusionne après sa propre porte définit
`AGENTS_FW_ORCHESTRATED=1` (AUTO-7). L'agent joue alors un seul rôle sur une seule sous-spec, commite et
s'arrête : ni push, ni PR, ni merge, ni sous-agent. `relay.sh` refuse de démarrer dans ce mode.

## 12. Protections de coût

- Une clé OpenRouter par outil, avec plafond de crédit.
- Suivre `Activity`, pas seulement le solde.
- Rôles par capacité, jamais par slug figé.
- Complétion locale ou Copilot, jamais un modèle de chat payant.
- Pas de mode Orchestrator Kilo.
- Handoff dès qu'un seuil SES-2 est atteint : ~30 échanges, ~40 appels d'outils, 3 échecs
  identiques, fichier hors Cadre, test douteux, ou demande humaine.

## 13. Dépannage

| Symptôme | Cause probable | Correctif |
|---|---|---|
| `AGENTS.md has malformed agents-fw markers` | marqueurs dupliqués ou inversés | garder un seul couple start/end, relancer `init.sh update` |
| `unregistered file: ...` | fichier ajouté dans un dossier déclaré | l'ajouter au registre ou le sortir du dossier |
| `registry path does not exist` | fichier déplacé | corriger `ARCHITECTURE.md` |
| `test-lock` échoue | test verrouillé modifié | restaurer le test, ou laisser l'Advisor le corriger et reverrouiller |
| fichier `.new` après `update` | fichier local modifié | comparer, puis `--force` si la version locale doit disparaître |
| `NEXT SESSION block differs` | template et procédure handoff divergents | resynchroniser `framework/templates/HANDOFF.md` et `framework/procedures/handoff.md` |

## 14. Ce dépôt se mange sa propre cuisine

Ce dépôt est lui-même un projet pilote :

- [`ARCHITECTURE.md`](../ARCHITECTURE.md) : registre du framework ;
- [`specs/SPEC_MASTER.md`](../specs/SPEC_MASTER.md) : index des sous-specs ;
- [`specs/01-lint-docs-line-count.md`](../specs/01-lint-docs-line-count.md) : première sous-spec ;
- [`docs/handoffs/`](handoffs/) : handoffs Advisor → Executor → Advisor.

Les scripts sont lancés directement depuis `framework/scripts/`, sans copie `.agents-fw/` : la
source de vérité reste `framework/`.

## 14b. Skill `ponytail` (code minimal)

Le bloc géré charge le skill `ponytail` de l'hôte s'il est installé, comme `caveman`. Il n'est pas
copié dans le framework.

Installation pour Claude Code :

```text
/plugin marketplace add DietrichGebert/ponytail
/plugin install ponytail@ponytail
```

Pour les autres hôtes, copier son `AGENTS.md` dans les règles du projet, hors du bloc géré.

La règle ROLE-12 fixe les priorités : le Frame, les tests verrouillés et la sous-spec passent avant
ponytail.
- L'Executor applique l'échelle de solutions de ponytail à l'intérieur du Frame. Il n'utilise
  jamais le mode `ultra`.
- Le reviewer peut lancer `/ponytail-review` en plus de sa revue habituelle.
- Les benchmarks du projet ponytail sont auto-déclarés. Ils seront mesurés lors du pilote (row 19).

## 14c. Ledger d'événements (traçabilité)

Les hooks de l'hôte écrivent chaque événement : début de session, prompt, appel d'outil, résultat,
fin de tour. Les événements vont dans `.agents-fw/runs/<session>.jsonl`, à raison d'une ligne
JSON chacun.
- Chaque ligne porte le sha256 de la ligne précédente : une ligne modifiée, supprimée ou déplacée
  casse la chaîne.
- Le modèle n'écrit jamais dans ce journal.
- Le dossier est gitignoré, car il contient les prompts et le code.

```bash
.agents-fw/scripts/ledger.sh verify <session>   # OK <n> <head> ou BROKEN at seq <n>
.agents-fw/scripts/ledger.sh seal <session>     # écrit docs/runs/<session>.summary, affiche le trailer
```

Le dernier commit de la session contient le résumé et le trailer `Run: <session>@<head12>`
(GIT-1).

Limite : avant le seal, un agent qui a accès à Bash peut réécrire tout le fichier. Le trailer
commité est la vraie ancre. Le journal reste un témoin écrit par le harness : sans réseau, pas de
second témoin côté fournisseur.

## 14d. Phases et gates (contrôle en code)

Une sous-spec change de phase uniquement par `phase.sh` (WF-10) :

```bash
S=.agents-fw/scripts; F=openspec/changes/<id>/frame.md
$S/phase.sh advance $F framed            # Frame complet (Create/Modify + Forbidden)
$S/phase.sh run-tests $F -- <cmd>        # enregistre un run rouge
$S/phase.sh advance $F tests-locked      # test-lock + run rouge
$S/phase.sh advance $F executing         # enregistre la base, active frame-guard
$S/phase.sh run-tests $F -- <cmd>        # run vert, au HEAD, sur un arbre propre
$S/phase.sh advance $F review            # block check, test-lock, run vert, arch-check
$S/phase.sh advance $F done              # review.md : « Verdict: approve »
$S/gate.sh $F                            # en CI : tout revérifier
```

Points clés :
- La vérité est `docs/phases/<id>.jsonl`, commité et chaîné par hash. Le `phase:` du front
  matter n'en est qu'un miroir, et `gate.sh` rejette un miroir falsifié.
- Le block check compare le diff git aux chemins du Frame. C'est la vraie garantie, Bash compris.
- `frame-guard.sh` n'est qu'un tripwire sur les Edit/Write.
- Pour la CI d'un projet, lancer le gate **pris dans la révision de base**, pas celui de la branche
  (sinon le gate se juge lui-même), puis relancer les tests verrouillés et les held-out publiés :

  ```bash
  tmp=$(mktemp -d); git archive origin/main .agents-fw/scripts | tar -x -C "$tmp"
  bash "$tmp/.agents-fw/scripts/gate.sh" openspec/changes/<id>/frame.md --base origin/main
  <commande de tests>   # la CI est le témoin : les événements tests/holdout du ledger sont des déclarations
  ```

- Le contrat du Frame est figé dès `executing` : chemins, tests verrouillés, `locked_at`,
  `holdout_sha` et obligations. L'élargir ou reverrouiller fait échouer le block check, et un
  reverrouillage est un gate humain (GIT-7).
- Les fichiers de `.agents-fw/` ne sont pas exemptés, sauf `.state/`, `runs/` et `holdout/`.
  `gate.sh` vérifie leurs hashes dans `.agents-fw/MANIFEST`.
- Les hooks appellent `"$CLAUDE_PROJECT_DIR"/.agents-fw/scripts/…` et se placent dans ce dossier :
  sinon, un hook lancé depuis un autre dossier ne trouve pas le script et laisse tout passer.

## 14e. Tokens, coût et plafond (CTX-9, CTX-10, SES-2)

```bash
.agents-fw/scripts/usage.sh <transcript.jsonl>     # input, cache_creation, cache_read, output, context
AGENTS_FW_PRICE='3,3.75,0.3,15' .agents-fw/scripts/usage.sh <transcript>   # + cost (vos prix, par million)
init.sh install <projet> --host claude --hooks     # crée .claude/settings.json s'il n'existe pas
```

La mesure :
- Le transcript Claude est dédoublonné par message.
- Si le transcript est absent ou illisible, la valeur est `unknown`. Rien n'est estimé.
- Le résumé scellé d'une session (`ledger.sh seal`) contient une section `tokens:`.

La gauge :
- `AGENTS_FW_TOKEN_LIMIT` vaut 100000 par défaut. À cette taille de contexte, la gauge affiche
  `HANDOFF NOW`.
- Au-delà de la limite plus 20 %, le hook PreToolUse bloque tout, sauf l'écriture et le commit
  du handoff.
- Le hook Stop refuse de finir le tour tant qu'aucun handoff plus récent n'existe.

Pourquoi ne pas « compresser » le contexte : avec le cache de préfixe, réécrire l'historique coûte
plus cher qu'il ne fait gagner (voir `docs/design/harness-research.md` §3.4). La bonne mesure est
le coût par sous-spec acceptée.

## 14f. Tests held-out et obligations (TEST-9)

```bash
S=.agents-fw/scripts; F=openspec/changes/<id>/frame.md
# Advisor : écrire .agents-fw/holdout/<id>/*, puis
$S/holdout.sh seal $F                                   # holdout_sha: dans le front matter
# Reviewer :
$S/holdout.sh run $F -- sh -c 'for t in "$HOLDOUT_DIR"/*; do sh "$t" || exit 1; done'
$S/holdout.sh publish $F                                # copie à côté du frame pour le commit
```

Fonctionnement :
- `done` exige un run vert du digest scellé, au HEAD courant.
- Si le Frame contient des `## Obligations` numérotées, `done` exige aussi une ligne
  `O<n>: pass` par obligation dans `review.md`.
- Le handoff affiche la ligne `Ledger:`, qui reprend ce que le journal a enregistré, et non ce que
  l'agent affirme.

Ce que ça garantit : les tests sont absents de l'arbre de travail et du diff. Côté Kilo, un deny
propre à l'Executor le décourage de les lire, sans le garantir. L'exemple Claude n'en a pas : ses denies
valent pour tous les rôles et bloqueraient aussi l'Advisor, qui doit écrire ces tests.

## 14g. Mesurer le déterminisme (run-report)

On lance N fois la même sous-spec, chaque fois dans un clone propre avec les hooks installés,
puis :

```bash
.agents-fw/scripts/run-report.sh run1/ run2/ run3/ run4/ run5/
```

Le rapport donne :
- `decision_agreement` : la part des runs qui finissent dans la même phase ;
- `tool_set_agreement` et `tool_sequence_agreement` : la part des runs qui utilisent les mêmes
  outils, et dans le même ordre ;
- `billed_tokens_per_success` : les tokens de tous les runs, divisés par le nombre de runs acceptés.

Une décision stable avec une trajectoire variable est normale (2601.15322). Ce qui compte, c'est
la décision et le coût par succès. Protocole du pilote : `docs/design/pilot-protocol.md`.

## 14h. Skills de l'hôte (SKL)

Seuls les skills listés dans `.agents-fw/standards/skills.md` sont utilisés, chacun pour un rôle
précis. Le Frame, les tests verrouillés et les règles MUST passent toujours avant eux.

| Skill | Rôle | Installation (côté hôte, jamais copié dans le cadre) |
|---|---|---|
| agent-browser | Reviewer : vérifier l'UI de l'app locale | `npm install -g agent-browser && agent-browser install` |
| DESIGN.md / awesome-design-md | Advisor : style visuel, mappé sur les variables shadcn | copier `.agents-fw/templates/DESIGN.md` à la racine ; s'inspirer de github.com/VoltAgent/awesome-design-md sans reprendre de marque |
| graphify | expérimental (row 22) | `uv tool install graphifyy` ; graphe du code seul, sans hooks |
| caveman, ponytail | chat concis, code minimal | voir §14b |

Écartés après lecture : napkin, skill-creator, impeccable, hallmark. Les raisons sont données dans
le registre.

## 15. Références

| Sujet | Fichier |
|---|---|
| Règles workflow, rôles, sessions, tests | `framework/rules/` |
| Standards et code de référence | `framework/standards/` |
| Pas-à-pas Advisor, Executor, Reviewer | `framework/procedures/` |
| Templates de documents | `framework/templates/` |
| Scripts de contrôle | `framework/scripts/` |
| Hôtes et preuves | [`docs/hosts.md`](hosts.md) |
| Décisions et mesures | [`docs/decisions-log.md`](decisions-log.md) |
