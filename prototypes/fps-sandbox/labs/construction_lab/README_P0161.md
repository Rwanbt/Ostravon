# Construction Lab — expérimentation P0.1.6.1 (raccords toiture, contrat V3, 9 bâtiments)

> **Statut : expérimental, non adopté, non commité.** P0.1.6.1 corrige les
> défauts visuels et de raccords relevés par Scott sur P0.1.6 (commit local de
> référence `8adfa29` sur `exp/construction-p016`). Le fichier
> `construction_profiles_axis_v1.json` (P0.1.5) et le fichier
> `construction_profiles_axis_v2_roof.json` (P0.1.6) restent **inchangés** ;
> la proposition V3 vit dans un nouveau fichier
> `construction_profiles_axis_v3_roof.json`. Aucun push, aucun merge, aucun
> asset définitif, aucune intégration B.2/B.3, aucune adoption.

## 1. Lancement

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$proj  = '<chemin>/Ostravon-construction-p016/prototypes/fps-sandbox'

# Scène de revue P0.1.6.1 (9 bâtiments, 212 pièces, 9 labels, caméra libre au départ)
& $godot --path $proj res://labs/construction_lab/construction_recette_p0161.tscn

# Tests headless (mêmes conventions que P0.1.4/P0.1.5/P0.1.6)
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p0161_test.gd
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_radial_v2_test.gd

