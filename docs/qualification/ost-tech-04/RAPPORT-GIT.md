# Rapport Git — OST-TECH-04

## 1. État avant intervention

| Contrôle | Résultat |
| --- | --- |
| Dépôt commun | `Jeux vidéo/Ostravon/.git` |
| Worktree réutilisé | `Jeux vidéo/_worktrees/ost-tech-02`, branche `exp/ost-tech-02-blender-qualification`, propre (0 fichier modifié/non suivi) |
| HEAD local | `5866d178fe2407daa1633e142337aa17a115e839` |
| Référence distante | `git ls-remote origin refs/heads/exp/ost-tech-02-blender-qualification` → `5866d178fe2407daa1633e142337aa17a115e839` (identique) |
| Processus actifs | Godot 4.7.2 (PID 30276, session de recette antérieure, non perturbé), serveur MCP Python `%TEMP%\ost-tech-02` (PID 14792), aucun Blender au départ |
| Espace disque | C: 62,3 Go libres |

## 2. Actions Git

- Création de la branche expérimentale `exp/ost-tech-04-quality-loop` depuis `5866d17` **dans le worktree existant** ; `exp/ost-tech-02-blender-qualification` reste sur `5866d17`.
- Aucun commit sur `dev` ou `main`, aucune fusion, aucun push, aucun rebase, aucun stash, aucun nouveau worktree, aucun reset.
- Les livrables de la mission sont commités sur `exp/ost-tech-04-quality-loop` uniquement : commit local `feat(qualification): add OST-TECH-04 Quality Loop V0.1 bridge-bay experiment` (64 fichiers, 4 114 insertions ; voir `git log -1` sur la branche pour l'empreinte), après contrôle du périmètre (`git status`, liste des fichiers). Aucun push effectué.
- Le projet Godot de validation a été importé/modifié uniquement dans le worktree (`labs/quality_loop_compare_ost_tech_04.*`, `tests/quality_loop_ost_tech_04_validation.gd`, `assets/environment/construction/ost_tech_04/`). Le cache `.godot/` reste ignoré.
- Aucune modification du serveur DEV, des branches d'Erwan ou des missions parallèles.

## 3. Configuration hors dépôt

- `C:\Users\scott\Documents\Projet par défaut\opencode.json` : seule la commande du serveur MCP `blender` a été repointée du venv temporaire vers l'environnement durable ; variables d'environnement et autres serveurs conservés. Sauvegarde : `Ost-Tech-04/backups/opencode.json.before-ost-tech-04`.
- `Ost-Tech-04/blender-mcp/` (environnement durable) reste hors dépôt (non versionné, reproductible par `install.ps1`).
- Aucune configuration OpenCode globale modifiée.

## 4. Contenu du commit de livraison (branche `exp/ost-tech-04-quality-loop`)

- `docs/qualification/ost-tech-04/` : rapport, procédure, tableau des cycles, recette humaine, rapports stockage/Git, limites, 12 captures.
- `tools/blender_qualification/ost_tech_04/` : `quality_loop_v01.py`, `make_derived_textures.py`, `make_sheets.py`, `README.md`, `blender_mcp/` (scripts + `requirements.lock` + README).
- `tools/blender_qualification/ost_tech_02/godot_validation/labs/quality_loop_compare_ost_tech_04.{gd,tscn}`, `tests/quality_loop_ost_tech_04_validation.gd`, GLB `assets/.../ost_tech_04/ql_c{1,2,3}.glb` et métadonnées d'import utiles.
- `prototypes/fps-sandbox/assets/environment/construction/ost_tech_04/quality_loop_v01/` : `.blend`, GLB, rapports, textures dérivées et manifeste.
- **Non versionné volontairement** : cache `.godot/`, venv MCP durable (hors worktree), temporaires.

## 5. Rollback

- Revenir à la version d'origine : `git checkout 5866d17 -- <fichiers>` ou `git revert <commit>` sur la branche expérimentale.
- Restaurer la config OpenCode : copier `Ost-Tech-04/backups/opencode.json.before-ost-tech-04` vers `opencode.json`.
- Supprimer l'environnement MCP durable : `uninstall.ps1 -Force` après arrêt via `stop.ps1`.
