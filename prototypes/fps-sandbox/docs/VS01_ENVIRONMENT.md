# Ostravon — Vertical Slice 01 · Phase 1 · Environnement

Transformation visuelle du First Playable V0.5.1 « La lisière du relais » :
forêt humide réaliste, sols Terrain3D recomposés, conifères en cartes alpha,
rochers moussus, bois morts, fougères et graminées Poly Haven CC0, ciel HDRI
brumeux et première infrastructure industrielle abandonnée originale
(**Station 07**, ancienne station de pompage envahie par la végétation).
Aucun commit, push ou merge n'a été effectué.

## 1. Préservation et espace de travail

- **Sauvegarde vérifiée** : `Sauvegardes-Ostravon/first-playable-v051-pre-vslice01-20261219/`
  — copie intégrale du worktree source (5 754 fichiers, 1,15 Go), 0 écart SHA-256,
  19 fichiers suivis modifiés + 300 entrées non suivies, `untracked-files.zip`
  relu (300/300 entrées, CRC OK), `tracked-local-changes.patch` réversible
  (`git apply --reverse --check` = 0). Voir `VERIFY.json`, `VERIFY.txt`, `RESTORE.md`.
- **Copie de développement isolée** : `Jeux vidéo/_worktrees/ostravon-vs01-env/`,
  créée depuis la sauvegarde vérifiée ; 5 754/5 754 fichiers identiques au source,
  0 écart SHA-256. Elle contient réellement la V0.5.1 non commitée (HEAD
  `a8121a8`, branche `integration/first-playable-v0.4`, 19 suivis modifiés +
  300 non suivis). Le worktree source n'a pas été modifié.
- **Sessions** : le processus Godot V0.5.1 déjà ouvert n'a pas été arrêté.

## 2. Direction artistique et résultat

| Part | Intention | Réalisation dans le First Playable |
| --- | --- | --- |
| 50 % forêt naturelle humide | Canopée, sous-bois dense, sol forestier sombre, passages entre rochers | 53 conifères en cartes alpha (`Vs01Forest`), 20 jeunes arbres (conifères et bouleaux), 338 pins décoratifs lointains convertis en conifères en cartes, 377 fougères Poly Haven réelles, 240 graminées, 96 orties, 176 coussins de mousse, 19 gros rochers moussus + 72 galets, 4 troncs morts et 3 lots de branches mortes. Sentier réduit à 1,0–1,55 m de terre humide sinueuse. Canopée et ombres portées réelles. |
| 40 % vallée industrielle | Infrastructure lourde lisible, rouille, béton, tuyauterie | **Station 07** : portique acier à deux travées dont une affaissée, poutres IPN, bardage ondulé lacunaire, toiture éventrée, passerelle caillebotis, garde-corps, escalier métallique, pipe de process Ø 36 cm avec coude et vanne, câbles affaissés, boîtier électrique « DANGER », enseigne « STATION 07 », dalle béton sur semelles profondes, marches d'accès, 3 barils `barrel_03`. |
| 10 % civilisation futuriste abandonnée | Trace technologique morte, intégrée à la nature | Voyant ambré du boîtier, signalétique industrielle, réseau de câbles et tuyauterie, plateforme technique ; pas de nouveau système de gameplay ni de laboratoire séparé. |

- La station est placée à **world (−12, 35,5)**, dans une clairière de terre
  humide ouverte à l'ouest du sentier (repère : spawn world (0, 12)). Le terrain
  de `terrain3d_builder.gd` peint une approche boueuse depuis le sentier et une
  clairière irrégulière autour de la station. Aucun arbre récoltable, aucune
  ressource d'ouverture et aucune pinède d'Edge n'est déplacé : la station est
  dimensionnée et validée pour rester hors de leurs empreintes.
- Le sentier principal n'est plus un large ruban : `_weights_at` trace un
  cœur de terre humide de 1,0–1,55 m, des flaques/bourbiers irréguliers et une
  roche lichénée sur les pentes. Les textures 2K sont `forest_leaves_02`
  (litière moussue), `mud_forest` (terre humide) et `mossy_rock` (roche).

## 3. Architecture technique : décoratif vs récoltable

- **Arbres récoltables inchangés** : 68 `PhysicalTimber` dans `Resources`
  (48 historiques 3101..3148 + 20 `edge_pine_00..19` 3149..3168), contrats
  `tree-v1`, identifiants de stock, collisions, abattage, sciage et ramassage
  conservés. Les 29 ressources d'ouverture, recettes, sac 20 kg, inventaire,
  construction, marchand et interactions FPS/TPS ne sont pas modifiés.