# Rendu réel non-headless + captures PNG
& $godot --path $proj --script res://tests/construction_p0161_render_test.gd -- --outdir=<dossier absolu>
& $godot --path $proj --script res://tests/construction_radial_v2_render_test.gd -- --outdir=<dossier absolu>
```

Contrôles du lab : identiques à P0.1.4/P0.1.5/P0.1.6 — `Échap` souris
libre/capturée, `V` caméra libre / joueur FPS, `T` téléporte le joueur à la
caméra, `F3` ancres/pivots/collisions, `B` menu radial V2, `M` modes
(intelligent / grille / libre), `R` rotation, `Tab` ancre suivante,
molette/clic gauche pose, clic droit démontage ciblé, `1`–`9` premiers profils.
Le radial V2 affiche les 35 pièces de toiture V3 en sous-catégories
(Pentes, Demi-largeurs, Demi-portées, Débords, Faîtages, Pignons,
Rehausses, Charpente, Toits à pans, Noues & arêtiers, Finitions).

## 2. Causes racines mesurées avant correction (P0.1.6)

Les défauts relevés par Scott ne venaient pas uniquement des ancres. Mesures
exécutées dans `construction_p0161_test.gd` (section « root-cause measures ») :

| Défaut observé (P0.1.6) | Cause racine mesurée | Correction P0.1.6.1 |
| --- | --- | --- |
| Espace entre toiture et sommet des murs | Visuel en boîte pivotée au-dessus de la collision : écart vertical de **0,0257 m** (26°) et **0,0849 m** (45°) entre le bas de l'AABB visuel et le datum y=0 ; le visuel rentrait aussi de `t·sin(pitch)` sous l'égout | Visuel et collision générés depuis **les mêmes prismes** (`mesh_parts` + `convex_colliders`) ; plus d'écart de boîte pivotée |
| Dessus de mur non couvert | Aucun bandeau d'appui : le dessous incliné laissait un vide triangulaire au droit du mur/poutre | **Bandeau d'appui d'égout** (`eave_seat`, bande plate 0,28 m, ±0,14 m autour de l'axe d'appui) + **débord d'enveloppe 0,14 m** qui enveloppe le bord du mur ; `wall_support` reste au datum z=-1, y=0 |
| Raccords toiture / charpente | Chevrons non alignés sur le dessous de pente ; rôles toiture V3 non routés au factory ; `roof_riser` traité à tort comme toiture dans les joints | Ancres `deck_mount` alignées sur le dessous de pente ; routage complet des rôles V3 ; `roof_riser` classé structurel |
| Maison en L / T | Aucune pièce de noue ni de raccord : pentes croisées en boîtes, faîtières en croix | Ajout `roof_valley_2m_26/45` (ruban fin surélevé le long du creux), `roof_ridge_corner_26/45` (angle), `roof_ridge_tee_26/45` (T), `roof_ridge_end_26/45` (bout), `roof_gable_2m_26/45` |
| Finitions faîtage / rive | Faîtière en boîtes croisées formant épines ; pas de finition latérale | Faîtière en **prisme V plié** épousant les plans de pente ; `roof_rake_2m_26/45` (planche de rive hors-board) ; `roof_gable_mono_2m_26/45` + `roof_mono_riser_2m_26/45` pour monopente |
| Toit à quatre pans | Aucun profil | `roof_hip_2m_26/45` (coin de toit à pans) + `roof_hip_ridge_2m_26/45` (arêtier diagonal) |
| Jaune sur photos rapides | Overlay hover du lab, pas un matériau | Sans objet côté contrat |

Les joints structurels V3 restent bornés : bande 0,32 m et volume 0,12 m³ pour
toiture/toiture ; appui structurel autorisé si le datum d'appui est à ±0,08 m
ou le contact haut à ±0,20 m ; les pièces de finition (`roof_valley`,
`roof_hip_ridge`, `roof_ridge_tee/corner/end`, `roof_rake`) peuvent recouvrir
leurs pentes parentes dans la limite de 0,50 m³ ; les toits croisés de même
pente à 90° et les égouts partagés de même pente sont autorisés.

## 3. Contrat V3 (`2.1.0-roof-proposal`, non adopté)

- Fichier : `systems/construction/construction_profiles_axis_v3_roof.json`
  (**48 profils** = 13 profils de base P0.1.5 inchangés + **35 profils
  toiture**). `contract.version = 2.1.0-roof-proposal`, `status =
  proposed_experimental`, `roof_contract.status =
  proposed_experimental_not_adopted`. Les fichiers v1 (13) et v2 (28) sont
  conservés tels quels.
- Pentes 26°/45° et portée nominale 2,00 m **préservées** (aucune
  incompatibilité démontrée avec le contrat V2 ; les formules V2 restent la
  référence nominale). Ce qui change est l'**enveloppe** : débord d'égout de
  0,14 m (demi-portée visuelle/collision 2,14 m pour une pente pleine, la
  montée reste `2,00 × tan(pitch)` du datum d'appui au faîtage) et bandeau
  d'appui de 0,28 m.
- Géométrie : chaque profil toiture V3 stocke `mesh_parts` et
  `convex_colliders` générés depuis **les mêmes prismes** (`visual_face_max_error`
  testé sur 32+ profils). `eave_seat` est visuel et non collisionnant côté
  intérieur ; la collision d'appui reste le prisme de pente au datum.
- Sockets encodant pente et portée : `ridge_p26_r2`, `side_p26_r2`,
  `eave_p26`, `ridge_cap_p26`, `cap_end_p26`, `ridge_hub_p26`,
  `valley_p26_w2_r2`, `hip_diag_p26`, `rafter_p26_r2`,
  `rake_p26_p/n`, `gable_join_*`, `mono_*`. Un socket de pente ou de portée
  différente refuse la pose (`NO_COMPATIBLE_ANCHOR`).
- Métadonnées radial sur tous les profils : `subcategory` et `variant` (lues
  par le radial V2 pour les sous-catégories et badges).

### 3.1 Catalogue des 35 pièces de toiture (fiches synthétiques)

| Profil | Rôle | Sous-catégorie | Variante | Format / usage |
| --- | --- | --- | --- | --- |
| `roof_slope_2m_26`, `roof_slope_2m_45` | `roof_slope` | Pentes | 26° / 45° | Pente pleine 2,00 m d'égout × portée 2,00 m, débord 0,14 m, bandeau 0,28 m |
| `roof_half_2m_26`, `roof_half_2m_45` | `roof_slope` | Demi-largeurs | 26° · 1 m / 45° · 1 m | Demi-largeur d'égout 1,00 m × portée 2,00 m |
| `roof_slope_1m_26`, `roof_slope_1m_45` | `roof_slope` | Demi-portées | 26° · 1 m / 45° · 1 m | Demi-portée 1,00 m × largeur 2,00 m |
| `roof_overhang_2m_26`, `roof_overhang_2m_45` | `roof_overhang` | Débords | 26° · 0,60 m / 45° · 0,60 m | Débord 2,00 m × portée horizontale 0,60 m, prolonge l'égout vers le bas |
| `roof_ridge_2m_26`, `roof_ridge_2m_45` | `roof_ridge` | Faîtages | Faîtière 26° / 45° | Faîtière 2,00 m en prisme V plié sur les plans de pente |
| `roof_gable_4m_26`, `roof_gable_4m_45` | `roof_gable` | Pignons | Deux pans 26° / 45° | Pignon deux pans base 4,00 m (deux portées 2,00 m), hauteur = rise |
| `roof_gable_2m_26`, `roof_gable_2m_45` | `roof_gable_half` | Pignons | Demi-portée 26° / 45° | Pignon deux pans demi-portée base 2,00 m |
| `roof_gable_mono_2m_26`, `roof_gable_mono_2m_45` | `roof_mono_gable` | Pignons | Monopente 26° / 45° | Pignon monopente (triangle rectangle bas à -X, haut à +X), 2,00 m |
| `roof_mono_riser_2m_26`, `roof_mono_riser_2m_45` | `roof_riser` | Rehausses | Monopente 26° / 45° | Rehausse murale 2,00 m pour monopente (rôle structurel) |
| `roof_rafter_2m_26`, `roof_rafter_2m_45` | `roof_rafter` | Charpente | Chevron 26° / 45° | Chevron incliné 2,00 m, section 0,12 × 0,18 m, ancre `deck_mount` |
| `roof_hip_2m_26`, `roof_hip_2m_45` | `roof_hip` | Toits à pans | 4 pans 26° / 45° | Coin de toit à quatre pans (coin de croupe) + bandeau d'appui, socket `hip_diag` |
| `roof_hip_ridge_2m_26`, `roof_hip_ridge_2m_45` | `roof_hip_ridge` | Noues & arêtiers | Arêtier 26° / 45° | Arêtier diagonal 2,00 m posé sur le coin hip |
| `roof_valley_2m_26`, `roof_valley_2m_45` | `roof_valley` | Noues & arêtiers | Noue 26° / 45° | Noue intérieure 2,00 m : ruban fin surélevé le long du creux (0,045 × 0,28 m) |
| `roof_ridge_tee_26`, `roof_ridge_tee_45` | `roof_ridge_tee` | Faîtages | Té 26° / 45° | Raccord de faîtage en T à l'intersection de deux faîtes |
| `roof_ridge_corner_26`, `roof_ridge_corner_45` | `roof_ridge_corner` | Faîtages | Angle 26° / 45° | Raccord de faîtage en angle (L) |
| `roof_ridge_end_26`, `roof_ridge_end_45` | `roof_ridge_end` | Faîtages | Bout de faîtage 26° / 45° | Bout de faîtage de fermeture |
| `roof_rake_2m_26`, `roof_rake_2m_45` | `roof_edge` | Finitions | Rive 26° / 45° | Planche de rive 2,00 m hors-board sur rive latérale, socket `rake_p*_p/n` |
| `roof_ridge_beam_2m` | `roof_ridge_beam` | Charpente | 2 m | Poutre faîtière horizontale 2,00 × 0,22 × 0,22 m (héritée V2) |

### 3.2 Matrice de compatibilité V3

| Assemblage | Statut | Règle / socket | Remarque |
| --- | --- | --- | --- |
| Pente 26°/45° sur mur, porte, fenêtre, poteau, poutre | Autorisé | `wall_support` → `top_center` / `top` | Débord 0,14 m + bandeau d'appui referment le dessus du support |
| Pente opposée sur faîtage | Autorisé, **même pente et même portée** | `ridge_join` → socket `ridge_p{pitch}_r{run}` | 26° sur 45° ou portée différente refusé ; largeurs différentes tolérées |
| Pente côte à côte (rive) | Autorisé, même pente et même portée | `side_p*_r*` | Largeurs différentes acceptées bord à bord |
| Débord sur égout | Autorisé, même pente | `eave_p*` | Débord 0,60 m sur toute pente de même angle |
| Faîtière sur faîtage | Autorisé, même pente | `ridge_cap_p*` / `cap_end_p*` | Refus 26/45 croisé testé |
| Raccords T / angle / bout de faîtage | Autorisé, même pente | `ridge_hub_p*`, socket de faîtage | Refus de pente incompatible testé |
| Pignon deux pans 4 m / 2 m | Autorisé | `gable_join_a/b` sur arête de murs | Centré sur l'arête partagée |
| Pignon monopente + rehausse | Autorisé, même pente et portée | Sockets monopente | Ferme le triangle sous pente unique |
| Chevron sur pente | Autorisé, même pente et portée | `deck_mount` → `rafter_p*_r*` | Aligné sous le dessous de pente |
| Toit à quatre pans (hip) + arêtier | Autorisé, même pente | `hip_join_b_p*` → `hip_diag_p*` | Refus 45° sur ensemble 26° testé |
| Noue 2 m | Autorisé, module plein 2 × 2 m, même pente | `valley_p*_w2_r2` | Refus 45° sur 26° testé |
| Panche de rive (rake) | Autorisé, même pente | `rake_p*_p/n` | Conserve l'orientation de la pente |
| Joint toiture / structure (débord enveloppe) | Toléré borné | Bande 0,32 m, volume 0,12 m³ ; datum ±0,08 m ou contact haut ±0,20 m | Pas de désactivation globale des collisions |
| Recouvrement de finition sur pente parente | Toléré borné | Volume ≤ 0,50 m³ | Noue, arêtier, raccords, rive |
| Toits croisés même pente à 90° / égouts partagés | Autorisé | Règle de joint dédiée | Volumes L/T habillés, pas de pente coupée |
| Pente ou portée incompatible sur socket dédié | Refusé | `NO_COMPATIBLE_ANCHOR` | Testé : ridge, cap, hub, valley, hip |
| Combles accessibles | Sans plafond de toiture | `eave_seat` ne ferme que la bande d'égout ; pignons/faîtes restent verticaux ou en hauteur | Marche toiture 26° et 45° testée |
| Démontage ciblé | Autorisé | `try_dismantle(uid)` | Le reste de la toiture demeure |
| Mélange de portées sur rive/faîtage | Refusé par socket quand encodé | `r{run}` dans le socket | Compatibilité sécurisée sans blocage arbitraire |

## 4. Neuf bâtiments de revue (`construction_recette_p0161.tscn`)

Tous les bâtiments sont assemblés par `ConstructionRoofBuilderP0161` via les
**pièces modulaires et les règles de placement joueur** (solveur d'ancres +
validation de collision) — aucun préfabriqué, aucun raccourci de transform.
Résultat : **212 pièces, 88 pièces de toiture, 9 labels, 0 refus**.

| Zone | Bâtiment (label) | Contenu de toiture |
| --- | --- | --- |
| 1 | Cabane monopente 26° | 2 pentes 2 m, 1 débord, 1 pignon monopente, 1 rehausse |
| 2 | Maison deux pans 26° | 4 pentes 2 m, 2 débords, 1 faîtière, 2 pignons 4 m, 1 bout de faîtage |
| 3 | Maison en L (noue + angle de faîtage) | Pentes/demi-pentes, débords, 1 noue, 1 angle, bouts de faîtage, pignons |
| 4 | Maison en T | Pentes + débords, 1 té de faîtage, faîtières, bouts, pignons |
| 5 | Maison à quatre pans (pentes + arêtiers) | 4 coins hip, 4 arêtiers, pentes, débords |
| 6 | Abri ouvert sur poteaux 45° | 2 pentes 45°, 1 faîtière 45°, 4 chevrons 45°, 2 débords 45° |
| 7 | Bâtiment à plusieurs hauteurs | Deux volumes de hauteurs différentes, pentes, faîtières, pignons 2 m et 4 m, débords |
| 8 | Combles accessibles | Maison 6 × 4 m à toiture gable ouverte, pentes 2 m par versant, 2 pignons 4 m, faîtière |
| 9 | Terrasse couverte | Auvent 26° sur poteaux, pente, débord, rive |
| — | **Total** | **212 pièces, 88 pièces de toiture, 9 labels, 0 refus** |

Comptes mesurés par profil toiture (88) : `roof_gable_2m_26:5`,
`roof_gable_4m_26:6`, `roof_gable_mono_2m_26:2`, `roof_hip_2m_26:4`,
`roof_hip_ridge_2m_26:4`, `roof_mono_riser_2m_26:1`,
`roof_overhang_2m_26:9`, `roof_rafter_2m_45:4`, `roof_rake_2m_26:4`,
`roof_ridge_2m_26:13`, `roof_ridge_2m_45:1`, `roof_ridge_corner_26:1`,
`roof_ridge_end_26:4`, `roof_slope_1m_26:14`, `roof_slope_2m_26:13`,
`roof_slope_2m_45:2`, `roof_valley_2m_26:1`.

### Zones en détail

1. **Cabane monopente 26°** — 2 × 2 m : fondation, plancher, 4 murs ; pente
   unique 26° avec débord 0,60 m, rehausse monopente 2 m sur le mur haut et
   pignon monopente sur le mur latéral ; appui par poteaux/poutre.
2. **Maison deux pans 26°** — 2 × 4 m : deux pentes 26° à l'endroit, faîtière
   en V plié, débords avant/arrière, deux pignons 4 m, bout de faîtage.
3. **Maison en L** — trois travées en L, quatre pentes 26° en deux volumes
   orthogonaux, **noue intérieure** sur le creux et **raccord d'angle** au
   faîtage, pignons extérieurs. Les volumes restent croisés (limite : pas de
   pentes coupées à la noue).
4. **Maison en T** — trois travées en T, deux faîtes orthogonaux réunis par un
   **té de faîtage** (`roof_ridge_tee_26`), bouts de faîtage et pignons.
5. **Maison à quatre pans** — 4 coins `roof_hip_2m_26` et 4 arêtiers
   `roof_hip_ridge_2m_26`, reliés aux pentes par sockets de pente ; apex et
   arêtiers vérifiés par test.
6. **Abri ouvert 45°** — poteaux et poutres, 2 pentes 45°, faîtière 45°,
   4 chevrons 45° alignés sous pente (`deck_mount`), 2 débords 45°.
7. **Bâtiment à plusieurs hauteurs** — deux volumes contigus de hauteurs
   différentes, pignons 2 m/4 m, faîtières et débords ; vérifie l'accrochage
   entre niveaux et la compatibilité des ancres de murs.
8. **Combles accessibles** — maison 6 × 4 m à toiture gable ouverte 26°,
   plancher praticable, pentes accessibles à pied par le joueur ; choix de mise
   en scène : **combles mono-niveau accessibles à pied** (pas de 2ᵉ étage, pas
   d'escalier ni de `floor_opening`) pour ne pas dépendre d'ancres non
   supportées. La marche sur pente 26° est testée (montée et descente FPS) ;
   la marche 45° est testée sur la surface de l'abri.
9. **Terrasse couverte** — auvent monopente 26° sur poteaux et poutres,
   débord, rive latérale.

## 5. Tests et résultats

Commandes exécutées dans le worktree P0.1.6 (Godot 4.7.2, projet
`prototypes/fps-sandbox`, `--headless --fixed-fps 60` pour les suites
headless ; rendu sans `--headless`) :

| Suite | Résultat | Portée |
| --- | --- | --- |
| `construction_p0161_test.gd` | **131 passés, 0 échec** | Contrat V3 (48 profils, v1/v2 inchangés), mesures racines (écarts 0,0257/0,0849 m, bandeau, débord), alignement visuel/collision des prismes, 9 bâtiments via builder (212 pièces, 88 toitures, 0 refus), sockets/refus pente-portée, demi-largeurs, monopente, poutres/poteaux, ordre de pose, démontage, collision/enterrement refusé, scène, apex hip, rayon de montée des combles, FPS sur toiture 26° montée/descente, surface 45°, entrée et circulation combles |
| `construction_radial_v2_test.gd` | **73 passés, 0 échec** | Radial V2 : catégories/sous-catégories, variantes, miniatures/fallback, aperçu 3D, cache, coûts placeholder, 100 pièces simulées, mesures, compatibilité B.3 |
| `construction_p0161_render_test.gd` | **27 passés, 0 échec** | 9 extérieurs + vue aérienne + 9 gros plans + 2 dessous + 2 intérieurs + 3 FPS + radial V3 (captures non vides) |
| `construction_radial_v2_render_test.gd` | **26 passés, 0 échec** | 5 captures radiales réelles |
| `construction_p016_test.gd` | 81 / 0 | Non-régression P0.1.6 |
| `construction_p015_test.gd` | 80 / 0 | Non-régression P0.1.5 |
| `construction_p014_test.gd` | 70 / 0 | Non-régression P0.1.4 |
| `construction_p013_test.gd` | 86 / 0 | Non-régression P0.1.3 |
| `construction_p012_test.gd` | 99 / 0 | Non-régression P0.1.2 |
| `construction_p011_test.gd` | 104 / 0 | Non-régression P0.1.1 |
| `construction_lab_test.gd` | 67 / 0 | Non-régression lab |

Les tests P0.1.4/P0.1.5/P0.1.6 ne chargent jamais le JSON V3 : catalogue,
radial, solveur et factory restent rétrocompatibles (7 catégories, sélection
par normale sans socket). Les chiffres ci-dessus sont des vérifications locales
exécutées dans le prototype, pas des observations de jeu.

## 6. Captures réelles

Dossier `docs/construction-p0161-captures/` (27 PNG, générées par
`tests/construction_p0161_render_test.gd`) :

- `p0161_aerial_overview.png` — vue aérienne des 9 bâtiments ;
- `p0161_01_monopitch.png` … `p0161_09_covered_terrace.png` — les 9 bâtiments ;
- `p0161_close_01_eave_wall_26_contrast.png` … `p0161_close_09_terrace_roof.png`
  — raccords toiture/mur 26°, dessous de mur, faîtière/pignons, abri 45°,
  noue/angle L, apex hip, monopente/rehausse, rive, terrasse (éclairage
  contrasté pour 01/02/04/05/07/08) ;
- `p0161_underside_shelter.png`, `p0161_underside_eave_26.png` — dessous et
  charpente ;
- `p0161_interior_attic.png`, `p0161_interior_two_pane.png` — intérieurs ;
- `p0161_fps_attic.png`, `p0161_fps_roof.png`, `p0161_fps_shelter.png` —
  première personne ;
- `p0161_radial_v3_toits.png` — radial V2 avec le catalogue V3.

Galerie de synthèse avant/après/radial :
`docs/construction-p0161-gallery/index.html`. Captures radiales V2 :
`docs/construction-radial-v2-captures/` (voir
`ui/construction/README_RADIAL_V2.md`). Captures avant P0.1.6 :
`docs/construction-p016-captures/`.

## 7. Radial V2 (intégration V3)

Le radial V2 (`ui/construction/construction_radial.gd` + modules `metadata`,
`stage`, `thumbnails`, `preview`, `glyph`) lit les catégories et
sous-catégories depuis le registre, génère des miniatures 128×128 RGBA réelles
depuis `ConstructionPieceFactory.build_visual()` (GLB réel si présent, procédural
sinon), cache disque (`user://construction_radial_thumbnails_v2/`, clé
SHA-256 `radial-v2.1`) et mémoire, fallback glyphe, aperçu central 3D agrandi
avec rotation 15°/s, nom/dimensions/inclinaison discrets, emplacement coûts
placeholder (`Coûts : à définir`, aucune recette inventée), navigation souris
rapide. API et raccourcis V1 conservés. Mesures et limites détaillées :
`ui/construction/README_RADIAL_V2.md`. Aucun second catalogue.

