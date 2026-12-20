# OSTRAVON — OST-TECH-04
## Quality Loop V0.1 — Rapport de mission

**Date :** 21 décembre 2026
**Statut :** livré pour recette humaine — **Quality Loop non adoptée**, **aucune fusion**, **aucune nouvelle mission lancée**, **EXP-FOR-01C non lancé**.
**Agent :** OpenCode Go (aucun recours à Codex).
**Passerelle de référence :** `ostravon-ostech02-bridge-bay-a-v1` (OST-TECH-02, variante A, commit `5866d17`).

---

## 1. Résumé exécutif

1. **Blender MCP est installé de façon durable** hors `%TEMP%` dans `Ost-Tech-04/blender-mcp/` (environnement Python 3.12 dédié, dépendances épinglées, profil Blender isolé, addon 2.9 issu de la wheel `mcp-for-blender==2.6.7`). Scripts `install.ps1`, `start.ps1`, `stop.ps1`, `uninstall.ps1`. La configuration projet `opencode.json` pointe vers l'environnement durable ; le serveur reste local (`127.0.0.1:9876`), en safe mode, télémétrie et services payants désactivés. **7 appels MCP directs OpenCode → Blender** ont été réalisés pendant la mission, dont `look` (rendu Cycles observé) sur le `.blend` final.
2. **La boucle a réellement fonctionné** : Cycle 0 observé (Blender + Godot) → Cycle 1 (bois, UV, vieillissement) accepté → Cycle 2 (ferrures) **rejeté après observation Godot** (texture de fer en « tartan ») → Cycle 3 (fer procédural + usure de chant) accepté et conservé comme meilleure version.
3. **Résultat visuel** : la passerelle passe d'un bois brun uniforme et sombre dans Godot, avec ferrures quasi invisibles, à un platelage central grisé par le soleil, des planches plus variées, des pieds de poteaux assombris par l'humidité, des abouts de planches plus fins, et des ferrures forgées lisibles (sangles sur poutres et lisses, boulons, pattes de contrefiche). Les dimensions, ancres, collisions et la modularité sont inchangées.
4. **Coût** : environ 45 minutes, **12 captures conservées** (plafond atteint), +40,6 % de poids GLB (2,63 → 3,70 Mo), +35,8 % de triangles (5 088 → 6 912, sous le budget de 12 000), 2 matériaux au-dessus du budget OST-TECH-02 (7 au lieu de 5), performances Godot identiques à la mesure (3,33 ms/image). Environ 48 Mo pour l'installation MCP durable et ~42 Mo de livrables versionnés.
5. **Limites** : notes = estimations internes non aveugles ; pas d'analyse vidéo continue (seulement 3 images échantillonnées) ; la texture de fer procédurale reste simple ; une partie du gain du Cycle 3 (usure de chant, chanfrein) est marginale ; la bascule du serveur MCP déjà chargé par la session OpenCode en cours sera effective au prochain démarrage.

---

## 2. Sources consultées (routage Knowledge Bridge)

| Source | Ce qui a été lu | Usage |
| --- | --- | --- |
| `ai-native-dev-stack/AGENTS.md` | Règles d'ingénierie partagées | Cadre de travail |
| Vault Ostravon | `AGENTS.md`, `INDEX.md`, `decisions/ost-dec-011.md`, `operations/HANDOFF-ost-consol-01.md` | Contexte, gouvernance, V1 |
| Knowledge Bridge V0.2 (`ost-consol-01-kb`, `971ebf0`) | `docs/knowledge/INDEX.md`, `ROUTING_MATRIX.md` (lignes Construction, Matériaux, Asset Factory, Forestry) | Routage ciblé ; provenance et recette humaine |
| OST-TECH-02 (worktree, `5866d17`) | `README.md`, `rapport-blender-mcp.md`, `installations-et-desinstallation.md`, `recommandation.md`, `mcp-direct/report.md`, `bridge_core.py`, `build_variant_a.py`, `spec/bridge_bay_spec.json`, scène Godot et test | Reprise de l'asset, de la chaîne et des acquis MCP |
| OST-TECH-03 (`Ost-Tech-03/RAPPORT-OST-TECH-03.md`) | Synthèse et sections 1 à 4 (Material Maker, graphe, limites CLI) | Contexte matériaux ; **Material Maker non utilisé** (facultatif) |
| REA-Game | Via la matrice de routage uniquement (GRB, Road to Vostok, Sons of the Forest) | Aucun corpus lourd chargé |

