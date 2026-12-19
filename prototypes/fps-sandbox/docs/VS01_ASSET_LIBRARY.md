# Ostravon VS01 — Bibliothèque de ressources naturelles et industrielles

> Généré le 2026-12-19 depuis les manifestes de provenance. Toutes les ressources Poly Haven sont sous **CC0 1.0 Universal** (domaine public) ; aucun contenu de licence incertain n'est intégré. Les fichiers sources lourds restent hors du dépôt Godot, sous `Assets-Ostravon/VS01/sources/` ; seules les versions optimisées sont versionnées dans `prototypes/fps-sandbox/assets/environment/vs01/`.

## Synthèse

- Téléchargement Poly Haven total : **1010.67 Mo** (budget initial 5 Go, largement respecté), 2K uniquement.
- Bibliothèque runtime (GLB, aperçus, manifestes) : **254.38 Mo** ; 9 packs de modèles nature, 18 pièces de kit industriel original, 1 station assemblée, 1 pack de conifères en cartes alpha.
- Copies runtime 1K des matériaux du kit : `Assets-Ostravon/VS01/runtime/materials/` ; les sources 2K restent dans `sources/polyhaven/textures/`.
- Textures de terrain 2K copiées dans le dépôt : `assets/environment/vs01/terrain/` (forêt, terre humide, roche lichénée).
- Ciel : HDRI Poly Haven `misty_pines` 2K (`assets/environment/vs01/sky/misty_pines_2k.hdr`).

## Modèles Poly Haven requis

### `fern_02` — Fern 02

- **URL** : https://polyhaven.com/a/fern_02 — **Auteur** : Rob Tuytel, Rico Cilliers — **Licence** : CC0 1.0
- **Source 2K** : 3.24 Mo ; SHA-256 du glTF source `50540d37531f93fd693d5340d5b3095c9d6d2834fa05c74bea797d54f290cb6a`.

| Maillage optimisé | Triangles (source → runtime) | Dimensions Blender X×Y×Z (m) | Matériaux | Collision |
| --- | ---: | --- | --- | --- |
| `fern_a` | 784 → 700 | 0.55 × 0.61 × 0.29 | fern_02 | aucune |
| `fern_b` | 2,384 → 1,500 | 0.99 × 0.90 × 0.43 | fern_02 | aucune |
| `fern_c` | 2,248 → 1,400 | 0.88 × 0.77 × 0.35 | fern_02 | aucune |
| `fern_d` | 816 → 720 | 0.57 × 0.59 × 0.21 | fern_02 | aucune |
| `fern_a` | 784 → 700 | 0.55 × 0.61 × 0.29 | fern_02 | aucune |
| `fern_b` | 2,384 → 1,500 | 0.99 × 0.90 × 0.43 | fern_02 | aucune |
| `fern_c` | 2,248 → 1,400 | 0.88 × 0.77 × 0.35 | fern_02 | aucune |
| `fern_d` | 816 → 720 | 0.57 × 0.59 × 0.21 | fern_02 | aucune |

- **Runtime** : `ferns.glb` — 5.31 Mo — SHA-256 `f20fc27c1018c0337debb92acb55706fe5a7ccf56faebc6e8cac394801a2aaa3`.

### `rock_moss_set_01` — Rock Moss Set 01

- **URL** : https://polyhaven.com/a/rock_moss_set_01 — **Auteur** : Kless Gyzen — **Licence** : CC0 1.0
- **Source 2K** : 3.11 Mo ; SHA-256 du glTF source `794beaf2f4dc0ab155114f286049dc912a8f3287520965ca8bf6bb0d821ae3e2`.

