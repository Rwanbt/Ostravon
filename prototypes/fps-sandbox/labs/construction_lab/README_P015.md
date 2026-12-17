# Construction Lab — P0.1.5 (trame axiale 2,00 m, option B retenue)

> **Statut : recette humaine P0.1.5 validée par Scott (16 OK, 0 AM, 0 KO,
> 0 NT) sur le commit `cef369c` ; option B retenue par Scott ; contrat V2
> `2.0.0-review` prêt pour validation commune avec Erwan, aucune adoption
> définitive avant ce retour.** P0.1.4 avait été partiellement évaluée par
> Scott le 17 décembre 2026 : entrée, escaliers, superposition des fondations,
> planchers (corrigés), connexions poutres/poteaux, murs et portes entre
> poteaux, mur derrière l'escalier et démontage **OK** ; défauts restants
> **artefacts aux angles** et **poteaux dépassant des plateformes**, traités
> par l'option B.
>
> P0.1.5 porte l'option B (axes de poteaux espacés de 2,00 m) dans des fichiers
> isolés. Le commit P0.1.4 `7f4997b`, les profils de production
> `construction_profiles.json`, `dev`, First Playable, le serveur DEV, #91,
> l'Asset Factory B.1 et le stash P0.2 restent intacts. Aucun push ni merge du
> code, aucune toiture, aucun P0.2. Le **kit pilote B.2** expérimental et sa
> scène sont décrits dans [`README_B2.md`](README_B2.md).

## 1. Lancement

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$proj = '<chemin>/Ostravon-construction-p015/prototypes/fps-sandbox'

# Scène de recette expérimentale (143 pièces + 7 zones, départ FPS)
& $godot --path $proj res://labs/construction_lab/construction_recette_p015.tscn