## 8. Coordination Asset Factory B.3 (documentée, non exécutée)

`roof_contract.asset_factory_b3_handoff` dans le JSON V3 :

- `status = contract_only_no_assets_produced`, `b2_untouched = true` ;
- direction visuelle : **planches brutes superposées, pin fumé et cordages**
  (direction C B.1/B.2), `mesh_parts` expose `tag`/`tint` par zone de planche ;
- `required_assets` : **un asset par profil toiture V3** (les 35, listés avec
  id — nom — variante) + `optional lashing_* sockets and separate ropes/pegs
  GLBs` ;
- exigences par asset : dimensions, pivots, ancres, sockets, orientation
  90°/22,5°, collisions convexes, enveloppes visuelles et zones de joint sont
  dans le JSON/`roof_contract` ; LOD/compression à définir en B.3, cordages
  séparés et plafonnés comme en B.2 ;
- aucun asset final, aucun fichier B.2 modifié, aucune génération d'asset,
  aucun travail B.3 lancé.

## 9. Limites connues

- **Non adopté** : contrat `2.1.0-roof-proposal` expérimental, aucun
  commit/push/merge de P0.1.6.1, validation humaine en attente.
- **Combles** : mono-niveau accessibles à pied (pas de 2ᵉ étage, ni escalier,
  ni `floor_opening`, ni `stair`) ; le libellé de zone mentionne encore
  « escalier + trémie » par héritage du plan de recette, mais la scène ne
  contient aucune pièce `stair`.