| Maillage optimisé | Triangles (source → runtime) | Dimensions Blender X×Y×Z (m) | Matériaux | Collision |
| --- | ---: | --- | --- | --- |
| `rock_moss_01` | 11,000 → 3,199 | 2.24 × 3.38 × 1.47 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_02` | 10,996 → 3,200 | 2.65 × 3.27 × 1.26 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_03` | 5,000 → 2,000 | 2.11 × 2.08 × 1.10 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_04` | 10,589 → 2,600 | 2.13 × 1.96 × 1.77 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_05` | 16,548 → 3,399 | 1.82 × 3.00 × 1.21 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_06` | 8,994 → 2,399 | 2.13 × 2.76 × 1.26 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_01` | 11,000 → 3,199 | 2.24 × 3.38 × 1.47 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_02` | 10,996 → 3,200 | 2.65 × 3.27 × 1.26 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_03` | 5,000 → 2,000 | 2.11 × 2.08 × 1.10 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_04` | 10,589 → 2,600 | 2.13 × 1.96 × 1.77 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_05` | 16,548 → 3,399 | 1.82 × 3.00 × 1.21 | rock_moss_set_01 | boîte simplifiée |
| `rock_moss_06` | 8,994 → 2,399 | 2.13 × 2.76 × 1.26 | rock_moss_set_01 | boîte simplifiée |

- **Runtime** : `rocks.glb` — 39.17 Mo — SHA-256 `68ee3f98703cc6c215d7af65d5523e7fd84cbbdb1c6944b3b622609c2e0cc09f`.

### `rock_face_02` — Rock Face 02

- **URL** : https://polyhaven.com/a/rock_face_02 — **Auteur** : Dario Barresi, Rico Cilliers — **Licence** : CC0 1.0
- **Source 2K** : 10.59 Mo ; SHA-256 du glTF source `532c5662536c59dde08e1ab3e0985addcf555d7c6bd9c4ee6957c6e5a7c200c6`.

| Maillage optimisé | Triangles (source → runtime) | Dimensions Blender X×Y×Z (m) | Matériaux | Collision |
| --- | ---: | --- | --- | --- |
| `rock_face_02` | 29,566 → 4,499 | 2.71 × 2.14 × 2.48 | rock_face_02 | boîte simplifiée |
| `rock_face_02` | 29,566 → 4,499 | 2.71 × 2.14 × 2.48 | rock_face_02 | boîte simplifiée |

- **Runtime** : `rocks.glb` — 39.17 Mo — SHA-256 `68ee3f98703cc6c215d7af65d5523e7fd84cbbdb1c6944b3b622609c2e0cc09f`.

### `barrel_03` — Barrel 03

- **URL** : https://polyhaven.com/a/barrel_03 — **Auteur** : Serhii Khromov — **Licence** : CC0 1.0
- **Source 2K** : 1.98 Mo ; SHA-256 du glTF source `1e6540464ff0180bcefcac5b1e3df5a7e3e742f8b1ce0ce3662a3d670dba1e40`.

| Maillage optimisé | Triangles (source → runtime) | Dimensions Blender X×Y×Z (m) | Matériaux | Collision |
| --- | ---: | --- | --- | --- |
| `barrel_03` | 1,473 → 1,473 | 0.63 × 0.64 × 0.93 | barrel_03 | boîte simplifiée |
| `barrel_03` | 1,473 → 1,473 | 0.63 × 0.64 × 0.93 | barrel_03 | boîte simplifiée |

- **Runtime** : `barrel.glb` — 1.98 Mo — SHA-256 `188a8475c93ba826da0373f3178cc1e3aba9fb91dede789e97fc2b7f4974f1e0`.

## Modèles CC0 complémentaires