# Scène comparative A (contrat actuel) / B (proposition) côte à côte
& $godot --path $proj res://labs/construction_lab/construction_compare_p015.tscn
```

Contrôles : identiques au lab P0.1.4 (`V`, `T`, `F3`, `B`, `M`, `R`, `Tab`,
`1`–`9`, clic gauche poser, clic droit démonter, `Échap` libérer la souris).

## 2. Comparaison argumentée des options

| Option | Principe | Avantages | Limites / impacts | Verdict P0.1.5 |
| --- | --- | --- | --- | --- |
| **A** — conserver le contrat 2,00 m P0.1.4 | Panneaux 2,00 × 2,00, murs axe ±0,93, poteaux 0,22 aux coins ±1,00 | Aucun changement B.1 ; P0.1.4 déjà corrigé sur 9 points | Conserve les 2 défauts humains : poteau dépassant de 0,11 m et décalage axe mur/poteau 0,07 m ; artefacts d'angles | Rejetée comme cible ; reste le témoin comparatif |
| **B** — trame structurelle sur axes de poteaux 2,00 m | Poteau 0,22 centré sur nœud de trame 2,00 ; mur axial (nominal 2,00, **1,78 utile entre poteaux**) ; panneau nominal 2,00 avec rive visuelle exposée +0,11 ; poutres 1/2 m sur axes ; T en milieu de poutre | Poteau flush avec la rive exposée, mur centré sur poteau, coins propres avec ou sans poteau, murs sans poteaux conservés, même trame 2,00 et mêmes hauteurs | Rive exposée non collisionnante (volume logique reste 2,00) ; nouveaux `mid_pz/mid_nz` sur poutres ; B.1 réutilisable en dimensions mais B.2 devra gérer rives/raccords et sockets ; **1,78 m non définitivement validé** | **Option recommandée pour expérimentation et validation humaine** |
| **C** — aligner le poteau sur le mur | Poteau 0,14 (ou mur 0,22), ancres de coin recentrées ±0,93 | Conserve les panneaux 2,00 et supprime le débord | Change la section des poteaux (impact poutres 0,22 et B.1), ou épaissit tous les murs à 0,22 ; moins cohérent pour une charpente à nœuds | Étudiée, non retenue pour le prototype |

**Points clés de l'option B implémentée** :

- **Trame** : 2,00 m entre axes de poteaux ; nœuds aux coins de travée
  (`±1,00 m` du centre de travée) ; les panneaux pleins n'exposent plus que les
  **4 ancres de coin** (plus de poteaux hors trame en milieu/centre).
- **Fondations / planchers** : dimensions nominales et volumes de collision
  inchangés (`2,00 × 2,00`, fondation 0,30 m, plancher 0,14 m). L'enveloppe
  **visuelle** s'étend de **0,11 m sur chaque côté exposé** (maximum 2,22 m
  hors-tout pour une travée isolée) et s'arrête exactement sur l'axe pour un
  côté partagé. Un poteau au coin (`x/z [0,89..1,11]`) est donc entièrement
  couvert par la rive, sans débord ; deux travées adjacentes se touchent à
  l'axe sans chevauchement.
- **Murs / demi-murs / porte / fenêtre** : épaisseur 0,14 et largeur nominale
  2,00 m (demi-mur 1,00 m) conservées ; le **centre du mur est sur l'axe
  structurel** (`±1,00`/`±0,50`), plus à `±0,93`/`±0,43`. Entre deux poteaux, la
  partie visible utile fait **1,78 m** (demi-mur 0,89 m) : les 0,11 m d'extrémité
  de chaque mur sont cachés dans le poteau 0,22 m, qui reste 0,04 m plus
  profond que le mur (révélation symétrique). Porte claire 0,90 × 2,10 m et
  fenêtre 1,00 × 1,00 m (allège 0,90 m) inchangées.
- **Murs sans poteaux** : un mur nominal de 2,00 m reste posable sans aucun
  poteau. Deux murs collinéaires se touchent à l'axe ; en angle/T/croix sans
  poteau, le mur X prioritaire court ou prolonge d'une demi-épaisseur (0,07 m)
  à son extrémité terminale, tandis que le mur Z s'arrête à 0,07 m du nu du mur
  X. Cette règle est indépendante de l'ordre de pose et supprime les
  chevauchements coplanaires. Avec un poteau au nœud, aucun trim n'est
  appliqué : les recouvrements de 0,07/0,11 m sont entièrement cachés dans le
  poteau 0,22 m.
- **Poutres** : `beam_1m` et `beam_2m` conservent longueur/section et se posent
  sur les axes de poteaux 2,00 m ; raccords colinéaires, angles par `R`,
  plusieurs poutres sur un même poteau et **T en milieu de poutre** via les
  ancres cibles `mid_pz`/`mid_nz` (`candidate_allowed: false`, position
  `(0, 0,11, 0)`). Une poutre de 1 m reste une extension/demi-portée.
- **Escalier / ouverture** : géométrie 33,4°, 12 marches, largeur utile 1,60 m,
  ouverture claire 1,90 × 4,00 m inchangées ; l'ouverture passe de 1,90 à
  1,90 m de trou clair, ses rives murales sont sur les axes `±1,00`/`±2,00`, et
  la largeur entre poteaux de 1,78 m laisse 0,09 m de jeu de chaque côté de
  l'escalier.
- **Établi / toitures futures** : l'établi 1,40 × 0,70 m reste posé sur le
  dessus de panneau sans changement. Aucune toiture n'est implémentée ; le
  contrat note seulement que la future charpente de toiture devra s'appuyer
  sur les axes 2,00 m, les poteaux 0,22 et la sablière à +2,50 m (avenant
  séparé).

## 3. Dimensions : nominal, axes, utile, enveloppe visuelle, collision

| Profil | Nominal L × H × P (m) | Axes structurels | Utile / dégagement | Enveloppe visuelle | Volume de collision |
| --- | --- | --- | --- | --- | --- |
| `foundation` | 2,00 × 0,30 × 2,00 | nœuds ±1,00 ; mur sur ±1,00 | dessus 0,30 ; empilement +0,30 | 2,00 + 0,11 par côté exposé (max 2,22) | 2,00 × 0,30 × 2,00 |
| `floor` | 2,00 × 0,14 × 2,00 | nœuds ±1,00 ; mur sur ±1,00 | dessus +0,14 ; niveau +2,50 | 2,00 + 0,11 par côté exposé (max 2,22) | 2,00 × 0,14 × 2,00 |
| `small_floor` | 1,00 × 0,14 × 1,00 | mur sur ±0,50 | quart de travée | 1,00 + 0,11 par côté exposé | 1,00 × 0,14 × 1,00 |
| `floor_opening` | 2,00 × 0,14 × 4,00 | murs sur X ±1,00, Z ±2,00/0 | trou clair 1,90 × 4,00 | rives X +0,11 si exposées ; trou inchangé | 2 bandeaux 0,05 × 0,14 × 4,00 |
| `post` | 0,22 × 2,50 × 0,22 | centre sur nœud de trame 2,00 | — | 0,22 centré ; 0,04 plus profond que le mur | 0,22 × 2,50 × 0,22 |
| `beam_1m` / `beam_2m` | 1,00/2,00 × 0,22 × 0,22 | entre axes de poteaux, 2,00 m nominaux | T au milieu via `mid_pz/nz` | 0,22 × 0,22 section | 1/2 × 0,22 × 0,22 |
| `wall` | 2,00 × 2,50 × 0,14 | axe sur bord de travée ±1,00 | **1,78 utile entre poteaux** (0,11 caché par poteau à chaque bout) | 2,00 × 2,50 × 0,14 centré sur l'axe ; X +0,07 en coin terminal sans poteau, Z −0,07 | 2,00 × 2,50 × 0,14 (raccords bornés) |
| `half_wall` | 1,00 × 2,50 × 0,14 | axe sur bord, milieu de travée | **0,89 utile** à partir du poteau, 1,00 à l'extrémité libre | 1,00 × 2,50 × 0,14 ; mêmes règles de coin | 1,00 × 2,50 × 0,14 |
| `door_frame` | 2,00 × 2,50 × 0,14 | axe sur bord ±1,00 | passage clair 0,90 × 2,10 | 2,00 nominal, 0,11 caché par poteau | 3 boîtes, passage clair conservé |
| `window_wall` | 2,00 × 2,50 × 0,14 | axe sur bord ±1,00 | fenêtre 1,00 × 1,00, allège 0,90 | 2,00 nominal, 0,11 caché par poteau | 4 boîtes, ouverture conservée |
| `stair` | 2,00 × 2,64 × 4,00 | base décalée +1,00 Z | 12 marches 0,22/0,333, largeur 1,60, pente 33,4° | marches visuelles + rampe solide | wedge convexe à 6 points |
| `workbench` | 1,40 × 0,85 × 0,70 | base sur panneau | — | GLB existant conservé | 1,40 × 0,85 × 0,70 |

Tolérances du contrat proposé : erreur de face visuelle ≤ 0,005 m ; marge de
chevauchement libre 0,002 m ; tolérance d'axe de joint 0,26 m ; volume de joint
de coque 0,08 m³ ; volume poteau/support 0,02 m³ ; distance d'accrochage 2,00 m ;
hauteur de marche FPS locale au lab 0,46 m.

## 4. Contrat dimensionnel versionné et matrice de compatibilité

Le contrat V2 est versionné dans
`systems/construction/construction_profiles_axis_v1.json` : bloc `contract`
`id: ostravon-construction-axis-2m`, `version: 2.0.0-review`,
`status: reviewing`, `selected_by` Scott (recette P0.1.5 16/16),
`pending` validation commune avec Erwan, schéma profils 1, 13 profils. Il
contient les dimensions nominales, axes structurels, dimensions utiles,
enveloppes visuelles, volumes de collision, pivots (`bottom_center`, escalier
+Z), ancres par famille, orientations (90° modulaire / 22,5° libre), zones de
raccord, tolérances, compatibilités et bloc `asset_factory` (direction C,
pipeline A+C ciblé, séparation future des cordages, préfixes
`anchor_`/`lashing_`, `mid_pz`/`mid_nz`). **Prêt pour validation commune,
aucune adoption définitive** : les profils de production
`construction_profiles.json` restent ceux de P0.1.4 (`7f4997b`). Le kit pilote
B.2 utilise une copie d'intégration `construction_profiles_b2.json` (15
profils : 13 V2 + 2 variantes visuelles de mur) documentée dans
`README_B2.md`.

Matrice de compatibilité des pièces (expérimentée dans
`construction_p015_test.gd` et la scène de recette) :

| Assemblage | Statut | Règle / ancres | Remarque |
| --- | --- | --- | --- |
| Fondation → fondation horizontal | Autorisé | `side_* → side_*`, pas 2,00 m | rive exposée seulement à l'extérieur |
| Fondation → fondation vertical | Autorisé | `top_center → base`, +0,30 m | empilement exact répétable |
| Fondation/plancher → poteau | Autorisé aux coins | `post_nw/ne/sw/se → base` | 4 nœuds de trame seulement ; poteau couvert par la rive |
| Poteau → poteau vertical | Autorisé | `top → base`, +2,50 m | pas d'empilement latéral |
| Poteau → poutre 1/2 m (+X/−X/+Z/−Z) | Autorisé | `beam_* → end_a/end_b` | 4 directions, plusieurs poutres sur un même poteau |
| Poutre → poutre colinéaire | Autorisé | `end_* → end_*` | 2 m + 2 m ou 1 m |
| Poutre → poutre perpendiculaire au bout | Autorisé avec `R` | `end_* → end_*`, rotation 90° | pivot au point de jonction |
| Poutre → poutre T en milieu | Autorisé | `mid_pz/mid_nz → end_a/end_b` | sur poutre 1 m et 2 m ; ancres cibles uniquement |
| Mur → mur horizontal | Autorisé | `side_px/nx → side_nx/px` | 2,00 + 2,00 ou 1,00 compatible |
| Mur/porte/fenêtre → mur vertical | Autorisé | `top_center → base`, +2,50 m | mur → porte → fenêtre testé |
| Mur/porte/fenêtre entre poteaux | Autorisé par slot vertical | slot de bord de panneau/ouverture à ±1,00 | 1,78 utile, 0,11 caché par poteau |
| Mur sans poteau (L/T/croix) | Autorisé | slot de bord + trim visuel 0,07/0,14 | X prioritaire prolonge +0,07 en bout terminal, Z s'arrête à 0,07 ; aucun poteau requis |
| Mur derrière/le long de l'escalier | Autorisé | slot de bord + collision | refusé si collision réelle |
| Mur périphérique sur rive d'ouverture | Autorisé | `wall_w/e_n/s` + slot | axes ±1,00, spans Z |
| Plancher sur murs / demi-murs / poutres / poteaux | Autorisé | `support_*`, `support_half_*`, `support_beam_*`, `support_post_*` | ancres sur axes ±1,00 |
| Escalier sur plancher/fondation | Autorisé | `top_center → base` (+1 m Z) | largeur 1,60 < 1,78 entre poteaux |
| Ouverture sur plancher/mur/poutre/poteau | Autorisé | `support_*`, `base`, `side_*` | alignement sur escalier |
| Plancher plein à travers l'escalier | Refusé collision | wedge vs boîte plancher | l'ouverture laisse passer |
| Chevauchement libre > 0,002 m, poutres superposées, poteau dans support | Refusé collision | règles de joint bornées | pas de désactivation globale |

## 5. Impacts Asset Factory B.2 (aucun asset B.1 modifié, B.2 non lancée)

- **Réutilisation B.1** : `wall` 2,00 × 2,50 × 0,14 et `beam_2m`
  2,00 × 0,22 × 0,22 gardent exactement leurs dimensions, pivots et ancres
  existants. `post` 0,22 × 2,50 × 0,22, porte/fenêtre et fondation/plancher
  nominaux sont également compatibles. Les GLB B.1 restent intacts.
- **Ajouts nécessaires pour B.2** :
  - poutres `beam_1m`/`beam_2m` : exposer les ancres cibles `mid_pz`/`mid_nz`
    (nœuds ou manifeste latéral ; `candidate_allowed: false`) ;
  - murs/ouvertures : la règle de coin sans poteau utilise une extension/trim
    visuel de 0,07 m (demi-épaisseur) ; un GLB statique 2,00 m ne peut pas
    s'étendre à l'angle sans kit de coin, variante ou trim runtime. Le contrat
    B.2 devra prévoir soit des **kits d'angle** (X prolongé / Z raccourci), soit
    conserver le trim procédural sur les nœuds de coin ;
  - fondations/planchers : la rive exposée +0,11 m est une **enveloppe visuelle
    non collisionnante** distincte du volume logique 2,00 m. B.2 devra fournir
    soit une rive/bande de rive séparée composée à l'exécution, soit un mesh
    nominal 2,00 m accompagné de ce kit de rive ; un GLB unique 2,22 m
    chevaucherait les travées adjacentes ;
  - **séparation des cordages** : prévoir des sockets nommés `lashing_*`
    optionnels dans les GLB structurels et livrer cordes/chevilles dans des
    GLB ou slots matériaux séparés ; aucun assemblage visuel dynamique n'est
    implémenté en P0.1.5 ;
  - **niveau de détail / poids** : B.1 a montré que les cordages 3 torons
    coûtent ~14 500–15 500 triangles et que les GLB A/C pèsent 12–17 Mo ; B.2
    devra plafonner les cordages (LOD/simplifié), mutualiser/compresser les
    textures et garder la méthode A procédurale améliorée + PBR CC0 comme base,
    C en pièces héros ciblées après bake/optimisation. La direction C (Pin fumé
    et cordages) reste la référence.
- **Aucune génération B.2, aucun asset définitif, aucune modification des
  productions B.1.**

## 6. Scènes et captures comparatives

- `construction_recette_p015.tscn` (lab expérimental) : **143 pièces** et
  **7 zones** — cabane deux niveaux à trame 2,00 m (fondations, planchers,
  poteaux aux nœuds, murs/porte/fenêtres, escalier + ouverture, 2e niveau),
  station fondations multiples (empilement, rives exposées), station charpente
  2 m (T en milieu de poutre + poutre 1 m), station murs avec poteaux
  (fermeture 1,78 m utile), station murs sans poteaux (2,00 m, L/T/croix),
  station jonctions (L, T, croix, demi-murs) et zone libre vide.
- `construction_compare_p015.tscn` : deux MÊMES échantillons de 24 pièces
  (2 × 2 travées, fondations, planchers, 8 poteaux périphériques, murs/porte/
  fenêtres) côte à côte — gauche contrat actuel P0.1.4, droite proposition B.
- Captures réelles générées par `construction_p015_render_test.gd` (dossier
  `--outdir`, 1280 × 720 ou 1600 × 900 selon configuration locale) :
  `p015_axis_overview.png`, `p015_axis_cabin_front.png`,
  `p015_axis_cabin_corner.png`, `p015_axis_cabin_loft.png`,
  `p015_axis_frame_t.png`, `p015_axis_walls_noposts.png`,
  `p015_compare.png`, `p015_current_corner.png`, `p015_axis_corner.png`.

Mesures comparatives avant/après (contrat A P0.1.4 → proposition B) :

| Mesure | A — P0.1.4 | B — trame axiale 2,00 m |
| --- | --- | --- |
| Axe mur / bord de travée | ±0,93 m (décalé de 0,07 m) | **±1,00 m** (aligné) |
| Décalage axe poteau ↔ axe mur | 0,07 m | **0,00 m** |
| Débord poteau hors rive de panneau | 0,11 m (poteau x=[0,89..1,11] pour rive 1,00) | **0,00 m** (rive visuelle exposée portée à 1,11 ; poteau couvert) |
| Enveloppe visuelle panneau isolé | 2,00 × 2,00 m | **2,22 × 2,22 m** (2,11 sur côté partagé, 2,00 sur aucun côté intérieur) |
| Volume de collision panneau | 2,00 × 2,00 m | 2,00 × 2,00 m (inchangé ; rive non collisionnante) |
| Largeur visible de mur entre poteaux | 1,78 m utile mais mur non centré (0,11 d'un côté) | **1,78 m symétrique** (0,11 caché dans chaque poteau) |
| Mur sans poteau, angle L | X plein 2,00 ; Z coupé 0,14 → recouvrement/nu possible | X prolongé +0,07 ; Z coupé 0,07 → about à fleur, sans chevauchement |
| Poutre 2 m / 1 m | 2,00 / 1,00 × 0,22 | inchangé + ancres T `mid_pz/nz` |
| Porte / fenêtre claires | 0,90 × 2,10 / 1,00 × 1,00 (allège 0,90) | inchangé |
| Escalier | 12 × 0,22, pente 33,4°, largeur 1,60 | inchangé ; 1,78 entre poteaux |
| Entrée FPS / escalier cabane B | seuil 0,44 ; montée/descente OK | seuil 0,44 ; montée/descente OK, 0 saut, deltas < 0,085 m |

## 7. Tests et résultats

```powershell
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p015_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p014_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p013_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p012_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p011_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_lab_test.gd
```

- `construction_p015_test.gd` : **80 passés, 0 échec** — contrat versionné et
  dimensions, profil/ancres (`wall_*`, `support_*`, `mid_*`, 4 coins seulement),
  enveloppes visuelles 2,22 / rive d'ouverture sans rétrécir le trou, fondations
  et ordres, murs avec/sans poteaux, coins X/Z, porte/fenêtre entre poteaux,
  poutres 4 directions + colinéaire + T en milieu, scène 143 pièces/7 labels,
  zone libre vide, FPS spawn/entrée/escalier cabane B, scène comparative 24
  pièces, catalogue P0.1.4 inchangé.
- `construction_p014_test.gd` 70/0, `construction_p013_test.gd` 86/0,
  `construction_p012_test.gd` **99/0**, `construction_p011_test.gd` 104/0,
  `construction_lab_test.gd` 67/0.
- **Correctif de compatibilité découvert en P0.1.5** : le test P0.1.2
  « aiming the top end of a wall extends it » échouait sur la base `7f4997b`
  (2 échecs) car l'empilement vertical P0.1.4 rendait `top_center` compatible
  avec les murs ; l'ancrage latéral vertical direct est désormais prioritaire
  dans le tri (distance de tri ajustée, distance/snap_distance inchangées),
  sans casser l'empilement vertical P0.1.4. P0.1.2 revient à 99/0 et P0.1.4
  reste à 70/0.
- Régressions ciblées : `craft_transaction_test` 54/0,
  `inventory_v2_test` 37/0, `harvest_transaction_test` 43/0.
- Rendu réel non-headless `construction_p015_render_test.gd` : **18/0**
  (9 captures PNG non vides + vérifications de fichiers).
- `construction_p015_test.gd` est ajouté à `tests/scenarios.txt`.

## 7 bis. Validation humaine P0.1.5 (17 décembre 2026)

Scott a validé les **16 critères** de la recette humaine P0.1.5 sur le commit
`cef369c` : **16 OK, 0 AM, 0 KO, 0 NT**. L'**option B est retenue par Scott**
(trame axiale 2,00 m, poteau 0,22, mur nominal 2,00 / 1,78 m utile, rive
visuelle exposée +0,11 m). Le contrat V2 passe en `2.0.0-review` / `reviewing`,
**sous réserve de validation commune avec Erwan avant adoption définitive**.
Cette validation porte sur les critères de recette P0.1.5 ; elle ne valide pas
les limites connues (rive non collisionnante, rotation libre 22,5° en angle,
1,78 m non définitif, absence de toiture/intégrité/P0.2) ni le kit B.2, dont la
recette humaine reste à faire.

## 8. Recette humaine courte P0.1.5 (centrée sur les changements)

1. **Comparaison A/B** : ouvrir `construction_compare_p015.tscn` ; comparer les
   deux échantillons identiques (coins, poteaux, rives, murs). Noter si le
   poteau flush et les angles propres de B sont convaincants.
2. **Poteaux aux angles** : dans la scène P0.1.5, tourner autour de la cabane ;
   vérifier que chaque poteau de coin repose sur la rive exposée, sans débord
   au-dessus du vide, et que les murs sont centrés sur les poteaux.
3. **Angles intérieurs/extérieurs** : inspecter les coins de la cabane et la
   station Jonctions (L, T, croix, demi-murs) ; vérifier absence de trou,
   chevauchement, z-fighting ou décalage de faces.
4. **Murs avec poteaux** : station « Murs avec poteaux » ; vérifier que la
   porte et la fenêtre sont centrées, que la largeur visible entre poteaux est
   régulière (≈ 1,78 m) et que les passages clairs sont conservés.
5. **Murs sans poteaux** : station « Murs sans poteaux » ; vérifier qu'on peut
   poser un mur ou une porte sans aucun poteau, et que les coins L restent
   propres. Tester aussi de poser un mur sans poteau puis d'ajouter les poteaux.
6. **Fondations multiples** : station Fondations ; vérifier juxtaposition à
   2,00 m, coin exposé à +0,11 m, empilement +0,30 m et absence de
   chevauchement entre travées adjacentes.
7. **Charpente / poutres** : station Charpente ; vérifier la croix 2,00 m,
   ajouter une poutre sur un poteau, vérifier le T en milieu de poutre 2 m et
   la poutre 1 m ; tester un ordre différent (poutre avant mur, poteau après mur).
8. **Escalier et ouverture** : cabane, monter/redescendre sans saut ; vérifier
   le jeu entre poteaux et l'escalier (largeur utile 1,60 m) et l'absence de
   collision de tête dans l'ouverture.
9. **Entrée FPS** : avancer jusqu'à la porte sans saut ; vérifier le seuil 0,44 m.
10. **Rangement/ordre** : sur la zone libre, monter un petit assemblage
    multi-niveaux (fondation → plancher → poteaux/poutres → murs → plancher
    supérieur) dans un ordre inhabituel ; vérifier absence de refus injustifié.
11. **Démontage / ciblage / F3** : vérifier que la cible affichée est bien
    l'uid supprimé, que libérer la souris efface la cible, et que F3 montre
    les ancres/pivots/volumes sans altérer le jeu.
12. **Verdict dimensionnel** : Scott/Erwan se prononcent sur le maintien de
    l'option B (trame 2,00 m, utile 1,78 m, rive +0,11 m) ou un retour
    argumenté vers A/C. **Aucun changement de contrat partagé n'est appliqué
    avant cette validation.**

## 9. Limites et retour arrière

- **Recette humaine P0.1.5 validée (16 OK, 0 AM, 0 KO, 0 NT)** par Scott sur
  `cef369c` ; **option B retenue**, contrat V2 `2.0.0-review` en attente de
  **validation commune avec Erwan** avant adoption définitive. Les critères non
  testés et les limites ci-dessous restent non validés.
- **1,78 m reste une largeur utile proposée** entre poteaux 0,22 sur trame
  2,00 : retenue avec l'option B par Scott, elle n'est définitivement adoptée
  qu'avec la validation commune Erwan ; toute autre valeur reste ouverte.
- La rive exposée de 0,11 m est **visuelle et non collisionnante** ; le volume
  logique des panneaux reste 2,00 m. Un joueur en bord de plateforme peut donc
  voir 0,11 m de rive au-delà de la collision.
- Les règles de trim de coins sans poteau sont prévues pour les murs modulaires
  à 90° ; la rotation libre 22,5° n'est pas couverte par ce trim et devra être
  traitée avant tout usage libre en angle.
- Aucune modification d'Asset Factory B.1 ; le **kit pilote B.2** est
  expérimental et isolé (`README_B2.md`), sans toiture, sans P0.2, sans
  ressource/inventaire/transaction/réseau/persistance.
- **Isolation / retour arrière** : l'expérimentation est portée par des fichiers
  séparés (`construction_profiles_axis_v1.json`, `construction_world_p015.gd`,
  `construction_lab_p015.gd`, `construction_recipe_p015.gd`,
  `construction_compare_p015.gd`, scènes `*_p015.tscn`, tests `*_p015*`), plus
  des crochets optionnels à comportement par défaut inchangé dans
  `construction_lab.gd`, `construction_piece_factory.gd` et
  `construction_placement.gd`. Le commit P0.1.4 `7f4997b` et son worktree
  restent la référence ; aucun push ni merge du code n'est effectué.
