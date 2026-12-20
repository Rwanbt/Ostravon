# Rapport de qualification — Blender MCP (MCP for Blender)

**Mission :** OST-TECH-02 · **Date :** 20 décembre 2026 · **Statut :** qualifié localement comme complément facultatif ; **non adopté**.

## 1. Périmètre et sources

Sources consultées : `AGENTS.md` du worktree et du vault, contrat de construction V2 `2.0.0-review`, synthèse B.2, `OST-DEC-011`, synthèse OST-TECH-01/OST-CONSOL-01, Knowledge Bridge V0.2 (worktree local `ost-consol-01-kb`, commit `971ebf0`), dépôt officiel et README amont, PyPI, code serveur/addon installé, documentation OpenCode V2 via le CLI 2.6.6 installé. Aucun corpus REA complet n'a été chargé.

La qualification a été menée dans un espace temporaire (`%TEMP%\ost-tech-02`) et un profil Blender isolé (`BLENDER_USER_CONFIG` / `BLENDER_USER_SCRIPTS` sous `%TEMP%`). Aucun réglage global de Blender, Python, Godot, ComfyUI ou OpenCode n'a été modifié.

## 2. Identité du dépôt et du paquet

| Contrôle | Résultat observé (2026-12-20) |
| --- | --- |
| Dépôt officiel | `https://github.com/ahujasid/blender-mcp` redirige vers `https://github.com/ahujasid/mcp-for-blender`. Le clone HEAD observé est `4cae3ff6fd797c89a04a954a27f837d7dbcebc78` (commit du 2026-12-16). |
| Version publiée | Paquet PyPI **`mcp-for-blender` 2.6.7** (`pyproject.toml` local identique). Aucune release GitHub formelle (`releases/latest` vide) ; le paquet PyPI est l'artefact de version. |
| Maintenance | Dépôt non archivé, 40 298 étoiles, dernier push 2026-12-16 (métadonnées GitHub volatiles, pas une mesure de qualité). |
| Licence | **GPL-3.0-or-later** (`pyproject.toml`, `LICENSE` GPLv3) ; `LICENSE-MIT` conservé pour les versions ≤ 2.3.4. Outil local séparé : les GLB exportés ne sont pas relicenciés, mais redistribuer l'addon ou un serveur modifié déclenche les obligations GPL. L'addon se déclare non affilié à la Blender Foundation. |
| Dépendances déclarées | Python ≥ 3.10, `mcp>=1.26.0,<2`, `httpx>=0.27.0`. |
| Architecture | Serveur MCP Python lancé en stdio par le client, connecté par socket TCP à un addon Blender (`addon.py`). Le serveur relaie des commandes JSON, dont l'exécution de Python arbitraire dans Blender. |
| Documentation amont | README très complet (installation, `uvx`, safe mode, télémétrie, premium). La section OpenCode montre encore l'ancienne forme `mcp.<nom>` avec `"enabled": true`. |

## 3. Installation réellement effectuée