- **Couche décorative distincte** : `Vs01Forest` (`tree_role =
  "decorative_visual"`, `harvest_contract = ""`) expose
  `decorative_tree_records` (id `vs01_fir_*` / `vs01_young_tree_*`, espèce,
  maillage, position, échelle, `convertible = true`). Aucun de ces nœuds n'est
  un `PhysicalTimber` ; leurs collisions sont de simples boîtes dans
  `Vs01Colliders`. Cette séparation est le point d'entrée explicite d'une
  conversion future en arbre récoltable.
- **Pins décoratifs du manifeste** : les 338 pins décoratifs de `Vegetation`
  (hors 42 convertis en timber) sont dessinés par `vegetation_builder.gd` avec
  `conifers.glb` (LOD0 sous 48 m du spawn, LOD1 au-delà), groupés par cellule
  de 64 m ; les noms `pine_<variante>_<cx>_<cz>_<lod>_tree` conservent le
  comptage historique (338) et les tests existants.
- **Couvert masquable** : `Vs01GroundCover` stocke `cover_local`, `cover_roots`
  et `cover_hidden` par lot. `WorldLabV02._sync_floor_cover` réconcilie
  désormais `ForestFloor` **et** `Vs01GroundCover` : les vraies fougères,
  graminées, orties et mousses sont masquées sous les fondations/planchers et
  restaurées à l'identique au démontage (test fenêtré avec lecture réelle des
  tampons MultiMesh).
- **Fichiers modifiés** : `labs/world_lab_v02/world_lab_v02.gd` (montage VS01 +
  réconciliation du couvert), `world_lab_v02.tscn` (6 chemins de textures de
  terrain), `terrain3d_builder.gd` (palette, sentier étroit, approche/clairière,
  bruit de transition), `vegetation_builder.gd` (pins en cartes), `forest_edge.gd`
  (anciennes frondes procédurales remplacées par des graminées fines ; les
  vraies fougères sont dans `Vs01GroundCover`), `forest_edge.gdshader` (assombri),
  `labs/world_lab_v02/terrain3d_data/*.res` (contrôles reconstruits, hauteurs
  inchangées).
- **Nouveaux fichiers de jeu** : `labs/world_lab_v02/vs01_environment.gd`,
  `assets/environment/vs01/**`, `tools/environment/vs01/**`,
  `tools/world_lab_v02/{capture_vs01_environment,measure_vs01_environment,record_vs01_walk}.gd`,
  `tests/vs01_environment_test.gd` (inscrit dans `tests/scenarios.txt`).
- **Modes préservés** : `--v05-opening`, `--legacy-opening`, sandbox et réseau ne
  montent aucun nœud `Vs01*` et gardent leur ciel procédural, leur éclairage et
  leurs arbres. Les textures de terrain et les contrôles vivent dans les données
  partagées `world_lab_v02` ; les hauteurs restent identiques.

## 4. Pipeline Blender automatisé et reproductible

Scripts versionnés dans `tools/environment/vs01/` (Blender 5.3.0 en
`-b --python`, Python 3.12) :

| Étape | Script | Sortie |
| --- | --- | --- |
| Téléchargement CC0 + manifeste SHA-256 | `download_polyhaven.py` | `Assets-Ostravon/VS01/sources/polyhaven/**`, `polyhaven_manifest.json` (0,99 Go, 40 assets) |
| Cartes alpha de rameaux de sapin | `make_fir_cards.py` | `runtime/materials/fir_cards/fir_cards_rgba.png` (atlas 1024 RGBA, 4 rameaux) |
| Copies 1K matériaux kit + écorce | `make_material_copies.py`, `make_fir_bark_copies.py` | `runtime/materials/<id>/*_1k.jpg` |
| Import, normalisation, décimation, UV/normales, collisions, GLB, aperçus | `blender_pipeline.py -- --plan pipeline_plan.json` | 9 packs nature (fougères, sous-bois, roches, bois mort, baril, tuyaux, jeunes arbres, conifères décimés de référence, bouleau) + `vs01_pipeline_manifest.json` |
| Conifères jouables en cartes alpha | `build_card_conifers.py` | `runtime/trees/conifers/conifers.glb` (6 maillages, 250–1 350 triangles, 1 024–1 350 cartes) + `conifers_manifest.json` |
| Kit industriel original + Station 07 | `build_industrial_kit.py` | `runtime/industrial/kit/industrial_kit.glb` (18 pièces), `industrial_ruin.glb` (9 groupes, **55 816 triangles**, 12 boîtes de collision), aperçus, manifestes |
| Reconstruction Terrain3D | `rebuild_terrain_vs01.gd` | `terrain3d_data/*.res` (palette + sentier/clairière) |
| Documentation | `build_asset_docs.py` | `docs/VS01_ASSET_LIBRARY.md`, provenance assainie, `RUNTIME_SHA256SUMS.txt` |

