# Banc du pilote (rows 19, 23, 24, 25)

Scripts utilisés pour les pilotes 1 à 3 de `docs/design/pilot-v1.1.md`. Ils ne font **pas** partie
du framework livré (`framework/`, `adapters/`) : ce sont des outils de mesure, à lancer à la main.

## Principe

Pour chaque run : clone jetable de la cible (sans remote), framework installé selon le bras,
sous-spec et test verrouillé commités (rouge), une session headless, puis un verdict externe
identique pour tous les bras (tests visibles, tests cachés, test verrouillé intact, écritures hors
Frame, phase, ledger, gate, tokens via `usage.sh`).

- Bras `A` : framework v1.0.0 (`AGENTS_FW_V10` non géré ici : fournir un checkout du commit
  `7111565` dans `fw-v10/`), hooks ledger seuls. Bras `B`/`D` : framework courant avec hooks.
  Bras `C` : comme `B` plus le hook RTK (`RTK_DIR`, `RTK_HOOK`).
- Tâches : `materials1` (facile) et `materials2` (un test verrouillé contredit la spec).
  `TASK=materials2`.

## Lancer

```bash
export PILOT_DIR=/chemin/de/travail AGENTS_FW_REPO=$PWD TARGET_REPO=/chemin/mbongo \
       TARGET_COMMIT=<sha> PILOT_MODEL=<modèle> TASK=materials2
bash docs/design/pilot-bench/run.sh B 1     # un run : prépare, lance la session, évalue
```

Les clones et résultats sont écrits sous `$PILOT_DIR/runs/<bras>-<n>/` (`result.txt`).

## Limites connues

- `run.sh` lance `claude -p` par défaut ; `PILOT_HOST=opencode` lance `opencode run -m <modèle>
  --auto` (branche **non vérifiée** : aucune clé n'était disponible ; `--auto` n'approuve que ce que
  `opencode.json` n'interdit pas, donc la liste de refus écrite dans le clone fait foi). Les tokens
  restent `unknown` (nos transcripts sont ceux de Claude). OpenCode n'a pas nos hooks, donc seuls `gate.sh` et
  `phase.sh` à la main s'appliquent : les bras B à D se réduisent alors au contrôle a posteriori.
- En `-p`, un clone non approuvé ignore `permissions.allow` : le banc autorise Bash et interdit
  `rm`, `sudo`, `curl`, `wget`, `git push`, `git remote` (le remote est supprimé du clone).
- Une erreur réseau (« Can't reach the API server ») rend le run invalide : à relancer.
- Les durées sont faussées si la machine se met en veille ; ne pas les citer.
