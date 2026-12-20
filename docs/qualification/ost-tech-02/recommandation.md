# Recommandation — OST-TECH-02

**Date :** 20 décembre 2026 · **Nature :** recommandation argumentée soumise à Scott ; **aucune adoption décidée par l'agent**.

## Recommandation

1. **Blender MCP (`mcp-for-blender 2.6.7`) : usage facultatif encadré, hors chaîne de build.** Ne pas l'adopter comme dépendance de production ni comme source de vérité. L'autoriser uniquement, après accord, pour l'inspection et le look-dev interactifs d'une scène isolée, avec localhost, safe mode, télémétrie coupée, services payants désactivés, aucun marketplace/générateur, et rejeu par script headless avant tout asset accepté.
2. **Blender Skills : ne pas adopter de collection permanente.** Conserver éventuellement le petit sous-ensemble EL4CTEO **QA/export** (`blender-asset-qa`, `blender-export-pipelines`, `blender-core`, `blender-game-optimization`, `blender-retopology-uv`, `blender-pbr-materials`) comme outil local facultatif épinglé (MIT, version 2.1.1, commit `164b01d`), documenté par sa provenance et ses limites. Ne pas importer `arjun988/blender-skills` (95 skills) ni les 28 skills EL4CTEO par défaut. Ne rien ajouter au Knowledge Bridge avant un deuxième asset pilote réussi.
3. **Méthode de référence maintenue : A — Blender Python versionné, headless + manifestes.** Le pilote et les scripts restent des livrables de qualification non adoptés ; aucune fusion, publication ou intégration au jeu commun sans validation de Scott.

## Argumentation

### Ce que MCP apporte réellement

- Les huit capacités demandées ont été testées avec succès sur Blender 5.3.0 : lecture de scène, création/modification de géométrie, matériaux, scripts, dimensions, capture `look` et export GLB.
- `look` donne en 0,3 à 2,1 s une image de la scène ou une planche 4 vues, et `get_scene_info` un résumé structuré : c'est utile pour inspecter ou corriger une scène vivante.
- Le rejeu MCP est possible et versionnable (`run_method_b.py` + `transcript.jsonl`), avec 16/16 appels réussis au run final.

### Ce que MCP ne résout pas

- **Aucun gain de qualité** : A et B partagent la même bibliothèque et produisent 5 088 triangles, 5 matériaux, une boîte 2,000 × 2,500 × 2,000 m et des rendus Blender identiques au pixel près.
- **Coût** : 4,70 s contre 0,67 s (≈ 7×), 16 appels MCP, 31 paquets Python, addon et serveur à maintenir, 8 erreurs d'intégration pendant la mise au point (dont 5 refus du safe mode).
- **Sécurité** : socket localhost sans authentification ni chiffrement ; exécution Python arbitraire ; le safe mode est un validateur, pas un sandbox ; la télémétrie est active par défaut dans le paquet PyPI et doit être coupée explicitement.
- **Compatibilité OpenCode** : la configuration V2 est acceptée par `opencode mcp add` et visible dans `opencode debug config`, mais aucun appel d'outil MCP déclenché par OpenCode n'a été prouvé ; le README amont montre une forme de configuration obsolète.
- **Reproductibilité** : une session interactive n'est pas un artefact de build ; sans le code versionné et le rejeu, le résultat n'est pas reproductible.

### Ce que les skills apportent réellement

- `qa_check` a détecté des faces coplanaires visibles et des coques non soudées que les rendus ne montraient pas ; leur correction a amélioré la géométrie avant Godot.
- `check_export` a validé le round-trip des deux GLB (dimensions, UV, matériaux, textures) ; `mesh_stats` et `texel_density` fournissent des mesures rapides ; `review_shots` produit une planche de revue sans ouvrir Blender.
- Le reste recoupe fortement le Knowledge Bridge (workflow headless, manifestes, validation Godot) ou répond à des besoins non présents sur ce pilote (hard surface, rig, LOD, collisions convexes).

### Pourquoi pas l'abandon total

Abandonner MCP et les skills est défendable, mais priverait l'équipe d'un moyen simple de **voir** et de **contrôler** un asset en session, et surtout des scripts QA/export qui ont une valeur démontrée et un coût nul une fois épinglés. L'usage facultatif encadré capture ce bénéfice sans engager la chaîne de production.

## Conditions si l'usage facultatif est validé

1. Environnement dédié ou temporaire ; jamais le profil Blender personnel sans sauvegarde ; jamais le serveur MCP exposé sur le réseau.
2. `DISABLE_TELEMETRY=true`, `BLENDER_MCP_DISABLE_TELEMETRY=true`, `MCP_DISABLE_TELEMETRY=true`, `BLENDER_MCP_SAFE_MODE=1`, `BLENDER_HOST=localhost`, port dédié.
3. Aucun générateur/marketplace/rendu cloud activé ; aucun asset tiers importé sans revue de licence.
4. Version épinglée `mcp-for-blender==2.6.7` (paquet PyPI, pas le clone Git éditable), addon `2.9` ; si OpenCode doit l'utiliser, refaire un test réel dans une session OpenCode autorisée avec `mcp.servers.<nom>` et `disabled: false` temporaire.
5. Toute modification utile est reportée dans un script Python versionné et rejouée en headless avant acceptation ; les `.blend` de travail restent hors source de vérité.
6. Pour les skills : conserver seulement les 6 skills EL4CTEO épinglées, avec licence MIT et commit dans la documentation ; ne pas les présenter comme une bibliothèque de production.

## Décision demandée à Scott

- Option recommandée : **usage facultatif encadré** de MCP + sous-ensemble QA/export EL4CTEO, méthode A inchangée.
- Option alternative : **abandon** des deux outils et conservation des seuls scripts/enseignements de ce rapport.
- Option déconseillée : **adoption** de MCP ou d'une collection de skills dans la chaîne de build.
