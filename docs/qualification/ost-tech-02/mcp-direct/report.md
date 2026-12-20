# Test direct OpenCode ↔ Blender MCP — preuve d’appels réels

**Date :** 21 décembre 2026 · **Statut :** réussi · **Client :** OpenCode 2.6.6 lui-même (Code Mode), sans client SDK Python intermédiaire, sans Blender headless, sans socket manuel.

## 1. Configuration et connexion

- Configuration MCP **projet** ajoutée par `opencode mcp add` dans `opencode.json` à la racine du dossier de travail courant (`C:\Users\scott\Documents\Projet par défaut\opencode.json`) :
  - serveur `blender`, `type: "local"`, commande `C:/Users/scott/AppData/Local/Temp/ost-tech-02/venv/Scripts/python.exe -m blender_mcp` (paquet PyPI `mcp-for-blender==2.6.7`) ;
  - environnement : `DISABLE_TELEMETRY=true`, `BLENDER_MCP_DISABLE_TELEMETRY=true`, `MCP_DISABLE_TELEMETRY=true`, `BLENDERMCP_NO_UPDATE_CHECK=1`, `BLENDER_MCP_SAFE_MODE=1`, `BLENDER_HOST=localhost`, `BLENDER_PORT=9876`.
- Aucune configuration globale OpenCode n’a été modifiée.
- Blender 5.3.0 lancé en interface avec un profil isolé (`%TEMP%\ost-tech-02\blender\config` et `scripts`), addon MCP 2.9 activé, scène non enregistrée au départ (`(Unsaved)`), session temporaire sauvegardée ensuite sous `%TEMP%\ost-tech-02\ostravon_mcp_direct_test.blend`. **Blender reste ouvert** (PID 6128) pour constat visuel.
- `opencode mcp list` observé après ajout :

```text
✓ blender            connected
✓ browse             connected
✗ obsidian-main      failed: ... ECONNREFUSED
✗ obsidian-ostravon  failed: ... ECONNREFUSED
```

- OpenCode a chargé à chaud le namespace MCP `blender` (catalogue Code Mode mis à jour) ; les appels ci-dessous sont des appels directs `tools.blender.*` émis par OpenCode.

## 2. Outils MCP directs et résultats

| # | Outil OpenCode MCP | Paramètres | Résultat observé |
| --- | --- | --- | --- |
| 1 | `tools.blender.get_addon_status` | `{}` | Blender `5.3.0`, addon `[2, 9]`, protocole `22/22`, `up_to_date: true`, `telemetry_consent: false`, `premium_generators: []`, toutes bibliothèques/générateurs/médias/rendu cloud `off`, `warning: null`. |
| 2 | `tools.blender.get_scene_info` | `fields: ["location","size","materials","details"]`, `limit: 20` | Scène initiale : `1 camera, 1 light, 1 mesh` ; `Cube` à `(0,0,0)` taille `2.0×2.0×2.0`, `Light`, `Camera`. |
| 3 | `tools.blender.execute_blender_code` | Création du cube `OSTRAVON_MCP_TEST` (dimensions `2.4 × 1.4 × 0.4`, `z=0.2`, matériau rouge `OSTRAVON_MCP_RED`) et de la sphère `OSTRAVON_MCP_SPHERE` (rayon `0.45`, `z=1.35`, matériau bleu `OSTRAVON_MCP_BLUE`). | `CREATED OSTRAVON_MCP_TEST (2.4, 1.4, 0.4) OSTRAVON_MCP_RED` ; `CREATED OSTRAVON_MCP_SPHERE (0.9, 0.9, 0.9) OSTRAVON_MCP_BLUE`. |
| 4 | `tools.blender.get_scene_info` | `query: "OSTRAVON"` | `2 mesh` : `OSTRAVON_MCP_TEST` à `(0,0,0.2)` taille `2.4×1.4×0.4`, matériau `OSTRAVON_MCP_RED` ; `OSTRAVON_MCP_SPHERE` à `(0,0,1.35)` taille `0.9×0.9×0.9`, 512 faces, `OSTRAVON_MCP_BLUE`. |
| 5 | `tools.blender.look` | `mode: "camera"`, `shading: "rendered"`, `max_size: 768` | **Capture avant observée** : « Quick render with BLENDER_EEVEE at 16 samples, 0.6s ». Image : cube rouge brut aux arêtes vives, posé dans un vide gris foncé sans sol ni ombre, sphère bleue petite et peu détachée du fond. |
| 6 | `tools.blender.execute_blender_code` | Rendu de preuve avant : Cycles CPU 32 samples, 768×576, `before.png`. | `BEFORE_RENDER {'FINISHED'} .../mcp-direct/before.png`. |
| 7 | `tools.blender.execute_blender_code` | **Modification issue de l’observation** (voir §3) : sol `OSTRAVON_MCP_GROUND` 16×16 m, biseau du cube `0.07 m` / 4 segments appliqué, sphère remplacée par `48×24` rayons `0.56` à `z=1.42` (bleu plus saturé, rugosité 0.22), lumière d’appoint froide 420 W et contre-jour chaud 520 W. | `IMPROVED OSTRAVON_MCP_TEST bevel applied (2.4, 1.4, 0.4)` ; `IMPROVED OSTRAVON_MCP_SPHERE (1.12, 1.12, 1.12) radius 0.56 at z=1.42` ; `IMPROVED ground + cool fill + warm rim`. |
| 8 | `tools.blender.look` | `mode: "camera"`, `shading: "rendered"`, `max_size: 768` | **Capture après observée** : « Quick render with CYCLES at 16 samples, 2.2s ». Image : cube rouge biseauté avec reflets doux et ombre portée, sphère bleue plus grande et lisible, sol gris dégradé, éclairage chaud/froid équilibré. |
| 9 | `tools.blender.execute_blender_code` | Rendu de preuve après (`after.png`, mêmes réglages Cycles 32 samples, 768×576) et sauvegarde de la session sous `%TEMP%\ost-tech-02\ostravon_mcp_direct_test.blend`. | `AFTER_RENDER {'FINISHED'} .../mcp-direct/after.png` ; `SAVED_TEMP {'FINISHED'} ...\ostravon_mcp_direct_test.blend`. |
| 10 | `tools.blender.get_scene_info` | `fields: ["location","size","materials","details"]`, `limit: 20` | Scène finale : `1 camera, 3 light, 3 mesh` (7 objets au total) ; `OSTRAVON_MCP_TEST` 150 faces, `2.4×1.4×0.4`, `OSTRAVON_MCP_RED` ; `OSTRAVON_MCP_SPHERE` 1152 faces, `1.12×1.12×1.12` à `z=1.42`, `OSTRAVON_MCP_BLUE` ; `OSTRAVON_MCP_GROUND` `16×16×0`, `OSTRAVON_MCP_GROUND_MAT` ; `OSTRAVON_MCP_FILL` 420 W, `OSTRAVON_MCP_RIM` 520 W, `Light` 1000 W. |

