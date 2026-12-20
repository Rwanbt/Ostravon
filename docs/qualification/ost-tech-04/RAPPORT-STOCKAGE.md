# Rapport de stockage — OST-TECH-04

**Mesuré le :** 21 décembre 2026 (fin de mission). **Disque C:** 62,3 Go libres au départ, 61,8 Go en fin de mission.

## 1. Fichiers créés (mesurés)

| Emplacement | Fichiers | Taille | Nature |
| --- | ---: | ---: | --- |
| `worktree/.../construction/ost_tech_04/quality_loop_v01/` | 26 | 18,78 Mo | 3 `.blend` sources, 3 GLB de cycle, 7 textures dérivées + manifeste, rapports `stats/timing` |
| `worktree/.../godot_validation/assets/.../ost_tech_04/` | 114 | 19,85 Mo | 3 GLB copiés + ressources importées par Godot (`.import`, extractions) |
| `worktree/docs/qualification/ost-tech-04/` | 12 captures + rapports | 8,58 Mo (captures) | 12 captures conservées + 7 documents |
| `worktree/tools/blender_qualification/ost_tech_04/` | 9 | 0,04 Mo | Scripts Blender MCP, build, textures, planches |
| `Ost-Tech-04/blender-mcp/` | 2 032 | 47,72 Mo | Venv Python 3.12 durable + profil Blender isolé (hors Git) |
| `Ost-Tech-04/backups/opencode.json.before-ost-tech-04` | 1 | < 0,01 Mo | Sauvegarde de la config projet |
| Godot `.godot/` | 204 | 31,14 Mo au total (dont imports OST-TECH-04) | Cache régénérable, ignoré par Git |
| **Total ajouté (hors cache)** | | **≈ 95 Mo** | dont 47,7 Mo d'installation MCP durable |

## 2. Temporaires de cette mission (supprimés après vérification)

| Dossier | Contenu | Statut |
| --- | --- | --- |
| `%TEMP%\ost-tech-04-renders` | 6 rendus Blender intermédiaires (C1/C2/C3 hero+detail) | Supprimé — régénérable par `render_views.py` ; C1/C2/C3 detail conservés dans la planche 11 |
| `%TEMP%\ost-tech-04-godot` | 24 captures Godot intermédiaires (c1/c2/c3 × 8 vues) | Supprimé — régénérable par la scène Godot ; 12 images retenues conservées dans `captures/` |

## 3. Préservé (non touché)

- `%TEMP%\ost-tech-02` (mission précédente, processus MCP de la session en cours) : non supprimé.
- `Ost-Tech-03/` (graphe `.ptex`, exports, captures, manifestes, rapports) : aucune suppression, aucune modification.
- Laboratoire forestier, vault, REA-Game, Asset-Factory, Godot/Blender globaux : inchangés.

## 4. Politique de conservation

- 12 captures conservées au total (plafond atteint), listées dans `docs/qualification/ost-tech-04/captures/`.
- Les 3 `.blend` et 3 GLB de cycle sont conservés (C2 pour la traçabilité du rejet) ; les textures dérivées sont conservées avec `derived_manifest.json` (SHA-256 sources/sorties).
- Aucun export de résolution multiple, aucune vidéo, aucun clone externe, aucun téléchargement.