| Asset | Auteur | URL | Licence | Source 2K | Sorties runtime | Triangles runtime | Matériaux | Poids runtime |
| --- | --- | --- | --- | ---: | --- | ---: | --- | ---: |
| `fir_tree_01` | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/fir_tree_01 | CC0 1.0 | 486.61 Mo | `conifers.glb` : `fircard_a_lod0` (1344), `fircard_a_lod1` (332), `fircard_b_lod0` (1218), `fircard_b_lod1` (300), `fircard_c_lod0` (1608), `fircard_c_lod1` (348) | 5150 | M_VS01_FirBark, M_VS01_FirNeedles | 3.26 Mo + cartes alpha `fir_cards_rgba.png` |
| `fir_sapling_medium` | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/fir_sapling_medium | CC0 1.0 | 83.46 Mo | `fir_young_a_lod0`, `fir_young_a_lod1`, `fir_young_b_lod0`, `fir_young_b_lod1`, `fir_young_c_lod0`, `fir_young_c_lod1`, `fir_young_a_lod0`, `fir_young_a_lod1`, `fir_young_b_lod0`, `fir_young_b_lod1`, `fir_young_c_lod0`, `fir_young_c_lod1` | 59798 | fir_sapling_medium_branches, fir_sapling_medium_branches_dead, fir_sapling_medium_twigs | 95.38 Mo |
| `tree_small_02` | Rico Cilliers | https://polyhaven.com/a/tree_small_02 | CC0 1.0 | 109.99 Mo | `birch_young_lod0`, `birch_young_lod1`, `birch_young_lod0`, `birch_young_lod1`, `birch_young_lod0`, `birch_young_lod1` | 257310 | tree_small_02_branches, tree_small_02_leaves, tree_small_02_trunk | 125.63 Mo |
| `grass_medium_01` | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/grass_medium_01 | CC0 1.0 | 7.62 Mo | `grass_large_a`, `grass_large_b`, `grass_mid_a`, `grass_mid_b`, `grass_tall_a`, `grass_tall_b`, `grass_tall_c`, `grass_large_a`, `grass_large_b`, `grass_mid_a`, `grass_mid_b`, `grass_tall_a`, `grass_tall_b`, `grass_tall_c` | 10478 | grass_medium_01 | 40.80 Mo |
| `shrub_01` | Rico Cilliers | https://polyhaven.com/a/shrub_01 | CC0 1.0 | 10.26 Mo | — | 0 | — | 0.00 Mo |
| `nettle_plant` | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/nettle_plant | CC0 1.0 | 5.81 Mo | `nettle_tall_a`, `nettle_medium_a`, `nettle_tall_a`, `nettle_medium_a` | 4800 | nettle_plant | 40.80 Mo |
| `moss_01` | Rob Tuytel | https://polyhaven.com/a/moss_01 | CC0 1.0 | 3.11 Mo | `moss_tall_a`, `moss_b`, `moss_tall_a`, `moss_b` | 80 | moss_01 | 40.80 Mo |
| `dead_tree_trunk` | Rob Tuytel | https://polyhaven.com/a/dead_tree_trunk | CC0 1.0 | 10.77 Mo | `dead_trunk_thin`, `dead_trunk_thin` | 6398 | dead_tree_trunk | 63.11 Mo |
| `dead_tree_trunk_02` | Jenelle van Heerden, Rico Cilliers | https://polyhaven.com/a/dead_tree_trunk_02 | CC0 1.0 | 12.73 Mo | `dead_trunk_thick`, `dead_trunk_thick` | 8400 | dead_tree_trunk_02 | 63.11 Mo |
| `dry_branches_medium_01` | Rico Cilliers | https://polyhaven.com/a/dry_branches_medium_01 | CC0 1.0 | 10.30 Mo | `dead_branch_a`, `dead_branch_b`, `dead_branch_c`, `dead_branch_a`, `dead_branch_b`, `dead_branch_c` | 7596 | dry_branches_medium_01 | 63.11 Mo |
| `rock_07` | Jenelle van Heerden | https://polyhaven.com/a/rock_07 | CC0 1.0 | 6.02 Mo | `rock_07`, `rock_07` | 3200 | rock_07 | 39.17 Mo |
| `rock_09` | Jenelle van Heerden | https://polyhaven.com/a/rock_09 | CC0 1.0 | 5.55 Mo | `rock_09`, `rock_09` | 2398 | rock_09 | 39.17 Mo |
| `boulder_01` | Rico Cilliers | https://polyhaven.com/a/boulder_01 | CC0 1.0 | 12.91 Mo | `boulder_01`, `boulder_01` | 53222 | boulder_01 | 39.17 Mo |
| `modular_industrial_pipes_01` | Jorge Camacho | https://polyhaven.com/a/modular_industrial_pipes_01 | CC0 1.0 | 15.85 Mo | `ref_pipe_straight`, `ref_pipe_elbow`, `ref_pipe_bend`, `ref_pipe_branch`, `ref_pipe_valve`, `ref_pipe_straight`, `ref_pipe_elbow`, `ref_pipe_bend`, `ref_pipe_branch`, `ref_pipe_valve` | 10110 | modular_industrial_pipes_01_group01, modular_industrial_pipes_01_group02 | 31.13 Mo |

