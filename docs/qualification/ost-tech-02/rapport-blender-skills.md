# Rapport de qualification — Blender Skills

**Mission :** OST-TECH-02 · **Date :** 20 décembre 2026 · **Statut :** évaluation documentaire et test ciblé de 6 skills ; **aucune adoption permanente, aucun import massif**.

## 1. Collections identifiées

| Collection | Source officielle | Version / pin observés | Licence | Taille | Ce qu'elle contient |
| --- | --- | --- | --- | --- | --- |
| **EL4CTEO/blender-skills** | `https://github.com/EL4CTEO/blender-skills` | npm `@el4cteo/blender-skills` **2.1.1** ; HEAD `164b01d081a3a45920402b527c0dddb4b02a3b14` (2026-12-16) | MIT | 28 skills, 45 outils headless ; 6 skills sélectionnées = 44 fichiers, 338 682 octets | Procédures + scripts Python headless pour Blender 5.2 LTS/5.3, runner `run_in_blender.py`, installateur OpenCode (`--agent opencode`, cible `.opencode/skills`). |
| **arjun988/blender-skills** | `https://github.com/arjun988/blender-skills` | `version.json` **1.3.0** (2026-07-10) ; HEAD `7b6c2b12b00c9774d4e504f785db32ce9761f250` (2026-12-10) | MIT | 95 skills, 175 références ; 12 skills pertinentes inspectées = 1 à 3 fichiers chacune | Base de connaissances large, orientée MCP (Cursor/Claude Code/Kiro/Codex), sans installateur OpenCode dédié dans la documentation lue. |

Les deux collections sont des **actifs de prompts et de scripts**, pas des bibliothèques de production : la licence MIT ne couvre ni Blender ni les outils tiers qu'elles invoquent.

## 2. Évaluation par besoin

| Besoin OST-TECH-02 | EL4CTEO — skill pertinente | arjun988 — skill pertinente | Déjà couvert par le Knowledge Bridge / l'existant ? | Verdict |
| --- | --- | --- | --- | --- |
| Modélisation procédurale | `blender-core`, `blender-geometry-nodes`, `blender-environment-kits` (non installées sauf core) | `procedural-modeling` | Oui : scripts Python versionnés, B.2 `b2_assets.py`, procédures Asset Factory | Pas de nouvelle procédure nécessaire ; `blender-core` retenue pour le runner/env_report. |
| Hard surface | `blender-hardsurface-modeling` (non installée) | `hard-surface` | Partiellement : contrats de pièces, pas de recette bevel/boolean dédiée | Hors besoin pour une passerelle en bois ; non installée. |
| Architecture modulaire | `blender-environment-kits` (kit_check ; non installée) | `archviz`, `scene-assembly` | Oui : contrat V2 2,00 m, profils JSON, tests Godot | Non installée : le besoin est mieux couvert par le contrat et les tests Godot existants. |
| Matériaux PBR | `blender-pbr-materials` | `materials`, `texture-workflow` | Oui pour la politique PBR (manuel matériaux, B.2), moins pour les scripts de câblage | **Retenue et testée** : règles de câblage et `texture`/normal/roughness utiles ; le script `build_pbr_material.py` n'a pas été exécuté. |
| UV | `blender-retopology-uv` (`texel_density`, `uv_pack`) | `uv-workflow` | Partiellement : densité cible proposée dans le contrat, pas d'outil de mesure | **Retenue et testée** via `texel_density`. |
| Optimisation | `blender-game-optimization` (`mesh_stats`, `make_lods`) | `asset-optimization` | Oui pour les budgets et la méthode de mesure ; pas d'outil synthétique | **Retenue et testée** via `mesh_stats`. |
| LOD | `blender-game-optimization` (`make_lods`) | `lod-pipeline` | Oui : préférer d'abord les LOD d'import meshoptimizer de Godot | Non testée : aucun LOD produit pour ce pilote. |
| Collisions | `blender-game-optimization` (conseils de proxys) | `collision-proxy` | Oui : collisions hors GLB générées par le profil/JSON, boîtes de collision | Non testée : les collisions du pilote sont des boîtes déclaratives, pas des meshes convexes. |
| Export Godot | `blender-export-pipelines` (`check_export`, `export_asset`, référence `godot-web.md`) | `godot-export` | Oui : import Godot 4.7.2 et conventions de production; pas d'outil de contrôle de round-trip générique | **Retenue et testée** via `check_export`. |
| Validation d'asset | `blender-asset-qa` (`qa_check`, `review_shots`) | `qa-review` | Oui pour la politique (zéro triangle dégénéré, dimensions, manifeste) ; pas d'outil automatique | **Retenue et testée** : a trouvé de vrais coplanaires visibles. |

