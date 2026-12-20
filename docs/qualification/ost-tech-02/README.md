# OST-TECH-02 — Qualification de la production 3D assistée

**Date :** 20 décembre 2026
**Statut :** qualification technique terminée dans un worktree isolé ; **pilote non adopté, non publié, non fusionné** ; recette humaine et décision de Scott en attente.

## 1. Résultat en bref

| Sujet | Résultat vérifié |
| --- | --- |
| Blender MCP | Dépôt officiel `ahujasid/blender-mcp` redirigé vers `ahujasid/mcp-for-blender`, paquet PyPI `mcp-for-blender` **2.6.7**, GPL-3.0-or-later. Installé uniquement dans un espace temporaire, addon dans un profil Blender isolé, socket `127.0.0.1:9876`, télémétrie et services payants coupés. **Fonctionne réellement avec Blender 5.3.0** : lecture de scène, création/modification de géométrie, matériaux, scripts, dimensions, capture `look`, export GLB. |
| Blender Skills | Deux collections MIT identifiées : **EL4CTEO/blender-skills 2.1.1** (28 skills, 45 outils headless) et **arjun988/blender-skills 1.3.0** (95 skills). Seules **6 skills EL4CTEO** ont été installées dans le worktree et testées ; arjun988 n'a pas été installée (trop large, MCP-centrée, doublons avec le Knowledge Bridge). |
| Asset pilote | Passerelle forestière modulaire originale **2,00 × 2,00 × 2,50 m**, 12 planches, 4 poteaux, 4 poutres, 8 contreventements, 4 contrefiches, garde-corps, colliers et boulons en fer forgé, 5 matériaux PBR, **5 088 triangles**, GLB **2,63 Mo**. |
| Comparaison A/B | Variantes **visuellement et géométriquement identiques** (mêmes 5 088 triangles, 2 732 sommets, 5 matériaux, même boîte 2,00 × 2,50 × 2,00 m, rendus Blender hero **pixel pour pixel identiques**). A headless : **0,67 s** ; B via MCP : **4,70 s** et **16 appels MCP** (même travail machine, couche de protocole en plus). |
| Validation Godot | Projet Godot 4.7.2 Forward+ isolé : **96 vérifications réussies, 0 échec** (échelle, orientation, origine, 14 ancres, matériaux, collisions, assemblage A/B à 2,00 m, paliers B.2 à fleur, semelles sur pente, 6 caméras). |
| QA Blender Skills | `qa_check` a détecté de vrais coplanaires visibles (poteaux/poutres/garde-corps, ferrures) qui ont été corrigés ; état final : 1 recouvrement caché poutre/poutre dans les poteaux + 24 faux positifs de pièces « détachées » dus à la sélection partielle. Aucun z-fighting visible, aucune face inversée, aucun bord non-manifold. |
| Recommandation | **Usage facultatif encadré** de Blender MCP pour l'inspection/look-dev et de quelques outils QA EL4CTEO ; **pas d'adoption** comme chaîne de build ni de source de vérité. Blender Python headless + manifestes reste la référence. Décision finale : Scott. |

## 2. Livrables

### Suivi du 21 décembre — communication directe OpenCode ↔ Blender MCP