Le conifère `fir_tree_01` source compte 0,5 à 4,2 M de triangles par variante ; sa décimation naïve détruisait les aiguilles. Le pipeline a donc isolé quatre rameaux de son atlas de branches (CC0) en cartes alpha (matte par contraste local), puis construit des conifères à tronc effilé et étages de cartes retombantes. Détails : `vs01/provenance/conifers_manifest.json` et `tools/environment/vs01/build_card_conifers.py`.

## Textures Poly Haven

| Asset | Rôle | Auteur | URL | Licence | Résolution | Cartes 2K | Poids source | SHA-256 carte diffuse |
| --- | --- | --- | --- | --- | --- | --- | ---: | --- |
| `forest_leaves_02` | Sol forestier principal (Terrain3D, 2K) | Rob Tuytel | https://polyhaven.com/a/forest_leaves_02 | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 5.14 Mo | `9c38b2b151a0415457a6914966422cfca5a546c94674442e5395e0b1e908a196` |
| `forest_leaves_04` | Réserve bibliothèque (litière sèche) | Rob Tuytel | https://polyhaven.com/a/forest_leaves_04 | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 5.18 Mo | `a4f964eb32909ef9b41dbf4000bde142995711b7b755850f6523eb4d99c4a5d4` |
| `roots` | Réserve bibliothèque (racines, terre humide) | Dario Barresi, Dimitrios Savva | https://polyhaven.com/a/roots | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 13.38 Mo | `45f2bce14592e5c1794b128a3992f18ab63a37e4b81fcb823f18094d8537d784` |
| `forest_floor` | Réserve bibliothèque (litière + gravier) | eye-candy.xyz | https://polyhaven.com/a/forest_floor | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 15.91 Mo | `308bc5f916dcc113bf276cbfdc411bed48b6a9ce5e3bc0c228faa3d54acf125d` |
| `metal_plate_02` | Kit industriel — matériau galvanisé 1K runtime | Rob Tuytel | https://polyhaven.com/a/metal_plate_02 | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 7.92 Mo | `2bf77bbcf18c862bf1e1501d1953ce9d511e80df6305b46e2f38b788bd37b581` |
| `rusty_painted_metal` | Kit industriel — bardage peint rouillé 1K runtime | Amal Kumar | https://polyhaven.com/a/rusty_painted_metal | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 6.13 Mo | `883118fafabb56304f9e33ea2da3c183379b1c1b1c5a4702fdc335b0cf84614f` |
| `rusty_metal_03` | Kit industriel — acier rouillé, IPN, tuyaux 1K runtime | Amal Kumar | https://polyhaven.com/a/rusty_metal_03 | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 8.41 Mo | `7bd898b6218ab9fb9ddbe07fa7706efb761552252f3e0dc78798b03fef2b2fa2` |
| `brown_mud_leaves_01` | Réserve / variation terre humide | Rob Tuytel | https://polyhaven.com/a/brown_mud_leaves_01 | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 14.99 Mo | `29c997d77f56e4ea16d3e998a306be0c17fddb28ab4822657c7cd8249040ffda` |
| `forest_ground_05` | Réserve bibliothèque (sol forestier nu) | Charlotte Baglioni | https://polyhaven.com/a/forest_ground_05 | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 11.45 Mo | `5a626d6512200a868a0c03bad046076ff07c60ab8ead6f4af9d5fa82c1bc09c6` |
| `gravel_floor` | Réserve bibliothèque (gravier) ; copie 1K kit | Jenelle van Heerden, Matterfield | https://polyhaven.com/a/gravel_floor | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 16.65 Mo | `98d19a873c896682fa1c2d5257262fde7630c8e0b5079485c7ca0a4e8738c42b` |
| `concrete_floor_worn_001` | Kit industriel — béton vieilli 1K runtime | Dimitrios Savva, Rico Cilliers | https://polyhaven.com/a/concrete_floor_worn_001 | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 2.55 Mo | `e29b45cdcd6d02fae3c087c456196ffa750779a9b62e7071aa3831dc322a0cc4` |
| `corrugated_iron` | Kit industriel — bardage et toiture ondulés 1K runtime | Jenelle van Heerden, Dimitrios Savva | https://polyhaven.com/a/corrugated_iron | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 8.30 Mo | `d904c2f294c0c8f0f198e115517fcdd6fc3a314d28c10e69881eac2890f028df` |
| `metal_plate` | Kit industriel — plaques sombres 1K runtime | Rob Tuytel | https://polyhaven.com/a/metal_plate | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 9.71 Mo | `864c9a653acd1f5034c9bbe7f955b18cc9687a81bbdfa805e7a2319939676910` |
| `mud_forest` | Terre humide du sentier étroit et de la clairière (Terrain3D, 2K) | eye-candy.xyz | https://polyhaven.com/a/mud_forest | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 13.87 Mo | `6726cf9ad9b1be9bf284c629dd95d732527b18fc92be06ae9093a96a68f77628` |
| `mossy_rock` | Roche lichénée des pentes et affleurements (Terrain3D, 2K) | Rob Tuytel | https://polyhaven.com/a/mossy_rock | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 12.41 Mo | `98ecbd1d19953433f5909b79958992b1da2b45addbee772d1d4c27287f368499` |
| `rocky_trail_02` | Réserve bibliothèque (terre caillouteuse) | Amal Kumar | https://polyhaven.com/a/rocky_trail_02 | CC0 1.0 | 2048 × 2048 | arm, diffuse, normal_gl, displacement | 14.15 Mo | `d755ac6c70729afce6bb78b9a265d16bdf599ece64f4f079d681433e77bb24a9` |

