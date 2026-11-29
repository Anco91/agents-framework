# Spike RTK (Rust Token Killer) — row 23

Date : 2026-11-29. Binaire `rtk-oss-aarch64-apple-darwin` v1.2.1 (Apache-2.0), téléchargé depuis
la release GitHub, somme SHA-256 vérifiée contre `checksums.txt`. Installé dans un dossier
temporaire, avec ses données redirigées (`XDG_*`). Rien dans `~/.claude`, aucun `rtk init -g`.

## Lecture du code (avant toute exécution)

- Le hook Claude (`hooks/claude/rtk-rewrite.sh`) est un `PreToolUse` mince : il délègue à
  `rtk rewrite`, exige `jq`, et sort en silence (exit 0) au moindre échec.
- Codes de `rtk rewrite` : 0 = réécrit + **auto-allow** (`permissionDecision: allow`), 3 = réécrit
  mais Claude Code demande confirmation, 1 = pas d'équivalent, 2 = règle deny (laissée à Claude).
- Télémétrie : désactivée tant qu'aucun consentement (`rtk telemetry status` : « never asked »).
  Le binaire fait un ping quotidien seulement après opt-in.
- Édition : l'édition non-OSS embarque un moteur sous BUSL-1.1 ; on prend l'édition `oss`.
- Ne touche que le Bash : Read, Grep et Glob de l'hôte contournent le hook.

## Mesures (sorties brutes vs `rtk`, clone de mbongo)

| Commande | brut (octets) | rtk | Gain |
|---|---|---|---|
| `git log -n 30` | 15 698 | 5 182 | −67 % |
| `git status` | 237 | 38 | −84 % |
| `ls -la apps/web/src` | 525 | 115 | −78 % |
| `find packages -name '*.ts'` | 2 537 | 1 000 | −61 % |
| `git diff HEAD~3` | 9 083 | 8 652 | −5 % |
| `git diff --stat` | 641 | 641 | 0 |
| `grep -rn toErrorResponse` | 5 534 | 5 534 | 0 |
| 150 tests verts + 1 rouge (`rtk test`) | 6 794 | 303 | −96 % |

- Fidélité sur l'échec : le test rouge garde nom, attendu/reçu, ligne et pile ; le code de sortie (1)
  est préservé ; la sortie complète reste récupérable (`rtk recall <id>`).
- Le gain réel dépend de l'usage : fort sur `git log/status`, `ls`, tests ; nul sur `git diff`
  et `grep` (le contenu utile, non compressible).
- `npm test` n'est pas réécrit (exit 1) ; seuls `rtk test|jest|vitest` filtrent les tests.

## Réserves restantes (non mesurées)

1. **Coût, pas tokens** : un gain d'octets ne prouve pas un gain de coût (CTX-10, 2607.12161).
2. **Interaction avec nos hooks** : le ledger doit enregistrer la commande d'origine ; à vérifier
   dans une vraie session (le PostToolUse reçoit-il l'entrée réécrite ?).
3. **Auto-allow** : exit 0 contourne le prompt de permission ; nos règles `deny` restent la garde.
4. **Hooks Claude seulement** pour ce test ; OpenCode/Kilo auront leur propre hook RTK.

## Étape suivante (sessions mesurées, sur quota)

Bras C du pilote (row 19) : même sous-spec avec le hook RTK en plus, N = 3, via `run-report.sh`.
Critères : succès ≥ bras sans RTK, `billed_total` par succès ≤ 0,9×, aucun échec de test masqué,
`Run:`/ledger identiques. Sinon : RTK sort du registre.