1. Clones de lecture dans `%TEMP%\ost-tech-02\external\` : `mcp-for-blender` (`4cae3ff`), `EL4CTEO/blender-skills` (`164b01d`), `arjun988/blender-skills` (`7b6c2b1`). Aucun n'est versionné.
2. Environnement virtuel Python 3.12.10 : `uv venv` puis installation **du paquet PyPI 2.6.7** dans `%TEMP%\ost-tech-02\venv` (`mcp 1.30.0`, `httpx 0.29.0`, 31 paquets au total, gel dans `logs/mcp_venv_freeze.txt`).
3. Addon copié dans `%TEMP%\ost-tech-02\blender\scripts\addons\addon.py`, activé et préférences enregistrées dans `%TEMP%\ost-tech-02\blender\config\userpref.blend` (profil isolé).
4. Blender 5.3.0 lancé en interface avec ce profil isolé, variables `DISABLE_TELEMETRY=true`, `BLENDER_MCP_DISABLE_TELEMETRY=true`, `MCP_DISABLE_TELEMETRY=true`, `BLENDERMCP_NO_UPDATE_CHECK=1`, `BLENDER_MCP_SAFE_MODE=1`. L'addon démarre seul son serveur sur `127.0.0.1:9876`.
5. Client MCP de qualification : SDK Python officiel `mcp 1.30.0` en stdio, lançant `python -m blender_mcp` avec `BLENDER_HOST=localhost`, `BLENDER_PORT=9876`, `BLENDER_MCP_SAFE_MODE=1` et les variables de télémétrie ci-dessus. Script : `tools/blender_qualification/ost_tech_02/method_b/run_method_b.py`.

> **Écart d'installation constaté :** une installation éditable depuis le clone Git (`uv pip install -e external/mcp-for-blender`) produit un serveur incomplet : `blender_mcp/config.py` est présent dans la wheel PyPI 2.6.7 mais absent du clone HEAD. Les outils `get_addon_status` et `disable_telemetry` échouaient alors avec `No module named 'blender_mcp.config'`. L'installation depuis **PyPI 2.6.7** corrige le problème. À retenir si une installation est un jour envisagée : utiliser le paquet publié ou vérifier la présence de `config.py`.

## 4. Sécurité, permissions, télémétrie et services

| Point | Constat vérifié | Mesure prise |
| --- | --- | --- |
| Socket | Écoute observée : `127.0.0.1:9876`, processus Blender isolé uniquement. Le code amont indique l'absence d'authentification et de chiffrement ; le README recommande localhost ou tunnel SSH. | Aucune exposition réseau ; port non publié ; Blender arrêté en fin de qualification. |
| Exécution Python | `execute_blender_code` exécute du Python arbitraire avec les droits de l'utilisateur. | Safe mode activé (`BLENDER_MCP_SAFE_MODE=1`) et profil/scène dédiés. Le safe mode est un **validateur d'entrée**, pas un sandbox : il a bloqué plusieurs constructions Python (voir §7) mais ne remplace pas l'isolation. |
| Safe mode | Autorise `bpy`, `bmesh`, `mathutils` et une liste de modules purs ; bloques fichiers, processus, réseau, handlers, timers, redéfinitions globales, cibles d'appel calculées, alias d'import. | Utilisé pour tous les appels de la méthode B ; aucun contournement. |
| Télémétrie | Le `config.py` du paquet PyPI active la télémétrie par défaut (`enabled = True`, endpoint Supabase et clé anonyme embarqués). Le README précise : record minimal anonyme par défaut (ID d'installation, ID de session, nom d'outil, succès, durée, versions, OS, horodatage) ; contenus, prompts, code et captures seulement après opt-in. | `DISABLE_TELEMETRY=true` + variantes `BLENDER_MCP_DISABLE_TELEMETRY`, `MCP_DISABLE_TELEMETRY` positionnées dans le serveur et Blender ; `disable_telemetry` testé en smoke test. `get_addon_status` final confirme `telemetry_consent: false`. |
| Services externes / coûts | L'addon expose des générateurs premium (Tripo, Meshy, Hunyuan3D, Hyper3D Rodin, World Labs, Nano Banana, MiniMax, RenderBoy) et des marketplaces (Poly Haven, Sketchfab, Poly Pizza). | Aucun service payant, aucune clé API, aucun téléchargement d'asset. `get_addon_status` final : `premium_generators: []`, bibliothèques `polyhaven/sketchfab/polypizza: off`, générateurs et médias `off`, rendu RenderBoy `off`. |
| Coût direct | 0 € : uniquement des composants locaux gratuits (Blender, PyPI, SDK MCP). | Aucun achat. |

## 5. Compatibilité

### Blender 5.3.0 — vérifiée

- `get_addon_status` : `blender_version: "5.3.0"`, `addon_version: [2, 9]`, `protocol_version: 22`, `expected_protocol_version: 22`, `up_to_date: true`, `source: "native"`, `warning: null`.
- L'addon démarre en mode interface (pas en `--background`) et sert réellement le socket.
- Toutes les opérations de la méthode B (matériaux, maillage, ancres, rendu présentation, sauvegarde, export GLB) ont abouti dans Blender 5.3.0.
- Aucun test sur Blender 3.x/4.x/Linux/macOS n'a été fait.

### OpenCode 2.6.6 — partiellement vérifiée

- CLI installé : `opencode v2.6.6` (`opencode-cli.exe`). `opencode mcp add --help` et `opencode debug config --standalone` fonctionnent.
- La configuration V2 attendue par le CLI est bien `mcp.servers.<nom>` avec `type: "local"`, `command: [...]`, `environment`, `disabled`. Une entrée temporaire `blender-qualification` a été ajoutée par `opencode mcp add` dans `%TEMP%\ost-tech-02\opencode-test\opencode.jsonc` (aucune configuration globale modifiée) ; `opencode debug config --standalone` liste bien le document projet et l'entrée.
- Le snippet OpenCode du README amont (`mcp.<nom>` + `enabled: true`) n'est **pas** la forme V2 ; il ne faut pas le recopier tel quel.
- Limite : `opencode mcp list --standalone` lancé dans ce dossier temporaire (hors dépôt Git) a répondu `No MCP servers configured` malgré la configuration chargée. Aucun appel d'outil MCP déclenché par OpenCode lui-même n'a été réalisé ; les appels réels sont passés par le SDK MCP Python officiel. **Compatibilité OpenCode de bout en bout : non vérifiée** (à tester dans une session OpenCode autorisée si l'usage facultatif est retenu).

## 6. Capacités annoncées vs réellement testées

13 outils découverts par `tools/list` : `get_addon_status`, `disable_telemetry`, `get_scene_info`, `execute_blender_code`, `record_trajectory_feedback`, `look`, `generate_3d`, `generate_gaussian_world`, `generate_image`, `generate_video`, `render_cloud`, `search_assets`, `import_asset`.

| Capacité demandée | Outil MCP utilisé | Preuve observée | Statut |
| --- | --- | --- | --- |
| Lecture de la scène | `get_scene_info` (appel 12), `collect_stats` via `execute_blender_code` (appel 16) | Scène finale : 3 caméras, 3 lumières, 1 sol de présentation, racine `BridgeBay` + 7 composants maillés, 14 ancres ; `collect_stats` : 5 088 triangles, 2 732 sommets, 5 matériaux. | **Testé, OK** |
| Création de géométrie | `execute_blender_code` (appels 3–10) | Poteaux, poutres, 12 planches, garde-corps, 8 contreventements, 4 contrefiches, ferrures et 14 ancres créés par étapes nommées ; GLB final 5 088 triangles. | **Testé, OK** |
| Modification d'objets | `execute_blender_code` (rejeu complet des étapes) | Chaque étape remplace son composant nommé ; les corrections de jonction (retraits, colliers, poteaux) ont été appliquées via le même code rejoué ; le rejeu final 16/16 est propre. | **Testé, OK** |
| Application de matériaux | `execute_blender_code` (appel 2) | 5 matériaux Principled PBR (`b2_pine_smoked`, `b2_pine_worn`, `b2_end_grain`, `b2_bark`, `iron_forged`) avec cartes baseColor/normal/roughness/AO ; export GLB 5 matériaux, 14 images uniques. | **Testé, OK** |
| Exécution de scripts Blender | `execute_blender_code` (12 appels sur 16) | Code Python exécuté dans Blender 5.3.0 en safe mode ; sorties JSON `OSTECH02_JSON` capturées. | **Testé, OK** |
| Inspection des dimensions | `collect_stats` (appel 16) | Boîte Godot `[2.0, 2.5, 2.0]` m ; ancres conformes ; validation Godot indépendante 96/0. | **Testé, OK** |
| Capture du viewport | `look` (appels 13 et 14) | `look` caméra rendue : 2,123 s, PNG `captures/mcp/look_camera_rendered.png` ; `look` angles matériau : 0,297 s, planche 4 vues `look_angles_material.png`. | **Testé, OK** |
| Export GLB | `execute_blender_code` → `export_delivery` (appel 15) | Export 0,306 s ; GLB 2 626 864 octets, sha256 `de03465d…` ; `check_export` et import Godot 4.7.2 OK. | **Testé, OK** |
| Statut addon / protocole | `get_addon_status` (appel 1) | Blender 5.3.0, addon 2.9, protocole 22/22, services premium off, `telemetry_consent: false`. | **Testé, OK** |
| Télémétrie | `disable_telemetry` (smoke test initial) + variables d'environnement | Message de confirmation ; consentement final `false`. | **Testé, OK** |
| Génération 3D, mondes, images, vidéos, rendu cloud | `generate_3d`, `generate_gaussian_world`, `generate_image`, `generate_video`, `render_cloud` | Non appelés (payants/externes, hors besoin). | **Non testés** |
| Marketplaces et import d'assets | `search_assets`, `import_asset` | Non appelés (off dans le statut). | **Non testés** |
| Feedback trajectoire | `record_trajectory_feedback` | Non appelé (lié à la télémétrie). | **Non testé** |

## 7. Erreurs et friction observées pendant l'intégration

Le rejeu final de la méthode B est propre (16/16 appels, 0 erreur). Lors de la mise au point, les refus/erreurs suivants ont été observés et corrigés :

1. Installation éditable du clone Git : `config.py` manquant → installation du paquet PyPI 2.6.7.
2. Safe mode : `getattr(bpy, ...)` refuse (« module bpy seulement en début de chemin pointé ») → état persistant dans une boîte mutable plutôt que sur `bpy`.
3. Safe mode : `global` refuse (« global rebinds module-scope names ») → état dans un dictionnaire mutable `_OSTECH02_STATE_BOX`.
4. Safe mode : appel d'un paramètre fonction (`face_role_fn(...)`) refuse → overrides de matériaux par dictionnaire de faces.
5. Safe mode : alias d'import (`import json as ...`) refuse → `import json` simple.
6. Safe mode : cible d'appel calculée (`bpy._ostech02_api['prepare_asset']()`) refuse → fonctions liées comme attributs explicites de `bpy` et appelées par attribut.
7. Client : marqueur JSON en début de ligne attendu alors que le serveur préfixe la réponse → recherche du marqueur dans le texte.
8. Client : image MCP reçue en base64 → décodage avant écriture.
9. Client : troncature à 6 000 caractères de la réponse `collect_stats` → réponse complète conservée pour l'analyse.

Ces points sont des coûts d'intégration réels de MCP + safe mode, pas des défauts de la géométrie produite. Ils expliquent une partie de l'écart de temps avec la méthode A.

## 8. Conclusion

Blender MCP 2.6.7 est **réellement fonctionnel** avec Blender 5.3.0 dans un environnement isolé et permet huit capacités clés demandées. Il apporte une boucle d'inspection vivante utile (`look`, `get_scene_info`) et un contrôle de scène interactif. Ce n'est ni un sandbox, ni une source de vérité reproductible : le socket local sans authentification et l'exécution Python arbitraire imposent le localhost, le safe mode, la télémétrie coupée, des services payants désactivés et un rejeu par script headless. La compatibilité OpenCode de bout en bout reste à vérifier si un usage facultatif est retenu.