Chaque entrée `sources/polyhaven/textures/<id>/` contient les cartes 2K originales (diffuse, normale GL, ARM — AO/Rugosimétrie/Métal — et déplacement) ; les SHA-256 de tous les fichiers sont dans `vs01/provenance/polyhaven_manifest.json`. Les copies runtime 1K du kit sont dans `runtime/materials/<id>/` (poids et SHA-256 dans `RUNTIME_SHA256SUMS.txt`).

## HDRI

| Asset | Rôle | Auteur | URL | Licence | Résolution | Poids | SHA-256 |
| --- | --- | --- | --- | --- | --- | ---: | --- |
| `misty_pines` | Ciel du First Playable V0.5.1 (PanoramaSkyMaterial) | Greg Zaal | https://polyhaven.com/a/misty_pines | CC0 1.0 | 2048 × 1024 HDR | 6.72 Mo | `3fcc1574bd6b07bddc2c946a7025d47d48aa4ec84e8454b1ffb22c0c996ec5b3` |
| `mossy_forest` | Alternative bibliothèque | Greg Zaal | https://polyhaven.com/a/mossy_forest | CC0 1.0 | 2048 × 1024 HDR | 7.25 Mo | `eac287225a8d012f9dabf706aa4dd411340f681122c66ae88cf3484fbc716080` |

## Kit industriel original (géométrie Ostravon, textures CC0)

`industrial_kit.glb` — 6.54 Mo — SHA-256 `c2bc1f430ae9d8880ffe53c9073057154e9ed53352980ae61b03037b84e358c4` — 18 pièces. Origines et dimensions en mètres ; collisions : `industrial_kit_collision.glb`.

