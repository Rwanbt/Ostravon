# Vérification du périmètre, des licences et de la provenance — OST-TECH-02

**Date :** 21 décembre 2026 (revue avant commit/push).

## 1. Périmètre du commit

Branche : `exp/ost-tech-02-blender-qualification` (expérimentale, aucun merge dans `dev` ou `main`).

Contenu prévu :

- `docs/qualification/ost-tech-02/` : rapports de qualification, comparatif, recommandation, rapport Git, procédure d'installation/désinstallation, journaux, captures Blender/MCP/Skills/Godot, planches côte à côte, preuve du test direct OpenCode ↔ Blender MCP (`mcp-direct/`).
- `tools/blender_qualification/ost_tech_02/` : bibliothèque et scripts Blender reproductibles, orchestrateur MCP de qualification, projet Godot 4.7.2 isolé (scène, test 96 vérifications, GLB de validation), preuves JSON des outils Skills, manifestes.
- `prototypes/fps-sandbox/assets/environment/construction/ost_tech_02/` : spécification, variantes A/B (GLB, `.blend`, statistiques, inspection GLB, manifestes, validations), matériaux fer forgé originaux et manifeste matériaux.
- `.opencode/skills/` : 6 skills EL4CTEO copiées localement avec leur licence MIT et leur provenance.

Exclusions : aucun cache `.godot/`, aucun dossier `venv`, aucun clone externe, aucun secret, aucune configuration OpenCode globale, aucun fichier du lab forestier ou d'un autre worktree, aucun binaire de jeu, aucune capture propriétaire.

## 2. Licences et provenance

| Élément | Licence / provenance | Preuve |
| --- | --- | --- |
| Asset pilote « passerelle forestière modulaire » (GLB, `.blend`, géométrie) | Création originale Ostravon par procédure `bridge_core.py` (Blender 5.3.0, graines fixes). Aucune génération IA, aucun asset propriétaire copié. Pilote de qualification non adopté. | `variant_a/manifest.json`, `variant_b/manifest.json`, `bridge_core.py` |
| Cartes bois B.2 réutilisées (`b2_pine_smoked`, `b2_pine_worn`, `b2_end_grain`, `b2_bark`) | Cartes partagées B.2 déjà présentes dans le dépôt : `rough_wood` et `pine_bark` Poly Haven CC0-1.0 ; `end_grain` recette originale numpy (graine 71023). | `materials/materials_manifest.json`, manifeste B.2 référencé et haché |
| Cartes `iron_forged` (256 px) | Recette numpy originale déterministe (graine 20261220) ; sorties générées par `materials/prepare_iron_textures.py`. | `iron_forged_manifest.json`, script dans `tools/` |
| `mcp-for-blender` 2.6.7 | GPL-3.0-or-later ; **aucun code amont n'est copié dans le dépôt**. Seuls des rapports, scripts de test originaux et le transcript d'appels sont ajoutés. Outil local séparé. | `docs/qualification/ost-tech-02/rapport-blender-mcp.md` |
| Skills EL4CTEO 2.1.1 (6 skills) | MIT ; copie locale avec `LICENSE-EL4CTEO-MIT.txt` et `PROVENANCE.md` épinglant le commit `164b01d`. | `.opencode/skills/LICENSE-EL4CTEO-MIT.txt`, `.opencode/skills/PROVENANCE.md` |
| `arjun988/blender-skills` 1.3.0 | MIT ; **non installée, non copiée** dans le dépôt. | rapport Skills |
| Sorts et paramètres de construction | Contrat V2 `2.0.0-review` déjà présent dans la base de branche (`ed79668`) et le kit B.2 ; aucune modification de ces contrats. | `spec/bridge_bay_spec.json`, rapport Git |
| Godot 4.7.2 / Blender 5.3.0 | Outils préinstallés non modifiés et non redistribués. | rapports d'installation |

## 3. Contrôles de sécurité

- Aucune clé API, aucun jeton d'authentification, aucun mot de passe dans les fichiers ajoutés ; la sonde de configuration OpenCode jointe est une configuration locale temporaire sans secret.
- Le serveur MCP n'est pas exposé sur le réseau (socket `127.0.0.1:9876` uniquement) et la télémétrie est coupée par variables d'environnement.
- Aucun service payant, générateur, marketplace ou rendu cloud n'a été appelé.
- Les seuls changements hors worktree sont la configuration MCP projet `opencode.json` à la racine du dossier de travail courant et l'espace temporaire `%TEMP%\ost-tech-02` recréé pour le test direct ; aucun réglage global Blender/Python/Godot/OpenCode n'est modifié.
- Le dépôt distant `Rwanbt/Ostravon` étant public, les rapports ont été relus : ils ne contiennent pas de secret ni de configuration personnelle sensible ; la configuration OpenCode globale avec jetons n'est pas copiée.
- Licences vérifiées avant commit ; aucun merge dans `dev` ou `main`.