- **L/T** : les volumes de toiture restent **croisés** et habillés par noue /
  angle / té ; les pentes ne sont pas coupées à la noue (pas de génération de
  pente biseautée).
- **Pas de lucarne ni de fenêtre de toit** ; pas de noue demi-largeur ou
  demi-portée dédiée ; noue/arêtier conçus pour modules pleins 2 × 2 m.
- **Visuels provisoires** : `mesh_parts` bruts (planches/couleurs) ; aucun
  asset final, aucun travail B.3.
- **Pas d'intégrité structurelle avancée** (charge, vent, neige,
  propagation).
- **Articulations** : la maison en L/T conserve des pentes croisées ; la
  terrasse couverte et le bâtiment multi-hauteurs sont des mises en scène de
  recette, pas des règles.
- **Retour arrière** : ne pas merger la branche / ne pas commiter P0.1.6.1
  suffit ; P0.1.5 `cef369c` et P0.1.6 `8adfa29` restent intacts.

## 10. Rapport de confiance

- **Vérifié (exécuté)** : suites listées au §5 (131/0, 73/0, 27/0, 26/0 et
  régressions) ; 27 captures P0.1.6.1 et 5 captures radiales inspectées ;
  mesures racines 0,0257/0,0849 m reproduites par test ; 9 bâtiments = 212
  pièces, 88 toitures, 0 refus via builder.
- **Inspecté (code lu)** : `construction_profiles_axis_v3_roof.json` généré par
  `gen_p0161_profiles.py`, `construction_catalog.gd`,
  `construction_piece_factory.gd`, `construction_world_p0161.gd`,
  `construction_roof_builder_p0161.gd`, `construction_recipe_p0161.gd`,
  `construction_lab_p0161.gd`, modules radial V2.
- **Inféré** : les causes racines visuelles expliquent les défauts observés
  par Scott ; aucune validation visuelle humaine P0.1.6.1 n'est acquise.
- **Hypothèse / non vérifié** : appréciation esthétique humaine des finitions
  (noue, rive, faîtière, remise à niveau des planches) ; aucune observation de
  jeu ; le confort des combles mono-niveau n'a pas été jugé par Scott.