| Pièce | Rôle | Dimensions (m) | Triangles | Matériaux | Collision (m) |
| --- | --- | --- | ---: | --- | --- |
| `ipn_beam_3m` — Poutre IPN 3 m | structure | 3.00 × 0.13 × 0.26 | 324 | M_VS01_RustSteel | 3.00 × 0.13 × 0.26 |
| `ipn_beam_6m` — Poutre IPN 6 m | structure | 6.00 × 0.13 × 0.26 | 324 | M_VS01_RustSteel | 6.00 × 0.13 × 0.26 |
| `angle_profile_3m` — Cornière acier 3 m | profile | 3.00 × 0.10 × 0.10 | 216 | M_VS01_Galvanized | 3.00 × 0.10 × 0.10 |
| `square_tube_2m` — Tube carré 2 m | profile | 2.00 × 0.08 × 0.08 | 108 | M_VS01_Galvanized | 2.00 × 0.08 × 0.08 |
| `flat_bar_2m` — Plat acier 2 m | profile | 2.00 × 0.02 × 0.18 | 108 | M_VS01_Galvanized | 2.00 × 0.02 × 0.18 |
| `industrial_post_4m` — Poteau industriel 4 m | structure | 0.42 × 0.42 × 4.01 | 684 | M_VS01_PaintedRust, M_VS01_Galvanized | 0.42 × 0.42 × 4.00 |
| `guardrail_2m` — Garde-corps 2 m | safety | 2.10 × 0.14 × 1.11 | 972 | M_VS01_Galvanized | 2.00 × 0.12 × 1.10 |
| `catwalk_grating_2m` — Caillebotis 2 × 1 m | walkway | 3.02 × 1.00 × 0.09 | 2,484 | M_VS01_Galvanized | 2.00 × 1.00 × 0.10 |
| `walkway_deck_2m` — Passerelle tôlé 2 × 1 m | walkway | 2.00 × 1.00 × 0.10 | 1,728 | M_VS01_Galvanized, M_VS01_RustSteel | 2.00 × 1.00 × 0.10 |
| `pipe_straight_3m` — Tuyau droit 3 m (Ø 220) | piping | 3.00 × 0.31 × 0.31 | 548 | M_VS01_RustSteel | 3.00 × 0.32 × 0.32 |
| `pipe_elbow_90` — Coude 90° (R 500, Ø 220) | piping | 0.76 × 0.22 × 0.77 | 720 | M_VS01_RustSteel | 0.75 × 0.32 × 0.75 |
| `siding_panel_2m` — Panneau de bardage ondulé 2 × 1,8 m | cladding | 2.00 × 0.02 × 1.80 | 588 | M_VS01_Corrugated | 2.00 × 0.12 × 1.80 |
| `concrete_plinth` — Support béton 1,2 × 1,2 × 0,7 m | foundation | 1.20 × 1.20 × 0.70 | 108 | M_VS01_ConcreteWorn | 1.20 × 1.20 × 0.70 |
| `concrete_footing` — Semelle béton 1,6 × 1,6 × 1 m | foundation | 1.60 × 1.60 × 1.00 | 108 | M_VS01_ConcreteWorn | 1.60 × 1.60 × 1.00 |
| `cable_run_4m` — Nappe de câbles 4 m (affaissement 0,5 m) | electrical | 4.01 × 0.04 × 0.53 | 976 | M_VS01_CableRubber | 4.00 × 0.09 × 0.55 |
| `electrical_box` — Boîtier électrique avec voyant | electrical | 0.84 × 0.46 × 1.69 | 1,096 | M_VS01_PaintedRust, M_VS01_DarkPlate, M_VS01_Galvanized, M_VS01_CabinetGlass, M_VS01_AmberLamp, M_VS01_RustSteel | 0.86 × 0.44 × 1.72 |
| `walkway_step` — Marche de passerelle 0,9 m | walkway | 0.90 × 0.28 × 0.06 | 648 | M_VS01_Galvanized, M_VS01_RustSteel | 0.90 × 0.30 × 0.06 |
| `roof_sheet_2m` — Tôle de couverture ondulée 2 × 2,4 m | cladding | 2.00 × 2.40 × 0.02 | 524 | M_VS01_Corrugated | 2.00 × 2.40 × 0.10 |

## Infrastructure assemblée — Station 07