## 3. Installation effectuée (uniquement dans le worktree)

Depuis le clone de lecture EL4CTEO :

```powershell
node <clone>/cli/blender-skills.js install --agent opencode --project <worktree> `
  --skills blender-core,blender-pbr-materials,blender-retopology-uv,blender-game-optimization,blender-asset-qa,blender-export-pipelines
```

- Résultat : **6 skills / 44 fichiers / 338 682 octets** dans `<worktree>/.opencode/skills/` ; aucune installation dans `~/.config/opencode`, aucun fichier utilisateur modifié.
- `arjun988/blender-skills` n'a **pas** été installée (95 skills, pas d'installateur OpenCode, doublons nombreux avec EL4CTEO et le Knowledge Bridge).
- Aucune skill n'a été ajoutée au Knowledge Bridge ni au dépôt public comme compétence permanente. Le worktree reste en attente de recette humaine ; un commit éventuel inclurait `.opencode/skills` seulement si Scott décide de conserver ces skills.

## 4. Outils réellement testés

Runner : `.opencode/skills/blender-core/scripts/run_in_blender.py` avec `BLENDER_EXE=C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`, Python hôte 3.12.10.

| Outil | Entrée | Résultat observé | Preuve | Valeur démontrée |
| --- | --- | --- | --- | --- |
| `blender-core / env_report` | Scène vide | `ok: true`, Blender **5.3.0**, build `02f0899d78e3`, Python embarqué 3.13.13, moteurs EEVEE/Workbench/Cycles, GPU AMD iGPU + NVIDIA RTX 5070, unités métriques. | `skills_evidence/method_env_report.json` | Confirme la compatibilité du runner avec Blender 5.3 avant tout travail. |
| `blender-game-optimization / mesh_stats` | `.blend` B, 7 composants `Posts Beams DeckPlanks Guardrails CrossBraces KneeBraces Ironwork` | `ok: true` ; 5 088 triangles, 2 732 sommets, **17 draw calls estimés**, 5 matériaux uniques, 20 textures sources, **22,7 Mo** de VRAM non compressée estimée. | `skills_evidence/method_b_mesh_stats.json` | Mesure rapide et lisible des budgets ; le calcul des draw calls est une estimation par surfaces, pas une mesure Godot. |
| `blender-retopology-uv / texel_density` | Même sélection, `--res 512` | `ok: true`, `pass: true` ; moyennes par objet **1 019,5 à 1 720,9 px/m** (Post 1 137 ; Poutres 1 182 ; Planches 1 020 ; Garde-corps 1 202 ; Contreventements 1 190 ; Contrefiches 1 260 ; Ferrures 1 721). L'outil suppose 512 px pour tous les matériaux ; les densités natives réelles sont 883 px/m (bois, tuile 0,58 m), 2 133 px/m (bout, 0,24 m), 602 px/m (écorce, 0,85 m) et 731 px/m (fer 256 px, 0,35 m). | `skills_evidence/method_b_texel_density.json` | Confirme la cohérence métrique des UV ; l'hétérogénéité bois/bout/fer est intentionnelle et doit être lue par matériau. |
| `blender-asset-qa / qa_check` | Même sélection, profil `game`, `eps 0.001`, `tol 0.002` | `ok: true`, **`pass: false`** ; 25 erreurs, 15 avertissements (détail §5). | `skills_evidence/method_b_qa_check.json` | **Valeur démontrée** : a détecté des coplanaires visibles et des incohérences de soudure invisibles dans les rendus. |
| `blender-asset-qa / review_shots` | Même sélection, 4 vues, mode matériau, 512 px | `ok: true` ; planche 2×2 + 4 vues générées. | `captures/skills/qa_sheet_variant_b.png` (+ `_front`, `_right`, `_top`, `_three_quarter`) | Revue visuelle reproductible rapide, sans ouvrir Blender. |
| `blender-export-pipelines / check_export` | GLB A et GLB B, dimensions attendues 2,0 × 2,0 × 2,5 m (Blender), tolérance 0,1 %, max 12 000 tris / 5 matériaux, `--require uv materials textures` | `pass: true` pour **A et B** : 5 088 tris, 5 matériaux, 14 images, dimensions `[2,0 ; 2,0 ; 2,5]`, `missing_uv: []`, `missing_images: []`. | `skills_evidence/method_a_check_export.json`, `method_b_check_export.json` | Contrôle indépendant de round-trip GLB, réutilisable pour tout asset de construction. |

Outils présents mais **non testés** : `build_pbr_material.py`, `decal.py`, `smart_material.py`, `auto_retopo.py`, `uv_pack.py`, `make_lods.py`, `export_asset.py`. Aucun LOD, bake, retopologie ou proxy de collision n'a été produit.

## 5. Ce que `qa_check` a réellement apporté

Le premier contrôle a révélé des problèmes que les rendus Cycles ne montraient pas clairement :

1. **Coques non soudées** : les premiers maillages avaient des sommets dupliqués aux anneaux/faces de bout (ex. `Posts: duplicate verts=736`, arêtes de bordure sur chaque anneau) ; soudure `bmesh.remove_doubles` à 1 µm avant export → 2 732 sommets, arêtes de bordure supprimées.
2. **Coplanaires visibles** : `Posts<->Beams` (poutres et poteaux partageant les mêmes faces), `Posts<->Guardrails` (dessus de main courante au niveau du dessus de poteau), `Ironwork` (plats de collier se chevauchant). Corrections : poutres rentrées de 4 mm dans les poteaux, section authorée 0,21 × 0,22 m, main courante à 2,495 m, plats de collier espacés, poteaux rectilignes.
3. **Avertissements de winding/non-manifold** apparus après une première soudure des ferrures, éliminés par la séparation géométrique des plats.

**État final :**

- 1 erreur de z-fighting : `Beams` — 24 paires de triangles coplanaires **à l'intérieur des quatre poteaux** (croisement poutre X / poutre Y dans le volume du poteau). C'est un recouvrement de joint borné, invisible ; il pourrait être supprimé par un chanfrein de menuiserie ou des poutres transversales plus courtes, au prix d'un écart au nominal 2,00 m. Accepté pour le pilote, documenté.
- 24 erreurs `floating/detached part` : 4 planches et 20 têtes de vis signalées comme îlots détachés parce que `qa_check` ne voit que les objets sélectionnés ; ces pièces touchent les poutres ou le platelage, non inclus dans la sélection. Faux positifs de périmètre.
- 7 avertissements de chevauchement UV : attendus (UV tuilées métriques, pas d'atlas unique).
- 7 avertissements de faces cachées dos-à-dos et 1 signalement de 4 pièces ferrures entièrement incluses : contacts de joint normaux (plats contre poutres, boulons noyés dans les rosaces).
- Aucun triangle dégénéré, aucune face inversée, aucun bord non-manifold, aucun z-fighting visible.

## 6. Comparaison avec le Knowledge Bridge

- Le Knowledge Bridge V0.2 (worktree `ost-consol-01-kb`, `docs/knowledge/OPENCODE_SKILLS.md`) indiquait déjà : « Modélisation Blender, export GLB : pas de nouvelle compétence ; candidate `blender-asset-production` seulement après deux assets pilotes réussis » et « ne pas installer de collections tierces (Blender, animation, etc.) sans accord ». La présente mission respecte cette porte : installation limitée au worktree, aucun ajout au bridge, une seule famille d'asset testée.
- **Doublons** : les procédures de workflow (headless, manifeste, validation Godot, provenance) sont déjà dans `TOOL_SELECTION.md` §4.1 et les workflows Asset/Construction. Les skills EL4CTEO ne les remplacent pas.
- **Apport propre** : des **outils headless immédiatement exécutables** (`env_report`, `mesh_stats`, `texel_density`, `qa_check`, `review_shots`, `check_export`) et des références ciblées Blender 5.3. C'est ce sous-ensemble qui mérite éventuellement d'être conservé/sélectionné, pas la collection entière.

## 7. Conclusion

Sur les 123 skills recensées (28 + 95), **6 skills EL4CTEO** ont été sélectionnées, installées localement et réellement testées ; 5 outils ont produit des preuves utiles, dont `qa_check` qui a amélioré la géométrie avant validation Godot. Le reste est soit hors besoin (hard surface, rig, animation, simulation), soit déjà couvert par le Knowledge Bridge, soit trop large/MCP-centré (arjun988). Recommandation : **ne pas adopter de collection permanente** ; conserver éventuellement le sous-ensemble QA/export EL4CTEO comme outil facultatif épinglé et documenté (voir [recommandation.md](recommandation.md)).