## 3. Observation → modifications appliquées

| Constat sur la capture `look` avant | Modification appliquée | Effet visible sur la capture après |
| --- | --- | --- |
| Objets flottant dans un fond gris uniforme, aucune ombre ni référence de sol. | Ajout du plan `OSTRAVON_MCP_GROUND` 16 × 16 m, matériau gris ardoise rugueux (0.86). | Sol visible avec dégradé lumineux et ombres portées sous le cube et la sphère. |
| Cube brut à arêtes vives, aspect bloc peu fini. | Modificateur `BEVEL` 0.07 m, 4 segments, limite d’angle 30°, appliqué. | Arêtes adoucies avec reflets nets sur les chanfreins ; 6 → 150 faces. |
| Sphère petite (rayon 0.45) et bleu sombre peu contrasté. | Sphère reconstruite `48 × 24`, rayon 0.56, `z=1.42`, bleu plus clair, rugosité 0.22. | Sphère plus grande (1.12 m), reflets spéculaires lisibles, toujours au-dessus du cube sans le pénétrer (bas à 0.86 m, haut du cube à 0.40 m). |
| Éclairage unique peu modelant. | Lumière AREA froide 420 W `OSTRAVON_MCP_FILL` et AREA chaude 520 W `OSTRAVON_MCP_RIM`. | Séparation avant/arrière, reflet chaud sur la sphère et le dessus du cube. |

## 4. Captures avant / après

| Fichier | État | Taille | SHA-256 |
| --- | --- | ---: | --- |
| `mcp-direct/before.png` | Avant modifications, rendu Cycles 32 samples 768×576 via `execute_blender_code` | 370 548 octets | `246178aa4e0813a1328528717b9bb122d267a307fa2a1d52314d122b5e3c073b` |
| `mcp-direct/after.png` | Après modifications, rendu Cycles 32 samples 768×576 via `execute_blender_code` | 457 732 octets | `1e5fca113040e586cca777b8633d2623d3b697b9552598ae9dda5f510cebe0e1` |

Les captures effectivement **observées** par le modèle sont les sorties images des appels `tools.blender.look` des étapes 5 et 8 ; les fichiers `before.png` / `after.png` sont les rendus de preuve persistants des mêmes états, produits par le Blender vivant via MCP.

## 5. Capacités indisponibles ou non utilisées

- **Aucune capacité demandée n’était indisponible** : lecture de scène, création, modification de dimensions, matériaux, sphère, captures `look`, observation visuelle par le modèle et modification consécutive ont tous fonctionné via les seuls outils MCP exposés à OpenCode.
- Les générateurs payants (`generate_3d`, `generate_image`, `generate_video`, `generate_gaussian_world`), le rendu cloud (`render_cloud`) et les marketplaces n’ont pas été appelés : ils ne sont pas nécessaires et ne respectent pas la contrainte « gratuit et local ».
- Aucun appel n’a été fait via un client SDK Python, un script Blender headless ou une socket ouverte manuellement. Le serveur MCP est lancé par OpenCode lui-même à partir de `opencode.json`.

## 6. État laissé à Scott

- Fenêtre Blender ouverte : PID **6128**, titre `ostravon_mcp_direct_test.blend [C:\Users\scott\AppData\Local\Temp\ost-tech-02\ostravon_mcp_direct_test.blend] - Blender 5.3.0`.
- Socket local : `127.0.0.1:9876` uniquement, addon 2.9, safe mode actif, télémétrie coupée.
- Configuration projet active : `C:\Users\scott\Documents\Projet par défaut\opencode.json` (serveur `blender`).