**Non consultés / non utilisés (à ne pas prétendre avoir lus) :** `_system/contract.md`, `vision/vision.md`, `production/BOARD.md`, `production/first-playable-v1.md`, `OST-REF-CONSOL-01` (introuvable sous ce nom exact ; le handoff OST-CONSOL-01 a été lu à la place), le contenu détaillé des fiches REA-Game, les recettes humaines locales et EXP-FOR-01B.2. Les graphes/paramètres OST-TECH-03 n'ont pas été modifiés ni rejoués ; aucun Forest Floor V02.

---

## 3. Sécurité Git et stockage

- Worktree OST-TECH-02 réutilisé : `Jeux vidéo/_worktrees/ost-tech-02`, propre au départ, HEAD `5866d17` = `refs/heads/exp/ost-tech-02-blender-qualification` distant vérifié (`git ls-remote`).
- Nouvelle branche expérimentale `exp/ost-tech-04-quality-loop` créée depuis `5866d17` ; la branche `exp/ost-tech-02-blender-qualification` reste intacte sur `5866d17`.
- Aucune fusion, aucun push sur `dev`/`main`, aucune modification du serveur DEV, d'Erwan, du vault, de REA-Game, des laboratoires forestiers ou des missions parallèles. Godot 4.7.2 inchangé.
- Espace disque C: 62,3 Go libres au départ, 61,8 Go en fin de mission (delta mesuré par fichiers créés : voir `RAPPORT-STOCKAGE.md`).
- Sauvegarde ciblée : `Ost-Tech-04/backups/opencode.json.before-ost-tech-04` (seule configuration modifiée).
- Aucun nettoyage global ; seuls les dossiers temporaires créés par cette mission (`%TEMP%\ost-tech-04-renders`, `%TEMP%\ost-tech-04-godot`) ont été supprimés après conservation des 12 captures. `%TEMP%\ost-tech-02` (mission précédente, processus MCP en cours) n'a pas été touché.

Détail : `RAPPORT-GIT.md`.

---

## 4. Pérennisation de Blender MCP

| Élément | Emplacement / valeur |
| --- | --- |
| Environnement dédié | `C:\Users\scott\Documents\Projet par défaut\Ost-Tech-04\blender-mcp\venv` (Python 3.12.10, hors `%TEMP%`) |
| Dépendances | `requirements.lock` = gel OST-TECH-02 : `mcp-for-blender==2.6.7`, `mcp==1.30.0`, `httpx==0.29.0`, 31 paquets |
| Addon | `blender\scripts\addons\addon.py` (addon 2.9, copié depuis `blender_mcp\bundled\addon.py` de la wheel, SHA-256 `D3AF9B04…16AD`, identique à celui qualifié) |
| Profil Blender isolé | `BLENDER_USER_CONFIG` / `BLENDER_USER_SCRIPTS` sous `Ost-Tech-04\blender-mcp\blender` (profil personnel non modifié) |
| Configuration OpenCode | `C:\Users\scott\Documents\Projet par défaut\opencode.json`, serveur `blender`, commande pointant vers `Ost-Tech-04\blender-mcp\venv\Scripts\python.exe -m blender_mcp`, variables de télémétrie/safe mode conservées ; config globale inchangée |
| Sécurité | socket `127.0.0.1:9876` uniquement, aucune exposition réseau, safe mode, `telemetry_consent: false`, `premium_generators: []`, bibliothèques/générateurs/médias/rendu cloud `off` |
| Reproductibilité | `tools/blender_qualification/ost_tech_04/blender_mcp/{install,start,stop,uninstall}.ps1`, `enable_addon.py`, `requirements.lock`, `README.md` |

**Preuves d'appels MCP directs (OpenCode → `tools.blender.*`, sans client Python intermédiaire) :**