- **Originaux conservés** hors dépôt dans `Assets-Ostravon/VS01/sources/` ;
  versions optimisées dans `Assets-Ostravon/VS01/runtime/` et seules les
  versions utiles au jeu dans `prototypes/fps-sandbox/assets/environment/vs01/`
  (8 GLB, ≈ 141 Mo, plus ciel HDRI, textures de terrain et manifestes). Les
  échecs réseau ou de vérification de taille/MD5 sont bloquants.
- **Décision technique conifères** : la décimation directe de `fir_tree_01`
  (0,5–4,2 M de triangles, aiguilles en géométrie) donnait des arbres squelettiques.
  Les conifères livrés sont donc construits à partir de quatre rameaux de son
  atlas CC0 détourés en cartes alpha (matte par contraste local), sur un tronc
  effilé et des étages de cartes retombantes repliées. Le pipeline conserve
  néanmoins les maillages décimés de référence dans la bibliothèque.
- **Rendu Godot** : matériau `M_VS01_FirNeedles` importé en `BLEND`, converti au
  chargement en `ALPHA_SCISSOR` double face (seuil 0,38) pour un tri correct en
  MultiMesh ; les collisions sont des boîtes simplifiées, les LOD lointains des
  conifères sont choisis à la construction des lots.

## 5. Validation

- **Sauvegarde/copie** : 0 écart SHA-256 (5 754 fichiers), patch source réversible.
- **Régression headless Godot 4.7.2** : 23 suites numériques concernées
  (10 suites de support récolte/inventaire/profils/contrats, 12 suites First
  Playable V0.5/V0.5.1, nouvelle suite `vs01_environment_test`) = **1 236
  vérifications, 0 échec** ; `forest_edge_test` : `PASS=true` (68 arbres,
  3 205 plantes, 116 lots). Détail : `docs/vs01-environment-captures/measurement/regression-summary.txt`.
- **Rendu réel D3D12 Forward+ fenêtré** : `vs01_environment_test` **34/34** et
  `first_playable_v051_lisiere_test` **52/52**, 0 échec (lecture réelle des
  tampons MultiMesh de masquage/restauration comprise).
- **Modes** : `vs01_environment_test -- --v05-opening` et `-- --legacy-opening`
  = 9/9 chacun (aucun nœud VS01, ciel procédural conservé) ; les tests de modes
  V0.5.1 passent (52/52 headless, 516 vérifications de modes préservées dans la
  campagne précédente).
- **Nouveau test VS01** : 53 conifères + 20 jeunes arbres avec rôles/contrats
  décoratifs, 377 fougères réelles, 889 plantes de couvert, 19 gros rochers,
  72 galets, forêt d'arbres récoltables hors emprise de la station, emplacements
  de ressources non avalés par les collisions, palette Terrain3D, HDRI
  `misty_pines`, collision de station et réconciliation du couvert.

## 6. Performances — RTX 5070, 1920 × 1080, Forward+, vsync désactivée

Protocole identique avant/après avec `tools/world_lab_v02/measure_vs01_environment.gd`
(exécuté aussi sur le worktree source V0.5.1 intact) : 150 images d'échauffement,
75 images de stabilisation puis 480 images mesurées par parcours ; 4 parcours
déterministes (sentier, lisière, refuge, ouverture station). JSON :
`docs/vs01-environment-captures/measurement/`.

| Parcours | V0.5.1 médiane / p95 ms | VS01 médiane / p95 ms | Draws V0.5.1 → VS01 | Primitives V0.5.1 → VS01 | FPS p95 bas VS01 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Sentier | 2,196 / 2,498 | **2,696 / 3,028** | 715 → 868 | 1 925 641 → 1 711 788 | 330 |
| Lisière | 1,916 / 2,198 | **2,662 / 3,036** | 399 → 734 | 1 295 114 → 1 628 332 | 329 |
| Refuge | 1,921 / 2,181 | **1,947 / 2,283** | 584 → 615 | 1 338 040 → 1 022 873 | 438 |
| Ouverture station | 2,326 / 2,644 | **2,549 / 2,890** | 394 → 603 | 1 416 113 → 1 350 298 | 346 |