- [Preuve d'appels MCP directs depuis OpenCode](mcp-direct/report.md) : `opencode mcp list` → `✓ blender connected`, appels `tools.blender.*` sans SDK Python intermédiaire, captures avant/après `mcp-direct/before.png` et `mcp-direct/after.png`.
- [Vérification périmètre, licences et provenance avant commit](LICENCES-ET-PROVENANCE.md).

### Rapports

- [Rapport de qualification Blender MCP](rapport-blender-mcp.md)
- [Rapport de qualification Blender Skills](rapport-blender-skills.md)
- [Comparatif des méthodes A et B](comparatif-methodes.md)
- [Recommandation argumentée](recommandation.md)
- [Installations, configurations et désinstallation](installations-et-desinstallation.md)
- [Rapport Git et isolation](rapport-git.md)
- [Index des captures](captures/README.md)
- [Procédure de reproduction](../../../tools/blender_qualification/ost_tech_02/README.md)

### Assets, scripts et preuves

| Livrable | Emplacement |
| --- | --- |
| Spécification commune | `../../../prototypes/fps-sandbox/assets/environment/construction/ost_tech_02/bridge_bay_spec.json` |
| Variante A (Python headless) | `.../ost_tech_02/variant_a/` : `glb/`, `source/`, `report/`, `manifest.json`, `validation.json` |
| Variante B (MCP + Skills) | `.../ost_tech_02/variant_b/` : `glb/`, `source/`, `report/` (dont `transcript.jsonl`), `manifest.json`, `validation.json` |
| Matériaux et provenance | `.../ost_tech_02/materials/materials_manifest.json`, `iron_forged/` |
| Scripts Blender reproductibles | `../../../tools/blender_qualification/ost_tech_02/` : `bridge_core.py`, `method_a/`, `method_b/`, `materials/`, `render_views.py` |
| Projet Godot de validation isolé | `../../../tools/blender_qualification/ost_tech_02/godot_validation/` : scène `labs/construction_compare_ost_tech_02.tscn`, test `tests/construction_ost_tech_02_validation.gd`, projet `project.godot` |
| Résultats consolidés | `../../../tools/blender_qualification/ost_tech_02/qualification_results.json` |
| Preuves Skills | `../../../tools/blender_qualification/ost_tech_02/skills_evidence/` |
| Captures Blender | `captures/blender/variant_a/` et `variant_b/` (`hero`, `detail`, `foot`) |
| Captures MCP (`look`) | `captures/mcp/look_camera_rendered.png`, `captures/mcp/look_angles_material.png` |
| Captures Godot | `captures/godot/01_overview_ab.png` à `06_slope_top_down.png` |
| Comparaison côte à côte | `captures/comparaison/blender_hero_a_vs_b.png`, `godot_detail_a_vs_b.png` |
| Journaux | `logs/` : validation Godot, captures, build A, replay B, gel du venv MCP, sonde de configuration OpenCode |

## 3. Recette humaine

Lancer la scène de comparaison (depuis la racine du worktree) :

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$proj = 'tools\blender_qualification\ost_tech_02\godot_validation'
& $godot --path $proj --resolution 1280x720 res://labs/construction_compare_ost_tech_02.tscn
```

- `1`–`6` ou `←`/`→` : vue générale A/B, détail A, détail B, passerelle en pente 3/4, première personne, dessus.
- `C` : capture PNG manuelle dans `user://ost_tech_02_manual`.
- `Échap` : quitter.
- La scène contient : deux modules A/B côte à côte sur une plateforme plane ; une composition de **3 travées A/B/A** sur terrain en pente (7,8°), avec poteaux doublés aux frontières, **8 semelles** adaptées au relief et **2 paliers B.2** à fleur de platelage.

Fichiers Blender source : ouvrir `variant_a/source/ostravon-ostech02-bridge-bay-a-v1.blend` ou `variant_b/...b-v1.blend` (Blender 5.3, caméras `CameraHero`, `CameraDetail`, `CameraFoot`, éclairage de présentation).

## 4. Limites connues

- **Recette humaine non faite** : l'appréciation artistique, la crédibilité en jeu et la jouabilité restent à valider par Scott.
- **Contrat V2 `2.0.0-review`** : le pilote ne modifie pas les profils de production ; il utilise la trame 2,00 m, les poteaux 0,22 m, les poutres 2,00 m et le platelage 0,14 m comme références. Les poutres ont une section réelle 0,21 × 0,22 m (retrait de 5 mm pour éviter les coplanaires dans les poteaux) et la main courante s'arrête à 2,495 m (retrait de 5 mm sous le sommet des poteaux) ; la boîte visuelle reste exactement 2,00 × 2,00 × 2,50 m.
- **UV0 métriques répétées** (tuiles 0,58 m bois, 0,24 m bois de bout, 0,85 m écorce, 0,35 m fer) : adaptées au matériau tuilé, **pas à un bake unique** ; pas d'UV1/lightmap. `qa_check` le signale comme avertissement attendu.
- **Pas de LOD, pas de collisions dans le GLB** : les collisions sont des boîtes générées à l'exécution (7 boîtes, calque 16) ; aucun LOD n'est produit pour ce pilote.
- **Le projet FPS Sandbox complet n'a pas servi à la validation visuelle** : son import Godot neuf échoue sur des erreurs préexistantes hors périmètre (scripts audio/imports). La validation a été faite dans un projet Godot 4.7.2 Forward+ isolé, réutilisant les mêmes GLB et le GLB `ostravon-b2-pine-floor-a-v1` ; aucun fichier du lab forestier n'a été touché.
- **OpenCode** : l'entrée MCP V2 est acceptée par `opencode mcp add` et visible dans `opencode debug config`, mais aucun appel d'outil MCP déclenché par OpenCode lui-même n'a été exécuté (les appels réels sont passés par le SDK MCP Python officiel). Voir le rapport MCP.
- **PR #106** : consultée via le worktree local `ost-consol-01-kb` à `971ebf0` ; elle était ouverte au début de la mission puis a été fusionnée côté GitHub pendant la mission (voir rapport Git). Aucun merge ni pull n'a été effectué par cette mission.

## 5. Décision attendue de Scott

1. Valider ou non le pilote « passerelle forestière modulaire » comme base de futur achat/contrat (hors périmètre de cette mission).
2. Choisir le statut de Blender MCP et des skills EL4CTEO : **usage facultatif encadré** (recommandé), adoption comme outil de build (déconseillée), ou abandon.
3. Après recette humaine seulement : décider d'un éventuel commit/PR ou de la suppression du worktree de qualification.