1. `get_addon_status` → Blender 5.3.0, addon 2.9, protocole 22/22, `telemetry_consent: false`, services payants off.
2. `execute_blender_code` → ouverture du `.blend` Cycle 3, 29 objets.
3. `get_addon_status` (nouvelle session Blender relancée via `start.ps1`) → OK.
4. `get_scene_info` → 3 caméras, 8 maillages (7 composants + sol de présentation), 3 lumières.
5. `look(mode=camera, shading=rendered)` → **image du Cycle 3 effectivement observée** (pas de fichier conservé).
6. `execute_blender_code` (ouverture du blend) et `get_addon_status` initial avant chargement complet (1 échec de handshake transitoire, réessayé avec succès).

**Limite honnête :** le processus serveur MCP déjà lancé par la session OpenCode courante l'avait été avant la bascule de `opencode.json` (venv temporaire OST-TECH-02 encore présent). Les preuves ci-dessus valident la chaîne durable côté Blender (lancé par `start.ps1`) et la configuration ; la prise en compte du nouveau chemin côté serveur MCP OpenCode sera visible au prochain démarrage de session. `opencode` n'était pas dans le `PATH` du shell pour exécuter `opencode mcp list`.

---

## 5. Observation automatisée dans Godot

- Projet de validation OST-TECH-02 réutilisé (`tools/blender_qualification/ost_tech_02/godot_validation/`), sans nouveau laboratoire.
- Nouvelle scène `labs/quality_loop_compare_ost_tech_04.tscn/.gd` : originale à gauche (`x=-2`), version Quality Loop à droite (`x=+2`), **même éclairage, même ciel, même brouillard, même SSAO, même pad et mêmes caméras** que la scène OST-TECH-02 (6 caméras : vue générale, détail original, détail QL, hauteur de joueur original, hauteur de joueur QL, traversée à hauteur de joueur).
- Mode capture : `-- --capture --outdir=<abs> --best=res://…glb --prefix=cN` (PNG 1280×720, HUD masqué, 12 images d'attente par vue, `RenderingServer.frame_post_draw`).
- Mode performance : `-- --perf --best=…` (90 images par état, bascule de visibilité).
- Test structurel headless : `tests/quality_loop_ost_tech_04_validation.gd` → **91 passés, 0 échec** pour c1, c2, c3 (dimensions 2,000 × 2,500 × 2,000 m ±0,012, 14 ancres, 7 composants, boîtes de collision de la spec inchangées).
- Validation OST-TECH-02 d'origine non rejouée sur les GLB QL (elle porte sur A/B) ; les contrôles utiles ont été couverts par le test dédié.

**Nature exacte des analyses :**

| Type | Ce qui a été fait |
| --- | --- |
| Analyse réelle d'images | **Oui** : rendus Blender, captures Godot et image `look` MCP examinés visuellement, défauts et décisions décrits ci-dessous |
| Lecture de métadonnées | Oui : `stats.json`, `timing.json`, tailles GLB, manifeste de textures dérivées |
| Analyse de mesures techniques | Oui : validation structurelle 91/0, triangles, sommets, matériaux, images, ms/image Godot, tailles |
| Analyse d'une séquence échantillonnée | **Oui, 3 images** de la caméra de traversée (`walk_12`, `walk_50`, `walk_88`) montrant le déplacement latéral et la parallaxe |
| Analyse vidéo continue | **Non** — aucune vidéo produite ni examinée ; ne pas présenter les 3 images comme une analyse vidéo |

---

## 6. Cycle 0 — État de référence (non modifié)

Observations concrètes :
- **Blender (rendu détail OST-TECH-02)** : bois brun homogène, platelage peu différencié, abouts de planches très marqués avec cernes surdimensionnés (effet « liège »), ferrures réduites à quelques disques noirs.
- **Godot (détail, hauteur joueur)** : ensemble sombre et gris-brun, motif du platelage répétitif, contraste faible entre platelage et structure, aucune ferrure lisible à distance de jeu, abouts clairs en ligne.
- **Technique** : 5 088 triangles, 2 732 sommets, 5 matériaux, 20 images uniques, GLB 2 626 864 octets (2,63 Mo), 0,67 s de build, bbox 2,0 × 2,5 × 2,0 m, 14 ancres, 7 composants, 7 boîtes de collision.

---

## 7. Boucle d'amélioration — cycles

### Cycle 1 — Bois, UV, vieillissement (accepté)

- **Critique (3 défauts principaux)** : (1) platelage sans variation entre planches, teinte sombre uniforme ; (2) abouts de planches surdimensionnés et trop clairs ; (3) aucune gradation d'humidité/âge (pieds de poteaux identiques au reste).
- **Corrections** (tout dans `tools/blender_qualification/ost_tech_04/quality_loop_v01.py` + `make_derived_textures.py`, seeds fixes) :
  - variantes dérivées par étalonnage de teinte/rugosité des cartes existantes : `b2_pine_silver` (platelage exposé grisé), `b2_pine_damp` (bas de poteaux humides), `b2_end_grain_dark` (abouts assombris, `tile_m` 0,24 → 0,13 m) ;
  - plan de rôles par planche : 5 planches centrales argentées, 2 en pin vieilli, 5 en pin usé ; échelle UV par planche 0,86–1,16 et sens du fil inversé une fois sur deux ;
  - lisses supérieures : faces exposées en `silver` ; poutres : faces supérieures exposées en `silver` ;
  - poteaux : 0,50 m inférieurs en `damp` sur les faces extérieures (écorce intérieure préservée).
- **Vérification** : 5 088 triangles (inchangé), 7 matériaux, bbox exacte 2,0 × 2,5 × 2,0, 1,91 s de build, GLB 3 584 520 octets.
- **Observation Godot** : platelage nettement plus lisible et varié, planches centrales gris-argent, abouts plus fins, pieds assombris visibles. Gain net ; **accepté**, conservé comme base du Cycle 2.

### Cycle 2 — Ferrures rapportées, fer OST-TECH-02 réutilisé (rejeté)

- **Critique** : ferrures d'origine quasi invisibles ; besoin de sangles/boulons lisibles aux jonctions poutre-poteau, lisses et contrefiches, sans dépasser l'encombrement.
- **Corrections** :
  - 8 sangles verticales de poutres (faces extérieures, 2 boulons hexagonaux chacune), 8 sangles de lisses hautes, 4 pattes de contrefiche ; +1 824 triangles → 6 912 ;
  - fer `iron_forged_v2` dérivé du fer OST-TECH-02 (éclairci, oxydation renforcée), métallicité 0,72 → 0,55.
- **Incident corrigé** : première version dépassait la hauteur de 2 mm (2,502 m) à cause des sangles de lisse ; hauteur ramenée à 2,500 m.
- **Observation Godot (et Blender)** : la texture de fer d'origine appliquée aux sangles étroites produit un **motif croisé « tartan/plaid »** très artificiel, déjà visible en Blender et confirmé en Godot (capture `03_godot_detail_cycle2_rejected.png`). Les sangles sont lisibles mais non crédibles.
- **Décision** : **rejeté** ; la meilleure version reste le Cycle 1. La géométrie des ferrures est conservée pour être retexturée au Cycle 3.

### Cycle 3 — Fer forgé procédural + usure de chant (accepté, meilleure version)

- **Critique** : le motif de fer est le défaut principal ; l'usure de chant reste à renforcer.
- **Corrections** :
  - `iron_forged_v3` : jeu PBR procédural déterministe 256 px (bruit périodique FFT sans couture, piqûres, oxydation localisée, normale et AO générées, seed `20261221`), tuile 0,28 m ; plus aucun motif répétitif ;
  - usure de chant : chanfrein de planche 6 → 7,5 mm, arêtes supérieures des planches en rôle `silver` (grisé de passage), chanfrein de poteau 15 → 16 mm.
- **Vérification** : 6 912 triangles, 3 780 sommets, 7 matériaux (`b2_bark`, `b2_end_grain_dark`, `b2_pine_damp`, `b2_pine_silver`, `b2_pine_smoked`, `b2_pine_worn`, `iron_forged_v3`), 24 images, GLB 3 697 348 octets, build 0,80 s, bbox exacte 2,0 × 2,5 × 2,0, ancres et collisions inchangées (91/0).
- **Observation Godot** : sangles et boulons lisibles comme fer forgé sombre et rouillé, plus de tartan ; platelage grisé et varié ; pas de régression de teinte. **Accepté comme meilleure version.**
- **Gain marginal** : la part « usure de chant / chanfrein » du Cycle 3 est difficile à distinguer à ces distances ; le gain principal du Cycle 3 vient du fer procédural. Les trois cycles étant épuisés et les prochains gains exigeant un travail hors budget (usure peinte localisée, décalques, bake), **arrêt** décidé.

---

## 8. Grille d'évaluation (estimations internes OpenCode, non aveugles)

| Critère | Pond. | C0 | C1 | C2 | C3 | Justification principale (C3 vs C0) |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| Réalisme du bois | 20 % | 5,5 | 7,0 | 7,0 | 7,0 | Variation entre planches, fil varié, platelage grisé ; pas de nœuds/fissures localisés peints |
| Qualité des matériaux | 15 % | 5,5 | 7,0 | 6,0 | 7,5 | 3 variantes bois cohérentes + fer procédural ; fer C2 pénalisé par le tartan |
| Crédibilité des ferrures | 10 % | 3,5 | 3,5 | 3,0 | 6,5 | Sangles/boulons/pattes lisibles et plausibles ; formes simples, pas de forge irrégulière |
| Crédibilité structurelle | 10 % | 7,5 | 7,5 | 7,5 | 7,7 | Proportions et structure inchangées ; renforts visibles plus lisibles |
| Vieillissement naturel | 10 % | 4,0 | 6,5 | 6,5 | 6,5 | Pieds humides, platelage exposé, abouts sombres, rouille localisée ; usure de passage non localisée par peinture |
| Cohérence artistique Ostravon | 15 % | 5,5 | 7,0 | 6,0 | 7,3 | Bois brut forestier + ferrure forgée sobre ; tartan C2 hors direction |
| Qualité du rendu Godot | 15 % | 5,0 | 7,0 | 6,0 | 7,3 | Contraste et lisibilité améliorés sous le même éclairage ; verre/feuillage absents du labo |
| Qualité technique | 5 % | 8,0 | 7,0 | 6,8 | 7,0 | Sous budget triangles, mais 7 matériaux (> budget 5) et +41 % de poids |
| **Note pondérée** | 100 % | **5,40** | **6,65** | **6,14** | **7,14** | |

Ces notes sont des estimations internes d'OpenCode pour objectiver la progression, **pas une validation humaine**. Aucune note n'a été ajustée après coup pour justifier un cycle.

---

## 9. Gestion des ressources

| Cycle | Temps de travail (est.) | Appels MCP | Exports GLB | Captures conservées | Échecs / reprises | Poids GLB | Triangles | ms/image Godot |
| --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: |
| Installation MCP durable | ~10 min | 7 (dont 1 handshake transitoire) | — | 0 | 1 (handshake) | — | — | — |
| Cycle 0 | ~8 min | — | 0 | 2 (original) | 0 | 2,63 Mo | 5 088 | 3,333 |
| Cycle 1 | ~10 min | — | 1 (+5 échecs d'intégration du script avant succès) | 1 | 5 échecs de script (chemins/option Blender) | 3,58 Mo | 5 088 | non mesuré |
| Cycle 2 | ~5 min | — | 2 (dont 1 reprise bbox) | 1 (rejeté) | 1 reprise (hauteur 2,502 → 2,500) | 3,69 Mo | 6 912 | non mesuré |
| Cycle 3 | ~7 min | — | 3 (dont 1 nommage matériau) | 9 (dont 3 images séquence + 2 planches) | 1 renommage matériau | 3,70 Mo | 6 912 | 3,332 |
| **Total** | **~40–45 min** | **7** | **7 exports (3 versions finales)** | **12** | **8** | **+40,6 %** | **+35,8 %** | **identique** |

- Captures : 12 fichiers conservés (plafond atteint) dans `docs/qualification/ost-tech-04/captures/` ; 24 captures Godot intermédiaires + 6 rendus Blender intermédiaires + 1 image MCP `look` non conservés (les deux dossiers temporaires de cette mission ont été supprimés).
- Aucune vidéo produite. Aucun téléchargement. Aucun service payant. Aucun paquet Python hors `requirements.lock`.
- Mesure perf Godot : 90 images par état, scène de comparaison, même caméra ; 3,333 ms (original) contre 3,332 ms (C3) — aucun écart mesurable.

Stockage : voir `RAPPORT-STOCKAGE.md`.

---

## 10. Livrables

| Livrable | Emplacement (worktree `ost-tech-02`, branche `exp/ost-tech-04-quality-loop`) |
| --- | --- |
| Rapport OST-TECH-04 | `docs/qualification/ost-tech-04/RAPPORT-OST-TECH-04.md` |
| Procédure Quality Loop V0.1 | `docs/qualification/ost-tech-04/PROCEDURE-QUALITY-LOOP-V0.1.md` |
| Installation Blender MCP reproductible | `tools/blender_qualification/ost_tech_04/blender_mcp/` (+ environnement local `Ost-Tech-04/blender-mcp/`) |
| Scripts et sources des corrections | `tools/blender_qualification/ost_tech_04/{quality_loop_v01.py,make_derived_textures.py,make_sheets.py}` |
| Scène et test Godot | `tools/blender_qualification/ost_tech_02/godot_validation/labs/quality_loop_compare_ost_tech_04.{gd,tscn}`, `tests/quality_loop_ost_tech_04_validation.gd` |
| Tableau comparatif des cycles | section 8 ci-dessus + `docs/qualification/ost-tech-04/TABLEAU-CYCLES.md` |
| Meilleure version de la passerelle | `prototypes/fps-sandbox/assets/environment/construction/ost_tech_04/quality_loop_v01/cycle3/` (GLB, `.blend`, rapports) et copie Godot `…/godot_validation/assets/environment/construction/ost_tech_04/ql_c3.glb` |
| Variantes des cycles | `…/quality_loop_v01/cycle1/`, `cycle2/` (C2 conservé comme preuve du rejet), `materials/` dérivés + `derived_manifest.json` |
| Comparatifs avant/après | `docs/qualification/ost-tech-04/captures/11_comparatif_blender_cycles.png`, `12_comparatif_godot_avant_apres.png` |
| Rapport de stockage | `docs/qualification/ost-tech-04/RAPPORT-STOCKAGE.md` |
| Rapport Git | `docs/qualification/ost-tech-04/RAPPORT-GIT.md` |
| Limites | `docs/qualification/ost-tech-04/LIMITES.md` |
| Recette humaine courte | `docs/qualification/ost-tech-04/RECETTE-HUMAINE.md` |
| README scripts | `tools/blender_qualification/ost_tech_04/README.md` |

---

## 11. Critères de réussite

| # | Critère | Statut | Preuve |
| --- | --- | --- | --- |
| 1 | Blender MCP fonctionne durablement | Atteint (réserve session en cours) | Installation hors `%TEMP%`, `start.ps1` relancé, 7 appels MCP directs dont `look` ; bascule du serveur MCP de la session courante au prochain démarrage |
| 2 | OpenCode observe réellement les résultats | Atteint | Rendus Blender, captures Godot et image `look` examinés ; défauts décrits |
| 3 | Au moins une correction motivée par l'observation | Atteint | 3 défauts C0 → C1 ; rejet du tartan C2 après observation ; correction fer C3 |
| 4 | Résultat corrigé vérifié dans Godot | Atteint | `04_godot_detail_cycle3_best.png`, `07_…`, 3 images de séquence, test 91/0 |
| 5 | Versions comparables et restaurables | Atteint | Branche Git + 3 dossiers de cycle + GLB copiés dans Godot ; restauration = repointer `--best=` vers `ql_c1.glb` |
| 6 | Contraintes techniques préservées | Atteint avec écart assumé | bbox 2,0 × 2,5 × 2,0, 14 ancres, 7 composants, collisions inchangées, 6 912 < 12 000 triangles ; 7 matériaux au lieu de 5 |
| 7 | Méthode reproductible | Atteint | Seeds fixes, scripts versionnés, manifeste de textures dérivées |
| 8 | Temps et stockage maîtrisés | Atteint | ~45 min, 12 captures, ~90 Mo hors cache Godot régénérable |
| 9 | Limites documentées | Atteint | `LIMITES.md` |

---

## 12. Recette humaine et suite

- Godot est lancé sur la scène `quality_loop_compare_ost_tech_04.tscn` (original à gauche, Cycle 3 à droite) ; touches 1–6 pour les caméras, Échap pour quitter. Voir `RECETTE-HUMAINE.md`.
- **Aucune fusion**, **aucune adoption** de la Quality Loop avant décision de Scott. **EXP-FOR-01C non lancé**, aucune nouvelle mission engagée.