- **Temps de chargement** (menu → scène + 24 images) : V0.5.1 8,77 s → VS01
  **13,67 s** (+4,9 s), dû au chargement/décodage des 2K des packs nature.
- **Mémoire vidéo** : 972,6 Mo → **2 329,2 Mo** ; textures 601,9 → 1 912,4 Mo ;
  buffers 53,2 → 65,8 Mo. Les textures 2K sont conservées pour la qualité des
  gros plans ; aucune compression destructive n'a été ajoutée au détriment du rendu.
- **Lecture** : le surcoût de frame time est de +0,03 à +0,75 ms selon le parcours ;
  le p95 le plus défavorable reste 3,04 ms (**≈ 329 FPS**), très au-dessus de la
  cible 60 FPS (16,7 ms). Les primitives baissent sur sentier/refuge grâce aux
  pins en cartes, tandis que les appels de dessin augmentent avec les lots réels.
  Aucun réglage global de qualité n'a été modifié.

## 7. Captures 1920 × 1080 et vidéo de marche

- `docs/vs01-environment-captures/captures/` (13 PNG 1920 × 1080, HUD masqué sur
  les prises libres) : `01-depart-fps`, `02-depart-tps`, `03-trail-fps`,
  `04-undergrowth`, `05-ground-close`, `06-rocks`, `07-ferns`, `08-station-fps`,
  `09-station-approach-fps`, `10-canopy`, `11-aerial`, `12-station-front`,
  `13-station-portrait`.
- `docs/vs01-environment-captures/walk-vs01.mp4` : **48,0 s**, 1920 × 1080,
  60 i/s, H.264 High, 2 880 images, 83,3 Mo. Marche réelle par entrées
  `InputMap` (aucune téléportation) : panoramique au départ, sentier boueux,
  arrêt sous-bois, approche de la station, inspection de la façade, passage TPS
  et pas de côté, retour par l'approche, arrêt canopée, reprise du sentier,
  panoramique final vers la canopée.
- Inspection visuelle itérative : les premières captures ont révélé un sol
  surexposé, des fougères procédurales en « drapeaux » et une station en conflit
  avec des pins récoltables ; le ciel/exposition (AgX, HDRI 0,62, exposition
  0,78), les plantes procédurales (graminées fines, vraies fougères en couche
  dédiée) et l'emplacement de la station (ouverte à l'ouest, hors arbres
  récoltables) ont été corrigés avant les prises finales.
- **Archive de revue** : `Sauvegardes-Ostravon/vs01-review-20261219/OSTRAVON_VS01_REVIEW.zip`
  — 535 Mo environ, 302 entrées (captures, vidéo, mesures, vérifications,
  12 fichiers modifiés + 249 ajoutés par la mission), CRC vérifié. Manifeste :
  `REVIEW_MANIFEST.json` ; empreinte SHA-256 : `REVIEW_SHA256.txt`.

## 8. Limites et points à valider par Scott

- **Qualité artistique** : non déclarée validée ; les captures et la vidéo
  attendent le retour humain de Scott. Les concepts A/B n'ont pas été retrouvés
  comme fichiers locaux identifiables dans le workspace ; la direction écrite
  (50/40/10) a servi de référence.
- **Chargement/VRAM** : +4,9 s et +1,36 Go de VRAM par rapport à V0.5.1 ; aucune
  cible de chargement n'était fixée, la cible 60 FPS est largement tenue.
- **Conifères** : les cartes alpha donnent une silhouette dense et naturelle à
  distance de jeu, mais les rameaux isolés restent stylisés en extrême gros plan.
- **Station 07** : la dalle est surélevée de 0,55 m au-dessus du terrain local
  avec marches d'accès et semelles profondes ; aucune quête, aucun butin et aucun
  système de progression n'y sont rattachés (conformément au périmètre).
- **Anciens modes** : la palette Terrain3D partagée et le tracé du sentier sont
  mis à jour pour tous les modes qui chargent `world_lab_v02.tscn` ; leur
  éclairage, leur ciel, leurs végétations et leurs règles restent inchangés.
- **Non mesuré** : autres GPU, autres résolutions, chauffe prolongée, manette.
