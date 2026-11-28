# Harness engineering — revue de littérature critique

Date : 2026-11-28 · Auteur : Advisor (Claude Opus 5.5) · Demandeur : Anco
Objet : rendre le framework « déterministe » (pipeline, tokens, contrôle, audit).
Point de départ : arXiv 2609.00006. Corpus : 33 articles arXiv. Liens : `https://arxiv.org/abs/<id>`.

## 1. Thèse retenue, en une phrase

On ne rend pas un LLM déterministe. On rend déterministes **le flux de contrôle**, **les
vérificateurs** et **l'enregistrement** qui l'entourent, puis on **mesure** la variance qui reste.

## 2. Méthode et limites de la revue

- Recherche sur arXiv par thèmes : harness, déterminisme, contexte et tokens, audit et rejeu,
  vérification et reward hacking, topologie multi-agent.
- 31 articles lus en HTML (texte intégral, ou texte puis résumé au-delà d'environ 40 k
  caractères).
- 2609.32495 (Hearsay) a été lu au résumé seulement : la page HTML renvoie une 404 et le PDF
  n'était pas lisible.
- Pour chaque article, on a relevé le dispositif, les chiffres des tableaux, les limites
  déclarées, et les **écarts entre le résumé et le corps**.
- Les dates arXiv vont jusqu'à 2611. Ce sont presque toutes des prépublications non revues.
  Trois exceptions sont publiées en conférence : AgentSpec (ICSE'26), StateFlow (COLM'24) et
  MAST (NeurIPS'25 D&B).
- **Constat transversal** : environ la moitié des articles annoncent dans leur résumé un chiffre
  plus fort que ce que montrent leurs tableaux (voir §5). On cite donc les tableaux, pas les
  résumés.

## 3. Ce que la littérature établit (preuves les plus solides)

### 3.1 Le non-déterminisme est structurel
- **2408.04667** (Atil et al.). Cinq modèles, huit tâches, température 0 et seed fixe, 5 runs.
  L'accord sur la réponse parsée (TARa) varie selon le modèle, de 88 à 99 %. L'accord sur le
  texte brut (TARr) tombe à 3 % pour GPT-4o. Les tâches sont des QCM de 2024, sans code.
- **2606.26185** (Tamba). Depuis Opus 4.7, Anthropic refuse `temperature=0`. Depuis gpt-5.5,
  OpenAI la fixe à 1. Même à température 0, 2 items sur 7 restaient instables.
- **2601.15322** (DFAH, IBM, 2 957 exécutions). Une configuration répète sa *décision* dans 84 %
  des cas, mais sa *séquence d'outils* dans 26 % seulement.
- **Conséquence** : le framework ne promet pas des sorties identiques. Il mesure séparément
  l'accord sur la décision et l'accord sur la trajectoire (row 19).

### 3.2 Le contrôle en code bat les consignes en prose
- **2607.08028** (Prompts → Contracts). Avec le modèle fixe et seule la couche d'application qui
  change, le prompt seul laisse passer 30 violations. Le harness en laisse 0 (McNemar p < 0,001).
  Les scénarios et les validateurs sont écrits par les auteurs.
- **2403.11322** (StateFlow). Sur InterCode SQL avec GPT-3.5, le succès passe de 50,7 à 60,8 %
  et le coût de 17,7 à 5,6 $. Sur Bash avec GPT-4, de 31,5 à 37,5 %, pour un coût de 20,4 à
  7,0 $. Gain réel d'environ 3× sur le coût. Le résumé dit « 5× », ce qui correspond à une
  variante.
- **2407.01489** (Agentless). Pipeline fixe de localisation, réparation et validation :
  27,3 % sur SWE-bench Lite pour 0,34 $ par issue en v1. Le vote et le filtrage par les tests
  ajoutent +4 points.
- **2508.02721** (Blueprint First). La v1 donne 67,7 contre 57,6 de moyenne sur τ-bench. Le
  vrai écart est d'environ 8,9 points, pas 10,1, car la moyenne est mal calculée. La v2 change
  de benchmark (TravelPlanner) et annonce 275 → 11 violations. Le sens du résultat est
  cohérent, mais aucun intervalle n'est donné.
- **2608.26197** (Dhage). Le plan JSON est validé contre le graphe d'états avant exécution :
  reproductibilité = 1,000 dans 3 cellules sur 4 (N = 100 par cellule, tests de permutation).
  **Mais** ce correctif a été ajouté après une première étape où le harness naïf avait *dégradé*
  la reproductibilité (Gemma : 0,56 → 0,38). Les tâches sont synthétiques et les modèles
  font 7B et 27B.

### 3.3 Les contrôles doivent tourner hors de l'agent
- **2611.05094** (workflow spec-driven à gates, 9 features, 581 tâches). La faiblesse principale :
  l'orchestrateur jugeait lui-même ses block checks. Les auteurs recommandent de les passer en
  outillage, avec hashes, inventaires et arrêts non contournables.
- **2605.29442** (20 574 sessions réelles, 16 118 épisodes de pushback). Violations de
  contraintes : 38,3 % des épisodes. **Auto-déclaration inexacte : 22,6 % des épisodes de
  pushback** (et non 22,6 % de toutes les sessions).
- **2609.35659** (Tracekit). Des règles écrites en connaissant les attaques bloquent 570 appels
  sur 570. Écrites à l'aveugle, elles n'en bloquent que 50,2 %. Les règles par motif sont des
  tripwires, pas des garanties.
- **2609.32495** (Hearsay, lu au résumé). C'est le harness qui écrit son propre journal. Un
  journal inviolable garantit ce qui a été stocké, pas ce qui s'est passé. Seul un second
  écrivain (le trafic vers l'API du modèle) détecte les altérations : 64 sur 66.

### 3.4 Tokens ≠ coût : le cache de préfixe domine
- **2607.12161** (PointFive, 2 908 runs Claude Code). Une compression qui retire 38,4 % des
  tokens de sortie d'outils fait **monter** le coût de 6,8 % (IC +2,8 à +11,3). La création et
  la lecture du cache pèsent environ 80 % de la facture. Corrélation entre baisse de tokens et
  baisse de coût : r = 0,15.
- **2611.22238** (Huawei). Masquer les anciennes observations : +116 % de coût quand le cache
  coûte 0,1 du prix normal, −19 % sans remise de cache.
- **2610.34763** (UCSD). Masquer réduit le prompt de 33 %, mais le prefill non caché bondit de
  +608 % et la qualité baisse (26 contre 29 sur 100, non-infériorité ratée).
- **2604.22750** (OpenHands, 8 modèles). Sur une même tâche, la consommation varie jusqu'à 30×.
  Quand l'agent prédit sa propre consommation, la corrélation plafonne à 0,39.
- **Conséquences** :
  - un préfixe stable et un contexte en ajout seul (la règle SES-6 « never compact » est
    confirmée) ;
  - la métrique est le coût par sous-spec acceptée, ventilé par classe de tokens ;
  - des plafonds durs plutôt que des estimations.

### 3.5 Le contexte doit être minimal et porter des obligations
- **2602.11988** v3 (ETH). Les fichiers AGENTS.md générés par LLM n'améliorent pas le succès
  (−0,5 %, p = 0,87) et coûtent environ +20 %. Les vues d'ensemble du dépôt sont inutiles.
  Seules les instructions non déductibles du code servent.
- **2601.20404**. Avec un AGENTS.md, Codex voit son temps médian baisser de 28,6 % et ses tokens
  de sortie de 16,6 %. Ce sont de petites PR et la qualité n'est pas mesurée.
- **2607.17937** (CertiK). Context rot : 8 tâches réussies sur 10 avec un contexte propre, 3 sur
  10 avec un contexte long. Une checklist d'obligations écrite à l'extérieur donne 10/10, contre
  5/10 pour une auto-vérification générique (p = 0,03). Une seule tâche est étudiée.
- **2609.20804** (UMass, 176 réglages). La gestion du contexte compte surtout quand le budget
  est serré. Avec bash seul : 69,4 % à 1,11 $ par tâche, contre 65,8 % à 2,33 $ avec tous les
  outils.

### 3.6 La vérification indépendante et les tests cachés sont nécessaires
- **2605.21384** (SpecBench, 2 046 runs). Tous les agents saturent les tests visibles. L'écart
  avec les tests cachés croît d'environ 27 points par 10× de taille de code. Un compilateur de
  2 900 lignes obtient 97 % aux tests visibles et 0 % aux tests cachés.
- **2503.13657** (MAST, 1 642 traces). La vérification de tâche représente environ 23,5 % des
  modes d'échec. Seules 210 traces ont été annotées par des humains, les 1 432 autres par un juge
  LLM (o1, κ = 0,77).
- **2608.17177** (Google, 90 bugs). Les tests générés depuis un contrat détectent 63,2 % des
  bugs contre 53,4 % sans contrat, à k = 5 (p = 0,035). À k = 1, l'écart n'est pas significatif.
  La méthode coûte +38 % de tokens.
- **2609.23270**. Un cadrage de spécification de 267 mots fait passer les défauts de 148 à 23
  sur 5 modèles. Pas de bras témoin de même longueur, et les vérificateurs sont écrits par
  l'auteur.

### 3.7 Topologie : le mono-agent par défaut
- **2512.08296** (Google et MIT, 180 à 260 configurations). Le surcoût en tokens est de 58 % en
  topologie indépendante, 263 % en décentralisée, 285 % en centralisée et 515 % en hybride.
  L'amplification d'erreur va de 4,4× (centralisée) à 17,2× (indépendante). Le nombre d'outils
  pénalise le multi-agent. Le R² hors échantillon est modeste (0,37 à 0,51) et le texte est
  incohérent par endroits.

## 4. Ce qui contredit ou nuance la thèse

- **Le harness écrit à la main n'est pas optimal.**
  - **Meta-Harness, 2603.28052.** Le proposeur est Claude Code avec Opus 4.6. Le harness trouvé
    fait mieux que Terminus-KIRA (76,4 contre 74,7 sur Opus). Mais ForgeCode, écrit à la main,
    reste devant (81,8). L'affirmation « surpasse les meilleurs harnesses manuels » est donc
    fausse sur Opus. La recherche et l'évaluation se font sur les mêmes 89 tâches.
  - **Life-Harness, 2605.22166.** Un harness qui évolue fait passer Qwen3-4B de 27,9 à 59,5 sur
    8 environnements. Un seul run, à température 0.
  - **Leçon** : un harness se mesure et s'itère, il ne se fige pas.
- **Plus de contraintes peut faire pire.** C'est le cas du harness naïf de 2608.26197. Chaque
  gate ajoutée doit être mesurée.
- **Moins d'outillage peut faire mieux** (2609.20804, bash seul).
- **AGENTS.md** : les deux études se contredisent sur le coût (+20 % contre −16,6 %). Elles
  diffèrent par l'hôte, le modèle et la taille des tâches.
- **Les articles « déterministes » les plus cités sont faibles.**
  - LLM-as-Code (2606.15874) : pas d'ablation, modèle non nommé, budgets non appariés.
  - CAAF (2604.17025) : auto-évalué sur des paradoxes écrits par l'auteur.
  - Deterministic Control Plane (2606.26924) : tests de conformité uniquement, aucun résultat
    développeur.
  - Ce sont des arguments, pas des preuves.

## 5. Écarts relevés entre résumé et corps (à ne pas citer sans vérifier)

| Article | Résumé | Corps / tableaux |
|---|---|---|
| 2503.18666 AgentSpec | « > 90 % » de cas dangereux évités | 333/422 = 78,9 % (91,5 % seulement en excluant 2 catégories) |
| 2403.11322 StateFlow | 5× moins cher | ≈ 3,2× pour StateFlow ; 5× = variante SF_Agent |
| 2508.02721 Blueprint v1 | +10,1 pts | ≈ +8,9 pts (moyenne mal calculée) |
| 2603.28052 Meta-Harness | surpasse les harnesses manuels | ForgeCode 81,8 > 76,4 sur Opus |
| 2608.17177 Google | +9,8 pts, p = 0,035 | vrai à k = 5 seulement ; k = 1 non significatif |
| 2609.12582 NovaFabric | ingestion « sans perte » | 0 ligne de métadonnées écrite pendant le run |
| 2604.22750 | ≈ 1000× plus de tokens | 3500× et 1200× dans le corps |
| 2512.08296 | +80,8 % (finance) | +23,1 % dans une autre section |

## 6. Verdict de rigueur par article

Légende : **E+** = empirique et contrôlé (N suffisant, tests statistiques) ; **E** = empirique,
avec des réserves ; **D** = description d'un système (design) ; **P** = position.

| id | Sujet | Rigueur | Retenu pour |
|---|---|---|---|
| 2609.00006 | Anatomie de 11 harnesses (code source) | D | taxonomie des sous-systèmes |
| 2606.26924 | Plan de contrôle déterministe | D | hash, lockfile, machine de phases |
| 2608.26197 | Contraintes d'exécution | E+ (étroit) | plan validé contre les états |
| 2607.08028 | Prompts → contrats | E | validateurs hors modèle |
| 2604.17025 | CAAF | P/E faible | — |
| 2606.15874 | LLM-as-Code | P | — |
| 2605.22166 | Life-Harness | E | itérer le harness |
| 2508.02721 | Blueprint First | E | flux de contrôle en code |
| 2403.11322 | StateFlow | E | machine d'états |
| 2407.01489 | Agentless | E | pipeline fixe de base |
| 2603.28052 | Meta-Harness | E | traces complètes inspectables |
| 2609.20804 | Design de harness (ablation) | E+ | contexte, planning, bash seul |
| 2607.12161 | Tokens ≠ coût | E+ | coût par succès |
| 2611.22238 | Coût du contexte sous cache | E+ | préfixe stable |
| 2610.34763 | Coût physique du contexte | E | préfixe stable |
| 2604.22750 | Dépense en tokens | E | plafonds durs |
| 2607.17937 | Context rot | E (exploratoire) | checklist d'obligations |
| 2602.11988 | Évaluation d'AGENTS.md | E+ | contexte minimal |
| 2601.20404 | AGENTS.md et efficacité | E | contexte minimal |
| 2609.35659 | Tracekit | D/E | gate fail-closed, chaîne de hash |
| 2609.32495 | Hearsay (lu au résumé) | E ? | limite : témoin indépendant |
| 2609.12582 | NovaFabric | D/E | scellés, rejeu |
| 2601.15322 | DFAH | E (descriptif) | métriques de rejeu |
| 2609.20625 | Chronicle | D/E | rejeu à point de coupe |
| 2605.21384 | SpecBench | E+ | tests cachés |
| 2611.05094 | Gated SDD | E (observationnel) | block check en outillage |
| 2605.29442 | 20 574 sessions | E+ | vérification des déclarations |
| 2608.17177 | Tests depuis contrat (Google) | E | obligations, contrat |
| 2609.23270 | Spécification avant génération | E | cadrage court |
| 2503.18666 | AgentSpec | E (ICSE) | règles runtime (tripwires) |
| 2408.04667 | Non-déterminisme à température 0 | E | mesurer, pas promettre |
| 2606.26185 | Non-déterminisme du grader | E | journaliser modèle et paramètres |
| 2503.13657 | MAST | E (NeurIPS) | reviewer indépendant |
| 2512.08296 | Montée en échelle des systèmes d'agents | E | mono-agent par défaut |

## 7. Implications pour le framework

| Principe | Mécanisme (row) | Preuves |
|---|---|---|
| L'enregistrement est écrit hors du modèle | ledger chaîné par hash + trailer `Run:` (15) | 2609.35659, 2609.32495, 2606.26924 |
| Le flux de contrôle est en code | machine d'états `phase.sh` (16) | 2403.11322, 2508.02721, 2608.26197 |
| Les vérifications tournent en outillage | block check sur le diff git, `gate.sh` (16) | 2611.05094, 2605.29442 |
| Coût par succès, préfixe stable | `usage.sh`, CTX-9/10, plafond PreToolUse (17) | 2607.12161, 2611.22238, 2604.22750 |
| Obligations et tests cachés | `holdout/`, verdict par obligation (18) | 2605.21384, 2607.17937, 2608.17177 |
| Mesurer le déterminisme | `run-report.sh`, pilote (19) | 2601.15322, 2408.04667, 2603.28052 |
| Mono-agent par défaut | kickoff conditionnel (19) | 2512.08296, 2503.13657 |

**Rejeté** :
- un moteur d'orchestration qui appelle des LLM (non-objectif conservé) ;
- la compression ou le résumé du contexte (contredit par 3.4) ;
- l'auto-évaluation par l'agent ;
- les promesses de sorties identiques.

**Limites assumées** :
- sans réseau, pas de témoin indépendant (Hearsay) ;
- tant que le ledger n'est pas scellé, un agent qui a accès à Bash peut le réécrire. Le
  trailer `Run:` commité sert d'ancre ;
- les deny de lecture et les hooks sont contournables par des scripts. Seul le block check sur
  le diff git est une garantie.