`industrial_ruin.glb` — **55,816 triangles**, 8.48 Mo, SHA-256 `825dbd1a060b43b5618dfe3dcc074965aa61eb26e79095a51d997c62acd86c4c`. Emprise 12 × 8 m, hauteur 6.6 m, 12 boîtes de collision. Aperçu : `vs01/provenance` et `runtime/industrial/ruin/preview.png`.

| Groupe de maillage | Triangles | Matériaux |
| --- | ---: | --- |
| `ruin_ConcreteWorn` | 1,080 | M_VS01_ConcreteWorn |
| `ruin_PaintedRust` | 12,224 | M_VS01_PaintedRust, M_VS01_Galvanized, M_VS01_DarkPlate, M_VS01_CabinetGlass, M_VS01_AmberLamp, M_VS01_RustSteel |
| `ruin_RustSteel` | 8,284 | M_VS01_RustSteel |
| `ruin_Corrugated` | 5,904 | M_VS01_Corrugated |
| `ruin_Galvanized` | 18,304 | M_VS01_Galvanized, M_VS01_RustSteel |
| `ruin_SafetyOrange` | 512 | M_VS01_SafetyOrange |
| `ruin_CableRubber` | 6,860 | M_VS01_CableRubber |
| `ruin_SignEnamel` | 2,540 | M_VS01_SignEnamel |
| `ruin_DarkPlate` | 108 | M_VS01_DarkPlate |

## Conifères en cartes alpha

`conifers.glb` — 3.26 Mo — SHA-256 `a92037c02d1c16bf73b066911e31b9e6b215fb791cd55a2e3740bccf73092ae0` ; atlas `fir_cards_rgba.png` SHA-256 `378524644ccb197869ca0a6a811bcb0842dddee2dabbbd402c7ae5ade62dda00`.

| Maillage | LOD | Triangles | Hauteur (m) | Étages | Cartes/étage |
| --- | ---: | ---: | ---: | ---: | ---: |
| `fircard_a_lod0` | 0 | 1344 | 15.5 | 28 | 7 |
| `fircard_a_lod1` | 1 | 332 | 15.5 | 15 | 4 |
| `fircard_b_lod0` | 0 | 1218 | 12.2 | 25 | 7 |
| `fircard_b_lod1` | 1 | 300 | 12.2 | 13 | 4 |
| `fircard_c_lod0` | 0 | 1608 | 17.8 | 30 | 8 |
| `fircard_c_lod1` | 1 | 348 | 17.8 | 16 | 4 |

## Ressources Erwan / E0.1–E0.2 explorées

Les travaux `Ostravon-env-e01` (E0.1 et E0.2) ont été inventoriés avant téléchargement : modèles Poly Haven 1K (`fern_02`, `grass_medium_01`, `rock_07`, `rock_09`, `boulder_01`, `modular_industrial_pipes_01`, `barrel_01`, `street_lamp_01`, etc.), HDRI `industrial_sunset_02`, textures ambientCG (asphalte, béton, gravier, métal, métal rouillé, acier peint, acier ondulé) et bibliothèque PBR E0.1. Aucun fichier n'a été copié sans vérification : les ressources finales ont été retéléchargées en 2K depuis Poly Haven avec manifeste et SHA-256, et le kit/la station ont été réécrits originalement dans Blender en s'inspirant du vocabulaire industriel E0.2 (bardage ondulé, acier peint/rouillé, passerelle, caillebotis, garde-corps, boîtier électrique, câbles).

## Fichiers de provenance

- `assets/environment/vs01/provenance/polyhaven_manifest.json` : URLs, auteurs, licences, SHA-256 de tous les fichiers sources.
- `.../vs01_pipeline_manifest.json` : triangles, dimensions, matériaux, collisions, SHA-256 des packs.
- `.../industrial_kit_manifest.json`, `.../industrial_ruin_manifest.json`, `.../conifers_manifest.json`.
- `.../RUNTIME_SHA256SUMS.txt` : empreintes de tous les fichiers runtime embarqués dans le dépôt.
- `.../SHA256SUMS.txt` : empreintes des fichiers d'assets du dossier `vs01/`.
